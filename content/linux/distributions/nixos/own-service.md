---
title: Your own service
description: Turn a script into a systemd service and a timer from the NixOS configuration, and fix the command-not-found trap
tags: [linux, nixos, systemd, course]
type: howto
status: complete
---

# Your own service

At the end of this lesson, your own script runs every hour as a systemd service, and the
whole thing is one file of your NixOS configuration.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You can add a file to
> `imports`, from [[linux/distributions/nixos/split-configuration]].

## The problem

You want a report of the disk space, made every hour. On a classic server you would:

1. copy a script to `/usr/local/bin` and make it executable;
2. write `disk-report.service` and `disk-report.timer` in `/etc/systemd/system`;
3. run `systemctl daemon-reload`, then `enable`, then `start`.

That is three files and three commands, on each server. The day you stop using it, you
must remember all of them. On NixOS, it is one file, and one line that imports it. Remove
both, rebuild, and the service is gone.

## 1. Describe the service

Create the file as root (`sudo nano /etc/nixos/disk-report.nix`):

```nix title="/etc/nixos/disk-report.nix"
{ pkgs, ... }:

{
  systemd.services.disk-report = {
    description = "Write a report of the disk space";
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = "disk-report";
    };
    script = ''
      date > /var/lib/disk-report/report.txt
      df -h / >> /var/lib/disk-report/report.txt
    '';
  };
}
```

You know most of these words from systemd:

| In the file | In a unit file |
| --- | --- |
| `systemd.services.disk-report` | the name, `disk-report.service` |
| `description` | `Description=` |
| `serviceConfig` | the `[Service]` part: each attribute is a setting in it |
| `script` | what `ExecStart=` runs |

`Type = "oneshot"` is for a service that does its work and stops, not one that stays. `StateDirectory` is also from systemd: it creates `/var/lib/disk-report` before the
script starts. The two single quotes `''` begin and end a text of several lines.

## 2. Add it to the machine

A file in `/etc/nixos` does nothing until `configuration.nix` imports it:

```nix title="/etc/nixos/configuration.nix (add after ./lab.nix)"
    ./disk-report.nix
```

```console
$ sudo nixos-rebuild switch
…
```

You typed no `daemon-reload`: NixOS did it. Start the service and read the report:

```console
$ sudo systemctl start disk-report
$ cat /var/lib/disk-report/report.txt
…
Filesystem …
…
```

## 3. Look at what NixOS wrote

```console
$ systemctl cat disk-report
# /etc/systemd/system/disk-report.service…
[Unit]
Description=Write a report of the disk space
…
[Service]
…
ExecStart=/nix/store/…-unit-script-disk-report-start/bin/disk-report-start…
StateDirectory=disk-report
Type=oneshot
```

It is a normal unit file. NixOS wrote it from your lines, and put your script in the
store. To look, start and stop, use the commands you know: `systemctl status`,
`systemctl start`, `journalctl -u disk-report`. But `systemctl enable`, `disable` and
`edit` do not work here:

```console
$ sudo systemctl disable disk-report
…Read-only file system
```

To change a service, you edit the configuration, then rebuild.

## 4. Run it every hour

One more line in the service is enough, no second file:

```nix title="/etc/nixos/disk-report.nix (add after description)"
    startAt = "hourly";
```

```console
$ sudo nixos-rebuild switch
…
$ systemctl list-timers disk-report --no-pager
NEXT …
… disk-report.timer disk-report.service
…
```

You typed no `enable`: NixOS starts the timer now, and at each boot. `startAt` accepts what
`OnCalendar=` accepts in a timer: `hourly`, `daily`, `Mon 08:00`, or `*:0/15` for every
15 minutes.

For a program that stays running, such as a web application, remove `Type` and `startAt`,
and add `wantedBy = [ "multi-user.target" ];`. This is what `systemctl enable` does
elsewhere: the service starts at each boot.

## Break it

The report needs a big title. `figlet` draws one, and you use it in the script:

```nix title="/etc/nixos/disk-report.nix (add after df -h)"
      figlet "Disk report" >> /var/lib/disk-report/report.txt
```

The rebuild works. The service does not:

```console
$ sudo nixos-rebuild switch
…
$ sudo systemctl start disk-report
Job for disk-report.service failed because the control process exited with error code.
See "systemctl status disk-report.service" and "journalctl -xeu disk-report.service" for details.
$ sudo journalctl -u disk-report -n 5 --no-pager
…
… line 6: figlet: command not found
…
```

NixOS adds lines at the top of your script, so line 6 is not your line 6. The name of the
program is what matters.

> [!warning] A service does not see your programs
> Even a program that works in your shell can be missing here. A service has its own short
> `PATH`, with only basic tools such as `df`, `date`, `grep` and `sed`. On NixOS you must
> list every other program it needs. `environment.systemPackages` does not help: it is for
> people, not for services.

List it in `path`:

