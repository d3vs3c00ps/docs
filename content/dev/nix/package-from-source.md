---
title: Package a program from its source
description: Use stdenv.mkDerivation and its phases to package cowsay from GitHub, one error at a time
tags: [nix, course, packages]
type: howto
status: complete
---

# Package a program from its source

At the end of this lesson, you can package a program that installs with `make install`, and
you can read most of the recipes of nixpkgs.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/packages` from
> [[dev/nix/package-a-script]]. You know `$out` and the sandbox, from
> [[dev/nix/first-derivation]]. To start from a clean machine, open the next box.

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

The `README` of a program says: download, `make`, `sudo make install`. On a server, this
puts files in `/usr/local`, and no package manager knows them. On NixOS it is worse: the
system does not look in `/usr/local`, and no rebuild removes the files.

You will package `cowsay`, the first program of this course. It is written in Perl, so there
is nothing to compile, and you see only the packaging.

## 1. Get the source

```nix title="cowsay.nix"
{ stdenv, fetchFromGitHub }:

stdenv.mkDerivation (finalAttrs: {
  pname = "cowsay";
  version = "3.8.4";

  src = fetchFromGitHub {
    owner = "cowsay-org";
    repo = "cowsay";
    tag = "v${finalAttrs.version}";
    hash = "";
  };
})
```

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        cowsay = pkgs.callPackage ./cowsay.nix { };
```

| Piece | Meaning |
| --- | --- |
| `stdenv` | the standard environment: a shell, `make`, `tar`, `sed`, a C compiler |
| `mkDerivation` | make a derivation with it |
| `pname`, `version` | the name and the version |
| `src` | the source |
| `finalAttrs` | the final value of all these attributes. Here, it writes the version once only |

An empty hash means "I do not know it yet". Ask Nix, as you did in [[dev/nix/pinning]]:

```console
$ git add .
$ nix build .#cowsay
…
error: hash mismatch in fixed-output derivation '/nix/store/…-source.drv':
         specified: sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
            got:    sha256-m3Rndw0rnTBLhs15KqokzIOWuYl6aoPqEu2MHWpXRCs=
…
```

```nix title="cowsay.nix (change hash =)"
    hash = "sha256-m3Rndw0rnTBLhs15KqokzIOWuYl6aoPqEu2MHWpXRCs=";
```

## 2. Read the phases

Build again. It fails, and this time the log is interesting:

```console
$ nix build .#cowsay
…
       > Running phase: unpackPhase
…
       > Running phase: buildPhase
…
       > Running phase: installPhase
…
       > install: cannot create directory '/usr': Permission denied
…
```

You wrote no script, and Nix did many things. `mkDerivation` has a default script, in
**phases**:

| Phase | What it does if you say nothing |
| --- | --- |
| `unpackPhase` | open the archive, and go into the folder |
| `patchPhase` | apply your `patches` |
| `configurePhase` | run `./configure`, if there is one |
| `buildPhase` | run `make` |
| `checkPhase` | run the tests, if you ask for them |
| `installPhase` | run `make install` |
| `fixupPhase` | clean and repair the result for NixOS |

This is the way of most classic programs, so often you change only a detail. Here,
`make install` wants to write in `/usr/local`. It must write in `$out`.

## 3. Install in `$out`

The `Makefile` of cowsay has a variable `prefix` for this. Most have one. Give it a value:

```nix title="cowsay.nix"
{
  stdenv,
  fetchFromGitHub,
  perl,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "cowsay";
  version = "3.8.4";

  src = fetchFromGitHub {
    owner = "cowsay-org";
    repo = "cowsay";
    tag = "v${finalAttrs.version}";
    hash = "sha256-m3Rndw0rnTBLhs15KqokzIOWuYl6aoPqEu2MHWpXRCs=";
  };

  buildInputs = [ perl ];

  makeFlags = [ "prefix=${placeholder "out"}" ];
})
```

`makeFlags` are the arguments of `make`. `placeholder "out"` is the path of the output, for
the places where `$out` does not work: this list is not a shell script.

`buildInputs = [ perl ]` lets Nix write the path of Perl in the program: see step 4.

