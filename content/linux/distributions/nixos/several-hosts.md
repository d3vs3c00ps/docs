---
title: One repository for all your machines
description: Organise a flake for several machines with a folder for each host, shared modules, and a function that builds them all
tags: [linux, nixos, course, modules]
type: howto
status: complete
---

# One repository for all your machines

At the end of this lesson, your repository is ready for twenty machines: what they share is
written once, and a new machine is one small folder.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/machine` from
> [[linux/distributions/nixos/flake-configuration]]. The second machine is not needed: you
> can read the configuration of a machine that does not exist. Go back to a clean machine,
> then open the next box. Do not continue from another lesson: the files are different.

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

You add a second machine. You copy the folder of the first one and change the name. Then a
third one. Six months later, you must change the SSH settings on all of them, and you edit
the same lines ten times. On the ninth one, you make a mistake.

You know the answer since [[dev/nix/functions]]: write it once, and call it. Here is how to
do it with whole machines.

## 1. Remember where you start

You will move files, and nothing must change on the machine. Nix can prove it. Keep the path
of the system before you begin:

```console
$ before=$(nix eval --raw .#nixosConfigurations.course-01.config.system.build.toplevel)
$ echo $before
/nix/store/…-nixos-system-course-01-26.11.…
```

## 2. A folder for each machine

```console
$ mkdir -p hosts/course-01 modules
$ git mv configuration.nix hosts/course-01/default.nix
$ git mv hardware-configuration.nix lab.nix hosts/course-01/
```

When you import a folder, Nix reads its file `default.nix`. So `./hosts/course-01` is enough
as a name.

Now the flake. In place of one block for each machine, write a function:

```nix title="flake.nix"
{
  description = "My machines";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { nixpkgs, ... }:
    let
      mkHost =
        name:
        nixpkgs.lib.nixosSystem {
          modules = [
            ./hosts/${name}
          ];
        };
    in
    {
      nixosConfigurations = {
        course-01 = mkHost "course-01";
      };
    };
}
```

`mkHost` ("make host") takes a name, and builds the machine of this folder. `./hosts/${name}`
is a path with a name in it.

```console
$ git add .
$ after=$(nix eval --raw .#nixosConfigurations.course-01.config.system.build.toplevel)
$ [ "$before" = "$after" ] && echo "Nothing changed"
Nothing changed
```

You did not run `switch`, and you do not need it here. The path holds the hash of the whole system. The same path means the same machine, to the
last file. You can reorganise a repository without fear, and few tools give you this
proof. Commit:

```console
$ git commit -q -m "One folder for each machine"
```

## 3. Share what is common

Which lines are the same on every machine? The time zone, the users, SSH, the tools. Move
them to a module:

```nix title="modules/common.nix"
{ pkgs, ... }:

{
  time.timeZone = "Europe/Paris";

  users.users.alice = {
    isNormalUser = true;
    extraGroups = [ "wheel" ]; # may use sudo
    initialPassword = "alice";
  };

  services.openssh.enable = true;
  programs.git.enable = true;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  environment.systemPackages = [ pkgs.vim ];
}
```

In the file of the machine, only its own part stays:

```nix title="hosts/course-01/default.nix"
{ ... }:

{
  imports = [
    ./hardware-configuration.nix
    ./lab.nix
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # The release of the first install. Do not change it when you upgrade.
  system.stateVersion = "26.11";
}
```

```nix title="flake.nix (add after ./hosts/${name})"
            ./modules/common.nix
```

`mkHost` adds the common module itself. So no machine can forget it.

```console
$ git add .
$ after=$(nix eval --raw .#nixosConfigurations.course-01.config.system.build.toplevel)
$ [ "$before" = "$after" ] && echo "Nothing changed"
Nothing changed
$ git commit -q -m "Share what is common"
```

This module still has the password of the practice machine. For real servers, put your SSH key
in it, then `services.openssh.settings.PasswordAuthentication = false;`, as in
[[linux/distributions/nixos/users-and-ssh]].

> [!warning] Two lines never go into the common module
> `system.stateVersion` is the release of the **first install** of each machine, so it can
> be different. `hardware-configuration.nix` describes the disks of one machine only.

## 4. A second machine, with another duty

A machine has a **role**: web server, database, mail. Give each role a module, with an
option to turn it on. You know how, from [[linux/distributions/nixos/write-a-module]]:

```nix title="modules/web.nix"
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.roles.web;
in
{
  options.roles.web = {
    enable = lib.mkEnableOption "the web server of the team";

    text = lib.mkOption {
      type = lib.types.str;
      default = "Welcome to ${config.networking.hostName}";
      description = "The text of the first page.";
    };
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.allowedTCPPorts = [ 80 ];
    services.nginx.enable = true;
    services.nginx.virtualHosts.default.root = pkgs.writeTextDir "index.html" "${cfg.text}\n";
  };
}
```

```nix title="flake.nix (add after ./modules/common.nix)"
            ./modules/web.nix
```

Every machine **knows** this module, and only the ones that say `enable` use it. Now the
machine. In real life, its `hardware-configuration.nix` comes from the machine itself. Here,
the one of `course-01` is good enough:

```console
$ mkdir hosts/web-01
```

```nix title="hosts/web-01/default.nix"
{ ... }:

{
  imports = [ ../course-01/hardware-configuration.nix ];

  networking.hostName = "web-01";
  roles.web.enable = true;

  boot.loader.systemd-boot.enable = true;
  system.stateVersion = "26.11";
}
```

```nix title="flake.nix (add after course-01 = mkHost)"
        web-01 = mkHost "web-01";
```

```console
$ git add .
$ nix eval .#nixosConfigurations.web-01.config.services.nginx.enable
…
true
$ nix eval .#nixosConfigurations.course-01.config.services.nginx.enable
…
false
$ nix eval .#nixosConfigurations.web-01.config.users.users.alice.isNormalUser
…
true
```

Your repository now has this form. Most repositories of NixOS look like it:

<!-- not tested: a drawing of the folders -->

```text
flake.nix              the list of the machines
flake.lock             the versions, for all of them
hosts/course-01/       what only this machine has
hosts/web-01/
modules/common.nix     what every machine has
modules/web.nix        a role, on or off
```

## 5. One value for all

You want to know, on each machine, the names of all the others. `nixosConfigurations` is an
attribute set like another one, so you can read it:

```console
$ nix eval --json .#nixosConfigurations --apply builtins.attrNames
…
["course-01","web-01"]
```

`--apply` calls a function on the value. This one gives the list of your machines to a
script: the next lessons use it.

A module can read another input of the flake too, if you give it. In a repository that you
read, you will meet `specialArgs = { inherit inputs; };` in `nixosSystem`. It adds the name `inputs` to the first line of each module, next to `config` and `pkgs`.

## 6. Read a real one

[nix-lab](https://github.com/d3vs3c00ps/nix-lab) runs a Git server, a CI server and a
Kubernetes cluster. Open its `flake.nix`. You know every idea in it: `mkHost`, `specialArgs`,
`modules/common.nix`, and one folder for each machine. Then open `hosts/gitea/default.nix`:
the whole Git server is fifty lines.

## Break it

Turn on the web role on `course-01`, and also write its own page there:

```nix title="hosts/course-01/default.nix (add after system.stateVersion)"

  roles.web.enable = true;
  services.nginx.virtualHosts.default.root = "/var/www";
```

```console
$ nixos-rebuild build --flake .
…
       error: The option `services.nginx.virtualHosts.default.root' has conflicting definition values:
       - In `/nix/store/…-source/hosts/course-01': "/var/www"
       - In `/nix/store/…-source/modules/web.nix': …
       Use `lib.mkForce value` or `lib.mkDefault value` to change the priority on any of these definitions.
…
```

With several files, this is the error that you will meet the most. The message is good: it
names the two files. `/nix/store/…-source/` is your folder.

Who is right? If a machine may choose, the shared module must say "this is only my
proposal", with `mkDefault`:

```nix title="modules/web.nix (change services.nginx.virtualHosts.default.root)"
    services.nginx.virtualHosts.default.root = lib.mkDefault (
      pkgs.writeTextDir "index.html" "${cfg.text}\n"
    );
```

```console
$ nixos-rebuild build --flake .
…
Done. The new configuration is /nix/store/…
```

The rule for a repository: `mkDefault` in the shared modules, normal values in the machines,
and `mkForce` almost never.

```console
$ git add .
$ git commit -q -m "A web role"
```

## If you see this

| Error | What to do |
| --- | --- |
| `has conflicting definition values` | Two files give the same option. Put `lib.mkDefault` in the shared one |
| `does not exist` | You wrote the name of a role that no module declares, or you forgot the module in `mkHost` |
| `is not tracked by Git` | `git add` the new folder |

<!-- check: nix-instantiate --eval --strict '<nixpkgs/nixos>' --arg configuration '{ imports = [ { time.timeZone = "UTC"; } { time.timeZone = "Europe/Paris"; } ]; }' -A config.time.timeZone => has conflicting definition values -->
<!-- check: nix-instantiate --eval --strict '<nixpkgs/nixos>' --arg configuration '{ roles.wbe.enable = true; }' -A config.time.timeZone => does not exist -->
<!-- check: sed -i 's|web-01 = mkHost "web-01"|db-01 = mkHost "db-01"|' flake.nix; mkdir hosts/db-01; echo '{ }' > hosts/db-01/default.nix; nix eval .#nixosConfigurations.db-01.config.networking.hostName; git restore flake.nix; rm -r hosts/db-01 => is not tracked by Git -->

## Exercises

**1.** Every machine must refuse root over SSH. Where do you write it? Check it for the two
machines.

> [!example]- Solution
> ```nix title="modules/common.nix (add after services.openssh.enable)"
>   services.openssh.settings.PermitRootLogin = "no";
> ```
>
> ```console
> $ for host in course-01 web-01; do nix eval --raw .#nixosConfigurations.$host.config.services.openssh.settings.PermitRootLogin 2> /dev/null; echo " $host"; done
> no course-01
> no web-01
> ```

**2.** You are tired of adding a line in `flake.nix` for each new folder in `hosts`. Make
the list alone.

> [!tip]- Hint
> `builtins.readDir ./hosts` gives a set with one attribute for each folder.
> `builtins.attrNames` gives its names, and you know `genAttrs`, from
> [[dev/nix/transform-data]].

> [!example]- Solution
> ```nix title="flake.nix"
> {
>   description = "My machines";
>
>   inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
>
>   outputs =
>     { nixpkgs, ... }:
>     let
>       mkHost =
>         name:
>         nixpkgs.lib.nixosSystem {
>           modules = [
>             ./hosts/${name}
>             ./modules/common.nix
>             ./modules/web.nix
>             { networking.hostName = nixpkgs.lib.mkDefault name; }
>           ];
>         };
>     in
>     {
>       nixosConfigurations = nixpkgs.lib.genAttrs (builtins.attrNames (builtins.readDir ./hosts)) mkHost;
>     };
> }
> ```
>
> ```console
> $ nix eval --json .#nixosConfigurations --apply builtins.attrNames
> …
> ["course-01","web-01"]
> ```
> The name of the machine now comes from the name of its folder too. Some people prefer the
> list written by hand: they see it in one place.

## Questions

1. How do you know that moving files changed nothing?
2. Which two things must stay in the folder of each machine?
3. A shared module and a machine give the same option. Which one should have `mkDefault`?

> [!success]- Answers
> 1. The path of the system, with its hash, is the same before and after.
> 2. `system.stateVersion` and `hardware-configuration.nix`.
> 3. The shared module. The machine then decides.

## Recap

| New | Meaning |
| --- | --- |
| `hosts/NAME/default.nix` | what only this machine has |
| `modules/common.nix` | what every machine has |
| role | a module with an option `enable`, for one duty |
| `mkHost` | your function that makes a machine from its name |
| `specialArgs` | more arguments for all the modules |
| `nix eval … --apply FUNCTION` | call a function on a value of the flake |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 39 of 43. Previous: [[linux/distributions/nixos/deploy|Change another machine from here]]. Next: [[linux/distributions/nixos/test-a-module|Test before you deploy]].
