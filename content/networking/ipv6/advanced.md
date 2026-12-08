---
title: IPv6 advanced topics
description: Extension headers, the flow label, Path MTU Discovery and the 1280-byte minimum, multicast and MLD, anycast, the IPv6-specific attacks (rogue RA, NDP exhaustion, mitm6) and a host firewall that lets the right ICMPv6 through
tags: [networking, ipv6, security, firewall, nftables, icmpv6, mtu]
type: reference
status: complete
---

# IPv6 advanced topics

Read [[networking/ipv6/differences-from-ipv4]] and
[[networking/ipv6/neighbor-discovery-and-autoconfig]] first.

## Extension headers

The IPv6 header is fixed at 40 bytes. Anything optional goes in **extension headers**,
chained one after another with the *Next header* field. The last one points to the
upper layer:

```mermaid
flowchart LR
    A["IPv6 header<br/>next = 0"] --> B["Hop-by-hop<br/>next = 44"] --> C["Fragment<br/>next = 6"] --> D["TCP header"] --> E["data"]
```

| Header | Next header value | Use |
| --- | --- | --- |
| Hop-by-Hop Options | 0 | read by every router: Router Alert (MLD), Jumbo payload. Must come first |
| Routing | 43 | source routing. Type 0 is banned (RFC 5095, traffic amplification); type 4 is Segment Routing (SRv6) |
| Fragment | 44 | added by the source when it fragments |
| Destination Options | 60 | read only by the destination |
| ESP / AH | 50 / 51 | IPsec |
| No next header | 59 | nothing follows |

What this means in practice:

- **Many networks drop packets with extension headers** (measured in RFC 7872), mostly
  Hop-by-Hop and Fragment. Do not design anything that depends on them crossing the
  Internet.
- A firewall must walk the whole chain to find the port. In nftables, match the
  transport with `meta l4proto tcp`, not `ip6 nexthdr tcp`: `ip6 nexthdr` is only the
  **first** next header, so a packet with any extension header would not match.
- The first fragment must contain the whole header chain (RFC 7112), and overlapping
  fragments are forbidden (RFC 5722). These rules exist to stop firewall evasion.

## Flow label

20 bits in the header, set by the source, the same for all packets of a flow. Routers and
load balancers can hash on (source, destination, flow label) without parsing extension
headers or TCP ports. Linux sets it by default (`net.ipv6.auto_flowlabels`).

## Fragmentation and Path MTU Discovery

IPv4 routers fragment packets that are too big for the next link. **IPv6 routers never
fragment.** They drop the packet and send back ICMPv6 **Packet Too Big** (type 2) with
the next link's MTU. The source then lowers its packet size for that destination. This
is **Path MTU Discovery** (RFC 8201), and it is mandatory.

```mermaid
sequenceDiagram
    participant A as Host A
    participant R as Router (next link MTU 1280)
    participant B as Host B
    A->>R: 1500-byte packet
    R->>A: ICMPv6 Packet Too Big, MTU 1280
    A->>R: 1280-byte packets
    R->>B: forwarded
```

- Every IPv6 link must carry at least **1280 bytes**. A host can always send 1280-byte
  packets and never worry.
- Only the source can fragment (with the Fragment header), and most applications avoid
  it. TCP adjusts its MSS instead.
- **If Packet Too Big is blocked, big packets disappear.** Small packets work (ping, the
  TCP handshake, an SSH login), large ones hang (`scp`, a web page with images, TLS with
  a large certificate). This is the PMTU black hole. See
  [[networking/ipv6/troubleshooting]].
- Tunnels lower the MTU: 6in4 takes 20 bytes (1480), WireGuard over IPv6 takes 80.

The kernel caches the learned MTU per destination. You see it in `ip -6 route get`:

```text
2001:db8:1:2::10 from :: via fe80::1 dev eth0 src 2001:db8:1:1::10 metric 1024 expires 599sec mtu 1280 pref medium
```

## Multicast and MLD

Multicast replaces broadcast, so it is not optional: NDP itself depends on it.

- Hosts announce which groups they want with **MLD** (Multicast Listener Discovery,
  ICMPv6 types 130, 131, 143), the IPv6 version of IGMP. MLDv2 is like IGMPv3.
- Switches with **MLD snooping** send each multicast frame only to the ports that asked.
  Without snooping they flood it like broadcast, which still works.
- A switch with buggy MLD snooping can drop solicited-node multicast, so NDP fails and
  hosts lose each other after a while. If IPv6 neighbours disappear at random, try
  turning MLD snooping off on the switch.

```bash
ip -6 maddr show dev eth0
```

lists the groups an interface has joined: `ff02::1`, the solicited-node group of each
address, and more.

## Anycast

An anycast address is a normal unicast address announced from several places. The
routing sends each packet to the nearest one. There is no special prefix.

- Public DNS resolvers and root servers use it, with the same prefix announced by BGP
  from many sites.
