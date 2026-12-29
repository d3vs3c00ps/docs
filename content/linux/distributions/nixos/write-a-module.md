---
title: Write your own module
description: Turn your service into a module with options, types, defaults and an assertion, so that another machine turns it on with one line
tags: [linux, nixos, course, modules, systemd]
type: howto
status: complete
---

# Write your own module

At the end of this lesson, your own service has options like the ones of NixOS, and a
colleague can use it without reading your code.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You wrote a service in
> [[linux/distributions/nixos/own-service]], and you know `mkIf` and `config` from
> [[linux/distributions/nixos/module-system]].

## The problem

Your disk report works on one machine. On the second one, it must run each day, not each
hour. On the third one, it must look at `/data` too. So you copy the file twice and change
two lines. Now you have three files to repair when there is a mistake.

It is the problem of the function lesson: copies with small differences. For a function,
the answer was a blank. For a module, a blank is an **option**.

You have used the options of others. Now you make yours.

## 1. A module has two parts

Until now, your files only **set** options. A complete module also **declares** some:

```nix title="/etc/nixos/disk-report.nix"
{ config, lib, ... }:

{
  options.services.disk-report.enable = lib.mkEnableOption "a report of the disk space";

  config = lib.mkIf config.services.disk-report.enable {
    systemd.services.disk-report = {
      description = "Write a report of the disk space";
      startAt = "hourly";
      serviceConfig = {
        Type = "oneshot";
        StateDirectory = "disk-report";
      };
      script = ''
        df -h / > /var/lib/disk-report/report.txt
      '';
    };
  };
}
```

| Part | Meaning |
| --- | --- |
| `options` | the options that this module adds to NixOS |
| `config` | what it does with them: the options of NixOS that it sets |

`lib.mkEnableOption` makes an option of type boolean, with the default value `false`. The
text ends the sentence "Whether to enable …" in its description.

Do not mix the two `config`. In the first line, `config` is what you **read**: the final
result. `config = …` below is what you **give**.

## 2. Turn it on

```nix title="/etc/nixos/configuration.nix (add after ./lab.nix)"
    ./disk-report.nix
```

```console
$ sudo nixos-rebuild switch
…
$ systemctl cat disk-report
No files found for disk-report.service.
```

The module is there, and it does nothing: it waits for its option. This is good. You can
import the same files on all your machines, and choose on each one.

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  services.disk-report.enable = true;
```

```console
$ sudo nixos-rebuild switch
…
$ sudo systemctl start disk-report
$ cat /var/lib/disk-report/report.txt
Filesystem …
…
```

## 3. More options, with types

Now add the two differences between your machines: when, and which folders.

```nix title="/etc/nixos/disk-report.nix"
{ config, lib, ... }:

let
  cfg = config.services.disk-report;
in
{
  options.services.disk-report = {
    enable = lib.mkEnableOption "a report of the disk space";

    schedule = lib.mkOption {
      type = lib.types.str;
      default = "hourly";
      example = "Mon 08:00";
      description = "When to write the report, as a systemd calendar.";
    };

    folders = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "/" ];
      description = "The folders to look at.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.disk-report = {
      description = "Write a report of the disk space";
      startAt = cfg.schedule;
      serviceConfig = {
        Type = "oneshot";
        StateDirectory = "disk-report";
      };
      script = ''
        df -h ${lib.escapeShellArgs cfg.folders} > /var/lib/disk-report/report.txt
      '';
    };
  };
}
```

`lib.mkOption` takes a set. The usual attributes are the type, the default value, an example
and a description. `cfg` is a short name for the options of this module. Almost every module of
NixOS begins like this one.

`lib.escapeShellArgs` makes a text for the shell from a list. It adds quotes where a name
has a space, so a strange folder name cannot break your script.

These are the types that you will use most:

| Type | Accepts |
| --- | --- |
| `lib.types.bool` | `true`, `false` |
| `lib.types.str` | a text |
| `lib.types.port` | a port number |
| `lib.types.enum [ "a" "b" ]` | one of these values only |
| `lib.types.listOf T` | a list of values of type T |

Why is a folder a `str`, and not a path? It is a folder of the **running** machine. A path
without quotes, such as `/data`, is a file for Nix: it can copy the whole folder into the
store, where everybody can read it. With the type `str`, NixOS refuses a path without
quotes.

## 4. Use it like any other option

```nix title="/etc/nixos/configuration.nix (change services.disk-report.enable)"
  services.disk-report = {
    enable = true;
    schedule = "daily";
    folders = [ "/nix" ];
  };
