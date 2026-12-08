---
title: IPv6 tips and cheat sheet
description: The special prefixes, writing IPv6 addresses in URLs and config files, the Linux sysctls that matter, good habits when deploying IPv6, and pointers for containers and Kubernetes
tags: [networking, ipv6, cheatsheet, sysctl]
type: reference
status: complete
---

# IPv6 tips and cheat sheet

## Prefixes to know by heart

| Prefix | What |
| --- | --- |
| `::/128` | unspecified |
| `::1/128` | loopback |
| `::ffff:0:0/96` | IPv4-mapped (`::ffff:192.0.2.1`) |
| `64:ff9b::/96` | NAT64 well-known prefix |
| `100::/64` | discard (blackhole routes, RFC 6666) |
| `2000::/3` | global unicast |
| `2001::/32` | Teredo |
| `2001:db8::/32`, `3fff::/20` | documentation |
| `2002::/16` | 6to4 |
| `fc00::/7` (`fd00::/8` in use) | unique local (ULA) |
| `fe80::/10` | link-local |
| `ff00::/8` | multicast |
| `ff02::1`, `ff02::2` | all nodes, all routers on the link |
| `ff02::1:ff00:0/104` | solicited-node multicast |

## Writing addresses

| Where | Write |
| --- | --- |
| URL | `http://[2001:db8::1]:8080/` — brackets always, because `:` also separates the port |
| URL with link-local | `http://[fe80::1%25eth0]/` — `%` is encoded as `%25` |
| `ssh`, `ping` | no brackets: `ssh admin@2001:db8::1` |
| `scp`, `rsync` | brackets around the host: `scp file 'admin@[2001:db8::1]:/tmp/'` |
| `curl` | `curl -g 'http://[::1]:8080/'` (`-g` stops curl reading brackets as a glob) |
| `/etc/hosts` | `2001:db8::10  web1.example.internal` |
| nginx | `listen [::]:443 ssl;` next to `listen 443 ssl;` |
| sshd | `ListenAddress ::` (and `ListenAddress 0.0.0.0`) |
| Docker `-p` | `-p '[::]:8080:80'` to publish on IPv6 only, `-p 8080:80` for both |
| logs and docs | the RFC 5952 form: lowercase, shortest, `::` for the longest zero run |

Python serves on both families with `--bind ::`:

```bash
python3 -m http.server 8000 --bind :: >/dev/null 2>&1 &
sleep 1
curl -sS -o /dev/null -w '%{http_code}\n' 'http://[::1]:8000/'
curl -sS -o /dev/null -w '%{http_code}\n' 'http://127.0.0.1:8000/'
```

Both requests return `200`: a socket bound to `::` also accepts IPv4 unless
`net.ipv6.bindv6only=1`.

## Linux sysctls

Per interface under `net.ipv6.conf.<if>.`, or `all` and `default` (default = for
interfaces created later).

| Sysctl | Values | Why you touch it |
| --- | --- | --- |
| `disable_ipv6` | 0 / 1 | turn IPv6 off on one interface (prefer a firewall) |
| `forwarding` | 0 / 1 | router; also makes the host ignore RAs when `accept_ra=1` |
| `accept_ra` | 0 / 1 / 2 | 2 = accept RAs even when forwarding (routers that use SLAAC upstream) |
| `autoconf` | 0 / 1 | build SLAAC addresses from RA prefixes |
| `addr_gen_mode` | 0 EUI-64, 1 none, 2 / 3 stable-privacy | how the interface ID is made |
| `use_tempaddr` | 0 / 1 / 2 | 2 = create temporary addresses and prefer them for outgoing traffic |
| `accept_dad` | 0 / 1 / 2 | 2 = disable IPv6 on the interface if DAD fails on the link-local |
| `mtu` | ≥ 1280 | IPv6 MTU, if lower than the link MTU |
| `accept_ra_rt_info_max_plen` | 0–128 | accept specific routes from RAs |

Global ones:

| Sysctl | Why |
| --- | --- |
| `net.ipv6.bindv6only` | 1 = sockets bound to `::` accept IPv6 only |
| `net.ipv6.ip_nonlocal_bind` | bind to an address that is not configured yet (or still `tentative`) |
| `net.ipv6.neigh.default.gc_thresh3` | neighbour table size on busy routers |
| `net.ipv6.route.max_size` | route cache size |

## Good habits

- **Do not disable IPv6.** It is on in every OS, and things depend on `::1`. If you do not
  want IPv6 traffic, firewall it, and still control RAs on the LAN.
- **Do not block ICMPv6.** Allow NDP, MLD and the four error types (RFC 4890). See the
  ruleset in [[networking/ipv6/advanced]].
- **Do not NAT IPv6** to "hide" hosts. A stateful firewall does that.
- **Every LAN is a /64**, point-to-point links /127, loopbacks /128.
- **Plan on nibble boundaries** so the plan can be read from the address.
- **Write firewall rules for both families.** Use nftables `inet` tables so one rule covers
  both.
- **Give servers stable addresses** (manual or DHCPv6) and put them in DNS. Clients can
  use SLAAC and temporary addresses.
- **Give routers a fixed link-local address** (`fe80::1`) and use it as the gateway.
- **Monitor IPv6 separately.** Happy Eyeballs hides failures, so check `curl -6` in your
  probes.
- **Use ULA for things that must survive an ISP prefix change**, with a random prefix.
- **Lower lifetimes before renumbering**, so old prefixes expire quickly.
- **Use the documentation prefixes** (`2001:db8::/32`, `3fff::/20`) in docs and examples,
  never a real prefix.

## Containers and Kubernetes

| Platform | Turn IPv6 on |
| --- | --- |
| Docker, default bridge | `/etc/docker/daemon.json`: `{"ipv6": true, "fixed-cidr-v6": "fd3c:91e2:4b07:1::/64"}`, then restart dockerd |
| Docker, user network | `docker network create --ipv6 --subnet fd3c:91e2:4b07:2::/64 v6net` |
| Docker Compose | `enable_ipv6: true` on the network, with an IPv6 subnet in `ipam` |
| Kubernetes | dual-stack pod and service CIDRs: [[kubernetes/networking/dual-stack]] |
| Cilium | `ipv6.enabled=true`: [[kubernetes/networking/cilium/ipv6]] |

A container host has `forwarding=1`: set `accept_ra=2` on its uplink if it gets its own
address by SLAAC (see [[networking/ipv6/troubleshooting]]).

> [!note] Docker config is not tested here
> The Docker lines are from the Docker documentation. The tests run Linux namespaces, not
> a Docker daemon with IPv6.

## Where next

- [[networking/ipv6/tooling]] — the commands.
- [[networking/ipv6/lab]] — practise.

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
