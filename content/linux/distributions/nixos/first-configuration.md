---
title: Your first configuration
description: Read configuration.nix, add a program, change a setting, and understand what nixos-rebuild switch does
tags: [linux, nixos, course]
type: howto
status: complete
---

# Your first configuration

At the end of this lesson, you can change a NixOS machine by editing one file, and you can
read the error when you make a mistake in it.

> [!info] Start point
> Your practice machine, as `alice`, in its clean state. You know what an attribute set
> is, from [[dev/nix/first-steps]].

## The problem

A colleague asks: "How is this server configured?" On a classic server, the answer is in
fifty files of `/etc`, in the list of packages, and in the memory of the person who
installed it. And if you want a second one, you do it all again.

On NixOS, the answer is one file. You change the file, then ask NixOS to make the machine
look like it. If you know Ansible, the idea is close, with one difference: NixOS also
removes what is no longer in the file.

## 1. Read the file

```console
$ cat /etc/nixos/configuration.nix
# The configuration of this machine. Edit it, then run: sudo nixos-rebuild switch
{ config, pkgs, ... }:

{
  imports = [
    ./hardware-configuration.nix
    ./lab.nix
  ];
…
  time.timeZone = "Europe/Paris";
…
  environment.systemPackages = [
    pkgs.vim
  ];
…
}
```

You can already read most of it:

| In the file | What it is |
| --- | --- |
| `# …` | a comment |
| `{ config, pkgs, ... }:` | the first line of every NixOS file. Copy it as it is: a later lesson explains it |
| `{ … }` | one large attribute set: the description of the machine |
| `imports` | other files that are part of the description |
| `time.timeZone = "Europe/Paris";` | an option and its value |
| the other lines | options for the start of the machine, its users and SSH. You will meet them in this part |
| `[ … ]` | a **list**: values with a space or a new line between them, no comma |

An **option** is a setting that NixOS knows. `time.timeZone` is one, and there are
thousands of others. `true` and `false` are for options that are on or off.

## 2. Add a program

`pkgs` holds all the packages of NixOS, so `pkgs.htop` is the package `htop`. Open the file
with `sudo nano /etc/nixos/configuration.nix`, and add one line to the list, under
`pkgs.vim`:

```nix title="/etc/nixos/configuration.nix (add after pkgs.vim)"
    pkgs.htop
```

Nothing has changed on the machine yet. You have only changed the description:

```console
$ htop --version
…htop: command not found
```

Now make the machine follow it:

```console
$ sudo nixos-rebuild switch
building the system configuration...
…
Done. The new configuration is /nix/store/…-nixos-system-course-01-26.11.…
$ htop --version
htop 3.…
```

`htop` is now installed for every user, and the file says so.

The first line after `building` speaks of **derivations**. A derivation is a build recipe.
One small change can rebuild fifteen small files that depend on it. This is normal.

## 3. Change a setting

Which time zone does the machine use?

```console
$ date +%Z
CE…T
```

`CET` is the winter time of Paris, `CEST` the summer time. Change the line `time.timeZone`:

```nix title="/etc/nixos/configuration.nix (change time.timeZone)"
  time.timeZone = "UTC";
```

```console
$ sudo nixos-rebuild switch
…
$ date +%Z
UTC
```

On another distribution, you would use `timedatectl set-timezone`. Here that would be a
change that no file remembers, and NixOS refuses it:

```console
$ sudo timedatectl set-timezone Europe/Paris
Failed to set time zone: …
```

To set an option that is not in the file yet, add a line for it. It can go anywhere
between the first `{` and the last `}`, but not inside another set or list.

## 4. Remove a program

Delete the line of `htop`:

```nix title="/etc/nixos/configuration.nix (remove)"
    pkgs.htop
```

```console
$ sudo nixos-rebuild switch
…
$ htop --version
…/run/current-system/sw/bin/htop: No such file or directory
```

Your shell remembers where `htop` was, and it is not there any more. In a new session, the
message is `command not found`, as before.

There is no "uninstall" command. The file does not ask for `htop` any more, so the new
system does not have it.

## 5. What a rebuild does

`sudo nixos-rebuild switch` has three parts:

1. **Evaluate**: Nix reads your files and works out the whole description. A typing
   mistake stops here.
2. **Build**: Nix downloads or makes what is missing, and puts a complete new system in
   the store.
3. **Activate**: the machine moves to the new system. NixOS starts, restarts or stops
   only the services that changed.

The running machine is not touched before part 3. An error in part 1 or 2 changes nothing.
This is why you can try things: most mistakes stop there.

An error in part 3 is different. If you see `Failed to restart` or `failed (status 4)`, the
new system **is** in use, and one service does not work.
[[linux/distributions/nixos/first-service|A later lesson]] shows what to do.

## Break it

