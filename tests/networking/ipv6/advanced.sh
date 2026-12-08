#!/usr/bin/env bash
# note: networking/ipv6/advanced.md
# env: priv:leap
# timeout: 900
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/networking/ipv6/ipv6-lib.bash"

NOTE=networking/ipv6/advanced
cd "$(mktemp -d)"
zypper -n -q install --no-recommends iputils radvd nftables python3 >/dev/null
ipv6_topo
H=$(addr6 h eth0)

section "Flow label"
check_output "auto_flowlabels exists" 'net.ipv6.auto_flowlabels' sysctl net.ipv6.auto_flowlabels

section "Fragmentation and Path MTU Discovery"
ip -n r link set lan2 mtu 1280
ip -n t link set eth0 mtu 1280
check_output "a 1400-byte packet with DF gets Packet Too Big from the router" 'Packet too big: mtu=1280' \
  bash -c "ip netns exec h ping -6 -c 2 -W 1 -M 'do' -s 1400 2001:db8:1:2::10; true"
check_output "the learned MTU is cached with an expiry, as in the note" 'expires [0-9]+sec mtu 1280' \
  ip -n h -6 route get 2001:db8:1:2::10
check "a 1280-byte packet always passes" ip netns exec h ping -6 -c 1 -W 2 -M 'do' -s 1232 2001:db8:1:2::10
ip -n r link set lan2 mtu 1500 && ip -n t link set eth0 mtu 1500 && ip -n h -6 route flush cache

section "Multicast and MLD"
out=$(ip netns exec h bash -c "$(note_block "$NOTE" "Multicast and MLD" 1)")
assert_match "the all-nodes group is joined" 'ff02::1$' "$out"
assert_match "a solicited-node group is joined" 'ff02::1:ff' "$out"

section "NDP cache exhaustion"
# gc_thresh* are kernel-wide: visible only in the first network namespace, not in a container.
skip "the gc_thresh sysctls exist" "only visible in the host's initial network namespace"

section "A host firewall that keeps IPv6 working"
note_block "$NOTE" "A host firewall" 1 >fw.nft
check "nft accepts the ruleset" nft -c -f fw.nft
check "it loads on t" ip netns exec t nft -f "$PWD/fw.nft"
ip netns exec t python3 -m http.server 22 --bind :: >/dev/null 2>&1 &
ip netns exec t python3 -m http.server 8080 --bind :: >/dev/null 2>&1 &
sleep 2
ip -n r neigh flush dev lan2
check "NDP still works: the router resolves t again and h pings it" ip netns exec h ping -6 -c 2 -W 2 2001:db8:1:2::10
check_output "the router's entry for t is REACHABLE" '2001:db8:1:2::10 .*REACHABLE' ip -n r -6 neigh show dev lan2
check "TCP 22 is allowed" ip netns exec h timeout 3 bash -c 'echo > /dev/tcp/2001:db8:1:2::10/22'
check_fails "TCP 8080 is dropped" ip netns exec h timeout 3 bash -c 'echo > /dev/tcp/2001:db8:1:2::10/8080'
# Send PTB towards t: replies from t (big ping replies) hit the 1280 link on the way back.
ip -n r link set lan0 mtu 1280
ip -n h link set eth0 mtu 1280
ip -n t -6 route flush cache
check "t accepts Packet Too Big: big echo replies adapt to the 1280 link" \
  ip netns exec h ping -6 -c 3 -W 2 -s 1400 2001:db8:1:2::10
check_output "t learned the path MTU towards h" 'mtu 1280' ip -n t -6 route get "$H"
