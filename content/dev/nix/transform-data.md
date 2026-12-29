---
title: From one list to a whole configuration
description: Use map, mapAttrs, genAttrs and filter from lib to make users and sites from short data
tags: [nix, course, functional]
type: howto
status: complete
---

# From one list to a whole configuration

At the end of this lesson, you can keep a short list of your users or sites, and let Nix
write the long configuration from it.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You can write a
> function, from [[dev/nix/functions]] and [[dev/nix/function-arguments]].

## The problem

Your team has twelve people. For each one, you write a block `users.users.NAME`. You wrote
a function to remove the copies, and you still call it twelve times. When somebody joins,
you add a call.

What you really have is a list of names. In a shell script, you would write
`for name in alice bob carol`. Nix has no loop. It has functions that do the same work on
each item, and give you a new list.

## 1. The same work on each item: `map`

```console
$ nix repl
…
```

```text
nix-repl> map (name: "/home/${name}") [ "bob" "carol" ]
[
  "/home/bob"
  "/home/carol"
]
```

`map` takes two arguments: a function, and a list. It calls the function on each item, and
puts the results in a new list. The old list does not change.

Read it as: "for each `name` in the list, give `/home/name`".

## 2. The toolbox: `lib`

`map` is a part of Nix. Hundreds of other functions are in **lib**, the library of nixpkgs.
In a NixOS file, you get it from the first line. In the REPL, load it:

```text
nix-repl> lib = import <nixpkgs/lib>

nix-repl> lib.filter (port: port < 1024) [ 22 80 8080 ]
[
  22
  80
]
nix-repl> lib.concatStringsSep ", " [ "bob" "carol" ]
"bob, carol"
```

`lib.filter` keeps the items for which the function gives `true`.
`lib.concatStringsSep` makes one text from a list of texts, with a separator between them.
For numbers, first use `map toString`.

## 3. The same work on each attribute: `mapAttrs`

A set often says more than a list. Here are three sites with their ports:

```text
nix-repl> ports = { wiki = 8081; docs = 8082; blog = 8083; }

nix-repl> lib.mapAttrs (name: port: "${name} listens on ${toString port}") ports
{
  blog = "blog listens on 8083";
  docs = "docs listens on 8082";
  wiki = "wiki listens on 8081";
}
```

`mapAttrs` gives your function two arguments: the name, and the value. The result is a set
with the same names and new values.

## 4. From a list to a set: `genAttrs`

`users.users` wants a set, with one attribute for each user. You have a list. `genAttrs`
makes the bridge:

```text
nix-repl> :p lib.genAttrs [ "bob" "carol" ] (name: { isNormalUser = true; })
{
  bob = { isNormalUser = true; };
  carol = { isNormalUser = true; };
}
```

Each item becomes a **name** of the set. The function gives the value. Be careful, the
order is not the one of `map`: here the list comes first.

## 5. Use it on the machine

Leave the REPL with `:q`. Write the team in its own file:

```nix title="/etc/nixos/team.nix"
{ lib, ... }:

let
  team = [
    "bob"
    "carol"
  ];
in
{
  users.users = lib.genAttrs team (name: {
    isNormalUser = true;
    description = "Web team, ${name}";
  });
}
```

```nix title="/etc/nixos/configuration.nix (add after ./lab.nix)"
    ./team.nix
```

```console
$ sudo nixos-rebuild switch
…
$ getent passwd bob carol
bob:x:1001:100:Web team, bob:/home/bob:/run/current-system/sw/bin/bash
carol:x:1002:100:Web team, carol:/home/carol:/run/current-system/sw/bin/bash
$ id alice
uid=1000(alice) …
```

These accounts have no password and no key yet, so nobody can log in with them.

`alice` is still there: she is in `configuration.nix`, and NixOS puts the two sets
together. When Dave joins, you add one word to the list.

Before a rebuild, you can look at what your list becomes:

```console
$ nix-instantiate --eval --strict '<nixpkgs/nixos>' -A config.users.users.carol.description
"Web team, carol"
```

## 6. Choose the right tool

| You have | You want | Use |
| --- | --- | --- |
| a list | a list | `map` |
| a list | a shorter list | `lib.filter` |
| a list | a text | `lib.concatStringsSep` |
| a list | a set | `lib.genAttrs` |
| a set | a set with the same names | `lib.mapAttrs` |
| a set | a list | `lib.mapAttrsToList` |

