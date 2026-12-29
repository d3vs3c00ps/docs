---
title: Package a Python program
description: Read pyproject.toml, turn it into a buildPythonApplication recipe, and repair a missing dependency
tags: [nix, course, packages]
type: howto
status: complete
---

# Package a Python program

At the end of this lesson, you can package a Python program, and you never again need a
`pip install` on a server.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/packages` from
> [[dev/nix/package-a-script]]. You know the phases, from
> [[dev/nix/package-from-source]]. To start from a clean machine, open the next box.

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

`sudo pip install` on a server is a known mistake: it mixes its files with the ones of the
system, and two programs can want two versions of the same library. So people make a
"virtual environment" for each program, and then nobody updates it.

With Nix, each program has its own list of libraries, and they are shared when they are the
same. You will package `tldr`, a program that shows short examples for a command.

## 1. Read what the project says

A Python project describes itself in `pyproject.toml`. Look at it before you write
anything:

```console
$ curl -sL https://raw.githubusercontent.com/tldr-pages/tldr-python-client/3.4.4/pyproject.toml
…
[build-system]
requires = ["hatchling"…]
…
dependencies = [
…
]
…
```

Two parts are for you:

| In `pyproject.toml` | Meaning | In Nix |
| --- | --- | --- |
| `[build-system] requires` | the tool that makes the package | `build-system` |
| `dependencies` | the libraries that the program needs | `dependencies` |

The names are the same in the two worlds, and this is not an accident. Leave out the lines
with `sys_platform=='win32'`: they are for Windows.

## 2. The recipe

```nix title="tldr.nix"
{
  lib,
  python3Packages,
  fetchFromGitHub,
}:

python3Packages.buildPythonApplication (finalAttrs: {
  pname = "tldr";
  version = "3.4.4";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "tldr-pages";
    repo = "tldr-python-client";
    tag = finalAttrs.version;
    hash = "sha256-xFRpw6H4xriuwHWAGeWks/vJOzpW3+AEH/QZ0uPYtiI=";
  };

  build-system = [ python3Packages.hatchling ];

  dependencies = [
    python3Packages.shtab
    python3Packages.termcolor
  ];

  meta = {
    description = "Short examples for commands";
    homepage = "https://tldr.sh";
    license = lib.licenses.mit;
    mainProgram = "tldr";
  };
})
```

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        tldr = pkgs.callPackage ./tldr.nix { };
```

| New piece | Meaning |
| --- | --- |
| `python3Packages` | the Python libraries of nixpkgs, a set with thousands of names |
| `buildPythonApplication` | `mkDerivation` with phases for Python |
| `pyproject = true;` | the project has a `pyproject.toml` |

This time the hash is already there. When you write a new recipe, begin with
`lib.fakeHash`, as in the last lesson.

```console
$ git add .
$ nix build .#tldr
…
$ ./result/bin/tldr --version
tldr 3.4.4 …
```

## 3. What is in the package

```console
$ ls result result/bin
result:
bin
lib
…

result/bin:
tldr
$ python3 --version
…python3: command not found
```

There is no Python on your machine, and the program works. The build made a **wrapper**: the
file `bin/tldr` is a small script that sets the paths of Python and of the libraries, then
starts the real program, a hidden file next to it:

```console
$ ls -A result/bin
tldr
.tldr-wrapped
```

You will find wrappers in many packages. They are how Nix gives an environment to one
program only.

## 4. A program and a library are different

| You want | Use |
| --- | --- |
| a command written in Python | `buildPythonApplication` |
| a library for other Python programs | `buildPythonPackage` |
| Python with some libraries, for your scripts | `pkgs.python3.withPackages (libs: [ libs.requests ])` |

The last one is often enough. For a script of your team, you do not need a package:

```nix title="web-check.nix"
{ writers, python3Packages }:

writers.writePython3Bin "web-check" { libraries = [ python3Packages.requests ]; } ''
  import requests

  print("requests", requests.__version__)
''
```

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        web-check = pkgs.callPackage ./web-check.nix { };
```

```console
$ git add .
$ nix run .#web-check
…
requests 2.…
```

It is `writeShellApplication` for Python: it also checks the style of your script during the
build.

## Break it

A new version of a program often needs a new library. Make this situation: remove one line
from `dependencies`:

```nix title="tldr.nix (remove)"
    python3Packages.shtab
