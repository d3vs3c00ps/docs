---
title: Change a package of nixpkgs
description: Turn on an option with override, change a recipe with overrideAttrs, and use the result on the whole machine with an overlay
tags: [nix, course, packages]
type: howto
status: complete
---

# Change a package of nixpkgs

At the end of this lesson, you can change a detail of any package, without copying its
recipe.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/packages` from
> [[dev/nix/package-a-script]]. You know `mkDerivation`, from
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

The package exists, but it is not exactly what you need. An option is off. There is a bug,
and the repair exists but it is not in a release yet. You want one line different.

On Debian, you would take the source package, change it, build it, and do it again at each
update. With Nix, you write only the difference.

## 1. An option of the recipe: `override`

A recipe is a function. Look at the arguments of `nnn`, a file manager for the terminal:

```console
$ sed -n '/^{/,/^}:/p' $(nix-instantiate --find-file nixpkgs)/pkgs/by-name/nn/nnn/package.nix
{
…
  withPcre ? false,
…
}:
```

The arguments with `?` are options of the package. `callPackage` gave the default values.
`override` calls the function again, with other values:

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        nnn = pkgs.nnn.override { withPcre = true; };
```

```console
$ git add .
$ nix build .#nnn
…
$ ./result/bin/nnn -V
5.3
$ nix-store --query --references result | grep pcre2
/nix/store/…-pcre2-…
```

The package now uses the library `pcre2`. You can also replace a dependency in this way, for
example `{ openssl = pkgs.libressl; }`.

Did you see that Nix **built** it? Your recipe is different, so the hash is different, and
`cache.nixos.org` does not have it. For `nnn`, it takes ten seconds. For a web browser, it
takes hours. This is the price of each change.

## 2. The recipe itself: `overrideAttrs`

When there is no option, change the attributes of `mkDerivation`. (If your flake already has
a line `cowsay`, from [[dev/nix/package-from-source]], delete it first.)

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        cowsay = pkgs.cowsay.overrideAttrs (old: {
          pname = "cowsay-sleepy";
          postPatch = ''
            substituteInPlace share/cowsay/cows/default.cow \
              --replace-fail "(\$eyes)" "(--)"
          '';
        });
```

```console
$ nix build .#cowsay
…
$ ./result/bin/cowsay "So tired"
…
         \  (--)\_______
…
```

`overrideAttrs` takes a function. Its argument, `old`, holds the attributes of the package
before your change. You return only what is different.

`postPatch` runs after `patchPhase`. `substituteInPlace` replaces a text in a file, and
`--replace-fail` stops the build if the text is not there. Always use it: at the next
update, the file can change, and you want to know.

## 3. Add, do not replace

Look again at the recipe of cowsay in nixpkgs. It has a `postInstall` that prepares the
program. If you write your own `postInstall`, you **replace** it. To keep it, use `old`:

```nix title="flake.nix (remove)"
          pname = "cowsay-sleepy";
```

```nix title="flake.nix (add in cowsay = pkgs.cowsay.overrideAttrs (old: {)"
          pname = "cowsay-sleepy";
          postInstall = old.postInstall + ''
            echo "Changed by Alice" > $out/share/cowsay/README
          '';
```

```console
$ nix build .#cowsay
…
$ cat result/share/cowsay/README
Changed by Alice
$ ./result/bin/cowsay "Still works"
…
< Still works >
…
```

To get another **version**, change `version` and `src` together. With `version` only, you
keep the old source with a new name: the trap of [[dev/nix/package-a-go-program]].

`+` puts two texts together. For lists, use `++`:
`buildInputs = old.buildInputs ++ [ pkgs.zlib ];`. If the package does not have the
attribute, `old.postInstall or ""` gives an empty text.

## 4. A patch

The most useful change on a server: a repair that exists as a **patch**, a file of
differences. The program `duf` got an option `-reverse` after its last release. Give this
change in `patches`:

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        duf = pkgs.duf.overrideAttrs (old: {
          patches = (old.patches or [ ]) ++ [
            (pkgs.fetchpatch {
              url = "https://github.com/muesli/duf/commit/d980d6311c022819e1aefb47884a5b253df4c88c.patch";
              hash = "sha256-+xs1g4YkcD40ZMyWfL0pzyftcJYyg8Bh/z/H67z6UHM=";
            })
          ];
        });
```

```console
$ nix build .#duf
…
$ ./result/bin/duf --help 2>&1 | grep reverse
…-reverse…
…
```

The address is the one of a commit on GitHub, with `.patch` at the end. For the hash, begin
with an empty text, as always. When the repair is in a release,
`patchPhase` fails, because the change is already there. Then you delete your lines.

## 5. For the whole machine: an overlay

Your changed `cowsay` is in your flake. But `pkgs.cowsay` on your machine is still the
normal one. An **overlay** changes `pkgs` itself:

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  nixpkgs.overlays = [
    (final: prev: {
      cowsay = prev.cowsay.overrideAttrs (old: {
        postPatch = ''
          substituteInPlace share/cowsay/cows/default.cow \
            --replace-fail "(\$eyes)" "(OO)"
        '';
      });
    })
  ];
```

```nix title="/etc/nixos/configuration.nix (add after pkgs.vim)"
    pkgs.cowsay
