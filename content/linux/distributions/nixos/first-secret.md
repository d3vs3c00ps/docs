---
title: Your first secret
description: See how a password leaks into the store, then keep it encrypted in Git with sops-nix and give it to one service only
tags: [linux, nixos, course, secrets, sops]
type: howto
status: complete
---

# Your first secret

At the end of this lesson, a password is in your Git repository, nobody can read it there,
and only the right service can read it on the machine.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/machine` from
> [[linux/distributions/nixos/flake-configuration]]. Go back to a clean machine, then open the
> next box. Do not continue from another lesson: the files are different.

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

Since the beginning of this course, one warning comes back: no password in the
configuration. But a real server needs passwords, tokens and keys. If they are not in your
files, you must copy them by hand on each machine. Then your repository no longer describes
the machine, and the day you install it again, something is missing.

You want the two things: the secret in the repository, and nobody who can read it.

## 1. See the leak

A web page with a password. NixOS has an option for it, and it is a trap:

```nix title="web.nix"
{ pkgs, ... }:

{
  services.nginx = {
    enable = true;
    virtualHosts."course-01" = {
      root = pkgs.writeTextDir "index.html" "All disks are fine\n";
      basicAuth.web = "s3cret";
    };
  };
}
```

```nix title="configuration.nix (add after ./lab.nix)"
    ./web.nix
```

```console
$ git add .
$ sudo nixos-rebuild switch --flake .
…
$ curl -s -o /dev/null -w "%{http_code}\n" http://localhost
401
$ curl -s -u web:s3cret http://localhost
All disks are fine
```

401 means "who are you?". With the name and the password, the page comes. It works. Now
look for the password, as `alice`, without `sudo`:

```console
$ cat $(nix-store --query --requisites /run/current-system | grep htpasswd)
web:{PLAIN}s3cret
```

Every user of the machine can read it, and every program. It is also in your Git
repository, and in each copy of it. And it stays in the old generations. A password that was
once in the store is burned: change it.

## 2. The idea

**sops** is a program that encrypts the values of a file. You choose who can open it, with a
list of public keys. **sops-nix** is a NixOS module that opens the file on the machine, when
it starts or when you rebuild.

| Who | Private key | Why |
| --- | --- | --- |
| you | a file in your home folder | to write and change the secret |
| the machine | its SSH host key, that it already has | to read the secret |

The encrypted file goes into Git and into the store. This is not a problem: without one of
the two private keys, it is noise.

Install the three tools:

```nix title="configuration.nix (add after pkgs.vim)"
    pkgs.age
    pkgs.sops
    pkgs.ssh-to-age
```

```console
$ sudo nixos-rebuild switch --flake .
…
```

## 3. Two keys

Make your own key. `age` is the program that encrypts, and sops looks for its key in this
place:

```console
$ mkdir -p ~/.config/sops/age
$ age-keygen -pq=false -o ~/.config/sops/age/keys.txt
Public key: age1…
```

> [!warning] Keep a copy of this file
> Without your key, you cannot change your secrets any more. Put a copy in your password
> manager. Never put it in Git.

(`-pq=false` gives a short key. The new form, made for the computers of the future, has two
thousand characters.)

The machine already has a key: the one that SSH made at the first boot. `ssh-to-age`
translates its public half:

```console
$ alice=$(age-keygen -y ~/.config/sops/age/keys.txt)
$ machine=$(ssh-to-age -i /etc/ssh/ssh_host_ed25519_key.pub)
$ echo $machine
age1…
```

Now write who can open what. sops reads the file `.sops.yaml`, at the top of the repository:

```yaml title=".sops.yaml"
keys:
  - &alice KEY_OF_ALICE
  - &course-01 KEY_OF_COURSE_01

creation_rules:
  - path_regex: secrets/course-01\.yaml$
    key_groups:
      - age: [*alice, *course-01]
```

`&alice` gives a name to a key, and `*alice` uses it. The rule says: a file
`secrets/course-01.yaml` is for Alice and for this machine. Put the two real keys in it, with
your editor or with `sed`:

```console
$ sed -i "s/KEY_OF_ALICE/$alice/; s/KEY_OF_COURSE_01/$machine/" .sops.yaml
$ grep "&" .sops.yaml
  - &alice age1…
  - &course-01 age1…
