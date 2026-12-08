#!/usr/bin/env bash
# note: networking/ipv6/tips.md
# env: priv:leap
# timeout: 600
source "$NOTES_ROOT/tests/lib/assert.sh"

NOTE=networking/ipv6/tips
cd "$(mktemp -d)"
zypper -n -q install --no-recommends curl python3 >/dev/null

section "Writing addresses"
out=$(bash -c "$(note_block "$NOTE" "Writing addresses" 1)" 2>&1)
assert_eq "a socket bound to :: answers on ::1 and on 127.0.0.1" $'200\n200' "$out"
pkill -f 'http.server 8000'
check "the prefixes in the table are valid networks" python3 - "$NOTES_ROOT/content/$NOTE.md" <<'EOF'
import ipaddress, re, sys
text = open(sys.argv[1]).read().split("## Writing addresses")[0]
for p in re.findall(r"`([0-9a-f:]+/\d+)`", text):
    ipaddress.ip_network(p)
EOF

section "Linux sysctls"
# Every sysctl named in the two tables exists on this kernel.
keys=$(sed -n '/^## Linux sysctls/,/^## Good habits/p' "$NOTES_ROOT/content/$NOTE.md" | grep '^| `' | sed -E 's/^\| `([^`]*)`.*/\1/')
while IFS= read -r k; do
  if [[ $k == net.* ]]; then p=/proc/sys/${k//.//}; else p=/proc/sys/net/ipv6/conf/all/$k; fi
  if [[ $k == *gc_thresh* ]]; then
    skip "sysctl $k exists" "kernel-wide, only visible in the host's initial network namespace"
  elif [[ $k == accept_ra_rt_info_max_plen && ! -e $p ]]; then
    skip "sysctl $k exists" "needs CONFIG_IPV6_ROUTE_INFO, which this kernel lacks"
  else
    assert_file "sysctl $k exists" "$p"
  fi
done <<<"$keys"
