---
title: Closures and binary caches
description: Measure what a package really needs, find why it is there, and share your builds with other machines through a signed cache
tags: [nix, course, packages]
type: howto
status: complete
---

# Closures and binary caches

At the end of this lesson, you know why a system is big, and you can build a package once
and give it to all your machines.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/packages` from
> [[dev/nix/package-a-script]]. You know references, from [[dev/nix/store]]. To start from a
> clean machine, open the next box.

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

Your small script is a package of 1 kilobyte. You copy it to a new server, and Nix sends
50 megabytes. Why?

And you changed a big program. The build takes twenty minutes, on each of your ten servers.
Can one machine do the work for the others?

## 1. The closure

Make a small package:

```nix title="flake.nix (add in packages = forAll (pkgs: {)"
        report = pkgs.writeShellApplication {
          name = "report";
          runtimeInputs = [ pkgs.jq ];
          text = "jq --version";
        };
```

```console
$ git add .
$ nix build .#report
…
$ nix path-info -sh ./result
/nix/store/…-report	…KiB
$ nix path-info -Sh ./result
/nix/store/…-report	…MiB
```

`-s` is the size of the package alone. `-S`, with a capital letter, is the size of its
**closure**: the package, its references, their references, and so on to the end. The
closure is what a machine really needs to run it. It is what Nix copies, and what garbage
collection keeps.

List it, the biggest last:

```console
$ nix path-info -rs ./result | sort -n -k 2 | tail -n 3
…
/nix/store/…-glibc-…
```

## 2. Why is it there?

Which path leads to a package? Ask `why-depends`:

```console
$ glibc=$(nix path-info -r ./result | grep -E 'glibc-[0-9.]+(-[0-9]+)?$' | head -n 1)
$ nix why-depends ./result $glibc
/nix/store/…-report
└───/nix/store/…
…
```

It draws the shortest way, from your package to the other one. When a server has something
that surprises you, such as a compiler, this command tells you who brought it. Try it on the
whole system:

```console
$ nix path-info -Sh /run/current-system
/nix/store/…-nixos-system-course-01-26.11.…	…GiB
```

## 3. What a binary cache is

When Nix needs a path, it first asks its **substituters**, the servers that may have it
already:

```console
$ nix config show substituters
https://cache.nixos.org/
$ nix config show trusted-public-keys
cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=
```

The question is: "do you have the path with this hash?" The hash comes from the recipe, so
the question is exact: the same path means the same recipe. If the cache says yes, Nix
downloads. If not, it builds.

But how do you know that the server did not lie? Each path is **signed**. Nix has the public
key of `cache.nixos.org`, and refuses a path without a good signature.

## 4. Make your own

A cache is only a folder with files, that a web server can give. First, make a pair of keys:

```console
$ nix key generate-secret --key-name course-1 > ~/cache.key
$ chmod 600 ~/cache.key
$ nix key convert-secret-to-public < ~/cache.key
course-1:…
```

Then copy the closure of your package into the cache, with a signature:

```console
$ nix copy --to "file:///home/alice/cache?secret-key=/home/alice/cache.key" ./result
…
$ ls ~/cache
….narinfo
…
nar
nix-cache-info
…
```

Each `.narinfo` describes one path: its size, its references, its signature. The content is
in the folder `nar`.

> [!warning] The secret key gives a great power
> A machine that trusts this key installs everything signed with it, as root. Keep the file
> outside Git and outside the store, on the machine that builds, and nowhere else.

## 5. Use it from another machine

To play the second machine, delete the package here. Then give the address and the public
key:

```console
$ report=$(readlink result)
$ rm result
$ nix store delete $report
…
$ nix copy --from "file:///home/alice/cache" $report --no-check-sigs
…
error: cannot add path '/nix/store/…-report' because it lacks a signature by a trusted key
$ sudo nix copy --from "file:///home/alice/cache" $report \
    --option trusted-public-keys "$(nix key convert-secret-to-public < ~/cache.key)"
…
$ $report/bin/report
jq-1.…
```

The first command fails: `alice` may not bring a path without a check. Only a **trusted
user** may do that, and here this is root. With the right public key, the path is accepted.

You do not want to type this on each server. Write the two lines in the configuration of the
machine. The public key is not a secret, so it can stay next to it:

```console
$ nix key convert-secret-to-public < ~/cache.key | sudo tee /etc/nixos/cache.pub
course-1:…
```

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  nix.settings.substituters = [ "file:///home/alice/cache" ];
  nix.settings.trusted-public-keys = [ (builtins.readFile ./cache.pub) ];
```

