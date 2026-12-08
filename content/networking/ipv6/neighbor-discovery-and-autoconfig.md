---
title: Neighbor Discovery and autoconfiguration
description: How IPv6 hosts find neighbours and routers and build their own addresses — NDP messages, solicited-node multicast, DAD, SLAAC, the RA flags, DHCPv6 and prefix delegation, with radvd and dnsmasq
tags: [networking, ipv6, ndp, slaac, dhcpv6, radvd, dnsmasq]
type: howto
status: complete
---

# Neighbor Discovery and autoconfiguration

**Neighbor Discovery Protocol (NDP)**, RFC 4861, replaces ARP, ICMP router discovery and
ICMP redirect. It is five ICMPv6 message types. **SLAAC** (RFC 4862) uses them to let
hosts configure their own addresses.

## The five NDP messages

| Message | ICMPv6 type | Sent by | To | Job |
| --- | --- | --- | --- | --- |
| Router Solicitation (RS) | 133 | host | `ff02::2` (all routers) | "any router here?", at boot or link up |
| Router Advertisement (RA) | 134 | router | `ff02::1` (all nodes), or the asker | prefixes, default router, MTU, DNS |
| Neighbor Solicitation (NS) | 135 | any node | solicited-node group, or unicast | "who has this address?" (like an ARP request), DAD, reachability check |
| Neighbor Advertisement (NA) | 136 | any node | the asker, or `ff02::1` | "I have it, here is my MAC" (like an ARP reply) |
| Redirect | 137 | router | host | "use this other router for that destination" |

All NDP messages are sent with **hop limit 255**, and receivers drop any with a lower
value. A packet from another link has passed a router and lost at least one hop, so NDP
cannot be spoofed from off-link.

## Address resolution: NS and NA

ARP broadcasts to every host. NDP sends the question to a **solicited-node multicast
group**, built from the last 24 bits of the target address:

```text
target            2001:db8:1:1::abcd:1234
last 24 bits                       cd:1234
solicited-node    ff02::1:ffcd:1234
```

Each host joins the solicited-node group of each of its addresses. The switch (with MLD
snooping) and the NIC filter the rest, so almost nobody else is interrupted.

```mermaid
sequenceDiagram
    participant A as Host A
    participant B as Host B (2001:db8:1:1::abcd:1234)
    A->>B: NS to ff02::1:ffcd:1234 "who has ...abcd:1234? my MAC is aa:aa..."
    B->>A: NA unicast "I have it, my MAC is bb:bb..."
    A->>B: traffic
```

The result goes in the neighbour cache, the IPv6 ARP table:

```bash
ip -6 neigh show
```

States: `REACHABLE` (confirmed recently), `STALE` (old, still used, rechecked on next
use), `DELAY` and `PROBE` (being rechecked), `FAILED` (no answer). A stuck `FAILED` or
`INCOMPLETE` entry is the IPv6 version of "no ARP reply".

## Duplicate Address Detection (DAD)

Before using any address (even link-local), a host checks that nobody else has it:

1. the address is added as **tentative**: it cannot be used yet;
2. the host sends an NS for its own address, from `::` (it has no address yet);
3. no NA in about one second: the address becomes usable;
4. an NA comes back: the address is a duplicate, and is marked `dadfailed`.

```text
inet6 2001:db8:1:1::10/64 scope global dadfailed tentative
```

The `tentative` second explains why a service that binds to a new IPv6 address right
after `ip addr add` can fail with "Cannot assign requested address". Wait for DAD, or
use `nodad` for addresses you know are unique (`ip addr add ... nodad`).

## Router Advertisements

A router sends RAs every few minutes, and at once in answer to an RS. An RA carries:

| Field | Meaning |
| --- | --- |
| **Router lifetime** | seconds this router is a default gateway. **0 = not a default router** (it still announces prefixes) |
| **M flag** (managed) | "get addresses from DHCPv6" |
| **O flag** (other) | "get other settings (DNS, NTP) from DHCPv6" |
| Prefix information | each prefix with its own flags: **A** (autonomous: build a SLAAC address from it), **L** (on-link: hosts in it are on this link), valid and preferred lifetimes |
| MTU | link MTU to use |
| RDNSS, DNSSL | DNS servers and search domains (RFC 8106), so DHCPv6 is not needed for DNS |
| Route information | more specific routes (RFC 4191) |

The host takes its **default gateway from the RA's source address**, which is the
router's link-local address. That is why `ip -6 route` shows
`default via fe80::...`.

### What the flags mean for a client

| M | O | Prefix A | Client does |
| --- | --- | --- | --- |
| 0 | 0 | 1 | SLAAC only. DNS from RDNSS in the RA. The common home setup |
| 0 | 1 | 1 | SLAAC for the address, stateless DHCPv6 for DNS and other options |
| 1 | x | 0 | DHCPv6 for the address (stateful). Android does not do this, so it gets only a link-local address |
| 1 | x | 1 | both: a SLAAC address and a DHCPv6 address |

## SLAAC step by step

```mermaid
sequenceDiagram
    participant H as Host
    participant R as Router
    H->>H: link up, build fe80:: address, DAD
    H->>R: RS to ff02::2
    R->>H: RA: prefix 2001:db8:1:1::/64 (A=1), lifetime 1800, RDNSS
    H->>H: prefix + interface ID = 2001:db8:1:1:xxxx/64, DAD
    H->>H: default route via router's fe80:: address
```