- Every router has the **subnet-router anycast** address of each of its /64 subnets
  (the prefix with an all-zeros interface ID, for example `2001:db8:1:1::`), so never
  give that address to a host.

## Security

IPv6 does not make the network more or less secure, but the attacks are different from
the IPv4 ones you know.

### IPv6 is already running on your "IPv4-only" network

Every modern OS has IPv6 on by default. It configures itself from **any** RA it hears,
and prefers IPv6 over IPv4. So on a network where nobody configured IPv6:

- an attacker sends RAs or answers DHCPv6, and becomes the hosts' IPv6 router and DNS
  server. The `mitm6` tool does this against Windows domains, then relays NTLM
  authentication;
- traffic moves to IPv6, where there may be no firewall rules and no monitoring.

Defend by taking ownership of IPv6 on the LAN: RA Guard and DHCPv6 Guard on the
switches, monitoring for unexpected RAs, and firewall rules for both families. Do not
just disable IPv6 on hosts: Microsoft does not test Windows with IPv6 disabled (it
advises "prefer IPv4" instead), and it hides the problem instead of fixing it.

### Rogue Router Advertisements

A misconfigured device (a laptop sharing its connection, a test VM) or an attacker sends
RAs with its own prefix or as a default router. Hosts follow it.

- **RA Guard** (RFC 6105) on the access switch: only ports facing real routers may send
  RAs.
- On a Linux host, drop RAs that do not come from the router's known link-local address.
- `radvdump` and `tcpdump 'icmp6 and ip6[40] == 134'` show who is sending RAs.

### NDP spoofing

The IPv6 version of ARP spoofing: a node answers NS for an address it does not own. The
same switch features help (ND inspection, SAVI, RFC 7039). SEND (Secure Neighbor
Discovery, RFC 3971) solves it with cryptography but almost nobody implemented it.

### NDP cache exhaustion

A /64 has 2^64 addresses. An attacker scans `2001:db8:1:1::1`, `::2`, `::3`... from the
Internet. For each one, the router sends an NS and keeps an `INCOMPLETE` neighbour entry.
The neighbour table fills, and real hosts cannot be resolved. Mitigations:

- `/127` on point-to-point links (nothing to scan);
- ACLs at the border that allow only real servers in server subnets;
- kernel limits (`net.ipv6.neigh.default.gc_thresh1/2/3`) and router vendor knobs.

### Scanning

Brute-force scanning a /64 is impossible. Attackers find addresses in other ways: DNS
(including zone walking and Certificate Transparency logs), easy addresses (`::1`,
`::10`, `::53`), EUI-64 addresses derived from known MAC vendors, and logs from servers
the hosts talked to. Do not count on "nobody will find it".

### Privacy

EUI-64 addresses contain the MAC, so a laptop is trackable across networks. Stable-privacy
addresses (RFC 7217) and temporary addresses (RFC 8981) fix this, and are the default on
current systems. See [[networking/ipv6/addressing-and-subnets]].

### Tunnels that bypass the firewall

Automatic tunnels (6to4, Teredo, ISATAP) can carry IPv6 through an IPv4 firewall that
does not understand them. If you do not use them, block IP protocol 41 and UDP 3544 at
the border. See [[networking/ipv6/transition]].

## A host firewall that keeps IPv6 working

Do not block ICMPv6. RFC 4890 lists what must pass. This nftables table (family `inet`,
so it covers IPv4 too) is a default-deny host firewall that keeps NDP, PMTUD and
diagnostics working:

```text
table inet filter {
  chain input {
    type filter hook input priority filter; policy drop;
    ct state established,related accept
    ct state invalid drop
    iif lo accept

    # Neighbor Discovery: only valid with hop limit 255 (sent on this link)
    icmpv6 type { nd-router-solicit, nd-router-advert, nd-neighbor-solicit, nd-neighbor-advert } ip6 hoplimit 255 accept
    # Multicast Listener Discovery, from link-local sources only
    ip6 saddr fe80::/10 icmpv6 type { mld-listener-query, mld-listener-report, mld2-listener-report } accept
    # Errors that PMTUD and traceroute need
    icmpv6 type { destination-unreachable, packet-too-big, time-exceeded, parameter-problem } accept
    icmpv6 type echo-request limit rate 10/second accept
    icmp type echo-request limit rate 10/second accept
    # DHCPv6 replies to this host as a client
    ip6 saddr fe80::/10 udp sport 547 udp dport 546 accept

    meta l4proto tcp tcp dport 22 accept
  }
}
```

On a router, the `forward` chain needs the four ICMPv6 error types and echo, but never
NDP (it is link-local and is never forwarded). See [[networking/nftables]] for the rest
of the syntax and [[networking/iptables]] if you still use `ip6tables`.

## Where next

- [[networking/ipv6/troubleshooting]] — PMTU black holes and RA problems in practice.
- [[networking/ipv6/tips]] — the sysctls and special prefixes in one place.

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
