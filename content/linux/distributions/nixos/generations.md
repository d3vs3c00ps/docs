---
title: Go back to an older system
description: List the generations of a NixOS machine, try a change without risk, and return to the system that worked
tags: [linux, nixos, course, upgrade]
type: howto
status: complete
---

# Go back to an older system

At the end of this lesson, you can undo a bad change on a NixOS machine in a few seconds,
and you can try a change before you keep it.

> [!info] Start point
> Your practice machine, as `alice`, in its clean state. You can change
> `configuration.nix` and rebuild, from
> [[linux/distributions/nixos/first-configuration]].

## The problem

It is Friday, 17:50. You change one setting, and the service does not start any more. What
was the old value? Which packages did the upgrade replace? With luck, there is a backup of
the folder `/etc`. Without luck, the evening is long.

NixOS does not replace the old system. It makes a new one next to it, and keeps both.

## 1. Make two systems

Add a program, and rebuild:

```nix title="/etc/nixos/configuration.nix (add after pkgs.vim)"
    pkgs.tree
```

```console
$ sudo nixos-rebuild switch
…
$ tree --version
tree v2.…
```

Each `switch` that changes something keeps a **generation**: a complete system with a
number. List them:

```console
$ nixos-rebuild list-generations
Generation  Build-date  …  NixOS version  …  Current
2  …  True
1  …  False
```

The columns are wider on your screen. Your numbers can be higher. `True` marks the
generation that starts at the next boot.

## 2. See what a generation is

```console
$ ls -l /nix/var/nix/profiles/
…
… system -> system-2-link
… system-1-link -> /nix/store/…-nixos-system-course-01-26.11.…
… system-2-link -> /nix/store/…-nixos-system-course-01-26.11.…
```

Each generation is a link to a system in the store. `system` points at the current one.
There is no copy of the disk, and the two systems share every file that is the same. So a
generation costs little space.

## 3. Go back

```console
$ sudo nixos-rebuild switch --rollback
…
switching profile from version 2 to 1
…
```

This is a **rollback**: the machine uses the generation before. It downloads and builds
nothing, so it takes a few seconds. `tree` is gone:

```console
$ tree --version
…/run/current-system/sw/bin/tree: No such file or directory
$ nixos-rebuild list-generations
Generation  …
2  …  False
1  …  True
```

Generation 2 is still there. A rollback deletes nothing.

> [!warning] A rollback does not change your files
> The machine is back, but `configuration.nix` still asks for `tree`. At the next
> `switch`, the change returns. After a rollback, always repair the file too.

A rollback also does not touch your **data**. The files in `/home` and `/var`, such as a
database, stay as they are now. Passwords too.

And a generation does not contain your `configuration.nix`, only the system made from it.
So the old text of the file is not there. On a real server, keep a copy of `/etc/nixos` on
another machine, in Git for example.

Rebuild, and see `tree` come back:

```console
$ sudo nixos-rebuild switch
…
$ tree --version
tree v2.…
```

## 4. Try before you keep

`switch` is not the only way to rebuild:

| Command | Builds | Active now | Active after a reboot |
| --- | --- | --- | --- |
| `nixos-rebuild build` | yes | no | no |
| `sudo nixos-rebuild test` | yes | yes | no |
| `sudo nixos-rebuild boot` | yes | no | yes |
| `sudo nixos-rebuild switch` | yes | yes | yes |

`test` is the safe one for a risky change: if you lose the machine, restart it, and the
old system comes back. Add a program and try it:

```nix title="/etc/nixos/configuration.nix (add after pkgs.tree)"
    pkgs.jq
```

```console
$ sudo nixos-rebuild test
…
$ jq --version
jq-1.…
$ nixos-rebuild list-generations
Generation  …
2  …  True
1  …  False
```

`jq` works, but there is no generation 3. If the result is bad, do not use `--rollback`:
it would go to generation 1. Repair the file and run `switch`, or restart the machine.

The result is good, so keep it:

```console
$ sudo nixos-rebuild switch
…
$ nixos-rebuild list-generations
Generation  …
3  …  True
2  …  False
1  …  False
```

