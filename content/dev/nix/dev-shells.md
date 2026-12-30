---
title: A shell for each project
description: Give each project its own tools and versions with a dev shell, and open it automatically with direnv
tags: [nix, course]
type: howto
status: complete
---

# A shell for each project

At the end of this lesson, each of your projects brings its own tools. A new colleague
types one command, and can work.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You can write a flake,
> from [[dev/nix/flakes]].

## The problem

One project needs Python 3.13, another one Python 3.12. A third one needs a tool that you
use once a year. If you install everything on the machine, the versions are in conflict,
and nobody knows which tool is for what. The `README` has a list "install this first", and
it is never complete.

You know `nix-shell -p`, for one tool and five minutes. A **dev shell** is the same idea,
written in a file, with pinned versions.

## 1. Turn on flakes

If you start from a clean machine, turn on Git and flakes again. `direnv` is for step 4:

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  programs.git.enable = true;
  programs.direnv.enable = true;
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
```

```console
$ sudo nixos-rebuild switch
…
```

## 2. Write the shell

```console
$ mkdir -p ~/web
$ cd ~/web
$ git init -q -b main
$ git config user.name "Alice"
$ git config user.email "alice@example.com"
```

```nix title="flake.nix"
{
  description = "The web project";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      devShells = forAll (pkgs: {
        default = pkgs.mkShell {
          packages = [
            pkgs.python313
            pkgs.jq
          ];

          STAGE = "dev";

          shellHook = ''
            echo "Tools of the web project are ready"
          '';
        };
      });
    };
}
```

The first half is the one of your last flake. New here:

| Part | Meaning |
| --- | --- |
| `devShells` | the output for shells. `default` is the one you get without a name |
| `mkShell` | makes a shell with these `packages` |
| `STAGE = "dev";` | any other attribute becomes a variable of the shell |
| `shellHook` | commands that run when the shell opens |

## 3. Open it

`nix develop` opens the shell. You stay in `bash`, with more programs. Type `exit` to leave.
With `--command`, it runs one command and comes back:

```console
$ git add .
$ nix develop --command python3 --version
…
Tools of the web project are ready
Python 3.13.…
$ nix develop --command sh -c 'echo $STAGE'
…
dev
```

Outside, nothing changed:

```console
$ python3 --version
…python3: command not found
```

When `flake.nix` and `flake.lock` are in a commit, your colleague clones the repository, runs
`nix develop`, and has the same Python as you, to the last digit.

## 4. Open it without thinking

You will forget `nix develop`. `direnv` opens the shell when you enter the folder, and
closes it when you leave. It reads a file `.envrc`:

```console
$ echo "use flake" > .envrc
$ direnv allow
$ direnv exec . python3 --version
…
Python 3.13.…
```

`direnv allow` is needed once for each folder, and again when `.envrc` changes. This is for
your safety: without it, a project that you download could run commands when you enter its
folder. So before you allow a project of somebody else, read its `.envrc` **and** its
`flake.nix`: `shellHook` can run anything. And direnv does not ask again when `flake.nix`
changes. Allow only projects that you trust.

In a new session, `cd ~/web` is now enough. direnv then prints a long line, `export +AR
+AS …`: the variables of the shell. `direnv exec .` does the same for one command, as here.

direnv keeps a cache in the folder `.direnv`. Commit `.envrc`, but not the cache:

```console
$ echo .direnv > .gitignore
$ git add .
$ git commit -q -m "A shell for the project"
```

> [!note] Your editor
> VS Code and most editors have an extension for direnv. Then the editor uses the Python of
> the project too.

## 5. What goes where?

| Tool | Place |
| --- | --- |
| you use it on every machine, such as `vim` | the configuration of the machine |
| only this project needs it | the dev shell of the project |
| you need it once | `nix run nixpkgs#NAME`, or `nix-shell -p NAME` |

## Break it

Go to another folder, and open the shell:

