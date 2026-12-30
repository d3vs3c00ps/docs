---
title: Change another machine from here
description: Deploy NixOS to a second machine over SSH with nixos-rebuild, sign what you send, roll back from afar, and avoid a lockout
tags: [linux, nixos, course, ssh, deployment]
type: howto
status: complete
---

# Change another machine from here

At the end of this lesson, you change a second machine without logging in to it: one
command, from the repository where all your machines are.

> [!info] Start point
> **Two** practice machines, `course-01` and `course-02`. You work on the first one, as
> `alice`, with the flake `~/machine`. Go back to clean machines, then open the box
> after the next step. Do not continue from another lesson: the files are different.

Start the second machine, from your own computer:

<!-- not tested: runs on your computer, not on the practice machine -->

```bash
./lab/lab.sh up course-02        # A: the virtual machine
task nixos:learn -- two          # B: the container
```

With A, it needs 2 GB more memory. `up` installs it the first time; later, use `start`. With
B, the command opens `course-01`, and `course-02` runs next to it.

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

You have a repository for one machine, on that machine. Now there are ten servers. You do
not want to log in to each one, pull the repository, and rebuild. Small servers are slow to
build. And one day, one of them is forgotten.

With Ansible, one computer sends the changes to all the others, over SSH. NixOS can do it
too, and the command is the one that you know.

## 1. Open the way

You need an SSH key on `course-01` that `course-02` accepts, as in
[[linux/distributions/nixos/users-and-ssh]]. The password is `alice`. (`-N ""` makes a key
without a passphrase: only for practice.)

```console
$ ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/id_ed25519
$ ssh-copy-id -o StrictHostKeyChecking=accept-new alice@course-02
…
$ ssh alice@course-02 hostname
course-02
```

(In the container, the name is right only after the first deploy.) `accept-new` believes the
first answer. For a real server, compare the fingerprint with the one on the console of your
provider.

## 2. Put the machine in the repository

`course-02` has its own files. Copy them once, and it is the last time that you need them:

```console
$ mkdir -p hosts/course-02
$ scp -q "alice@course-02:/etc/nixos/*.nix" hosts/course-02/
$ ls hosts/course-02
configuration.nix
hardware-configuration.nix
lab.nix
$ cp ~/.ssh/id_ed25519.pub alice.pub
```

```nix title="hosts/course-02/configuration.nix (add after ./lab.nix)"
    ./remote.nix
```

```nix title="hosts/course-02/remote.nix"
{ pkgs, ... }:

{
  users.users.alice.openssh.authorizedKeys.keyFiles = [ ../../alice.pub ];

  environment.systemPackages = [ pkgs.tree ];
}
```

Your key is now in the configuration, and no more only in a file made by `ssh-copy-id`.
This is important: this key is your only way to the machine.

```nix title="flake.nix"
{
  description = "My machines";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { nixpkgs, ... }:
    {
      nixosConfigurations.course-01 = nixpkgs.lib.nixosSystem {
        modules = [ ./configuration.nix ];
      };

      nixosConfigurations.course-02 = nixpkgs.lib.nixosSystem {
        modules = [ ./hosts/course-02/configuration.nix ];
      };
    };
}
```

## 3. Deploy

```console
$ git add .
$ nixos-rebuild switch --flake .#course-02 --target-host alice@course-02 --build-host alice@course-02 --ask-sudo-password
…
[sudo] password for alice@course-02:…
…
Done. The new configuration is /nix/store/…-nixos-system-course-02-26.11.…
$ ssh alice@course-02 tree --version
tree v2.…
$ git commit -q -m "Add course-02"
```

It is the same command, with three new options:

| Option | Meaning |
| --- | --- |
| `--target-host USER@HOST` | the machine to change |
| `--build-host USER@HOST` | the machine that builds. Without it: this one |
| `--ask-sudo-password` | ask for the password of `sudo` there, once, at the beginning |

There is no `sudo` before the command. Your own machine does not change. `course-01` read
the files and made the plan, then `course-02` downloaded and built.

