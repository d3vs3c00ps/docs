---
title: Functions
description: A function is a template with blanks - write one, call it, use it to remove copies, and read the first line of configuration.nix
tags: [nix, course, functional]
type: howto
status: complete
---

# Functions

At the end of this lesson, you can replace copied blocks with one function, and you know
what the first line of `configuration.nix` means.

> [!info] Start point
> Your practice machine, as `alice`. You know texts, `${ }`, lists, attribute sets and
> `let` from [[dev/nix/values]] and [[dev/nix/names-and-strings]].

## The problem

You manage three internal sites. Each one needs an address and a folder:

```console
$ mkdir -p ~/functions
$ cd ~/functions
```

```nix title="sites.nix"
{
  wiki = {
    url = "https://wiki.example.com";
    root = "/srv/www/wiki";
  };
  docs = {
    url = "https://docs.example.com";
    root = "/srv/www/docs";
  };
  blog = {
    url = "https://blog.example.com";
    root = "/srv/ww/blog";
  };
}
```

Did you see the mistake in the last one? It says `/srv/ww`. When you copy a block and
change a word, mistakes like this one hide well. With thirty sites, you will not find it.

The three blocks are the same, except for one word. You need a **template** with a blank.

## 1. A text with a blank

Open the REPL and write a template for the address:

```console
$ nix repl
…
```

```text
nix-repl> url = name: "https://${name}.example.com"

```

Read it from left to right:

| Part | Meaning |
| --- | --- |
| `url =` | the template is called `url` |
| `name:` | it has one blank, called `name` |
| `"https://${name}.example.com"` | the result, once the blank is filled |

The **colon** makes it a **function**. A function is a value with a blank: it cannot give
its result until you fill the blank.

## 2. Fill the blank

Write the function, a space, and the value for the blank:

```text
nix-repl> url "wiki"
"https://wiki.example.com"
nix-repl> url "docs"
"https://docs.example.com"
```

This is a **call**, and the value you give is the **argument**. There are no brackets and
no commas. As in a shell command, a space separates the name and the argument. But a text
keeps its quotes: `url "wiki"`.

What if you do not fill the blank?

```text
nix-repl> url
«lambda url @ …»
```

Nix answers with the function itself. **Lambda** is an old name for a function. When you see
`«lambda …»` where you expected a result, an argument is missing.

## 3. A bigger result

The result can be anything, an attribute set too. Here is the whole block of a site as a
function:

```text
nix-repl> site = name: { url = "https://${name}.example.com"; root = "/srv/www/${name}"; }

nix-repl> site "wiki"
{
  root = "/srv/www/wiki";
  url = "https://wiki.example.com";
}
```

You wrote `name` once, and used it in two places.

## 4. Remove the copies

Leave the REPL with `:q`. Use `let` to name the function in the file, then call it three
times:

```nix title="sites.nix"
let
  site = name: {
    url = "https://${name}.example.com";
    root = "/srv/www/${name}";
  };
in
{
  wiki = site "wiki";
  docs = site "docs";
  blog = site "blog";
}
```

```console
$ nix-instantiate --eval --strict sites.nix -A blog
{ root = "/srv/www/blog"; url = "https://blog.example.com"; }
```

Why `--strict`? Nix works only when it must. Without this option, it does not work out the
values inside the set, and shows `<CODE>` in their place:

```console
$ nix-instantiate --eval sites.nix -A blog
{ root = <CODE>; url = <CODE>; }
```

The mistake is gone, and it cannot come back in one site only. To move all the sites to
`/data/www`, you change one line.

## 5. Two blanks

Each site now needs its own port. Add a second blank after the first:

```console
$ nix repl
…
```

```text
nix-repl> site = name: port: "${name} listens on ${toString port}"

nix-repl> site "wiki" 8081
"wiki listens on 8081"
```

One `name:` for each blank, and the values in the same order. `toString` turns the number
into text, because `${ }` does not accept a number.

With four or five blanks, the order becomes hard to remember. The next lesson,
[[dev/nix/function-arguments]], gives them names at the call.

## 6. You have already seen one

Look at the start of your machine's configuration:

```console
$ sed -n 2,4p /etc/nixos/configuration.nix
{ config, pkgs, ... }:

{
```