```console
$ sudo nixos-rebuild switch
…
$ nix store delete $report
…
$ nix build --no-link .#report
…
copying path '/nix/store/…-report' from 'file:///home/alice/cache'...
```

Nix did not build `report`: it took it from your cache. On a real network, the cache is
behind a web server, and the address is `https://cache.example.com`.

NixOS adds them to the ones of `cache.nixos.org`. After that, `nixos-rebuild` finds your
packages alone, if both machines use the same `flake.lock`. Everybody who can reach a cache
can read all of it, so keep a private one on a private network. Programs such as `attic` or `harmonia`, and the
service `cachix`, give you a cache with less work.

For two machines, you do not need a cache. Sign the closure in your store, then send it with
`nix copy --to ssh://alice@server ./result`. The server must have your public key:

```console
$ nix store sign -r -k ~/cache.key $report
…
```

> [!warning] A trusted user is the same as root
> On the internet, you will read "add yourself to `trusted-users`" when a signature is
> missing. This user can then install anything, without a check. Use keys.

## Break it

Sign with a key that the machine does not know. It is what happens after a change of key,
or with a false server:

```console
$ nix key generate-secret --key-name wrong-1 > ~/wrong.key
$ nix store delete $report
…
$ sudo nix copy --from "file:///home/alice/cache" $report \
    --option trusted-public-keys "$(nix key convert-secret-to-public < ~/wrong.key)"
…
error: cannot add path '/nix/store/…' because it lacks a signature by a trusted key
```

Nix found the path, and refused it. The file is perhaps perfect, but nobody whom this
machine trusts has signed it. Do **not** look for the option that turns the check off: the
signature is the only thing between your servers and a false cache. During a rebuild, you do
not see this error, only a warning, `not signed by any of the keys`, and a long build. Compare the public key in
the configuration with the one of the cache.

## If you see this

| Error | What to do |
| --- | --- |
| `lacks a signature by a trusted key` | The public key is missing in `trusted-public-keys`, or it is another one |
| `since it is still alive` | Something still needs the path: a link `result`, or a system. Remove the link first |
| `is not valid` | The path is not in the store: build it, or copy it |

<!-- check: sudo nix copy --from file:///home/alice/cache $report --option trusted-public-keys "$(nix key convert-secret-to-public < ~/wrong.key)" => lacks a signature by a trusted key -->
<!-- check: nix build .#report && nix store delete $(readlink result) => since it is still alive -->
<!-- check: nix path-info /nix/store/00000000000000000000000000000000-nothing => is not valid -->

## Exercises

**1.** Which are the five biggest packages of your system?

> [!example]- Solution
> ```console
> $ nix path-info -rs /run/current-system | sort -n -k 2 | tail -n 5
> …
> ```

**2.** Is `jq` in `cache.nixos.org`? Ask the cache with `curl`.

> [!tip]- Hint
> The address is `https://cache.nixos.org/HASH.narinfo`, with the 32 characters of the
> path. `jq` is in several parts, called **outputs**: the program is in `jq.bin`.

> [!example]- Solution
> ```console
> $ path=$(nix build --no-link --print-out-paths nixpkgs#jq.bin)
> $ hash=$(basename $path | cut -c 1-32)
> $ curl -s https://cache.nixos.org/$hash.narinfo
> StorePath: /nix/store/…-jq-…
> …
> Sig: cache.nixos.org-1:…
> ```

**3.** What does your cache know about `report`? Read its `.narinfo`, and find the
signature.

> [!example]- Solution
> ```console
> $ grep -E "^(StorePath|Sig)" ~/cache/$(basename $report | cut -c 1-32).narinfo
> StorePath: /nix/store/…-report
> Sig: course-1:…
> ```

## Questions

1. What is the difference between the size of a package and the size of its closure?
2. Why does your changed nginx not come from `cache.nixos.org`?
3. Which of the two keys goes on every server?

> [!success]- Answers
> 1. The closure also counts everything that the package needs, to the end.
> 2. Its recipe is different, so its path is another one, and the cache has never seen it.
> 3. The public key. The secret key stays on the machine that builds.

## Recap

| New | Meaning |
| --- | --- |
| closure | a path, and everything it needs |
| `nix path-info -Sh PATH` | the size of the closure |
| `nix why-depends A B` | the way from A to B |
| substituter, binary cache | a server that has paths already built |
| `trusted-public-keys` | the keys whose signature is accepted |
| `nix copy --to`, `--from` | send or take a closure |

This is the end of part 5. You can make, change and share packages. The last part puts all
of it in production.

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 36 of 43. Previous: [[dev/nix/change-a-package|Change a package of nixpkgs]]. Next: [[linux/distributions/nixos/first-secret|Your first secret]].