From now on, `/etc/nixos` on `course-02` is not used any more. Nobody must edit it: the next
deploy would undo the work. The repository is the only truth.

## 4. Go back, from here

```console
$ nixos-rebuild switch --rollback --flake .#course-02 --target-host alice@course-02 --ask-sudo-password
…
Done. The new configuration is /nix/var/nix/profiles/system
$ ssh alice@course-02 tree --version
…tree: command not found
```

The other machine has its own generations, as always. Nothing travels: the old system is
still in its store. Then deploy again, to have `tree` back:

```console
$ nixos-rebuild switch --flake .#course-02 --target-host alice@course-02 --build-host alice@course-02 --ask-sudo-password
…
```

## 5. Do not lock yourself out

A rollback from here needs SSH. What if the change breaks SSH, or the network, or the
firewall? You have no screen on a server in another city.

Use what you know: `test` does not touch the boot menu, so a reboot brings back the last
good system. Build first, because the time also counts the build. Then ask for a reboot in
five minutes, **before** the change. If you are locked out, wait, and it repairs itself:

<!-- not tested: it reboots the machine if you do not cancel it -->

```console
$ nixos-rebuild build --flake .#course-02 --target-host alice@course-02 --build-host alice@course-02
$ ssh -t alice@course-02 sudo shutdown -r +5
$ nixos-rebuild test --flake .#course-02 --target-host alice@course-02 --build-host alice@course-02 --ask-sudo-password
$ ssh -t alice@course-02 sudo shutdown -c
```

The last command cancels the reboot. You can type it only if SSH still works: this is the
test. Then run `switch`, to keep the change. Do this for each change of the network, of the
firewall or of SSH. It does not help if the machine cannot boot: before such a change, check
that you can open the console of your provider. (A container does not come back after a
reboot: start it again with `task nixos:learn -- two`.)

## Break it

`course-02` is small. Let `course-01` do the work, and send only the result. Change
something, and remove `--build-host`:

```nix title="hosts/course-02/remote.nix (add after environment.systemPackages)"
  environment.etc."team".text = "web\n";
```

```console
$ nixos-rebuild switch --flake .#course-02 --target-host alice@course-02 --ask-sudo-password
…
error: cannot add path '/nix/store/…' because it lacks a signature by a trusted key
…
```

You know this error from [[dev/nix/closures-and-caches]]. The packages of `cache.nixos.org`
have a signature. What `course-01` built has none, and `course-02` refuses it from a normal
user such as `alice`. In step 3, there was no problem, because `course-02` built for itself.

The repair is a key for `course-01`. Make it, and tell `course-02` to trust it:

```console
$ nix key generate-secret --key-name course-01 > ~/deploy.key
$ chmod 600 ~/deploy.key
$ nix key convert-secret-to-public < ~/deploy.key > deploy.pub
```

```nix title="hosts/course-02/remote.nix (add after environment.systemPackages)"
  nix.settings.trusted-public-keys = [ (builtins.readFile ../../deploy.pub) ];
```

`course-02` must learn the key first, in the old way:

```console
$ git add .
$ nixos-rebuild switch --flake .#course-02 --target-host alice@course-02 --build-host alice@course-02 --ask-sudo-password
…
```

After that, build here, sign, and send:

```nix title="hosts/course-02/remote.nix (change environment.etc)"
  environment.etc."team".text = "web and mail\n";
```

```console
$ nixos-rebuild build --flake .#course-02
…
$ nix store sign -r -k ~/deploy.key ./result
…
$ nixos-rebuild switch --flake .#course-02 --target-host alice@course-02 --ask-sudo-password
…
copying … paths...
…
$ ssh alice@course-02 cat /etc/team
web and mail
$ git commit -q -a -m "Build course-02 here"
```

Only the paths that `course-02` does not have travelled. To sign everything without a
command, give the file to the daemon of `course-01`, with
`nix.settings.secret-key-files = [ "/etc/nix/deploy.key" ];`. The key must be a file of root,
and never in Git.

## Which way to choose?

