---
title: Settings for any program
description: Use the settings option of NixOS modules, generate JSON, TOML and INI files from Nix, and let the build check them
tags: [linux, nixos, course, modules]
type: howto
status: complete
---

# Settings for any program

At the end of this lesson, you can give any setting to a service of NixOS, also one that
has no option of its own, and you can do the same in your modules.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You can write a module,
> from [[linux/distributions/nixos/write-a-module]].

## The problem

The SSH server has about a hundred settings. PostgreSQL has more than three hundred. If
NixOS had one option for each, somebody would have to write them all, and again at each
new version.

And your own module? The program it runs can have twenty settings. You do not want to
declare twenty options.

The answer of NixOS is one option, `settings`, that takes a whole set. It becomes the
configuration file of the program.

## 1. Use `settings`

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  services.openssh.settings = {
    PasswordAuthentication = true;
    MaxAuthTries = 3;
    AllowUsers = [ "alice" ];
  };
```

```console
$ sudo nixos-rebuild switch
…
$ grep -E "Password|MaxAuth|AllowUsers" /etc/ssh/sshd_config
AllowUsers alice
MaxAuthTries 3
PasswordAuthentication yes
```

The names are the ones of `man sshd_config`, with the same capital letters. This is the
rule for each `settings` option: **use the manual of the program**, not the one of NixOS.

NixOS writes the values as this program wants them. Your `true` became `yes`, and your list
became a name without brackets.

NixOS knows some of these settings, such as `PasswordAuthentication`, with a type and a
default. You find them on [search.nixos.org](https://search.nixos.org/options) like any
option. It does not know `MaxAuthTries`, and accepts it as it is.

## 2. Make a file from a set

Now do it in your module. Suppose that your program reads a JSON file. The package set has
a tool for that, `pkgs.formats`:

```nix title="/etc/nixos/disk-report.nix"
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.disk-report;
  format = pkgs.formats.json { };
  configFile = format.generate "disk-report.json" cfg.settings;
