---
title: The store
description: Where Nix puts programs, how to read a store path, why two versions live side by side, and how to free the space
tags: [nix, course, packages]
type: howto
status: complete
---

# The store

At the end of this lesson, you know where Nix puts programs, and you can free the space
they take without breaking anything.

> [!info] Start point
> Your practice machine, as `alice`. You can run a program with `nix-shell -p`, from
> [[dev/nix/first-steps]].

## The problem

With `apt` or `dnf`, a program puts its files in shared folders: `/usr/bin`, `/usr/lib`,
`/etc`. Two programs that need two versions of the same library are in conflict. An
upgrade replaces files while other programs use them. And after a removal, some files stay
behind.

Nix avoids these problems with one idea: each package has its own folder, and nobody
changes it after it is made.

## 1. Find where a program is

Ask for the place of `cowsay`:

```console
$ nix-shell -p cowsay --run "command -v cowsay"
…
/nix/store/…-cowsay-3.8.4/bin/cowsay
```

On your screen, the `…` is a code of 32 letters and digits. Everything Nix makes is in
one folder, `/nix/store`: the **store**. A folder or a file in it is a **store path**:

| Part | Example | Meaning |
| --- | --- | --- |
| store | `/nix/store/` | always the same |
| hash | 32 characters | a fingerprint of everything used to make the package |
| name | `cowsay` | the package |
| version | `3.8.4` | its version |

A **hash** is like a checksum. Each package has a recipe: the list of steps and files that
make it. Change one thing in it, a version or an option, and
the hash changes: Nix makes a new folder and leaves the old one alone.

## 2. Keep two versions at once

Lua is a small tool that exists in several versions. Run two of them:

```console
$ nix-shell -p lua5_1 --run "lua -v"
…
Lua 5.1.…
$ nix-shell -p lua5_4 --run "lua -v"
…
Lua 5.4.…
```

Both are now on the machine:

```console
$ ls -d /nix/store/*-lua-5.?.?
/nix/store/…-lua-5.…
/nix/store/…-lua-5.…
```

With `apt`, you would need two packages made to live together. Here they cannot meet: each
one has its own folder.

## 3. What "installed" means

`cowsay` is in the store, but typing `cowsay` fails. `vim` is in the store too, and it
works. Where is the difference?

```console
$ command -v vim
/run/current-system/sw/bin/vim
$ readlink -f /run/current-system/sw/bin/vim
/nix/store/…-vim-9.…/bin/vim
```

`/run/current-system/sw/bin` is in your `PATH`, as `/usr/bin` is elsewhere. It holds only
**links** to the store. So a program is installed when the system has a link to it.
`cowsay` has no link.

The system itself is a store path:

```console
$ readlink /run/current-system
/nix/store/…-nixos-system-course-01-26.11.…
```

To install, upgrade or remove, NixOS makes a new system in the store, then moves this one
link. This is why a system that cannot be built changes nothing.

## 4. What a package needs

`cowsay` is a script. It needs other programs to run. Nix knows which ones:

```console
$ cow=$(nix-shell -p cowsay --run "command -v cowsay")
$ nix-store --query --references $cow
/nix/store/…-bash-5.3…
/nix/store/…-perl-5.…
/nix/store/…-cowsay-3.8.4
```

These are its **references**: the store paths written inside it, with their full address
and hash. `cowsay` uses this exact `perl`, never another one. The package can also refer to
itself, as here.

## 5. Free the space

Nothing uses `cowsay` and Lua any more, but they stay in the store. **Garbage collection**
removes every path that nothing needs:

```console
$ nix-collect-garbage
…
… store paths deleted, … freed
$ ls $cow
ls: cannot access '/nix/store/…-cowsay-3.8.4/bin/cowsay': No such file or directory
```

And `vim`? The system links to it, so Nix kept it, with everything it needs:

```console
$ vim --version
VIM - Vi IMproved …
…
```

You can run this command at any time. The worst that can happen is to download or build
something again.

## Break it

Try to remove `vim` from the store. First ask Nix, then use force:

```console
$ vim=$(readlink -f /run/current-system/sw/bin/vim)
$ nix-store --delete ${vim%/bin/vim}
…
error: Cannot delete path '/nix/store/…-vim-9.…' since it is still alive.…
…
$ sudo rm $vim
rm: cannot remove '/nix/store/…-vim-9.…/bin/vim': Read-only file system
```

(`${vim%/bin/vim}` is the same path without `/bin/vim` at the end.)

Two protections stopped you:

1. **Alive** means that something still needs this path: here, the system.
2. The store is **read-only**, even for root. Only Nix writes in it.

This is also why you never repair a program by editing its files. You change the
description, and Nix makes a new path.

## If you see this

| Error | What to do |
| --- | --- |
| `Read-only file system` | You tried to change the store by hand. Change the configuration in place of that |
| `since it is still alive` | Something needs this path: your system, or an older one that NixOS keeps. Leave it |
| `undefined variable 'lua51'` | No package has this name. Search for the right one on [search.nixos.org](https://search.nixos.org/packages) |

<!-- check: touch /nix/store/test => Read-only file system -->
<!-- check: nix-store --delete $(readlink /run/current-system) => since it is still alive -->
<!-- check: nix-shell -p lua51 --run true => undefined variable 'lua51' -->

## Exercises

**1.** How many paths are in the store? Run `htop --version` with `nix-shell`, and count
again.

> [!tip]- Hint
> `ls /nix/store | wc -l`

> [!example]- Solution
> ```console
> $ ls /nix/store | wc -l
> …
> $ nix-shell -p htop --run "htop --version"
> …
> $ ls /nix/store | wc -l
> …
> ```
> The number grows by more than one: Nix also brings what `htop` needs, and some files
> that describe how it is made.

**2.** Which command shows how much space the store takes?

> [!example]- Solution
> ```console
> $ du -sh /nix/store
> …G	/nix/store
> ```

**3.** Find the store path of `bash`, the shell you are using now.

> [!tip]- Hint
> Do as in step 3, with `bash`.

> [!example]- Solution
> ```console
> $ readlink -f /run/current-system/sw/bin/bash
> /nix/store/…-bash-…/bin/bash
> ```

## Questions

1. Two store paths have the same name and version, but not the same hash. Why?
2. What makes a program "installed" on NixOS?
3. Is it dangerous to run `nix-collect-garbage` on a server?

> [!success]- Answers
> 1. They were not made from the same recipe: one option or one dependency differs.
> 2. The system has a link to it.
> 3. No. It removes only what nothing needs.

## Recap

| New | Meaning |
| --- | --- |
| `/nix/store` | the store: one folder for each package, never changed |
| store path | `/nix/store/HASH-NAME-VERSION` |
| reference | a store path that another one needs |
| `nix-store --query --references PATH` | list the references of a path |
| garbage collection, `nix-collect-garbage` | remove the paths that nothing needs |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 3 of 28. Previous: [[dev/nix/first-steps|First steps with Nix]]. Next: [[linux/distributions/nixos/first-configuration|Your first configuration]].
