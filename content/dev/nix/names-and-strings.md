---
title: Names and texts
description: Give a name to a value with let, put it inside a text, write texts of several lines, and keep the variables of a shell script
tags: [nix, course]
type: howto
status: complete
---

# Names and texts

At the end of this lesson, you can write a value once and use it everywhere, and you can
put a shell script in a Nix file without surprises.

> [!info] Start point
> Your practice machine, as `alice`. You know strings, numbers and sets, from
> [[dev/nix/values]].

## The problem

The name of your domain is in the address of the site, in the certificate, in the mail
settings and in two scripts. The day it changes, you search and replace, and you forget
one. In a shell script, you would write `DOMAIN=example.com` at the top. Nix has the same
idea.

## 1. Name a value with `let`

```console
$ mkdir -p ~/names
$ cd ~/names
```

```nix title="site.nix"
let
  domain = "example.com";
in
{
  mail = "admin@example.com";
  zone = domain;
}
```

```console
$ nix-instantiate --eval site.nix
{ mail = "admin@example.com"; zone = "example.com"; }
```

`let` opens a list of names, and `in` closes it. The names exist only in what comes after
`in`. Here, `domain` is not part of the result: it is a note for you, like a variable at
the top of a script.

There is one difference with a shell variable. A name never changes its value. You cannot
give `domain` another value ten lines below.

## 2. Put a value inside a text

`mail` still holds a copy of the domain. Use the name inside the text:

```nix title="site.nix"
let
  domain = "example.com";
in
{
  mail = "admin@${domain}";
  zone = domain;
}
```

```console
$ nix-instantiate --eval site.nix -A mail
"admin@example.com"
```

