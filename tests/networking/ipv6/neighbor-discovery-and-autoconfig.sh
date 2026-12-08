#!/usr/bin/env bash
# note: networking/ipv6/neighbor-discovery-and-autoconfig.md
# env: priv:leap
# timeout: 900
# r (lan0) is the router, h (eth0) the client, joined by a veth pair.
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/networking/ipv6/ipv6-lib.bash"

NOTE=networking/ipv6/neighbor-discovery-and-autoconfig
cd "$(mktemp -d)"
zypper -n -q install --no-recommends iputils radvd dnsmasq tcpdump >/dev/null
for ns in r h; do ip netns add $ns && ip -n $ns link set lo up; done
veth r lan0 h eth0

section "A router with radvd"
note_block "$NOTE" "A router with radvd" 1 >/etc/radvd.conf
check "radvd accepts the config (configtest)" radvd --configtest -C /etc/radvd.conf
check "the router block runs (from the note)" ip netns exec r bash -ec "$(note_block "$NOTE" "A router with radvd" 2)"
check "h gets a global SLAAC address" retry 30 has6 h eth0
out=$(ip netns exec h bash -c "$(note_block "$NOTE" "A router with radvd" 3)")
assert_match "the address is dynamic and from an RA" 'inet6 2001:db8:1:1:[0-9a-f:]+/64 scope global dynamic mngtmpaddr proto kernel_ra' "$out"
assert_match "the default route is via a link-local address, from an RA, with an expiry" \
  'default via fe80::[0-9a-f:]+ dev eth0 proto ra metric 1024 expires [0-9]+sec' "$out"
exp=$(grep -o 'expires [0-9]*' <<<"$out" | cut -d' ' -f2)
check "router lifetime is 3 x MaxRtrAdvInterval = 30 s" test "${exp:-99}" -le 30
ra=$(ip netns exec h timeout 20 tcpdump -i eth0 -n -v -c 1 'icmp6 and ip6[40] == 134' 2>/dev/null)
assert_match "the RA carries the RDNSS option" 'rdnss.*2001:db8:1:1::53' "$(tr '\n' ' ' <<<"$ra")"
assert_match "the prefix has the on-link and auto flags" 'prefix info option.*Flags \[onlink, auto\]' "$(tr '\n' ' ' <<<"$ra")"
assert_match "NDP is sent with hop limit 255" 'hlim 255' "$ra"

section "Address resolution: NS and NA"
ip -n h addr add 2001:db8:1:1::abcd:1234/64 dev eth0 nodad
check_output "the host joins the solicited-node group of the note's example" 'ff02::1:ffcd:1234' \
  ip -n h -6 maddr show dev eth0
ip netns exec h ping -6 -c 1 -W 2 2001:db8:1:1::1 >/dev/null
check_output "ip -6 neigh shows the router as REACHABLE (from the note)" '2001:db8:1:1::1 .*REACHABLE' \
  ip netns exec h bash -c "$(note_block "$NOTE" "Address resolution" 3)"

section "Duplicate Address Detection"
ip -n h addr add 2001:db8:1:1::1/64 dev eth0
sleep 3
check_output "an address the router owns is dadfailed" '2001:db8:1:1::1/64 scope global dadfailed tentative' \
  ip -n h -6 addr show dev eth0
ip -n h addr add 2001:db8:1:1::77/64 dev eth0
bindout=$(ip netns exec h python3 -c 'import socket; s=socket.socket(socket.AF_INET6); s.bind(("2001:db8:1:1::77", 0))' 2>&1) || true
assert_match "binding a tentative address fails: Cannot assign requested address" 'Cannot assign requested address' "$bindout"
ip -n h addr add 2001:db8:1:1::78/64 dev eth0 nodad
check "with nodad the address can be bound at once" ip netns exec h python3 -c \
  'import socket; s=socket.socket(socket.AF_INET6); s.bind(("2001:db8:1:1::78", 0))'

section "A router with dnsmasq"
pkill -x radvd; sleep 1
note_block "$NOTE" "A router with dnsmasq" 1 >dnsmasq.conf
check_output "dnsmasq --test accepts the config (from the note)" 'syntax check OK' dnsmasq --test -C dnsmasq.conf
for mode in ra-only slaac ra-stateless '::100,::1ff,constructor:lan0,64,12h'; do
  if [[ $mode == ::* ]]; then range="dhcp-range=$mode"; else range="dhcp-range=::,constructor:lan0,$mode,64,12h"; fi
  printf 'interface=lan0\nenable-ra\n%s\n' "$range" >mode.conf
  check_output "dhcp-range mode '$mode' is valid" 'syntax check OK' dnsmasq --test -C mode.conf
done
ip netns exec r dnsmasq -C dnsmasq.conf --port=0 --pid-file=/tmp/dnsmasq.pid --dhcp-leasefile=/tmp/dnsmasq.leases
ra=$(ip netns exec h timeout 30 tcpdump -i eth0 -n -v -c 1 'icmp6 and ip6[40] == 134' 2>/dev/null | tr '\n' ' ')
assert_match "ra-stateless sends RAs with the O (other) flag" 'Flags \[other stateful\]' "$ra"
assert_match "and the prefix with the auto flag" 'prefix info option.*auto' "$ra"
kill "$(cat /tmp/dnsmasq.pid)"