There is a colon at the end of the first line. So the whole file is a function, and its
result is the big attribute set below. You never call it: NixOS does.

This form of the blank, with braces, is new. It is one blank that receives one attribute
set. The braces list what we take from it: `config`, and `pkgs`, the set of all packages.
This is why you can write `pkgs.vim` in this file. The three dots are real Nix code: they
mean "and others, that I do not use". The next lesson is about this form.

## Break it

Put two addresses in a list. Type exactly this:

```text
nix-repl> url = name: "https://${name}.example.com"

nix-repl> [ url "wiki" ]
[
  «lambda url @ …»
  "wiki"
]
```

There is no error, but the result is wrong: the list has **two** items, the function and
the text. In a list, spaces separate the items. Nix does not see a call.

Put the call between parentheses:

```text
nix-repl> [ (url "wiki") (url "docs") ]
[
  "https://wiki.example.com"
  "https://docs.example.com"
]
```

In a list, always put a call between parentheses. Do the same when an argument is itself a
call: `url (mail "alice")`.

## If you see this

| Error or value | What to do |
| --- | --- |
| `undefined variable 'wiki'` | A text without its double quotes: write `url "wiki"` |
| `<LAMBDA>` | An argument is missing. In the REPL it is `«lambda …»` |
| `attempt to call something which is not a function but a string` | One argument too many, or two values side by side without `+` or `++` |

<!-- check: nix-instantiate --eval -E 'let url = name: "https://${name}"; in url wiki' => undefined variable 'wiki' -->
<!-- check: nix-instantiate --eval -E 'let site = a: b: a; in site "wiki"' => <LAMBDA> -->
<!-- check: nix-instantiate --eval -E 'let url = name: "https://${name}"; in url "wiki" "docs"' => attempt to call something which is not a function but a string -->

## Exercises

**1.** In the REPL, write a function `mail` that turns `"alice"` into
`"alice@example.com"`.

> [!example]- Solution
> ```text
> nix-repl> mail = user: "${user}@example.com"
>
> nix-repl> mail "alice"
> "alice@example.com"
> ```

**2.** In `sites.nix`, give each site a port: 8081, 8082 and 8083.

> [!tip]- Hint
> Add a second blank to `site`. The port stays a number: write `port = port;`.

> [!example]- Solution
> ```nix title="sites.nix"
> let
>   site = name: port: {
>     url = "https://${name}.example.com";
>     root = "/srv/www/${name}";
>     port = port;
>   };
> in
> {
>   wiki = site "wiki" 8081;
>   docs = site "docs" 8082;
>   blog = site "blog" 8083;
> }
> ```
>
> ```console
> $ nix-instantiate --eval --strict sites.nix -A docs.port
> 8082
> ```
>
> In `port = port;`, the left one is the attribute, the right one is the blank. People
> usually write `inherit port;`, which means the same here.

**3.** Forget the port of `blog` on purpose. What does `blog` become?

> [!example]- Solution
> ```nix title="broken.nix"
> let
>   site = name: port: {
>     url = "https://${name}.example.com";
>     port = port;
>   };
> in
> {
>   blog = site "blog";
> }
> ```
>
> ```console
> $ nix-instantiate --eval --strict broken.nix -A blog
> <LAMBDA>
> ```
>
> One blank is still empty, so the value is still a function. `nix-instantiate` writes
> `<LAMBDA>` where the REPL writes `«lambda …»`.

## Questions

1. Which character tells you that a value is a function?
2. Nix shows `«lambda …»` and you expected a text. What is missing?
3. How many items are in `[ url "a" "b" ]`?

> [!success]- Answers
> 1. The colon after a name, as in `name:`.
> 2. An argument.
> 3. Three: the function `url`, `"a"` and `"b"`.

## Recap

| New | Meaning |
| --- | --- |
| `name: result` | a function: a result with a blank called `name` |
| `f value` | call the function `f` with an argument |
| `a: b: result` | a function with two blanks, filled in order |
| `[ (f x) (f y) ]` | calls inside a list need parentheses |
| `«lambda …»`, `<LAMBDA>` | a function that still waits for an argument |
| `--strict` | show every value inside the result |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 13 of 28. Previous: [[linux/distributions/nixos/split-configuration|Several files, in Git]]. Next: [[dev/nix/function-arguments|Arguments with names]].
