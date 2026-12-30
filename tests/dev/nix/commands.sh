#!/usr/bin/env bash
# note: dev/nix/commands.md
# env: nixos
# nixos: ../../nixos/learn.nix
# timeout: 1800
# Every command in the tables of the note runs here, with real values for its words in
# capitals. A new row is tested without a change to this file, or fails.
source "$NOTES_ROOT/tests/lib/assert.sh"
source "$NOTES_ROOT/tests/lib/nixos.sh"

export NIX_CONFIG='experimental-features = nix-command flakes'
SYS=$(nix eval --impure --raw --expr builtins.currentSystem)
cd "$(mktemp -d)" && git init -q
git config --global user.name t && git config --global user.email t@example.org
echo 'result*' >.gitignore
echo 'with import <nixpkgs> { }; { inherit jq; }' >file.nix
echo '{ two = 1 + 1; }' >value.nix
echo '{ imports = [ /etc/nixos/configuration.nix ]; }' >module.nix
echo 'with import <nixpkgs> { }; mkShell { packages = [ jq ]; }' >shell.nix
cat >flake.nix <<NIX
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
  outputs =
    { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.$SYS;
    in
    {
      two = 2;
      packages.$SYS.jq = pkgs.jq;
      devShells.$SYS.default = pkgs.mkShell { packages = [ pkgs.jq ]; };
      formatter.$SYS = pkgs.nixfmt-tree;
    };
}
NIX
git add . && git commit -qm start
# The link keeps the path when the note's garbage collection runs.
A=$(nix-build -o result-a -E 'with import <nixpkgs> { }; runCommand "a" { } "echo log-line; echo ${jq} > $out"' 2>/dev/null)
B=$(nix-store --query --references "$A")
URL=https://raw.githubusercontent.com/NixOS/nixpkgs/c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684/COPYING

ran=0
while IFS= read -r cmd; do
  case $cmd in
    nixos-rebuild* | "sudo nixos-rebuild"* | nixos-option*)
      skip "$cmd" "tested in the lessons on the machine: generations, deploy, find-packages-and-options" && continue ;;
    nix-copy-closure* | "nix copy"*)
      skip "$cmd" "needs a second machine: tested in closures-and-caches" && continue ;;
    "nix search"*)
      skip "$cmd" "evaluates all of nixpkgs: several minutes" && continue ;;
  esac
  real=$cmd
  # The commands that open something get one thing to do, then close.
  case $cmd in
    "nix-shell" | "nix-shell -p jq") real+=" --run true" ;;
    "nix develop" | "nix shell "*) real+=" -c true" ;;
    "nix repl"*) real="echo :q | $cmd" ;;
    nixfmt*) real="nix-shell -p nixfmt --run '$cmd'" ;;
    *configuration*) real=${cmd/FILE/module.nix} && real=${real/config.NAME/config.time.timeZone} ;;
    *--strict*) real=${cmd/FILE/value.nix} ;;
  esac
  real=${real//.#NAME/.#$([[ $cmd == "nix eval"* ]] && echo two || echo jq)}
  [[ $cmd == *nix-channel* ]] && real=${real/NAME/nixos}
  real=${real//update NAME/update nixpkgs}
  real=${real//-A NAME/-A jq}
  real=${real//FILE/file.nix}
  real=${real//PATH/$A}
  real=${real//A B/$A $B}
  real=${real//OLD NEW//run/current-system $A}
  real=${real//URL/$URL}
  check "$cmd" bash -c "$real"
  ran=$((ran + 1))
done < <(sed '/^## Commands to forget/,$d' "$NOTES_ROOT/content/dev/nix/commands.md" |
  sed -n '/^## Try/,$p' | grep '^|' | cut -d'|' -f3- | grep -o '`[^`]*`' | tr -d '`' |
  grep -E '^(sudo )?nix' | sort -u)
check "the note has at least 35 commands that ran" test "$ran" -ge 35

section "What the note says beside the tables"
check_output "--eval shows the first level only" '\{ a = <CODE>; \}|\{ a = \{ \.\.\. \}; \}|<CODE>' \
  nix-instantiate --eval --expr '{ a = 1 + 1; }'
check_output "nix eval shows it all" '\{ a = \{ b = 2; \}; \}' nix eval --expr '{ a = { b = 1 + 1; }; }'
nix copy --no-check-sigs --to "$PWD/other" "$A" 2>/dev/null
check_fails "verify reports a path that came without a signature" nix store verify --store "$PWD/other" "$A"
check "with --no-trust, the same path is fine" nix store verify --no-trust --store "$PWD/other" "$A"
check_output "nix-shell -p brings a compiler" 'gcc|cc' nix-shell -p jq --run 'command -v cc'
check_fails "nix shell does not" nix shell nixpkgs#jq -c sh -c 'command -v cc'
check_fails "nix eval refuses <nixpkgs>" nix eval --expr '<nixpkgs>'
check "unless --impure" nix eval --impure --expr '<nixpkgs>'
old=$(nix-prefetch-url "$URL" 2>/dev/null)
check_output "the old form of a hash fails with hash =" 'does not include a type' bash -c \
  "nix-build -E 'with import <nixpkgs> { }; fetchurl { url = \"$URL\"; hash = \"$old\"; }' 2>&1; true"
check "and works with sha256 =" nix-build --no-out-link -E \
  "with import <nixpkgs> { }; fetchurl { url = \"$URL\"; sha256 = \"$old\"; }"
check_output "nix store prefetch-file gives the sha256- form" 'sha256-' nix store prefetch-file "$URL"
check_output "nix profile install is an old name" "deprecated alias for 'add'" \
  nix profile install "path:$PWD#jq"
note_opts=$(sed -n '/^```nix$/,/^```$/p' "$NOTES_ROOT/content/dev/nix/commands.md" | grep -v '```')
check_output "the setting that turns the new commands on" 'flakes.*nix-command|nix-command.*flakes' \
  nix-instantiate --eval --strict '<nixpkgs/nixos>' -A config.nix.settings.experimental-features --arg configuration "$note_opts"