```

## 4. Write the secret

nginx does not want the password itself, but a line with the name and a coded password.
`htpasswd` makes it. It asks for the password, so nothing stays in the history of your
shell. Choose a new one: `s3cret` is burned.

<!-- not tested: it asks for a password. The hidden check below does the same -->

```console
$ nix shell nixpkgs#apacheHttpd --command htpasswd -nB web
New password:
Re-type new password:
web:$2y$05$…
```

Copy the last line. Then open the secret file:

<!-- not tested: it opens an editor. The hidden check below does the same -->

```console
$ mkdir secrets
$ sops secrets/course-01.yaml
```

Your editor shows an example. Delete all of it, and write one line, with your own:

<!-- not tested: typed in the editor -->

```yaml
web-users: web:$2y$05$…
```

<!-- check: mkdir -p secrets; echo "web-users: $(echo new-pass | nix shell nixpkgs#apacheHttpd --command htpasswd -niB web)" > /tmp/plain; EDITOR="cp /tmp/plain" sops secrets/course-01.yaml; cat secrets/course-01.yaml => ENC[AES256_GCM -->

Save, and quit. Look at the file from the outside:

```console
$ head -n 3 secrets/course-01.yaml
web-users: ENC[AES256_GCM,data:…]
sops:
    age:
```

The name `web-users` is readable, the value is not. So a colleague can see in Git **which**
secret changed, but not its value. To change it later, run the same `sops` command.

## 5. Give it to nginx

sops-nix is another flake. Add it, as you did for home-manager:

```nix title="flake.nix"
{
  description = "My machines";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, sops-nix, ... }:
    {
      nixosConfigurations.course-01 = nixpkgs.lib.nixosSystem {
        modules = [
          ./configuration.nix
          sops-nix.nixosModules.sops
        ];
      };
    };
}
```

```nix title="web.nix"
{ config, pkgs, ... }:

{
  sops.defaultSopsFile = ./secrets/course-01.yaml;
  sops.secrets.web-users.owner = "nginx";

  services.nginx = {
    enable = true;
    virtualHosts."course-01" = {
      root = pkgs.writeTextDir "index.html" "All disks are fine\n";
      basicAuthFile = config.sops.secrets.web-users.path;
    };
  };
}
```

`sops.secrets.web-users` says: take this value from the file, and give it to the user
`nginx`. `config.sops.secrets.web-users.path` is the **path** of the opened file. This is the
rule for every secret: Nix handles the path, never the value.

```console
$ git add .
$ nix flake lock
…
$ sudo nixos-rebuild switch --flake .
…
$ curl -s -o /dev/null -w "%{http_code}\n" -u web:s3cret http://localhost
401
$ curl -s -u web:new-pass http://localhost
All disks are fine
```

(In place of `new-pass`, type yours.) Where is it?

```console
$ sudo ls -l /run/secrets/
total 4
-r-------- 1 nginx nginx … web-users
$ cat /run/secrets/web-users
cat: /run/secrets/web-users: Permission denied
$ git add .
$ git commit -q -m "A page with a password"
```

`/run/secrets` is in memory, never on the disk. Only `nginx` and root can read the file.

> [!note] How does a program want its secret?
> Look for an option that ends with `File`, such as `basicAuthFile`, `passwordFile` or
> `environmentFile`. An option `password` without `File` puts the value in the store. Give it a
> path from sops, or a text such as `"/run/secrets/x"`. A path without quotes, `./x`, is copied
> into the store.

## Break it

One day you install the machine again. It gets a new SSH host key, and nobody tells sops.
Play this: remove the machine from the list, and let sops apply the new list:

```yaml title=".sops.yaml (change - age:)"
      - age: [*alice]
```

```console
$ sops updatekeys -y secrets/course-01.yaml
…
$ sudo nixos-rebuild switch --flake .
…
…failed to decrypt '/nix/store/…-course-01.yaml': Error getting data key: 0 successful groups required, got 0
Activation script snippet 'setupSecrets' failed (1)
…
```

The line that matters is `Error getting data key`: none of the keys of this machine opens
the file. The page still works, because the old secret is still in memory. After a reboot, it
would not. This is a bad surprise for the next night, so always read the end of a rebuild.

The repair is the same as for a real new machine: put its public key in `.sops.yaml`, then
run `updatekeys`:

```yaml title=".sops.yaml (change - age:)"
      - age: [*alice, *course-01]
