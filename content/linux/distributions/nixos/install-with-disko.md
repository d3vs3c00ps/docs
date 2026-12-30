---
title: Install a machine from the repository
description: Describe the disk with disko, install NixOS on an empty machine over SSH with nixos-anywhere, and bring a dead server back
tags: [linux, nixos, course, installation, disko]
type: howto
status: complete
---

# Install a machine from the repository

At the end of this lesson, you take an empty machine and one command, and two minutes later
it is the server that your repository describes.

> [!info] Start point
> **Two** practice machines, `course-01` and `course-02`. You work on the first one, as
> `alice`. The real install needs the virtual machines (way A of
> [[dev/nix/practice-setup]]). With the containers, you can do steps 1, 2 and "Break it", and
> read the rest. Go back to clean machines, then open the next box. Do not continue from
> another lesson: the files are different.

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

The disk of a server dies. You have the repository, and a backup of the data. But between an
empty machine and your repository, there is an evening of work: boot an installer, cut the
disk, format, mount, copy the files, install, and do not make a mistake at two in the
morning.

Only one thing is not in your files: the disk. Describe it too, and the whole install becomes
a command.

## 1. Keep what the machine needs

`course-02` will be erased. Copy the file with its address first, and make the key that will
open the new machine:

```console
$ mkdir -p hosts/course-02
$ scp -q -o StrictHostKeyChecking=accept-new alice@course-02:/etc/nixos/lab.nix hosts/course-02/
$ ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/id_ed25519
$ cp ~/.ssh/id_ed25519.pub alice.pub
```

(The password of `alice` is `alice`. If `ssh-keygen` says that the key already exists, answer
`n`, and keep it.)

## 2. Describe the disk

**disko** is a NixOS module that adds one option, `disko.devices`: the layout of the disks.

```nix title="disk.nix"
{
  disko.devices.disk.main = {
    type = "disk";
    device = "/dev/vda";
    content = {
      type = "gpt";
      partitions = {
        boot = {
          size = "512M";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };

        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };
}
```

Read it from the outside to the inside: a disk, with a partition table, with two partitions,
each one with a file system and the place where it is mounted. `EF00` is the type of the
partition that the machine reads at boot. `100%` means: all the rest.

> [!warning] The right disk
> disko **erases** `device`. On a real machine, never write `/dev/sda`: this name can move
> from one disk to another. Use a name from `/dev/disk/by-id/`, that holds the model and the
> serial number.

Now the machine, with the smallest configuration that lets you in again:

```nix title="hosts/course-02/default.nix"
{
  imports = [
    ../../disk.nix
    ./hardware-configuration.nix
    ./lab.nix
  ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  users.users.alice = {
    isNormalUser = true;
    extraGroups = [ "wheel" ]; # may use sudo
    initialPassword = "alice";
    openssh.authorizedKeys.keyFiles = [ ../../alice.pub ];
  };

  services.openssh.enable = true;
  services.openssh.settings.PasswordAuthentication = false;

  system.stateVersion = "26.11";
}
```

SSH accepts only your key: on the internet, robots try `alice` / `alice` in the first minutes.
On a real server, do not keep `initialPassword` either. Give `hashedPasswordFile` a secret of
sops, with `neededForUsers = true`: see [[linux/distributions/nixos/sops]].

```nix title="hosts/course-02/hardware-configuration.nix"
# The install replaces this file. On an Intel machine: x86_64-linux.
{
  nixpkgs.hostPlatform = "aarch64-linux";
}
```

```nix title="flake.nix"
{
  description = "My machines";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, disko, ... }:
    {
      nixosConfigurations.course-01 = nixpkgs.lib.nixosSystem {
        modules = [ ./configuration.nix ];
      };

      nixosConfigurations.course-02 = nixpkgs.lib.nixosSystem {
        modules = [
          disko.nixosModules.disko
          ./hosts/course-02
        ];
      };
    };
}
```

```console
$ git add .
$ nix flake lock
…
$ nix eval --json .#nixosConfigurations.course-02.config.fileSystems --apply builtins.attrNames
…
["/","/boot"]
$ git commit -q -m "Describe the disk of course-02"
```

You did not write `fileSystems`, and it is there. disko uses the same description two times:
to make the partitions during the install, and to tell the machine what to mount at each
boot. So the two agree on the day of the install. After that day, a change in `disk.nix`
does **not** change the disk.

## 3. An empty machine