```

```console
$ sudo nixos-rebuild switch
…
$ cowsay "Everywhere"
…
         \  (OO)\_______
…
```

An overlay is a function with two arguments:

- `prev`: the packages **before** this overlay. Use it for the package that you change;
- `final`: the packages at the end, with all the overlays. Use it for the other packages.

Each package that uses `cowsay` now gets yours. This is the strength and the danger: an
overlay on `openssl` builds again almost the whole system.

| You want | Use |
| --- | --- |
| a changed package in one place | `override` or `overrideAttrs`, there |
| only one service uses it | the option `package` of this service |
| every program must use it | an overlay |

The second line is often forgotten: `services.nginx.package = pkgs.nginx.override { … };`
changes nginx for the web server only.

## Break it

Replace `postInstall`, without `old`:

```nix title="flake.nix (change postInstall = old.postInstall)"
          postInstall = ''
```

```console
$ nix build .#cowsay
…
$ ls -A result/bin
cowsay
cowthink
$ nix shell nixpkgs#cowsay --command sh -c 'ls -A $(dirname $(command -v cowsay))'
…
cowsay
.cowsay-wrapped
cowthink
```

No error. But the normal package has a wrapper, `.cowsay-wrapped`, and yours has lost it: it
was the work of the old `postInstall`. Here the program still works by luck. With another
one, you would search for a long time.

Before you set an attribute, look if the recipe has it already:

```console
$ nix eval --raw nixpkgs#cowsay.postInstall
…wrapProgram $out/bin/cowsay…
…
```

If it prints something, use `old`.

```nix title="flake.nix (change postInstall =)"
          postInstall = old.postInstall + ''
```

## If you see this

| Error | What to do |
| --- | --- |
| `called with unexpected argument` | This package has no such option in its first lines. Read them again |
| `doesn't match anything in file` | The text to replace is not in the file. The program changed, or you wrote it wrong |
| `infinite recursion encountered` | In an overlay, you used `final` for the package that you change. Use `prev` |

<!-- check: nix-instantiate -E '(import <nixpkgs> { }).nnn.override { withColour = true; }' => called with unexpected argument -->
<!-- check: nix-build --no-out-link -E '(import <nixpkgs> { }).cowsay.overrideAttrs { postPatch = "substituteInPlace README.md --replace-fail sleepy x"; }' => doesn't match anything in file -->
<!-- check: nix-instantiate --eval -E '(import <nixpkgs> { overlays = [ (final: prev: { cowsay = final.cowsay; }) ]; }).cowsay.name' => infinite recursion encountered -->

## Exercises

**1.** Take the `cowsay` of nixpkgs, and change only its `meta.description`. Does Nix build
it again?

> [!example]- Solution
> ```console
> $ nix-instantiate -E '(import <nixpkgs> { }).cowsay' 2> /dev/null
> /nix/store/…-cowsay-3.8.4.drv
> $ nix-instantiate -E '(import <nixpkgs> { }).cowsay.overrideAttrs (old: { meta = old.meta // { description = "x"; }; })' 2> /dev/null
> /nix/store/…-cowsay-3.8.4.drv
> ```
>
> <!-- check: nix-instantiate --eval -E 'with import <nixpkgs> { }; cowsay.drvPath == (cowsay.overrideAttrs (old: { meta = old.meta // { description = "x"; }; })).drvPath' => true -->
>
> No. The two paths are the same: a description is not a part of the recipe. `//` keeps the rest of
> `meta`, such as the license.

**2.** Which options does the package `nnn` have? Name one that you did not use yet.

> [!tip]- Hint
> You do not need the file. `nix eval` can show `override.__functionArgs`: the arguments of
> the function.

> [!example]- Solution
> ```console
> $ nix eval --json nixpkgs#nnn.override.__functionArgs
> …"withPcre":true…
> ```
> `true` means: this argument has a default value. Some packages, such as `nginx`, hide their
> options in another file. Then read the recipe.

**3.** Give nginx on your machine another `package`, without an overlay: the version
`nginxMainline`.

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
>   services.nginx.enable = true;
>   services.nginx.package = pkgs.nginxMainline;
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ systemctl cat nginx | grep ExecStart=
> ExecStart=/nix/store/…-nginx-…
> ```

## Questions

1. `override` or `overrideAttrs`: which one for `withPcre`, and which one for a patch?
2. Why does your changed package not come from the cache?
3. What is the risk of an overlay on a library?

> [!success]- Answers
> 1. `override` for an argument of the function, `overrideAttrs` for a patch.
> 2. The recipe is different, so the path is different. Nobody has built it before you.
> 3. Every package that uses it must be built again, and can fail.

## Recap

| New | Meaning |
| --- | --- |
| `pkg.override { … }` | call the recipe with other arguments |
| `pkg.overrideAttrs (old: { … })` | change the attributes of the derivation |
| `substituteInPlace --replace-fail` | replace a text in the source, or stop |
| `patches`, `fetchpatch` | apply a repair |
| overlay, `final: prev: { … }` | change `pkgs` for the whole machine |
| `services.X.package` | another package for one service |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 35 of 43. Previous: [[dev/nix/package-a-binary|Package a program that is already built]]. Next: [[dev/nix/closures-and-caches|Closures and binary caches]].