```nix title="/etc/nixos/disk-report.nix (add after description)"
    path = [ pkgs.figlet ];
```

```console
$ sudo nixos-rebuild switch
…
$ sudo systemctl start disk-report
$ tail -n 6 /var/lib/disk-report/report.txt
 ____  _     _                                _
|  _ \(_)___| | __  _ __ ___ _ __   ___  _ __| |_
| | | | / __| |/ / | '__/ _ \ '_ \ / _ \| '__| __|
| |_| | \__ \   <  | | |  __/ |_) | (_) | |  | |_
|____/|_|___/_|\_\ |_|  \___| .__/ \___/|_|   \__|
                            |_|
```

This is more work than on a classic server, and it buys something: the service says what
it needs. On a new server, `figlet` comes with it. Nobody has to remember to install it.

## If you see this

These errors are long. Read the **end** first: the last lines say what is wrong.

| Error | What to do |
| --- | --- |
| `undefined variable 'figlet'` | Write `pkgs.figlet`, not `figlet`: the package is in the set `pkgs` |
| `undefined variable 'hourly'` | A text without its double quotes: write `"hourly"` |
| `does not exist` | The file named in `imports` is not there. Check its name |

<!-- check: cd /etc/nixos && sed 's/pkgs.figlet/figlet/' disk-report.nix > /tmp/x.nix && nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration /tmp/x.nix -A config.systemd.services.disk-report.serviceConfig.ExecStart => undefined variable 'figlet' -->
<!-- check: sed 's/"hourly"/hourly/' /etc/nixos/disk-report.nix > /tmp/x.nix && nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration /tmp/x.nix -A config.systemd.services.disk-report.startAt => undefined variable 'hourly' -->
<!-- check: nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration '{ imports = [ /etc/nixos/disk-reprot.nix ]; }' -A config.networking.hostName => does not exist -->

## Exercises

**1.** Make the report every 15 minutes, and check the time of the next run.

> [!tip]- Hint
> Change the value of `startAt`. The list of accepted values is in step 4.

> [!example]- Solution
> ```console
> $ sudo sed -i 's|startAt = "hourly"|startAt = "*:0/15"|' /etc/nixos/disk-report.nix
> $ sudo nixos-rebuild switch
> …
> $ systemctl cat disk-report.timer
> …
> OnCalendar=*:0/15
> …
> $ systemctl list-timers disk-report --no-pager
> NEXT …
> …
> ```
> You can of course edit the file with your editor in place of `sed`.

**2.** The service runs as root, and it does not need to. Add `DynamicUser = true;` to
`serviceConfig`: systemd then makes a user for this service only. Rebuild, start the
service once, then try to read the report as `alice`.

> [!example]- Solution
> ```nix title="/etc/nixos/disk-report.nix (add after Type)"
>       DynamicUser = true;
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ sudo systemctl start disk-report
> $ cat /var/lib/disk-report/report.txt
> cat: /var/lib/disk-report/report.txt: Permission denied
> $ sudo cat /var/lib/disk-report/report.txt
> …
> Filesystem …
> …
> ```
> Only root and the service can enter the folder.

**3.** Remove the service from the machine. What stays?

> [!tip]- Hint
> One line in `configuration.nix` brings it in.

> [!example]- Solution
> ```console
> $ sudo sed -i '/disk-report.nix/d' /etc/nixos/configuration.nix
> $ sudo nixos-rebuild switch
> …
> $ systemctl cat disk-report
> No files found for disk-report.service.
> $ sudo ls /var/lib/disk-report/
> report.txt
> ```
> The service, the timer and `figlet` are gone from the system. The **data** stays: NixOS never
> deletes what a service wrote in `/var/lib`. That is what you want for a database. Here,
> remove it yourself. With `DynamicUser`, `/var/lib/disk-report` is only a link: the real
> folder is in `/var/lib/private`.
>
> ```console
> $ sudo rm -r /var/lib/private/disk-report /var/lib/disk-report
> ```

## Questions

1. You edited `disk-report.nix`, and nothing changed on the machine. What did you forget?
2. A script works in your shell and fails as a service with `command not found`. Why?
3. You delete a service from the configuration. What happens to its data?

> [!success]- Answers
> 1. `sudo nixos-rebuild switch`.
> 2. The service has its own `PATH`. Add the package to `path`.
> 3. It stays in `/var/lib`.

## Recap

| New | Meaning |
| --- | --- |
| `systemd.services.NAME` | a service, described in the configuration |
| `script` | the commands it runs |
| `serviceConfig` | lines for the `[Service]` part of the unit |
| `path` | the packages whose programs the script uses |
| `startAt` | when it runs: NixOS makes the timer |
| `StateDirectory` | a folder in `/var/lib`, made before the start |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 15 of 43. Previous: [[dev/nix/function-arguments|Arguments with names]]. Next: [[dev/nix/transform-data|From one list to a whole configuration]].
