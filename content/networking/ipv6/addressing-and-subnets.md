---
title: IPv6 addressing and subnets
description: Prefix sizes from /32 to /128, why every LAN is a /64, planning subnets on nibble boundaries, interface IDs (EUI-64, stable-privacy, temporary) and generating a ULA prefix
tags: [networking, ipv6, subnetting]
type: reference
status: complete
---

# IPv6 addressing and subnets

In IPv4 you save addresses: a /29 here, a /30 there. In IPv6 you do not. Subnetting is
about a **clean, readable plan**, not about saving space.

## Check the notation

Python's `ipaddress` module (always installed) prints the canonical short form (RFC
5952) and the full form:

```bash
python3 -c '
import ipaddress
a = ipaddress.ip_address("2001:0DB8:0:0:0:ff00:0042:8329")
print(a.compressed)
print(a.exploded)
print(ipaddress.ip_address("2001:db8:0:1:1:1:1:1").compressed)
print(ipaddress.ip_address("2001:db8::1").reverse_pointer)
'
```

```text
2001:db8::ff00:42:8329
2001:0db8:0000:0000:0000:ff00:0042:8329
2001:db8:0:1:1:1:1:1
1.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.0.8.b.d.0.1.0.0.2.ip6.arpa
```

The third line shows the rule that `::` never replaces a single zero group. The last line
is the reverse DNS name: one label per **nibble** (4 bits), in reverse order.

## The sizes you get

| Prefix | Who gets it | Contains |
| --- | --- | --- |
| `/32` | an ISP or a large organisation, from a registry (RIPE, ARIN…) | 65,536 × /48 |
| `/48` | a site: a company, a data centre, often a business customer | 65,536 × /64 |
| `/56` | a home or small office (common ISP default) | 256 × /64 |
| `/60` | some ISPs, for homes (stingy) | 16 × /64 |
| `/64` | **one LAN, one VLAN, one subnet** | 2^64 addresses |
| `/127` | a point-to-point link between two routers (RFC 6164) | 2 addresses |
| `/128` | a single address: a loopback, a service IP | 1 address |

Rule of thumb: count subnets, not hosts. A /56 is 256 LANs, a /48 is 65,536.

## Why a LAN is always /64

- **SLAAC** builds a 64-bit interface ID and appends it to a 64-bit prefix. On a /65 or
  smaller, hosts cannot autoconfigure. See
  [[networking/ipv6/neighbor-discovery-and-autoconfig]].
- Privacy addresses, stable-privacy addresses and some Android/iOS behaviour assume /64.
- There is no saving to make: a /64 is the smallest unit you plan with.

Exceptions: `/127` on router-to-router links (to avoid the NDP exhaustion problem, see
[[networking/ipv6/advanced]]), and `/128` for loopbacks. Reserve a whole /64 for each
point-to-point link in the plan anyway, and configure the /127 inside it. Renumbering
later is easier.

## Plan on nibble boundaries

A hex digit is 4 bits (a nibble). If every split in the plan is a multiple of 4 bits
(/48, /52, /56, /60, /64), each level is **one hex digit**, and you can read the plan
from the address itself.

Example: a site gets `2001:db8:abcd::/48`. The 4th group (16 bits, `/48` to `/64`) holds
the plan:

```text
2001:db8:abcd: B F VV ::/64
               │ │ └┴── VLAN, 00-ff   (8 bits)
               │ └───── floor, 0-f    (4 bits)
               └─────── building, 0-f (4 bits)
```

- `2001:db8:abcd:1205::/64` = building 1, floor 2, VLAN 05.
- `2001:db8:abcd:1000::/52` = all of building 1.
- `2001:db8:abcd:1200::/56` = building 1, floor 2: one firewall rule, one route.

Python lists the subnets of a prefix:

```bash
python3 - <<'EOF'
import ipaddress
site = ipaddress.ip_network("2001:db8:abcd::/48")
for i, net in enumerate(site.subnets(new_prefix=52)):
    if i == 3:
        break
    print(net)
print(ipaddress.ip_address("2001:db8:abcd:1205::10") in ipaddress.ip_network("2001:db8:abcd:1200::/56"))
EOF
```