```

```console
$ sudo nixos-rebuild switch
…
$ systemctl cat disk-report.timer
…
OnCalendar=daily
…
$ nixos-option services.disk-report.schedule
Value:
  "daily"

Default:
  "hourly"

Type:
  string
…
Example:
  "Mon 08:00"
…
```

`nixos-option` shows your description as if it came from NixOS. A colleague needs nothing
else. And the type works for you: with `folders = "/"`, the rebuild stops before it
touches the machine. But `str` accepts any text, so `schedule = "dayly"` fails only when
systemd reads it. Exercise 2 repairs this.

## 5. Refuse what makes no sense

The type `str` also accepts `"data"`, without the first `/`. The service would look in the
wrong place. For a rule like this, with your own message, write an **assertion**:

```nix title="/etc/nixos/disk-report.nix (add in config = lib.mkIf cfg.enable {)"
    assertions = [
      {
        assertion = lib.all (folder: lib.hasPrefix "/" folder) cfg.folders;
        message = "services.disk-report.folders: begin each folder with /, such as \"/data\".";
      }
    ];

```

`assertion` is what must be true. Here, `lib.all` checks each item of the list. `message` is
what the user sees if it is false. Write it for a tired person at 17:50: say what to do.

```nix title="/etc/nixos/configuration.nix (change folders =)"
    folders = [ "data" ];
```

```console
$ sudo nixos-rebuild switch
…
       Failed assertions:
       - services.disk-report.folders: begin each folder with /, such as "/data".
…
```

```nix title="/etc/nixos/configuration.nix (change folders =)"
    folders = [ "/nix" ];
```

```console
$ sudo nixos-rebuild switch
…
```

## Break it

A module can also declare an option only to share a value, such as the name of your
company. Write a small one, and set the time zone in the same file, as you did in your
first files:

```nix title="/etc/nixos/company.nix"
{ lib, ... }:

{
  options.company.domain = lib.mkOption {
    type = lib.types.str;
    default = "example.com";
    description = "The domain of the company.";
  };

  time.timeZone = "Europe/Paris";
}
```

```nix title="/etc/nixos/configuration.nix (add after ./disk-report.nix)"
    ./company.nix
```

```console
$ sudo nixos-rebuild switch
…
       error: Module `/etc/nixos/company.nix' has an unsupported attribute `time'. This is caused by introducing a top-level `config' or `options' attribute. Add configuration attributes immediately on the top level instead, or move all of them (namely: time) into the explicit `config' attribute.
…
```

A module has two forms:

- the **short** form, with settings only: everything is directly in the set;
- the **complete** form, with `options`: all the settings go in `config`.

You mixed them. As soon as a file has `options`, move the settings into `config`:

```nix title="/etc/nixos/company.nix (change time.timeZone)"
  config.time.timeZone = "Europe/Paris";
