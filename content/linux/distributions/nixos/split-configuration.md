---
title: Several files, in Git
description: Split configuration.nix into one file for each subject, and keep the history of the machine in Git
tags: [linux, nixos, course, git]
type: howto
status: complete
---

# Several files, in Git

At the end of this lesson, your configuration is in small files, one for each subject, and
Git remembers each change.

> [!info] Start point
> Your practice machine, as `alice`, with the first `/etc/nixos`. You can add a service,
> from [[linux/distributions/nixos/first-service]].

## The problem

After six months, `configuration.nix` has 400 lines. The web server is on lines 80, 210
and 333. You want the same web server on a second machine: which lines do you copy?

And there is the question from the lesson about generations: what was the old value? NixOS
keeps the old **systems**, but not your old **files**.

## 1. Put the folder in Git

Install Git first, with its option:

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  programs.git.enable = true;
```

```console
$ sudo nixos-rebuild switch
…
```

Then make `/etc/nixos` a repository. Its files belong to root, so each `git` command needs
`sudo`:

```console
$ cd /etc/nixos
$ sudo git init -b main
Initialized empty Git repository in /etc/nixos/.git/
$ sudo git config user.name "Alice"
$ sudo git config user.email "alice@example.com"
$ sudo git add .
$ sudo git commit -m "First version"
[main (root-commit) …] First version
…
```

From now on, each good state of the machine is a commit. The habit is: change, rebuild,
check, commit.

> [!warning] Git never forgets
> Do not write a real password in these files. If it is in one commit, it stays in the
> history, also after you delete it.

## 2. One file for one subject

Put everything about the web server in one file:

```console
$ sudo mkdir -p /var/www/hello
$ echo "Hello" | sudo tee /var/www/hello/index.html
Hello
```

```nix title="/etc/nixos/web.nix"
{ pkgs, ... }:

{
  services.nginx = {
    enable = true;
    virtualHosts."course-01".root = "/var/www/hello";
  };

  networking.firewall.allowedTCPPorts = [ 80 ];
}
```

It has the same form as `configuration.nix`: a first line that ends with a colon, then one
attribute set. (A file that does not use `config` can leave it out of the first line.) Such a file is a **module**. The parts of NixOS that you have used, such as `sshd.nix`, are
modules too.

A file in `/etc/nixos` does nothing alone. Add it to `imports`:

```nix title="/etc/nixos/configuration.nix (add after ./lab.nix)"
    ./web.nix
```

```console
$ sudo nixos-rebuild switch
…
the following new units were started: nginx.service
…
$ curl -s http://localhost
Hello
```

`imports` is a list of paths. NixOS reads all the files, and makes one configuration from
them. For NixOS, it makes no difference if a line is in one file or in another.

Now the whole configuration of the web server is in `web.nix`. To copy it, you copy one
file. To remove it, you remove one line of `imports`.

## 3. The same option in two files

You want `tree`, to look at the folders of the site. This belongs to `web.nix`, but
`environment.systemPackages` is already in `configuration.nix`. Try it:

```nix title="/etc/nixos/web.nix (add after networking.firewall)"

  environment.systemPackages = [ pkgs.tree ];
```

```console
$ sudo nixos-rebuild switch
…
$ tree --version
tree v2.…
$ vim --version
VIM - Vi IMproved …
…
```

Both `tree` and `vim` are there. When several files set the same list, NixOS joins the
lists. It is the same for sets: each file can add its own users to `users.users`.

## 4. See what changed, and keep it

```console
$ sudo git status --short
 M configuration.nix
?? web.nix
$ sudo git diff
…
-…
…
```

`M` is a modified file, and `??` is a file that Git does not know yet. Do not forget to add
the new files:

```console
$ sudo git add .
$ sudo git commit -m "Add the web server"
…
$ sudo git log --oneline
… Add the web server
… First version
```

## 5. Go back, completely this time

A colleague removes the firewall line, and the site is down:

```nix title="/etc/nixos/web.nix (remove)"
  networking.firewall.allowedTCPPorts = [ 80 ];
```

```console
$ sudo nixos-rebuild switch
…
$ sudo git diff HEAD
…
-  networking.firewall.allowedTCPPorts = [ 80 ];
…
```

`HEAD` is the last commit. So `git diff HEAD` answers the question "what changed since it
worked?" (New files are not in it: `git status` shows them.) Take back the file of the last
commit, and rebuild:

```console
$ sudo git restore web.nix
$ sudo nixos-rebuild switch
…
$ sudo git status --short
```

No output: the files are those of the last commit. (If you already ran `git add` on the bad
file, use `sudo git restore --staged --worktree web.nix`.) Compare the two ways to go back:

| Command | Goes back | Use it when |
| --- | --- | --- |
| `nixos-rebuild switch --rollback` | the machine | it is broken now, and you need it in ten seconds |
| `git restore`, then `switch` | the files, then the machine | always, after the first one |

Git on the same disk is not a backup. On a real server, send the repository to another
machine with `git push`.

## Break it

Write the time zone in `web.nix` too, with another value:

```nix title="/etc/nixos/web.nix (add after networking.firewall)"

  time.timeZone = "UTC";
