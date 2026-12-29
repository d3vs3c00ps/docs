---
title: NixOS disk encryption
description: LUKS on NixOS — declarative initrd unlocking, TPM auto-unlock with systemd-cryptenroll, remote unlock over SSH, and impermanence
tags: [linux, nixos, luks, encryption, security, boot]
type: howto
status: complete
---

# NixOS disk encryption

The mechanism is ordinary LUKS: see [[security/boot-integrity/luks|LUKS]] for how it
works, and [[security/boot-integrity/tpm|TPM]] for how a chip can hold the key. What
differs on NixOS is the initrd, the small system that runs before the root disk is
mounted: NixOS **generates it from your configuration**, so you declare the unlocking.

## Installing onto an encrypted disk

> [!danger] These commands erase the disk
> Check the device name with `lsblk`, and practise in a virtual machine first.

```bash
# Partition: EFI system partition + one LUKS container
sudo parted /dev/nvme0n1 -- mklabel gpt
sudo parted /dev/nvme0n1 -- mkpart ESP fat32 1MiB 1GiB
sudo parted /dev/nvme0n1 -- set 1 esp on
sudo parted /dev/nvme0n1 -- mkpart primary 1GiB 100%

sudo mkfs.fat -F32 -n boot /dev/nvme0n1p1

sudo cryptsetup luksFormat \
  --type luks2 --cipher aes-xts-plain64 --key-size 512 \
  --hash sha512 --pbkdf argon2id \
  /dev/nvme0n1p2

sudo cryptsetup open /dev/nvme0n1p2 cryptroot
```

[[linux/storage/lvm|LVM]] inside the container, so swap and root share it:

```bash
sudo pvcreate /dev/mapper/cryptroot
sudo vgcreate vg /dev/mapper/cryptroot
sudo lvcreate -L 16G -n swap vg
sudo lvcreate -l 100%FREE -n root vg

sudo mkfs.ext4 -L nixos /dev/vg/root
sudo mkswap -L swap /dev/vg/swap
```

Mount the volumes and generate the hardware configuration:

```bash
sudo mount /dev/vg/root /mnt
sudo mount --mkdir -o umask=0077 /dev/nvme0n1p1 /mnt/boot
sudo swapon /dev/vg/swap
sudo nixos-generate-config --root /mnt
```

## The configuration

Add the LUKS device to `configuration.nix` yourself:

```nix
{
  boot.initrd.luks.devices."cryptroot" = {
    device = "/dev/disk/by-uuid/xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx";
    allowDiscards = true;
  };

  # Wait for the passphrase as long as needed, instead of failing after 90 seconds.
  fileSystems."/".options = [ "x-systemd.device-timeout=infinity" ];

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;
}
```

> [!warning] `nixos-generate-config` does not write the LUKS entry here
> It adds one only when the filesystem is directly on the LUKS container. With LVM in
> between, it finds a logical volume and stops there. Without the entry, the initrd
> never asks for the passphrase and the machine does not boot. Before you reboot:
>
> ```bash
> grep -r luks.devices /mnt/etc/nixos/
> ```

> [!important] Always reference the device by UUID
> `/dev/nvme0n1p2` is not stable across hardware changes or kernel versions. A
> configuration referring to a device name that has moved produces an unbootable
> system whose only symptom is the initrd failing to find the container.
>
> ```bash
> sudo blkid /dev/nvme0n1p2
> ```

`allowDiscards` passes TRIM through to the SSD, which improves wear levelling at the
cost of revealing which blocks are unused — a minor information leak that is
generally an acceptable trade.

## TPM auto-unlock

The TPM is a chip that can release a key only when the machine started in a known
state. `systemd-cryptenroll` stores a LUKS key in it:

```nix
{
  boot.initrd.luks.devices."cryptroot" = {
    device = "/dev/disk/by-uuid/...";
    crypttabExtraOpts = [ "tpm2-device=auto" ];
  };
}
```

Enrol the key against PCR 7, the TPM register that records the Secure Boot state, and
ask for a PIN:

```bash
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes /dev/nvme0n1p2
sudo systemd-cryptenroll --wipe-slot=tpm2 /dev/nvme0n1p2   # remove it, to enrol again
```