```

```console
$ sudo nixos-rebuild switch
…
```

(`configuration.nix` sets the same time zone. Two equal values are not a conflict.)

## If you see this

| Error | What to do |
| --- | --- |
| `has an unsupported attribute` | A file with `options` also has settings outside `config`. Move them |
| `does not exist` | A typing mistake, or the module is not in `imports` |
| `has no value defined` | An option without a default value, and nobody set it. Give it one, or set it |

<!-- check: nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration '{ options = { }; time.timeZone = "UTC"; }' -A config.time.timeZone => has an unsupported attribute -->
<!-- check: nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration '{ imports = [ /etc/nixos/disk-report.nix ]; services.disk-reprot.enable = true; }' -A config.time.timeZone => does not exist -->
<!-- check: nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration '{ lib, ... }: { options.a = lib.mkOption { type = lib.types.str; }; }' -A config.a => has no value defined -->

## Exercises

**1.** Add an option `keep`, a boolean with the default `false`. When it is on, the service
adds each report at the end of the file, and does not replace it.

> [!tip]- Hint
> The shell uses `>` to replace and `>>` to add. In the text of the script, you can write
> `${if cfg.keep then ">>" else ">"}`.

> [!example]- Solution
> ```nix title="/etc/nixos/disk-report.nix (add in options.services.disk-report = {)"
>     keep = lib.mkOption {
>       type = lib.types.bool;
>       default = false;
>       description = "Keep the old reports in the file.";
>     };
>
> ```
>
> ```nix title="/etc/nixos/disk-report.nix (change df -h)"
>         df -h ${lib.escapeShellArgs cfg.folders} ${if cfg.keep then ">>" else ">"} /var/lib/disk-report/report.txt
> ```
>
> ```nix title="/etc/nixos/configuration.nix (add in services.disk-report = {)"
>     keep = true;
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ sudo systemctl start disk-report
> $ sudo systemctl start disk-report
> $ grep -c Filesystem /var/lib/disk-report/report.txt
> …
> ```

**2.** The schedule must be `hourly`, `daily` or `weekly`, and nothing else. Which type do
you use? What does NixOS say for `monthly`?

> [!example]- Solution
> ```nix title="/etc/nixos/disk-report.nix (change type = lib.types.str;)"
>       type = lib.types.enum [
>         "hourly"
>         "daily"
>         "weekly"
>       ];
> ```
>
> ```nix title="/etc/nixos/disk-report.nix (change example =)"
>       example = "daily";
> ```
>
> ```nix title="/etc/nixos/configuration.nix (change schedule =)"
>     schedule = "monthly";
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
>        error: A definition for option `services.disk-report.schedule' is not of type `one of "hourly", "daily", "weekly"'. Definition values:
>        - In `/etc/nixos/configuration.nix': "monthly"
> …
> ```
>
> ```nix title="/etc/nixos/configuration.nix (change schedule =)"
>     schedule = "weekly";
> ```

**3.** In `disk-report.nix`, write the domain of the company at the top of the report. You
declared it in `company.nix`.

> [!tip]- Hint
> Every module can read every option: `config.company.domain`. In the shell,
> `{ command1; command2; } > file` sends the output of the two commands to one file.

> [!example]- Solution
> ```nix title="/etc/nixos/disk-report.nix (change df -h)"
>         {
>           echo ${lib.escapeShellArg "Report for ${config.company.domain}"}
>           df -h ${lib.escapeShellArgs cfg.folders}
>         } ${if cfg.keep then ">>" else ">"} /var/lib/disk-report/report.txt
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ sudo systemctl start disk-report
> $ grep Report /var/lib/disk-report/report.txt
> Report for example.com
> ```

## Questions

1. You import a module, and nothing changes on the machine. Is it broken?
2. Why is `description` useful in an option that only you will use?
3. When do you need an assertion, and not only a type?

> [!success]- Answers
> 1. No. A good module waits for its `enable` option.
> 2. `nixos-option` shows it. In one year, you will be happy to read it.
> 3. When the kind of the value is right, but the value is useless or dangerous, or when
>    two options do not go together.

## Recap

| New | Meaning |
| --- | --- |
| `options` | the options that a module declares |
| `config = …` | the settings that a module gives |
| `lib.mkEnableOption "text"` | an on/off option, off by default |
| `lib.mkOption { type, default, … }` | any other option |
| `cfg` | a short name for the options of the module |
| `lib.types` | the types: `str`, `bool`, `listOf`, `enum` … |
| `assertions` | rules, with a message for the user |
| `lib.escapeShellArgs` | a list, written safely for the shell |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 20 of 36. Previous: [[linux/distributions/nixos/module-system|How NixOS puts the files together]]. Next: [[linux/distributions/nixos/module-settings|Settings for any program]].
