#!/usr/bin/env bash
# note: networking/ipv6/troubleshooting.md
# env: priv:leap
# timeout: 900
# The note's eth0 is h's eth0, and its target 2001:db8:1:2::10 is t (see ipv6-lib.bash).
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/networking/ipv6/ipv6-lib.bash"

NOTE=networking/ipv6/troubleshooting
cd "$(mktemp -d)"
zypper -n -q install --no-recommends iputils radvd tcpdump nftables iproute2 curl python3 >/dev/null
ipv6_topo
inh() { ip netns exec h bash -c "$1"; }

section "The checklist"
out=$(inh "$(note_block "$NOTE" "The checklist" 1)" 2>&1)
assert_match "IPv6 is on" 'disable_ipv6 = 0' "$out"
assert_match "the default route is from an RA" 'default via fe80::1 dev eth0 proto ra' "$out"
assert_match "the next hop is resolved" 'fe80::1 .*(REACHABLE|STALE|DELAY)' "$out"
assert_match "ping reaches the target" ' 0% packet loss' "$out"

section "No global address"
check_output "the tcpdump filter catches RAs (from the note)" 'router advertisement' \
  inh "timeout 20 $(note_block "$NOTE" "No global address" 1) -c 1 2>/dev/null"
check_output "the sysctl check runs (from the note)" 'accept_ra = 1' inh "$(note_block "$NOTE" "No global address" 2)"

section "DAD failures"
ip -n h addr add 2001:db8:1:1::1/64 dev eth0
sleep 3
check_output "a duplicate of the router's address is dadfailed" 'dadfailed tentative' ip -n h -6 addr show dev eth0
ip -n h addr del 2001:db8:1:1::1/64 dev eth0
ip netns exec h sysctl -qw net.ipv6.ip_nonlocal_bind=1
ip -n h addr add 2001:db8:1:1::77/64 dev eth0
check "ip_nonlocal_bind=1 allows binding a tentative address" ip netns exec h python3 -c \
  'import socket; s=socket.socket(socket.AF_INET6); s.bind(("2001:db8:1:1::77", 0))'

section "The default route disappears"
ip netns exec h sysctl -qw net.ipv6.conf.all.forwarding=1
sleep 35
assert_eq "with forwarding=1 the RA default route expires" "" "$(ip -n h -6 route show default)"
check "the fix runs (from the note)" inh "$(note_block "$NOTE" "The default route disappears" 1)"
check_output "with accept_ra=2 the default route comes back" 'default via fe80::1' \
  retry_out 20 ip -n h -6 route show default
ip netns exec h sysctl -qw net.ipv6.conf.all.forwarding=0

section "PMTU black hole"
ip -n r link set lan2 mtu 1280
ip -n t link set eth0 mtu 1280
out=$(inh "$(note_block "$NOTE" "PMTU black hole" 1)" 2>&1) || true # ping -M 'do' fails
assert_match "tracepath reports pmtu 1280" 'pmtu 1280' "$out"
ip -n h -6 route flush cache
check_output "ping -M 'do' gets Packet too big while ICMPv6 passes" 'Packet too big' \
  bash -c "ip netns exec h ping -6 -c 2 -W 1 -M 'do' -s 1452 2001:db8:1:2::10; true"
ip netns exec r nft add table inet bh
ip netns exec r nft 'add chain inet bh out { type filter hook output priority filter; }'
ip netns exec r nft add rule inet bh out icmpv6 type packet-too-big drop
ip -n h -6 route flush cache
out=$(ip netns exec h ping -6 -c 2 -W 1 -M 'do' -s 1452 2001:db8:1:2::10 2>&1) || true
assert_match "with Packet Too Big dropped, the pings just time out" '100% packet loss' "$out"
assert_no_match "and no error comes back" 'Packet too big' "$out"
note_block "$NOTE" "PMTU black hole" 2 >mss.nft
check "the MSS clamp ruleset is valid" nft -c -f mss.nft
ip netns exec r nft delete table inet bh
ip -n r link set lan2 mtu 1500 && ip -n t link set eth0 mtu 1500

section "NDP blocked"
check "the NS/NA capture filter compiles" tcpdump -d 'icmp6 and (ip6[40] == 135 or ip6[40] == 136)'

section "Link-local needs a zone"
# A second link on h: eth1 to namespace w, which also has fe80::1. r and w serve
# different pages, so the test sees which host answered.
ip netns add w && ip -n w link set lo up
veth h eth1 w eth0
ip -n w addr add fe80::1/64 dev eth0
mkdir -p /srv/r /srv/w && echo "host r" >/srv/r/index.html && echo "host w" >/srv/w/index.html
(cd /srv/r && ip netns exec r python3 -m http.server 80 --bind :: >/dev/null 2>&1 &)
(cd /srv/w && ip netns exec w python3 -m http.server 80 --bind :: >/dev/null 2>&1 &)
sleep 3
LL="Link-local needs a zone"
check_output "without a zone, curl reaches fe80::1 on eth0 (from the note)" '^host r$' \
  ip netns exec h bash -c "$(note_block "$NOTE" "$LL" 1 | sed -n 1p)"
check_output "with %25eth1, curl reaches the host on eth1 (from the note)" '^host w$' \
  ip netns exec h bash -c "$(note_block "$NOTE" "$LL" 1 | sed -n 2p)"
check_output "ping without a zone also picks eth0" 'from fe80::1%eth0' ip netns exec h ping -c 1 -W 2 fe80::1

section "Service bound to IPv4 only"
ip netns exec t python3 -m http.server 8000 --bind 0.0.0.0 >/dev/null 2>&1 &
sleep 2
out=$(ip netns exec t bash -c "$(note_block "$NOTE" "Service bound to IPv4 only" 1)")
assert_match "ss shows 0.0.0.0:8000, as in the note" 'LISTEN 0 +5 +0\.0\.0\.0:8000' "$out"
check_fails "IPv6 clients are refused" ip netns exec h curl -sS -m 3 'http://[2001:db8:1:2::10]:8000/'
pkill -f 'http.server 8000'
ip netns exec t python3 -m http.server 8000 --bind :: >/dev/null 2>&1 &
sleep 2
check_output "with --bind :: ss shows *:8000 (both families)" '\*:8000' ip netns exec t ss -tln

section "Happy Eyeballs hides it"
# The note's two commands, pointed at t's server (bound to ::, so both families answer).
he() { note_block "$NOTE" "Happy Eyeballs" 1 | sed -n "${1}p" | sed "s|https://example.com/|$2|"; }
check_output "curl -6 uses and reports the IPv6 peer" '^200 2001:db8:1:2::10$' \
  inh "$(he 1 'http://[2001:db8:1:2::10]:8000/')"
check_output "curl -4 uses and reports the IPv4 peer" '^200 127.0.0.1$' \
  ip netns exec t bash -c "$(he 2 'http://localhost:8000/')"
