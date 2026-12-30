#!/usr/bin/env bash
# note: linux/distributions/nixos/impermanence.md
# env: nixos
# timeout: 900
# Evaluated as a normal host: an empty root at boot needs a machine that boots.
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/lib/nixos.sh"
export -f nixos_eval

section "The configuration"
check_output "without the module, environment.persistence does not exist" "option .environment.persistence. does not exist" \
  bash -c 'nixos_eval --host --block "## The configuration" 1 system.build.toplevel.drvPath 2>&1; true'
imp=$(nix eval --impure --raw --expr '(builtins.getFlake "path:/repo/tests/nixos").inputs.impermanence.outPath')
# shellcheck disable=SC2089,SC2090 # the quotes are for Nix, not for the shell
NIXOS_MODULE="{ notes, ... }: { imports = [ $imp/nixos.nix (notes.module \"## The configuration\" 1) ]; }"
# shellcheck disable=SC2090
export NIXOS_MODULE
check_output "with the impermanence module, root is a tmpfs" '"tmpfs"' nixos_eval --host 'fileSystems."/".fsType'
mounts=$(nix eval --impure --json --expr "
  let c = ((builtins.getFlake \"path:/repo/tests/nixos\").lib.system {
    container = false; note = \"$NIXOS_NOTE\"; module = $NIXOS_MODULE; }).config;
  in map (m: { inherit (m) what where; }) (c.boot.initrd.systemd.mounts ++ c.systemd.mounts)" 2>&1)
assert_match "and /var/log is bind-mounted from /persist" '"what":"(/sysroot)?/persist/var/log","where":"(/sysroot)?/var/log"' "$mounts"
check_output "/persist is mounted in the initrd" '^true$' nixos_eval --host 'fileSystems."/persist".neededForBoot'
check "the whole system evaluates" nixos_eval --host system.build.toplevel.drvPath
unset NIXOS_MODULE
check_output "the flake gives nixosModules.impermanence" '^true$' nix eval --impure --expr \
  '(builtins.getFlake "path:/repo/tests/nixos").inputs.impermanence.nixosModules ? impermanence'
skip "the root is empty after a restart" "needs a machine that boots; a VM test, CI only"
