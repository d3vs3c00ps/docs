---
title: "IPv6 lab: build, watch, break"
description: A hands-on IPv6 network in Linux network namespaces — a router with radvd, SLAAC hosts on two LANs, NDP on the wire — then four failures to cause and fix (DAD, blocked NDP, PMTU black hole, forwarding host losing its route)
tags: [networking, ipv6, radvd, slaac, namespaces]
type: lab
status: complete
---

# IPv6 lab: build, watch, break

Everything runs in network namespaces on one Linux machine, so nothing touches your real
network. You need root, and these packages: `iproute2`, `iputils`, `radvd`, `tcpdump`,
`nftables` (openSUSE: `zypper in iproute2 iputils radvd tcpdump nftables`). A VM or a
privileged container works too.

Read [[networking/ipv6/neighbor-discovery-and-autoconfig]] first. Run the blocks in
order, in one shell.

```mermaid
flowchart LR
    subgraph lan1["LAN 1: 2001:db8:1:1::/64"]
        h1["h1"]
        h2["h2"]
    end
    h1 --- br1["br1 (bridge)"]
    h2 --- br1
    br1 --- r["r: router + radvd"]
    r --- h3["h3<br/>LAN 2: 2001:db8:1:2::/64"]
```

## 1. Build the network

Four namespaces. On `r`, a bridge `br1` is the LAN 1 switch; `lan2` is a direct link to
`h3`. Each host's interface is called `eth0`.

```bash
for ns in r h1 h2 h3; do ip netns add $ns; ip -n $ns link set lo up; done
ip -n r link add br1 type bridge
ip -n r link set br1 up
for h in h1 h2; do
  ip link add eth0 netns $h type veth peer name $h netns r
  ip -n r link set $h master br1 up
  ip -n $h link set eth0 up
done
ip link add eth0 netns h3 type veth peer name lan2 netns r
ip -n r link set lan2 up
ip -n h3 link set eth0 up
```

Each host already has a link-local address, with no configuration at all:

```bash
ip -n h1 -6 addr show dev eth0
```

## 2. Make `r` a router

Forwarding, one address per LAN, and radvd announcing both prefixes. The short intervals
make the lab fast; the router lifetime is 3 × `MaxRtrAdvInterval` = 30 seconds.

```bash
ip netns exec r sysctl -w net.ipv6.conf.all.forwarding=1
ip -n r addr add 2001:db8:1:1::1/64 dev br1
ip -n r addr add 2001:db8:1:2::1/64 dev lan2
cat > /tmp/lab-radvd.conf <<'EOF'
interface br1 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    prefix 2001:db8:1:1::/64 { };
};
interface lan2 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    prefix 2001:db8:1:2::/64 { };
};
EOF
ip netns exec r radvd -C /tmp/lab-radvd.conf -p /tmp/lab-radvd.pid
```

## 3. Watch SLAAC happen

Capture two Router Advertisements on `h1`, with their contents:

```bash
ip netns exec h1 tcpdump -i eth0 -n -v -c 2 'icmp6 and ip6[40] == 134'
```

Look for `router advertisement`, `router lifetime 30s`, and `prefix info option ... Flags
[onlink, auto]`. Now `h1` has a global address built from the prefix, and a default route
to the router's link-local address:

```bash
ip -n h1 -6 addr show dev eth0 scope global
ip -n h1 -6 route show default
```

The interface ID comes from the MAC (EUI-64), because the kernel default
`addr_gen_mode` is 0 in a fresh namespace.

## 4. Route between the LANs

Save the hosts' addresses, then ping and trace from `h1` to `h3`:

```bash
H1=$(ip -n h1 -6 -o addr show dev eth0 scope global | awk '{print $4}' | cut -d/ -f1)
H3=$(ip -n h3 -6 -o addr show dev eth0 scope global | awk '{print $4}' | cut -d/ -f1)
echo "h1=$H1 h3=$H3"
ip netns exec h1 ping -6 -c 3 "$H3"
ip netns exec h1 tracepath -6 -n "$H3"
```

`tracepath` shows one hop, `2001:db8:1:1::1`, then `h3`. Now the neighbour cache on `h1`
holds the router (by its link-local address) as `REACHABLE`:

```bash
ip -n h1 -6 neigh show dev eth0
```