```text
2001:db8:abcd::/52
2001:db8:abcd:1000::/52
2001:db8:abcd:2000::/52
True
```

A common simpler plan: use the 4th group as the **VLAN ID** in hex or in decimal digits
(VLAN 120 → `2001:db8:abcd:120::/64`). People read it at once.

> [!tip] Keep room
> Do not hand out all 16 values of a nibble on day one. Leave gaps for growth, and keep
> one block for infrastructure (loopbacks, point-to-point links).

## Unique local addresses (ULA)

ULAs (`fd00::/8`) are for internal traffic that must never leave the site: a lab, a
cluster network, a stable internal address that does not change when the ISP prefix
changes.

The 40 bits after `fd` must be **random** (RFC 4193). Do not use `fd00::/48`: if two
networks merge or connect over a VPN, random prefixes do not collide.

```bash
python3 -c 'import secrets; g = secrets.token_hex(5); print(f"fd{g[:2]}:{g[2:6]}:{g[6:]}::/48")'
```

The output looks like `fd3c:91e2:4b07::/48`. Subnet it like a global /48.

A host can have a ULA and a global address on the same interface. It uses the ULA for
ULA destinations and the global address for the Internet (RFC 6724 source selection).

## Interface IDs

The low 64 bits of an address identify the interface. They come from one of these:

| Method | Looks like | Use |
| --- | --- | --- |
| **Manual** | `2001:db8:1:2::10` | servers, routers, anything in DNS |
| **EUI-64** (from the MAC) | `…:5054:ff:fe12:3456` | old default; leaks the MAC everywhere |
| **Stable-privacy** (RFC 7217) | random-looking, stable per network | the default on most modern systems for the main address |
| **Temporary** (RFC 8981) | random, changes every day | outgoing client connections, for privacy |
| **DHCPv6** | whatever the server assigns | managed networks |

### EUI-64

Take the 48-bit MAC, insert `ff:fe` in the middle, and flip the 7th bit (the
universal/local bit) of the first byte:

```text
MAC          52:54:00:12:34:56
insert fffe  52:54:00:ff:fe:12:34:56
flip bit 7   50:54:00:ff:fe:12:34:56    (0x52 xor 0x02 = 0x50)
interface ID 5054:00ff:fe12:3456  ->  5054:ff:fe12:3456
```

Linux chooses the method per interface with `addr_gen_mode`. Set it **before** the
interface goes up:

```bash
ip link add v0 type veth peer name v1
ip link set v0 address 52:54:00:12:34:56
sysctl -w net.ipv6.conf.v0.addr_gen_mode=0
ip link set v1 up
ip link set v0 up
ip -6 addr show dev v0 scope link
```

```text
    inet6 fe80::5054:ff:fe12:3456/64 scope link proto kernel_ll
```

| `addr_gen_mode` | Method |
| --- | --- |
| `0` | EUI-64 |
| `1` | none: no automatic link-local address |
| `2` | stable-privacy, from `stable_secret` |
| `3` | stable-privacy with a random secret |

NetworkManager and systemd-networkd set stable-privacy themselves
(`ipv6.addr-gen-mode=stable-privacy` in NetworkManager).

### Temporary addresses

With `use_tempaddr=2`, the kernel adds a random temporary address next to each SLAAC
address and **prefers it for outgoing connections**. It changes every day; old ones stay
until their connections end.

```bash
sysctl -w net.ipv6.conf.eth0.use_tempaddr=2
```

They appear as `temporary` in `ip -6 addr`. A server should not depend on them: give it
a manual or stable address and put that in DNS and firewall rules.

## Where next

- [[networking/ipv6/neighbor-discovery-and-autoconfig]] — how a host gets these addresses.
- [[networking/ipv6/routing]] — routing between subnets.
- [[networking/ipv6/tooling]] — `sipcalc` and `ipv6calc` for subnet maths.

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