The machine must run something that you can reach with SSH. With a provider, it is the
"rescue system", or any Linux that they installed. At home, it is the NixOS installer on a USB
stick, where you type `passwd` to open SSH.

In the lab, `lab.sh` starts an empty virtual machine on the installer. On the Mac, in the
folder `nix-lab`:

<!-- not tested: runs on your computer, not on the practice machine -->

```bash
./lab/lab.sh installer --force course-02
```

It erases `course-02`, and prints the address of the new one, such as `192.168.64.11`. This
installer accepts only the key of the lab. Give it the one of `alice`, from the same folder,
with the address that you see:

<!-- not tested: runs on your computer, not on the practice machine -->

```bash
./lab/lab.sh ssh course-01 cat /home/alice/.ssh/id_ed25519.pub |
  ssh -F secrets/ssh/config root@192.168.64.11 'mkdir -p .ssh; cat >> .ssh/authorized_keys'
```

Back on `course-01`:

<!-- not tested in a container: there is no empty machine -->

```console
$ target=192.168.64.11
$ ssh -o StrictHostKeyChecking=accept-new root@$target "lsblk; ls -d /sys/firmware/efi"
…
vda … 20G …
/sys/firmware/efi
```

Look at the disk: it has no partition. And its name is the one that you wrote in `disk.nix`.
The folder `/sys/firmware/efi` says that the machine starts with UEFI. Without it, the machine
is an old one, or a cheap virtual one, and this `disk.nix` with systemd-boot does not start it.

> [!warning] The next command asks no question
> Check the disk **and the address**. nixos-anywhere takes any Linux that it can reach as
> root. With a wrong address, it erases a server that works.

## 4. Install

<!-- not tested in a container: there is no empty machine -->

```console
$ nix run nixpkgs#nixos-anywhere -- --flake .#course-02 --generate-hardware-config nixos-generate-config ./hosts/course-02/hardware-configuration.nix --target-host root@$target
…
### Installing NixOS ###
…
### Done! ###
```

**nixos-anywhere** did all the work over SSH, in this order:

1. If the machine runs another Linux, it starts the installer from memory, in place of it.
2. It looks at the hardware, and writes `hardware-configuration.nix` in **your** repository.
3. It builds the system here. If there is an error, it stops, and nothing is erased.
4. It runs disko: the partitions, the file systems, the mounts.
5. It copies the system, installs it, and reboots.

Nobody typed anything on the machine. Wait half a minute, and go in:

<!-- not tested in a container: there is no empty machine -->

```console
$ sleep 30
$ ssh -o BatchMode=yes alice@course-02 hostname
…
…WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!…
…
```

SSH is right to stop you: it is a new machine, with a new host key. Here you know why.
Remove the old key, and try again:

<!-- not tested in a container: there is no empty machine -->

```console
$ ssh-keygen -R course-02
…
$ ssh -o StrictHostKeyChecking=accept-new alice@course-02 "hostname; findmnt -no SOURCE,FSTYPE /"
…
course-02
/dev/vda2 ext4
$ git add .
$ git commit -q -m "Install course-02"
```

From now on, it is a machine like the others: you change it with
`nixos-rebuild --target-host`, as in [[linux/distributions/nixos/deploy]]. nixos-anywhere is
only for the first day.

## 5. The day when a server dies

| You need | Where it is |
| --- | --- |
| the system | your repository, on another machine |
| the disk layout | `disk.nix`, in the repository |
| the hardware file | made again by nixos-anywhere |
| the secrets | in the repository, but encrypted for the **old** host key |
| your own `age` key, to encrypt them again | your password manager |
| the data | your backup |

Look at the line about the secrets. The new machine has a new host key, so sops cannot open its
secrets, as in "Break it" of [[linux/distributions/nixos/first-secret]]. Two ways:

- after the install, put the new key in `.sops.yaml`, run `sops updatekeys`, and deploy;
- or make the host key **before** the install, and give it to nixos-anywhere with
  `--extra-files`. The secrets then work at the first boot.
  [[linux/distributions/nixos/automated-install]] shows how.

And the only backup that counts is one that you have restored. Now that an install takes two
minutes, you can try it for real, on a spare machine, twice a year.

## Break it

You found an example on the internet, and added its line about the disk:

```nix title="hosts/course-02/default.nix (add after services.openssh.enable)"
  fileSystems."/".device = "/dev/disk/by-label/nixos";
```

