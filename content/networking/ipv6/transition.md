---
title: IPv6 transition mechanisms
description: Running IPv4 and IPv6 together — dual stack and Happy Eyeballs, IPv6 over IPv4 (6in4, 6to4, 6rd, Teredo), IPv4 over IPv6 (4in6, DS-Lite, MAP, 464XLAT) and NAT64/DNS64, with working tunnel and Tayga examples
tags: [networking, ipv6, ipv4, tunnel, nat64, dns64, 6to4, 6in4, ds-lite, 464xlat]
type: howto
status: complete
---

# IPv6 transition mechanisms

The two protocols cannot talk to each other directly: an IPv6-only host cannot open a
connection to an IPv4-only host. For the many years of migration, there are three
approaches:

| Approach | Idea | Examples |
| --- | --- | --- |
| **Dual stack** | run both protocols everywhere | the normal case today |
| **Tunnelling** | carry one protocol inside the other across a network that only has the outer one | 6in4, 6to4, 6rd, Teredo (IPv6 over IPv4); 4in6, DS-Lite, MAP-E (IPv4 over IPv6) |
| **Translation** | rewrite packets from one protocol to the other | NAT64/DNS64, 464XLAT, MAP-T |

The mechanisms come in two directions, and the names say which:

- **IPv6 over IPv4** ("6to4" in the broad sense): you have IPv6 islands and only IPv4
  between them. This was the problem of the 2000s, when ISPs had no IPv6.
- **IPv4 over IPv6** (sometimes called "4to6", not a standard name): the ISP or data
  centre runs only IPv6, and IPv4 is a service carried on top of it. This is the problem
  of today: IPv4 addresses are scarce, so new networks are built IPv6-only.

## Dual stack and Happy Eyeballs

Every host has an IPv4 and an IPv6 address, and every service listens on both. DNS
returns `A` and `AAAA` records, and the client chooses.

If the client tried IPv6 and waited for a timeout before falling back, a broken IPv6
path would add 20+ seconds to each connection. **Happy Eyeballs** (RFC 8305) avoids it:
the client starts the IPv6 connection, and if it has not succeeded after about 250 ms, it
starts IPv4 in parallel and keeps the first that works. Browsers, curl, and most
language runtimes do this.

The downside: **IPv6 can be broken and nobody notices**. It only shows up as slightly
slower connections. Test IPv6 on its own (`curl -6`, `ping -6`).

Dual stack is simple, but it means two of everything: address plans, firewall rules,
monitoring. Large networks are moving to IPv6-only with IPv4 as a service (below).

## IPv6 over IPv4

### 6in4 (manual tunnel, SIT)

The simplest tunnel: the IPv6 packet goes inside an IPv4 packet with **protocol number 41**,
between two fixed IPv4 endpoints (RFC 4213). Tunnel brokers (such as Hurricane Electric)
give you IPv6 this way when your ISP does not. On Linux the device type is `sit`.

```mermaid
flowchart LR
    A["Host A<br/>2001:db8:42::1"] -- "IPv4 192.0.2.1 → 192.0.2.2<br/>protocol 41 [ IPv6 packet ]" --- B["Host B<br/>2001:db8:42::2"]
```

On host A (`192.0.2.1`):

```bash
ip tunnel add tun6 mode sit remote 192.0.2.2 local 192.0.2.1 ttl 255
ip link set tun6 up
ip addr add 2001:db8:42::1/64 dev tun6
```

On host B, the same with `remote` and `local` swapped, and `2001:db8:42::2/64`. Then
`ping -6 2001:db8:42::2` works from A.

The tunnel MTU is 1480 (1500 minus the 20-byte IPv4 header). Firewalls and NAT on the path
must pass protocol 41, which many home routers do not. A tunnel broker's endpoint must
reach your public IPv4 address.

### 6to4 (automatic, deprecated)

6to4 (RFC 3056) made a tunnel automatic: every public IPv4 address `a.b.c.d` gets the
IPv6 prefix **`2002:aabb:ccdd::/48`**, with the IPv4 address written in hex. The tunnel
endpoint for any `2002::/16` destination is the IPv4 address inside it, so no setup is
needed between peers.

```bash
printf '2002:%02x%02x:%02x%02x::/48\n' 192 0 2 1
```

```text
2002:c000:0201::/48
```

