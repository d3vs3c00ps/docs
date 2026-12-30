---
title: NixOS impermanence
description: An empty root filesystem at every boot, and a list of the few paths that stay - the configuration, what to keep, and how it goes wrong
tags: [linux, nixos, impermanence, filesystem]
type: howto
status: complete
---

# NixOS impermanence

NixOS makes one pattern practical: empty the root filesystem at every boot, and declare the
few paths that stay. Whatever survives a restart is then something you listed.

## The configuration

The [impermanence](https://github.com/nix-community/impermanence) module gives the option
`environment.persistence`. Add the flake as an input, and
`impermanence.nixosModules.impermanence` to the modules of the machine. Then:

```nix
{
  # Root on tmpfs, or rolled back to a blank btrfs subvolume at boot
  fileSystems."/" = {
    device = "none";
    fsType = "tmpfs";
    options = [ "defaults" "size=2G" "mode=755" ];
  };

  # The real disk. Both must be mounted before the system starts.
  fileSystems."/nix" = {
    device = "/dev/vg/nix";
    fsType = "ext4";
    neededForBoot = true;
  };
  fileSystems."/persist" = {
    device = "/dev/vg/persist";
    fsType = "ext4";
    neededForBoot = true;
  };

  environment.persistence."/persist" = {
    directories = [
      "/var/log"
      "/var/lib/nixos"
      "/var/lib/systemd/coredump"
      "/etc/NetworkManager/system-connections"
    ];
    files = [
      "/etc/machine-id"
      "/etc/ssh/ssh_host_ed25519_key"
      "/etc/ssh/ssh_host_ed25519_key.pub"
    ];
  };
}
```

`/etc`, `/var` and the rest of the root are in memory. The module links each path of the
list to its real place in `/persist`.

> [!warning] Forget `/nix` or `neededForBoot` and the machine does not boot
> The system itself is in `/nix`. On a root in memory, it is gone after a restart unless
> `/nix` is on a disk.

## What to keep

| Path | Without it |
| --- | --- |
| `/etc/ssh/ssh_host_ed25519_key` | the machine gets a new SSH identity at each boot, and [[linux/distributions/nixos/sops\|sops-nix]] cannot open its secrets |
| `/etc/machine-id` | each boot looks like a new machine, for example in the journal |
| `/var/lib/nixos` | users and groups can get other numbers, and lose their files |
| `/var/log` | no logs from before the restart |
| `/var/lib/NAME` | the data of a service: databases, certificates, uploads |
| `/home` | the files of the users |

> [!warning] Point sops-nix at the key in `/persist`
> It runs before the files are linked into `/etc`:
> `sops.age.sshKeyPaths = [ "/persist/etc/ssh/ssh_host_ed25519_key" ];`

## Is it worth it

State that nobody declared cannot build up, which is the logical end of the NixOS idea. The
price is real: forget one path, and its data is lost at the next restart. Before you turn it
on for a machine that has run for some time, list what changed outside the store, and copy
what you need to `/persist`. A [[linux/distributions/nixos/upgrades-and-data|backup]] is still
needed: `/persist` is one disk.

## Where to go next

- [[linux/distributions/nixos/disk-encryption]] — encrypt the disk under `/nix` and `/persist`
- [[linux/distributions/nixos/install-with-disko]] — declare the partitions
- [[linux/distributions/nixos/sops]] — secrets that need the host key

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].
