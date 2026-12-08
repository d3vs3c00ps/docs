---
title: IPv6 tooling
description: The commands for IPv6 work — ip, ping, tracepath, mtr, ss, tcpdump and Wireshark filters for NDP, rdisc6 and ndisc6, radvdump, dig, curl, nmap, ipv6calc, sipcalc and scapy
tags: [networking, ipv6, tools, tcpdump, dig, nmap]
type: reference
status: complete
---

# IPv6 tooling

Most IPv4 tools handle IPv6 with a `-6` flag. A few tools exist only for IPv6
(`ndisc6`, `rdisc6`, `radvdump`, `ipv6calc`).

| Tool | Package (openSUSE / Debian) | Use |
| --- | --- | --- |
| `ip` | `iproute2` | addresses, routes, neighbours |
| `ping`, `tracepath` | `iputils` / `iputils-ping`, `iputils-tracepath` | reachability, path MTU |
| `traceroute`, `mtr` | `traceroute`, `mtr` | the path, loss per hop |
| `ss` | `iproute2` | sockets |
| `tcpdump` | `tcpdump` | capture |
| `dig` | `bind-utils` / `dnsutils` | DNS |
| `curl` | `curl` | HTTP over one family |
| `radvdump` | `radvd` | decode RAs |
| `rdisc6`, `ndisc6`, `rltraceroute6` | `ndisc6` | send RS and NS by hand |
| `ipv6calc`, `sipcalc` | `ipv6calc`, `sipcalc` | address maths |
| `nmap` | `nmap` | scanning |
| scapy | `python3-scapy` | build any packet |

`ndisc6`, `ipv6calc`, `sipcalc`, `nmap` and scapy are not in openSUSE Leap 16's main
repository. They are in Debian, Fedora, Homebrew and nixpkgs (`nix shell
nixpkgs#ndisc6`).

## `ip`

```bash
ip -6 addr show                      # all IPv6 addresses
ip -6 addr show scope global         # without link-local
ip -6 route show                     # main table
ip -6 route get 2001:db8:1:2::10     # route, next hop and source for one destination
ip -6 neigh show                     # the neighbour cache (IPv6 "ARP table")
ip -6 maddr show                     # multicast groups joined
ip -br -6 addr                       # one line per interface
```

## `ping` and `tracepath`

iputils `ping` takes IPv6 addresses directly; `-6` forces IPv6 when you give a name.
`ping6` is an old alias.

```bash
ping -6 -c 3 ::1
ping -6 -c 2 ff02::1%eth0            # all-nodes multicast: every host on the link answers
ping -6 -c 2 -M do -s 1452 ::1       # no fragmentation, 1452 + 48 bytes of headers = 1500
tracepath -6 -n ::1                  # path and path MTU (pmtu), no root needed
```

`ping ff02::1%eth0` is the quickest way to list the IPv6 hosts on a LAN: each one
answers from its link-local address. Then `ip -6 neigh` shows them with their MACs.

## `traceroute` and `mtr`

```bash
traceroute -6 -n 2001:db8:1:2::10
mtr -6 -n -r -c 5 2001:db8:1:2::10   # report mode, 5 cycles per hop
```

## `ss`

```bash
ss -6 -tln                           # IPv6 TCP listeners
ss -tlnp                             # all listeners, with the process
```

How to read the local address column:

| Shown | Socket |
| --- | --- |
| `0.0.0.0:80` | IPv4 only |
| `*:80` | bound to `::`, takes IPv4 and IPv6 (IPv4 peers appear as `::ffff:192.0.2.1`) |
| `[::]:80` | bound to `::` with `IPV6_V6ONLY`, or `net.ipv6.bindv6only=1`: IPv6 only |
| `[2001:db8::10]:80` | one IPv6 address |

## `tcpdump`

