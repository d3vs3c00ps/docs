---
title: Read any Nix error
description: A method for long Nix errors - find the kind of error, the line that matters, and your own file in the trace
tags: [nix, course, debugging]
type: howto
status: complete
---

# Read any Nix error

At the end of this lesson, you have a method for every Nix error, also the ones with a
hundred lines.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You know functions and
> `import`, up to [[dev/nix/files-and-laziness]].

## The problem

You change one line, and Nix prints eighty. Most of them name files that you never wrote.
Many people copy the first line into a search engine, and find nothing, because the first
line is only `error:`.

You have already read a dozen errors in this course. This lesson puts them in order.

## 1. Four moments, four kinds of errors

An error can come at four moments. Find which one first, because the repair is different:

| Moment | How to recognise it | What is true |
| --- | --- | --- |
| Read the file | `syntax error`, `undefined variable` | A sign is missing or too much, or a name does not exist |
| Evaluate | `attribute … missing`, `is not of type`, `expected a …` | The file is well written, but a value is wrong |
| Build | `Cannot build`, `builder failed` | Nix accepted your files. A program failed while it made a package or checked a file |
| Activate | `Failed to restart`, `status 4` | The system is built and in use. A service does not start |

For the last one, leave Nix, and use `systemctl status` and `journalctl`.

## 2. The three places to look

```console
$ mkdir -p ~/errors
$ cd ~/errors
```

```nix title="ports.nix"
let
  lib = import <nixpkgs/lib>;
  line = ports: lib.concatStringsSep ", " ports;
in
{
  web = line [
    "80"
    "443"
  ];
  db = line 5432;
}
```

```console
$ nix-instantiate --eval ports.nix -A db
error:
       … while calling the 'concatStringsSep' builtin
         at …/ports.nix:3:17:
            2|   lib = import <nixpkgs/lib>;
            3|   line = ports: lib.concatStringsSep ", " ports;
             |                 ^
            4| in

       … while evaluating the second argument (the list of strings to concat) passed to builtins.concatStringsSep

       error: expected a list but found an integer: 5432
```

Read it from the **bottom to the top**:

1. **The last `error:`** says what is wrong. A list was wanted, and it got `5432`.
2. **The line above** says for what: the second argument of `concatStringsSep`.
3. **The blocks with `at`** say where Nix was. Each one is a step on the way. All of them
   together are the **trace**.

## 3. Where Nix was is not where you made the mistake

The trace shows line 3. But line 3 is right! It works for `web`:

```console
$ nix-instantiate --eval ports.nix -A web
"80, 443"
```

The mistake is on line 10, where you gave a number to `line`. Nix found out only later,
when it used the value. By default, it does not show the whole way. Ask for it with
`--show-trace`:

```console
$ nix-instantiate --eval --show-trace ports.nix -A db
error:
       … from call site
         at …/ports.nix:10:8:
            9|   ];
           10|   db = line 5432;
             |        ^
           11| }

       … while calling 'line'
…
       error: expected a list but found an integer: 5432
```

There it is: line 10. `from call site` means "the function was called from here". In a long
trace, go up from the bottom, and look for the lines with **your** files. The others, in
`/nix/store/…-nixos-…`, are the files of NixOS. They are almost never wrong.

`nixos-rebuild` accepts `--show-trace` too.

## 4. Look at a value on the way

Sometimes you do not know what a value is. `builtins.trace` prints a message when Nix
needs the value, then gives the value:

```nix title="look.nix"
let
  port = builtins.trace "someone reads the port" 8080;
in
port + 1
```

```console
$ nix-instantiate --eval look.nix
trace: someone reads the port
8081
```

It is the `echo` that you put in a shell script. Remove it after. To print the value
itself, there is `lib.traceVal`.

And for a NixOS option, you know a simpler way: `nixos-option NAME`, or
`nix-instantiate --eval '<nixpkgs/nixos>' -A config.NAME`.

## 5. When a build fails

NixOS can make a command from your script, and check it with ShellCheck, a tool that finds
mistakes in shell scripts. This one shows the size of a log
folder. Copy the file as it is. A lesson of part 5 explains it:

```nix title="/etc/nixos/log-size.nix"
{ pkgs, ... }:

{
  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "log-size";
      text = ''
        du -sh /var/log/$1
      '';
    })
  ];
}
```

```nix title="/etc/nixos/configuration.nix (add after ./lab.nix)"
    ./log-size.nix
```

```console
$ sudo nixos-rebuild switch
…
du -sh /var/log/$1
                ^-- SC2086 (info): Double quote to prevent globbing and word splitting.
…
error: Cannot build '/nix/store/…-log-size.drv'.
       Reason: builder failed with exit code 1.
…
error: Cannot build '/nix/store/…-nixos-system-course-01-26.11.….drv'.
       Reason: 1 dependency failed.
…
```