```

```console
$ sudo nixos-rebuild switch
…
       error: The option `time.timeZone' has conflicting definition values:
       - In `/etc/nixos/web.nix': "UTC"
       - In `/etc/nixos/configuration.nix': "Europe/Paris"
…
```

NixOS can join two lists. It cannot join two time zones, and it does not choose for you.
The message gives the two files and the two values. Keep the line in one place only:

```console
$ sudo git restore web.nix
$ sudo nixos-rebuild switch
…
```

With one big Ansible or shell script, the last line wins, and nobody sees it. Here, two
files that do not agree are an error. (The message also proposes `lib.mkForce`. The lesson
[[linux/distributions/nixos/module-system]] explains it.)

## If you see this

| Error | What to do |
| --- | --- |
| `has conflicting definition values` | Two files give different values. Read the two names, and keep one |
| `does not exist` | The name in `imports` is wrong, or the file is not there |
| `already defined` | The same option is twice in **one** file |
| `undefined variable 'web'` | In `imports`, write `./web.nix`, with `./` |
| `dubious ownership` | You ran `git` without `sudo` |

<!-- check: nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration '{ imports = [ { time.timeZone = "UTC"; } { time.timeZone = "CET"; } ]; }' -A config.time.timeZone => has conflicting definition values -->
<!-- check: nix-instantiate --eval '<nixpkgs/nixos>' --arg configuration '{ imports = [ /etc/nixos/wbe.nix ]; }' -A config.time.timeZone => does not exist -->
<!-- check: nix-instantiate --eval -E '{ time.timeZone = "UTC"; time.timeZone = "CET"; }' => already defined -->
<!-- check: nix-instantiate --eval --strict -E '{ imports = [ web.nix ]; }' => undefined variable 'web' -->
<!-- check: git status => dubious ownership -->

## Exercises

**1.** Move the user `alice` to a file `users.nix`. Check that nothing changed on the
machine, then commit.

> [!tip]- Hint
> Move the whole block `users.users.alice = { … };`. Then `sudo nixos-rebuild switch` must
> give the same store path as before.

> [!example]- Solution
> ```nix title="/etc/nixos/users.nix"
> { ... }:
>
> {
>   users.users.alice = {
>     isNormalUser = true;
>     extraGroups = [ "wheel" ]; # may use sudo
>     initialPassword = "alice";
>   };
> }
> ```
>
> ```nix title="/etc/nixos/configuration.nix (remove)"
>   users.users.alice = {
>     isNormalUser = true;
>     extraGroups = [ "wheel" ]; # may use sudo
>     initialPassword = "alice";
>   };
> ```
>
> ```nix title="/etc/nixos/configuration.nix (add after ./web.nix)"
>     ./users.nix
> ```
>
> ```console
> $ before=$(readlink /run/current-system)
> $ sudo nixos-rebuild switch
> …
> $ [ "$before" = "$(readlink /run/current-system)" ] && echo same
> same
> $ sudo git add .
> $ sudo git commit -m "Move the users to their own file"
> …
> ```
> You moved lines, and the machine is the same. Check that the block is no longer in
> `configuration.nix`: two equal values are not a conflict, so NixOS would not tell you.

**2.** Turn off the web server without deleting `web.nix`.

> [!tip]- Hint
> A line that begins with `#` is a comment.

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (change ./web.nix)"
>     # ./web.nix
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ systemctl is-active nginx
> inactive
> ```

**3.** What did the commit "Add the web server" change? Ask Git.

> [!tip]- Hint
> `git show NUMBER --stat`, with the number from `git log`. `HEAD~1` also works: it is the
> commit before the last one.

> [!example]- Solution
> ```console
> $ sudo git log --oneline
> …
> $ sudo git show HEAD~1 --stat
> …
>  configuration.nix | …
>  web.nix           | …
> …
> ```

## Questions

1. You wrote `mail.nix`, and nothing happens on the machine. What did you forget?
2. Two files set `networking.firewall.allowedTCPPorts`. Is it an error?
3. After a `--rollback`, how do you know which line was wrong?

> [!success]- Answers
> 1. To add it to `imports`, or to rebuild.
> 2. No. They are lists, and NixOS joins them.
> 3. `sudo git diff HEAD` shows what changed since the last commit.

## Recap

| New | Meaning |
| --- | --- |
| module | a file with a part of the configuration |
| `imports = [ ./web.nix ];` | the other files that belong to the configuration |
| lists and sets in several files | NixOS joins them |
| conflicting definitions | two different values where only one is possible |
| change, rebuild, check, commit | the habit |
| `git diff HEAD` | what changed since the last commit |
| `git restore FILE` | take back the file of the last commit |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 12 of 36. Previous: [[dev/nix/names-and-strings|Names and texts]]. Next: [[dev/nix/functions|Functions]].