> [!warning] Without Secure Boot and a PIN, this protects little
> - **Secure Boot is off by default on NixOS.** PCR 7 then says only "Secure Boot is
>   off", which stays true when someone boots another system on the machine.
>   [Lanzaboote](https://github.com/nix-community/lanzaboote) adds Secure Boot to NixOS.
>   See [[security/boot-integrity/secure-boot|Secure Boot]].
> - **Without a PIN, a thief who has the whole machine can get the key**, even with
>   Secure Boot. They replace the encrypted partition with their own system: PCR 7 does
>   not change, so the TPM releases the key to that system.

> [!warning] Keep the passphrase slot, and expect to reseal
> TPM unlocking is a convenience layered on top of a passphrase, not a replacement.
> Anything that changes PCR 7 — a firmware `db` update, enrolling a MOK, toggling
> Secure Boot, a BIOS flash — makes the TPM refuse, and the passphrase is the only way
> back in.
>
> The 2026 Secure Boot certificate rollout (Microsoft's 2011 certificates expire in
> 2026) moves PCR 7 on every machine that receives the new `db`.
> [[security/boot-integrity/luks|LUKS]] has the procedure to enrol the key again.

## Remote unlock over SSH

For a headless server, an encrypted root means someone must be present at boot —
unless the initrd runs an SSH daemon:

```nix
{
  boot.initrd.network = {
    enable = true;
    ssh = {
      enable = true;
      port = 2222;
      authorizedKeys = [ "ssh-ed25519 AAAA... your.name@example.com" ];
      hostKeys = [ "/etc/secrets/initrd/ssh_host_ed25519_key" ];   # a string, not a path
    };
  };

  boot.initrd.availableKernelModules = [ "r8169" ];   # your NIC driver
  boot.kernelParams = [ "ip=dhcp" ];
}
```

Then, at boot:

```bash
ssh -p 2222 root@web-01
systemctl default     # in the initrd shell: asks for the passphrase, then boots
```

Generate the initrd host key separately, and keep it out of the store:

```bash
sudo mkdir -p /etc/secrets/initrd
sudo ssh-keygen -t ed25519 -N "" -f /etc/secrets/initrd/ssh_host_ed25519_key
```

> [!warning] A string, not a path
> With quotes, NixOS copies the file into the initrd when it installs the boot loader,
> and the key never enters `/nix/store`. Without quotes, `/etc/secrets/initrd/...` is a
> Nix path. A flake refuses it (`access to absolute path ... is forbidden in pure
> evaluation mode`), and Nix copies the file into the world-readable store as soon as
> the path is inserted into a text.

> [!danger] The initrd host key is a real host key, in a real initrd
> The initrd is on the **unencrypted** boot partition, so anything embedded in it is
> readable by anyone with physical access. That is acceptable for a host key — it
> authenticates the machine to you — and would not be for a passphrase or a decryption
> key.
>
> It is also a different key from the running system's, so your client will warn about
> a changed host key on port 2222 unless you give it its own `known_hosts` entry.

## Impermanence

A pattern NixOS makes uniquely practical: wipe the root filesystem on every boot, and
declare the few paths that persist.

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

Requires the [impermanence](https://github.com/nix-community/impermanence) module.

> [!warning] Forget `/nix` or `neededForBoot` and the machine does not boot
> The system itself is in `/nix`. On a root in memory, it is gone after a restart unless
> `/nix` is on a disk. If you use [[linux/distributions/nixos/sops|sops-nix]], point it
> at the key in `/persist/etc/ssh`: it runs before the files are linked into `/etc`.

The appeal is that undeclared state cannot accumulate — anything that survives a
reboot is something you listed. It is the logical end point of the NixOS argument, and
it is genuinely unforgiving: forget to persist something and you lose it on the next
boot, which is a real cost to weigh against the guarantee.

## Where to go next

- [[security/boot-integrity/luks]] — the mechanism, and the reseal procedure
- [[security/boot-integrity/tpm]] — PCRs and what moves them
- [[linux/distributions/nixos/hardening]] — the rest of the security configuration
- [[linux/storage/lvm]] — the volume layer inside the container

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].