The interface ID comes from `addr_gen_mode` (EUI-64 or stable-privacy), plus a temporary
address if `use_tempaddr=2`. See [[networking/ipv6/addressing-and-subnets]].

The addresses expire if RAs stop: **preferred lifetime** (new connections stop using it,
the address is `deprecated`), then **valid lifetime** (the address is removed). This is
how renumbering works: announce the new prefix, set the old one's preferred lifetime to
0.

## A router with radvd

`radvd` is the classic RA daemon on Linux. The router needs forwarding on, an address in
the prefix, and this config in `/etc/radvd.conf`:

```text
interface lan0 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    prefix 2001:db8:1:1::/64 {
        AdvOnLink on;
        AdvAutonomous on;
    };
    RDNSS 2001:db8:1:1::53 {
    };
};
```

```bash
sysctl -w net.ipv6.conf.all.forwarding=1
ip addr add 2001:db8:1:1::1/64 dev lan0
radvd -C /etc/radvd.conf -p /run/radvd.pid
```

The short intervals (3 to 10 seconds) are for a lab. Production defaults (200 to 600
seconds) are fine, because hosts send an RS at link up and get an answer at once.

On a client on that link, after a few seconds:

```bash
ip -6 addr show dev eth0 scope global
ip -6 route show default
```

```text
    inet6 2001:db8:1:1:5054:ff:fe12:3456/64 scope global dynamic mngtmpaddr proto kernel_ra
       valid_lft 86399sec preferred_lft 14399sec
default via fe80::c8a1:4ff:fe2b:9e01 dev eth0 proto ra metric 1024 expires 27sec hoplimit 64 pref medium
```

`proto kernel_ra` and `proto ra` say "learned from a Router Advertisement". `mngtmpaddr`
means temporary addresses are derived from it when `use_tempaddr` is on. The default
route expires after the router lifetime, which radvd sets to 3 × `MaxRtrAdvInterval`
(30 seconds here); each new RA resets it.

> [!warning] A host that forwards ignores RAs
> When `forwarding=1` on an interface, the kernel treats the host as a router and
> **ignores RAs** unless `accept_ra=2`. A Docker or Kubernetes host that turned on
> forwarding loses its IPv6 default route at the next expiry. See
> [[networking/ipv6/routing]].

## A router with dnsmasq

dnsmasq can send RAs and run DHCPv6 in the same daemon. `constructor:` builds the range
from the prefix already on the interface:

```text
interface=lan0
enable-ra
# SLAAC for addresses, stateless DHCPv6 for DNS (RA flags: O=1, A=1)
dhcp-range=::,constructor:lan0,ra-stateless,64,12h
dhcp-option=option6:dns-server,[2001:db8:1:1::53]
```

Other modes for `dhcp-range`:

| Mode | RA flags | Addresses from |
| --- | --- | --- |
| `ra-only` | M=0 O=0 A=1 | SLAAC only |
| `slaac` | M=1 A=1 | SLAAC and DHCPv6 |
| `ra-stateless` | O=1 A=1 | SLAAC, DNS from DHCPv6 |
| `::100,::1ff,constructor:lan0,64,12h` | M=1 A=0 | DHCPv6 only (stateful) |

Check a config before you start it with `dnsmasq --test -C dnsmasq.conf`.

## DHCPv6

DHCPv6 (RFC 8415) works differently from DHCPv4:

- the client finds servers through the multicast group `ff02::1:2`, on UDP ports 546
  (client) and 547 (server);
- clients are identified by a **DUID**, not by the MAC. A reinstalled host gets a new
  DUID, and a new lease, unless you pin it;
- it **never** gives a default route: that always comes from an RA, so you need RAs even
  with DHCPv6;
- Android has no stateful DHCPv6 client. A network with M=1 and no SLAAC prefix leaves
  Android phones without IPv6.

### Prefix delegation (DHCPv6-PD)

This is how a home router gets a whole prefix from the ISP, not just one address:

```mermaid
sequenceDiagram
    participant ISP as ISP router
    participant CPE as Home router
    participant LAN as LAN hosts
    CPE->>ISP: DHCPv6 Solicit, IA_PD "give me a prefix"
    ISP->>CPE: Reply: 2001:db8:ab00::/56
    CPE->>CPE: split: 2001:db8:ab00:1::/64 for LAN, :2:: for guest Wi-Fi...
    CPE->>LAN: RA with 2001:db8:ab00:1::/64
```

The WAN link itself often uses only link-local addresses. When the ISP changes the
delegated prefix, every LAN address changes: that is a reason to use ULA or names (not
global addresses) for internal services.

## Client side on Linux

| Tool | Setting |
| --- | --- |
| kernel | `net.ipv6.conf.<if>.accept_ra` (0 off, 1 on unless forwarding, 2 always), `autoconf` (SLAAC on or off) |
| NetworkManager | `nmcli con mod eth0 ipv6.method auto` (SLAAC + DHCPv6 as the RA says), `manual`, `dhcp`, `link-local`, `disabled` |
| systemd-networkd | `[Network] IPv6AcceptRA=yes`, `DHCP=ipv6` |

NetworkManager and systemd-networkd handle RAs in user space and set the kernel's
`accept_ra` to 0 on the interfaces they manage. Seeing `accept_ra=0` there is normal.

## Where next

- [[networking/ipv6/routing]] — routes beyond the default one.
- [[networking/ipv6/lab]] — build this in network namespaces and watch the messages.
- [[networking/ipv6/advanced]] — rogue RAs and RA Guard.

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
