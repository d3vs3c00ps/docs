---
title: "IPv6"
description: "A course for people who know IPv4. Read in order: basics, differences from IPv4, addressing, Neighbor Discovery and SLAAC, routing, then the lab. The rest is reference."
tags: [ipv6]
type: moc
status: complete
---

<!-- generated-moc -->

# IPv6

A course for people who know IPv4. Read in order: [[networking/ipv6/introduction|basics]], [[networking/ipv6/differences-from-ipv4|differences from IPv4]], [[networking/ipv6/addressing-and-subnets|addressing]], [[networking/ipv6/neighbor-discovery-and-autoconfig|Neighbor Discovery and SLAAC]], [[networking/ipv6/routing|routing]], then the [[networking/ipv6/lab|lab]]. The rest is reference.


| Note | | What it covers |
| --- | --- | --- |
| [[networking/ipv6/addressing-and-subnets\|IPv6 addressing and subnets]] | reference | Prefix sizes from /32 to /128, why every LAN is a /64, planning subnets on nibble boundaries, interface IDs (EUI-64, stable-privacy, temporary) and generating a ULA prefix |
| [[networking/ipv6/advanced\|IPv6 advanced topics]] | reference | Extension headers, the flow label, Path MTU Discovery and the 1280-byte minimum, multicast and MLD, anycast, the IPv6-specific attacks (rogue RA, NDP exhaustion, mitm6) and a host firewall that lets the right ICMPv6 through |
| [[networking/ipv6/differences-from-ipv4\|IPv6 for IPv4 people]] | concept | What changes when you know IPv4 — the header, NDP instead of ARP, SLAAC instead of DHCP, no NAT, no broadcast, fragmentation and ICMPv6 — and the IPv4 habits that break IPv6 |
| [[networking/ipv6/introduction\|IPv6 basics]] | concept | Why IPv6 exists, how an address is written and shortened, the address types and scopes, and the prefixes you will meet every day |
| [[networking/ipv6/lab\|IPv6 lab: build, watch, break]] | lab | A hands-on IPv6 network in Linux network namespaces — a router with radvd, SLAAC hosts on two LANs, NDP on the wire — then four failures to cause and fix (DAD, blocked NDP, PMTU black hole, forwarding host losing its route) |
| [[networking/ipv6/neighbor-discovery-and-autoconfig\|Neighbor Discovery and autoconfiguration]] | how-to | How IPv6 hosts find neighbours and routers and build their own addresses — NDP messages, solicited-node multicast, DAD, SLAAC, the RA flags, DHCPv6 and prefix delegation, with radvd and dnsmasq |
| [[networking/ipv6/routing\|IPv6 routing on Linux]] | how-to | Turning a Linux host into an IPv6 router — ip -6 commands, forwarding and accept_ra, link-local next hops, a two-router static setup, ECMP, route preference, and OSPFv3 and BGP with FRR |
| [[networking/ipv6/tips\|IPv6 tips and cheat sheet]] | reference | The special prefixes, writing IPv6 addresses in URLs and config files, the Linux sysctls that matter, good habits when deploying IPv6, and pointers for containers and Kubernetes |
| [[networking/ipv6/tooling\|IPv6 tooling]] | reference | The commands for IPv6 work — ip, ping, tracepath, mtr, ss, tcpdump and Wireshark filters for NDP, rdisc6 and ndisc6, radvdump, dig, curl, nmap, ipv6calc, sipcalc and scapy |
| [[networking/ipv6/transition\|IPv6 transition mechanisms]] | how-to | Running IPv4 and IPv6 together — dual stack and Happy Eyeballs, IPv6 over IPv4 (6in4, 6to4, 6rd, Teredo), IPv4 over IPv6 (4in6, DS-Lite, MAP, 464XLAT) and NAT64/DNS64, with working tunnel and Tayga examples |
| [[networking/ipv6/troubleshooting\|IPv6 troubleshooting]] | reference | A layer-by-layer checklist, then the failures that are specific to IPv6 — no RA, DAD failures, the default route that disappears on forwarding hosts, PMTU black holes, link-local zone IDs, services bound to IPv4 only, and Happy Eyeballs hiding it all |

Part of [[networking/index|Networking]].
