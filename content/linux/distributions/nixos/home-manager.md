---
title: Your home folder too
description: Describe your shell, Git and editor settings with home-manager, inside the flake of the machine
tags: [linux, nixos, course, home-manager]
type: howto
status: complete
---

# Your home folder too

At the end of this lesson, your own settings, for the shell, Git and the rest, are in the
same repository as the machine.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/machine` from
> [[linux/distributions/nixos/flake-configuration]]. To start from a clean machine, open
> the next box.

> [!example]- Make the flake again
> ```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
>   programs.git.enable = true;
>   nix.settings.experimental-features = [
>     "nix-command"
>     "flakes"
>   ];
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ mkdir ~/machine
> $ cp /etc/nixos/*.nix ~/machine/
> $ cd ~/machine
> $ git init -q -b main
> $ git config user.name "Alice"
> $ git config user.email "alice@example.com"
> $ echo result > .gitignore
> ```
>
> ```nix title="flake.nix"
> {
>   description = "My machines";
>
>   inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
>
>   outputs =
>     { nixpkgs, ... }:
>     {
>       nixosConfigurations.course-01 = nixpkgs.lib.nixosSystem {
>         modules = [ ./configuration.nix ];
>       };
>     };
> }
> ```
>
> ```console
> $ git add .
> $ nix flake lock
> $ sudo nixos-rebuild switch --flake .
> …
> $ git add .
> $ git commit -q -m "The machine as a flake"
> ```

## The problem

NixOS describes the machine: `/etc`, the services, the users. It does not touch `/home`.
So `.bashrc`, the settings of Git and the ones of your editor are still made by hand, one
machine at a time. Many people keep them in a repository with a script that makes links.

**home-manager** is a project that does for your home folder what NixOS does for the
machine: options, a rebuild, and generations.

## 1. Add it to the flake

home-manager is not a part of nixpkgs. It is another flake, so it is a new input:

```nix title="flake.nix"
{
  description = "My machines";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, home-manager, ... }:
    {
      nixosConfigurations.course-01 = nixpkgs.lib.nixosSystem {
        modules = [
          ./configuration.nix
          home-manager.nixosModules.home-manager
          ./home.nix
        ];
      };
    };
}
```

| New line | Meaning |
| --- | --- |
| `url = "…/release-26.11"` | the release that goes with NixOS 26.11. Always change the two together |
| `inputs.nixpkgs.follows = "nixpkgs"` | home-manager has its own nixpkgs. This says: use mine |
| `home-manager.nixosModules.home-manager` | the module that adds the options `home-manager…` to NixOS |

A flake can give modules, as it gives packages. You add them to the list `modules`, like
your own files.

## 2. Describe your home folder

```nix title="home.nix"
{ ... }:

{
  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;

  home-manager.users.alice =
    { pkgs, ... }:
    {
      home.stateVersion = "26.11";

      home.packages = [ pkgs.cowsay ];

      programs.git = {
        enable = true;
        settings = {
          user.name = "Alice";
          user.email = "alice@example.com";
          init.defaultBranch = "main";
        };
      };

      programs.bash = {
        enable = true;
        shellAliases.ll = "ls -l";
      };
    };
}
```

The two `use…` lines say: use the packages of the machine, and install them in the usual
place. Copy them as they are.

Then comes a module inside the module. `home-manager.users.alice` is a function with its
own first line, and its own options. They look like the ones of NixOS, but they are
others:

| For the machine | For one user |
| --- | --- |
| `environment.systemPackages` | `home.packages` |
| `environment.etc."file"` | `home.file.".file"` |
| `programs.git.config` | `programs.git.settings` |
| `system.stateVersion` | `home.stateVersion`, with the same rule: do not change it |

The list of the options is in the
[home-manager manual](https://nix-community.github.io/home-manager/options.xhtml).

```console
$ git add .
$ sudo nixos-rebuild switch --flake .
…
Done. The new configuration is /nix/store/…
$ cowsay hello
…
< hello >
…
$ bash -ic "alias ll"
…
alias ll='ls -l'
```

One rebuild made the machine and the home folder. In a new session, `ll` works.

## 3. Look at the files

```console
$ readlink ~/.bashrc
/nix/store/…-home-manager-files/.bashrc
$ cat ~/.config/git/config
…
[user]
	email = "alice@example.com"
	name = "Alice"
```

You know this picture: the files are in the store, and your home folder has links. So you
cannot edit `.bashrc` by hand any more:

```console
$ echo "alias la='ls -a'" >> ~/.bashrc
….bashrc: Permission denied
```

Some programs want to write in their own settings file. For them, leave the file out of
home-manager.

## 4. Any other file

When a program has no option, give the file itself:

```nix title="home.nix (add after home.packages)"

      home.file.".config/notes/template.txt".text = ''
        Date:
        Server:
        What I changed:
      '';
```

```console
$ sudo nixos-rebuild switch --flake .
…
$ cat ~/.config/notes/template.txt
Date:
Server:
What I changed:
$ git add .
$ git commit -q -m "Add my home folder"
```

As with `environment.etc`, there is `text` for a text and `source` for a path. And as
always, no password and no private key: the store is open to every user.

## Break it

Turn on the settings of `readline`, that say how the keys work in the shell. But a file
made by hand is already there:

```console
$ echo "set bell-style none" > ~/.inputrc
```

```nix title="home.nix (add after home.packages)"
      programs.readline.enable = true;
```

```console
$ sudo nixos-rebuild switch --flake .
…
…Existing file '/home/alice/.inputrc' would be clobbered
…
… failed (status 4)
…
```

"Clobbered" means "lost, because something else is written over it". home-manager found a
file that it did not make, and refused to replace it. The line is in the middle of a long
text: search for the word, or run `systemctl status home-manager-alice`. `status 4` is an error of the last
part of the rebuild: the machine is new, but the service that prepares your home folder,
`home-manager-alice`, has failed.

You can move the file yourself. Or tell home-manager to keep a copy, each time:

```nix title="home.nix (add after home-manager.useUserPackages)"
  home-manager.backupFileExtension = "backup";
```

```console
$ sudo nixos-rebuild switch --flake .
…
Done. The new configuration is /nix/store/…
$ cat ~/.inputrc.backup
set bell-style none
```

Your old file is safe, with a new name. Look if something in it is worth moving to
`home.nix`, then delete the copy: if `.inputrc.backup` still exists the next time a file is
in the way, home-manager stops again.

## If you see this

| Error | What to do |
| --- | --- |
| `would be clobbered` | A file made by hand is in the way. Move it, or set `backupFileExtension` |
| `does not exist` | An option at the wrong level. `home.…` goes inside `home-manager.users.NAME`, and `environment.…` goes outside |
| `.bashrc: Permission denied` | home-manager makes this file. Change `home.nix` |

<!-- check: sudo journalctl -u home-manager-alice --no-pager => would be clobbered -->
<!-- check: nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration '{ home.packages = [ ]; }' -A config.time.timeZone => does not exist -->
<!-- check: echo >> ~/.bashrc => .bashrc: Permission denied -->

## Exercises

**1.** Give `vim` line numbers, for your user only.

> [!tip]- Hint
> `programs.vim` has `enable`, and `extraConfig` for lines of `.vimrc`.

> [!example]- Solution
> ```nix title="home.nix (add after home.packages)"
>       programs.vim = {
>         enable = true;
>         extraConfig = "set number";
>       };
> ```
>
> ```console
> $ sudo nixos-rebuild switch --flake .
> …
> ```
> Open a file with `vim`, in a new session: the numbers are there.

**2.** Set the variable `EDITOR` to `vim`, for your user.

> [!tip]- Hint
> Search for `home.sessionVariables` in the manual.

> [!example]- Solution
> ```nix title="home.nix (add after home.packages)"
>       home.sessionVariables.EDITOR = "vim";
> ```
>
> ```console
> $ sudo nixos-rebuild switch --flake .
> …
> $ bash -lc 'echo $EDITOR'
> vim
> ```
> It works in a new login session.

**3.** Bob joins the team and wants the same Git settings, with his name. How do you avoid
copying the block?

> [!tip]- Hint
> It is the problem of [[dev/nix/functions]].

> [!example]- Solution
> Write a function that gives the module of a user, and call it twice. This is a sketch.
> The user `bob` must also exist on the machine:
>
> ```nix
> let
>   person = name: {
>     home.stateVersion = "26.11";
>     programs.git.enable = true;
>     programs.git.settings.user.name = name;
>   };
> in
> {
>   users.users.bob.isNormalUser = true;
>
>   home-manager.users.alice = person "Alice";
>   home-manager.users.bob = person "Bob";
> }
> ```

## Questions

1. Who makes `/etc/ssh/sshd_config`, and who makes `~/.config/git/config`?
2. Why do the two releases, NixOS and home-manager, go together?
3. You lose your laptop. What do you need to have your shell again?

> [!success]- Answers
> 1. NixOS makes the first one, home-manager the second one.
> 2. home-manager uses the packages and the functions of nixpkgs. Another release can
>    lack something it needs.
> 3. The repository, from another machine where you did `git push`, and a machine with NixOS.
>    Your documents come from a backup.

## Recap

| New | Meaning |
| --- | --- |
| home-manager | options for the files and programs of one user |
| `inputs.X.inputs.nixpkgs.follows = "nixpkgs"` | make another flake use your nixpkgs |
| `home-manager.users.NAME` | the home configuration of a user |
| `home.packages`, `home.file` | programs and files of this user |
| `home-manager.backupFileExtension` | keep a copy of the files that are in the way |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 27 of 36. Previous: [[dev/nix/dev-shells|A shell for each project]]. Next: [[linux/distributions/nixos/workstation-apps|Programs that expect another Linux]].
