---
title: Best practices for Nix files
description: Twenty rules for Nix code that you can still read and trust in two years - what to avoid, what to write in its place, and which tool finds the mistake
tags: [nix, best-practices, nixfmt, statix, deadnix]
type: reference
status: complete
---

# Best practices for Nix files

Nix accepts many ways to write the same thing. Some of them hide mistakes. This page
gives twenty rules. Each one shows what to avoid, what to prefer, and why.

Read rules 1 to 14 after part 3 of [[dev/nix/index|the course]], then do the exercise.
Rules 15 to 20 use words of parts 4 and 5: keep them for later. After that, the
[[#Checklist]] is enough.

> [!info] Try the examples
> Every example with a file name runs on the practice machine, in the folder below. None of
> them changes the machine. The ones without a file name are pieces, to read only.

```console
$ mkdir -p ~/style
$ cd ~/style
```

## The language

### 1. Let a tool do the formatting

`nixfmt` is the official format, and nixpkgs uses it. You never discuss spaces again, and
`git diff` shows only real changes.

```nix title="ugly.nix"
{pkgs,...}:{environment.systemPackages=[pkgs.git pkgs.jq];}
```

```console
$ nix-shell -p nixfmt --run "nixfmt ugly.nix"
…
$ cat ugly.nix
{ pkgs, ... }: {
  environment.systemPackages = [
    pkgs.git
    pkgs.jq
  ];
}
```

### 2. Remember that `//` replaces

`a // b` joins two sets, but only at the first level. A set inside is replaced whole:

```nix title="join.nix"
let
  lib = import <nixpkgs/lib>;
  defaults = {
    log = {
      level = "info";
      file = "/var/log/app";
    };
  };
  mine = {
    log = {
      level = "debug";
    };
  };
in
{
  avoid = defaults // mine;
  prefer = lib.recursiveUpdate defaults mine;
}
```

```console
$ nix-instantiate --eval --strict join.nix
{ avoid = { log = { level = "debug"; }; }; prefer = { log = { file = "/var/log/app"; level = "debug"; }; }; }
```

Under `avoid`, the log file is lost. `recursiveUpdate` goes inside the sets. It still replaces
lists. Inside a NixOS module you need neither: the module system merges for you.

### 3. Prefer `let` to `rec`

`rec { … }` ("recursive") is a set whose attributes can use each other, here `url` with
`port`. When somebody replaces one attribute later, with `//`, the others keep the old value:

```nix title="rec.nix"
let
  web = rec {
    port = 8080;
    url = "http://localhost:${toString port}";
  };
in
(web // { port = 9090; }).url
```

```console
$ nix-instantiate --eval rec.nix
"http://localhost:8080"
```

The port is 9090 and the address says 8080. Avoid `rec`. Write a function: a new port then
gives a new address.

```nix title="function.nix"
let
  web =
    { port }:
    {
      inherit port;
      url = "http://localhost:${toString port}";
    };
in
(web { port = 9090; }).url
```

```console
$ nix-instantiate --eval function.nix
"http://localhost:9090"
```

When nobody needs to replace the value, a `let` above the set is enough.

### 4. Keep `with` for a short list of packages

`with pkgs;` at the top of a file adds almost 29,000 names (thousands more
are inside sets such as `pkgs.python3Packages`). You no longer
see where a name comes from, and Nix helps less when you mistype one. Avoid:

```nix title="with.nix"
with import <nixpkgs> { };
gitt.name
```

```console
$ nix-instantiate --eval with.nix
error: undefined variable 'gitt'
…
```

Prefer the full name. Nix then knows where to look, and proposes something:

```nix title="full-name.nix"
let
  pkgs = import <nixpkgs> { };
in
pkgs.gitt.name
```

```console
$ nix-instantiate --eval full-name.nix
error: attribute 'gitt' missing
…
       Did you mean one of gist, git, …?
```

A name from `let` also wins over `with`, without a message. `with pkgs; [ git jq ]`, around
one list, is common and fine. In place of `with lib;`, write `lib.mkIf`. When a name
comes back often, take it out of `lib` once, in a `let`: `inherit (lib) mkIf mkOption;` is
short for `mkIf = lib.mkIf; mkOption = lib.mkOption;`.

### 5. Put quotes around every URL

Nix accepts a URL without quotes: letters, a `:`, then more letters. So it takes `x:y` for a
URL, when you wanted a function:

```console
$ nix-instantiate --eval --expr 'x:y'
"x:y"
```

Write `"https://example.org"`, and a space after the `:` of a function. `statix` finds the
URLs without quotes.

### 6. Know when a path is copied

A path without quotes is a file next to your code. When it ends up in a text, a package or a
configuration file, Nix copies it into the store, where every user of the machine can read it.
`${ }` is one way. `src = ./.` and `source = ./file` are others:

```console
$ echo hello > note.txt
$ nix-instantiate --eval --expr 'toString ./note.txt'
"/home/alice/style/note.txt"
$ nix-instantiate --eval --expr '"${./note.txt}"'
"/nix/store/…-note.txt"
```

- A file that belongs to your configuration: `./note.txt`, without quotes.
- Never write the path of a secret without quotes.
- A file that lives on the machine, such as a password or data: `"/var/lib/app/key"`, with
  quotes. Nix writes the name, and does not read or copy the file.
- `imports = [ /etc/nixos/configuration.nix ];` has no quotes, and that is right: Nix must
  read a file that you import.

### 7. Name the arguments

Avoid a function that takes one unknown thing:

```nix
args: args.pkgs.writeText "port" (toString args.port)
```

Prefer the list of what you need. A reader sees it, and a caller who forgets `port` gets
`called without required argument 'port'`:

```nix
{ pkgs, port }: pkgs.writeText "port" (toString port)
```

Remove the names that you do not use. `deadnix` finds them. If the list has no `...`, remove
the name from every call too. Otherwise you get `called with unexpected argument`.

### 8. One subject in each file

`web.nix` has nginx, its firewall ports and its certificates. `backup.nix` has the backups.
To remove a duty from a machine, you remove one line from `imports`. Avoid a file for all
the ports and another for all the users: one change then touches every file. See
[[linux/distributions/nixos/split-configuration]].

## Modules

These examples ask one value of a whole NixOS configuration, without building it:

```console
$ ask() { nix-instantiate --eval --strict '<nixpkgs/nixos>' --arg configuration "./$1" -A "config.$2"; }
```

### 9. Give every option a type

Without a type, a wrong value goes through, and the service fails later. Avoid:

```nix title="no-type.nix"
{ lib, ... }:
{
  options.report.port = lib.mkOption { default = 80; };
  config.report.port = "80a";
}
```

```console
$ ask no-type.nix report.port
"80a"
```

Prefer the most precise type that fits, and a description:

```nix title="type.nix"
{ lib, ... }:
{
  options.report.port = lib.mkOption {
    type = lib.types.port;
    default = 80;
    description = "The port of the report page.";
  };
  config.report.port = "80a";
}
```

```console
$ ask type.nix report.port
error:
…
       error: A definition for option `report.port' is not of type `16 bit unsigned integer; between 0 and 65535 (both inclusive)'. Definition values:
       - In `/home/alice/style/type.nix': "80a"
```

### 10. Use `lib.mkIf`, not `if`, around settings

`config` is the result of all your files together. Here, Nix needs the result to know which
settings are in this file, and needs this file to make the result. It turns in a circle:

```nix title="if.nix"
{ config, ... }:
{
  config =
    if config.services.nginx.enable then { networking.firewall.allowedTCPPorts = [ 80 ]; } else { };
}
```

```console
$ ask if.nix networking.firewall.allowedTCPPorts
error:
…
       error: infinite recursion encountered
…
```

With `mkIf`, the settings are always in the file, each with its condition. Nix reads them
all first, and looks at the condition later:

```nix title="mkif.nix"
{ config, lib, ... }:
{
  config = lib.mkIf config.services.nginx.enable {
    networking.firewall.allowedTCPPorts = [ 80 ];
  };
}
```

```console
$ ask mkif.nix networking.firewall.allowedTCPPorts
[ ]
```

`if` is right for one value, such as `level = if cfg.debug then "debug" else "info";`.

### 11. `mkDefault` in what you share, `mkForce` last

A shared module gives a value that most machines keep. With `mkForce`, no machine can
change it in the normal way, and its own line is ignored without a message:

```nix title="force.nix"
{ lib, ... }:
{
  imports = [ { time.timeZone = lib.mkForce "UTC"; } ];
  time.timeZone = "Europe/Paris";
}
```

```console
$ ask force.nix time.timeZone
"UTC"
```

With `mkDefault`, the machine decides:

```nix title="default.nix"
{ lib, ... }:
{
  imports = [ { time.timeZone = lib.mkDefault "UTC"; } ];
  time.timeZone = "Europe/Paris";
}
```

```console
$ ask default.nix time.timeZone
"Europe/Paris"
```

Use `mkDefault` for one value, never for a list such as `allowedTCPPorts`. NixOS joins lists,
so write yours normally. With `mkDefault`, the whole list disappears, without a message, when
another file gives a normal one:

```nix title="weak-list.nix"
{ lib, ... }:
{
  services.openssh.enable = true;
  networking.firewall.allowedTCPPorts = lib.mkDefault [ 80 ];
}
```

```console
$ ask weak-list.nix networking.firewall.allowedTCPPorts
[ 22 ]
```

Keep `mkForce` for a value that comes from a module you cannot change, such as one of NixOS,
when a plain value gives a conflict. Write why in a comment.

### 12. Prefer `settings` to raw text

The module system sees `extraConfig` as one block of text. Some modules, such as the one of
SSH, test the final file during the build. Many do not. With `settings`, NixOS checks the type
of each setting it knows, and another file can change one of them. Avoid:

```nix
{ services.openssh.extraConfig = "PermitRootLogin nope"; }
```

Prefer:

```nix title="settings.nix"
{
  services.openssh.enable = true;
  services.openssh.settings.PermitRootLogin = "nope";
}
```

```console
$ ask settings.nix services.openssh.settings.PermitRootLogin
error:
…
       error: A definition for option `services.openssh.settings.PermitRootLogin' is not of type …
       - In `/home/alice/style/settings.nix': "nope"
```

The mistake appears before anything is built. A mistyped **name** can still pass:
`settings.PermitRotLogin` is only a setting that the module does not know. See
[[linux/distributions/nixos/module-settings]].

### 13. Write your rules as assertions

A comment such as "do not use without a password" stops nobody. An assertion stops the
rebuild, with your message:

```nix
{ config, ... }:
let
  cfg = config.report;
in
{
  assertions = [
    {
      assertion = cfg.public -> cfg.passwordFile != null;
      message = "report: a public page needs report.passwordFile.";
    }
  ];
}
```

`a -> b` means: if `a` is true, `b` must be true. See
[[linux/distributions/nixos/write-a-module]].

## Security

### 14. No secret in a Nix file

A password in a `.nix` file goes to two places: Git, and the store that every user can
read. Both keep old versions, so a password that was there once is no longer a secret: change
it. Encrypting the disk does not change that. Give the service the path of a file that is
not in the store:

```nix
{ services.report.passwordFile = "/run/secrets/report"; }
```

[[linux/distributions/nixos/first-secret]] shows how to keep that file encrypted in Git.

## The tools, in one script

| Tool | What it does |
| --- | --- |
| `nixfmt` | formats the file |
| `statix` | finds code that can be shorter or clearer |
| `deadnix` | finds names that nothing uses |
| `nixd` | shows errors and completes names in your editor |

Put the first three in a script. It changes nothing, and fails when a file needs work:

```bash title="check.sh"
#!/usr/bin/env bash
# Check the Nix files of this folder.
set -euo pipefail
git ls-files -z '*.nix' | xargs -0 nixfmt --check
git ls-files -z '*.nix' | xargs -0 deadnix --fail
statix check .
```

`statix` has one rule that is only a matter of taste: it wants
`services = { a = …; b = …; };` in place of three lines that begin with `services.`. This
file turns it off:

```toml title="statix.toml"
disabled = [ "repeated_keys" ]
```

The script needs the three tools. For daily work, install them: add `pkgs.nixfmt`,
`pkgs.statix` and `pkgs.deadnix` to `environment.systemPackages`. Below, `nix-shell` brings
them for one command.

Git can run the script before each commit. Try it in a new repository:

```console
$ mkdir ~/clean
$ mv check.sh statix.toml ~/clean
$ cd ~/clean
$ git init -q
$ git config user.name Alice
$ git config user.email alice@example.org
$ cp check.sh .git/hooks/pre-commit
$ chmod +x .git/hooks/pre-commit
```

```nix title="zone.nix"
{ config, lib, ... }:
{
  time.timeZone = lib.mkDefault "UTC";
}
```

```console
$ git add .
$ nix-shell -p nixfmt statix deadnix --run "git commit -m 'Set the time zone'"
…
Warning: Unused declarations were found.
…
$ git log
fatal: your current branch '…' does not have any commits yet
```

`config` is not used, so Git made no commit. Repair the file, and commit again:

```nix title="zone.nix"
{ lib, ... }:
{
  time.timeZone = lib.mkDefault "UTC";
}
```

```console
$ git add .
$ nix-shell -p nixfmt statix deadnix --run "git commit -q -m 'Set the time zone'"
…
$ git log --format=%s
Set the time zone
```

The hook reads the files on the disk, and Git commits what you added. So run `git add` after
each repair.

> [!warning] Without the tools, the hook refuses every commit
> Outside `nix-shell`, `git commit` stops with `nixfmt: No such file or directory`, until the
> tools are installed.

Your real `/etc/nixos` will not pass the first time. Run `nixfmt`, `statix fix` and
`deadnix --edit` on your files once, and look at `git diff`. Leave
`hardware-configuration.nix` out: a tool writes it. In the script, write
`git ls-files -z '*.nix' ':!hardware-configuration.nix'`.

A hook is only on your computer. The same checks belong in the `checks` of your flake: see
[[linux/distributions/nixos/ci-and-rollout]].

> [!tip] In Visual Studio Code
> Install the extension **Nix IDE** (`jnoortheen.nix-ide`), and `nixd` and `nixfmt` on the
> computer. Then add to the settings:
>
> <!-- not tested: needs Visual Studio Code -->
> ```json
> {
>   "nix.enableLanguageServer": true,
>   "nix.serverPath": "nixd",
>   "nix.serverSettings": { "nixd": { "formatting": { "command": ["nixfmt"] } } }
> }
> ```

## Exercise: clean this file

This file works. It breaks at least six rules of this page. Two of the repairs also change
the machine a little: they come in step 2.

```nix title="~/style/messy.nix"
{ config, lib, pkgs, ... }:
with lib;
let
  port = 8080;
  oldPort = 80;
in {
  imports = [ /etc/nixos/configuration.nix ];
  environment.systemPackages = with pkgs; [ (jq) tree ] ++ [];
  environment.etc."report/home".text = https://example.org/report;
  networking.firewall.allowedTCPPorts = mkForce [ 22 port ];
  services.openssh.extraConfig = "MaxAuthTries 3";
}
```

A clean-up must not change the machine. Nix can prove it: the same configuration has the
same recipe, so the same path. Ask for it before you begin:

```console
$ cd ~/style
$ system() { nix-instantiate '<nixpkgs/nixos>' -A system --arg configuration ./messy.nix; }
$ system > before
…
```

Nix also prints a warning about `--add-root`: ignore it.

**1.** Clean the file without changing the machine. Leave the lines with `mkForce` and
`extraConfig` for step 2. Use the three tools first, then your eyes. Compare with
`system | diff before - && echo same`. When you see an error, read it as usual.

> [!tip]- Hint
> `statix fix FILE`, `deadnix --edit FILE` and `nixfmt FILE` do the repairs. No tool removes
> `with lib;`.

> [!example]- Solution
> ```console
> $ nix-shell -p statix deadnix nixfmt --run "statix fix messy.nix; deadnix --edit messy.nix; nixfmt messy.nix"
> …
> $ system 2>/dev/null | diff before - && echo same
> same
> ```
>
> Then remove `with lib;` by hand, and write `lib.mkForce`:
>
> ```nix title="messy.nix"
> { lib, pkgs, ... }:
> let
>   port = 8080;
> in
> {
>   imports = [ /etc/nixos/configuration.nix ];
>   environment.systemPackages = with pkgs; [
>     jq
>     tree
>   ];
>   environment.etc."report/home".text = "https://example.org/report";
>   networking.firewall.allowedTCPPorts = lib.mkForce [
>     22
>     port
>   ];
>   services.openssh.extraConfig = "MaxAuthTries 3";
> }
> ```
>
> ```console
> $ system 2>/dev/null | diff before - && echo same
> same
> ```

**2.** Two lines still break rules 11 and 12. Repair them. This time the path changes,
because NixOS writes the SSH setting on another line of its file. So look at the two values
yourself.

> [!tip]- Hint
> The SSH service opens port 22 itself. For the other line, use
> `services.openssh.settings`.

> [!example]- Solution
> ```nix title="messy.nix (change MaxAuthTries)"
>   services.openssh.settings.MaxAuthTries = 3;
> ```
>
> ```nix title="messy.nix (change mkForce)"
>   networking.firewall.allowedTCPPorts = [
> ```
>
> ```nix title="messy.nix (remove)"
>     22
> ```
>
> ```console
> $ ask() { nix-instantiate --eval --strict '<nixpkgs/nixos>' --arg configuration "./$1" -A "config.$2"; }
> $ ask messy.nix networking.firewall.allowedTCPPorts
> [ 22 8080 ]
> $ ask messy.nix services.openssh.settings.MaxAuthTries
> 3
> ```
>
> `lib` is now unused: remove it from the first line. `deadnix` tells you.

## After parts 4 and 5

These rules are about versions and packages. Come back to them when you have made a few.

### 15. Pin nixpkgs

`<nixpkgs>` is whatever this machine has today. Your colleague has another one. In a file
that you share, use a version written in Git: `flake.lock`, or `npins`. The examples of this
page use `<nixpkgs>` because they are short tests. See [[dev/nix/pinning]] and
[[dev/nix/flakes]].

For the same reason, avoid `builtins.getEnv` and `builtins.currentTime`: the same file then
gives different results.

### 16. Take only the files you need

`src = ./.;` copies the whole folder into the store, with your `.env` and its passwords. In
a flake, it copies the files that Git knows. Each change to a `README` also builds the
package again.

```console
$ mkdir app
$ echo 'echo hello' > app/run.sh
$ echo 'PASSWORD=1234' > app/.env
```

```nix title="sources.nix"
let
  pkgs = import <nixpkgs> { };
  list = src: pkgs.runCommand "files" { inherit src; } "ls -A $src > $out";
in
{
  avoid = list ./app;
  prefer = list (
    pkgs.lib.fileset.toSource {
      root = ./app;
      fileset = ./app/run.sh;
    }
  );
}
```

```console
$ cat $(nix-build --no-out-link sources.nix -A avoid 2>/dev/null)
.env
run.sh
$ cat $(nix-build --no-out-link sources.nix -A prefer 2>/dev/null)
run.sh
```

For several files, use `lib.fileset.unions [ ./app/run.sh ./app/lib ]`.

### 17. One package in each file, called with `callPackage`

Avoid a package that imports nixpkgs itself: it can use another version than your machine,
and nobody can change its parts. Prefer a function that names what it needs:

```nix title="hello-file.nix"
{ writeText }:
writeText "hello" "hello"
```

```nix title="packages.nix"
let
  pkgs = import <nixpkgs> { };
in
pkgs.callPackage ./hello-file.nix { }
```

```console
$ cat $(nix-build --no-out-link packages.nix 2>/dev/null)
hello
```

### 18. Use `finalAttrs` in `mkDerivation`

This is rule 3 again. Many packages begin with `mkDerivation rec {`. When somebody changes
the version, the rest keeps the old one:

```nix title="versions.nix"
let
  pkgs = import <nixpkgs> { };
  avoid = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "notes";
    version = "1.0";
    dontUnpack = true;
    installPhase = "echo ${version} > $out";
  };
  prefer = pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "notes";
    version = "1.0";
    dontUnpack = true;
    installPhase = "echo ${finalAttrs.version} > $out";
  });
in
{
  avoid = avoid.overrideAttrs { version = "2.0"; };
  prefer = prefer.overrideAttrs { version = "2.0"; };
}
```

```console
$ cat $(nix-build --no-out-link versions.nix -A avoid 2>/dev/null)
1.0
$ cat $(nix-build --no-out-link versions.nix -A prefer 2>/dev/null)
2.0
```

`overrideAttrs` changes attributes of a package that somebody else wrote. `finalAttrs` is the
set as it is after those changes, so `finalAttrs.version` is the new version.

### 19. Give a hash to every download

`fetchTarball "https://…"` without a hash takes what the server has today. Always write the
hash, and choose a fixed version in the address, never `main` or `latest`. When you change
the version, change the hash too: Nix may otherwise use the old file, which it already has.
See [[dev/nix/package-from-source]].

### 20. Do not build while you evaluate

Here Nix must build a package to know the name of another one:

```nix title="build-to-read.nix"
let
  pkgs = import <nixpkgs> { };
  name = builtins.readFile (pkgs.runCommand "name" { } "printf report > $out");
in
pkgs.writeText name "hello"
```

It works, but the evaluation stops and waits for each build, and `nix flake check` for
another system can fail. This is called **import from derivation**. nixpkgs forbids it. Nix can
refuse it for you:

```console
$ nix-build --no-out-link --option allow-import-from-derivation false build-to-read.nix
error:
…
       error: cannot build '/nix/store/…-name.drv^out' during evaluation because the option 'allow-import-from-derivation' is disabled
```

Prefer a file in your repository (`builtins.readFile ./name.txt`), or do the work in the
build script.

## Checklist

Before each commit (the last three lines are for packages and flakes):

- [ ] The files are formatted, and `statix` and `deadnix` say nothing.
- [ ] No `rec`, no `with` around more than one list.
- [ ] URLs have quotes. A path to a secret has quotes too.
- [ ] No password, key or token in any `.nix` file.
- [ ] Each option has a type and a description.
- [ ] `mkIf` around settings, `mkDefault` for single values in shared modules, a comment on each `mkForce`.
- [ ] `settings` where the module has it.
- [ ] After a clean-up that should change nothing, the path of the system is the same.
- [ ] nixpkgs is pinned, and every download has a hash.
- [ ] `src` takes only the files that the package needs.
- [ ] Nothing is built during the evaluation.

## To go further

- [nix.dev: best practices](https://nix.dev/guides/best-practices)
- [The nixfmt repository](https://github.com/NixOS/nixfmt)
- [The nixpkgs manual on `lib.fileset`](https://nixos.org/manual/nixpkgs/stable/#sec-functions-library-fileset)

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].