```console
$ nixos-rebuild build --flake .#course-02
…
       error: The option `fileSystems."/".device' has conflicting definition values:
…
```

disko already gives this option. The same error comes when you use the
`hardware-configuration.nix` of a machine that was installed by hand: it has its own
`fileSystems`. Delete these lines, and keep only disko. This is why nixos-anywhere asks for a
hardware file **without** file systems.

```nix title="hosts/course-02/default.nix (remove)"
  fileSystems."/".device = "/dev/disk/by-label/nixos";
```

## If you see this

| Error | What to do |
| --- | --- |
| `has conflicting definition values` | `fileSystems` is written two times. Keep only disko |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | A machine that you installed again. If it is not, stop: somebody is perhaps between you and it |
| `does not provide attribute` | No machine has this name in the flake |

<!-- check: sed -i 's|^  services.openssh.enable = true;|&\n  fileSystems."/".device = "/dev/x";|' hosts/course-02/default.nix; nixos-rebuild build --flake .#course-02; git restore hosts/course-02/default.nix => has conflicting definition values -->
<!-- check: cp ~/.ssh/known_hosts /tmp/k; awk -v k="$(cut -d' ' -f1,2 ~/.ssh/id_ed25519.pub)" '/^course-02/ {print $1, k}' /tmp/k > ~/.ssh/known_hosts; ssh -o BatchMode=yes -o HostKeyAlgorithms=ssh-ed25519 alice@course-02 true; cp /tmp/k ~/.ssh/known_hosts => REMOTE HOST IDENTIFICATION HAS CHANGED -->
<!-- check: nixos-rebuild build --flake .#course-03 => does not provide attribute -->

## Exercises

**1.** Add 1 GB of swap, in its own partition. Do not install: read the result with
`nix eval`.

> [!tip]- Hint
> Read `config.swapDevices`, with `--apply "map (swap: swap.device)"`. The type of the content
> is `swap`. A partition with a size must come before the one with
> `100%`: disko does this alone.

> [!example]- Solution
> ```nix title="disk.nix (add in partitions = {)"
>         swap = {
>           size = "1G";
>           content.type = "swap";
>         };
>
> ```
>
> ```console
> $ nix eval --json .#nixosConfigurations.course-02.config.swapDevices --apply "map (swap: swap.device)"
> …
> ["/dev/disk/by-partlabel/disk-main-swap"]
> $ git restore disk.nix
> ```
> Never deploy such a change to a machine that is already installed: the configuration would
> speak about a partition that does not exist. disko makes partitions only at the install.

**2.** Which script would erase the disk? Find it, and read it without running it.

> [!tip]- Hint
> It is a package of the machine: `config.system.build.diskoScript`.

> [!example]- Solution
> ```console
> $ nix build .#nixosConfigurations.course-02.config.system.build.diskoScript
> …
> $ grep -c sgdisk result
> …
> ```
> It is a shell script, with the commands that you would type: `sgdisk`, `mkfs`, `mount`.

**3.** Read `modules/disk-vm.nix` and the function `cmd_install` in `lab/lab.sh`, in
[nix-lab](https://github.com/d3vs3c00ps/nix-lab). What do you recognise?

> [!example]- Solution
> The same layout, and the same command. `lab.sh install` does the steps 3 and 4 of this
> lesson, and `--extra-files` puts a host key that was made before, for the machines that
> have secrets.

## Questions

1. disko uses `disk.nix` at two moments. Which ones?
2. Why must the first configuration have your SSH key in it?
3. What does a reinstall not bring back?

> [!success]- Answers
> 1. At the install, to make the partitions. At each boot, to mount them.
> 2. It is the only way in. Without it, the machine is installed, and closed.
> 3. The data. And the secrets, until you give the new host key to sops.

## Recap

| New | Meaning |
| --- | --- |
| disko, `disko.devices` | the layout of the disks, as a NixOS option |
| `nixos-anywhere --flake .#NAME --target-host root@IP` | install a machine over SSH |
| `--generate-hardware-config` | write the hardware file in your repository |
| `ssh-keygen -R NAME` | forget the old host key of a machine |
| `/dev/disk/by-id/` | names of disks that do not move |

The reference is [[linux/distributions/nixos/automated-install]].

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 42 of 43. Previous: [[linux/distributions/nixos/ci-and-rollout|Check, then roll out]]. Next: [[linux/distributions/nixos/capstone|Your turn, from zero to a server]].
