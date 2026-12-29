---
title: Flakes
description: A flake is a folder with inputs, outputs and a lock file - write one, run it, update it, and avoid the untracked file trap
tags: [nix, course]
type: howto
status: complete
---

# Flakes

At the end of this lesson, you can read and write a `flake.nix`, and you can run a program
from the flake of somebody else.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You know why a version
> must be pinned, from [[dev/nix/pinning]], and `genAttrs`, from
> [[dev/nix/transform-data]].

## The problem

With `npins`, your folder is reproducible. But each project has its own form: one has
`shell.nix`, another `default.nix`, a third one `ci.nix`. To use a project, you must read
its documentation, or guess.

A **flake** is a folder with one file that always has the same form. It says what it needs,
and what it gives. And the versions are pinned without any work.

## 1. Turn the feature on

Flakes are still called "experimental", although most people use them. The commands that
begin with `nix` and a space, such as `nix run`, are too. NixOS wants you to say yes:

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
```

"Experimental" means that the details can still change. In practice, they change little.

## 2. Use the flake of somebody else

```console
$ nix run nixpkgs#cowsay hello
…
 _______
< hello >
 -------
…
```

Read `nixpkgs#cowsay` in two parts. Before the `#` is the flake, and after it is what you
want from it. nixpkgs is a flake too. The first part can be an address:

| Address | Where |
| --- | --- |
| `nixpkgs` | a short name that Nix knows. On most machines, it is the newest nixpkgs, not your release. When the machine itself is a flake, it is the version of the machine |
| `github:NixOS/nixpkgs/nixos-26.11` | a branch on GitHub |
| `.` | this folder |

You know the old command: `nix-shell -p cowsay --run "cowsay hello"`.

To give an **option** to the program, write `--` before it. Without it, Nix takes the option
for itself:

```console
$ nix run nixpkgs#jq -- --version
…
jq-1.…
```

## 3. Write your own

```console
$ mkdir -p ~/tools
$ cd ~/tools
$ git init -q -b main
$ git config user.name "Alice"
$ git config user.email "alice@example.com"
```

```nix title="flake.nix"
{
  description = "Tools of the web team";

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
        hello = pkgs.writeShellScriptBin "hello" ''
          echo "Hello from $(hostname)"
        '';
      });
    };
}
```

The file is an attribute set with three parts:

| Part | Meaning |
| --- | --- |
| `description` | a sentence for people |
| `inputs` | what the flake needs, with its address |
| `outputs` | what it gives. It is a function: Nix calls it with the inputs |

You can copy the lines of `let` as they are in all your flakes. They are for the processor.
A program for an Intel machine does not run on an ARM one, so a flake gives its packages
for each **system**. `forAll` does it with `genAttrs`: for each name in `systems`, it calls
your function with the packages of this system. Two details:

- `legacyPackages` is only the name that nixpkgs gives to all its packages.
- After a dot, `${system}` means: the attribute whose name is in `system`.

`writeShellScriptBin` makes a command from a shell script.

## 4. Run it

```console
$ git add flake.nix
$ nix run .#hello
…
Hello from course-01
```

And a new file is here:

```console
$ git status --short
 A flake.lock
A  flake.nix
```

## 5. The lock file

```console
$ nix flake metadata
…
Inputs:
└───nixpkgs: github:NixOS/nixpkgs/…
$ grep rev flake.lock
        "rev": "…",
```

In `flake.nix`, you wrote a branch, `nixos-26.11`. It moves every few days. `flake.lock`
holds the exact commit and its hash: it is the **pin**. Nix wrote it at the first use, and
now reads it each time. So keep the two files in Git:

```console
$ git add flake.lock
$ git commit -q -m "First tools"
```

To move to the newest commit of the branch, you decide the moment:

```console
$ nix flake update
```

If something changed, Nix shows the old and the new version. Then you test, and commit
`flake.lock`.

## Break it

Add a second tool, in its own file:

```nix title="disk.nix"
pkgs:

pkgs.writeShellScriptBin "disk" ''
  df -h /
''
```

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        disk = import ./disk.nix pkgs;
```

```console
$ nix run .#disk
…
       error: Path 'disk.nix' in the repository "/home/alice/tools" is not tracked by Git.
