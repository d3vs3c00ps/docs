---
title: Find packages and options
description: Search the packages and options of NixOS, ask your machine for the value of an option, and choose between a package and a module
tags: [linux, nixos, course, packages]
type: howto
status: complete
---

# Find packages and options

At the end of this lesson, you can find the name of any package or option, and you know
which of the two you need.

> [!info] Start point
> Your practice machine, as `alice`, in its clean state. You can change
> `configuration.nix` and rebuild, from
> [[linux/distributions/nixos/first-configuration]].

## The problem

NixOS has more than 100 000 packages and more than 10 000 options. Nobody knows them by
heart. And on the internet, half of the answers are for an old release. You need a way to
find the right name, for **your** release.

## 1. Search on the website

Open [search.nixos.org](https://search.nixos.org/packages). It has two searches:

| Page | Gives | You write it in |
| --- | --- | --- |
| Packages | programs, such as `htop` | `environment.systemPackages`, with `pkgs.` before it |
| Options | settings, such as `time.timeZone` | `configuration.nix`, as `name = value;` |

First choose **26.11**, the release of your machine. The website calls it a "channel".
Then search for `ripgrep`,
a fast version of `grep`. The result shows the name of the package, its version, and its
programs.

The name of the package and the name of the program can be different:

```console
$ nix-shell -p ripgrep --run "ripgrep --version"
…
…ripgrep: command not found
$ nix-shell -p ripgrep --run "rg --version"
ripgrep 15.…
…
```

The package is `ripgrep`, and the command is `rg`.

## 2. List the commands of a package

You can also ask Nix. This command downloads a package, and prints its store path. Then
look in its `bin` folder:

```console
$ nix-build '<nixpkgs>' -A ripgrep --no-out-link
…
/nix/store/…-ripgrep-15.…
$ ls $(nix-build '<nixpkgs>' -A ripgrep --no-out-link)/bin
rg
```

`<nixpkgs>` is the collection of all the packages, **nixpkgs**, in the release of your
machine. `-A` takes one attribute in it, as in `nix-instantiate`.

## 3. Ask your machine about an option

`nixos-option` shows an option, with the value that your files give it:

```console
$ nixos-option services.openssh.enable
Value:
  true

Default:
  false

Type:
  boolean

Description:
  Whether to enable the OpenSSH secure shell daemon, which
  allows secure remote logins.
…
Defined by:
  /etc/nixos/configuration.nix
```

| Part | Tells you |
| --- | --- |
| `Value` | the value in your files. The machine uses it after the next rebuild |
| `Default` | the value when nobody sets the option |
| `Type` | what you can write: here, `true` or `false` |
| `Defined by` | the file that sets it |

Give the beginning of a name, and it lists what is inside:

```console
$ nixos-option services.fail2ban
This attribute set contains:
…
bantime
…
enable
…
```

The website shows the same description. `nixos-option` adds the answer for your machine.

## 4. A package or an option?

`tmux` keeps a terminal open when your SSH connection stops. Search for it: it is in both
lists. There is a package `tmux`, and an option `programs.tmux.enable`. Which one?

- The **package** gives you the program, and nothing else.
- The **option** gives you the program and its configuration, in files that NixOS writes.

Take the option, and ask for a longer history:

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"

  programs.tmux.enable = true;
  programs.tmux.historyLimit = 50000;
```

```console
$ sudo nixos-rebuild switch
…
$ tmux -V
tmux 3.…
$ grep history-limit /etc/tmux.conf
set …history-limit …50000
```

You did not add `pkgs.tmux`, and you did not write `/etc/tmux.conf`. The part of NixOS that
does this work is a **module**. This is the rule to remember:

1. Search the **options** first: `services.NAME.enable` for a service,
   `programs.NAME.enable` for a program.
2. If there is none, add the **package**.

With a service, this matters even more. The package `nginx` alone starts nothing. The
option `services.nginx.enable` makes the user, the systemd unit and the configuration.
That is the next lesson.

## Break it

You use the command `rg` every day, so you ask for a package with this name:

```nix title="/etc/nixos/configuration.nix (add after pkgs.vim)"
    pkgs.rg
```

```console
$ sudo nixos-rebuild switch
…
…error: attribute 'rg' missing
       at /etc/nixos/configuration.nix:…
…
```

`pkgs` is an attribute set, the largest you will meet. `attribute 'rg' missing` means: in
this set, nothing is called `rg`. Nix cannot know that you think of the command. The names
after `Did you mean` only look similar, and here none is right. Search for `rg` on the
website: the package is `ripgrep`. Write this name:

```nix title="/etc/nixos/configuration.nix (change pkgs.rg)"
    pkgs.ripgrep
```

```console
$ sudo nixos-rebuild switch
…
$ rg --version
ripgrep 15.…
…
```

## If you see this

| Error | What to do |
| --- | --- |
| `attribute 'rg' missing` | No package has this name. It can be the name of a command: search on the website |
| `Couldn't resolve config path` | `nixos-option` does not know this option. Check the name, or ask for the part before the last dot |
| `has an unfree license` | The package is not free software. NixOS asks you to accept it first: see the note below |

<!-- check: nix-shell -p 'pkgs.rg' --run true => attribute 'rg' missing -->
<!-- check: nixos-option services.sshd.enabled => Couldn't resolve config path -->
<!-- check: nix-instantiate '<nixpkgs>' -A terraform => has an unfree license -->
<!-- check: NIXPKGS_ALLOW_UNFREE=1 nix-instantiate '<nixpkgs>' -A terraform => -terraform-1. -->

> [!note] Packages that are not free software
> Some packages, such as `terraform`, have a license with limits. To accept all of them,
> add `nixpkgs.config.allowUnfree = true;` to `configuration.nix`. This is for the
> packages of the machine. For `nix-shell`, run `export NIXPKGS_ALLOW_UNFREE=1` before it.

## Exercises

**1.** You need the command `dig`, for DNS. Which package has it? Use it once, without
installing it.

> [!tip]- Hint
> Search for `dig` on the website, and look at the programs of each result. `nix-shell -p`
> is in [[dev/nix/first-steps]].

> [!example]- Solution
> ```console
> $ nix-shell -p dnsutils --run "dig -v"
> …
> DiG 9.…
> ```

**2.** Is the firewall on? Which TCP ports does it open, and which file asks for them?

> [!tip]- Hint
> `nixos-option networking.firewall` lists the names inside.

> [!example]- Solution
> ```console
> $ nixos-option networking.firewall.enable
> Value:
>   true
> …
> $ nixos-option networking.firewall.allowedTCPPorts
> Value:
>   [
>     22
>   ]
> …
> Defined by:
> …
>   /nix/store/…/sshd.nix
> ```
> No file of yours opens port 22. The SSH module, `sshd.nix`, does it, because SSH is on.
> Other files in this part of the answer can set the option too, but add nothing here.

**3.** Install Git with its option, and set the default branch to `main` for every user.

> [!tip]- Hint
> Search for `programs.git`. `programs.git.config` takes a set, with the same names as a
> Git configuration: `init.defaultBranch`. The `Example` of an option often helps more
> than its `Type`.

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
>
>   programs.git.enable = true;
>   programs.git.config.init.defaultBranch = "main";
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ git config --system init.defaultBranch
> main
> ```

## Questions

1. You find an answer on a forum with an option that does not exist on your machine. Why?
2. You want PostgreSQL to run on a server. Package or option?
3. How do you find who sets the value of an option?

> [!success]- Answers
> 1. It is often for another release. Search for the option on the website, in your
>    channel.
> 2. The option, `services.postgresql.enable`. The package starts no service.
> 3. `nixos-option NAME`, then read `Defined by`.

## Recap

| New | Meaning |
| --- | --- |
| [search.nixos.org](https://search.nixos.org/packages) | search packages and options, for your release |
| nixpkgs, `<nixpkgs>` | the collection of all the packages |
| `nix-build '<nixpkgs>' -A NAME --no-out-link` | get a package, and print its store path |
| `nixos-option NAME` | the value, default, type and origin of an option |
| module | a part of NixOS that gives options and does the work behind them |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 6 of 28. Previous: [[linux/distributions/nixos/generations|Go back to an older system]]. Next: [[linux/distributions/nixos/first-service|Your first service]].
