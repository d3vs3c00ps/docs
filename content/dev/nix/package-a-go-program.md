---
title: Package a Go program
description: Use buildGoModule with its two hashes, set the version, and learn the safe way to update a package
tags: [nix, course, packages]
type: howto
status: complete
---

# Package a Go program

At the end of this lesson, you can package most Go programs in ten lines, and you can
update a package without the trap of the old hash.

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

Many tools for administrators are written in Go: Prometheus, Terraform, Hugo, `duf`. You do
not need to know Go to package them. But there is one difficulty: a Go program uses
libraries, and `go build` downloads them. In a Nix build, there is no network.

`duf` shows the disks, as `df` does, with colors. Package it.

## 1. The recipe

```nix title="duf.nix"
{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

buildGoModule (finalAttrs: {
  pname = "duf";
  version = "0.9.1";

  src = fetchFromGitHub {
    owner = "muesli";
    repo = "duf";
    tag = "v${finalAttrs.version}";
    hash = lib.fakeHash;
  };

  vendorHash = lib.fakeHash;
})
```

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        duf = pkgs.callPackage ./duf.nix { };
```

`buildGoModule` is `mkDerivation` with phases for Go. `lib.fakeHash` is a wrong hash, made
for this use: it is the same as `""`, but easier to see.

There are two hashes, for two downloads:

- `hash`, for the source of `duf`;
- `vendorHash`, for all the libraries that it uses. The file `go.mod` of the project lists
  them.

## 2. Two errors, two hashes

```console
$ git add .
$ nix build .#duf
…
error: hash mismatch in fixed-output derivation '/nix/store/…-source.drv':
         specified: sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
            got:    sha256-d/co7EaDk0m/oYxWFATxQYCdH3Z9r8eTtOOo+M+HD4o=
…
```

`source.drv`: this is the first one. Copy it, and build again:

```nix title="duf.nix (change   hash = lib.fakeHash)"
    hash = "sha256-d/co7EaDk0m/oYxWFATxQYCdH3Z9r8eTtOOo+M+HD4o=";
```

```console
$ nix build .#duf
…
error: hash mismatch in fixed-output derivation '/nix/store/…-duf-0.9.1-go-modules.drv':
         specified: sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
            got:    sha256-Br2jagMynnzH77GNA7NeWbM5qSHbhfW5Bo7X2b6OX28=
…
```

`go-modules.drv`: these are the libraries.

```nix title="duf.nix (change vendorHash)"
  vendorHash = "sha256-Br2jagMynnzH77GNA7NeWbM5qSHbhfW5Bo7X2b6OX28=";
```

```console
$ nix build .#duf
…
$ ./result/bin/duf --version
duf (built from source)
```

The program works. Nix downloaded the source and the libraries, checked them, then built
without the network.

## 3. Give it its version

`built from source` is not a good answer. A Go program does not know its version: the
person who builds it writes it inside, with an option of the compiler. The variable is in
`main.go`: here, `main.Version`. You also find it in the recipe of nixpkgs. Then add:

```nix title="duf.nix (add after vendorHash)"

  ldflags = [
    "-s"
    "-X=main.Version=${finalAttrs.version}"
  ];

  meta = {
    description = "Disk usage tool with colors";
    homepage = "https://github.com/muesli/duf";
    license = lib.licenses.mit;
    mainProgram = "duf";
  };
```

```console
$ nix run .#duf -- --version
…
duf 0.9.1
```

`-X=main.Version=…` writes the version. `-s` removes information that only developers need,
and makes the file smaller.

## 4. What it needs to run

```console
$ nix path-info -Sh .#duf
…
/nix/store/…-duf-0.9.1	…MiB
$ nix-store --query --references result
/nix/store/…-tzdata-…
```

Almost nothing. A Go program puts its libraries inside itself, so the package is one file.
The Go compiler was needed only for the build.

## Break it

Now update your package. To see what can go wrong, go to an older version, 0.9.0. You
change one line, the version. Look at the source before and after:

```console
$ nix build --no-link --print-out-paths .#duf.src
…
/nix/store/0vxvxmjkqvhn7f2w65vggqbzqvlk0iqb-source
```

```nix title="duf.nix (change version =)"
  version = "0.9.0";
