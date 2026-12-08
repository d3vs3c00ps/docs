---
title: IPv6 troubleshooting
description: A layer-by-layer checklist, then the failures that are specific to IPv6 — no RA, DAD failures, the default route that disappears on forwarding hosts, PMTU black holes, link-local zone IDs, services bound to IPv4 only, and Happy Eyeballs hiding it all
tags: [networking, ipv6, troubleshooting]
type: reference
status: complete
---

# IPv6 troubleshooting

Most IPv6 problems are one of a few. Work through the checklist from the bottom of the
stack up, then look for your symptom below.

## The checklist

Replace `eth0` with your interface and `2001:db8:1:2::10` with the target.

```bash
# 1. Is IPv6 on for the interface? (1 = disabled)
sysctl net.ipv6.conf.eth0.disable_ipv6
# 2. Addresses: a link-local (fe80::) always, a global one if the LAN has a prefix
ip -6 addr show dev eth0
# 3. A default route, and which way the target goes (source address, next hop)
ip -6 route show default
ip -6 route get 2001:db8:1:2::10
# 4. Is the next hop resolved? REACHABLE or STALE is good; FAILED or INCOMPLETE is not
ip -6 neigh show dev eth0
# 5. Reach the target, then the path to it
ping -6 -c 3 2001:db8:1:2::10
tracepath -6 -n 2001:db8:1:2::10
```

Then outside the network layer:

- **DNS:** `dig AAAA host.example` returns an address? Is the resolver reachable over
  IPv6?
- **The service:** `ss -tlnp` on the server shows it listening on `[::]` or the IPv6
  address, not only `0.0.0.0`?
- **Firewalls:** both families, on the host and on the path. iptables rules do not cover
  IPv6.