To reach native IPv6 addresses, 6to4 used public **relays**, found with the anycast
address `192.88.99.1`. Nobody controlled those relays: traffic went through random,
overloaded or missing relays, and failed in ways that were hard to debug. The anycast
relay method was deprecated in 2015 (RFC 7526).

Today 6to4 matters for two reasons only: you may see `2002:` addresses in old configs or
logs, and you should block protocol 41 at the border if you do not use it.

### 6rd (IPv6 rapid deployment)

6rd (RFC 5969) is 6to4 run by an ISP for its own customers: it uses the **ISP's prefix**
instead of `2002::/16`, and the ISP's own relays. The customer's IPv4 address is still
embedded in the prefix. The French ISP Free invented it in 2007 and gave IPv6 to its
customers in a few weeks. Some ISPs still use it.

### Teredo and ISATAP (dead)

- **Teredo** (RFC 4380) put IPv6 in **UDP port 3544**, so it worked behind IPv4 NAT. It was
  a Windows default for years. Microsoft disabled it, and its public servers are gone.
  Its prefix is `2001::/32`.
- **ISATAP** (RFC 5214) tunnelled IPv6 inside a site over IPv4. Unused today.

Block UDP 3544 and protocol 41 at the border unless you need them: these tunnels let IPv6
pass through an IPv4-only firewall.

### GRE and VPNs

Any general tunnel carries IPv6: GRE (`ip link add type gre`, or `ip6gre` for GRE over
IPv6), WireGuard, IPsec. Use them between sites when you control both ends.

## IPv4 over IPv6 ("4to6")

### 4in6

The reverse of 6in4: an IPv4 packet inside an IPv6 packet (RFC 2473). The Linux device
type is `ip6tnl` in mode `ipip6`. On host A (`2001:db8:f::1`):

```bash
ip link add tun4 type ip6tnl mode ipip6 local 2001:db8:f::1 remote 2001:db8:f::2
ip link set tun4 up
ip addr add 10.4.6.1/30 dev tun4
```

On host B the same with `local` and `remote` swapped and `10.4.6.2/30`. Then `ping
10.4.6.2` works from A, over a network that only routes IPv6. The tunnel MTU is 1452
(1500 minus 40 for the IPv6 header, minus 8 for the tunnel encapsulation limit option).

### DS-Lite

Dual-Stack Lite (RFC 6333) is 4in6 at ISP scale:

```mermaid
flowchart LR
    H["home hosts<br/>192.168.1.x"] --> B4["home router (B4)<br/>no public IPv4"]
    B4 -- "IPv4 in IPv6 tunnel" --> AFTR["ISP AFTR<br/>carrier-grade NAT44"]
    AFTR --> I["IPv4 Internet"]
    B4 -- "native IPv6" --> I6["IPv6 Internet"]
```

The home router (B4) gets only IPv6. It tunnels the home's IPv4 traffic to the ISP's
**AFTR**, which does NAT44 for many customers at once. The customer has no public IPv4
address, so **port forwarding for IPv4 is impossible**. If you need to reach a home
server, use IPv6, or a tunnel to a host with a public IPv4 address.

### MAP-E and MAP-T

MAP (RFC 7597, encapsulation; RFC 7599, translation) shares one public IPv4 address
between several customers, each with a fixed **range of ports**. The home router does the
NAT itself, inside its port range, and the ISP's border relay is **stateless**, so it
scales better than DS-Lite. Used by some ISPs in Japan and elsewhere.

### NAT64 and DNS64

NAT64 (RFC 6146) lets **IPv6-only** hosts reach **IPv4-only** servers by translation.

- The IPv4 address space is mapped into a /96 IPv6 prefix: the well-known prefix
  **`64:ff9b::/96`** (RFC 6052), or a network-specific one. `198.51.100.10` becomes
  `64:ff9b::c633:640a`, which you can also write `64:ff9b::198.51.100.10`.
- **DNS64** (RFC 6147) invents `AAAA` records: when a name has only an `A` record, the
  resolver returns the IPv4 address inside the NAT64 prefix.
- The **NAT64 gateway** routes that prefix, translates IPv6 packets into IPv4 and keeps
  state, like NAT44.

