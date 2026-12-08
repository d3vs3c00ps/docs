---
title: IPv6 routing on Linux
description: Turning a Linux host into an IPv6 router — ip -6 commands, forwarding and accept_ra, link-local next hops, a two-router static setup, ECMP, route preference, and OSPFv3 and BGP with FRR
tags: [networking, ipv6, routing, linux, frr, ospf, bgp]
type: howto
status: complete
---

# IPv6 routing on Linux

Routing works like IPv4: longest prefix match in a routing table, a default route, policy
rules if you need them. The differences are in the details: next hops are often
link-local, RAs add routes, and forwarding changes how the host treats RAs.

## The `ip -6` commands

| IPv4 | IPv6 |
| --- | --- |
| `ip -4 addr` | `ip -6 addr` |
| `ip route` | `ip -6 route` (`ip route` shows only IPv4) |
| `ip neigh` / `arp -n` | `ip -6 neigh` |
| `ip route get 192.0.2.1` | `ip -6 route get 2001:db8::1` (or just `ip route get 2001:db8::1`) |
| `ip rule` | `ip -6 rule` |
| `net.ipv4.ip_forward` | `net.ipv6.conf.all.forwarding` |

Each command takes the same sub-commands (`add`, `del`, `replace`, `show`, `flush`).

## Forwarding and RAs

```bash
sysctl -w net.ipv6.conf.all.forwarding=1
```

`all.forwarding=1` turns forwarding on for every interface, and it changes host
behaviour:

- the host stops sending Router Solicitations;
- it **ignores Router Advertisements**, so it loses any default route learned from an RA
  when that route expires;
- it starts answering as a router (the "router" flag in its NAs).

A router that gets its own uplink address and default route by SLAAC (a home router, a
Docker host, a VM host) must accept RAs anyway:

```bash
sysctl -w net.ipv6.conf.eth0.accept_ra=2
```

| `accept_ra` | Effect |
| --- | --- |
| `0` | ignore RAs |
| `1` | accept RAs, unless forwarding is on (default) |
| `2` | accept RAs, even with forwarding on |

Make it permanent in `/etc/sysctl.d/90-ipv6-router.conf`. With NetworkManager, the
uplink connection handles RAs itself, so this mostly matters for plain kernel setups and
container hosts.

## Link-local next hops

Routes can point to a **link-local** next hop. Then the interface is required, because
`fe80::1` exists on every link:

```bash
ip -6 route add default via fe80::1 dev eth0
```

Routing protocols do this by default: OSPFv3 and BGP unnumbered use the neighbour's
link-local address as next hop. It means router-to-router links do not even need global
addresses.

> [!tip] Give routers a fixed link-local address
> A link-local address built from the MAC changes when the NIC is replaced. Add
> `fe80::1/64` on the router's LAN interface and use it as the gateway in static
> configs. Two routers on the same LAN: `fe80::1` and `fe80::2`.

## A two-router network with static routes

```mermaid
flowchart LR
    h1["h1<br/>2001:db8:1:1::10"] -- "LAN 1<br/>2001:db8:1:1::/64" --- r1
    r1["r1"] -- "p2p 2001:db8:0:ff::/127" --- r2["r2"]
    r2 -- "LAN 2<br/>2001:db8:1:2::/64" --- h2["h2<br/>2001:db8:1:2::10"]
```

On **r1** (`lan0` faces LAN 1, `p2p0` faces r2):

```bash
sysctl -w net.ipv6.conf.all.forwarding=1
ip addr add 2001:db8:1:1::1/64 dev lan0
ip addr add fe80::1/64 dev lan0
ip addr add 2001:db8:0:ff::/127 dev p2p0
ip addr add fe80::1/64 dev p2p0
ip -6 route add 2001:db8:1:2::/64 via 2001:db8:0:ff::1
```

On **r2**, the route back uses r1's link-local address as next hop:

```bash
sysctl -w net.ipv6.conf.all.forwarding=1
ip addr add 2001:db8:1:2::1/64 dev lan0
ip addr add fe80::1/64 dev lan0
ip addr add 2001:db8:0:ff::1/127 dev p2p0
ip addr add fe80::2/64 dev p2p0
ip -6 route add 2001:db8:1:1::/64 via fe80::1 dev p2p0
```

