---
title: How NixOS puts the files together
description: Look inside a running configuration, find who sets an option, and use mkDefault, mkForce and mkIf
tags: [linux, nixos, course, modules]
type: howto
status: complete
---

# How NixOS puts the files together

At the end of this lesson, you can find who gives an option its value, and you can say
which value wins.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You can split a
> configuration, from [[linux/distributions/nixos/split-configuration]], and you know
> functions, from [[dev/nix/function-arguments]].

## The problem

You manage ten servers. All of them share a file `base.nix`, with the time zone, the SSH
settings and the firewall. One server is in New York and needs another time zone. But two
different values are an error. Must you remove the time zone from `base.nix`, and write it
ten times?

NixOS has rules for this. They are not many, and you already know the first two.

## 1. Open the whole configuration

The REPL can load the configuration of your machine:

```console
$ nix repl --file '<nixpkgs/nixos>'
…
```

```text
nix-repl> config.time.timeZone
"Europe/Paris"
nix-repl> config.networking.firewall.allowedTCPPorts
[ 22 ]
```

`config` holds the **result**: each option, with its final value, after NixOS has read
your files and its own. It is the same `config` as in the first line of a module.

`options` holds the options themselves. Ask who sets one:

```text
nix-repl> options.time.timeZone.files
[ "/etc/nixos/configuration.nix" ]
nix-repl> options.services.openssh.enable.files
[ "/etc/nixos/configuration.nix" ]
```

This is what `nixos-option` shows as `Defined by`. It gives the files with the winning
value.

## 2. How two values become one

| Type of the option | Two files set it | Result |
| --- | --- | --- |
| list | `[ 80 ]` and `[ 443 ]` | joined: `[ 80 443 ]` |
| set | `{ bob = …; }` and `{ carol = …; }` | both |
| text of several lines, such as a script | `"a"` and `"b"` | the two texts, one after the other |
| most others: a text, a number, `true` | `"UTC"` and `"Europe/Paris"` | an error, if they differ |

This is called a **merge**. The type of the option decides. `nixos-option` shows it.

Leave the REPL with `:q`.

## 3. A value that can be replaced: `mkDefault`

Write the shared file. The function `lib.mkDefault` says: this is only a proposal.

```nix title="/etc/nixos/base.nix"
{ lib, ... }:

{
  time.timeZone = lib.mkDefault "UTC";
  networking.firewall.allowPing = lib.mkDefault false;
}
```

```nix title="/etc/nixos/configuration.nix (add after ./lab.nix)"
    ./base.nix
```

```console
$ sudo nixos-rebuild switch
…
$ nixos-option time.timeZone
Value:
  "Europe/Paris"
…
$ nixos-option networking.firewall.allowPing
Value:
  false
…
```

There is no conflict. `configuration.nix` gives a normal value, so it wins over the
proposal. Nobody else speaks about `allowPing`, so the proposal is used.

This is the answer to our problem: proposals in `base.nix`, and one normal line on the
server in New York.

## 4. A value that wins: `mkForce`

Sometimes the other file is not yours, and it does not use `mkDefault`. The practice
machine has such a file: `lab.nix` sets the name of the machine. Try to change it:

```nix title="/etc/nixos/configuration.nix (add after time.timeZone)"
  networking.hostName = "web-01";
```

```console
$ nix-instantiate --eval '<nixpkgs/nixos>' -A config.networking.hostName
error:
…
       error: The option `networking.hostName' has conflicting definition values:
…
```

`lib.mkForce` says: use this value, whatever the others say. It needs `lib`, so change the
first line too:

```nix title="/etc/nixos/configuration.nix (change networking.hostName)"
  networking.hostName = lib.mkForce "web-01";
```

```nix title="/etc/nixos/configuration.nix (change { config, pkgs, ... }:)"
{ config, lib, pkgs, ... }:
```

```console
$ nix-instantiate --eval '<nixpkgs/nixos>' -A config.networking.hostName
"web-01"
```

From the weakest to the strongest:

| Written as | Strength |
| --- | --- |
| the default value of the option | 1, the weakest |
| `lib.mkDefault value` | 2 |
| `value` | 3 |
| `lib.mkForce value` | 4, the strongest |

The strongest level wins, and NixOS forgets the others, also for a list. So
`allowedTCPPorts = lib.mkForce [ 80 ]` closes port 22, and you lose SSH.

> [!warning] Try the soft way first
> With `mkForce` in many places, nobody knows any more why a value is there. Use
> `mkDefault` in the shared file when it is yours. Keep `mkForce` for the files of others.

Take back the name, because the next lessons need it:

```nix title="/etc/nixos/configuration.nix (remove)"
  networking.hostName = lib.mkForce "web-01";
```

## 5. One option that depends on another

A module can read `config`, the final result. To read an option, begin with `config.` In
`base.nix`, open port 80 only if nginx is on:

```nix title="/etc/nixos/base.nix"
{ config, lib, ... }:

{
  time.timeZone = lib.mkDefault "UTC";
  networking.firewall.allowPing = lib.mkDefault false;

  networking.firewall.allowedTCPPorts = lib.mkIf config.services.nginx.enable [ 80 ];
}
```

```console
$ nix-instantiate --eval --strict '<nixpkgs/nixos>' -A config.networking.firewall.allowedTCPPorts
[ 22 ]
```

nginx is off, so port 80 stays closed. Turn it on:

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  services.nginx.enable = true;
```

```console
$ nix-instantiate --eval --strict '<nixpkgs/nixos>' -A config.networking.firewall.allowedTCPPorts
[ 22 80 ]
$ sudo nixos-rebuild switch
…
```

