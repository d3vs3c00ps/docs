---
title: Keep the machine running
description: Install security updates, free the disk without losing the way back, and know what to do when a new release arrives
tags: [linux, nixos, course, upgrade]
type: howto
status: complete
---

# Keep the machine running

At the end of this lesson, you can do the regular care of a NixOS machine: updates, disk
space, and the move to a new release.

> [!info] Start point
> Your practice machine, as `alice`, in its clean state. You know the generations, from
> [[linux/distributions/nixos/generations]], and garbage collection, from
> [[dev/nix/store]].

## The problem

A server is not finished when it is installed. Every week brings security updates. Each
update leaves the old version behind, and one day the disk is full. And twice a year,
there is a new release of NixOS.

On NixOS these three tasks need few commands. But two of them can hurt: cleaning the disk
can delete your way back, and a new release can change how your services work.

## 1. Know where you are

```console
$ nixos-version
26.11.… (Zokor)
$ sudo nix-channel --list
nixos https://channels.nixos.org/nixos-26.11
```

A **channel** is an address where Nix finds nixpkgs: all the packages and modules of a
release. The machine keeps a copy of it. `nixos-rebuild` reads this copy, not the
internet. So a rebuild changes no version until you update the channel.

It is like `apt update` and `apt upgrade`: first the list, then the packages.

## 2. Install the updates

<!-- not tested: it brings the newest packages of the day -->
```console
$ sudo nixos-rebuild switch --upgrade
```

`--upgrade` updates the channel, then rebuilds. It can download several hundred megabytes.
Inside one release, the updates repair bugs and security problems. They seldom change how
a service works.

Wait a minute, then look at the result:

```console
$ systemctl --failed
…
0 loaded units listed.
```

If something is broken, go back in **two** steps, the system and then the channel:

<!-- not tested: there is no older channel on a new machine -->
```console
$ sudo nixos-rebuild switch --rollback
$ sudo nix-channel --rollback
```

Without the second one, your next `switch` installs the same update again.

NixOS restarts the services that changed, but the **kernel** changes only at a reboot.
Compare the kernel that runs with the new one:

<!-- not tested: a container has no kernel of its own -->
```console
$ readlink /run/booted-system/kernel /run/current-system/kernel
```

Two different lines mean that a reboot is needed. (In the container, there is no kernel to
compare.)

## 3. Free the disk, and keep a way back

Each update makes a generation, and each generation keeps its packages. Garbage collection
does not touch them, because you could need them. So you must first say which generations
are too old:

```console
$ sudo nix-collect-garbage --delete-older-than 30d
…
… store paths deleted, … freed
```

This deletes the generations older than 30 days, then everything that nothing needs any
more. You always keep the current one. Do not forget `sudo`: without it, there is no error,
but the generations of the system stay.

Nobody remembers to do that every week. Let the machine do it:

```nix title="/etc/nixos/configuration.nix (add after time.timeZone)"

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 30d";
  };
```

```console
$ sudo nixos-rebuild switch
…
$ systemctl list-timers nix-gc
NEXT …
… nix-gc.timer nix-gc.service
…
```

It is a systemd timer, like any other. `dates` takes what systemd calls a calendar, such as
`weekly` or `03:00`. The log is in `journalctl -u nix-gc`.

The kernels are also in `/boot`, a small partition. Garbage collection does not clean it:
the next `switch` does. To keep it from filling up, limit the boot menu to ten systems
with `boot.loader.systemd-boot.configurationLimit = 10;`.

## 4. Move to a new release

There are two releases each year, in May (`.05`) and in November (`.11`). Each one gets
updates for about seven months. So you have about one month to move to the next one. After
that, no more security updates.

When 27.05 is out, do this:

1. Read the [release notes](https://nixos.org/manual/nixos/stable/release-notes). They list
   what changes for your services.
2. Back up your data. A rollback does not bring it back.
3. Choose a moment when you can reach the screen of the server, or its console at your
   provider. Then change the channel, build the new system, and restart into it:

<!-- not tested: this release does not exist yet -->
```console
$ sudo nix-channel --add https://channels.nixos.org/nixos-27.05 nixos
$ sudo nixos-rebuild boot --upgrade
$ sudo reboot
```

`boot` is better than `switch` here. So many things change at once that a clean start is
safer. But this is not a trial: the new release is now the default.

To go back, choose the old generation in the boot menu, or use `--rollback`. Then put the
channel back too: the same `nix-channel --add` with the old number, then
`sudo nix-channel --update`.

> [!warning] Do not change `system.stateVersion`
> The last line of `configuration.nix` says `26.11`. It is not the version of the machine.
> It is the release of the **first installation**. Some services use it to know the format
> of their old data. If you change it, a database may not start. Leave it for the whole
> life of the machine.

## Break it

The disk is almost full, and you are in a hurry. You find this command on a forum: it
deletes **all** the old generations.

First, make sure that there is something to delete:

```nix title="/etc/nixos/configuration.nix (add after pkgs.vim)"
    pkgs.tree
```

```console
$ sudo nixos-rebuild switch
…
$ sudo nix-collect-garbage --delete-old
…
… store paths deleted, … freed
$ nixos-rebuild list-generations
Generation  …
…  True
```

The disk has more space, and only one generation is left. Now imagine that the change of
this morning was bad:

```console
$ sudo nixos-rebuild switch --rollback
…
error: no profile version older than the current (…) exists
…
```

There is no way back. The machine still runs, and you can still repair the file and
rebuild. But if this system did not start, no other one could. The boot menu can still show
the old ones: their files are deleted.

Use `--delete-old` only after a reboot, when you know that the current system starts. The
rest of the time, use `--delete-older-than`.

## If you see this

| Error | What to do |
| --- | --- |
| `no profile version older than the current` | No older generation is left. Repair the configuration, and rebuild |
| `invalid number of days specifier` | The age needs its unit: `30d`, not `30` |
| `unable to download` | The address of the channel is wrong, or the release does not exist. Check with `sudo nix-channel --list` |

<!-- check: nixos-option boot.loader.systemd-boot.configurationLimit => Value: -->
<!-- check: sudo nixos-rebuild switch --rollback => no profile version older than the current -->
<!-- check: sudo nix-collect-garbage --delete-older-than 30 => invalid number of days specifier -->
<!-- check: sudo nix-channel --add https://channels.nixos.org/nixos-26.12 test && sudo nix-channel --update test; sudo nix-channel --remove test => unable to download -->

## Exercises

**1.** Look at what garbage collection would delete, without deleting it.

> [!tip]- Hint
> Many commands have an option to show what they would do: `--dry-run`.

> [!example]- Solution
> ```console
> $ sudo nix-collect-garbage --delete-older-than 30d --dry-run
> …
> … store paths would be deleted
> ```
> The number can be small, because you have just cleaned.

**2.** The machine can also install its updates alone, every night. Turn it on, and check
that the timer exists.

> [!tip]- Hint
> Search for the options that begin with `system.autoUpgrade`.

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (add after time.timeZone)"
>   system.autoUpgrade.enable = true;
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ systemctl list-timers nixos-upgrade
> …
> … nixos-upgrade.timer nixos-upgrade.service
> …
> ```
> Two limits. It does not reboot, so a new kernel waits for you. And it installs again an
> update that you rolled back: turn it off while you repair. On an important server, many
> people prefer to choose the moment themselves.

**3.** How much space does your current system need, with everything it uses?

> [!tip]- Hint
> `nix-store --query --references` gives what a path needs. With `--requisites`, you also
> get what those need, and so on. Give this list to `du -ch`.

> [!example]- Solution
> ```console
> $ du -ch $(nix-store --query --requisites /run/current-system) | tail -n 1
> …G	total
> ```

## Questions

1. You run `sudo nixos-rebuild switch` every week. Do you get the security updates?
2. `nix-collect-garbage` alone frees almost nothing. Why?
3. You move from 26.11 to 27.05. What do you write in `system.stateVersion`?

> [!success]- Answers
> 1. No. The channel does not change alone. Add `--upgrade`.
> 2. The old generations still need their packages. Add `--delete-older-than 30d`.
> 3. Nothing: it stays `26.11`.

## Recap

| New | Meaning |
| --- | --- |
| channel | the address where Nix finds nixpkgs, for one release |
| `sudo nixos-rebuild switch --upgrade` | update the channel, then rebuild |
| `sudo nix-collect-garbage --delete-older-than 30d` | delete old generations, then what nothing needs |
| `nix.gc` | do it on a timer |
| `system.stateVersion` | the release of the first installation: never change it |

You can now manage a NixOS machine. The next part explains the language that you have been
copying.

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 9 of 36. Previous: [[linux/distributions/nixos/users-and-ssh|Users and SSH keys]]. Next: [[dev/nix/values|Values]].
