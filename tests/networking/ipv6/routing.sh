#!/usr/bin/env bash
# note: networking/ipv6/routing.md
# env: priv:leap
# timeout: 900
#   h1 eth0 --- lan0 r1 p2p0 --- p2p0 r2 lan0 --- eth0 h2
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/networking/ipv6/ipv6-lib.bash"

NOTE=networking/ipv6/routing
cd "$(mktemp -d)"
zypper -n -q install --no-recommends iputils radvd frr >/dev/null
for ns in h1 r1 r2 h2; do ip netns add $ns && ip -n $ns link set lo up; done
veth h1 eth0 r1 lan0
veth r1 p2p0 r2 p2p0
veth r2 lan0 h2 eth0
S="A two-router network"

section "A two-router network with static routes"
check "r1's block runs (from the note)" ip netns exec r1 bash -ec "$(note_block "$NOTE" "$S" 2)"
check "r2's block runs, with a link-local next hop (from the note)" ip netns exec r2 bash -ec "$(note_block "$NOTE" "$S" 3)"
check "h1's block runs (from the note)" ip netns exec h1 bash -ec "$(note_block "$NOTE" "$S" 4)"
check "h2's block runs, with h2's address" ip netns exec h2 bash -ec "$(note_block "$NOTE" "$S" 4 | sed 's/1:1::10/1:2::10/')"
sleep 3 # DAD on the new addresses
out=$(ip netns exec h1 bash -c "$(note_block "$NOTE" "$S" 5)" 2>&1)
assert_match "ip -6 route get prints the note's line" "$(note_block "$NOTE" "$S" 6)" "$out"
assert_match "ping reaches h2 through both routers" ' 0% packet loss' "$out"
assert_match "tracepath shows r1" '2001:db8:1:1::1 ' "$out"
assert_match "tracepath shows r2 by its p2p address" '2001:db8:0:ff::1 ' "$out"
check "the all-zeros address of the /127 is usable" ip netns exec r2 ping -6 -c 1 -W 2 2001:db8:0:ff::

section "Link-local next hops"
check_fails "a link-local next hop without dev is refused" ip -n h1 -6 route add 2001:db8:9::/64 via fe80::1
check "with dev it is accepted (from the note)" \
  ip netns exec h1 bash -ec "ip -6 route del default; $(note_block "$NOTE" "Link-local next hops" 1)"

section "Forwarding and RAs"
ip netns add fw
check "the forwarding sysctl runs (from the note)" ip netns exec fw bash -ec "$(note_block "$NOTE" "Forwarding and RAs" 1)"
check_output "it turns forwarding on for interfaces too" '= 1' ip netns exec fw sysctl net.ipv6.conf.lo.forwarding
check "accept_ra=2 is accepted (from the note)" ip netns exec fw bash -ec "$(note_block "$NOTE" "Forwarding and RAs" 2 | sed 's/eth0/lo/')"

section "Routes learned from RAs"
note_block "$NOTE" "Routes learned from RAs" 1 >pref.conf
check "radvd accepts the preference config" radvd --configtest -C pref.conf
if [[ -e /proc/sys/net/ipv6/conf/all/accept_ra_rt_info_max_plen ]]; then
  check_output "accept_ra_rt_info_max_plen is 0 by default" '= 0' ip netns exec h1 sysctl net.ipv6.conf.eth0.accept_ra_rt_info_max_plen
else
  skip "accept_ra_rt_info_max_plen is 0 by default" "needs CONFIG_IPV6_ROUTE_INFO, which this kernel lacks"
fi

section "ECMP"
# A namespace with the note's interface names, as dummies: fe80::1 and ::2 are next hops there.
ip netns add ec
for i in eth0 eth1 wan1; do ip -n ec link add $i type dummy && ip -n ec link set $i up; done
sleep 1
check "the multipath route is added (from the note)" ip netns exec ec bash -ec "$(note_block "$NOTE" "ECMP" 1)"
check_output "it has two next hops" 'nexthop via fe80::1 dev eth0 weight 1.*nexthop via fe80::2 dev eth1 weight 1' \
  bash -c "ip -n ec -6 route show 2001:db8:99::/48 | tr '\n' ' '"
check "fib_multipath_hash_policy=1 is accepted" ip netns exec r1 sysctl -w net.ipv6.fib_multipath_hash_policy=1

section "Dynamic routing with FRR"
note_block "$NOTE" "### OSPFv3" 1 >ospf6.conf
check "the OSPFv3 config passes vtysh --dryrun" vtysh --dryrun -f ospf6.conf
note_block "$NOTE" "### BGP" 1 >bgp.conf
check "the BGP config passes vtysh --dryrun" vtysh --dryrun -f bgp.conf

section "Policy routing"
check "the policy routing block runs (from the note)" ip netns exec ec bash -ec "$(note_block "$NOTE" "Policy routing" 1)"
check_output "the rule sends the prefix to table 101" 'from 2001:db8:a::/48 lookup 101' ip -n ec -6 rule
check_output "table 101 has the default route" 'default via fe80::1 dev wan1' ip -n ec -6 route show table 101
