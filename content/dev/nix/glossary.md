---
title: Nix and NixOS glossary
description: Every Nix word of the course in one or two sentences, with the lesson that explains it
tags: [nix, nixos, glossary]
type: reference
status: complete
---

# Nix and NixOS glossary

> [!note] Not tested locally
> A list of words, with nothing to run. The lessons it links to are tested.

Each word links to the lesson that explains it. For commands, see
[[dev/nix/commands]].

## The words you meet first

| Word | Meaning |
| --- | --- |
| Nix | The tool that builds and installs packages, and the language it reads |
| NixOS | The Linux distribution made with Nix: files describe the whole machine |
| nixpkgs | The collection of all the packages, and of the NixOS modules, in one Git repository |
| store | `/nix/store`: one folder or file for each thing that Nix made. Nothing in it changes |
| derivation | The complete recipe of a package, that Nix can build |
| generation | A complete system that NixOS keeps, with a number, so that you can go back |
| option | A setting that a NixOS module declares, such as `time.timeZone` |
| flake | A folder with a `flake.nix`: its inputs have fixed versions, its outputs a fixed form |

## A to F

| Word | Meaning | Lesson |
| --- | --- | --- |
| activate | Make a built system the running one: change `/etc`, start and stop services | [[linux/distributions/nixos/first-configuration\|Your first configuration]] |
| age | A tool that encrypts files, used by sops | [[linux/distributions/nixos/first-secret\|Your first secret]] |
| argument | The value that you give to a function | [[dev/nix/functions\|Functions]] |
| assertion | A rule in a module. It stops the rebuild with a message when you break it | [[linux/distributions/nixos/write-a-module\|Write your own module]] |
| attribute | One name with its value, in an attribute set | [[dev/nix/first-steps\|First steps with Nix]] |
| attribute set | `{ name = value; }`: several names with their values | [[dev/nix/first-steps\|First steps with Nix]] |
| binary cache | A server that has paths already built. Also called a substituter | [[dev/nix/closures-and-caches\|Closures and binary caches]] |
| boolean | `true` or `false` | [[dev/nix/values\|Values]] |
| build | Run the recipe of a derivation, to make its store path | [[dev/nix/first-derivation\|What a package really is]] |
| `callPackage` | Call the function of a package file, with its arguments taken from `pkgs` | [[dev/nix/package-a-script\|Package a script]] |
| canary | The first server that gets a change, before the others | [[linux/distributions/nixos/ci-and-rollout\|Check, then roll out]] |
| channel | An address where Nix finds nixpkgs for one release. It moves with time | [[linux/distributions/nixos/keep-it-running\|Keep the machine running]] |
| closure | A store path, and everything it needs, and everything that those need | [[dev/nix/closures-and-caches\|Closures and binary caches]] |
| `config` | In a module: the final value of every option | [[linux/distributions/nixos/module-system\|How NixOS puts the files together]] |
| derivation | The complete recipe of a package, in a `.drv` file | [[dev/nix/first-derivation\|What a package really is]] |
| dev shell | The tools of one project, that `nix develop` opens | [[dev/nix/dev-shells\|A shell for each project]] |
| disko | A tool that describes disks and partitions as NixOS options | [[linux/distributions/nixos/install-with-disko\|Install a machine from the repository]] |
| evaluate | Work out the value of an expression. Nothing is built yet | [[dev/nix/first-steps\|First steps with Nix]] |
| expression | A piece of Nix code that has a value | [[dev/nix/first-steps\|First steps with Nix]] |
| FHS | The usual folders of Linux, such as `/usr/bin` and `/lib`. On NixOS they are almost empty | [[linux/distributions/nixos/workstation-apps\|Programs that expect another Linux]] |
| `finalAttrs` | The attributes of a package as they are after every change | [[dev/nix/best-practices\|Best practices for Nix files]] |
| flake | A folder with a `flake.nix`: inputs and outputs | [[dev/nix/flakes\|Flakes]] |
| `flake.lock` | The exact version of each input of a flake | [[dev/nix/flakes\|Flakes]] |
| function | `name: result`: a result with a blank to fill | [[dev/nix/functions\|Functions]] |

## G to M

