---
title: Arguments with names
description: Functions that take an attribute set, default values, and the exact meaning of { config, pkgs, ... }
tags: [nix, course, functional]
type: howto
status: complete
---

# Arguments with names

At the end of this lesson, you can write a function that is easy to call without mistakes,
and you can explain each character of `{ config, pkgs, ... }:`.

> [!info] Start point
> Your practice machine, as `alice`. You can write and call a function, from
> [[dev/nix/functions]].

## The problem

Here is a call: `site "wiki" "8081" true false`. What does `true` mean? Is it HTTPS? The
backup? You must open the function to know. And if you exchange the last two values, there
is no error, only a site without HTTPS.

A command has the same problem, and solves it with options that have names:
`--port 8081 --https`. Nix does it with an attribute set.

## 1. One set as the argument

```console
$ mkdir -p ~/arguments
$ cd ~/arguments
```

```nix title="sites.nix"
let
  site = { name, port }: {
    url = "https://${name}.example.com";
    listen = "127.0.0.1:${toString port}";
  };
in
{
  wiki = site {
    name = "wiki";
    port = 8081;
  };
  docs = site {
    port = 8082;
    name = "docs";
  };
}
```

```console
$ nix-instantiate --eval --strict sites.nix -A docs
{ listen = "127.0.0.1:8082"; url = "https://docs.example.com"; }
```

Look at the function first. Before the colon, `{ name, port }` says: give me one set, with
these two attributes. There are **commas** here, not semicolons. It is not a set, it is the
list of the names that the function wants.

Then look at the calls. Each value has its name, and the order does not matter.

## 2. A value by default

Most sites are on port 443. Say it once, in the function, with a question mark:

```nix title="sites.nix"
let
  site =
    {
      name,
      port ? 443,
      https ? true,
    }:
    {
      url = if https then "https://${name}.example.com" else "http://${name}.example.com";
      listen = "127.0.0.1:${toString port}";
    };
in
{
  wiki = site { name = "wiki"; };
  old = site {
    name = "old";
    port = 8080;
    https = false;
  };
}
```

```console
$ nix-instantiate --eval --strict sites.nix -A wiki
{ listen = "127.0.0.1:443"; url = "https://wiki.example.com"; }
$ nix-instantiate --eval --strict sites.nix -A old
{ listen = "127.0.0.1:8080"; url = "http://old.example.com"; }
```

`port ? 443` means: if nobody gives `port`, use 443. A call then says only what is
special.

`if … then … else …` chooses between two values. The `else` is always there, because the
expression must have a value in both cases.

## 3. Nix checks the call

Write `prot` in place of `port`:

```nix title="typo.nix"
let
  site =
    {
      name,
      port ? 443,
    }:
    "${name}:${toString port}";
in
site {
  name = "wiki";
  prot = 8081;
}
```

```console
$ nix-instantiate --eval typo.nix
error:
…
       error: function 'site' called with unexpected argument 'prot'
…
       Did you mean port?
```

This check is a gift. With a default value and no check, the site would run on 443, and
you would not know why.

## 4. Three dots: accept the rest

Sometimes a function receives a big set, and needs only a part of it:

```nix title="label.nix"
let
  server = {
    name = "web-01";
    room = "B12";
    cpu = 4;
    disk = 500;
  };
  label = { name, room, ... }: "${name} in ${room}";
in
label server
```

```console
$ nix-instantiate --eval label.nix
"web-01 in B12"
```

The `...` means: there can be other attributes, ignore them. Without it, Nix refuses
`cpu` and `disk`. With it, you lose a part of the check of step 3: a typing mistake in the
name of an argument with a default value gives no error.

## 5. Read the first line of your configuration

```console
$ sed -n 2p /etc/nixos/configuration.nix
{ config, pkgs, ... }:
```

Now you can read all of it:

| Piece | Meaning |
| --- | --- |
| `{ … }:` | the file is a function. It takes one set |
| `config` | the complete configuration of the machine, from all the files |
| `pkgs` | all the packages |
| `...` | NixOS gives more than that, and this file does not use it |

NixOS calls your file, and gives it a set with `config`, `pkgs`, `lib` and a few others. If
you need `lib`, add it to the line: `{ config, lib, pkgs, ... }:`. If you do not use
`config`, you can remove it. Never remove the `...`: NixOS always gives more than you ask
for.

