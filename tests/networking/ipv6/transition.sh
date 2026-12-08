#!/usr/bin/env bash
# note: networking/ipv6/transition.md
# env: priv:leap
# timeout: 900
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/networking/ipv6/ipv6-lib.bash"

NOTE=networking/ipv6/transition
cd "$(mktemp -d)"
zypper -n -q install --no-recommends iputils tayga nftables >/dev/null
# swap: exchange local and remote addresses, for the far end of a tunnel.
swap() { sed -E "s/remote ($1) local ($2)/remote \2 local \1/; s/local ($2) remote ($1)/local \2 remote \1/"; }

# a and b share one link: IPv4 192.0.2.1/.2 for 6in4, IPv6 2001:db8:f::1/::2 for 4in6.
for ns in a b; do ip netns add $ns && ip -n $ns link set lo up; done
veth a eth0 b eth0
ip -n a addr add 192.0.2.1/24 dev eth0 && ip -n b addr add 192.0.2.2/24 dev eth0
ip -n a addr add 2001:db8:f::1/64 dev eth0 nodad && ip -n b addr add 2001:db8:f::2/64 dev eth0 nodad

section "6in4 (manual tunnel, SIT)"
blk=$(note_block "$NOTE" "### 6in4" 2)
check "host A's block runs (from the note)" ip netns exec a bash -ec "$blk"
check "host B's block runs (addresses swapped)" ip netns exec b bash -ec \
  "$(swap 192.0.2.2 192.0.2.1 <<<"$blk" | sed 's|2001:db8:42::1/64|2001:db8:42::2/64|')"
sleep 2
check "ping -6 crosses the IPv4-only link" ip netns exec a ping -6 -c 2 -W 2 2001:db8:42::2
check_output "the tunnel MTU is 1480" 'mtu 1480' ip -n a link show tun6

section "6to4 (automatic, deprecated)"
assert_eq "the 6to4 prefix of 192.0.2.1 matches the note" \
  "$(note_block "$NOTE" "### 6to4" 2)" "$(bash -c "$(note_block "$NOTE" "### 6to4" 1)")"
check "and Python agrees it is the 6to4 prefix of 192.0.2.1" python3 -c \
  'import ipaddress; assert str(ipaddress.ip_address("2002:c000:201::1").sixtofour) == "192.0.2.1"'

section "4in6"
blk=$(note_block "$NOTE" "### 4in6" 1)
check "host A's block runs (from the note)" ip netns exec a bash -ec "$blk"
check "host B's block runs (addresses swapped)" ip netns exec b bash -ec \
  "$(swap 2001:db8:f::2 2001:db8:f::1 <<<"$blk" | sed 's|10.4.6.1/30|10.4.6.2/30|')"
check "IPv4 ping crosses the tunnel" ip netns exec a ping -c 2 -W 2 10.4.6.2
check_output "the tunnel MTU is 1452" 'mtu 1452' ip -n a link show tun4

section "A NAT64 gateway with Tayga"
check "the note's mapping example is right (c633:640a = 198.51.100.10)" python3 -c \
  'import ipaddress; assert ipaddress.ip_address("64:ff9b::c633:640a") == ipaddress.ip_address("64:ff9b::198.51.100.10")'
#   c (IPv6 only) --- lan0 [ g: Tayga ] wan0 --- s (IPv4 only, 198.51.100.10)
# s has no route back to Tayga's pool, so the ping only works through the masquerade.
for ns in c g s; do ip netns add $ns && ip -n $ns link set lo up; done
veth c eth0 g lan0
veth g wan0 s eth0
ip -n c addr add 2001:db8:1:1::10/64 dev eth0 nodad
ip -n g addr add 2001:db8:1:1::1/64 dev lan0 nodad
ip -n c -6 route add default via 2001:db8:1:1::1
ip -n g addr add 198.51.100.1/24 dev wan0
ip -n s addr add 198.51.100.10/24 dev eth0
note_block "$NOTE" "A NAT64 gateway with Tayga" 1 >/etc/tayga.conf
check "the gateway block runs (from the note)" ip netns exec g bash -ec "$(note_block "$NOTE" "A NAT64 gateway with Tayga" 2)"
sleep 2
check_output "the IPv6-only client reaches the IPv4-only server (from the note)" ' 0% packet loss' \
  ip netns exec c bash -c "$(note_block "$NOTE" "A NAT64 gateway with Tayga" 3)"
sed 's|^prefix .*|prefix 64:ff9b::/96|' /etc/tayga.conf >wkp.conf
check_output "with the well-known prefix and a private pool, Tayga wants ipv6-addr" 'ipv6-addr directive must be specified' \
  bash -c "tayga --mktun -c wkp.conf 2>&1; true"
