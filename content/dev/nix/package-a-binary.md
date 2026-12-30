---
title: Package a program that is already built
description: Package a downloaded binary with fetchurl, and repair its loader and libraries with autoPatchelfHook
tags: [nix, course, packages]
type: howto
status: complete
---

# Package a program that is already built

At the end of this lesson, you can package a program when you have only the file to
download: a commercial tool, or a version too new for nixpkgs.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/packages` from
> [[dev/nix/package-a-script]]. You know the loader, from
> [[linux/distributions/nixos/workstation-apps]], and `installPhase`, from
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

A company gives you a monitoring agent as an archive with one program inside. There is no
source. On NixOS, the program does not start. With `nix-ld` it does, but it stays a file that
somebody downloaded by hand, on one machine.

As an example, take `dust`, a tool that shows what fills a disk. Its authors publish
programs that are ready to run, for each type of processor.

## 1. One file for each processor

```nix title="dust.nix"
{ stdenv, fetchurl }:

let
  sources = {
    x86_64-linux = {
      name = "x86_64-unknown-linux-gnu";
      hash = "sha256-5yfTwdeJEDihRENlfAlYb6M613dXgWcJEpsLBs0WXAI=";
    };
    aarch64-linux = {
      name = "aarch64-unknown-linux-gnu";
      hash = "sha256-JhtSMtNTE64C4qdIi+RBP92ujlIKH2hmiVp1kAgTC3M=";
    };
  };
  source = sources.${stdenv.hostPlatform.system};
in
stdenv.mkDerivation (finalAttrs: {
  pname = "dust";
  version = "1.2.8";

  src = fetchurl {
    url = "https://github.com/bootandy/dust/releases/download/v${finalAttrs.version}/dust-v${finalAttrs.version}-${source.name}.tar.gz";
    hash = source.hash;
  };

  installPhase = ''
    runHook preInstall
    install -D dust $out/bin/dust
    runHook postInstall
  '';
})
```

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        dust = pkgs.callPackage ./dust.nix { };
```

`stdenv.hostPlatform.system` is the system for which you build, such as `x86_64-linux`. It
chooses the right line in `sources`. The text in `sources.${…}` is a way to take an
attribute when its name is in a value.

There is nothing to compile, so there is only an `installPhase`. `fetchurl` downloads a file,
and `unpackPhase` opens it, because it is an archive.

How did we get the hash of the other processor? `nix store prefetch-file ADDRESS` downloads
any file, and prints its hash.

## 2. Build it, and run it

```console
$ git add .
$ nix build .#dust
…
$ ./result/bin/dust --version
Could not start dynamically linked executable: ./result/bin/dust
…
```

You know this message from [[linux/distributions/nixos/workstation-apps]]. The program looks
for its loader in `/lib` or `/lib64`. For one machine, `nix-ld` was the answer. In a package, you can
repair the program itself.

## 3. Repair it with `autoPatchelfHook`

```nix title="dust.nix (change { stdenv, fetchurl }:)"
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
}:
```

Then add these lines after the line `version`:

```nix title="dust.nix (add after version =)"

  nativeBuildInputs = [ autoPatchelfHook ];

  buildInputs = [ stdenv.cc.cc.lib ];

  meta = {
    description = "Tool that shows what fills a disk";
    homepage = "https://github.com/bootandy/dust";
    license = lib.licenses.asl20;
    mainProgram = "dust";
    platforms = builtins.attrNames sources;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
```

```console
$ nix build .#dust
…
$ ./result/bin/dust --version
Dust 1.2.8
```

A **hook** is a package that adds work to the phases, only because it is in
`nativeBuildInputs`. This one runs in `fixupPhase`. For each program in `$out`, it writes the
path of the right loader, then searches for the libraries in `buildInputs`, and writes
their paths too.

`stdenv.cc.cc.lib` is the package of the basic C and C++ libraries. Almost every downloaded
program needs it.

Two lines of `meta` are important for this kind of package. `platforms` says where it works.
`sourceProvenance` says honestly that somebody else built this file, not Nix.

For a commercial program, write `license = lib.licenses.unfree;`. A flake then refuses it,
until you accept it by name. Replace the line `forAll` once, and add the names to the list
when you need them:

```nix title="flake.nix (change forAll =)"
      accepted = [ "monitoring-agent" ];
      forAll =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f (
            import nixpkgs {
              inherit system;
              config.allowUnfreePredicate = package: builtins.elem (nixpkgs.lib.getName package) accepted;
            }
          )
        );
```

And never write a password or a token in the address of a download: every user of the
machine can read a recipe in the store.

## 4. When the libraries are many

Look at what a program wants, in the file of the archive, before you write the list:

```console
$ mkdir -p /tmp/dust
$ tar -xzf $(nix build --no-link --print-out-paths .#dust.src) -C /tmp/dust --strip-components=1
$ nix shell nixpkgs#patchelf --command patchelf --print-needed /tmp/dust/dust
…
libgcc_s.so.1
…
libc.so.6
…
```

For each `.so` file, find the package. The usual ones:

| File | Package |
| --- | --- |
| `libc.so.6` | nothing to do |
| `libgcc_s.so.1`, `libstdc++.so.6` | `stdenv.cc.cc.lib` |
| `libz.so.1` | `zlib` |
| `libssl.so.3` | `openssl` |

For the others, `nix-locate`, from the package `nix-index`, finds the package that has a
file. Run `nix-index` once before. It is long.

## 5. Is it a good idea?

Building from the source is better: you can read it, repair it, and it works on each
processor. Use a ready program only when:

- there is no source;
- the build is too hard, and you need the program today;
- nixpkgs has an older version, and you cannot wait.

And check who made the file. The hash proves that the file did not **change** since you
wrote the recipe. It does not prove that the file is **good**.

## Break it

Remove the libraries, as if you did not know that the program needs them:

```nix title="dust.nix (remove)"
  buildInputs = [ stdenv.cc.cc.lib ];
```

```console
$ nix build .#dust
…
       >     libgcc_s.so.1 -> not found!
       > auto-patchelf: 1 dependencies could not be satisfied
       > error: auto-patchelf could not satisfy dependency libgcc_s.so.1 wanted by /nix/store/…-dust-1.2.8/bin/dust
…
```

The hook refuses to make this package, because it would not start. It cannot see everything:
some programs open a library later, so always run the result. And if a program works before
the package and not after, try `dontStrip = true;`: `fixupPhase` makes files smaller, and a
few programs do not survive it. The message gives the name of the
file, `libgcc_s.so.1`. The table of step 4 gives the package. Put the line back:

```nix title="dust.nix (add after nativeBuildInputs)"
  buildInputs = [ stdenv.cc.cc.lib ];
```

```console
$ nix build .#dust
…
```

## If you see this

| Error | What to do |
| --- | --- |
| `could not satisfy dependency` | A library is missing in `buildInputs`. Find the package of this file |
| `Could not start dynamically linked executable` | `autoPatchelfHook` is not in `nativeBuildInputs` |
| `is not available on the requested hostPlatform` | The package does not work on this processor. Add it to `sources`, if the authors publish a file for it |

<!-- check: sed '/buildInputs = \[ stdenv/d' dust.nix > /tmp/d.nix; nix-build --no-out-link -E '(import <nixpkgs> { }).callPackage /tmp/d.nix { }' => could not satisfy dependency -->
<!-- check: sed '/nativeBuildInputs/d' dust.nix > /tmp/d.nix; $(nix-build --no-out-link -E '(import <nixpkgs> { }).callPackage /tmp/d.nix { }')/bin/dust --version => Could not start dynamically linked executable -->
<!-- check: nix-instantiate -E '(import <nixpkgs> { system = "riscv64-linux"; }).callPackage ./dust.nix { }' => is not available on the requested hostPlatform -->

## Exercises

**1.** Which version of `dust` does nixpkgs have? Was your work useful?

> [!example]- Solution
> ```console
> $ nix eval --raw nixpkgs#dust.version
> 1.2.…
> ```
> Compare with 1.2.8. When nixpkgs has the same or a newer one, delete your package.

**2.** The archive also has a manual or a license file. Install the license in
`$out/share/doc/dust`.

> [!tip]- Hint
> See the content of the archive with `tar -tzf`, on the path of `.#dust.src`. `install -D`
> has an option `-t` for the folder. With `-m 644`, the file is not executable.

> [!example]- Solution
> ```console
> $ tar -tzf $(nix build --no-link --print-out-paths .#dust.src)
> …
> …/LICENSE
> …
> ```
>
> ```nix title="dust.nix (add after install -D dust)"
>     install -D -m 644 -t $out/share/doc/dust LICENSE
> ```
>
> ```console
> $ nix build .#dust
> …
> $ ls result/share/doc/dust
> LICENSE
> ```

**3.** Before the repair, which loader did the program want? And now?

> [!tip]- Hint
> `patchelf --print-interpreter`, on the file of the archive and on the one of the package.

> [!example]- Solution
> ```console
> $ nix shell nixpkgs#patchelf --command patchelf --print-interpreter /tmp/dust/dust result/bin/dust
> …
> /lib…
> /nix/store/…-glibc-…/lib/ld-linux-…
> ```

## Questions

1. What does `autoPatchelfHook` change in the program?
2. The build says `libz.so.1 -> not found!`. What do you do?
3. The hash is right. Does it mean that the program is safe?

> [!success]- Answers
> 1. The path of the loader, and the paths of the libraries.
> 2. Add `zlib` to the arguments and to `buildInputs`.
> 3. No. It means that it is the same file as on the day of the recipe.

## Recap

| New | Meaning |
| --- | --- |
| `fetchurl` | download a file, and check its hash |
| `stdenv.hostPlatform.system` | the system for which you build |
| `set.${name}` | take the attribute whose name is in a value |
| hook | a package that adds work to the phases |
| `autoPatchelfHook` | repair the loader and the libraries of a ready program |
| `nix store prefetch-file` | the hash of a file on the internet |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 34 of 43. Previous: [[dev/nix/package-a-python-program|Package a Python program]]. Next: [[dev/nix/change-a-package|Change a package of nixpkgs]].
