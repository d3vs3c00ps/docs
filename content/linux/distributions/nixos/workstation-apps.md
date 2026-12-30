---
title: Programs that expect another Linux
description: Why a downloaded program does not start on NixOS, and the four ways to run it - package, nix-ld, FHS shell and Flatpak
tags: [linux, nixos, course, desktop, packages]
type: howto
status: complete
---

# Programs that expect another Linux

At the end of this lesson, you know what to do when a program from the internet does not
start on NixOS.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You know the store, from
> [[dev/nix/store]], and flakes, from [[dev/nix/flakes]].

## The problem

You download a program from a website, as you did for years. You open the archive, make the
file executable, run it, and NixOS says that it cannot start it. The file is there! For a
new user of NixOS, this is the most frustrating moment.

It is not a bug. It is the price of the store, and there are several ways to pay it.

## 1. See the problem

Take a program that is made for "any Linux": Node.js, from its own website.

```console
$ mkdir -p ~/download
$ cd ~/download
$ case $(uname -m) in aarch64) arch=arm64 ;; *) arch=x64 ;; esac
$ curl -sL https://nodejs.org/dist/v24.4.1/node-v24.4.1-linux-$arch.tar.gz | tar -xz --strip-components=1
$ ls bin/node
bin/node
$ ./bin/node --version
Could not start dynamically linked executable: ./bin/node
NixOS cannot run dynamically linked executables intended for generic
linux environments out of the box. For more information, see:
https://nix.dev/permalink/stub-ld
```

<!-- check: ./bin/node --version => Could not start dynamically linked executable -->

The message comes from NixOS. On another system without this help, you would read only
`No such file or directory`, for a file that you can see.

## 2. Understand it

Almost every program needs help to start: another small program, the **loader**, that finds
its libraries. The path of the loader is written inside the program. Ask for it:

```console
$ nix-shell -p patchelf --run "patchelf --print-interpreter bin/node"
…
/lib…/ld-linux-….so.…
$ ls /usr/lib
ls: cannot access '/usr/lib': No such file or directory
```

On Debian or Fedora, the loader is in `/lib` or `/lib64`, and the libraries are in
`/usr/lib`. On NixOS, they are in the store, each one in its own folder. The packages of
nixpkgs know these paths, because Nix made them. A program from another place does not. (The
file in `/lib` on NixOS is only a small helper: it prints the message above.)

## 3. First choice: the package

