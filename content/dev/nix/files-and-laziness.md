---
title: Several files, and only what is needed
description: Import a Nix file, read JSON and text files, understand what a path puts in the store, and why an error can hide for weeks
tags: [nix, course, functional]
type: howto
status: complete
---

# Several files, and only what is needed

At the end of this lesson, you can use data from other files in your configuration, and
you know why Nix sometimes finds a mistake very late.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You know `let`, `map`
> and the function `mapAttrs`, from [[dev/nix/transform-data]].

## The problem

The list of your servers is not yours. Another team keeps it in a JSON file, and a tool
updates it each night. If you copy it by hand in a Nix file, it is wrong the next day.

Nix can read this file directly. But there are three kinds of files, and three ways to
read them. If you mix them, the errors are strange.

## 1. A Nix file: `import`

```console
$ mkdir -p ~/files
$ cd ~/files
```

```nix title="ports.nix"
{
  web = 80;
  database = 5432;
}
```

```nix title="main.nix"
let
  ports = import ./ports.nix;
in
"The database is on port ${toString ports.database}"
```

```console
$ nix-instantiate --eval main.nix
"The database is on port 5432"
```

`import` reads a Nix file and gives its value. Here, the value is a set. Nix works out
`ports.nix` alone: this file does not see the names of `main.nix`. If it needs one, make it
a function, as in exercise 2.

> [!note] `import` and `imports`
> They look the same. `import ./file.nix` is a function of Nix: it gives a value, and you
> do what you want with it. `imports = [ ./file.nix ];` is a special line of a NixOS module:
> the file is a part of the configuration of the machine.

## 2. A data file: `fromJSON`

```console
$ echo '{ "web-01": { "ip": "10.0.0.11" }, "db-01": { "ip": "10.0.0.21" } }' > servers.json
```

```nix title="servers.nix"
let
  servers = builtins.fromJSON (builtins.readFile ./servers.json);
in
builtins.mapAttrs (name: server: server.ip) servers
```

```console
$ nix-instantiate --eval --strict servers.nix
{ db-01 = "10.0.0.21"; web-01 = "10.0.0.11"; }
```

There are two steps. `builtins.readFile` gives the content of the file, as one text.
`builtins.fromJSON` changes this text into Nix values: a JSON object becomes a set. There
is also `builtins.fromTOML`. (`builtins.mapAttrs` is the same function as `lib.mapAttrs`.)

## 3. A file as it is: its path

Some files are neither Nix nor data for Nix: a logo, a certificate, a configuration that
somebody gave you. You want the file itself on the machine. Give its path to an option:

```console
$ echo 'Call the web team before you restart anything.' > notice.txt
$ sudo cp notice.txt /etc/nixos/
```

```nix title="/etc/nixos/notice.nix"
{ ... }:

{
  environment.etc."notice.txt".source = ./notice.txt;
}
```

```nix title="/etc/nixos/configuration.nix (add after ./lab.nix)"
    ./notice.nix
```

```console
$ sudo nixos-rebuild switch
…
$ cat /etc/notice.txt
Call the web team before you restart anything.
$ readlink -f /etc/notice.txt
/nix/store/…-notice.txt
```

`environment.etc` makes files in `/etc`. Look at the last line: Nix **copied** the file
into the store. It does this with each path that you give to an option like this one. So
the machine no longer needs `/etc/nixos/notice.txt`, until the next rebuild.

> [!warning] Never do this with a password or a private key
> Every user of the machine can read the store. The same is true for a text that you write
> in a `.nix` file. A secret needs another way, in part 6 of this course.

## 4. Nix does only what is needed

Here is a file with a mistake. `prot` does not exist:

```nix title="lazy.nix"
let
  server = {
    port = 80;
  };
in
{
  name = "web-01";
  listen = server.prot;
}
```

```console
$ nix-instantiate --eval lazy.nix -A name
"web-01"
$ nix-instantiate --eval lazy.nix -A listen
error: attribute 'prot' missing
…
```

You asked for `name`, and Nix did not work out the value of `listen`. This is called **laziness**:
Nix works out a value only when something needs it.

It is what makes NixOS possible. `pkgs` holds more than 100 000 packages, and Nix reads
only the few that you use.

It also explains two things that you have met:

- `<CODE>` in an output means: a value that nobody has needed yet. `--strict` asks for
  all of them.
- An option with a wrong value can stay silent. If the service is off, nobody reads its
  other options.

## 5. An error that hides

See it on the machine. In your notice file, configure a web server, with a mistake, and
leave it off:

```nix title="/etc/nixos/notice.nix"
{ ... }:

{
  environment.etc."notice.txt".source = ./notice.txt;

  services.nginx.enable = false;
  services.nginx.virtualHosts."intranet".root = 80;
}
```

```console
$ sudo nixos-rebuild switch
…
Done. The new configuration is /nix/store/…
```

No error: `root = 80` makes no sense, but nobody reads it. The day a colleague changes
`false` to `true`, the rebuild fails, on a line that they did not touch:

```nix title="/etc/nixos/notice.nix (change services.nginx.enable)"
  services.nginx.enable = true;
```

```console
$ nixos-rebuild build
…
…error: A definition for option `services.nginx.virtualHosts.intranet.root' is not of type …
…
```

So when you prepare a service for later, turn it on once with `nixos-rebuild build`. It
does not touch the running machine, and it reads the options that the service uses. Now
remove the web server:

```nix title="/etc/nixos/notice.nix"
{ ... }:

{
  environment.etc."notice.txt".source = ./notice.txt;
}
```

## Break it

Use `import` on the JSON file:

```nix title="wrong.nix"
import ./servers.json
```

```console
$ nix-instantiate --eval wrong.nix
error:
…
       error: syntax error, unexpected ':', expecting '.' or '='
       at …/servers.json:1:11:
            1| { "web-01": { "ip": "10.0.0.11" }, "db-01": { "ip": "10.0.0.21" } }
             |           ^
…
```

The error is in `servers.json`, but this file is correct JSON. The problem is who reads
it. `import` reads **Nix**, and in Nix a name is followed by `=`, not by `:`. The repair is
in your file: `builtins.fromJSON (builtins.readFile ./servers.json)`.

When a syntax error is in a file that is not Nix, look for the `import` that reads it.

## If you see this

| Error | What to do |
| --- | --- |
| `does not exist` | The file is not there. A path starts from the folder of the file where you write it |
| `doesn't represent an absolute path` | The path is between quotes. Write `./ports.nix`, without them |
| `infinite recursion encountered` | You wrote `ports = import ports.nix;`. Nix looks for the name `ports`. Write `./ports.nix` |
| `unexpected ':'` | `import` on a JSON file. Use `fromJSON` |

<!-- check: nix-instantiate --eval -E 'import ./port.nix' => does not exist -->
<!-- check: nix-instantiate --eval -E 'builtins.readFile "ports.nix"' => doesn't represent an absolute path -->
<!-- check: nix-instantiate --eval -E 'let ports = import ports.nix; in ports' => infinite recursion encountered -->
<!-- check: nix-instantiate --eval wrong.nix => unexpected ':' -->

## Exercises

**1.** From `servers.json`, make a list of texts such as `db-01 10.0.0.21`.

> [!tip]- Hint
> From a set to a list: `lib.mapAttrsToList`. In a file, get `lib` with
> `lib = import <nixpkgs/lib>;`.

> [!example]- Solution
> ```nix title="hosts.nix"
> let
>   lib = import <nixpkgs/lib>;
>   servers = builtins.fromJSON (builtins.readFile ./servers.json);
> in
> lib.mapAttrsToList (name: server: "${name} ${server.ip}") servers
> ```
>
> ```console
> $ nix-instantiate --eval --strict hosts.nix
> [ "db-01 10.0.0.21" "web-01 10.0.0.11" ]
> ```

**2.** An imported file can also be a function. Write `greet.nix`, with one blank, and
call it from the command line.

> [!tip]- Hint
> `nix-instantiate --eval -E '…'` works out the expression between the quotes, not a file.

> [!example]- Solution
> ```nix title="greet.nix"
> name: "Hello ${name}"
> ```
>
> ```console
> $ nix-instantiate --eval -E 'import ./greet.nix "bob"'
> "Hello bob"
> ```
> This is what NixOS does with `configuration.nix`: it imports the file, then calls it.

**3.** Give a text to `/etc/motd-web`, without a second file.

> [!tip]- Hint
> `environment.etc."NAME"` has `source`, for a path, and `text`, for a text.

> [!example]- Solution
> ```nix title="/etc/nixos/notice.nix"
> { ... }:
>
> {
>   environment.etc."notice.txt".source = ./notice.txt;
>   environment.etc."motd-web".text = "This is a web server.\n";
> }
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ cat /etc/motd-web
> This is a web server.
> ```
> `\n` is the end of a line, as in the shell command `printf`.

## Questions

1. Which function reads a JSON file, and in how many steps?
2. You delete `/etc/nixos/notice.txt`. Is `/etc/notice.txt` broken?
3. A colleague turns on a service, and the error is on a line written last year. How is it
   possible?

> [!success]- Answers
> 1. Two steps: `builtins.readFile`, then `builtins.fromJSON`.
> 2. No, it is a copy in the store. But the next rebuild fails, because the file is
>    missing.
> 3. Nix is lazy: while the service was off, nobody read this line.

## Recap

| New | Meaning |
| --- | --- |
| `import ./file.nix` | the value of a Nix file |
| `builtins.readFile ./f` | the content of a file, as a text |
| `builtins.fromJSON text` | JSON to Nix values |
| `environment.etc."NAME"` | a file in `/etc`, from `source` (a path) or `text` |
| path in a configuration | Nix copies the file into the store, for everybody to read |
| laziness | Nix works out a value only when something needs it |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 17 of 28. Previous: [[dev/nix/transform-data|From one list to a whole configuration]]. Next: [[dev/nix/reading-errors|Read any Nix error]].
