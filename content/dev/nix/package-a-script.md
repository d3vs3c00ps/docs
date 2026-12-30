---
title: Package a script
description: Turn a shell script into a package that brings its own tools, check it with ShellCheck, and install it on a machine
tags: [nix, course, packages]
type: howto
status: complete
---

# Package a script

At the end of this lesson, one of your scripts is a package. It works on any machine with
Nix, also if the tools it uses are not installed.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You can write a flake,
> from [[dev/nix/flakes]], and a function that takes a set, from
> [[dev/nix/function-arguments]].

## The problem

You have a good script. You copy it to ten servers with `scp`. On the third one, `jq` is
missing. On the seventh one, somebody changed a line. After a year, you have five versions
of your script, and no list of what it needs.

A **package** solves this: the script, its tools and its version, in one thing that you
install and remove.

## 1. Prepare a flake for your packages

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  programs.git.enable = true;
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
```

```console
$ sudo nixos-rebuild switch
…
$ mkdir ~/packages
$ cd ~/packages
$ git init -q -b main
$ echo result > .gitignore
```

```nix title="flake.nix"
{
  description = "My packages";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAll (pkgs: {
        disk-report = pkgs.callPackage ./disk-report.nix { };
      });
    };
}
```

You know this form. Only one line is new, the one with `callPackage`. Step 3 explains it.

## 2. The script

A normal shell script, with your editor. It has no first line `#!`, because Nix will write
it:

```bash title="disk-report.sh"
used=$(df --output=pcent / | tail -n 1 | tr -dc 0-9)
jq -n --arg used "$used" '{ disk: "/", used: $used }'
```

It prints the use of the disk as JSON, for a monitoring tool. It needs `jq`, and you do not
have it:

```console
$ bash disk-report.sh
disk-report.sh: line 2: jq: command not found
```

## 3. The package

```nix title="disk-report.nix"
{ writeShellApplication, jq }:

writeShellApplication {
  name = "disk-report";
  runtimeInputs = [ jq ];
  text = builtins.readFile ./disk-report.sh;
}
```

The file is a function. Its arguments are the things it needs from nixpkgs: a tool to make
the package, and `jq`. Who gives them? `callPackage`, in the flake. It reads the names of
the arguments, and takes each one from `pkgs`. This is the form of every package in
nixpkgs: the first lines are the list of what it needs.

| Attribute | Meaning |
| --- | --- |
| `name` | the name of the package and of the command |
| `runtimeInputs` | the packages whose commands the script uses |
| `text` | the script |

```console
$ git add .
$ nix build .#disk-report
…
$ ./result/bin/disk-report
{
  "disk": "/",
  "used": "…"
}
```

It works, and `jq` is still not installed on the machine.

## 4. Look inside

```console
$ cat result/bin/disk-report
#!/nix/store/…-bash-…/bin/bash
set -o errexit
set -o nounset
set -o pipefail

export PATH="/nix/store/…-jq-…-bin/bin:$PATH"

used=$(df --output=pcent / | tail -n 1 | tr -dc 0-9)
…
```

There is no magic. Nix wrote the first line, with the exact `bash`. It added the exact `jq`
at the beginning of `PATH`. The three `set` lines stop the script at the first error: a
good habit that you now have for free.

And before this, Nix gave your script to ShellCheck. If it finds a mistake, there is no
package.

## 5. Install it

A package can go on a machine like any other. `callPackage` works in a NixOS file too:

```nix title="/etc/nixos/configuration.nix (add after pkgs.vim)"
    (pkgs.callPackage /home/alice/packages/disk-report.nix { })
```

```console
$ sudo nixos-rebuild switch
…
$ disk-report
{
  "disk": "/",
  "used": "…"
}
```

With a machine in a flake, put the file in the same repository, and write
`(pkgs.callPackage ./disk-report.nix { })`.

To remove the script from the machine, delete the line. To repair it, change the file in
one place, and rebuild.

## Break it

Forget a tool. Remove `jq` from the inputs:

```nix title="disk-report.nix"
{ writeShellApplication }:

writeShellApplication {
  name = "disk-report";
  text = builtins.readFile ./disk-report.sh;
}
```

```console
$ nix build .#disk-report
…
$ ./result/bin/disk-report
./result/bin/disk-report: line …: jq: command not found
```

The build is a success, and the package is broken. Nix does not read your script to guess
its tools. ShellCheck does not know them either.

It can be worse: on **your** machine, `jq` is perhaps installed. The script then finds it in
the rest of `PATH`, and works for you only. To test a package honestly, run it with an empty
environment:

```console
$ env -i ./result/bin/disk-report
…
./result/bin/disk-report: line …: df: command not found
…
```

`env -i` removes all the variables, `PATH` too. Look: `df` is missing too, with `tail` and
`tr`! They were in none of the inputs. All three are in `coreutils`. Now the list is complete:

```nix title="disk-report.nix"
{
  writeShellApplication,
  coreutils,
  jq,
}:

writeShellApplication {
  name = "disk-report";
  runtimeInputs = [
    coreutils
    jq
  ];
  text = builtins.readFile ./disk-report.sh;
}
```

```console
$ nix build .#disk-report
…
$ env -i ./result/bin/disk-report
{
  "disk": "/",
  "used": "…"
}
```

## If you see this

| Error | What to do |
| --- | --- |
| `command not found` | Add the package of this command to `runtimeInputs` |
| `SC2086` | A message of ShellCheck: a variable without quotes. Repair the script. Each code has a page on shellcheck.net |
| `is not of type` | In `systemPackages`, the call needs parentheses: `(pkgs.callPackage …)` |
| `called without required argument "jqq"` | `callPackage` finds no package with this name. Look for a typing mistake in the first lines |

<!-- check: env -i $(command -v bash) disk-report.sh => command not found -->
<!-- check: nix-instantiate --eval --strict '<nixpkgs/nixos>' --arg configuration '{ pkgs, ... }: { environment.systemPackages = [ pkgs.callPackage /tmp/x.nix ]; }' -A config.environment.systemPackages => is not of type -->
<!-- check: nix-build --no-out-link -E '(import <nixpkgs> { }).writeShellApplication { name = "x"; text = "ls $HOME"; }' => SC2086 -->
<!-- check: echo '{ jqq }: jqq' > /tmp/x.nix; nix-instantiate --eval -E '(import <nixpkgs> { }).callPackage /tmp/x.nix { }' => called without required argument "jqq" -->

## Exercises

**1.** Accept another disk as an argument: `disk-report /boot`. Without an argument, use
`/`.

> [!tip]- Hint
> In the shell, `${1:-/}` is the first argument, or `/` if there is none. Give the disk to
> `jq` with a second `--arg`. The script is in
> its own file, so Nix does not touch the `${ }`.

> [!example]- Solution
> ```bash title="disk-report.sh"
> disk=${1:-/}
> used=$(df --output=pcent "$disk" | tail -n 1 | tr -dc 0-9)
> jq -n --arg disk "$disk" --arg used "$used" '{ disk: $disk, used: $used }'
> ```
>
> ```console
> $ nix build .#disk-report
> …
> $ ./result/bin/disk-report /nix
> {
>   "disk": "/nix",
>   "used": "…"
> }
> ```
> The command that you installed in step 5 is still the old one, until the next rebuild.

**2.** Which packages does `disk-report` bring with it?

> [!tip]- Hint
> They are its references. The command is in [[dev/nix/store]].

> [!example]- Solution
> ```console
> $ nix-store --query --references result
> /nix/store/…-bash-…
> …
> ```
> `bash`, `coreutils` and `jq`. Each of them has its own references.

**3.** Make a mistake that ShellCheck finds, and read its message.

> [!example]- Solution
> ```console
> $ echo 'rm -r $1' >> disk-report.sh
> $ nix build .#disk-report
> …
>        > rm -r $1
>        >       ^-- SC2086 (info): Double quote to prevent globbing and word splitting.
> …
> $ sed -i '$d' disk-report.sh
> ```
> With a space in the name, this line would delete other files.

## Questions

1. What does `callPackage` do?
2. The package works on your machine, and says `command not found` on another one. Why?
3. Where do you see the list of tools of a script, before you install it?

> [!success]- Answers
> 1. It calls the function in the file, and takes its arguments from `pkgs`.
> 2. A tool is missing in `runtimeInputs`. On your machine, it was in your `PATH`.
> 3. In the first lines of its package.

## Recap

| New | Meaning |
| --- | --- |
| `writeShellApplication` | make a package from a shell script, checked by ShellCheck |
| `runtimeInputs` | the packages it needs when it runs |
| `pkgs.callPackage ./file.nix { }` | make the package of a file, with its arguments from `pkgs` |
| `nix build .#NAME` | build a package of a flake; the link `result` points at it |
| `env -i COMMAND` | run without your environment: an honest test |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 29 of 43. Previous: [[linux/distributions/nixos/workstation-apps|Programs that expect another Linux]]. Next: [[dev/nix/first-derivation|What a package really is]].