On **h1** (h2 is the same with `2001:db8:1:2::10`):

```bash
ip addr add 2001:db8:1:1::10/64 dev eth0
ip -6 route add default via fe80::1 dev eth0
```

`2001:db8:0:ff::` has an all-zeros interface ID. On a /64 that is the subnet-router
anycast address, which routers answer for. On a /127 (RFC 6164) Linux does not create
that anycast address, so both addresses of the pair are usable.

Check from h1:

```bash
ip -6 route get 2001:db8:1:2::10
ping -6 -c 2 2001:db8:1:2::10
tracepath -6 -n 2001:db8:1:2::10
```

```text
2001:db8:1:2::10 from :: via fe80::1 dev eth0 src 2001:db8:1:1::10 metric 1024 pref medium
```

`tracepath` shows r1 (`2001:db8:1:1::1`), then r2 (`2001:db8:0:ff::1`), then h2. The
routers answer from the address of the interface the packet came in on.

## Routes learned from RAs

RAs install routes with `proto ra`. A router can mark its default route as `high`, `medium`
or `low` preference (RFC 4191). With two routers on a LAN, give the backup `low`: hosts
use the primary, and switch when its router lifetime expires.

In radvd:

```text
interface lan0 {
    AdvSendAdvert on;
    AdvDefaultPreference low;
    prefix 2001:db8:1:1::/64 { };
};
```

An RA can also announce specific routes (`route 2001:db8:99::/48 { };` in radvd). Linux
installs them only if `accept_ra_rt_info_max_plen` is at least the prefix length (it is
0 by default, so they are ignored).

## ECMP

Equal-cost multipath works as in IPv4. The kernel hashes on addresses and the flow label,
so one flow stays on one path:

```bash
ip -6 route add 2001:db8:99::/48 \
  nexthop via fe80::1 dev eth0 weight 1 \
  nexthop via fe80::2 dev eth1 weight 1
```

`net.ipv6.fib_multipath_hash_policy=1` adds the ports (L4 hashing).

## Dynamic routing with FRR

For more than a few routers, use a routing protocol. FRR (packaged as `frr`) runs
OSPFv3 and BGP for IPv6.

### OSPFv3

OSPFv3 (RFC 5340) is OSPF for IPv6. It is a separate process from OSPFv2 (`ospf6d`, not
`ospfd`), runs over link-local addresses, and multicasts to `ff02::5` and `ff02::6`. The
router ID is still a 32-bit number written like an IPv4 address, even on an IPv6-only
router.

```text
interface p2p0
 ipv6 ospf6 area 0.0.0.0
 ipv6 ospf6 network point-to-point
!
interface lan0
 ipv6 ospf6 area 0.0.0.0
 ipv6 ospf6 passive
!
router ospf6
 ospf6 router-id 10.255.0.1
```

### BGP

BGP carries IPv6 as an extra address family (MP-BGP, RFC 4760). FRR can peer over the
link-local address of an interface (BGP unnumbered), so the link needs no address plan:

```text
router bgp 65001
 bgp router-id 10.255.0.1
 no bgp default ipv4-unicast
 neighbor p2p0 interface remote-as external
 !
 address-family ipv6 unicast
  network 2001:db8:1:1::/64
  neighbor p2p0 activate
 exit-address-family
```

`no bgp default ipv4-unicast` stops FRR from also trying to exchange IPv4 routes on
every session.

> [!note] FRR config is checked, not run
> The test checks both FRR snippets with `vtysh --dryrun`. It does not start sessions
> between routers.

## Policy routing

`ip -6 rule` and extra tables work as in IPv4. A common use: a host with addresses from
two ISPs must send traffic from each prefix to that ISP, or the reply is dropped by the
ISP's source filter (BCP 38):

```bash
ip -6 route add default via fe80::1 dev wan1 table 101
ip -6 rule add from 2001:db8:a::/48 table 101
```

## Where next

- [[networking/ipv6/lab]] — this network plus SLAAC, end to end.
- [[networking/ipv6/troubleshooting]] — when a route is there and traffic still fails.
- [[networking/ipv6/transition]] — routing IPv6 over an IPv4-only network.

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