```mermaid
sequenceDiagram
    participant C as IPv6-only client
    participant D as DNS64 resolver
    participant N as NAT64 gateway
    participant S as IPv4-only server 198.51.100.10
    C->>D: AAAA example.com?
    D->>C: 64:ff9b::c633:640a (made from the A record)
    C->>N: IPv6 to 64:ff9b::c633:640a
    N->>S: IPv4 from the gateway's IPv4 address
    S->>N: reply
    N->>C: translated back to IPv6
```

What breaks: anything that writes IPv4 addresses literally (an app that connects to
`192.0.2.1`, not to a name), and protocols that carry addresses inside the payload.
464XLAT fixes the first.

#### A NAT64 gateway with Tayga

Tayga is a stateless NAT64 in user space: it maps each IPv6 client to an address of an
IPv4 pool, and the kernel's NAT44 turns that pool into the gateway's public address.
Jool is the faster, in-kernel alternative.

`/etc/tayga.conf`:

```text
tun-device nat64
ipv4-addr 192.168.255.1
prefix 2001:db8:64::/96
dynamic-pool 192.168.255.0/24
data-dir /var/lib/tayga
```

On the gateway (`lan0` faces the IPv6 clients, `wan0` faces IPv4):

```bash
sysctl -w net.ipv6.conf.all.forwarding=1 net.ipv4.ip_forward=1
mkdir -p /var/lib/tayga
tayga --mktun
ip link set nat64 up
ip route add 192.168.255.0/24 dev nat64
ip route add 2001:db8:64::/96 dev nat64
tayga
nft -f - <<'EOF'
table ip nat {
  chain post {
    type nat hook postrouting priority srcnat;
    ip saddr 192.168.255.0/24 oif wan0 masquerade
  }
}
EOF
```

From an IPv6-only client whose default route goes through the gateway:

```bash
ping -6 -c 2 2001:db8:64::198.51.100.10
```

> [!note] Well-known prefix and private addresses
> RFC 6052 forbids using `64:ff9b::/96` for non-global IPv4 addresses, and Tayga enforces
> it: it answers "no route" for private or documentation addresses. This example uses a
> network-specific prefix (`2001:db8:64::/96`) for that reason. In production, with real
> public IPv4 destinations, `prefix 64:ff9b::/96` works, plus an `ipv6-addr` line for
> Tayga's own IPv6 address.

#### DNS64 in the resolver

Unbound:

```text
server:
    module-config: "dns64 validator iterator"
    dns64-prefix: 64:ff9b::/96
```

BIND:

```text
options {
    dns64 64:ff9b::/96 { };
};
```

> [!note] DNS64 is not tested here
> The test runs the Tayga gateway end to end, but not a DNS64 resolver.

### 464XLAT

464XLAT (RFC 6877) is how most mobile networks give IPv4 to IPv6-only phones:

- the **CLAT** on the phone (or home router) translates the app's IPv4 packets into IPv6
  (stateless);
- the **PLAT** at the operator is a normal NAT64 that translates them back to IPv4.

So apps that use IPv4 literals still work on an IPv6-only network. Android and iOS have
a CLAT built in, and Microsoft is adding one to Windows 11.

### IPv6-mostly networks

RFC 8925 adds DHCPv4 **option 108** ("IPv6-only preferred"). A client that can live without
IPv4 (it has a CLAT) sends the option, and the DHCP server tells it not to take an IPv4
address. Old devices still get IPv4. Large conference and corporate networks use this
to save IPv4 addresses on the same LAN.

## Which one today?

| Situation | Use |
| --- | --- |
| your ISP gives native IPv6 | dual stack; nothing else needed |
| ISP has no IPv6, you want it at home | a 6in4 tunnel broker, or a VPN that gives IPv6 |
| ISP gives IPv6 only (DS-Lite, MAP) | nothing to do; use IPv6 for inbound access |
| new data centre or Kubernetes cluster | IPv6-only inside, NAT64/DNS64 at the edge for IPv4 destinations, dual-stack load balancers for IPv4 clients |
| mobile or client network short of IPv4 | IPv6-only with NAT64 + 464XLAT, or IPv6-mostly with option 108 |
| 6to4, Teredo, ISATAP | never; block them |

## Where next

- [[networking/ipv6/troubleshooting]] — when one family works and the other does not.
- [[kubernetes/networking/dual-stack]] — the same choices inside a cluster.

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