| Symptom | Check first |
| --- | --- |
| only a `fe80::` address | no RA reaching the host: [No global address](#no-global-address) |
| address marked `tentative` or `dadfailed` | [DAD failures](#dad-failures) |
| had IPv6, lost it after a few minutes | [The default route disappears](#the-default-route-disappears) |
| `connect: Network is unreachable` | no route: [No global address](#no-global-address), [The default route disappears](#the-default-route-disappears) |
| ping and SSH login work, big transfers hang | [PMTU black hole](#pmtu-black-hole) |
| neighbour `FAILED`, no ping on the same LAN | [NDP blocked](#ndp-blocked) |
| a link-local address reaches the wrong host | [Link-local needs a zone](#link-local-needs-a-zone) |
| server reachable on IPv4 only | [Service bound to IPv4 only](#service-bound-to-ipv4-only) |
| everything "works" but IPv6 is never used | [Happy Eyeballs hides it](#happy-eyeballs-hides-it) |

## No global address

The host has only a link-local address, so no RA with a prefix reached it.

1. Is a router sending RAs? Capture them (type 134). A router sends one at least every
   few minutes, and at once when a host sends an RS (type 133):

   ```bash
   tcpdump -i eth0 -n -v 'icmp6 and (ip6[40] == 133 or ip6[40] == 134)'
   ```

2. RAs arrive, but no address: check the host accepts them and does SLAAC.

   ```bash
   sysctl net.ipv6.conf.eth0.accept_ra net.ipv6.conf.eth0.autoconf net.ipv6.conf.eth0.forwarding
   ```

   `accept_ra=0` or `autoconf=0` turns it off. `forwarding=1` with `accept_ra=1` also
   ignores RAs (see below). If NetworkManager or systemd-networkd manages the interface,
   `accept_ra=0` is normal: they process RAs themselves. Check their config instead
   (`nmcli -f ipv6 con show eth0`).

3. The RA has no prefix with the A flag, or the prefix is not a /64: no SLAAC address.
   Look at the prefix in the `tcpdump -v` output (`prefix info option ... 2001:db8:1:1::/64, Flags [onlink, auto]`).

4. Nothing at all: the router is not configured, RA Guard on the switch blocks it, or a
   host firewall drops ICMPv6.

## DAD failures

```text
inet6 2001:db8:1:1::10/64 scope global dadfailed tentative
```

Another node answered for this address. The kernel never uses it. Find the other node
with `ip -6 neigh` or by capturing NA messages, fix the duplicate, then remove and re-add
the address.

A plain `tentative` (without `dadfailed`) lasts about one second after the address is
added. A service started in that second fails with "Cannot assign requested address".
Add the address with `nodad` if you know it is unique, or have the service bind to `::`,
or set `net.ipv6.ip_nonlocal_bind=1`.

A VM cloned with its MAC address gives two identical EUI-64 addresses: DAD fails on one
of them.

## The default route disappears

The host had IPv6, then lost the default route after some minutes (the router lifetime
from the last RA). Typical on Docker, Kubernetes, libvirt and VPN hosts.

Cause: something set `net.ipv6.conf.all.forwarding=1`. A forwarding host is a router, and
routers ignore RAs when `accept_ra=1`. The route learned before is not refreshed, and
expires.

```bash
sysctl net.ipv6.conf.all.forwarding
sysctl -w net.ipv6.conf.eth0.accept_ra=2
```

`accept_ra=2` makes the uplink accept RAs even with forwarding on. Put it in
`/etc/sysctl.d/` so it survives a reboot. See [[networking/ipv6/routing]].

## PMTU black hole

Small packets work, large ones vanish:

- `ping` works, `ping -s 1400` does not;
- SSH login works, `scp` of a big file or `git clone` hangs;
- some HTTPS sites hang after the handshake.

A link on the path has a smaller MTU (a tunnel, PPPoE, a VPN). The router in front of it
sends ICMPv6 Packet Too Big, and **something drops it**: a firewall that blocks ICMPv6. IPv6
routers never fragment, so the big packets are lost. See [[networking/ipv6/advanced]].

Find the path MTU:

```bash
tracepath -6 -n 2001:db8:1:2::10
ping -6 -c 2 -M do -s 1452 2001:db8:1:2::10
```

`tracepath` prints `pmtu 1280` at the hop where the MTU drops, if Packet Too Big comes
back. `ping -M do` forbids fragmentation: with a working path the first ping gets "Packet
too big" and the next ones fit; with a black hole they just time out.

Fix the firewall (allow ICMPv6 type 2 everywhere). If you do not control it, lower the
MTU on your side (`ip link set eth0 mtu 1280`) or clamp the TCP MSS on your router:

```text
table inet mangle {
  chain forward {
    type filter hook forward priority mangle;
    tcp flags syn tcp option maxseg size set rt mtu
  }
}
```

## NDP blocked

Hosts on the same LAN cannot ping each other, and `ip -6 neigh` shows `FAILED` or
`INCOMPLETE`. A firewall drops Neighbor Solicitations or Advertisements (ICMPv6 types 135
and 136), or a switch with broken MLD snooping drops solicited-node multicast.

- Check the host firewall allows ICMPv6 NDP (see the ruleset in
  [[networking/ipv6/advanced]]).
- Capture on both hosts: `tcpdump -i eth0 -n 'icmp6 and (ip6[40] == 135 or ip6[40] == 136)'`.
  If the NS leaves one host and never arrives on the other, look at the switch.

## Link-local needs a zone

Every interface has a `fe80::/64`, so a link-local address alone does not say which
link to use, and `fe80::1` can be a different host on each link. Without a zone, Linux
(`ping`, `curl`, the kernel) uses the first interface that has a `fe80::/64` route. On a
host with one interface that works by luck. With two, you silently reach the host on the
first one. Other systems and some programs refuse the address instead.

On a host with `eth0` and `eth1`, each link with its own `fe80::1`:

```bash
curl -sS -m 2 'http://[fe80::1]/'
curl -sS -m 2 'http://[fe80::1%25eth1]/'
```

The first goes to `fe80::1` on `eth0`, whatever you meant. The second reaches the host
on `eth1`. Always add the zone: `%eth1` for `ping` and `ssh`, `%25eth1` inside URLs.

## Service bound to IPv4 only

The server has an IPv6 address and a route, but the service refuses the connection. `ss`
shows what it listens on:

```bash
ss -tln
```

```text
State  Recv-Q Send-Q Local Address:Port Peer Address:Port
LISTEN 0      5            0.0.0.0:8000      0.0.0.0:*
```

`0.0.0.0` is IPv4 only. You want `*:8000` (a socket on `::` that takes both families),
`[::]:8000` (IPv6 only, when `net.ipv6.bindv6only=1` or the program sets
`IPV6_V6ONLY`), or a specific IPv6 address. Many config files take a separate
`listen [::]:80;` line (nginx) or an `::` bind address. `python3 -m http.server 8000
--bind 0.0.0.0` gives the output above; `--bind ::` fixes it.

## Happy Eyeballs hides it

Browsers and curl try IPv6 and IPv4 at the same time and keep the first that answers. A
broken IPv6 path only costs a few hundred milliseconds, so nobody reports it. Test each
family on its own:

```bash
curl -6 -sS -o /dev/null -w '%{http_code} %{remote_ip}\n' https://example.com/
curl -4 -sS -o /dev/null -w '%{http_code} %{remote_ip}\n' https://example.com/
```

Online, `test-ipv6.com` and `ipv6-test.com` check the browser's view.

## Other causes

| Problem | Check |
| --- | --- |
| IPv6 disabled at boot | `ipv6.disable=1` on the kernel command line (`cat /proc/cmdline`): no IPv6 at all, even `::1` |
| wrong source address chosen | `ip -6 route get <dst>` shows `src`. A `deprecated` address (preferred lifetime 0) is used only for existing connections |
| ULA used to reach the Internet | the host has no global address, only a ULA; ULA traffic is dropped at the border |
| containers have no IPv6 | Docker's default bridge has no IPv6 unless `"ipv6": true` in `/etc/docker/daemon.json`; user networks need `docker network create --ipv6` |
| Kubernetes pods have no IPv6 | the cluster is single-stack; see [[kubernetes/networking/dual-stack]] |
| connection resets after a while on a home connection | the ISP changed the delegated prefix; old addresses stay until their lifetime ends |

## Where next

- [[networking/ipv6/tooling]] — the tools used above, and more.
- [[networking/ipv6/lab]] — break a network on purpose and fix it.

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
