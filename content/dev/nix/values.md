---
title: Values
description: Texts, numbers, true and false, lists and attribute sets - the kinds of values in a NixOS file, and how to tell them apart
tags: [nix, course]
type: howto
status: complete
---

# Values

At the end of this lesson, you know every kind of value in `configuration.nix`, and you
know when to write quotes, brackets or braces.

> [!info] Start point
> Your practice machine, as `alice`. You need no file from before. You can open the REPL,
> from [[dev/nix/first-steps]].

## The problem

You have already seen this error: `is not of type`. You wrote `"80"`, and NixOS wanted
`80`. With a list, it wants `[ ]`. With an option that is on or off, it wants `true` and
not `"yes"`.

You can learn each case by mistake, one at a time. Or you can learn the kinds of values.
There are only seven that you will use every day.

## 1. Texts and numbers

```console
$ nix repl
…
```

`builtins.typeOf` tells the **type** of a value, its kind. It comes with Nix, like
everything in `builtins`:

```text
nix-repl> builtins.typeOf "80"
"string"
nix-repl> builtins.typeOf 80
"int"
nix-repl> 80 == "80"
false
```

A **string** is a text, between double quotes. An **int** is a whole number,
without quotes. `==` compares two values. For Nix, the number 80 and the text `"80"` are
two different things.

It is stricter than the shell. In a shell script everything is a text, and `80` and `"80"`
are the same.

## 2. Yes, no and nothing

```text
nix-repl> 80 < 1024
true
nix-repl> builtins.typeOf true
"bool"
nix-repl> !true
false
```

`true` and `false` are **booleans**. They have no quotes. `!` means "not".

There is one more special value, `null`. It means "nothing". An option that accepts `null`
can stay without a value: for example, `time.timeZone = null;` means that NixOS does not
choose a time zone.

## 3. Lists

```text
nix-repl> [ 22 80 443 ]
[
  22
  80
  443
]
nix-repl> [ 22 80 ] ++ [ 443 ]
[
  22
  80
  443
]
```

A **list** holds values in order, with a space between them. `++` puts two lists together.
This is what NixOS does when two files set `networking.firewall.allowedTCPPorts`.

A list with one value is still a list. `[ 80 ]` and `80` are different, like a box with an
apple and an apple.

## 4. Sets inside sets

You know the attribute set from the first lesson. Its type is called `set`. It can hold any
value, another set too:

```text
nix-repl> server = { name = "web-01"; ssh = { port = 22; keys = true; }; }

nix-repl> server.name
"web-01"
nix-repl> server.ssh.port
22
```

A dot takes one attribute out of a set. `server.ssh.port` reads like a path: in `server`,
take `ssh`, then `port`.

Ask for the whole set:

```text
nix-repl> server
{
  name = "web-01";
  ssh = { ... };
}
nix-repl> :p server
{
  name = "web-01";
  ssh = {
    keys = true;
    port = 22;
  };
}
```

The REPL shows only the first level. `:p` (print) shows everything. It sorts the names,
because in a set the order means nothing.

## 5. The dots on the left

In `configuration.nix`, there are dots on the left of the `=` too:

```text
nix-repl> :p { ssh.port = 22; ssh.keys = true; }
{
  ssh = {
    keys = true;
    port = 22;
  };
}
```

It is a shorter way to write a set in a set. So these two pieces of a configuration mean
the same:

```nix
{
  services.nginx.enable = true;
  services.nginx.defaultHTTPListenPort = 8080;
}
```

```nix
{
  services.nginx = {
    enable = true;
    defaultHTTPListenPort = 8080;
  };
}
```

Use the short form for one line, and the braces when there are several.

## 6. Paths

```text
nix-repl> builtins.typeOf /etc/hosts
"path"
nix-repl> ./site.nix
/home/alice/site.nix
```

A **path** is the place of a file. It has no quotes and at least one `/`. When it begins
with `./`, it starts from the folder of the file where you write it. In the REPL, that is
the folder where you opened it.

## 7. Read the configuration again

Leave the REPL with `:q`. You can now name every value in the file:

| In `configuration.nix` | Type |
| --- | --- |
| `"Europe/Paris"` | string |
| `true` | boolean |
| `[ "wheel" ]` | list, with one string |
| `[ ./lab.nix … ]` | list of paths |
| `{ isNormalUser = true; … }` | attribute set |

And `nixos-option` tells which type an option accepts:

```console
$ nixos-option networking.firewall.allowPing
…
Type:
  boolean
…
```

## Break it

In many other tools, a list has commas. Write one in the REPL:

```console
$ nix repl
…
```

```text
nix-repl> [ 80, 443 ]
error: syntax error, unexpected ','
       at «string»:1:5:
            1| [ 80, 443 ]
             |     ^
```

This one is easy: the `^` is on the comma. (`«string»` means the line you typed, not a
file.) Without the comma, but with quotes on one
value, Nix says nothing:

```text
nix-repl> [ 80 "443" ]
[
  80
  "443"
]
```

A list can mix the types, so this is a correct list for Nix. NixOS complains later, when
it gives the list to an option that wants numbers. So with `is not of type`, look at each
value of the list.

## If you see this

| Error | What to do |
| --- | --- |
| `cannot add a string to an integer` | You used `+` on a number and a text. Remove the quotes, or add them to both |
| `cannot coerce a list to a string` | You used `+` on two lists. Use `++` |
| `attribute 'prot' missing` | The set has no such name. Look at it with `:p` |
| `already defined` | The same name is twice in one set. Keep one |

<!-- check: nix-instantiate --eval -E '8080 + "1"' => cannot add a string to an integer -->
<!-- check: nix-instantiate --eval -E '[ 80 ] + [ 443 ]' => cannot coerce a list to a string -->
<!-- check: nix-instantiate --eval -E '{ port = 80; }.prot' => attribute 'prot' missing -->
<!-- check: nix-instantiate --eval -E '{ port = 80; port = 81; }' => already defined -->

## Exercises

**1.** Before you ask Nix, guess the type of each value: `"true"`, `false`, `[ ]`, `{ }`,
`"/etc/hosts"`.

> [!example]- Solution
> ```text
> nix-repl> map builtins.typeOf [ "true" false [ ] { } "/etc/hosts" ]
> [
>   "string"
>   "bool"
>   "list"
>   "set"
>   "string"
> ]
> ```
> The quotes decide: `"true"` and `"/etc/hosts"` are texts. (`map` does the same work on
> each value of a list. You will learn it in [[dev/nix/transform-data]].)

**2.** Make a set `db` with a name, a port, and a list of two users. Then ask for the
users only.

> [!example]- Solution
> ```text
> nix-repl> db = { name = "db-01"; port = 5432; users = [ "app" "backup" ]; }
>
> nix-repl> db.users
> [
>   "app"
>   "backup"
> ]
> ```

**3.** Write this with one pair of braces only: `{ boot = { tmp = { cleanOnBoot = true; }; }; }`

> [!example]- Solution
> ```text
> nix-repl> :p { boot.tmp.cleanOnBoot = true; }
> {
>   boot = {
>     tmp = { cleanOnBoot = true; };
>   };
> }
> ```

## Questions

1. An option has the type `list of string`. How do you give it one value, `alice`?
2. Which is the path, `"/srv/www"` or `/srv/www`?
3. Does the order of the lines in `configuration.nix` matter?

> [!success]- Answers
> 1. `[ "alice" ]`.
> 2. `/srv/www`. The other one is a string.
> 3. No. The file is a set, and a set has no order.

## Recap

| Type | Looks like |
| --- | --- |
| string | `"text"` |
| int | `80` |
| boolean | `true`, `false` |
| null | `null`, nothing |
| list | `[ 22 80 ]`, joined with `++` |
| attribute set | `{ name = "web-01"; }`, read with a dot |
| path | `./file`, `/etc/hosts`, no quotes |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 10 of 28. Previous: [[linux/distributions/nixos/keep-it-running|Keep the machine running]]. Next: [[dev/nix/names-and-strings|Names and texts]].