## Break it

Remove the three dots from a file like your configuration:

```nix title="machine.nix"
{ pkgs }:

{
  environment.systemPackages = [ pkgs.htop ];
}
```

```console
$ nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration ./machine.nix -A config.time.timeZone
error:
…
       error: function 'anonymous lambda' called with unexpected argument '…'
       at …/machine.nix:1:1:
…
```

(`--arg configuration` asks NixOS to use this file in place of yours. Nothing changes on
the machine.)

1. **What**: a function got an argument that it does not know.
2. **Which function**: `anonymous lambda`, a function without a name. A file has no name for
   its function, so look at the next line.
3. **Where**: `machine.nix:1:1`, the first line. The repair is `{ pkgs, ... }:`.

## If you see this

| Error | What to do |
| --- | --- |
| `unexpected ';', expecting '.' or '='` | In the first line of a function, the names have commas: `{ name, port }:` |
| `called without required argument 'name'` | The call does not give `name`, and it has no default value |
| `called with unexpected argument 'prot'` | A typing mistake in the call, or a missing `...` in the function |
| `expected a set but found a string` | You called with `site "wiki"`. This function wants `site { name = "wiki"; }` |

<!-- check: nix-instantiate --eval -E 'let site = { name, port ? 443 }: name; in site { }' => called without required argument 'name' -->
<!-- check: nix-instantiate --eval -E '{ name; port }: name' => unexpected ';', expecting '.' or '=' -->
<!-- check: nix-instantiate --eval typo.nix => called with unexpected argument 'prot' -->
<!-- check: nix-instantiate --eval -E 'let site = { name }: name; in site "wiki"' => expected a set but found a string -->

## Exercises

**1.** Write a function `user` that takes `name`, and `shell` with the default `"bash"`. It
gives a text such as `alice uses bash`. In a list, call it for `alice`, and for `bob` who
uses `zsh`.

> [!example]- Solution
> ```nix title="users.nix"
> let
>   user =
>     {
>       name,
>       shell ? "bash",
>     }:
>     "${name} uses ${shell}";
> in
> [
>   (user { name = "alice"; })
>   (user {
>     name = "bob";
>     shell = "zsh";
>   })
> ]
> ```
>
> ```console
> $ nix-instantiate --eval --strict users.nix
> [ "alice uses bash" "bob uses zsh" ]
> ```
> In a list, the calls need parentheses.

**2.** In step 4, remove the `...` from `label`. Which attribute does Nix complain about?

> [!example]- Solution
> ```nix title="label.nix"
> let
>   server = {
>     name = "web-01";
>     room = "B12";
>     cpu = 4;
>   };
>   label = { name, room }: "${name} in ${room}";
> in
> label server
> ```
>
> ```console
> $ nix-instantiate --eval label.nix
> error:
> …
>        error: function 'label' called with unexpected argument 'cpu'
> …
> ```

**3.** Two values have a name already, in a `let`. Call `site` with them, in the shortest
way.

> [!tip]- Hint
> `inherit` works in every set, also in the set of a call. You can give it several names.

> [!example]- Solution
> ```nix title="call.nix"
> let
>   site =
>     {
>       name,
>       port ? 443,
>     }:
>     "${name}:${toString port}";
>   name = "wiki";
>   port = 8081;
> in
> site { inherit name port; }
> ```
>
> ```console
> $ nix-instantiate --eval call.nix
> "wiki:8081"
> ```

## Questions

1. In `{ name, port ? 443 }:`, which argument must the call give?
2. Why is `...` a risk in your own functions?
3. A module begins with `{ pkgs, ... }:`, and you want to use `lib`. What do you change?

> [!success]- Answers
> 1. `name`. The other one has a default value.
> 2. If you mistype an argument that has a default value, there is no error.
> 3. The first line: `{ lib, pkgs, ... }:`.

## Recap

| New | Meaning |
| --- | --- |
| `{ a, b }: …` | a function that takes a set with `a` and `b` |
| `a ? 1` | `a` has the default value 1 |
| `...` | accept other attributes |
| `if … then … else …` | choose between two values |
| `anonymous lambda` | in an error: a function without a name, often a whole file |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 14 of 28. Previous: [[dev/nix/functions|Functions]]. Next: [[linux/distributions/nixos/own-service|Your own service]].
