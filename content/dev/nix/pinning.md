---
title: The same version everywhere
description: See which nixpkgs a file really uses, pin it with a commit and a hash, and manage the pin with npins
tags: [nix, course]
type: howto
status: complete
---

# The same version everywhere

At the end of this lesson, a file that you write today gives the same programs on another
machine, and in two years.

> [!info] Start point
> Your practice machine, as `alice`. You know `import`, from
> [[dev/nix/files-and-laziness]], and the channel, from
> [[linux/distributions/nixos/keep-it-running]].

## The problem

You write a small file with the tools of your team, and send it to a colleague. It works
for you. For them, a tool has another version, and a test fails. You have the same file!

But the file says `<nixpkgs>`, and this is not the same thing on the two machines.

## 1. What is `<nixpkgs>`?

```console
$ nix-instantiate --eval '<nixpkgs>' -A lib.version
"26.11.…"
$ echo $NIX_PATH
nixpkgs=/nix/var/nix/profiles/per-user/root/channels/nixos:…
```

`NIX_PATH` is a variable like `PATH`. Nix looks in it for the name between `< >`, and here
it finds the **channel**. So the answer depends on the machine, and on the day of its last
`nix-channel --update`. Your file does not say it, and nobody sees it.

We say that the file is not **reproducible**: the same file can give two results.

## 2. Name the exact version

nixpkgs is a Git repository on GitHub. Each version is a commit, with a number that never
changes. Give this number to Nix:

```console
$ mkdir -p ~/pinning
$ cd ~/pinning
```

```nix title="pinned.nix"
import (fetchTarball {
  url = "https://github.com/NixOS/nixpkgs/archive/c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684.tar.gz";
  sha256 = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
}) { }
```

`fetchTarball` downloads an archive, and opens it. `import` then reads it, as it reads any
folder with a `default.nix`. The last `{ }` is there because nixpkgs is a function: you
call it with an empty set. (`nix-instantiate` forgives you if you forget it. Another file
does not.)

`sha256` is the **hash** that the content must have, a kind of checksum. We do not know it
yet, so we wrote zeros (`A` is the zero of this notation). Ask Nix. The download takes up to
a minute, and Nix says nothing during this time:

```console
$ nix-instantiate --eval pinned.nix -A cowsay.version
…
error:
…
       error: NAR hash mismatch in input …, expected 'sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=' but got 'sha256-QrYslaqZivGIsnmrhSal4Jb/S4zR0DQvNH4F2uDWxG0='
```

This error is what we wanted. (**NAR** is the format in which Nix packs a folder, before it
computes the hash.) `but got` gives the right hash. Copy it into the file:

```nix title="pinned.nix (change sha256)"
  sha256 = "sha256-QrYslaqZivGIsnmrhSal4Jb/S4zR0DQvNH4F2uDWxG0=";
```

```console
$ nix-instantiate --eval pinned.nix -A cowsay.version
…
"3.8.4"
```

The version is now **pinned**. On any machine, this file uses this commit. If somebody
changes the archive on the server, the hash is different, and Nix refuses it.

## 3. Let a tool do it

Nobody likes to copy hashes. `npins` keeps them for you:

```console
$ nix-shell -p npins --run "npins init --bare"
…
$ nix-shell -p npins --run "npins add channel nixos-26.11 --name nixpkgs"
…
$ ls npins
default.nix
sources.json
$ grep url npins/sources.json
…"url": "https://releases.nixos.org/nixos/26.11/nixos-26.11.…/nixexprs.tar.xz",
```

`sources.json` holds the address and the hash. `default.nix` reads it. Use them in a file:

```nix title="shell.nix"
let
  sources = import ./npins;
  pkgs = import sources.nixpkgs { };
in
pkgs.mkShell {
  packages = [
    pkgs.jq
    pkgs.cowsay
  ];
}
```

```console
$ nix-shell --run "jq --version"
…
jq-1.…
```

`mkShell` makes a shell with these packages, and `nix-shell` without `-p` opens the one of
`shell.nix`. Now send the folder to your colleague, with `npins` in it. You both have the
same `jq`.

## 4. Update when you decide

A pin does not move alone. When you want newer versions:

```console
$ nix-shell -p npins --run "npins update"
…
```

This changes only `sources.json`. In a Git repository, the update is then a normal commit:
you can read it, test it, and go back.

Compare the two worlds:

| | Channel | Pin |
| --- | --- | --- |
| Where is the version? | on the machine | in a file, next to your code |
| Who updates it? | `nix-channel --update`, by root | you, with a commit |
| Two machines | perhaps two versions | the same |
| Go back | `nix-channel --rollback` | `git revert` |

