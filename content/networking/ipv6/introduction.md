---
title: IPv6 basics
description: Why IPv6 exists, how an address is written and shortened, the address types and scopes, and the prefixes you will meet every day
tags: [networking, ipv6]
type: concept
status: complete
---

# IPv6 basics

> [!note] Not tested locally
> A concept note: it has no commands or configuration to run. The notation rules are
> checked in [[networking/ipv6/addressing-and-subnets]].

IPv4 has 2^32 addresses, about 4.3 billion. They ran out: the last free blocks were
handed to the regional registries between 2011 and 2019. NAT kept IPv4 alive, but NAT
breaks end-to-end connectivity and adds state in the middle of the network.

IPv6 (RFC 8200) fixes the size problem with **128-bit addresses**: 2^128, about
3.4 × 10^38. The goal is not "more addresses for each host". The goal is enough
addresses that you never need to save them: every LAN gets 2^64 addresses, and NAT is no
longer needed.

IPv6 is not "IPv4 with longer addresses". The address change was used to clean up other
things: no broadcast, no ARP, automatic configuration, a simpler header. See
[[networking/ipv6/differences-from-ipv4]] for the full list.

## Writing an address

An address is 128 bits, written as **8 groups of 16 bits**, in hexadecimal, separated by
colons. Each group is called a *hextet* (4 hex digits).

```text
2001:0db8:0000:0000:0000:ff00:0042:8329
```

Two rules make it shorter:

1. **Drop leading zeros** in each group: `0db8` becomes `db8`, `0000` becomes `0`.
2. **Replace one run of zero groups** with `::`. Only once in an address, or it would be
   ambiguous.

```text
2001:0db8:0000:0000:0000:ff00:0042:8329   full form
2001:db8:0:0:0:ff00:42:8329               rule 1
2001:db8::ff00:42:8329                    rule 1 + rule 2
```

More examples:

| Full | Short |
| --- | --- |
| `0000:0000:0000:0000:0000:0000:0000:0001` | `::1` (loopback) |
| `0000:0000:0000:0000:0000:0000:0000:0000` | `::` (unspecified, like `0.0.0.0`) |
| `fe80:0000:0000:0000:0211:22ff:fe33:4455` | `fe80::211:22ff:fe33:4455` |
| `2001:0db8:0000:0001:0000:0000:0000:0001` | `2001:db8:0:1::1` |

### The canonical form (RFC 5952)

Many short forms are valid for the same address. RFC 5952 picks one, so logs, configs and
string comparisons agree:

- lowercase hex (`2001:db8::a`, not `2001:DB8::A`);
- no leading zeros;
- `::` replaces the **longest** run of zero groups; on a tie, the **first** one;
- `::` is never used for a single zero group (`2001:db8:0:1:1:1:1:1`, not `2001:db8::1:1:1:1:1`).

Tools print this form. Write it this way in docs and configs too, so `grep` finds what
you expect.

## Prefixes

There is no netmask notation like `255.255.255.0`. You always write a **prefix length**,
as in IPv4 CIDR:

```text
2001:db8:abcd:12::1/64
└──── prefix ────┘└ interface ID ┘
     64 bits          64 bits
```

- The first part is the **network prefix** (the subnet).
- The rest is the **interface ID** (the host part).

A normal LAN is always a **/64**: 64 bits of network, 64 bits of interface ID. Automatic
configuration (SLAAC) depends on it. See [[networking/ipv6/addressing-and-subnets]].

## No broadcast

IPv6 has no broadcast address. What IPv4 did with broadcast (ARP, DHCP discover) is done
with **multicast** to a specific group. Only the hosts that joined the group process the
packet. The closest thing to "all hosts" is the all-nodes multicast group `ff02::1`.

## Address types

There are three kinds of address:

| Kind | Meaning |
| --- | --- |
| **Unicast** | one interface |
| **Multicast** | a group of interfaces; a packet goes to all members |
| **Anycast** | a group of interfaces; a packet goes to the *nearest* one. It looks like a unicast address; the routing makes it anycast |

### The unicast types you meet

| Type | Prefix | Like in IPv4 | Use |
| --- | --- | --- | --- |
| **Global unicast (GUA)** | `2000::/3` (today mostly `2xxx:` and `3xxx:`) | public address | reachable on the Internet |
| **Unique local (ULA)** | `fc00::/7`, in practice `fd00::/8` | `10/8`, `172.16/12`, `192.168/16` | internal only, never routed on the Internet |
| **Link-local** | `fe80::/10` (used as `fe80::/64`) | `169.254/16`, but always present | only on one link; never routed |
| **Loopback** | `::1/128` | `127.0.0.1` | the host itself |
| **Unspecified** | `::/128` | `0.0.0.0` | "no address yet", or "all addresses" when binding |
| **IPv4-mapped** | `::ffff:0:0/96` | — | an IPv4 address inside an IPv6 socket API: `::ffff:192.0.2.1` |
| **Documentation** | `2001:db8::/32` and `3fff::/20` | `192.0.2.0/24` | examples. Never configure them on a real network |

Every IPv6 interface has a **link-local address**, even with no router and no DHCP. The
kernel creates it when the interface goes up. Routing protocols and Neighbor Discovery use
it, and routers announce their link-local address as the default gateway.

An interface usually has **several addresses at once**: a link-local, one or more global,
maybe a ULA, maybe temporary privacy addresses. This is normal, not a misconfiguration.

### Multicast

Multicast addresses start with `ff`. The 4th hex digit is the **scope**:

```text
ff02::1
││└ scope: 2 = link-local
│└─ flags
└── ff = multicast
```

| Scope | Value | Reach |
| --- | --- | --- |
| interface-local | `ff01::` | the host only |
| link-local | `ff02::` | one link (the most common) |
| site-local | `ff05::` | the site |
| global | `ff0e::` | the Internet |

Groups you will see in captures:

| Group | Members |
| --- | --- |
| `ff02::1` | all nodes on the link |
| `ff02::2` | all routers on the link |
| `ff02::1:ff00:0/104` | solicited-node groups, used by Neighbor Discovery instead of ARP |
| `ff02::5`, `ff02::6` | OSPFv3 routers |
| `ff02::1:2` | DHCPv6 servers and relays |
| `ff02::fb` | mDNS |

## Zone IDs: `fe80::1%eth0`

Every interface has an address in `fe80::/64`. So `fe80::1` on `eth0` and `fe80::1` on
`eth1` can be two different hosts. A link-local address alone does not say which
interface to use.

The **zone ID** fixes that: you add `%` and the interface name.

```text
ping fe80::1%eth0
ssh admin@fe80::1%eth1
```

Without it, the command fails or uses the wrong interface. In URLs the `%` is written
`%25`: `http://[fe80::1%25eth0]/`.

## Scope: which address does a host use?

When a host has several addresses, it picks the source address with the rules of
RFC 6724: same scope as the destination, prefer non-deprecated, prefer the longest
matching prefix, and so on. For a global destination it uses a global address, for a
link-local destination a link-local one.

The same RFC also decides which **destination** to try first when DNS returns both an
IPv6 and an IPv4 address. By default IPv6 wins. On Linux, `/etc/gai.conf` changes that
order.

## Where next

1. [[networking/ipv6/differences-from-ipv4]] — what changes for someone who knows IPv4.
2. [[networking/ipv6/addressing-and-subnets]] — prefix sizes and subnet planning.
3. [[networking/ipv6/neighbor-discovery-and-autoconfig]] — how hosts find routers and
   get addresses.

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
