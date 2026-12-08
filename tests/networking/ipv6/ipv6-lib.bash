# shellcheck shell=bash
# Shared setup for the networking/ipv6/* note tests: a small IPv6 network in network
# namespaces, inside the privileged test container.
#
#   h (eth0, SLAAC) --- lan0 [ r ] lan2 --- t (eth0, 2001:db8:1:2::10)
#        2001:db8:1:1::/64          2001:db8:1:2::/64
#
# r forwards, has fe80::1 on lan0 and sends RAs on lan0 with radvd (router lifetime
# 30 s). t is configured by hand, with r as default gateway.

# veth NS1 IF1 NS2 IF2: a veth pair between two namespaces, both ends up.
veth() {
  ip link add "$2" netns "$1" type veth peer name "$4" netns "$3"
  ip -n "$1" link set "$2" up
  ip -n "$3" link set "$4" up
}

# addr6 NS IF: the first global IPv6 address of an interface, without the prefix length.
addr6() { ip -n "$1" -6 -o addr show dev "$2" scope global -tentative | awk 'NR==1 {sub(/\/.*/, "", $4); print $4}'; }
# has6 NS IF: the interface has a usable global address. For retry, which needs a command.
has6() { [[ -n $(addr6 "$1" "$2") ]]; }

# ipv6_topo: build the network above and wait until h has a SLAAC address.
ipv6_topo() {
  local ns
  for ns in h r t; do ip netns add $ns && ip -n $ns link set lo up; done
  veth h eth0 r lan0
  veth r lan2 t eth0
  ip netns exec r sysctl -qw net.ipv6.conf.all.forwarding=1
  ip -n r addr add 2001:db8:1:1::1/64 dev lan0
  ip -n r addr add fe80::1/64 dev lan0
  ip -n r addr add 2001:db8:1:2::1/64 dev lan2
  ip -n t addr add 2001:db8:1:2::10/64 dev eth0
  ip -n t -6 route add default via 2001:db8:1:2::1
  cat >/tmp/ipv6-lib-radvd.conf <<'EOF'
interface lan0 {
    AdvSendAdvert on;
    MinRtrAdvInterval 3;
    MaxRtrAdvInterval 10;
    prefix 2001:db8:1:1::/64 { };
};
EOF
  ip netns exec r radvd -C /tmp/ipv6-lib-radvd.conf -p /tmp/ipv6-lib-radvd.pid
  retry 30 has6 h eth0
  retry 10 has6 t eth0
}