You do not need to know more by heart. All the functions, with examples, are in the
[nixpkgs manual](https://nixos.org/manual/nixpkgs/stable/#sec-functions-library).

## Break it

Use `map` on a set:

```console
$ nix repl
…
```

```text
nix-repl> map (name: "/srv/${name}") { wiki = 8081; docs = 8082; }
error:
…
       error: expected a list but found a set: …
```

`map` works on lists only. The message says what it wanted, a list, and what it got, a
set. Look at the table of step 6: from a set to a list, it is `mapAttrsToList`.

```text
nix-repl> lib = import <nixpkgs/lib>

nix-repl> lib.mapAttrsToList (name: port: "/srv/${name}") { wiki = 8081; docs = 8082; }
[
  "/srv/docs"
  "/srv/wiki"
]
```

Like `mapAttrs`, it gives the name and the value to your function, so the function has two
blanks.

## If you see this

| Error | What to do |
| --- | --- |
| `expected a list but found a set` | You used `map` or `filter` on a set. See the table of step 6 |
| `expected a set but found a function` | The arguments are in the wrong order. `genAttrs` takes the list first, `mapAttrs` takes the function first |
| `undefined variable 'lib'` | Add `lib` to the first line of the file: `{ lib, ... }:` |
| `expected a string but found a set` | The list holds sets, not names. Take the name: `map (user: user.name) …` |

<!-- check: nix-instantiate --eval --strict -E 'map (x: x) { a = 1; }' => expected a list but found a set -->
<!-- check: nix-instantiate --eval --strict -E 'builtins.mapAttrs { a = 1; } (n: v: n)' => expected a set but found a function -->
<!-- check: sed 's/{ lib, /{ /' /etc/nixos/team.nix > /tmp/x.nix && nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration /tmp/x.nix -A config.users.users.bob.name => undefined variable 'lib' -->
<!-- check: nix-instantiate --eval --strict -E '(import <nixpkgs/lib>).genAttrs [ { name = "bob"; } ] (n: 1)' => expected a string but found a set -->

## Exercises

**1.** From `[ "wiki" "docs" ]`, make the list of the addresses `wiki.example.com` and
`docs.example.com`.

> [!example]- Solution
> ```text
> nix-repl> map (name: "${name}.example.com") [ "wiki" "docs" ]
> [
>   "wiki.example.com"
>   "docs.example.com"
> ]
> ```

**2.** Carol must be in the group `wheel`, for `sudo`, and Bob must not. Change `team.nix`: the team
becomes a set, where each name has its groups.

> [!tip]- Hint
> `team = { bob = [ ]; carol = [ "wheel" ]; };`, then the function that keeps the names.
> Here the set comes last: `lib.mapAttrs (name: groups: { … }) team`.

> [!example]- Solution
> ```nix title="/etc/nixos/team.nix"
> { lib, ... }:
>
> let
>   team = {
>     bob = [ ];
>     carol = [ "wheel" ];
>   };
> in
> {
>   users.users = lib.mapAttrs (name: groups: {
>     isNormalUser = true;
>     description = "Web team, ${name}";
>     extraGroups = groups;
>   }) team;
> }
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ id carol
> uid=1002(carol) gid=100(users) groups=100(users),1(wheel)
> ```
> Before `sudo` works, she also needs a password: `sudo passwd carol`.

**3.** From `{ web = 80; admin = 9000; ssh = 22; }`, keep only the ports under 1024.

> [!tip]- Hint
> `lib.filter` is for lists. For a set there is `lib.filterAttrs`, and its function has two
> blanks, as in `mapAttrs`.

> [!example]- Solution
> ```text
> nix-repl> lib.filterAttrs (name: port: port < 1024) { web = 80; admin = 9000; ssh = 22; }
> {
>   ssh = 22;
>   web = 80;
> }
> ```

## Questions

1. Which function replaces a `for` loop on a list?
2. `users.users` wants a set. Your names are in a list. What do you use?
3. In `lib.mapAttrs (name: value: …)`, where do the two arguments come from?

> [!success]- Answers
> 1. `map`.
> 2. `lib.genAttrs`.
> 3. From the set: `mapAttrs` calls your function once for each attribute.

## Recap

| New | Meaning |
| --- | --- |
| `map f list` | call `f` on each item |
| `lib` | the library of nixpkgs |
| `lib.filter f list` | keep the items for which `f` gives `true` |
| `lib.concatStringsSep "," list` | one text from a list |
| `lib.genAttrs list f` | a set: the items become the names |
| `lib.mapAttrs f set` | the same names, new values |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 16 of 36. Previous: [[linux/distributions/nixos/own-service|Your own service]]. Next: [[dev/nix/files-and-laziness|Several files, and only what is needed]].