## 5. When the machine does not start

Sometimes the new system does not boot at all, so you cannot type a command. The boot
menu then shows the generations, the newest first. Choose an older one with the arrow
keys, then Enter. This choice is for one boot. To keep it, run this command, then repair
the file:

```console
$ sudo /run/current-system/bin/switch-to-configuration boot
…
```

The practice machine shows no boot menu: the virtual machine has no screen, and the
container does not boot like a computer. You will see it on a real NixOS machine, for a few
seconds at each start.

## Break it

Turn off the SSH server, a classic way to lose a machine:

```nix title="/etc/nixos/configuration.nix (change services.openssh.enable)"
  services.openssh.enable = false;
```

```console
$ sudo nixos-rebuild switch
…
$ systemctl is-active sshd
inactive
```

NixOS did what the file says, and there is no error to read. Your open session still
works, but nobody can open a new one. With the virtual machine, **do not close it**. Go
back:

```console
$ sudo nixos-rebuild switch --rollback
…
$ systemctl is-active sshd
active
```

The machine is saved. Is the mistake gone?

```console
$ grep openssh /etc/nixos/configuration.nix
  services.openssh.enable = false;
```

No. The next person who runs `switch` stops SSH again. Repair the file now:

```nix title="/etc/nixos/configuration.nix (change services.openssh.enable)"
  services.openssh.enable = true;
```

```console
$ sudo nixos-rebuild switch
…
$ systemctl is-active sshd
active
```

If you did close the session, put the virtual machine back to its clean state. On a real
server, you would need its screen and keyboard. With `test` in place of `switch`, a
restart would be enough.

## If you see this

| Error | What to do |
| --- | --- |
| `Permission denied` | You ran `switch` without `sudo`. Only `build` and `list-generations` work without it |
| `no profile version older than the current` | You are at the oldest generation: there is nothing before it |

<!-- check: nixos-rebuild switch => Permission denied -->
<!-- check: nix-env --profile ~/none --set $(readlink -f /run/current-system) && nix-env --profile ~/none --rollback => no profile version older than the current -->

## Exercises

**1.** Delete the line `pkgs.jq`, then check the file with `nixos-rebuild build`. Can you
still use `jq`? What is new in your folder?

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (remove)"
>     pkgs.jq
> ```
>
> ```console
> $ nixos-rebuild build
> …
> $ jq --version
> jq-1.…
> $ readlink result
> /nix/store/…-nixos-system-course-01-26.11.…
> ```
> `jq` works, because `build` does not activate anything. The link `result` points at the
> new system. You can delete it with `rm result`.

**2.** Add `pkgs.cowsay` to the list, and rebuild with the option `--diff`. What does it
show, that you did not see before?

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (add after pkgs.tree)"
>     pkgs.cowsay
> ```
>
> ```console
> $ sudo nixos-rebuild switch --diff
> …
> …cowsay: ∅ → 3.8.4…
> …
> ```
> It shows what the new system adds, removes or upgrades. `∅` means "nothing": the
> package was not there before.

## Questions

1. You ran `test`, and the machine does not answer any more. What do you do?
2. After a rollback, everything works. What is left to do?
3. A new version of a database changed its files in `/var/lib`. Does a rollback bring the
   old files back?

> [!success]- Answers
> 1. Restart it. `test` keeps nothing for the next boot, so the old system starts.
> 2. Repair `configuration.nix`. If not, the next `switch` brings the problem back.
> 3. No. A rollback changes programs and settings, never data. You need a backup.

## Recap

| New | Meaning |
| --- | --- |
| generation | a complete system that NixOS keeps, with a number |
| `nixos-rebuild list-generations` | list them |
| `sudo nixos-rebuild switch --rollback` | use the generation before |
| `nixos-rebuild build` | build only: does the file work? |
| `sudo nixos-rebuild test` | use the new system until the next reboot |
| `sudo nixos-rebuild boot` | use the new system from the next reboot |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 5 of 43. Previous: [[linux/distributions/nixos/first-configuration|Your first configuration]]. Next: [[linux/distributions/nixos/find-packages-and-options|Find packages and options]].