Write the name of the option with a small `z`, as many people do:

```nix title="/etc/nixos/configuration.nix (change time.timeZone)"
  time.timezone = "UTC";
```

```console
$ sudo nixos-rebuild switch
…
…error: The option `time.timezone' does not exist. Definition values:
       - In `/etc/nixos/configuration.nix': "UTC"
…
       Did you mean `time.timeZone'…
…
```

Many lines come before this. They show the way Nix took inside its own files. Skip them,
and look for the **last** `error:`

1. **What**: the option does not exist.
2. **Where**: in `/etc/nixos/configuration.nix`, with the value `"UTC"`.
3. **Help**: `Did you mean` proposes the right name.

NixOS checks the name of every option. In most files of `/etc`, a wrong name is ignored,
and you find out weeks later. Repair the line:

```nix title="/etc/nixos/configuration.nix (change time.timezone)"
  time.timeZone = "UTC";
```

> [!warning] NixOS does not check every value
> It cannot know that a time zone, a domain or a path is right. With `"Mars/Base"`, the
> rebuild works, and the machine uses UTC. After a change, look at the result, as you did
> with `date`.

## If you see this

| Error | What to do |
| --- | --- |
| `undefined variable 'htop'` | You wrote `htop` in the list. Write `pkgs.htop` |
| `attribute 'htopp' missing` | No package has this name. Read the line `Did you mean`, at the end |
| `unexpected ';'` | A list has no `;` between its values, and no `,`. It has one `;` after the `]` |
| `expecting end of file` | You wrote a line after the last `}` of the file. Move it inside |

<!-- check: cd /tmp && sed 's/pkgs.vim/htop/; s,\./,/etc/nixos/,' /etc/nixos/configuration.nix > t.nix && nixos-rebuild build -I nixos-config=t.nix => undefined variable 'htop' -->
<!-- check: cd /tmp && sed 's/pkgs.vim/pkgs.htopp/; s,\./,/etc/nixos/,' /etc/nixos/configuration.nix > t.nix && nixos-rebuild build -I nixos-config=t.nix => attribute 'htopp' missing -->
<!-- check: cd /tmp && sed 's/pkgs.vim/pkgs.vim;/; s,\./,/etc/nixos/,' /etc/nixos/configuration.nix > t.nix && nixos-rebuild build -I nixos-config=t.nix => unexpected ';' -->
<!-- check: cd /tmp && { sed 's,\./,/etc/nixos/,' /etc/nixos/configuration.nix; echo 'time.hardwareClockInLocalTime = true;'; } > t.nix && nixos-rebuild build -I nixos-config=t.nix; cd => expecting end of file -->

## Exercises

**1.** Install `tree` and `jq` with one rebuild.

> [!tip]- Hint
> The list can hold as many packages as you want, one on each line.

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (add after pkgs.vim)"
>     pkgs.tree
>     pkgs.jq
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ tree --version
> tree v2.…
> $ jq --version
> jq-1.…
> ```

**2.** The option `i18n.defaultLocale` is the language of the system. Set it to British
English, `en_GB.UTF-8`, then look at `/etc/locale.conf`.

> [!tip]- Hint
> The value is a text, like the time zone. Write it whole: `.UTF-8` is part of it.

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (add after time.timeZone)"
>   i18n.defaultLocale = "en_GB.UTF-8";
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ cat /etc/locale.conf
> …
> LANG=en_GB.UTF-8
> …
> ```

**3.** Run `sudo nixos-rebuild switch` again, with no change. What happens?

> [!example]- Solution
> ```console
> $ sudo nixos-rebuild switch
> …
> Done. The new configuration is /nix/store/…-nixos-system-course-01-26.11.…
> ```
> It is quick, and the store path is the same as before. The same description gives the
> same system. You can run it as often as you want.

## Questions

1. You add `pkgs.git` to the file, and `git` is still not found. What did you forget?
2. A rebuild fails with "option does not exist". Is the machine in danger?
3. How do you know which packages a colleague added on a NixOS server?

> [!success]- Answers
> 1. `sudo nixos-rebuild switch`. The file is only a description.
> 2. No. The error came while Nix was reading the files. The old system still runs.
> 3. Read the configuration: `environment.systemPackages`, and the options that are on.

## Recap

| New | Meaning |
| --- | --- |
| `/etc/nixos/configuration.nix` | the description of the machine |
| option | a setting that NixOS knows, such as `time.timeZone` |
| `[ a b ]` | a list: no comma between the values |
| `environment.systemPackages` | the programs installed for every user |
| `pkgs.NAME` | a package |
| `sudo nixos-rebuild switch` | evaluate, build, then activate the new system |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 4 of 28. Previous: [[dev/nix/store|The store]]. Next: [[linux/distributions/nixos/generations|Go back to an older system]].