| Word | Meaning | Lesson |
| --- | --- | --- |
| garbage collection | Remove the store paths that nothing needs | [[dev/nix/store\|The store]] |
| generation | A complete system that NixOS keeps, with a number | [[linux/distributions/nixos/generations\|Go back to an older system]] |
| hash | A short text worked out from a content. Another content gives another hash | [[dev/nix/store\|The store]] |
| home-manager | Options for the files and programs of one user | [[linux/distributions/nixos/home-manager\|Your home folder too]] |
| hook | In a package: your lines before or after a phase, or a package that adds work to the phases. In Git: a script that runs before a commit | [[dev/nix/package-from-source\|Package a program from its source]] |
| import from derivation | A build that Nix must run during the evaluation. Avoid it | [[dev/nix/best-practices#20. Do not build while you evaluate\|Best practices]] |
| `inherit` | `inherit name;` is short for `name = name;` | [[dev/nix/names-and-strings\|Names and texts]] |
| input | In a flake: another repository that it uses | [[dev/nix/flakes\|Flakes]] |
| interpolation | `"${name}"`: a value put inside a text | [[dev/nix/names-and-strings\|Names and texts]] |
| lambda | The name that Nix gives to a function in its messages | [[dev/nix/functions\|Functions]] |
| laziness | Nix works out a value only when something needs it | [[dev/nix/files-and-laziness\|Several files, and only what is needed]] |
| `lib` | The library of functions of nixpkgs | [[dev/nix/transform-data\|From one list to a whole configuration]] |
| list | `[ 22 80 ]`: values in order, without commas | [[dev/nix/values\|Values]] |
| loader | The small program that starts another one and finds its libraries | [[linux/distributions/nixos/workstation-apps\|Programs that expect another Linux]] |
| merge | How NixOS makes one value from several definitions of an option | [[linux/distributions/nixos/module-system\|How NixOS puts the files together]] |
| `mkDefault`, `mkForce` | A weak value, that a normal one replaces. A strong value, that replaces the others | [[linux/distributions/nixos/module-system\|How NixOS puts the files together]] |
| `mkIf` | A value that counts only when a condition is true | [[linux/distributions/nixos/module-system\|How NixOS puts the files together]] |
| module | A file with a part of the configuration. It can declare options and give settings | [[linux/distributions/nixos/split-configuration\|Several files, in Git]] |

## N to R

| Word | Meaning | Lesson |
| --- | --- | --- |
| nixos-anywhere | A tool that installs NixOS on another machine over SSH | [[linux/distributions/nixos/install-with-disko\|Install a machine from the repository]] |
| `<nixpkgs>` | The nixpkgs that this machine has today, found with `NIX_PATH` | [[dev/nix/pinning\|The same version everywhere]] |
| `npins` | A tool that writes the pins of a folder in a file, without flakes | [[dev/nix/pinning\|The same version everywhere]] |
| option | A setting that a module declares, with a type | [[linux/distributions/nixos/find-packages-and-options\|Find packages and options]] |
| output | What a flake gives; also what a derivation makes, at the path `$out` | [[dev/nix/flakes\|Flakes]] |
| overlay | A function that changes `pkgs` for a whole machine | [[dev/nix/change-a-package\|Change a package of nixpkgs]] |
| override | Call the recipe of a package again with other arguments | [[dev/nix/change-a-package\|Change a package of nixpkgs]] |
| `overrideAttrs` | Change the attributes of the derivation of a package | [[dev/nix/change-a-package\|Change a package of nixpkgs]] |
| package | A program or a file, ready for the store | [[linux/distributions/nixos/find-packages-and-options\|Find packages and options]] |
| patch | A small file that describes a change in a source | [[dev/nix/change-a-package\|Change a package of nixpkgs]] |
| path | `./file` or `/etc/hosts`, without quotes: a value that names a file | [[dev/nix/values\|Values]] |
| phase | A step of a build: unpack, configure, build, install … | [[dev/nix/package-from-source\|Package a program from its source]] |
| pin | Write the exact version of something in a file | [[dev/nix/pinning\|The same version everywhere]] |
| `rec` | A set whose attributes can use each other. Prefer `let` | [[dev/nix/best-practices\|Best practices for Nix files]] |
| recipe | Another word for derivation, in this course | [[dev/nix/first-derivation\|What a package really is]] |
| reference | A store path that is written inside another one, which needs it | [[dev/nix/store\|The store]] |
| registry | The list of short names for flakes: `nixpkgs` in `nixpkgs#jq` is one | [[dev/nix/commands\|Nix commands, old and new]] |
| REPL | `nix repl`: ask Nix questions, one line at a time | [[dev/nix/first-steps\|First steps with Nix]] |
| reproducible | The same files give the same result, on another machine or in two years | [[dev/nix/pinning\|The same version everywhere]] |
| role | A module with an `enable` option, for one duty of a server | [[linux/distributions/nixos/several-hosts\|One repository for all your machines]] |
| rollback | Go back to an older generation | [[linux/distributions/nixos/generations\|Go back to an older system]] |

## S to Z

| Word | Meaning | Lesson |
| --- | --- | --- |
| sandbox | The closed room of a build: no home folder, only what the recipe names, and no network except for a download with a known hash | [[dev/nix/first-derivation\|What a package really is]] |
| signature | The proof that a store path comes from a key you trust | [[dev/nix/closures-and-caches\|Closures and binary caches]] |
| sops, sops-nix | A tool that encrypts files for several keys, and the NixOS module that opens them | [[linux/distributions/nixos/first-secret\|Your first secret]] |
| `stateVersion` | The release of the first installation. Modules read it to keep old data working | [[linux/distributions/nixos/keep-it-running\|Keep the machine running]] |
| `stdenv` | The standard tools and phases to build a package | [[dev/nix/package-from-source\|Package a program from its source]] |
| store path | `/nix/store/HASH-NAME-VERSION` | [[dev/nix/store\|The store]] |
| string | A text, between `"` or `''` | [[dev/nix/values\|Values]] |
| submodule | A set with its own options, inside an option | [[linux/distributions/nixos/module-settings\|Settings for any program]] |
| substituter | A server that has paths already built. Also called a binary cache | [[dev/nix/closures-and-caches\|Closures and binary caches]] |
| system | The processor and the kernel, such as `x86_64-linux`. Also: the whole NixOS machine, once built | [[dev/nix/flakes\|Flakes]] |
| trace | In an error: the way Nix took to arrive there | [[dev/nix/reading-errors\|Read any Nix error]] |
| type | The kind of a value: text, number, list … An option accepts one type | [[dev/nix/values\|Values]] |
| update, `//` | `a // b`: the attributes of both sets. The right one wins | [[dev/nix/best-practices\|Best practices for Nix files]] |
| `with` | `with pkgs;`: also look for names in `pkgs` | [[dev/nix/names-and-strings\|Names and texts]] |
| wrapper | A small script that sets paths or variables, then starts the real program | [[dev/nix/package-a-python-program\|Package a Python program]] |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].
