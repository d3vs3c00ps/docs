---
title: Users and SSH keys
description: Create users, log in with an SSH key, turn off passwords over SSH without locking yourself out, and remove a user
tags: [linux, nixos, course, ssh, security]
type: howto
status: complete
---

# Users and SSH keys

At the end of this lesson, the users of your machine and their SSH keys are in the
configuration, and nobody can log in over SSH with a password.

> [!info] Start point
> Your practice machine, as `alice`, in its clean state. You can change
> `configuration.nix`, rebuild, and go back, from
> [[linux/distributions/nixos/generations]].

## The problem

A colleague leaves the company. Is their account still on the servers? On which ones? Is
their key still in an `authorized_keys` file that nobody reads? With `useradd` and
`ssh-copy-id`, the only way to know is to look at each server.

On NixOS, a user is a few lines in the configuration. Remove the lines, and nobody can log
in with this account any more.

## 1. Look at your own user

```console
$ grep -A 4 users.users /etc/nixos/configuration.nix
  users.users.alice = {
    isNormalUser = true;
    extraGroups = [ "wheel" ]; # may use sudo
    initialPassword = "alice";
  };
```

| Option | Meaning |
| --- | --- |
| `isNormalUser = true;` | a person: with a home folder and a shell |
| `extraGroups` | more groups. The group `wheel` may use `sudo` |
| `initialPassword` | the password when the user is **created**, and never after |

If you change `initialPassword` now, nothing happens: `alice` already exists. To change a
password, use `passwd`, as everywhere.

> [!warning] This password is not a secret
> Everybody on the machine can read the configuration and the store. Use `initialPassword`
> only on a practice machine. For real ones, use keys. A later lesson keeps secrets.

## 2. Add a colleague

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"

  users.users.bob = {
    isNormalUser = true;
    description = "Bob, web team";
  };
```

```console
$ sudo nixos-rebuild switch
…
$ id bob
uid=1001(bob) gid=100(users) groups=100(users)
$ sudo passwd --status bob
bob L …
```

`L` means **locked**: Bob has no password, so nobody can log in as Bob with one. He is
not in `wheel`, so he cannot use `sudo`.

## 3. Log in with a key

Make a key for `alice`. Where you make it depends on where you practise:

- **Container**: on the practice machine, as below.
- **Virtual machine**: on your own computer. If you have a key there already, use it. Send
  the public part with
  `scp ~/.ssh/id_ed25519.pub alice@192.168.64.40:alice.pub`, and skip the next two
  commands.

```console
$ ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/id_ed25519
$ cp ~/.ssh/id_ed25519.pub ~/alice.pub
```

`-N ""` makes a key without a passphrase. Do that only for practice.

Put the public key next to the configuration, and give it to the user. Check that the name
ends with `.pub`: the other file is the private key, and it must stay secret.

```console
$ sudo cp ~/alice.pub /etc/nixos/alice.pub
```

```nix title="/etc/nixos/configuration.nix (add in users.users.alice)"
    openssh.authorizedKeys.keyFiles = [ ./alice.pub ];
```

`./alice.pub` has no quotes. It is a **path**, a kind of value for files: `./` means "in
the same folder as this file".

```console
$ sudo nixos-rebuild switch
…
```

Try it. In the container, connect the machine to itself:

```console
$ ssh -o StrictHostKeyChecking=accept-new alice@localhost whoami
…
alice
```

With the virtual machine, open a **second terminal** on your computer, and run
`ssh alice@192.168.64.40`. It must log you in without the password `alice`. Do not go on
before this works.

## 4. Turn off passwords over SSH

Robots try passwords on every public SSH server, all day. With keys only, there is no
password to guess.

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  services.openssh.settings.PasswordAuthentication = false;
```

> [!warning] Keep one session open
> If your key does not work, this change locks you out. Keep the session where you type,
> and test from another one. If it fails, use `sudo nixos-rebuild switch --rollback`. (In
> the container you are safe: you do not enter it with SSH.)

```console
$ sudo nixos-rebuild switch
…
restarting the following units: sshd.service
…
```

Your key still works. Now try without it, as a robot would:

```console
$ ssh alice@localhost whoami
alice
$ ssh -o PubkeyAuthentication=no alice@localhost whoami
alice@localhost: Permission denied (publickey…).
```

With the virtual machine, run the same two commands on your computer, with `192.168.64.40`
in place of `localhost`.

`sudo` still asks for the password of `alice`. This change is only for SSH.

## 5. Remove a user

Bob leaves. Delete his lines:

```nix title="/etc/nixos/configuration.nix (remove)"
  users.users.bob = {
    isNormalUser = true;
    description = "Bob, web team";
  };
```

```console
$ sudo nixos-rebuild switch
…
$ id bob
id: ‘bob’: no such user
$ ls -ld /home/bob
drwx------ … 1001 users … /home/bob
```

The account is gone, with its password. Three things are left:

- **His files.** The owner is now a number, 1001. Keep them or delete them, but decide.
- **What he still runs.** An SSH session that was open stays open. Stop everything with his
  number: `sudo pkill -KILL -u 1001`.
- **Keys he added elsewhere**, in `~/.ssh/authorized_keys` of another user. NixOS does not
  know them.

Never remove the user you are logged in with. A rollback would bring the user back, but not
the password.

## Break it

Add a user with the shortest description possible:

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  users.users.carol = { };
```

```console
$ sudo nixos-rebuild switch
…
       Failed assertions:
       - Exactly one of users.users.carol.isSystemUser and users.users.carol.isNormalUser must be set.
…
```

The names and the types are right, so this is a new kind of error. An **assertion** is a
rule written by the people who made the module, with a message for you. Such messages are
the easiest to read in Nix: they say what to do. Here there are two, and one repair is
enough for both. Is `carol` a person, or an account for a
service? She is a person:

```nix title="/etc/nixos/configuration.nix (change users.users.carol)"
  users.users.carol.isNormalUser = true;
```

```console
$ sudo nixos-rebuild switch
…
$ id carol
uid=…(carol) gid=100(users) groups=100(users)
```

`users.users.carol.isNormalUser = true;` is a short way to write a set with one attribute
in it.

## If you see this

| Error | What to do |
| --- | --- |
| `Failed assertions` | Read the lines after it, one by one: each says what is wrong |
| `Permission denied (publickey` | SSH refused your key. Is it the right public key, for the right user? Did you rebuild? |
| `alice.pub' does not exist` | The key is not in `/etc/nixos`. Copy it there with `sudo cp` |
| `is not in the sudoers file` | This user is not in the group `wheel` |

<!-- check: cd /tmp && sed '/services.openssh.enable/a users.users.dave = { };' /etc/nixos/configuration.nix | sed 's,\./,/etc/nixos/,' > t.nix && nixos-rebuild build -I nixos-config=t.nix; cd => Failed assertions -->
<!-- check: ssh -o BatchMode=yes carol@localhost true => Permission denied (publickey -->
<!-- check: cd /tmp && sed 's,\./alice.pub,/etc/nixos/none/alice.pub,; s,\./,/etc/nixos/,' /etc/nixos/configuration.nix > t.nix && nixos-rebuild build -I nixos-config=t.nix; cd => alice.pub' does not exist -->
<!-- check: echo carol:carol | sudo chpasswd; sudo -u carol sh -c 'echo carol | sudo -S true'; sudo passwd -q -l carol => is not in the sudoers file -->

## Exercises

**1.** Carol also manages the server. Let her use `sudo`. (She will need a password too:
`sudo passwd carol`.)

> [!tip]- Hint
> Look at the lines of `alice`. You can add a second line that begins with
> `users.users.carol`.

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (add after users.users.carol)"
>   users.users.carol.extraGroups = [ "wheel" ];
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ id carol
> uid=…(carol) gid=100(users) groups=100(users),1(wheel)
> ```

**2.** Create a user with the classic command, `sudo useradd dave`, then rebuild. Is `dave`
still there?

> [!example]- Solution
> ```console
> $ sudo useradd dave
> $ sudo nixos-rebuild switch
> …
> $ id dave
> uid=…(dave) …
> ```
> Yes. NixOS removes the users that it created itself, and leaves the others alone. With
> `users.mutableUsers = false;`, each rebuild would also remove `dave`, and put back the
> passwords of the configuration. For `alice`, that is the password `alice`.

**3.** Where does NixOS write the keys that you give to `alice`?

> [!tip]- Hint
> It is not in `/home/alice`. Look for a folder with `authorized_keys` in its name, in
> `/etc/ssh`.

> [!example]- Solution
> ```console
> $ cat /etc/ssh/authorized_keys.d/alice
> ssh-ed25519 …
> ```
> A file `~/.ssh/authorized_keys` works too. So a user can add a key that the
> configuration does not show.

## Questions

1. You change `initialPassword` and rebuild. The old password still works. Why?
2. What do you check before you turn off passwords over SSH?
3. You remove a user from the configuration. What stays on the machine?

> [!success]- Answers
> 1. It is used only when the user is created. Use `passwd`.
> 2. That you can log in with your key, from a second session.
> 3. Their files, and the programs they still run, until you stop them.

## Recap

| New | Meaning |
| --- | --- |
| `users.users.NAME` | a user |
| `isNormalUser` | a person, with a home folder and a shell |
| `extraGroups = [ "wheel" ];` | may use `sudo` |
| `openssh.authorizedKeys.keyFiles` | the public keys that can log in |
| `./alice.pub` | a path: a file next to this one, without quotes |
| assertion | a rule of a module, with a message when you break it |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 8 of 28. Previous: [[linux/distributions/nixos/first-service|Your first service]]. Next: [[linux/distributions/nixos/keep-it-running|Keep the machine running]].
