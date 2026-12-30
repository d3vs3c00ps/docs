---
title: Nix commands, old and new
description: The nix-build and nix-shell commands beside the nix build and nix shell ones, by task, and which one to use
tags: [nix, nixos, cli]
type: reference
status: complete
---

# Nix commands, old and new

Nix has two families of commands. The old ones have a dash: `nix-build`. The new ones are
words after `nix`: `nix build`. Both use the same store, and both are in the documents that
you find on the internet.

| | Old: `nix-build`, `nix-shell` … | New: `nix build`, `nix run` … |
| --- | --- | --- |
| Reads | a `.nix` file, `<nixpkgs>` | a flake, such as `.#NAME` or `nixpkgs#NAME`; a file with `--file` |
| Version of nixpkgs | the channel; on a flake machine, the nixpkgs of the system | `flake.lock` |
| Status | stable | experimental: you turn it on, and details can change |
| In the course | parts 1 to 3 | from [[dev/nix/flakes]] |

To turn the new commands on, on NixOS:

```nix
{
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
}
```

> [!warning] They do not do the same thing
> `nix-shell -p jq` also brings a compiler, `make` and the variables of a build.
> `nix shell nixpkgs#jq` only adds the programs to `PATH`.
>
> They can also give two versions of `jq`: the first asks the channel, the second a list of
> known flakes, the **registry**. On a machine built from a flake, both use the nixpkgs of the
> system. In a project, use its own flake.

The tables use `.` for the flake in this folder. In place of `nixpkgs#jq`, any flake works.

## Try and run a program

| Task | Old | New |
| --- | --- | --- |
| Run one command with a package | `nix-shell -p jq --run "jq --version"` | `nix run nixpkgs#jq -- --version` |
| Open a shell with a package | `nix-shell -p jq` | `nix shell nixpkgs#jq` |
| Open the shell of a project | `nix-shell` (`shell.nix`) | `nix develop` (`devShells`) |
| Search for a package | [search.nixos.org](https://search.nixos.org/packages) | `nix search nixpkgs jq` |

## Evaluate and build

| Task | Old | New |
| --- | --- | --- |
| Show a value | `nix-instantiate --eval --strict FILE` | `nix eval .#NAME` |
| Show a value typed here | `nix-instantiate --eval --expr '1 + 1'` | `nix eval --expr '1 + 1'` |
| Explore | `nix repl --file FILE` | `nix repl .` |
| Build | `nix-build FILE -A NAME` | `nix build .#NAME` |
| Build, without the link `result` | `nix-build FILE --no-out-link` | `nix build .#NAME --no-link --print-out-paths` |
| Get the recipe (`.drv`), build nothing | `nix-instantiate FILE -A NAME` | `nix path-info --derivation .#NAME` |
| Find the recipe of a path | `nix-store --query --deriver PATH` | |
| Read a recipe | | `nix derivation show PATH` |
| Read the output of a build again | `nix-store --read-log PATH` | `nix log PATH` |
| Run the checks | | `nix flake check` |
| Format | `nixfmt FILE` | `nix fmt` |

`nix-instantiate --eval` shows only the first level of a set. `--strict` shows it all, and
`nix eval` always does. `nix eval` refuses `<nixpkgs>`, unless you add `--impure`. `nix fmt`
needs a `formatter` in the outputs of the flake.

## Versions

| Task | Old | New |
| --- | --- | --- |
| Move everything to the newest version | `sudo nix-channel --update` | `nix flake update` |
| Move one channel or input only | `sudo nix-channel --update NAME` | `nix flake update NAME` |
| See where nixpkgs comes from | `sudo nix-channel --list` | `nix flake metadata` |
| See the version in use | `nix-instantiate --eval '<nixpkgs>' -A lib.version` | `nix eval --inputs-from . nixpkgs#lib.version` |
| Get the hash of a download | `nix-prefetch-url URL` | `nix store prefetch-file URL` |

The old command for a hash writes a short form, that works only with `sha256 = `. The new one
writes `sha256-…`, for `hash = `. For `fetchTarball`, `fetchzip` and `fetchFromGitHub`, add
`--unpack` to either command: their hash is the one of the unpacked files.

## Look into the store

| Task | Old | New |
| --- | --- | --- |
| What does this path need? | `nix-store --query --references PATH` | `nix path-info --json --json-format 2 PATH` |
| Its whole closure | `nix-store --query --requisites PATH` | `nix path-info --recursive PATH` |
| Size of the closure | | `nix path-info -Sh PATH` |
| Why does A need B? | | `nix why-depends A B` |
| What keeps this path? | `nix-store --query --roots PATH` | |
| Compare two systems | | `nix store diff-closures OLD NEW` |
| Copy to another machine | `nix-copy-closure --to HOST PATH` | `nix copy --to ssh://HOST PATH` |
| Check the store for damage | `nix-store --verify --check-contents` | `nix store verify --all --no-trust` |
| Remove what nothing needs | `nix-collect-garbage` | `nix store gc` |

Without `--no-trust`, `nix store verify` also reports each path that came without a
signature, even when nothing is damaged.

Use `sudo` to clean a whole machine: without it, the old generations of the system stay.
`nix-collect-garbage` also deletes old generations with `--delete-older-than 30d`, or all of
them with `--delete-old`. `nix store gc` never does.

## Commands of NixOS

These are the same with both families. Add `--flake .` when the machine is a flake.

| Task | Command |
| --- | --- |
| Build the system, change nothing | `nixos-rebuild build` |
| Use it until the next reboot | `sudo nixos-rebuild test` |
| Use it now and after a reboot | `sudo nixos-rebuild switch` |
| Use it from the next reboot | `sudo nixos-rebuild boot` |
| Go back | `sudo nixos-rebuild switch --rollback` |
| List the generations | `nixos-rebuild list-generations` |
| Change another machine | `nixos-rebuild switch --flake .#NAME --target-host USER@HOST --ask-sudo-password` |
| Read an option | `nixos-option NAME` |
| Read an option of a file, before you use it | `nix-instantiate --eval --strict '<nixpkgs/nixos>' --arg configuration ./FILE -A config.NAME` |
| Get the recipe of the whole system | `nix-instantiate '<nixpkgs/nixos>' --arg configuration ./FILE -A system` |

## Commands to forget

Old pages use these. Do not follow them on NixOS:

| Command | Why | Prefer |
| --- | --- | --- |
| `nix-env -iA nixos.jq` | installs outside your configuration: nobody sees it, and an upgrade of the system leaves it behind | `environment.systemPackages`, or `nix-shell -p` |
| `nix profile install`, `nix profile add` | the same | the same |
| `nix-channel --add` in a project | the version depends on the machine | `flake.lock`, or `npins` |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].