```

```console
$ sops updatekeys -y secrets/course-01.yaml
…
$ sudo nixos-rebuild switch --flake .
…
Done. The new configuration is /nix/store/…
$ git commit -q -a -m "Give the keys again"
```

`updatekeys` changes who can open the file. It does not change the secret. If you remove a
person, they can still open the old file, in the history of Git, and the key **inside** the
file is the same as before. So run `sops rotate -i secrets/course-01.yaml`, and **then**
change the secret.

## If you see this

| Error | What to do |
| --- | --- |
| `Error getting data key` | No key here opens the file. Compare `ssh-to-age` on the machine with `.sops.yaml`, then `sops updatekeys` |
| `Failed to get the data key` | The same, for you: your own key is missing in `~/.config/sops/age/keys.txt` |
| `Could not load tree` | In the editor, the line is not good YAML. There must be a space after `web-users:` |
| `no matching creation rules found` | The name of the file does not match a `path_regex` in `.sops.yaml` |
| `Permission denied` | The program does not run as the owner of the secret. Set `owner` |

<!-- check: sudo journalctl -b --no-pager | grep sops-install-secrets => Error getting data key -->
<!-- check: SOPS_AGE_KEY_FILE=/dev/null HOME=/tmp sops decrypt secrets/course-01.yaml => Failed to get the data key -->
<!-- check: EDITOR=true sops secrets/other.yaml => no matching creation rules found -->
<!-- check: echo 'web-users:web' > /tmp/bad; EDITOR='cp /tmp/bad' timeout 5 sops secrets/course-01.yaml < <(yes '') => Could not load tree -->
<!-- check: cat /run/secrets/web-users => Permission denied -->

## Exercises

**1.** Change the password. Do you need to restart nginx?

> [!tip]- Hint
> Do step 4 again, with the same `sops` command, then rebuild. Try the page before you
> restart anything.

> [!example]- Solution
> No: nginx reads this file at each request. Many other programs read their secret only once,
> when they start. For them, name the service, and sops-nix restarts it when the secret
> changes:
>
> ```nix
> { sops.secrets.api-token.restartUnits = [ "my-app.service" ]; }
> ```

**2.** A program wants one JSON file, with a normal setting and a secret in it. Make it with
`sops.templates`, from the README of [sops-nix](https://github.com/Mic92/sops-nix), and
`web-users` as the secret.

> [!tip]- Hint
> A template is a text. In it, write `config.sops.placeholder.web-users` at the place of the
> secret. `builtins.toJSON` makes a JSON text from a set. The result is in
> `/run/secrets/rendered/`.

> [!example]- Solution
> ```nix title="web.nix (add after sops.defaultSopsFile)"
>   sops.templates."app.json".content = builtins.toJSON {
>     port = 8080;
>     users = config.sops.placeholder.web-users;
>   };
> ```
>
> ```console
> $ sudo nixos-rebuild switch --flake .
> …
> $ sudo cat /run/secrets/rendered/app.json
> {"port":8080,"users":"web:$2y$…"}
> ```
> In the store, the file holds only a mark. The machine puts the value in its place, in
> memory.

**3.** Bob joins the team, and must be able to change the secret. What do you do?

> [!example]- Solution
> Bob makes his key, and gives you the public one. You add it to `keys` and to the rule in
> `.sops.yaml`, then run `sops updatekeys secrets/course-01.yaml`, and commit. Bob never
> sends you a private key.

## Questions

1. The encrypted file is in the store, and every user can read it. Why is this not a
   problem?
2. Which private key does the machine use?
3. A colleague leaves the company. You remove their key from `.sops.yaml` and run
   `updatekeys`. Is it enough?

> [!success]- Answers
> 1. Without one of the private keys, nobody can open it.
> 2. Its SSH host key, `/etc/ssh/ssh_host_ed25519_key`.
> 3. No. They can still open the old file from the history of Git. Run `sops rotate -i`, then
>    change the secrets.

## Recap

| New | Meaning |
| --- | --- |
| `sops FILE` | open an encrypted file in your editor, and encrypt it again |
| `.sops.yaml` | who can open which file |
| `sops updatekeys FILE` | apply a new list of keys to a file |
| `sops rotate -i FILE` | change the key inside the file, after somebody leaves |
| `age`, `ssh-to-age` | the keys; `ssh-to-age` makes one from an SSH key |
| `sops.secrets.NAME` | a secret that this machine opens in `/run/secrets` |
| `config.sops.secrets.NAME.path` | its path, for the option of a service |

The reference is [[linux/distributions/nixos/sops]].

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 37 of 43. Previous: [[dev/nix/closures-and-caches|Closures and binary caches]]. Next: [[linux/distributions/nixos/deploy|Change another machine from here]].