| Way | Good for | What it costs |
| --- | --- | --- |
| `--build-host` = the target | one or two servers | the target needs memory and time |
| build here, and sign | many servers, or small ones | one key to protect |
| SSH as `root`, with a key | throwaway machines in a lab | who has the key has everything, with no name in the log |

The third one is what `lab.sh deploy` does in
[nix-lab](https://github.com/d3vs3c00ps/nix-lab): root may do everything, so it needs no
password and no signature. For a real server, keep `alice` and `sudo`.

And protect `course-01`. It now holds the keys of all the others, so it is as important as all
of them together.

On the internet, you will also find `trusted-users = [ "alice" ]`. It makes the error go
away, and it gives `alice` the power of root without a password. Use a key.

## If you see this

| Error | What to do |
| --- | --- |
| `lacks a signature by a trusted key` | Sign with `nix store sign`, or build on the target with `--build-host` |
| `Permission denied (publickey` | The target does not know your SSH key, or you wrote another user |
| `incorrect password attempt` | It is the password of `alice` on the **target**, not here |

<!-- check: nixos-rebuild build --flake .#course-02; p=$(nix-build --no-out-link -E '(import <nixpkgs> { }).writeText "x" "not signed"'); nix copy --to ssh://alice@course-02 $p => lacks a signature by a trusted key -->
<!-- check: ssh -o BatchMode=yes bob@course-02 true => Permission denied (publickey -->
<!-- check: LESSON_PASSWORD=wrong nixos-rebuild switch --flake .#course-02 --target-host alice@course-02 --build-host alice@course-02 --ask-sudo-password => incorrect password attempt -->

## Exercises

**1.** What would change on `course-02`, before you do it? Add `pkgs.htop` to its packages, and
look.

> [!tip]- Hint
> `nixos-rebuild` has an action `dry-activate`.

> [!example]- Solution
> ```nix title="hosts/course-02/remote.nix (change environment.systemPackages)"
>   environment.systemPackages = [
>     pkgs.tree
>     pkgs.htop
>   ];
> ```
>
> ```console
> $ nixos-rebuild dry-activate --flake .#course-02 --target-host alice@course-02 --build-host alice@course-02 --ask-sudo-password
> …
> ```
> It lists the services that would stop, restart or reload. For a package alone, there is
> almost nothing.

**2.** Which version of the configuration runs on `course-02`? Ask it from here.

> [!tip]- Hint
> `nixos-version --json`, over SSH. And the link `/run/current-system`.

> [!example]- Solution
> ```console
> $ ssh alice@course-02 readlink /run/current-system
> /nix/store/…-nixos-system-course-02-26.11.…
> $ nix eval --raw .#nixosConfigurations.course-02.config.system.build.toplevel
> …
> /nix/store/…-nixos-system-course-02-26.11.…
> ```
> If the two paths are the same, the machine runs exactly what your files say. Here they
> differ, because of exercise 1. Deploy, and compare again.

**3.** A colleague edited `/etc/nixos/configuration.nix` on `course-02` and ran
`nixos-rebuild switch` there. What happens at your next deploy?

> [!example]- Solution
> Your deploy wins: the change of your colleague disappears, without a message. The old
> system stays in the list of generations. To avoid this on real servers, delete `/etc/nixos`
> on the machines that you deploy to.

## Questions

1. Which machine reads the `.nix` files when you deploy?
2. Why did step 3 work without a signature?
3. You change the firewall of a server far away. What do you do first?

> [!success]- Answers
> 1. The one where you type the command.
> 2. `course-02` built its system itself. It received only the plan.
> 3. Ask for a reboot in five minutes, then use `test`, and not `switch`.

## Recap

| New | Meaning |
| --- | --- |
| `--target-host` | change another machine |
| `--build-host` | choose who builds |
| `--ask-sudo-password` | the password of `sudo` there |
| `nix store sign -r -k KEY PATH` | sign a closure |
| `shutdown -r +5`, then `test` | the way back if you lose SSH |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 38 of 43. Previous: [[linux/distributions/nixos/first-secret|Your first secret]]. Next: [[linux/distributions/nixos/several-hosts|One repository for all your machines]].
