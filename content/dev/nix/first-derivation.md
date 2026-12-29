---
title: What a package really is
description: Make a derivation with a few shell commands, meet the output folder and the closed room of a build, and read the log of a failure
tags: [nix, course, packages]
type: howto
status: complete
---

# What a package really is

At the end of this lesson, you know what happens between your Nix file and a folder in the
store. All the other packages of this part are made in the same way.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/packages` from
> [[dev/nix/package-a-script]]. To start from a clean machine, open the next box.

> [!example]- Make the flake again
> ```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
>   programs.git.enable = true;
>   nix.settings.experimental-features = [
>     "nix-command"
>     "flakes"
>   ];
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ mkdir ~/packages
> $ cd ~/packages
> $ git init -q -b main
> $ echo result > .gitignore
> ```
>
> ```nix title="flake.nix"
> {
>   description = "My packages";
>
>   inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
>
>   outputs =
>     { nixpkgs, ... }:
>     let
>       systems = [
>         "x86_64-linux"
>         "aarch64-linux"
>       ];
>       forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
>     in
>     {
>       packages = forAll (pkgs: {
>       });
>     };
> }
> ```

## The problem

`writeShellApplication` did everything for you. But when a build fails, you see words such
as `builder` and `.drv`, and folders such as `/build`. To repair a package, you must know
what they are. It is simpler than it looks: a package is a **folder made by a shell
script**, in a closed room.

## 1. The smallest package

```nix title="greeting.nix"
{ runCommand }:

runCommand "greeting" { } ''
  mkdir $out
  echo "Hello" > $out/hello.txt
''
```

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        greeting = pkgs.callPackage ./greeting.nix { };
```

```console
$ git add .
$ nix build .#greeting
…
$ ls result
hello.txt
$ cat result/hello.txt
Hello
$ readlink result
/nix/store/…-greeting
```

`runCommand` takes a name, a set of options (empty here) and a shell script. The script has
one duty: to make `$out`. This variable holds the path in the store that Nix chose for the
package. What you put there is the package. There is no other rule.

## 2. Two steps, two paths

`nix build` does two things. You can see them one at a time:

```console
$ nix eval --raw .#greeting.drvPath
…
/nix/store/…-greeting.drv
$ nix eval --raw .#greeting.outPath
…
/nix/store/…-greeting
```

1. Nix **evaluates** your file. The result is a file `.drv`, a **derivation**: the complete
   recipe. It holds the script, the exact `bash` that runs it, and each package it needs.
2. Nix **builds** the derivation: it runs the script. The result is the output.

Nix knows the path of the output **before** the build, because the hash in it comes from
the recipe. If this path is already in the store, there is nothing to do:

```console
$ nix build .#greeting
```

It is immediate. And if the path is on `cache.nixos.org`, Nix downloads it. This is why you
almost never wait for a build: somebody already built the same recipe.

Change one letter in the script, and the hash changes, so the path changes:

```nix title="greeting.nix"
{ runCommand }:

runCommand "greeting" { } ''
  mkdir $out
  echo "Hello!" > $out/hello.txt
''
```

```console
$ before=$(readlink result)
$ nix build .#greeting
…
$ [ "$before" = "$(readlink result)" ] || echo "another path"
another path
```

## 3. The closed room

Where does the script run? Ask it:

```nix title="room.nix"
{ runCommand }:

runCommand "room" { } ''
  {
    echo "folder: $PWD"
    echo "user: $(id -un)"
    echo "home: $HOME"
    echo "files in /: $(echo /*)"
  } > $out
''
```

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        room = pkgs.callPackage ./room.nix { };
```

```console
$ git add .
$ nix build .#room
…
$ cat result
folder: /build
user: nixbld
home: /homeless-shelter
files in /: /bin /build /dev /etc /nix /proc /tmp
```

(An output can also be one file, as here.)

The build runs in a **sandbox**: a small closed system, made for this build. It has its own
user, an empty folder `/build`, no home, no `/usr`, and only the packages that the recipe
names. It also has no network.

This is what makes a recipe honest. If you forgot to name a tool, it is not there, and the
build fails now, not on the machine of your colleague.

## 4. Use another package

Name a package in the arguments, and use its path in the script:

```nix title="picture.nix"
{ runCommand, cowsay }:

runCommand "picture" { } ''
  ${cowsay}/bin/cowsay "Made by Nix" > $out
''
```

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        picture = pkgs.callPackage ./picture.nix { };
```

```console
$ git add .
$ nix build .#picture
…
$ cat result
…
< Made by Nix >
…
$ nix-store --query --references result
```

`${cowsay}` becomes the path of the package in the store. When Nix sees it, it adds
`cowsay` to the recipe, and makes sure it is there before the build.