(If you ask for the whole set, you see `mail = <CODE>;`. It is not an error. It means "not
worked out yet". The next step shows how to see everything.)

`${domain}` is replaced by the value. This is called **interpolation**. The braces are
always needed: `$domain` alone is only a text. And without quotes around it, you write the
name alone, as in `zone = domain;`.

## 3. A number inside a text

```nix title="site.nix"
let
  domain = "example.com";
  port = 8080;
in
{
  mail = "admin@${domain}";
  url = "http://${domain}:${port}";
}
```

```console
$ nix-instantiate --eval --strict site.nix
error:
…
       error: cannot coerce an integer to a string: 8080
```

"Coerce" means "change into". Nix does not change a number into a text by itself. Ask for
it with `toString`:

```nix title="site.nix"
let
  domain = "example.com";
  port = 8080;
in
{
  mail = "admin@${domain}";
  url = "http://${domain}:${toString port}";
}
```

```console
$ nix-instantiate --eval --strict site.nix
{ mail = "admin@example.com"; url = "http://example.com:8080"; }
```

`--strict` works out the values inside the set too, so there is no `<CODE>`. Use it for
small files like this one, not for a whole machine.

## 4. A text of several lines

For a script or a configuration file, use two single quotes, `''`, at the start and at the
end:

```nix title="check.nix"
let
  domain = "example.com";
in
''
  #!/bin/sh
  # Is the site up?
  if ! curl -fsS -o /dev/null https://${domain}; then
    echo "${domain} is down"
  fi
''
```

Show the text as it is, with `--raw`:

```console
$ nix-instantiate --eval --raw check.nix
#!/bin/sh
# Is the site up?
if ! curl -fsS -o /dev/null https://example.com; then
  echo "example.com is down"
fi
```

Look at two things. Normal double quotes `"` need nothing special inside. (But `''` ends the
text. For an empty text in the shell, write `""`.) And Nix removed
the two spaces at the start of each line, but kept the ones of `echo`. It removes the
spaces that **all** the lines have. So you can align the text with the rest of your file.

## 5. In a NixOS file

`let` goes between the first line and the big set:

```nix
{ pkgs, ... }:

let
  domain = "example.com";
in
{
  networking.domain = domain;
  services.nginx.virtualHosts."wiki.${domain}".root = "/srv/wiki";
}
```

The rest of the file does not change.

## 6. Two short forms that you will meet

When an attribute has the same name as a value, many people use `inherit`:

```nix title="short.nix"
let
  domain = "example.com";
in
{
  inherit domain;
}
```

```console
$ nix-instantiate --eval short.nix
{ domain = "example.com"; }
```

`inherit domain;` means `domain = domain;`.

On the internet, you will also see `with`:

```nix
{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    vim
    htop
  ];
}
```

`with pkgs;` means: when you do not find a name, look in `pkgs`. So `vim` works in place
of `pkgs.vim`. It is short, but with two `with` in one file, nobody knows where a name
comes from. In this course, we write `pkgs.vim`.

## Break it

Your script needs a variable of the **shell**, `HOME`:

```nix title="backup.nix"
''
  #!/bin/sh
  tar -czf backup.tar.gz "${HOME}/documents"
''
```

```console
$ nix-instantiate --eval --raw backup.nix
error: undefined variable 'HOME'
       at …/backup.nix:3:29:
…
```

Nix and the shell both use `${ }`. Nix comes first, and it looks for a **Nix** name
`HOME`. There is none.

You have two ways to leave it for the shell. The simple one is `$HOME`, without braces:
Nix does not touch it. When you need the braces, write two single quotes before the
dollar:

```nix title="backup.nix"
''
  #!/bin/sh
  tar -czf backup.tar.gz "$HOME/documents"
  echo "Saved ''${HOME}/documents"
''
```

```console
$ nix-instantiate --eval --raw backup.nix
#!/bin/sh
tar -czf backup.tar.gz "$HOME/documents"
echo "Saved ${HOME}/documents"
```

> [!warning] When both names exist
> If your Nix file also has a name `HOME`, there is no error: Nix puts its own value in
> the script. After you write a script, read the result with `--raw`.

## If you see this

| Error | What to do |
| --- | --- |
| `undefined variable 'HOME'` | A shell variable in a Nix text: write `$HOME`. With braces, write `''${HOME}` between `''`, and `\${HOME}` between double quotes |
| `cannot coerce an integer to a string` | A number inside a text: use `toString` |
| `unexpected 'in', expecting ';'` | The last line before `in` has no `;` |

<!-- check: nix-instantiate --eval -E "'' cd \${HOME} ''" => undefined variable 'HOME' -->
<!-- check: nix-instantiate --eval -E 'let port = 80; in "port ${port}"' => cannot coerce an integer to a string -->
<!-- check: nix-instantiate --eval -E 'let port = 80 in port' => unexpected 'in', expecting ';' -->

## Exercises

**1.** Write a file `db.nix`. It names a host and a port, and gives one text such as
`postgresql://db-01:5432/app`.

> [!example]- Solution
> ```nix title="db.nix"
> let
>   host = "db-01";
>   port = 5432;
> in
> "postgresql://${host}:${toString port}/app"
> ```
>
> ```console
> $ nix-instantiate --eval db.nix
> "postgresql://db-01:5432/app"
> ```
> The result of a file can be any value, not only a set.

**2.** In `let`, can a name use another name? Try with `domain`, and `www` made from it.

> [!example]- Solution
> ```nix title="www.nix"
> let
>   www = "www.${domain}";
>   domain = "example.com";
> in
> www
> ```
>
> ```console
> $ nix-instantiate --eval www.nix
> "www.example.com"
> ```
> Yes, and the order does not matter: `www` is even before `domain`.

**3.** Write a script that prints `Hello` and the shell variable `USER`, then runs it.
Save it with `--raw`, and run it with `sh`.

> [!tip]- Hint
> `nix-instantiate --eval --raw hello.nix > hello.sh`

> [!example]- Solution
> ```nix title="hello.nix"
> ''
>   echo "Hello ''${USER}"
> ''
> ```
>
> ```console
> $ nix-instantiate --eval --raw hello.nix > hello.sh
> $ sh hello.sh
> Hello alice
> ```

## Questions

1. What is the difference between `domain` and `"domain"`?
2. In a Nix text, who replaces `${name}`, and who replaces `$name`?
3. Can you see the names of a `let` from outside the file?

> [!success]- Answers
> 1. The first is a name, with a value behind it. The second is the text "domain".
> 2. Nix replaces `${name}`. It leaves `$name` alone, so the shell does it later.
> 3. No. Only the result, after `in`, is visible.

## Recap

| New | Meaning |
| --- | --- |
| `let … in …` | give names to values, for what comes after `in` |
| `"${name}"` | put a value inside a text |
| `toString` | change a number into a text |
| `'' … ''` | a text of several lines |
| `''${name}` | in a text between `''`: leave `${name}` as it is, for the shell |
| `inherit name;` | the same as `name = name;` |
| `with pkgs;` | also look for names in `pkgs` |
| `--eval --raw` | show a text without quotes |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 11 of 36. Previous: [[dev/nix/values|Values]]. Next: [[linux/distributions/nixos/split-configuration|Several files, in Git]].
