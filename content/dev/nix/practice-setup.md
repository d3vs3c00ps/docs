---
title: Set up your practice machine
description: Choose a virtual machine, a container or your own NixOS, log in as alice, and learn to go back to a clean start
tags: [nix, nixos, course]
type: howto
status: complete
---

# Set up your practice machine

At the end of this lesson, you have a NixOS machine that you can break without fear, and
you know how to put it back.

> [!info] Start point
> A computer with a terminal. You know the shell and SSH. You need no knowledge of Nix.

## The problem

You learn a system by breaking it. You cannot do that on a server that people use, and you
will not dare to do it on your own laptop. So the first thing to build is a machine that
costs nothing to lose.

NixOS is a Linux distribution. **Nix** is the tool under it, and also the name of its
language. This course teaches both, on the same machine.

## 1. Choose where to practise

| You have | Use | Good for |
| --- | --- | --- |
| A Mac with an Apple chip | A: the virtual machine | every lesson |
| Any computer with Docker | B: the container | every lesson, except boot and disks |
| A machine with NixOS | C: your machine | the lessons about the language and packages |

A and B are the same machine, with the same user and the same files. Choose one. You can
change later.

### A. The virtual machine, on a Mac

You need macOS 26 or newer, [Homebrew](https://brew.sh), Docker Desktop, 3 GB of free
memory and 10 GB of disk.

<!-- not tested: runs on the Mac, not on the practice machine -->
```bash
brew install vfkit
brew tap nirs/vmnet-helper && brew trust nirs/vmnet-helper && brew install vmnet-helper
git clone https://github.com/d3vs3c00ps/nix-lab
cd nix-lab
./lab/lab.sh up course-01
```

The last command builds an installer, creates the machine and installs NixOS. It takes 5
to 15 minutes, the first time only. Then keep a copy of this clean state, and log in with
the password `alice`:

<!-- not tested: runs on the Mac, not on the practice machine -->
```bash
./lab/lab.sh snapshot course-01
ssh alice@192.168.64.40
```

| Later | Command on the Mac |
| --- | --- |
| Stop, start | `./lab/lab.sh stop course-01`, `./lab/lab.sh start course-01` |
| Go back to the clean state | `./lab/lab.sh restore course-01` |

### B. The container

You need Docker and [Task](https://taskfile.dev).

<!-- not tested: runs on your computer, not on the practice machine -->
```bash
git clone https://github.com/d3vs3c00ps/docs
cd docs
task nixos:learn
```

The first start takes a few minutes. You are then logged in as `alice`. Type `exit` to
leave: your work is kept for next time. To go back to the clean state:

<!-- not tested: runs on your computer, not on the practice machine -->
```bash
task nixos:learn -- reset
```

> [!note] Two harmless messages
> In the container, a rebuild says `could not create symlink /etc/hostname` and the same
> for `/etc/hosts`. Docker owns these two files. Ignore the messages.

### C. Your own NixOS

You can follow the lessons that do not change the system. For the others, use A or B: a
lesson that says "break it" means it. Your files and outputs will differ from the pages.

## 2. Look around

You are now on the machine, as `alice`. Check the version:

```console
$ nixos-version
26.11.…
```

The number is a year and a month: 2026, November. There are two releases each year, around
the end of May and the end of November.

> [!note] Read the outputs
> On these pages, `…` means "some text that is cut". Your screen shows more. In a file,
> three dots `...` are real: copy them.

Here is the whole description of the machine:

```console
$ ls /etc/nixos
configuration.nix
hardware-configuration.nix
lab.nix
```

| File | Who writes it |
| --- | --- |
| `configuration.nix` | you: this is the file you will edit |
| `hardware-configuration.nix` | NixOS, at the installation: disks and drivers |
| `lab.nix` | the lab: network and access. Leave it as it is |

## 3. Rebuild the machine once

One command makes the machine from these files. You have changed nothing, so it must
work. When it asks for a password, type `alice`:

```console
$ sudo nixos-rebuild switch
building the system configuration...
…
Done. The new configuration is /nix/store/…-nixos-system-course-01-26.11.…
```

It takes about 30 seconds. You will run this command in almost every lesson about NixOS.

## Break it

Take the description away, and rebuild:

```console
$ sudo mv /etc/nixos /etc/nixos.lost
$ sudo nixos-rebuild switch
…
…error: file 'nixos-config' was not found in the Nix search path (add it using $NIX_PATH or -I)
…
```

The message is long. With Nix, read the **end** first: `nixos-config` is the name of
`/etc/nixos/configuration.nix`, and it was not found.

Is the machine broken? Ask it:

```console
$ systemctl is-system-running
running
```

It still runs. Nix could not read the description, so it stopped before it touched the
machine. Most mistakes stop there. This is one of the best reasons to use NixOS.

Put the folder back:

```console
$ sudo mv /etc/nixos.lost /etc/nixos
```

This time it was easy to repair. When it is not, go back to the clean state. Do it now,
once, to see that it works. Type `exit`, to be on your own computer again. Then:

- A: `./lab/lab.sh restore course-01`, and `ssh alice@192.168.64.40`;
- B: `task nixos:learn -- reset`, and `task nixos:learn`.

## If you see this

| Error | What to do |
| --- | --- |
| `Permission denied` | You edit a file of `/etc/nixos` without `sudo`: use `sudo nano …` |
| `command not found` | You are perhaps on the wrong machine. `hostname` says `course-01` on the practice machine. `lab.sh` and `task` are for your own computer |

<!-- check: echo >> /etc/nixos/configuration.nix => Permission denied -->
<!-- check: nixos-rebild => command not found -->

## Exercises

**1.** Which text editors are on the machine? Try `nano --version` and `vim --version`.
Choose the one you will use to edit `configuration.nix`.

> [!example]- Solution
> ```console
> $ nano --version
> …GNU nano, version …
> …
> $ vim --version
> VIM - Vi IMproved …
> …
> ```
> NixOS brings `nano`. `vim` is there because `configuration.nix` asks for it.

**2.** Find the line of `configuration.nix` that asks for `vim`.

> [!example]- Solution
> ```console
> $ grep -n vim /etc/nixos/configuration.nix
> …:    pkgs.vim
> ```

## Questions

1. Which file will you edit, and which one must you leave alone?
2. `nixos-rebuild switch` stops with an error. In what state is the machine?
3. How do you go back to the clean state?

> [!success]- Answers
> 1. You edit `configuration.nix`. You leave `lab.nix`.
> 2. As before: Nix stopped before it touched the machine.
> 3. `./lab/lab.sh restore course-01` on the Mac, or `task nixos:learn -- reset` with the
>    container.

## Recap

| New | Meaning |
| --- | --- |
| Nix, NixOS | the tool and its language; the Linux distribution built with it |
| `/etc/nixos/configuration.nix` | the description of the machine |
| `sudo nixos-rebuild switch` | make the machine from its description |
| `lab.sh restore`, `nixos:learn -- reset` | go back to the clean state |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 1 of 36. Next: [[dev/nix/first-steps|First steps with Nix]].