…
       git -C "/home/alice/tools" add -N "disk.nix"
```

The file is in your folder, and Nix says that it is not in the repository. In a Git
repository, a flake sees **only the files that Git knows**. The reason is good: what works
for you must work for the person who clones the repository. If you forgot a file, you learn
it now.

```console
$ git add disk.nix
$ nix run .#disk
…
Filesystem …
…
```

`git add` is enough. You do not need a commit. (`-N`, in the message, only tells Git that
the file exists.) The warning `Git tree … is dirty` says that
some changes are not in a commit yet. It is not an error.

> [!warning] A flake goes into the store
> Nix can copy the whole folder into the store, where every user can read it. One line such
> as `src = ./.` is enough. Never put a password or a private key in the folder.

## If you see this

| Error | What to do |
| --- | --- |
| `is not tracked by Git` | `git add` the file |
| `experimental Nix feature` | Turn on `nix-command` and `flakes`, as in step 1 |
| `does not provide attribute` | The name after the `#` is wrong. `nix flake show` lists the names |
| `could not find a flake.nix file` | You are in another folder |
| `unrecognised flag` | An option for the program: write `--` before it |

<!-- check: echo '{ }' > new.nix; sed -i 's|./disk.nix pkgs|./new.nix|' flake.nix; nix run .#disk; sed -i 's|./new.nix|./disk.nix pkgs|' flake.nix; rm new.nix => is not tracked by Git -->
<!-- check: nix --option experimental-features '' run .#disk => experimental Nix feature -->
<!-- check: nix run .#dsik => does not provide attribute -->
<!-- check: cd / && nix run .#disk; cd ~/tools => could not find a flake.nix file -->
<!-- check: nix run nixpkgs#jq -V => unrecognised flag -->

## Exercises

**1.** List everything that your flake gives.

> [!tip]- Hint
> `nix flake --help` lists the commands. One of them shows the outputs.

> [!example]- Solution
> ```console
> $ nix flake show
> …
> …hello…
> …
> ```

**2.** Add a tool `ports`, that shows the open TCP ports with `ss -tln`.

> [!tip]- Hint
> `ss` is in the package `iproute2`. In the script, you can write its full path:
> `${pkgs.iproute2}/bin/ss`.

> [!example]- Solution
> ```nix title="flake.nix (add in packages = forAll (pkgs: {)"
>         ports = pkgs.writeShellScriptBin "ports" ''
>           ${pkgs.iproute2}/bin/ss -tln
>         '';
> ```
>
> ```console
> $ nix run .#ports
> …
> State …
> …
> ```
> With the full path, the script works on a machine that has no `ss`. The path is a
> reference, so Nix brings the package too.

**3.** Which date has your nixpkgs?

> [!tip]- Hint
> A command of step 5 shows it.

> [!example]- Solution
> ```console
> $ nix flake metadata
> …
> └───nixpkgs: … (20…)
> ```
> The date of the commit is between parentheses, at the end of the line.

## Questions

1. What are the two files of a flake that you must commit?
2. You wrote `nixos-26.11` in the inputs. Do you get the newest version each day?
3. A colleague clones your flake, and a file is missing. How can this happen?

> [!success]- Answers
> 1. `flake.nix` and `flake.lock`.
> 2. No. `flake.lock` keeps one commit until you run `nix flake update`.
> 3. You did not commit it. Nix sees a file after `git add`, but your colleague needs the
>    commit.

## Recap

| New | Meaning |
| --- | --- |
| flake | a folder with a `flake.nix`: inputs and outputs, always in the same form |
| `flake.lock` | the exact version of each input |
| `nix run FLAKE#NAME` | run a program from a flake |
| `nix flake show`, `metadata` | what it gives, what it uses |
| `nix flake update` | move the inputs to their newest version |
| system | the processor and the kernel, such as `x86_64-linux` |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 23 of 28. Previous: [[dev/nix/pinning|The same version everywhere]]. Next: [[linux/distributions/nixos/flake-configuration|Your machine as a flake]].
