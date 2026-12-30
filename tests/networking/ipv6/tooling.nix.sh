#!/usr/bin/env bash
# note: networking/ipv6/tooling.md
# env: priv:nix
# timeout: 1500
# The tools Leap 16 does not package (ndisc6, ipv6calc, sipcalc, nmap, scapy), from the
# nixpkgs of tests/nixos/flake.lock. Same namespaces as tooling.sh.
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/networking/ipv6/ipv6-lib.bash"

NOTE=networking/ipv6/tooling
cd "$(mktemp -d)"
outs=$(nix build --no-link --print-out-paths --impure --expr "
  with (builtins.getFlake \"path:$NOTES_ROOT/tests/nixos\").inputs.nixpkgs.legacyPackages.\${builtins.currentSystem};
  [ iproute2 iputils radvd ndisc6 ipv6calc sipcalc nmap procps (python3.withPackages (ps: [ ps.scapy ])) ]")
mapfile -t outs <<<"$outs"
PATH=$(printf '%s/bin:' "${outs[@]}")$PATH
mkdir -p /run/netns /var/run
ipv6_topo
inh() { ip netns exec h bash -c "$1"; }
# line SECTION N: line N of the section's first block, without its trailing comment.
line() { note_block "$NOTE" "$1" 1 | sed -n "${2}p" | sed -E 's/ +#.*//'; }
R='rdisc6`, `ndisc6`'

section "rdisc6, ndisc6, rltraceroute6"
check_output "rdisc6 prints the RA's prefix" 'Prefix +: 2001:db8:1:1::/64' inh "$(line "$R" 1)"
check_output "ndisc6 prints the router's MAC" 'Target link-layer address: ([0-9A-F]{2}:){5}[0-9A-F]{2}' \
  inh "$(line "$R" 2)"
check_output "rltraceroute6 goes through the router" '2001:db8:1:1::1' inh "$(line "$R" 3)"

section "ipv6calc and sipcalc"
I='`ipv6calc` and `sipcalc`'
check_output "sipcalc expands the address" '2001:0db8:abcd:1205:0000:0000:0000:0010' bash -c "$(line "$I" 1)"
check_output "ipv6calc uncompresses" '^2001:db8:0:0:0:0:0:1$' bash -c "$(line "$I" 2)"
check_output "ipv6calc turns the MAC into the note's EUI-64 interface ID" '5054:(00)?ff:fe12:3456' bash -c "$(line "$I" 3)"
check_output "ipv6calc decodes the IPv4 inside a 6to4 address" '192\.0\.2\.1' bash -c "$(line "$I" 4)"

section "nmap"
ip netns exec t python3 -m http.server 80 --bind :: >/dev/null 2>&1 &
sleep 2
# -n: these namespaces have no DNS server, and nmap 7.991 aborts when its lookups fail.
check_output "nmap -6 finds the open port on t" '80/tcp +open' \
  inh "$(line '## `nmap`' 1 | sed 's/2001:db8:1:1::10/2001:db8:1:2::10/; s/^nmap/& -n/')"
check_output "the multicast script lists hosts on the link" 'IP: (fe80::1|2001:db8:1:1::1) +MAC' inh "$(line '## `nmap`' 2)"

section "scapy"
note_block "$NOTE" "## scapy" 1 >rs.py
check_output "the RS gets an RA back, with the prefix" 'prefix += 2001:db8:1:1::' ip netns exec h python3 rs.py