| Filter | Captures |
| --- | --- |
| `ip6` | all IPv6 |
| `icmp6` | all ICMPv6 (NDP, ping, errors, MLD) |
| `icmp6 and ip6[40] == 134` | Router Advertisements |
| `icmp6 and ip6[40] == 133` | Router Solicitations |
| `icmp6 and (ip6[40] == 135 or ip6[40] == 136)` | NS and NA (address resolution, DAD) |
| `icmp6 and ip6[40] == 2` | Packet Too Big |
| `udp port 546 or udp port 547` | DHCPv6 |
| `ip6 proto 41` or `ip proto 41` | 6in4 / 6to4 tunnel traffic (IPv6 in IPv4 uses `ip proto 41`) |

`ip6[40]` is the first byte after the 40-byte IPv6 header, so it is the ICMPv6 type only
when there is no extension header. Good enough for NDP, which never has one.

```bash
tcpdump -i eth0 -n -v icmp6
```

`-v` decodes RA contents (prefixes, flags, RDNSS) and NS/NA targets.

## Wireshark

| Display filter | Shows |
| --- | --- |
| `ipv6` | all IPv6 |
| `icmpv6.type == 134` | RAs |
| `icmpv6.type in {135 136}` | NS and NA |
| `icmpv6.type == 2` | Packet Too Big |
| `ipv6.addr == 2001:db8::/32` | to or from a prefix |
| `dhcpv6` | DHCPv6 |
| `ipv6.nxt == 44` | fragments |

## `radvdump`

Prints every RA it hears, in `radvd.conf` syntax. The quickest way to see what routers
announce on a LAN, and to spot a rogue one:

```bash
radvdump
```

## `rdisc6`, `ndisc6`, `rltraceroute6`

From the `ndisc6` package:

```bash
rdisc6 eth0                     # send an RS, print each RA (prefix, flags, lifetimes, DNS)
ndisc6 2001:db8:1:1::1 eth0     # send an NS, print the MAC that answers
rltraceroute6 2001:db8:1:2::10  # traceroute that can use any extension header
```

`rdisc6` answers "is a router sending RAs, and what is in them?" without waiting for the
next periodic one.

## DNS: `dig`

```bash
dig +short AAAA example.com
dig +short -x 2001:db8::1            # builds the ip6.arpa name for you
dig -6 @2001:4860:4860::8888 example.com AAAA   # query over IPv6
```

## `curl`

```bash
curl -6 -sS -o /dev/null -w '%{remote_ip}\n' https://example.com/
curl -g 'http://[::1]:8080/'         # -g: do not treat the brackets as a glob
curl --interface eth0 'http://[fe80::1%25eth0]/'
```

`curl -4` and `curl -6` side by side are the fastest way to see whether one family is
broken. See Happy Eyeballs in [[networking/ipv6/troubleshooting]].

## `ipv6calc` and `sipcalc`

```bash
sipcalc 2001:db8:abcd:1205::10/64    # expanded and compressed forms, network range
ipv6calc --addr2uncompaddr 2001:db8::1
ipv6calc --out eui64 52:54:00:12:34:56   # MAC to EUI-64 interface ID
ipv6calc -q --showinfo 2002:c000:201::1  # address type; decodes the IPv4 inside 6to4
```

Without them, Python's `ipaddress` module does the basics. See
[[networking/ipv6/addressing-and-subnets]].

## `nmap`

```bash
nmap -6 -sT -p 22,80,443 2001:db8:1:1::10
nmap -6 --script=targets-ipv6-multicast-echo -e eth0   # find hosts with ff02::1
```

Brute-force scanning a /64 does not work. The multicast scripts find hosts on the local
link; outside it you need a list of targets (DNS, logs).

## scapy

Build any packet, for tests and labs. Send a Router Solicitation and print the answer:

```python
from scapy.all import IPv6, ICMPv6ND_RS, sr1
ra = sr1(IPv6(dst="ff02::2") / ICMPv6ND_RS(), iface="eth0", timeout=3)
ra.show()
```

## Online checks

- `test-ipv6.com` — what the browser can reach over IPv6, and whether DNS works.
- `ipv6-test.com` — the same, plus a speed comparison.
- RIPE Atlas and the looking glasses of large networks — ping and traceroute from
  elsewhere on the Internet towards your prefix.

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
