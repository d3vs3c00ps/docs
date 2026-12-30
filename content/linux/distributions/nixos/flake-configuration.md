---
title: Your machine as a flake
description: Move /etc/nixos to a flake in your home folder, rebuild from it, and keep one repository for all your machines
tags: [linux, nixos, course, git]
type: howto
status: complete
---

# Your machine as a flake

At the end of this lesson, the whole machine is one Git repository, and it gives the same
system on the day you need to install it again.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You know flakes, from
> [[dev/nix/flakes]], and modules, from
> [[linux/distributions/nixos/split-configuration]].

## The problem

Your files are in Git. But the version of NixOS is not: it is in the channel, on the
machine. You rebuild the same commit after a year, and you get other packages. And if the
disk dies, nobody can say which channel it had.

There is a second problem. The files belong to root, so each edit and each `git` command
needs `sudo`.

A flake solves the first one. You will solve the second one at the same time.

## 1. Prepare the machine

You need Git and flakes. You did this in the last lesson. On a clean machine, do it again:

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

## 2. Copy the files to your home folder

```console
$ mkdir ~/machine
$ cp /etc/nixos/*.nix ~/machine/
$ cd ~/machine
$ git init -q -b main
$ git config user.name "Alice"
$ git config user.email "alice@example.com"
```

The files are now yours: you edit them without `sudo`.

## 3. Write the flake

```nix title="flake.nix"
{
  description = "My machines";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { nixpkgs, ... }:
    {
      nixosConfigurations.course-01 = nixpkgs.lib.nixosSystem {
        modules = [ ./configuration.nix ];
      };
    };
}
```

It is short, because `configuration.nix` stays the same. Two things are new:

- `nixosConfigurations` is the output for machines. Each attribute is one machine, with its
  name.
- `nixosSystem` makes a system from a list of **modules**. It does what `nixos-rebuild` did
  for you with `/etc/nixos`.

You do not need the list of systems here. `hardware-configuration.nix` already says which
processor the machine has.

## 4. Rebuild from the flake

Try first without touching the machine. Do not forget `git add`:

```console
$ git add .
$ nixos-rebuild build --flake .
…
Done. The new configuration is /nix/store/…-nixos-system-course-01-26.11.…
$ echo result > .gitignore
$ sudo nixos-rebuild switch --flake .
…
Done. The new configuration is /nix/store/…-nixos-system-course-01-26.11.…
```

`--flake .` means "the flake of this folder". `nixos-rebuild` takes the machine that has
the same name as the one where you are, here `course-01`. You can also give the name:
`--flake .#course-01`.

Run `build` first, without `sudo`, as here. It also writes `flake.lock`, and the file then
belongs to you. With `sudo` first, it would belong to root, and you could not update it.

The line in `.gitignore` is for the link `result`, that `build` makes. It must not go into
Git.

```console
$ git add .
$ git commit -q -m "The machine as a flake"
$ git log --oneline
… The machine as a flake
```

`flake.lock` is in this commit. So the commit describes everything: your settings, and the
exact version of each package.

## 5. Make it the normal way

Now there are two configurations: `/etc/nixos`, and yours. One day somebody will edit the
wrong one. Make `/etc/nixos` a link to your folder:

```console
$ sudo mv /etc/nixos /etc/nixos.old
$ sudo ln -s /home/alice/machine /etc/nixos
$ sudo nixos-rebuild switch
…
Done. The new configuration is /nix/store/…-nixos-system-course-01-26.11.…
```

There is no `--flake` in this command. When `nixos-rebuild` finds a `flake.nix` in
`/etc/nixos`, it uses it.

Two things look different from now on:

- To read a value, use `nix eval .#nixosConfigurations.course-01.config.NAME`. The old
  command, with `<nixpkgs/nixos>`, says `file 'nixos-config' was not found`.
- In the errors, your file has the name `/nix/store/…-source/configuration.nix`. This is
  **your folder**: Nix reads a copy of it. Repair the file in `~/machine`.

The channel is no longer used for the system. `sudo nix-channel --update` changes nothing
in your next rebuild. The next lesson shows how to update. If you turned on
`system.autoUpgrade`, remove it: it runs as root, and Git refuses a folder of somebody else.

> [!warning] Who can change these files can change the machine
> The folder belongs to `alice`, and root uses it at the next rebuild. This is right for a
> person who already has `sudo`. Do not put it in the folder of another user.

## 6. A second machine

This is where one repository becomes useful. Add a machine to the flake:

```nix title="flake.nix"
{
  description = "My machines";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { nixpkgs, ... }:
    {
      nixosConfigurations.course-01 = nixpkgs.lib.nixosSystem {
        modules = [ ./configuration.nix ];
      };

      nixosConfigurations.course-02 = nixpkgs.lib.nixosSystem {
        modules = [
          ./configuration.nix
          (
            { lib, ... }:
            {
              networking.hostName = lib.mkForce "course-02";
              services.nginx.enable = true;
            }
          )
        ];
      };
    };
}
```

```console
$ nix eval .#nixosConfigurations.course-02.config.networking.hostName
…
"course-02"
$ nix eval .#nixosConfigurations.course-01.config.services.nginx.enable
…
false
```