Before anything else, search on [search.nixos.org](https://search.nixos.org/packages). Most
known programs are there:

```console
$ nix-shell -p nodejs --run "node --version"
…
v24.…
```

A package is better than a download: it is updated with the system, it is in your
configuration, and a rollback works. If the license is not free, as for `vscode`, you must
accept it. Accept it by name, not for everything:

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  nixpkgs.config.allowUnfreePredicate =
    package: builtins.elem (lib.getName package) [ "vscode" ];
```

```nix title="/etc/nixos/configuration.nix (change { config, pkgs, ... }:)"
{ config, lib, pkgs, ... }:
```

It is a function that receives a package and says `true` or `false`. `builtins.elem` asks
if a value is in a list. This is for the packages of the machine, not for `nix-shell -p`.

## 4. Second choice: `nix-ld`

For a program that has no package, or that updates itself, NixOS can put a loader at the
usual place:

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  programs.nix-ld.enable = true;
```

```console
$ sudo nixos-rebuild switch
…
```

If the program still does not start, open a **new session**: the module sets variables at
the login. Here, `bash -l` does it for one command:

```console
$ bash -lc "~/download/bin/node --version"
v24.4.1
```

The program starts. `nix-ld` gives it the most common libraries. If one is missing, the
error names it, for example `libGL.so.1: cannot open shared object file`. Find the package,
and add it to the list `programs.nix-ld.libraries`.

This is also what you need for the server that VS Code installs on a machine when you
connect to it with SSH.

## 5. Third choice: a small classic Linux

Some installers do not only want a loader. They look for files in `/usr/lib` or
`/usr/share`. `buildFHSEnv` makes a command that sees a classic tree of folders. (**FHS**
is the name of the standard that says what is in `/usr`, `/lib` and `/etc`.)

```nix title="classic.nix"
let
  pkgs = import <nixpkgs> { };
in
pkgs.buildFHSEnv {
  name = "classic";
  targetPkgs = pkgs: [
    pkgs.zlib
    pkgs.openssl
  ];
  runScript = "bash";
}
```

```console
$ nix-build classic.nix
…
/nix/store/…-classic
$ ./result/bin/classic -c "ls -d /usr/lib && ./bin/node --version"
/usr/lib
v24.4.1
```

Only what runs inside `classic` sees these folders. The rest of the machine does not
change. `targetPkgs` lists the packages that must be there. It is a function: the `pkgs` in
it is a new blank, that `buildFHSEnv` fills with the same packages.

## 6. Fourth choice: Flatpak and AppImage

For programs with windows, on a workstation, two systems bring their own libraries:

```nix
{
  services.flatpak.enable = true;

  programs.appimage.enable = true;
  programs.appimage.binfmt = true;
}
```

**Flatpak** installs programs from [Flathub](https://flathub.org), each one in a box, as on
any distribution. Add Flathub once, for your machine:

<!-- not tested: Flatpak needs a desktop -->

```bash
flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
```

GNOME needs nothing more. A small desktop such as Sway also needs `xdg.portal.enable = true;`
and `xdg.portal.extraPortals = [ pkgs.xdg-desktop-portal-gtk ];`.

**AppImage** is one file that you download and run. With `binfmt`, you
start it as a normal program.

These programs are outside your configuration: a rebuild does not install them, and does
not remove them. The practice machine has no screen, so we do not try them here. The notes
[[linux/distributions/nixos/workstation]] and [[linux/desktop/index]] go further.

## 7. Choose

| Situation | Use |
| --- | --- |
| it is in nixpkgs | the package |
| one downloaded program, or a tool that updates itself | `nix-ld` |
| an installer that wants `/usr` | `buildFHSEnv` |
| a program with windows, not in nixpkgs or too old there | Flatpak |
| you need it on several machines, for a long time | make a package: part 5 of this course |

## Break it

A script from the internet begins with `#!/bin/bash`:

```console
$ printf '#!/bin/bash\necho "It works"\n' > install.sh
$ chmod +x install.sh
$ ./install.sh
…bad interpreter: No such file or directory
```

The file `install.sh` exists. What does not exist is `/bin/bash`. It is the same problem as
the loader: a path that is right elsewhere. On NixOS, `/bin` holds only `sh`, and `/usr/bin`
holds only `env`.

Two repairs. For a script of somebody else, read it first, then give it to the shell yourself:

```console
$ bash install.sh
It works
```

For your own scripts, write a first line that works on every system:

```console
$ sed -i '1s|.*|#!/usr/bin/env bash|' install.sh
$ ./install.sh
It works
```

## If you see this

| Error | What to do |
| --- | --- |
| `Could not start dynamically linked executable` | A program for another Linux. Look at the table of step 7 |
| `bad interpreter` | The first line of the script gives a path that does not exist here. Use `#!/usr/bin/env bash` |
| `cannot open shared object file` | The loader works, but a library is missing. Add its package to `programs.nix-ld.libraries` |

<!-- check: printf '#!/bin/bash\n' > old.sh; chmod +x old.sh; ./old.sh => bad interpreter -->
<!-- check: bash -lc 'NIX_LD_LIBRARY_PATH=/none ~/download/bin/node --version' => cannot open shared object file -->

## Exercises

**1.** `ls /bin /usr/bin`. What is there, and why so little?

> [!example]- Solution
> ```console
> $ ls /bin /usr/bin
> /bin:
> sh
> …
> /usr/bin:
> env
> ```
> Too many scripts in the world begin with `#!/bin/sh` or `#!/usr/bin/env`. NixOS keeps
> these two for them.

**2.** A program says that it cannot open `libpq.so.5`. Which package do you add?

> [!tip]- Hint
> It is the library of PostgreSQL. Look for a package with `libpq` in its name.

> [!example]- Solution
> ```console
> $ ls $(nix-build '<nixpkgs>' -A libpq --no-out-link)/lib
> …
> libpq.so.5
> …
> ```
>
> ```nix
> { pkgs, ... }:
> {
>   programs.nix-ld.libraries = [ pkgs.libpq ];
> }
> ```

**3.** You find a program in nixpkgs, but the version is old. What can you do, without
leaving Nix?

> [!tip]- Hint
> You can use two versions of nixpkgs at the same time: [[dev/nix/pinning]].

> [!example]- Solution
> Take this package from the branch `nixos-unstable`, which has the newest versions:
>
> ```console
> $ nix-instantiate --eval -E '(import (fetchTarball "https://channels.nixos.org/nixos-unstable/nixexprs.tar.xz") { }).nodejs.version'
> …
> ```
> In a flake, add a second input. Keep the rest of the machine on the release.

## Questions

1. The file is there, and the system says "No such file or directory". What is missing?
2. Why is the package from nixpkgs the first choice?
3. You installed a program with Flatpak. Does a NixOS rollback remove it?

> [!success]- Answers
> 1. The loader, or the interpreter in the first line of a script.
> 2. It is in the configuration, so updates, rollbacks and a second machine are free.
> 3. No. It is outside the configuration.

## Recap

| New | Meaning |
| --- | --- |
| loader | the small program that starts another one, and finds its libraries |
| `programs.nix-ld.enable` | a loader at the usual place, for downloaded programs |
| `buildFHSEnv` | a command that sees a classic `/usr` and `/lib` |
| Flatpak, AppImage | programs that bring their own libraries |
| `#!/usr/bin/env bash` | the first line of a script that works everywhere |

This is the end of part 4. Your machine, your tools and your settings are in files, with
their exact versions. The next part shows how packages are made.

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 28 of 43. Previous: [[linux/distributions/nixos/home-manager|Your home folder too]]. Next: [[dev/nix/package-a-script|Package a script]].
