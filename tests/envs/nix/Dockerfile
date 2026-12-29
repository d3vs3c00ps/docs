# For the NixOS notes that run with the nix CLI alone (language, derivations, flakes).
FROM nixos/nix:2.35.6
RUN mkdir -p /etc/nix && echo "experimental-features = nix-command flakes" >> /etc/nix/nix.conf
# The image has grep and coreutils, but tests/lib needs awk, sed and cmp too. Same
# nixpkgs revision as tests/nixos/flake.lock, so the store shares the packages.
ARG NIXPKGS=c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684
RUN nix profile add \
      github:NixOS/nixpkgs/$NIXPKGS#gawk \
      github:NixOS/nixpkgs/$NIXPKGS#gnused \
      github:NixOS/nixpkgs/$NIXPKGS#diffutils \
    && nix-collect-garbage >/dev/null
WORKDIR /work