```console
$ nix build .#cowsay
…
$ ./result/bin/cowsay "I am a package"
…
< I am a package >
…
$ ls result
bin
etc
share
```

## 4. What `fixupPhase` did

In the source, the first line of the program is `#!/usr/bin/env perl`. Look at the
result:

```console
$ head -n 1 result/bin/cowsay
#!/nix/store/…-perl-5.…/bin/perl
```

The last phase found the script, and wrote the full path of the Perl that you named. So the
program works on a machine without Perl. This is called **patching the shebang**. It works
because `perl` is in `buildInputs`: without it, the line does not change.

## 5. Say what it is

A good package describes itself:

```nix title="cowsay.nix (add after fetchFromGitHub,)"
  lib,
```

```nix title="cowsay.nix (add after makeFlags)"

  meta = {
    description = "Program that draws a cow with a message";
    homepage = "https://cowsay.diamonds";
    license = lib.licenses.gpl3Only;
    mainProgram = "cowsay";
  };
```

```console
$ nix run .#cowsay -- "Hello"
…
< Hello >
…
$ nix eval --raw .#cowsay.meta.description
…
Program that draws a cow with a message
```

`mainProgram` tells `nix run` which command to start. `license` is what NixOS checks when it
refuses a package that is not free. The names of the licenses are in the file
`lib/licenses.nix` of nixpkgs.

## 6. Compare with nixpkgs