`lib.mkIf condition value` gives the value only when the condition is true. If not, it is
as if the line was not there.

How can a file read the result, when the result is made from this file? This works because
Nix is lazy. To know the ports, it needs `services.nginx.enable`. To know that, it does not
need the ports. So there is no circle.

## Break it

What if an option needs **itself**? Add a suffix to the name of the machine:

```nix title="/etc/nixos/suffix.nix"
{ config, lib, ... }:

{
  networking.hostName = lib.mkForce "${config.networking.hostName}-test";
}
```

```nix title="/etc/nixos/configuration.nix (add after ./base.nix)"
    ./suffix.nix
```

```console
$ nixos-rebuild build
…
       … while evaluating the option `networking.hostName':

       (stack trace truncated; use '--show-trace' to show the full, detailed trace)

       error: infinite recursion encountered
…
```

To know the name, Nix needs the name. It goes round in a circle, and it stops with
`infinite recursion`. The words "add to the old value" have no meaning here: there is no
old value, only one final result.

This error does not say which line is wrong. But a few lines above, `while evaluating the
option` gives the option. Search for it in your files:

```console
$ grep -n hostName /etc/nixos/*.nix
…
/etc/nixos/suffix.nix:4:  networking.hostName = lib.mkForce "${config.networking.hostName}-test";
```

The same option is on the left and on the right. That is the circle. It can also be longer:
A needs B, and B needs A.

The repair is to start from another value:

```nix title="/etc/nixos/suffix.nix"
{ lib, ... }:

let
  name = "course-01";
in
{
  environment.etc."machine-label".text = "${name}-test\n";
}
```

```console
$ sudo nixos-rebuild switch
…
$ cat /etc/machine-label
course-01-test
```

## If you see this

| Error | What to do |
| --- | --- |
| `infinite recursion encountered` | An option needs its own result. Take its name from the trace, and search for it in your files |
| `has conflicting definition values` | Use `mkDefault` in the shared file, or remove one of the two lines |
| `undefined variable 'lib'` | Add `lib` to the first line: `{ lib, … }:` |

<!-- check: nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration '{ config, ... }: { time.timeZone = config.time.timeZone; }' -A config.time.timeZone => infinite recursion encountered -->
<!-- check: nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration '{ imports = [ { time.timeZone = "UTC"; } { time.timeZone = "CET"; } ]; }' -A config.time.timeZone => has conflicting definition values -->
<!-- check: nix-instantiate --eval -E '{ ... }: { a = lib.mkDefault 1; }' => undefined variable 'lib' -->

## Exercises

**1.** On your machine, who opens port 22? Find the file, with the REPL or with
`nixos-option`.

> [!example]- Solution
> ```console
> $ nixos-option networking.firewall.allowedTCPPorts
> …
> Defined by:
> …
>   /nix/store/…/sshd.nix
> …
> ```
> `sshd.nix`, the SSH module. The other files in the list can open ports too, but add
> nothing here.

**2.** In `base.nix`, install `tree` only on the machines that have nginx.

> [!tip]- Hint
> `mkIf` works for every option, also for `environment.systemPackages`. Do you have `pkgs`
> in the first line?

> [!example]- Solution
> ```nix title="/etc/nixos/base.nix"
> {
>   config,
>   lib,
>   pkgs,
>   ...
> }:
>
> {
>   time.timeZone = lib.mkDefault "UTC";
>
>   networking.firewall.allowedTCPPorts = lib.mkIf config.services.nginx.enable [ 80 ];
>   environment.systemPackages = lib.mkIf config.services.nginx.enable [ pkgs.tree ];
> }
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ tree --version
> tree v2.…
> ```

**3.** Two files use `mkForce` on the same option, with two values. What happens? Guess,
then try with `networking.hostName`.

> [!example]- Solution
> ```nix title="/etc/nixos/suffix.nix"
> { lib, ... }:
>
> {
>   networking.hostName = lib.mkForce "one";
> }
> ```
>
> ```nix title="/etc/nixos/base.nix"
> { lib, ... }:
>
> {
>   networking.hostName = lib.mkForce "two";
> }
> ```
>
> ```console
> $ nix-instantiate --eval '<nixpkgs/nixos>' -A config.networking.hostName
> error:
> …
>        error: The option `networking.hostName' has conflicting definition values:
> …
> ```
> The two values have the same strength, so it is a conflict again.

## Questions

1. `base.nix` says `mkDefault "UTC"`, and nobody else sets the time zone. Which value do
   you get?
2. Why is `lib.mkForce [ 80 ]` dangerous for the firewall?
3. What is the difference between `config` and `options`?

> [!success]- Answers
> 1. `"UTC"`: a proposal is used when there is nothing stronger.
> 2. It replaces the whole list. Port 22, from the SSH module, is lost.
> 3. `config` holds the final values. `options` holds what each option accepts, and who
>    sets it.

## Recap

| New | Meaning |
| --- | --- |
| `nix repl --file '<nixpkgs/nixos>'` | look inside the configuration of the machine |
| `config` | the final value of each option |
| `options.NAME.files` | the files that give the winning value |
| merge | how several values become one: the type decides |
| `lib.mkDefault` | a weak value, that a normal one replaces |
| `lib.mkForce` | a strong value, that replaces the others |
| `lib.mkIf condition value` | a value only when the condition is true |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 19 of 28. Previous: [[dev/nix/reading-errors|Read any Nix error]]. Next: [[linux/distributions/nixos/write-a-module|Write your own module]].
