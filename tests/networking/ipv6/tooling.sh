#!/usr/bin/env bash
# note: networking/ipv6/tooling.md
# env: priv:leap
# timeout: 900
# The tools packaged in Leap 16. ndisc6, ipv6calc, sipcalc, nmap and scapy are tested in
# tooling.nix.sh. The note's eth0 is h's, its target 2001:db8:1:2::10 is t.
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/networking/ipv6/ipv6-lib.bash"

NOTE=networking/ipv6/tooling
cd "$(mktemp -d)"
zypper -n -q install --no-recommends iputils radvd tcpdump traceroute mtr bind-utils dnsmasq curl python3 >/dev/null
ipv6_topo
inh() { ip netns exec h bash -c "$1"; }

section "ip"
check "every ip -6 command in the note runs" inh "set -e; $(note_block "$NOTE" '## `ip`' 1)"
check_output "ip -br -6 addr is one line per interface" '^eth0 +UP +2001:db8:1:1:' ip -n h -br -6 addr

section "ping and tracepath"
out=$(inh "$(note_block "$NOTE" "ping\` and \`tracepath" 1)" 2>&1)
check "every ping and tracepath line succeeds" inh "set -e; $(note_block "$NOTE" "ping\` and \`tracepath" 1)"
assert_match "ff02::1 is answered by the router's link-local address" 'from fe80::1%eth0' "$out"
assert_match "tracepath reports the path MTU" 'pmtu [0-9]+' "$out"

section "traceroute and mtr"
out=$(inh "set -e; $(note_block "$NOTE" "traceroute\` and \`mtr" 1)" 2>&1)
assert_match "traceroute shows the router" '2001:db8:1:1::1 ' "$out"
assert_match "mtr reaches the target" '2001:db8:1:2::10' "$out"

section "ss"
ip netns exec h python3 -m http.server 8080 --bind :: >/dev/null 2>&1 &
sleep 2
out=$(inh "$(note_block "$NOTE" '## `ss`' 1)" 2>&1) || true
assert_match "a socket on :: is shown as *:8080" '\*:8080' "$out"

section "tcpdump"
filters=$(sed -n '/^## `tcpdump`/,/^```/p' "$NOTES_ROOT/content/$NOTE.md" | grep '^| `' | sed -E 's/^\| `([^`]*)`.*/\1/')
while IFS= read -r f; do
  check "the filter '$f' compiles" tcpdump -d "$f"
done <<<"$filters"
(sleep 2; ip netns exec h ping -6 -c 3 -i 0.5 2001:db8:1:1::1 >/dev/null) &
check_output "tcpdump -v icmp6 captures (from the note)" 'ICMP6' \
  inh "timeout 10 $(note_block "$NOTE" '## `tcpdump`' 1) -c 2 2>/dev/null"

section "radvdump"
check_output "radvdump prints the router's RA in radvd.conf syntax" 'prefix 2001:db8:1:1::/64' \
  inh "timeout 15 $(note_block "$NOTE" '## `radvdump`' 1); true"

section "DNS: dig"
ip netns exec h dnsmasq --no-resolv --no-hosts --listen-address=::1 --bind-interfaces \
  --host-record=example.com,2001:db8::1 --pid-file=/tmp/dns.pid
# The note's commands, asking the local dnsmasq; the last one names a public resolver.
dg() { note_block "$NOTE" 'DNS: `dig`' 1 | sed -n "${1}p" | sed -E 's/ +#.*//; s/@[^ ]+//' | sed 's/$/ @::1/'; }
check_output "dig +short AAAA" '^2001:db8::1$' inh "$(dg 1)"
check_output "dig -x builds the ip6.arpa name and gets the PTR" '^example.com.$' inh "$(dg 2)"
check_output "dig -6 queries over IPv6" '2001:db8::1' inh "$(dg 3)"

section "curl"
ip netns exec r python3 -m http.server 80 --bind :: >/dev/null 2>&1 &
ip netns exec t python3 -m http.server 80 --bind :: >/dev/null 2>&1 &
sleep 2
c() { note_block "$NOTE" '## `curl`' 1 | sed -n "${1}p" | sed -E 's/ +#.*//'; }
check_output "curl -6 prints the remote IPv6 address" '^2001:db8:1:2::10$' \
  inh "$(c 1 | sed 's|https://example.com/|http://[2001:db8:1:2::10]/|')"
check "curl -g with a bracketed address" inh "$(c 2) -f -sS -o /dev/null"
check "curl to a link-local address with %25 and --interface" inh "$(c 3) -f -sS -o /dev/null"