in
{
  options.services.disk-report = {
    enable = lib.mkEnableOption "a report of the disk space";

    settings = lib.mkOption {
      type = format.type;
      default = { };
      example = {
        title = "Disks";
      };
      description = "The settings of the report, written to disk-report.json.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.etc."disk-report.json".source = configFile;
  };
}
```

`pkgs.formats.json` is a function, and `{ }` means: no special choice. It gives two things:

- `format.type`: the type that accepts everything JSON can hold;
- `format.generate NAME VALUE`: makes the file in the store, and gives its path.

```nix title="/etc/nixos/configuration.nix (add after ./lab.nix)"
    ./disk-report.nix
```

```nix title="/etc/nixos/configuration.nix (add after time.timeZone)"
  services.disk-report.enable = true;
  services.disk-report.settings = {
    title = "Disks of the web server";
    warning = 90;
  };
```

```console
$ sudo nixos-rebuild switch
…
$ cat /etc/disk-report.json
{
  "title": "Disks of the web server",
  "warning": 90
}
```

A user can add any setting, and you do not touch the module. There are other formats, with
the same two parts: `pkgs.formats.toml`, `pkgs.formats.yaml` and `pkgs.formats.ini`.

> [!warning] Never write a password in `settings`
> The file goes into the store, and every user of the machine can read it. Part 6 of this
> course shows the right way.

## 3. Check the settings that you know

`format.type` accepts everything, so `warning = "a lot"` too. For a setting that matters,
declare an option. For the others, stay open. Replace the line `type = format.type;`:

```nix title="/etc/nixos/disk-report.nix (change type = format.type;)"
      type = lib.types.submodule {
        freeformType = format.type;

        options.warning = lib.mkOption {
          type = lib.types.ints.between 1 100;
          default = 80;
          description = "Warn when the disk is at least this full, in percent.";
        };
      };
```

| New piece | Meaning |
| --- | --- |
| `lib.types.submodule { … }` | a set with its own options inside |
| `freeformType` | the type of everything that has no option |
| `lib.types.ints.between 1 100` | a whole number from 1 to 100 |

You do not need to write this alone today. Try to recognise it: almost all the recent
modules of NixOS are made like this.

```console
$ sudo nixos-rebuild switch
…
$ cat /etc/disk-report.json
{
  "title": "Disks of the web server",
  "warning": 90
}
```

The file is the same, but now `warning = "a lot"` is an error.

## 4. Use the file in a service

```nix title="/etc/nixos/disk-report.nix (add after environment.etc)"

    systemd.services.disk-report = {
      description = "Warn when the disk is full";
      startAt = "hourly";
      path = [ pkgs.jq ];
      serviceConfig.Type = "oneshot";
      script = ''
        set -o pipefail
        warning=$(jq -r .warning ${configFile})
        used=$(df --output=pcent / | tail -n 1 | tr -dc 0-9)
        if [ "$used" -ge "$warning" ]; then
          echo "WARNING: the disk is $used% full"
        else
          echo "OK: the disk is $used% full"
        fi
      '';
    };
```

It is a normal shell script. `$used` belongs to the shell. `${configFile}` belongs to Nix:
it is the path of the file in the store. `pipefail` stops the script when `df` fails.
Without it, a missing disk would say OK.

```console
$ sudo nixos-rebuild switch
…
$ sudo systemctl start disk-report
$ sudo journalctl -u disk-report -n 5 --no-pager
…
…: OK: the disk is …% full
…
```

The script has the path of the file in the store. If you change a setting, this path
changes, so the service changes, and NixOS sees that it must use the new one. For a
service that stays running, this means a restart, without any work from you.

It is different if a program reads `/etc/disk-report.json`. This name never changes, so
NixOS does not restart the program. In that case, add
`restartTriggers = [ configFile ];` to the service.

## Break it

Make a typing mistake in a setting that NixOS does not know. In English,
"authentification" is a common mistake for `Authentication`:

```nix title="/etc/nixos/configuration.nix (change PasswordAuthentication)"
    PasswordAuthentification = false;
```

```console
$ sudo nixos-rebuild switch
…
…: Bad configuration option: PasswordAuthentification
…
error: Cannot build '/nix/store/…-check-sshd-config.drv'.
…
```

NixOS did not know the name, so there was no `does not exist`. The mistake was found in the
next part, the **build**: NixOS gave the file to `sshd` itself, and asked if it was good.
The message comes from `sshd`, and it is above the first `Cannot build`.

You were lucky: this module checks its file. Many do not. Then the service refuses to
start, or, worse, it ignores the setting, and you believe that passwords are off. After a
change in `settings`, always test the result. Repair the line. (On this practice machine, we
keep the passwords. On a real server, write `false`.)

```nix title="/etc/nixos/configuration.nix (change PasswordAuthentification)"
    PasswordAuthentication = true;
```

```console
$ sudo nixos-rebuild switch
…
```

## If you see this

| Error | What to do |
| --- | --- |
| `Bad configuration option` | `sshd` does not know this setting. Compare with `man sshd_config` |
| `is not of type` | The module knows this setting, and wants another kind of value |
| `Trying to access` | `nixos-option` cannot look inside `settings`. Ask for `services.openssh.settings` itself |

<!-- check: nix-build '<nixpkgs/nixos>' --no-out-link --arg configuration '{ services.openssh.enable = true; services.openssh.settings.MaxTries = 3; system.stateVersion = "26.11"; boot.isContainer = true; }' -A config.system.build.toplevel => Bad configuration option -->
<!-- check: nix-instantiate --eval --strict '<nixpkgs/nixos>' --arg configuration '{ services.openssh.settings.PasswordAuthentication = "no"; }' -A config.services.openssh.settings.PasswordAuthentication => is not of type -->
<!-- check: nixos-option services.openssh.settings.PasswordAuthentication => Trying to access -->

## Exercises

**1.** Set the limit of the report to 1 percent, and look at the message of the service.
Then try 200.

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (change warning =)"
>     warning = 1;
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ sudo systemctl start disk-report
> $ sudo journalctl -u disk-report -n 5 --no-pager
> …
> …: WARNING: the disk is …% full
> …
> ```
>
> ```nix title="/etc/nixos/configuration.nix (change warning =)"
>     warning = 200;
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
>        error: A definition for option `services.disk-report.settings.warning' is not of type `integer between 1 and 100 (both inclusive)'. …
> …
> ```
>
> ```nix title="/etc/nixos/configuration.nix (change warning =)"
>     warning = 90;
> ```

**2.** Add a setting `contact` with your address, without touching the module. Is it in the
file?

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (add in services.disk-report.settings = {)"
>     contact = "alice@example.com";
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ grep contact /etc/disk-report.json
>   "contact": "alice@example.com",
> ```

**3.** In a file, make a TOML text from
`{ server = { port = 8080; name = "web"; }; }`.

> [!tip]- Hint
> `pkgs.formats.toml { }` has the same two parts as `json`. In a file, get `pkgs` with
> `pkgs = import <nixpkgs> { };`. `format.generate` gives a recipe: build it with
> `nix-build FILE --no-out-link`, then read the path with `cat`.

> [!example]- Solution
> ```nix title="/tmp/toml.nix"
> let
>   pkgs = import <nixpkgs> { };
>   format = pkgs.formats.toml { };
> in
> format.generate "example.toml" {
>   server = {
>     port = 8080;
>     name = "web";
>   };
> }
> ```
>
> ```console
> $ cat $(nix-build /tmp/toml.nix --no-out-link)
> …
> [server]
> name = "web"
> port = 8080
> ```

## Questions

1. A service has a `settings` option. Where do you find the names of the settings?
2. What is the risk of a setting that the module does not declare?
3. You change one setting. Why does NixOS restart this service, and not the others?

> [!success]- Answers
> 1. In the manual of the program.
> 2. NixOS cannot check its name or its type. A mistake can stay silent.
> 3. The path of its configuration file changed, so its unit changed. The others are the
>    same.

## Recap

| New | Meaning |
| --- | --- |
| `settings` | a set that becomes the configuration file of the program |
| `pkgs.formats.json { }` | a type and a generator for JSON; also `toml`, `yaml`, `ini` |
| `format.generate NAME VALUE` | make the file, and give its path |
| `lib.types.submodule` | a set with options inside |
| `freeformType` | accept the settings without an option |

This is the end of the part about the language. You can read and write what NixOS is made
of. Before you go on, read [[dev/nix/best-practices]]: twenty rules for the files you now
write yourself. The next part makes sure that your files give the same machine in two years.

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 21 of 43. Previous: [[linux/distributions/nixos/write-a-module|Write your own module]]. Next: [[dev/nix/pinning|The same version everywhere]].
