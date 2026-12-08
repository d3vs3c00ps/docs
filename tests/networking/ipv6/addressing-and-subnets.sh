#!/usr/bin/env bash
# note: networking/ipv6/addressing-and-subnets.md
# env: priv:leap
# timeout: 900
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/networking/ipv6/ipv6-lib.bash"

NOTE=networking/ipv6/addressing-and-subnets
cd "$(mktemp -d)"
zypper -n -q install --no-recommends iputils radvd >/dev/null

section "Check the notation"
assert_eq "canonical, full, single-zero and reverse forms match the note" \
  "$(note_block "$NOTE" "Check the notation" 2)" "$(bash -c "$(note_block "$NOTE" "Check the notation" 1)")"

section "Plan on nibble boundaries"
assert_eq "subnets of the /48 and membership match the note" \
  "$(note_block "$NOTE" "Plan on nibble boundaries" 3)" "$(bash -c "$(note_block "$NOTE" "Plan on nibble boundaries" 2)")"

section "Unique local addresses"
ula=$(bash -c "$(note_block "$NOTE" "Unique local addresses" 1)")
assert_match "a random fd00::/8 /48 prefix" '^fd[0-9a-f]{2}:[0-9a-f]{4}:[0-9a-f]{4}::/48$' "$ula"
check "it is a valid /48 inside fd00::/8" python3 -c \
  "import ipaddress,sys; assert ipaddress.ip_network(sys.argv[1]).subnet_of(ipaddress.ip_network('fd00::/8'))" "$ula"

section "EUI-64"
# DAD may still run when the block prints: drop the transient "tentative" flag.
out=$(bash -c "$(note_block "$NOTE" "### EUI-64" 2)" 2>&1 | sed 's/ tentative//')
assert_match "the link-local address is built from the MAC (from the note)" \
  "$(note_block "$NOTE" "### EUI-64" 3 | sed 's/^ *//; s/ *$//')" "$out"
ip link del v0
# addr_gen_mode 1 = no link-local, 3 = stable-privacy with a random secret.
ip link add w0 type veth peer name w1
ip link set w0 address 52:54:00:12:34:56
sysctl -qw net.ipv6.conf.w0.addr_gen_mode=1
ip link set w1 up && ip link set w0 up && sleep 1
assert_eq "addr_gen_mode=1 gives no link-local address" "" "$(ip -6 addr show dev w0 scope link)"
ip link del w0
ip link add w0 type veth peer name w1
ip link set w0 address 52:54:00:12:34:56
sysctl -qw net.ipv6.conf.w0.addr_gen_mode=3
ip link set w1 up && ip link set w0 up && sleep 1
ll=$(ip -6 addr show dev w0 scope link)
assert_match "addr_gen_mode=3 gives a link-local address" 'fe80::' "$ll"
assert_no_match "addr_gen_mode=3 does not use the MAC" '5054:ff:fe12:3456' "$ll"
ip link del w0

section "Temporary addresses"
ipv6_topo
ip netns exec h bash -c "$(note_block "$NOTE" "### Temporary addresses" 1)" >/dev/null
check_output "use_tempaddr=2 adds a temporary address next to the SLAAC one" \
  'scope global temporary' retry_out 20 bash -c "ip -n h -6 addr show dev eth0 | grep temporary"
check_output "the SLAAC address is marked mngtmpaddr" 'mngtmpaddr' ip -n h -6 addr show dev eth0
# The temporary address is used once DAD has finished on it.
tmp_is_src() {
  local tmp src
  tmp=$(ip -n h -6 -o addr show dev eth0 temporary -tentative | awk '{sub(/\/.*/, "", $4); print $4}')
  src=$(ip -n h -6 route get 2001:db8:1:2::10 | grep -o 'src [^ ]*' | cut -d' ' -f2)
  [[ -n $tmp && $tmp == "$src" ]]
}
check "the temporary address is preferred for outgoing traffic" retry 10 tmp_is_src