The last command prints nothing: the picture has no reference. It needed `cowsay` to be
**made**, and does not need it to be **used**. These are two kinds of needs, and you will
see them in every package:

| | Example | Attribute |
| --- | --- | --- |
| to build | a compiler, a tool that unpacks | `nativeBuildInputs` |
| to run | a library, `perl` for a Perl script | `buildInputs` |

`buildInputs` does **not** put a command in the `PATH` of your program. It works for
libraries, and for the first line of a script. If a script calls `jq`, use
`writeShellApplication`, from [[dev/nix/package-a-script]].

## Break it

Download something during the build:

```nix title="page.nix"
{ runCommand, curl }:

runCommand "page" { nativeBuildInputs = [ curl ]; } ''
  curl -sS http://example.com > $out
''
```

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        page = pkgs.callPackage ./page.nix { };
```

```console
$ git add .
$ nix build .#page
…
error: Cannot build '/nix/store/…-page.drv'.
       Reason: builder failed with exit code 6.
…
       > curl: (6) Could not resolve host: example.com
       For full logs, run:
         nix log /nix/store/…-page.drv
```

Read it as you learned in [[dev/nix/reading-errors]]: the recipe `page` failed, and the
lines with `>` are the output of the script. `curl` finds no network: the room is closed.

It is on purpose. A page on the internet can change tomorrow. Then the same recipe would
give another result, and nobody would know. To download, there are special functions, such as
`fetchurl`. They have the network, and in exchange you give them the **hash** of the result.
You will use them in the next lessons.

## If you see this

| Error | What to do |
| --- | --- |
| `failed to produce output path` | The script ended without making `$out` |
| `Could not resolve host` | A download inside a build. Use `fetchurl`, or another function that wants a hash |
| `command not found` | The recipe does not name this tool. Add it to `nativeBuildInputs` |

<!-- check: nix-build --no-out-link -E '(import <nixpkgs> { }).runCommand "x" { } "echo hi > hello.txt"' => failed to produce output path -->
<!-- check: nix build .#page => Could not resolve host -->
<!-- check: nix-build --no-out-link -E '(import <nixpkgs> { }).runCommand "x" { } "jq --version > $out"' => command not found -->

## Exercises

**1.** Make a package with a folder `bin` and a script `hi` in it. Run it with
`nix run .#hi`.

> [!tip]- Hint
> `nix run` looks for `bin/NAME`, with the name of the package. The script must be
> executable. Its first line cannot be `#!/bin/bash`: take the argument `runtimeShell`, the
> path of `bash` in the store.

> [!example]- Solution
> ```nix title="hi.nix"
> { runCommand, runtimeShell }:
>
> runCommand "hi" { } ''
>   mkdir -p $out/bin
>   echo "#!${runtimeShell}" > $out/bin/hi
>   echo "echo Hi" >> $out/bin/hi
>   chmod +x $out/bin/hi
> ''
> ```
>
> ```nix title="flake.nix (add in packages = forAll (pkgs: {)"
>         hi = pkgs.callPackage ./hi.nix { };
> ```
>
> ```console
> $ git add .
> $ nix run .#hi
> …
> Hi
> ```
> With `#!/bin/bash`, the error is `No such file or directory`, for a file that exists. It is
> the missing interpreter of [[linux/distributions/nixos/workstation-apps]].

**2.** Show the log of the build of `page` again.

> [!example]- Solution
> ```console
> $ nix log .#page
> …
> curl: (6) Could not resolve host: example.com
> ```

**3.** Does a recipe give the same result each time? Ask Nix to build `picture` again, and
to compare.

> [!tip]- Hint
> `nix build` has an option `--rebuild`.

> [!example]- Solution
> ```console
> $ nix build --rebuild .#picture
> …
> ```
> No error: the two results are the same, byte for byte. Try it with a script that writes
> `date` in its output.

## Questions

1. What must every build script make?
2. Why does a build have no network?
3. You build a package, and it is ready in one second. How is it possible?

> [!success]- Answers
> 1. `$out`.
> 2. So that nothing from outside can change the result. What comes from outside needs a
>    hash.
> 3. Its path was already in the store, or in the cache.

## Recap

| New | Meaning |
| --- | --- |
| derivation, `.drv` | the complete recipe of a package |
| `$out` | the path of the output. The script must make it |
| `runCommand NAME { } SCRIPT` | the smallest way to make a package |
| sandbox | the closed room of a build: no network, no home, only what is named |
| `nativeBuildInputs`, `buildInputs` | needed to build, needed to run |
| `nix log` | the output of a build, again |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 30 of 36. Previous: [[dev/nix/package-a-script|Package a script]]. Next: [[dev/nix/package-from-source|Package a program from its source]].
