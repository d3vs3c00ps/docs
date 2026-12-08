---
title: IPv6 for IPv4 people
description: What changes when you know IPv4 — the header, NDP instead of ARP, SLAAC instead of DHCP, no NAT, no broadcast, fragmentation and ICMPv6 — and the IPv4 habits that break IPv6
tags: [networking, ipv6, ipv4]
type: concept
status: complete
---

# IPv6 for IPv4 people

> [!note] Not tested locally
> A concept note: it has no commands or configuration to run. Each behaviour here is
> tested in the note that explains it in detail.

The concepts you know still apply: subnets, routing tables, longest prefix match, TCP and
UDP ports, DNS. What changes is the machinery around them. This note maps the IPv4 world
to the IPv6 one.

## The mapping

| IPv4 | IPv6 | Detail in |
| --- | --- | --- |
| 32-bit address, dotted decimal | 128-bit address, hex with colons | [[networking/ipv6/introduction]] |
| netmask or CIDR, any length | prefix length; a LAN is always `/64` | [[networking/ipv6/addressing-and-subnets]] |
| ARP | Neighbor Discovery (NDP), inside ICMPv6 | [[networking/ipv6/neighbor-discovery-and-autoconfig]] |
| broadcast | multicast (`ff02::1` all nodes, solicited-node groups) | [[networking/ipv6/introduction]] |
| DHCP | SLAAC, and/or DHCPv6 | [[networking/ipv6/neighbor-discovery-and-autoconfig]] |
| default gateway from DHCP | default gateway from Router Advertisements | [[networking/ipv6/neighbor-discovery-and-autoconfig]] |
| gateway is a global IP | gateway is usually the router's **link-local** address | [[networking/ipv6/routing]] |
| one address per interface (usually) | several: link-local, global, ULA, temporary | [[networking/ipv6/introduction]] |
| private ranges + NAT | global addresses + a stateful firewall; ULA for internal only | this note |
| `169.254/16` only when DHCP fails | link-local `fe80::/10` always present | [[networking/ipv6/introduction]] |
| routers fragment packets | only the source fragments; routers drop and send "Packet Too Big" | [[networking/ipv6/advanced]] |
| ICMP is optional, often blocked | ICMPv6 is required; blocking it breaks the network | [[networking/ipv6/advanced]] |
| `A` record, `in-addr.arpa` | `AAAA` record, `ip6.arpa` | [[networking/ipv6/tooling]] |
| `iptables` | `ip6tables`, or one `nft` table of family `inet` | [[networking/nftables]] |
| minimum MTU 576 (68 per link) | minimum MTU 1280 | [[networking/ipv6/advanced]] |
| OSPFv2, RIPv2, BGP | OSPFv3, RIPng, MP-BGP | [[networking/ipv6/routing]] |

## The header

```mermaid
flowchart LR
    subgraph v6["IPv6 header: fixed 40 bytes"]
        A["Version"] --- B["Traffic class"] --- C["Flow label"]
        D["Payload length"] --- E["Next header"] --- F["Hop limit"]
        G["Source address (128 bits)"]
        H["Destination address (128 bits)"]
    end
```

Compared to IPv4:

| IPv4 field | In IPv6 |
| --- | --- |
| Header length, options | gone: fixed 40 bytes. Options moved to **extension headers**, chained with *Next header* |
| TTL | renamed **Hop limit**, same job |
| Protocol | renamed **Next header**: points to TCP (6), UDP (17), ICMPv6 (58) or an extension header |
| ToS / DSCP | **Traffic class**, same DSCP bits |
| Identification, flags, fragment offset | gone: moved to the Fragment extension header, used only by the source |
| Header checksum | gone: link layers and TCP/UDP already check errors. The UDP checksum becomes **mandatory** |
| — | **Flow label**: 20 bits to mark packets of one flow, used for load balancing (ECMP) |

A fixed header is faster to parse for routers. The cost is that firewalls must walk the
extension header chain to find the TCP or UDP header. See [[networking/ipv6/advanced]].

## No NAT, and why that is fine

In IPv4, NAT does two things people mix up:

1. **saves addresses**: many hosts behind one public IP;
2. **blocks inbound connections**, as a side effect: no mapping, no way in.

IPv6 does not need (1). For (2), the thing that actually protects you is the **stateful
firewall** that NAT always came with: "allow established and related, drop new inbound".
Every home router with IPv6 does exactly that by default. You get the same protection,
and no port forwarding, no hairpin NAT, no broken protocols (SIP, FTP, IPsec).

NAT66 and NPTv6 (prefix translation, RFC 6296) exist, but they are for special cases such
as multihoming without your own prefix. Do not use them "for security".

> [!warning] Every host is reachable if the firewall allows it
> A host with a global address and no firewall on the path is reachable from the whole
> Internet. With IPv4 NAT, a forgotten service on a laptop was hidden. With IPv6 it is
> not. Check that the border firewall drops new inbound connections, and that hosts run
> their own firewall.

## Addresses come from the router, not from a server

In IPv4 a DHCP server gives each host an address, a mask, a gateway and DNS servers.

In IPv6 the **router** sends Router Advertisements (RA) on the link. An RA says: "here is
the prefix `2001:db8:1:2::/64`, I am a default router, here are the DNS servers". Each
host builds its own address from the prefix: this is **SLAAC** (Stateless Address
Autoconfiguration). No server keeps a lease table.

DHCPv6 exists, but:

- it does **not** give a default gateway: that always comes from RAs;
- Android does not support stateful DHCPv6 (address assignment);
- RA flags tell hosts whether to use it.

## Neighbor Discovery instead of ARP

ARP is a separate protocol on top of Ethernet that broadcasts "who has 192.0.2.1?".
IPv6 does this with ICMPv6 messages (NDP):

- **Neighbor Solicitation** sent to a *solicited-node multicast* group, not to everyone;
- **Neighbor Advertisement** as the answer.

NDP also does router discovery, duplicate address detection and redirects. On Linux, the
neighbour table is the same: `ip -6 neigh` instead of `ip -4 neigh` (or `arp -n`).

## Habits that break IPv6

| IPv4 habit | Why it breaks IPv6 |
| --- | --- |
| "block all ICMP" | NDP, Path MTU Discovery and router discovery are ICMPv6. Blocking them breaks address resolution and causes black holes |
| "use a /24-like subnet, say /120, to save addresses" | SLAAC needs a /64. Smaller LANs break autoconfiguration and some OSes |
| "disable IPv6 if not used" | Many systems expect `::1` to exist. Disabling it breaks local services in surprising ways. Leave it on, firewall it |
| "the gateway is `x.x.x.1`" | the gateway is a link-local `fe80::` address learned from an RA |
| "one IP per server, put it in the firewall rule" | hosts also have temporary addresses that change; servers should use a static or stable address, clients will move |
| "NAT is my firewall" | there is no NAT; configure the firewall explicitly, for both families |
| "write `192.0.2.1:80` in URLs" | IPv6 needs brackets: `[2001:db8::1]:80` |
| "my firewall rules cover the host" | iptables rules do not apply to IPv6. Use ip6tables too, or an nftables `inet` table |

## Dual stack is the normal state

Today most networks run **both** protocols on the same hosts (dual stack). Clients try
IPv6 first and fall back to IPv4 quickly (Happy Eyeballs, RFC 8305). This hides IPv6
problems: a broken IPv6 path only adds a small delay. See
[[networking/ipv6/troubleshooting]] and [[networking/ipv6/transition]].

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