Here, the last `error:` does not help: the system failed because something in it failed.
`1 dependency failed` means "look above". Go up to the **first** `Cannot build`. It names
the thing that failed, `log-size`. The real message is above it: the output of the
program, here ShellCheck.

The repair is in the shell, not in Nix:

```nix title="/etc/nixos/log-size.nix (change du -sh)"
        du -sh "/var/log/$1"
```

```console
$ sudo nixos-rebuild switch
…
```

If the output is no longer on your screen, `nix-store --read-log`, with the path in
`.drv`, shows it again.

## 6. When you find nothing

1. **Go back to what worked.** What did you change since the last good rebuild? If the
   files are in Git, `git diff` tells you.
2. **Cut in two.** Put `#` before half of your new lines, or before one file in
   `imports`. If the error goes away, it is in the half that you removed. Continue with
   this half.
3. **Make it small.** Copy the strange expression into the REPL, alone.

## Break it

Forget the closing quote of a text:

```nix title="server.nix"
{
  name = "web-01;
  port = 80;
  user = "bob";
}
```

```console
$ nix-instantiate --eval server.nix
error: syntax error, unexpected end of file, expecting '"'
       at …/server.nix:6:1:
…
```

The place is line 6, and the file has only five lines! Nix read the text from the first
quote to the next one, on line 4, then got lost, and arrived at the end of the file.

With `unexpected end of file`, forget the line number. Look at what Nix was expecting: `"`
is a quote that you did not close. If it says `expecting ';'`, a brace `}` is often
missing. Start from the last line you changed.

Many editors help here: they color the texts, and show the brace that goes with another.

## If you see this

| Error | What to do |
| --- | --- |
| `unexpected end of file` | A quote, a `}`, a `]` or a `''` is not closed |
| `1 dependency failed` | Not the real error: go up to the first `Cannot build` |
| `stack trace truncated` | Not an error: Nix cut the trace. Add `--show-trace` if you need the rest |

<!-- check: nix-instantiate --eval server.nix => unexpected end of file -->
<!-- check: sed 's/"\/var\/log\/$1"/\/var\/log\/$1/' /etc/nixos/log-size.nix > /tmp/x.nix; nix-build '<nixpkgs/nixos>' --no-out-link --arg configuration /tmp/x.nix -A config.system.path => 1 dependency failed -->
<!-- check: nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration '{ time.timeZone = 1; }' -A config.time.timeZone => stack trace truncated -->

## Exercises

**1.** For each line, say which of the four moments it is: `expecting ';'`,
`attribute 'htopp' missing`, `builder failed`, `Failed to restart nginx.service`.

> [!example]- Solution
> Read, evaluate, build, activate. Only the last one has changed the machine.

**2.** This file is wrong. Find the line of the mistake with `--show-trace`.

```nix title="mail.nix"
let
  mail = user: "${user}@example.com";
  team = [
    "alice"
    "bob"
  ];
in
{
  one = mail "alice";
  all = mail team;
}
```

> [!tip]- Hint
> Ask for `all`. Read from the bottom, and look for `from call site`.

> [!example]- Solution
> ```console
> $ nix-instantiate --eval --show-trace mail.nix -A all
> …
>        … from call site
>          at …/mail.nix:10:9:
> …
>        error: cannot coerce a list to a string: …
> ```
> Line 10: `mail` wants one user, and gets the whole list. The repair is `map mail team`.

**3.** Repair `server.nix`, then forget the `}` of a set inside it. What does Nix say?

> [!example]- Solution
> ```nix title="server.nix"
> {
>   name = "web-01";
>   ssh = {
>     port = 22;
> }
> ```
>
> ```console
> $ nix-instantiate --eval server.nix
> error: syntax error, unexpected end of file, expecting ';'
> …
> ```
> The last `}` closed `ssh`. Nix then waited for the `;` after it.

## Questions

1. Where do you begin to read a long error?
2. The last line says `1 dependency failed`. What now?
3. The trace shows only files in `/nix/store`. Is it a bug of NixOS?

> [!success]- Answers
> 1. At the last `error:`, then go up.
> 2. Go up to the first `Cannot build`, and read the output above it.
> 3. Almost never. Add `--show-trace`, and look for your own files.

## Recap

| New | Meaning |
| --- | --- |
| trace | the way Nix took to arrive at the error |
| `--show-trace` | show the whole trace |
| `from call site` | the function was called from here |
| `builtins.trace "text" value` | print a text when the value is used |
| `Cannot build` | a program failed: read its output above |
| `nix-store --read-log PATH.drv` | the output of a build, again |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 18 of 43. Previous: [[dev/nix/files-and-laziness|Several files, and only what is needed]]. Next: [[linux/distributions/nixos/module-system|How NixOS puts the files together]].
