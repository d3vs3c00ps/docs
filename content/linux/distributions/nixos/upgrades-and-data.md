---
title: Upgrades and data
description: Update a flake machine, see what changes before you accept it, and move a PostgreSQL database to a new version without losing it
tags: [linux, nixos, course, upgrade, postgresql]
type: howto
status: complete
---

# Upgrades and data

At the end of this lesson, you can update a machine with a commit, and you know which part
of an upgrade NixOS cannot undo.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/machine` from
> [[linux/distributions/nixos/flake-configuration]]. To start from a clean machine, open
> the next box.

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
> $ mkdir ~/machine
> $ cp /etc/nixos/*.nix ~/machine/
> $ cd ~/machine
> $ git init -q -b main
> $ git config user.name "Alice"
> $ git config user.email "alice@example.com"
> $ echo result > .gitignore
> ```
>
> ```nix title="flake.nix"
> {
>   description = "My machines";
>
>   inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
>
>   outputs =
>     { nixpkgs, ... }:
>     {
>       nixosConfigurations.course-01 = nixpkgs.lib.nixosSystem {
>         modules = [ ./configuration.nix ];
>       };
>     };
> }
> ```
>
> ```console
> $ git add .
> $ nix flake lock
> $ sudo nixos-rebuild switch --flake .
> …
> $ git add .
> $ git commit -q -m "The machine as a flake"
> ```

## The problem

"Can we roll back?" With NixOS, the answer is yes, in ten seconds. This is true for the
programs and for the settings. It is not true for the data. A new version of a database can
need another format on the disk. If you learn this on the day of the upgrade, it is a bad
day.

This lesson makes this mistake on purpose, on a machine where it costs nothing.

## 1. Update with a commit

Your flake keeps the version of nixpkgs in `flake.lock`. To see an update, first pretend
that your lock file is old:

```console
$ nix flake lock --override-input nixpkgs github:NixOS/nixpkgs/d815b463e76b8d814df2662ae6eabf3151e1f9aa
…
$ git commit -q -a -m "An old lock file"
```

Now do the update, as you will do it each week:

```console
$ nix flake update
…
• Updated input 'nixpkgs':
    'github:NixOS/nixpkgs/d815b46…' (2026-12-11)
  → 'github:NixOS/nixpkgs/…' (20…)
```

Nix shows the old commit and the new one, with their dates. Nothing has changed on the
machine: only the file `flake.lock` is different.

## 2. Look before you accept

Build the new system, and compare it with the one that runs:

```console
$ nixos-rebuild build --flake .
…
$ nix store diff-closures /run/current-system ./result
```

It prints nothing, because you are back on the version that your machine already had. In
real life, it lists the packages that change. This is what it prints between the old
version and the new one:

<!-- not tested: it needs a build of the old system -->

```text
bcachefs-tools: 1.39.7 → 1.40.2, 9.2 MiB
libaio: 0.3.113 → ∅, -99.7 KiB
libunwind: 1.8.3 → ∅, -507.5 KiB
nixos: 26.11.20261211.d815b46 → 26.11.20261228.c0e0185, 120.8 KiB
```

One program has a new version, and two libraries are gone (`∅`).

Read this list each time. Look for the names that matter: your database, your web server, the kernel.

Then accept, and commit:

```console
$ sudo nixos-rebuild switch --flake .
…
$ git commit -q -a -m "Update nixpkgs"
```

This is the whole routine: `nix flake update`, build, read, switch, check, commit. If the
result is bad, `git revert HEAD` brings back the old `flake.lock`, and a rebuild brings back the
old versions.

## 3. A service with data

Add a database. The line `package` chooses the version, 17:

```nix title="db.nix"
{ pkgs, ... }:

{
  services.postgresql = {
    enable = true;
    package = pkgs.postgresql_17;
    ensureDatabases = [ "app" ];
  };
}
```

```nix title="configuration.nix (add after ./lab.nix)"
    ./db.nix
```

```console
$ git add .
$ sudo nixos-rebuild switch --flake .
…
$ sudo -u postgres psql app -c "CREATE TABLE notes (text text);"
CREATE TABLE
$ sudo -u postgres psql app -c "INSERT INTO notes VALUES ('do not lose me');"
INSERT 0 1
$ sudo ls /var/lib/postgresql
17
$ git commit -q -m "Add the database"
```

`ensureDatabases` creates the database `app` if it does not exist. The table and its line
are **data**: they are in `/var/lib/postgresql/17`, and in no file of your repository.

Without the line `package`, NixOS chooses the big version from `system.stateVersion`. So an
upgrade of NixOS never moves you from 17 to 18: you decide. Small updates, such as 17.6 to
17.7, come alone, and they can read the same folder. One day, NixOS removes a version that
is too old. The rebuild then stops with an error, and you must move your data.

## 4. Which services need this care?

| Service | What to do before a big version |
| --- | --- |
| nginx, SSH, most programs without data | nothing |
| PostgreSQL | dump and load, as below, or `pg_upgrade` |
| MariaDB, Redis, Nextcloud, GitLab … | read the release notes of the program: some can move only one version at a time |
| your own programs | you know, or ask the developers |

The rule: if a service has a folder in `/var/lib`, make a backup before you change its
version. A **backup** means a copy on another machine, that you have tried to restore.

## Break it

Upgrade the database as if it were a normal program. Change one digit:

```nix title="db.nix (change package =)"
    package = pkgs.postgresql_18;
```

```console
$ sudo nixos-rebuild switch --flake .
…
Done. The new configuration is /nix/store/…
$ sudo -u postgres psql app -c "SELECT * FROM notes;"
ERROR:  relation "notes" does not exist
LINE 1: SELECT * FROM notes;
                      ^
```

The rebuild is a success, the service runs, and the table is gone! Before you panic, look
at the disk:

```console
$ sudo ls /var/lib/postgresql
17
18
```

Each big version has its own folder. PostgreSQL 18 cannot read the files of 17, so NixOS
made a new, empty database. The old one is still there. Nothing is lost, but NixOS did not
move the data, and it did not tell you.

Go back to 17, and save the data as SQL, a text that newer versions can read:

```nix title="db.nix (change package =)"
    package = pkgs.postgresql_17;
```

```console
$ sudo nixos-rebuild switch --flake .
…
$ sudo -u postgres pg_dumpall > ~/all.sql
$ grep -c "do not lose me" ~/all.sql
1
```

If it says 0, you made the dump from the empty database, 18.

Then go to 18 again, and load it:

```nix title="db.nix (change package =)"
    package = pkgs.postgresql_18;
```

```console
$ sudo nixos-rebuild switch --flake .
…
$ sudo -u postgres psql -q postgres < ~/all.sql
…
ERROR:  role "postgres" already exists
…
ERROR:  database "app" already exists
…
$ sudo -u postgres psql app -c "SELECT * FROM notes;"
      text      
----------------
 do not lose me
(1 row)

$ git commit -q -a -m "Move the database to PostgreSQL 18"
```

The two errors are normal, because
NixOS had made them. Any other line with `ERROR` is a problem. `psql` does not stop at an
error, so read what it prints, and look at your data, as here.

`all.sql` holds all your data, and the coded passwords of the database users. Delete it
when you have a real backup.

> [!warning] What is written after the dump is not in the dump
> On a real server, turn the application off **in the configuration**, and rebuild. Then
> dump, change the version, load, check, and turn the application on again. `systemctl
> stop` is not enough: the next `switch` can start it again.

And a rollback now? It brings back PostgreSQL 17, with the folder `17` as it was when 17
stopped. Everything written in 18 since then stays in the folder `18`.

## If you see this

| Error | What to do |
| --- | --- |
| `relation "notes" does not exist` | An empty database. Look in `/var/lib/postgresql`: did the version change? |
| `role "alice" does not exist` | You ran `psql` as yourself. Use `sudo -u postgres psql` |
| `attribute 'postgresql_81' missing` | A typing mistake in the name of the package |
| `has been removed` | This nixpkgs does not have the version any more. Go back, dump, and choose a newer one |

<!-- check: sudo -u postgres psql postgres -c 'SELECT * FROM notes;' => relation "notes" does not exist -->
<!-- check: psql postgres => role "alice" does not exist -->
<!-- check: nix-instantiate --eval -E '(import <nixpkgs> { }).postgresql_81' => attribute 'postgresql_81' missing -->
<!-- check: nix-instantiate --eval -E '(import <nixpkgs> { }).postgresql_13.version' => has been removed -->

## Exercises

**1.** Which version of nginx would the machine have, if you added it now? Ask the flake,
without a rebuild.

> [!tip]- Hint
> `nixosConfigurations.course-01` has an attribute `pkgs`: the packages of this machine.

> [!example]- Solution
> ```console
> $ nix eval --raw .#nixosConfigurations.course-01.pkgs.nginx.version
> …1.…
> ```

**2.** Make a copy of all the databases each night, with an option of NixOS.

> [!tip]- Hint
> Search for `services.postgresqlBackup`.

> [!example]- Solution
> ```nix title="db.nix (add)"
>   services.postgresqlBackup.enable = true;
> ```
>
> ```console
> $ sudo nixos-rebuild switch --flake .
> …
> $ sudo systemctl start postgresqlBackup
> $ sudo ls /var/backup/postgresql
> all.sql.gz
> ```
> With no list of `databases`, it saves all of them, and the database users too. The copy is
> on the same disk. A real backup must also leave the machine.

**3.** The old folder `17` takes space. When can you delete it?

> [!example]- Solution
> When you are sure that you will not go back: the application has worked with 18 for some
> days, and you have a backup that you tried. Then:
>
> ```console
> $ sudo rm -r /var/lib/postgresql/17
> ```
> NixOS never does it for you.

## Questions

1. What does `nix flake update` change on the machine?
2. A rollback works for programs and settings. For what does it not work?
3. The rebuild said `Done`. Why is this not enough after an upgrade?

> [!success]- Answers
> 1. Nothing. It changes `flake.lock`. The machine changes at the next `switch`.
> 2. For the data, in `/var`.
> 3. It means that the system is in place. It does not know if your data is there.

## Recap

| New | Meaning |
| --- | --- |
| `nix flake update` | new versions, in `flake.lock` only |
| `nix store diff-closures OLD NEW` | the packages that differ between two systems |
| `services.postgresql.package` | the version of the database: you choose it |
| `pg_dumpall`, then `psql` | move the data to another version |
| backup | a copy on another machine, that you have tried |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 25 of 36. Previous: [[linux/distributions/nixos/flake-configuration|Your machine as a flake]]. Next: [[dev/nix/dev-shells|A shell for each project]].
