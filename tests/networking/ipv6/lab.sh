#!/usr/bin/env bash
# note: networking/ipv6/lab.md
# env: priv:leap
# timeout: 900
# Runs the lab's blocks in order, in this shell (later blocks use H1 and H3).
source "$NOTES_ROOT/tests/lib/assert.sh"

NOTE=networking/ipv6/lab
cd "$(mktemp -d)"
OUT=$PWD/out
zypper -n -q install --no-recommends iproute2 iputils radvd tcpdump nftables >/dev/null
# step HEADING [N]: eval block N of a section here; its output goes to $OUT.
step() { local b; b=$(note_block "$NOTE" "$1" "${2:-1}") || return 1; eval "$b" >"$OUT" 2>&1; }

section "1. Build the network"
check "the build block runs" step "## 1." 1
step "## 1." 2
check_output "h1 has a link-local address with no configuration" 'inet6 fe80::' cat "$OUT"

section "2. Make r a router"
check "the router block runs" step "## 2." 1

section "3. Watch SLAAC happen"
step "## 3." 1
check_output "tcpdump shows an RA with lifetime 30s and the onlink/auto prefix" \
  'router advertisement.*router lifetime 30s.*Flags \[onlink, auto\]' bash -c "tr '\n' ' ' <'$OUT'"
sleep 2
step "## 3." 2
check_output "h1 has a global address from the prefix" 'inet6 2001:db8:1:1:[0-9a-f:]+/64 scope global' cat "$OUT"
check_output "and a default route to the router's link-local address" 'default via fe80::' cat "$OUT"

section "4. Route between the LANs"
sleep 3 # h3's SLAAC address, past DAD
step "## 4." 1
assert_match "H1 and H3 are SLAAC addresses" 'h1=2001:db8:1:1:[0-9a-f:]+ h3=2001:db8:1:2:[0-9a-f:]+$' "$(head -1 "$OUT")"
check_output "ping h1 -> h3 succeeds" ' 0% packet loss' cat "$OUT"
check_output "tracepath goes through 2001:db8:1:1::1" '2001:db8:1:1::1' cat "$OUT"
step "## 4." 2
check_output "the router is in h1's neighbour cache" 'fe80::[0-9a-f:]+ .*router (REACHABLE|STALE|DELAY)' cat "$OUT"
step "## 4." 3
check_output "ff02::1 is answered by other hosts too (duplicates)" '\+[0-9]+ duplicates' cat "$OUT"

section "5. Break it: duplicate address"
step "## 5." 1
check_output "the duplicate is dadfailed tentative" "$H1/64 scope global dadfailed tentative" cat "$OUT"
check "the fix runs" step "## 5." 2

section "6. Break it: block Neighbor Discovery"
step "## 6." 1 || true # the ping is meant to fail
check_output "the ping fails" '100% packet loss' cat "$OUT"
check_output "the router's entry for h3 is INCOMPLETE or FAILED" "$H3 .*(INCOMPLETE|FAILED)" cat "$OUT"
check "after the fix, the ping works" step "## 6." 2

section "7. Break it: PMTU black hole"
step "## 7." 1 || true # ping -M 'do' is meant to fail
check_output "the router answers Packet too big: mtu=1280" 'Packet too big: mtu=1280' cat "$OUT"
check_output "h1 caches mtu 1280" 'mtu 1280' cat "$OUT"
step "## 7." 2 || true
check_output "with PTB dropped: 100% loss" '100% packet loss' cat "$OUT"
assert_no_match "and no error at all" 'Packet too big' "$(cat "$OUT")"
check "the fix runs" step "## 7." 3
check "a big ping works again" ip netns exec h1 ping -6 -c 1 -W 2 -s 1400 "$H3"

section "8. Break it: a forwarding host loses its default route"
step "## 8." 1
assert_eq "with forwarding on, the default route expires" "" "$(grep default "$OUT")"
step "## 8." 2
check_output "with accept_ra=2 it comes back" 'default via fe80::' cat "$OUT"

section "9. Clean up"
check "the clean-up block runs" step "## 9." 1
assert_eq "no namespaces are left" "" "$(ip netns list)"