Your recipe is almost the one of nixpkgs. Read the real one, on
[GitHub](https://github.com/NixOS/nixpkgs/blob/nixos-26.11/pkgs/by-name/co/cowsay/package.nix),
or on your machine:

```console
$ cat $(nix-instantiate --find-file nixpkgs)/pkgs/by-name/co/cowsay/package.nix
…
stdenv.mkDerivation (finalAttrs: {
  pname = "cowsay";
…
```

You can read most of it now. Ignore `passthru` and `outputs`. The best way to learn packaging is to look for a program like yours in
nixpkgs, and to read its recipe.

## Break it

Write your own `installPhase`, a common need, and forget a detail:

```nix title="cowsay.nix (add after makeFlags)"

  installPhase = ''
    cp bin/cowsay $out/bin/cowsay
  '';
```

```console
$ nix build .#cowsay
…
       > cp: cannot create regular file '/nix/store/…-cowsay-3.8.4/bin/cowsay': No such file or directory
…
```

`$out` does not exist at the beginning: the script must make every folder. `install -D`
makes the folders and copies the file. Also, call the two **hooks**, so that other tools can
still add their work to this phase:

```nix title="cowsay.nix (remove)"
  installPhase = ''
    cp bin/cowsay $out/bin/cowsay
  '';
```

```nix title="cowsay.nix (add after makeFlags)"
  installPhase = ''
    runHook preInstall
    install -D bin/cowsay $out/bin/cowsay
    runHook postInstall
  '';
```

```console
$ nix build .#cowsay
…
$ ls result/bin
cowsay
```

It builds. But the pictures of the cows are no longer installed: you replaced the whole
phase, and `make install` did more than one copy. Before you write a phase, look at what
the default one does. Here, delete `installPhase`, and keep `make install`.

To **add** something, do not replace the phase. Each phase has a hook before and after it:
write `postInstall`, and it runs after `make install`.

## If you see this

| Error | What to do |
| --- | --- |
| `hash mismatch in fixed-output derivation` | New recipe, or new version: copy the hash after `got:`. If you changed nothing, stop: the file changed on the server. Ask why |
| `curses.h: No such file or directory` | A `.h` file belongs to a library. Find its package, and add it to `buildInputs` |
| `No rule to make target 'install'` | The `Makefile` does not install. Write `installPhase` |
| `cannot create directory '/usr'` | The program does not install in `$out`. Look for `prefix` or `DESTDIR` in its `Makefile` |
| `No such file or directory` | In `installPhase`: make the folder first, with `mkdir -p` or `install -D` |

<!-- check: sed 's/hash = "sha256-m3/hash = "sha256-m4/' cowsay.nix > /tmp/c.nix; nix-build --no-out-link -E '(import <nixpkgs> { }).callPackage /tmp/c.nix { }' => hash mismatch in fixed-output derivation -->
<!-- check: sed '/makeFlags/d; /installPhase/,/^  .*;$/d' cowsay.nix > /tmp/c.nix; nix-build --no-out-link -E '(import <nixpkgs> { }).callPackage /tmp/c.nix { }' => cannot create directory '/usr' -->
<!-- check: nix-build --no-out-link -E '(import <nixpkgs> { }).stdenv.mkDerivation { name = "sl"; src = fetchTarball "https://github.com/mtoyoda/sl/archive/refs/tags/5.02.tar.gz"; }' => curses.h: No such file or directory -->
<!-- check: nix-build --no-out-link -E '(import <nixpkgs> { }).stdenv.mkDerivation { name = "sl"; src = fetchTarball "https://github.com/mtoyoda/sl/archive/refs/tags/5.02.tar.gz"; buildInputs = [ (import <nixpkgs> { }).ncurses ]; }' => No rule to make target 'install' -->
<!-- check: sed 's/install -D/cp/' cowsay.nix > /tmp/c.nix; nix-build --no-out-link -E '(import <nixpkgs> { }).callPackage /tmp/c.nix { }' => No such file or directory -->

## Exercises

**1.** Delete the `installPhase` of "Break it", and check that the cows are back.

> [!example]- Solution
> ```nix title="cowsay.nix (remove)"
>   installPhase = ''
>     runHook preInstall
>     install -D bin/cowsay $out/bin/cowsay
>     runHook postInstall
>   '';
> ```
>
> ```console
> $ nix build .#cowsay
> …
> $ ls result/share/cowsay/cows | wc -l
> …
> ```

**2.** Package a program in C, with a library: `sl`, version 5.02, from
`github.com/mtoyoda/sl`. Its `Makefile` has no `install`.

> [!tip]- Hint
> Begin with an empty hash. The error `curses.h: No such file or directory` means that a
> library is missing: a `.h` file belongs to a library. This one is `ncurses`. The tag has no
> `v`. Write your own `installPhase`: the program is the file `sl`.

> [!example]- Solution
> ```nix title="sl.nix"
> {
>   stdenv,
>   fetchFromGitHub,
>   ncurses,
> }:
>
> stdenv.mkDerivation (finalAttrs: {
>   pname = "sl";
>   version = "5.02";
>
>   src = fetchFromGitHub {
>     owner = "mtoyoda";
>     repo = "sl";
>     tag = finalAttrs.version;
>     hash = "sha256-C7moCfzhSHEwMBBQP0yMPaC4O9KFvKtuF/2K/sNpLv8=";
>   };
>
>   buildInputs = [ ncurses ];
>
>   installPhase = ''
>     runHook preInstall
>     install -D sl $out/bin/sl
>     runHook postInstall
>   '';
>
>   meta.mainProgram = "sl";
> })
> ```
>
> ```nix title="flake.nix (add in packages = forAll (pkgs: {)"
>         sl = pkgs.callPackage ./sl.nix { };
> ```
>
> ```console
> $ git add .
> $ nix build .#sl
> …
> $ ls result/bin
> sl
> ```
> `ncurses` is in `buildInputs`, because the program uses it when it runs.

## Questions

1. Which phase runs `make install`?
2. A program wants to write in `/usr/local`. What do you look for?
3. You want to add one file after the installation. Do you write `installPhase`?

> [!success]- Answers
> 1. `installPhase`.
> 2. A variable such as `prefix`, and you give it the path of `$out`.
> 3. No. Write `postInstall`, and keep the default phase.

## Recap

| New | Meaning |
| --- | --- |
| `stdenv.mkDerivation` | a derivation with the standard tools and phases |
| `fetchFromGitHub` | the source of a program, with its hash |
| phase | a step of the build, with a default action |
| `makeFlags` | arguments for `make` |
| `postInstall`, and the other hooks | your lines before or after a phase |
| `meta` | the description, the license, the main command |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 31 of 43. Previous: [[dev/nix/first-derivation|What a package really is]]. Next: [[dev/nix/package-a-go-program|Package a Go program]].