```console
$ cd ~
$ nix develop
…
error: could not find a flake.nix file
$ cd ~/web
```

`nix develop` looks in this folder, then in each folder above it, as `git` does. From
another place, give the path: `nix develop ~/web`.

Now remove the word `default`:

```nix title="flake.nix (change default = pkgs.mkShell {)"
        web = pkgs.mkShell {
```

```console
$ nix develop --command jq --version
…
error: flake 'git+file:///home/alice/web' does not provide attribute 'devShells.….default', …
…
```

Read the first name in the error: `devShells`, your system, `default`. This is the place
where Nix looked. A flake can have several shells, with a name for each. You then give the
name:

```console
$ nix develop .#web --command jq --version
…
jq-1.…
```

```nix title="flake.nix (change web = pkgs.mkShell {)"
        default = pkgs.mkShell {
```

## If you see this

| Error | What to do |
| --- | --- |
| `could not find a flake.nix file` | You are in another folder |
| `does not provide attribute` | No shell has this name. Without a name, Nix wants `default` |
| `Dependency is not of a valid type` | In a list, a call needs parentheses: `(pkgs.python313.withPackages …)` |
| `is blocked` | Read `.envrc` and `flake.nix`, then run `direnv allow` |

<!-- check: cd / && nix develop; cd ~/web => could not find a flake.nix file -->
<!-- check: nix develop .#prod => does not provide attribute -->
<!-- check: nix-instantiate -E 'with import <nixpkgs> { }; mkShell { packages = [ python313.withPackages (libs: [ libs.requests ]) ]; }' => Dependency is not of a valid type -->
<!-- check: echo >> .envrc; direnv exec . true; direnv allow => is blocked -->

## Exercises

**1.** Add a second shell `test`, with `curl` only. The first one must not change.

> [!example]- Solution
> ```nix title="flake.nix (add in devShells = forAll (pkgs: {)"
>         test = pkgs.mkShell { packages = [ pkgs.curl ]; };
> ```
>
> ```console
> $ nix develop .#test --command curl --version
> …
> curl 8.…
> …
> $ nix develop --command python3 --version
> …
> Python 3.13.…
> ```

**2.** Give the project Python 3.12 in place of 3.13. How many things do you change?

> [!example]- Solution
> ```nix title="flake.nix (change pkgs.python313)"
>             pkgs.python312
> ```
>
> ```console
> $ nix develop --command python3 --version
> …
> Python 3.12.…
> ```
> One word. The two versions are in the store, and they never meet.

**3.** A Python program needs the library `requests`. Put it in the shell.

> [!tip]- Hint
> Python with libraries is one package: `pkgs.python313.withPackages`. It takes a function
> that receives all the libraries, and gives a list.

> [!example]- Solution
> ```nix title="flake.nix (change pkgs.python312)"
>             (pkgs.python313.withPackages (libs: [ libs.requests ]))
> ```
>
> ```console
> $ nix develop --command python3 -c "import requests; print(requests.__version__)"
> …
> 2.…
> ```

## Questions

1. Where are the exact versions of the tools written?
2. What does your colleague install before they can work on the project?
3. Why does direnv ask you to allow each folder?

> [!success]- Answers
> 1. In `flake.lock`.
> 2. Nix, with flakes turned on, and Git. The rest comes from the dev shell.
> 3. Because `.envrc` and `flake.nix` can run any command. You must read them first.

## Recap

| New | Meaning |
| --- | --- |
| dev shell | the tools of a project, written in its flake |
| `devShells.SYSTEM.default` | the shell that `nix develop` opens |
| `pkgs.mkShell { packages = [ … ]; }` | make a shell |
| `shellHook` | commands at the opening |
| `.envrc` with `use flake` | direnv opens the shell when you enter the folder |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 26 of 43. Previous: [[linux/distributions/nixos/upgrades-and-data|Upgrades and data]]. Next: [[linux/distributions/nixos/home-manager|Your home folder too]].