```

```console
$ nix build .#duf
…
$ ./result/bin/duf --version
duf 0.9.0
```

It looks perfect, and it is **wrong**. The source is the same as before:

```console
$ nix build --no-link --print-out-paths .#duf.src
…
/nix/store/0vxvxmjkqvhn7f2w65vggqbzqvlk0iqb-source
```

You changed the tag, but not `hash`. Nix already has something with this hash, the source of
0.9.1, so it did not download anything. You have the **program** 0.9.1, that says that it is
0.9.0. It is the trap of [[dev/nix/pinning]] again, and here it is worse: with a security
update, you believe that you have the new version.

The rule: **each time you change a version, break the two hashes too**, with
`lib.fakeHash`, and copy the new ones, as in step 2.

Or let a tool do all of it. `nix-update` finds the newest version, and writes the version
and the hashes. It must find the old hashes in the file, so do not write `lib.fakeHash`
before: it would say that all is well, and leave it there:

```console
$ nix run nixpkgs#nix-update -- --flake duf
…
$ grep -E "version =|ash =" duf.nix
  version = "0.9.…";
    hash = "sha256-…";
  vendorHash = "sha256-…";
$ nix run .#duf -- --version
…
duf 0.9.…
```

## If you see this

| Error | What to do |
| --- | --- |
| `hash mismatch in fixed-output derivation` | Look at the name: `source` is `hash`, `go-modules` is `vendorHash`. New version: copy the value after `got:`. If you changed nothing, stop, and ask why the file changed |
| `The requested URL returned error: 404` | The tag does not exist. Look at the list of releases: is there a `v` before the number? |
| `is not tracked by Git` | `git add` the new file |

<!-- check: sed 's/vendorHash = .*/vendorHash = lib.fakeHash;/' duf.nix > /tmp/d.nix; nix-build --no-out-link -E '(import <nixpkgs> { }).callPackage /tmp/d.nix { }' => hash mismatch in fixed-output derivation -->
<!-- check: sed 's/tag = "v/tag = "w/; s/hash = "sha.*/hash = lib.fakeHash;/' duf.nix > /tmp/d.nix; nix-build --no-out-link -E '(import <nixpkgs> { }).callPackage /tmp/d.nix { }' => The requested URL returned error: 404 -->
<!-- check: echo '{ }' > new.nix; sed -i 's|./duf.nix|./new.nix|' flake.nix; nix build .#duf; sed -i 's|./new.nix|./duf.nix|' flake.nix; rm new.nix => is not tracked by Git -->

## Exercises

**1.** Does the build run the tests of the project? Find them in the log.

> [!tip]- Hint
> `nix log .#duf`, and look for the name of a phase.

> [!example]- Solution
> ```console
> $ nix log .#duf | grep -A 2 checkPhase
> …
> …ok…
> …
> ```
> `buildGoModule` runs them by itself. If a test needs the network, it fails in the
> sandbox, and you must turn it off with `checkFlags`.

**2.** Install the manual page of `duf`. The file `duf.1` is in the source.

> [!tip]- Hint
> Add `installShellFiles` to the arguments and to `nativeBuildInputs`. It gives a command
> `installManPage`, for `postInstall`.

> [!example]- Solution
> ```nix title="duf.nix (add after buildGoModule,)"
>   installShellFiles,
> ```
>
> ```nix title="duf.nix (add after vendorHash)"
>
>   nativeBuildInputs = [ installShellFiles ];
>
>   postInstall = ''
>     installManPage duf.1
>   '';
> ```
>
> ```console
> $ nix build .#duf
> …
> $ ls result/share/man/man1
> duf.1.gz
> ```

**3.** What does your recipe have that the one of nixpkgs does not have? And the opposite?

> [!example]- Solution
> ```console
> $ cat $(nix-instantiate --find-file nixpkgs)/pkgs/by-name/du/duf/package.nix
> …
> ```
> They are almost the same. You can now propose an update to nixpkgs: it is a change of
> three lines. A **new** package has more rules: read `CONTRIBUTING.md` there first.

## Questions

1. Why are there two hashes?
2. You change `version` only, and the build works. What is wrong?
3. Why is the package of a Go program so small?

> [!success]- Answers
> 1. There are two downloads: the source, and the libraries.
> 2. Nix still uses the old source, because the hash did not change.
> 3. The libraries are inside the program. The compiler is not needed to run it.

## Recap

| New | Meaning |
| --- | --- |
| `buildGoModule` | `mkDerivation` for Go |
| `vendorHash` | the hash of all the libraries |
| `lib.fakeHash` | a wrong hash, to learn the right one |
| `ldflags` | options that write the version in the program |
| `nix-update` | change the version and the hashes for you |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 32 of 36. Previous: [[dev/nix/package-from-source|Package a program from its source]]. Next: [[dev/nix/package-a-python-program|Package a Python program]].