```

```console
$ nix build .#tldr
…
error: Cannot build '/nix/store/…-tldr-3.4.4.drv'.
…
       > Checking runtime dependencies for tldr-3.4.4-py3-none-any.whl
       >   - shtab not installed
…
```

The build compares `pyproject.toml` with your list, and says exactly what is missing. This
happens during the build, and not on the server. (It cannot see a library that the project
forgot to declare. Its tests can.) Search for
`python3Packages.shtab` on the website, and add it:

```nix title="tldr.nix (add in dependencies = [)"
    python3Packages.shtab
```

```console
$ nix build .#tldr
…
```

There is another message of this kind: `requests<3 not satisfied by version 3.1`. The library
is there, but the project wants another version. Often the limit is only too careful. Then
`pythonRelaxDeps = [ "requests" ];` in the recipe ignores it. Test the program after that.

## If you see this

| Error | What to do |
| --- | --- |
| `not installed` | A library is missing in `dependencies` |
| `Cannot import 'hatchling.build'` | The build tool is missing: add it to `build-system` |
| `F401` | A message about style, from `writePython3Bin`: an `import` that you do not use. Delete it |
| `attribute 'shtabb' missing` | No library has this name in `python3Packages`. On the website, search for `python3Packages.` and the name |

<!-- check: sed '/Packages.shtab/d' tldr.nix > /tmp/t.nix; nix-build --no-out-link -E '(import <nixpkgs> { }).callPackage /tmp/t.nix { }' => not installed -->
<!-- check: sed '/build-system/d' tldr.nix > /tmp/t.nix; nix-build --no-out-link -E '(import <nixpkgs> { }).callPackage /tmp/t.nix { }' => Cannot import 'hatchling.build' -->
<!-- check: nix-build --no-out-link -E '(import <nixpkgs> { }).writers.writePython3Bin "x" { } "import os\n"' => F401 -->
<!-- check: sed 's/Packages.shtab/Packages.shtabb/' tldr.nix > /tmp/t.nix; nix-build --no-out-link -E '(import <nixpkgs> { }).callPackage /tmp/t.nix { }' => attribute 'shtabb' missing -->

## Exercises

**1.** Which libraries does your package use when it runs? List its references.

> [!example]- Solution
> ```console
> $ nix-store --query --references result
> …
> ```
> You see Python and the libraries. `hatchling` is not there: it was needed only to build.

**2.** Run the tests of the project during the build.

> [!tip]- Hint
> Add `nativeCheckInputs = [ python3Packages.pytestCheckHook ];`. One test needs the
> network. The recipe of nixpkgs shows how to turn it off.

> [!example]- Solution
> ```nix title="tldr.nix (add after build-system)"
>
>   nativeCheckInputs = [ python3Packages.pytestCheckHook ];
>   disabledTests = [ "test_error_message" ];
> ```
>
> ```console
> $ nix build .#tldr
> …
> $ nix log .#tldr | grep passed
> …
> … passed…
> ```

**3.** Make a command `greet` in Python, without any library, with `writePython3Bin`.

> [!example]- Solution
> ```nix title="greet.nix"
> { writers }:
>
> writers.writePython3Bin "greet" { } ''
>   print("Hello from Python")
> ''
> ```
>
> ```nix title="flake.nix (add in packages = forAll (pkgs: {)"
>         greet = pkgs.callPackage ./greet.nix { };
> ```
>
> ```console
> $ git add .
> $ nix run .#greet
> …
> Hello from Python
> ```

## Questions

1. Where do you find the list of the libraries of a Python program?
2. What is a wrapper?
3. You have a script of 20 lines that uses `requests`. Do you need
   `buildPythonApplication`?

> [!success]- Answers
> 1. In `pyproject.toml`, under `dependencies`.
> 2. A small script that prepares the environment, then starts the real program.
> 3. No. `writers.writePython3Bin` is enough.

## Recap

| New | Meaning |
| --- | --- |
| `python3Packages` | the Python libraries of nixpkgs |
| `buildPythonApplication` | package a Python program |
| `build-system`, `dependencies` | the tool to build, the libraries to run |
| wrapper | a script that sets paths, then starts the program |
| `writers.writePython3Bin` | a package from a small Python script |
| `pythonRelaxDeps` | ignore the version limit of a library |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 33 of 36. Previous: [[dev/nix/package-a-go-program|Package a Go program]]. Next: [[dev/nix/package-a-binary|Package a program that is already built]].