Find every host on LAN 1 with the all-nodes group. `h2` and `r` answer from their
link-local addresses:

```bash
ip netns exec h1 ping -6 -c 2 ff02::1%eth0
```

## 5. Break it: duplicate address

Give `h2` the address `h1` already has:

```bash
ip -n h2 addr add "$H1/64" dev eth0
sleep 3
ip -n h2 -6 addr show dev eth0 scope global
```

The new address is `dadfailed tentative`: `h1` answered the Neighbor Solicitation, so
`h2` never uses it. Fix:

```bash
ip -n h2 addr del "$H1/64" dev eth0
```

## 6. Break it: block Neighbor Discovery

`h3` drops Neighbor Solicitations and Advertisements, as an over-strict firewall would.
Flush the router's cache so it has to ask again:

```bash
ip netns exec h3 nft -f - <<'EOF'
table inet lab {
  chain input {
    type filter hook input priority filter; policy accept;
    icmpv6 type { nd-neighbor-solicit, nd-neighbor-advert } drop
  }
}
EOF
ip -n r neigh flush dev lan2
ip netns exec h1 ping -6 -c 3 -W 1 "$H3"
ip -n r -6 neigh show dev lan2
```

The ping fails. The router's entry for `h3` is `INCOMPLETE`, then `FAILED`, and `h1` may
get "Address unreachable" back from the router. This is "no ARP reply" in IPv6 form. Fix:

```bash
ip netns exec h3 nft delete table inet lab
ip netns exec h1 ping -6 -c 3 "$H3"
```

## 7. Break it: PMTU black hole

Lower the MTU of LAN 2 to 1280, the IPv6 minimum. A 1400-byte ping with fragmentation
forbidden (`-M do`) cannot pass. With ICMPv6 working, `h1` is told why:

```bash
ip -n r link set lan2 mtu 1280
ip -n h3 link set eth0 mtu 1280
ip netns exec h1 ping -6 -c 2 -M do -s 1400 "$H3"
ip -n h1 -6 route get "$H3"
```

The first reply is `Packet too big: mtu=1280` from the router; the second ping fails
locally because `h1` now knows the path MTU, and `ip route get` shows `mtu 1280` cached.
Without `-M do`, ping would fragment at the source and get through.

Now drop Packet Too Big on the router, as a firewall that "blocks ICMP" would, and clear
the cache on `h1`:

```bash
ip netns exec r nft -f - <<'EOF'
table inet lab {
  chain out {
    type filter hook output priority filter; policy accept;
    icmpv6 type packet-too-big drop
  }
}
EOF
ip -n h1 -6 route flush cache
ip netns exec h1 ping -6 -c 2 -W 1 -M do -s 1400 "$H3"
```

100% loss, and no error at all: the packets just disappear. For TCP this is the
connection that opens and then hangs. Fix:

```bash
ip netns exec r nft delete table inet lab
ip -n r link set lan2 mtu 1500
ip -n h3 link set eth0 mtu 1500
ip -n h1 -6 route flush cache
```

## 8. Break it: a forwarding host loses its default route

Turn `h1` into a "router", as Docker or libvirt would. Wait more than the 30-second
router lifetime:

```bash
ip netns exec h1 sysctl -w net.ipv6.conf.all.forwarding=1
sleep 35
ip -n h1 -6 route show default
```

No output: `h1` ignored the new RAs, and the default route expired. Fix with
`accept_ra=2` on the uplink, and wait for the next RA:

```bash
ip netns exec h1 sysctl -w net.ipv6.conf.eth0.accept_ra=2
sleep 12
ip -n h1 -6 route show default
```

## 9. Clean up

```bash
kill "$(cat /tmp/lab-radvd.pid)"
for ns in r h1 h2 h3; do ip netns del $ns; done
rm -f /tmp/lab-radvd.conf
```

## Going further

- Replace radvd with dnsmasq in `ra-stateless` mode
  ([[networking/ipv6/neighbor-discovery-and-autoconfig]]).
- Add a second router and static routes ([[networking/ipv6/routing]]).
- Add a 6in4 tunnel or a Tayga NAT64 gateway ([[networking/ipv6/transition]]).
- Put the firewall from [[networking/ipv6/advanced]] on `h3` and check NDP still works.

<!-- uplink -->
Part of [[networking/ipv6/index|IPv6]].