The second machine shares `configuration.nix`, and adds two lines. A module can be written
directly in the list, between parentheses. `nix eval` shows a value of a flake: here, you
look at the configuration of a machine that does not exist yet.

To install it for real, one thing is missing: its own `hardware-configuration.nix`, because
its disks are not the ones of `course-01`. You will do this in part 6.

## Break it

Add a file, and import it:

```nix title="tools.nix"
{ pkgs, ... }:

{
  environment.systemPackages = [ pkgs.tree ];
}
```

```nix title="configuration.nix (add after ./lab.nix)"
    ./tools.nix
```

```console
$ sudo nixos-rebuild switch
…
       error: Path 'tools.nix' in the repository "/home/alice/machine" is not tracked by Git.
…
```

You know this one, and you will still meet it every week. There is a worse form: you
**change** a file that Git knows, and it works, but you forget the commit. The machine then
runs something that is not in the history. So end each change with a commit:

```console
$ git add .
$ sudo nixos-rebuild switch
…
$ tree --version
tree v2.…
$ git commit -q -m "Add tree"
```

## If you see this

| Error | What to do |
| --- | --- |
| `is not tracked by Git` | `git add` the new file |
| `does not provide attribute` | No machine has this name in `nixosConfigurations`. Compare with `hostname`, or write `--flake .#NAME` |
| `is dirty` | Not an error: some changes are not in a commit |

<!-- check: echo '{ }' > new.nix; sed -i 's|./tools.nix|./new.nix|' configuration.nix; nixos-rebuild build --flake .; git restore configuration.nix; rm new.nix => is not tracked by Git -->
<!-- check: nixos-rebuild build --flake .#web-01 => does not provide attribute -->
<!-- check: echo >> flake.nix; nixos-rebuild build --flake .; git restore flake.nix => is dirty -->

## Exercises

**1.** The machine should know which commit it was built from. Set
`system.configurationRevision`, and look at `nixos-version --json`.

> [!tip]- Hint
> `outputs` also receives `self`, the flake itself. The commit is `self.rev`. It does not
> exist when the tree is dirty, so write `self.rev or "dirty"`. Write the option in
> `flake.nix`, as a small module in the list: `configuration.nix` does not receive `self`.

> [!example]- Solution
> ```nix title="flake.nix"
> {
>   description = "My machines";
>
>   inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
>
>   outputs =
>     { self, nixpkgs, ... }:
>     {
>       nixosConfigurations.course-01 = nixpkgs.lib.nixosSystem {
>         modules = [
>           ./configuration.nix
>           { system.configurationRevision = self.rev or "dirty"; }
>         ];
>       };
>     };
> }
> ```
>
> ```console
> $ git commit -q -a -m "Write the commit in the system"
> $ sudo nixos-rebuild switch
> …
> $ nixos-version --json | grep -c "$(git rev-parse HEAD)"
> 1
> ```
> This also removes `course-02`, that we do not need any more. `or` gives another value when
> an attribute does not exist. Now `nixos-rebuild
> list-generations` shows the commit of each generation too.

**2.** Go back to the first commit, for the whole machine.

> [!tip]- Hint
> A flake can be read at any commit. In place of `.`, write
> `git+file:///home/alice/machine?rev=NUMBER`, with the whole number, 40 characters. `git
> log` shows it.

> [!example]- Solution
> ```console
> $ first=$(git log --format=%H | tail -n 1)
> $ sudo nixos-rebuild switch --flake "git+file:///home/alice/machine?rev=$first"
> …
> $ sudo nixos-rebuild switch
> …
> ```
> This is stronger than a rollback: it works after a garbage collection, and on another
> machine.

**3.** Ask for the version of NixOS of `course-01`, with `nix eval`.

> [!example]- Solution
> ```console
> $ nix eval --raw .#nixosConfigurations.course-01.config.system.nixos.release
> …26.11
> ```

## Questions

1. Where is the version of nixpkgs written now?
2. Why does `nixos-rebuild switch` still work without `--flake`?
3. The disk of a server dies. What do you need to make the same system again?

> [!success]- Answers
> 1. In `flake.lock`.
> 2. `/etc/nixos` is a link to a folder with a `flake.nix`.
> 3. The repository, so keep a copy of it on another machine, with `git push`. A new
>    `hardware-configuration.nix`, made on the new disk with `nixos-generate-config`. And a
>    backup of the data.

## Recap

| New | Meaning |
| --- | --- |
| `nixosConfigurations.NAME` | a machine, in the outputs of a flake |
| `nixpkgs.lib.nixosSystem { modules = [ … ]; }` | make a system from modules |
| `nixos-rebuild switch --flake .` | rebuild from the flake of this folder |
| `nix eval FLAKE#NAME` | show a value of a flake |
| `value or other` | another value when an attribute does not exist |
| `.gitignore` with `result` | keep the link of `build` out of Git |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 24 of 43. Previous: [[dev/nix/flakes|Flakes]]. Next: [[linux/distributions/nixos/upgrades-and-data|Upgrades and data]].