Today, most people pin with **flakes**. They do the same thing, and they are a part of Nix
itself. That is the next lesson. `npins` stays a good choice for a project that does not use
flakes.

## Break it

You want an older nixpkgs, from NixOS 26.05. You change the commit in the address:

```nix title="pinned.nix"
import (fetchTarball {
  url = "https://github.com/NixOS/nixpkgs/archive/505a3d0ea1cff0c36bfe65abd7497257969d9071.tar.gz";
  sha256 = "sha256-QrYslaqZivGIsnmrhSal4Jb/S4zR0DQvNH4F2uDWxG0=";
}) { }
```

```console
$ nix-instantiate --eval pinned.nix -A lib.version
"26.11pre-git"
```

No error, and still 26.11! (`pre-git` means: taken directly from Git.) You forgot to change the hash. For Nix, the hash is the real
name of the content, and the address is only a place to find it. It already has something
with this hash, so it does not download anything.

When you change the address, always break the hash too, as in step 2:

```nix title="pinned.nix (change sha256)"
  sha256 = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
```

```console
$ nix-instantiate --eval pinned.nix -A lib.version
…
error:
…
       error: NAR hash mismatch in input …, expected 'sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=' but got 'sha256-e0jogXX42wvpUDI79vi/0GgBs1K/xAJu6daHdp/55ac='
```

```nix title="pinned.nix (change sha256)"
  sha256 = "sha256-e0jogXX42wvpUDI79vi/0GgBs1K/xAJu6daHdp/55ac=";
```

```console
$ nix-instantiate --eval pinned.nix -A lib.version
…
"26.05pre-git"
```

This trap exists everywhere in Nix, each time that there is an address and a hash. You will
meet it again with packages.

## If you see this

| Error | What to do |
| --- | --- |
| `hash mismatch` | The content is not the one you asked for. If you changed the address, copy the hash after `but got`. If you changed nothing, be careful: somebody changed the file on the server |
| `HTTP error 404` | The commit does not exist. Copy the whole number, 40 characters |
| `was not found in the Nix search path` | `<nixpkgs>` has no meaning on this machine. Pin it |

<!-- check: nix-instantiate --eval -E 'fetchTarball { url = "https://github.com/NixOS/nixpkgs/archive/c0e0185d28c3e3e945c9a937dc59cc1f7ea5c684.tar.gz"; sha256 = "sha256-BAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="; }' => hash mismatch -->
<!-- check: nix-instantiate --eval -E 'fetchTarball "https://github.com/NixOS/nixpkgs/archive/0000000000000000000000000000000000000000.tar.gz"' => HTTP error 404 -->
<!-- check: NIX_PATH= nix-instantiate --eval -E '<nixpkgs>' => was not found in the Nix search path -->

## Exercises

**1.** With `pinned.nix`, compare the versions of `git` in 26.05 and in the channel of your
machine.

> [!example]- Solution
> ```console
> $ nix-instantiate --eval pinned.nix -A git.version
> "2.…"
> $ nix-instantiate --eval '<nixpkgs>' -A git.version
> "2.…"
> ```
> You can use two versions of nixpkgs at the same time. Each package has its own place in
> the store.

**2.** Which commit does your machine use now?

> [!tip]- Hint
> `nixos-version` has an option `--json`.

> [!example]- Solution
> ```console
> $ nixos-version --json
> …"nixpkgsRevision":"…"…
> ```
> `nixos-version` alone shows only the beginning of it, at the end of the version.

**3.** Show the pins of your folder with `npins`, without reading the JSON file.

> [!tip]- Hint
> `npins help` lists the commands.

> [!example]- Solution
> ```console
> $ nix-shell -p npins --run "npins show"
> …
> …nixos-26.11…
> …
> ```

## Questions

1. Why is `<nixpkgs>` a problem in a file that you share?
2. What does the hash protect you from?
3. You change an address, and nothing changes. What did you forget?

> [!success]- Answers
> 1. It means "the channel of this machine", so it is different for each person.
> 2. From a content that is not the one you tested, by accident or by an attack.
> 3. The hash.

## Recap

| New | Meaning |
| --- | --- |
| `NIX_PATH` | where Nix looks for `<nixpkgs>` |
| reproducible | the same file gives the same result everywhere |
| pin | the exact version, written in a file |
| `fetchTarball { url, sha256 }` | download an archive, and check its hash |
| `npins add`, `npins update` | manage the pins of a folder |
| `shell.nix`, `mkShell` | a shell with chosen packages, opened with `nix-shell` |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 22 of 43. Previous: [[linux/distributions/nixos/module-settings|Settings for any program]]. Next: [[dev/nix/flakes|Flakes]].
