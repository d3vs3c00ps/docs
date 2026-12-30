---
title: "NixOS"
description: "A distribution built from a declarative configuration by a purely functional package manager — atomic upgrades, real rollback, and an honest account of what you give up for them."
tags: [nixos]
type: moc
status: complete
---

<!-- generated-moc -->

# NixOS

A distribution built from a declarative configuration by a purely functional package manager — atomic upgrades, real rollback, and an honest account of what you give up for them.

## Course lessons

In reading order. The whole course is in [[dev/nix/index|Learn Nix and NixOS]].

| Note | | What it covers |
| --- | --- | --- |
| [[linux/distributions/nixos/first-configuration\|Your first configuration]] | how-to | Read configuration.nix, add a program, change a setting, and understand what nixos-rebuild switch does |
| [[linux/distributions/nixos/generations\|Go back to an older system]] | how-to | List the generations of a NixOS machine, try a change without risk, and return to the system that worked |
| [[linux/distributions/nixos/find-packages-and-options\|Find packages and options]] | how-to | Search the packages and options of NixOS, ask your machine for the value of an option, and choose between a package and a module |
| [[linux/distributions/nixos/first-service\|Your first service]] | how-to | Run a web server on NixOS, open the firewall, find its logs and files, and read a type error |
| [[linux/distributions/nixos/users-and-ssh\|Users and SSH keys]] | how-to | Create users, log in with an SSH key, turn off passwords over SSH without locking yourself out, and remove a user |
| [[linux/distributions/nixos/keep-it-running\|Keep the machine running]] | how-to | Install security updates, free the disk without losing the way back, and know what to do when a new release arrives |
| [[linux/distributions/nixos/split-configuration\|Several files, in Git]] | how-to | Split configuration.nix into one file for each subject, and keep the history of the machine in Git |
| [[linux/distributions/nixos/own-service\|Your own service]] | how-to | Turn a script into a systemd service and a timer from the NixOS configuration, and fix the command-not-found trap |
| [[linux/distributions/nixos/module-system\|How NixOS puts the files together]] | how-to | Look inside a running configuration, find who sets an option, and use mkDefault, mkForce and mkIf |
| [[linux/distributions/nixos/write-a-module\|Write your own module]] | how-to | Turn your service into a module with options, types, defaults and an assertion, so that another machine turns it on with one line |
| [[linux/distributions/nixos/module-settings\|Settings for any program]] | how-to | Use the settings option of NixOS modules, generate JSON, TOML and INI files from Nix, and let the build check them |
| [[linux/distributions/nixos/flake-configuration\|Your machine as a flake]] | how-to | Move /etc/nixos to a flake in your home folder, rebuild from it, and keep one repository for all your machines |
| [[linux/distributions/nixos/upgrades-and-data\|Upgrades and data]] | how-to | Update a flake machine, see what changes before you accept it, and move a PostgreSQL database to a new version without losing it |
| [[linux/distributions/nixos/home-manager\|Your home folder too]] | how-to | Describe your shell, Git and editor settings with home-manager, inside the flake of the machine |
| [[linux/distributions/nixos/workstation-apps\|Programs that expect another Linux]] | how-to | Why a downloaded program does not start on NixOS, and the four ways to run it - package, nix-ld, FHS shell and Flatpak |
| [[linux/distributions/nixos/first-secret\|Your first secret]] | how-to | See how a password leaks into the store, then keep it encrypted in Git with sops-nix and give it to one service only |
| [[linux/distributions/nixos/deploy\|Change another machine from here]] | how-to | Deploy NixOS to a second machine over SSH with nixos-rebuild, sign what you send, roll back from afar, and avoid a lockout |
| [[linux/distributions/nixos/several-hosts\|One repository for all your machines]] | how-to | Organise a flake for several machines with a folder for each host, shared modules, and a function that builds them all |
| [[linux/distributions/nixos/test-a-module\|Test before you deploy]] | how-to | Write a NixOS test that starts real machines in containers, checks your module from another machine, and runs in seconds |
| [[linux/distributions/nixos/ci-and-rollout\|Check, then roll out]] | how-to | Check every machine with one command, run it in CI, and deploy to one server first with a script that goes back when the service does not answer |
| [[linux/distributions/nixos/install-with-disko\|Install a machine from the repository]] | how-to | Describe the disk with disko, install NixOS on an empty machine over SSH with nixos-anywhere, and bring a dead server back |
| [[linux/distributions/nixos/capstone\|Your turn, from zero to a server]] | how-to | The final project of the course - package a script, write its module, test it, give it a secret, and deploy it to a second machine |

## Reference notes

| Note | | What it covers |
| --- | --- | --- |
| [[linux/distributions/nixos/automated-install\|Automated NixOS install]] | how-to | The NixOS answer to Kickstart and preseed — an installer ISO that installs a fixed system with no questions, and nixos-anywhere over SSH |
| [[linux/distributions/nixos/basics\|NixOS basics]] | how-to | Installing, the rebuild commands and what each does, channels versus flakes, garbage collection, and finding options and packages |
| [[linux/distributions/nixos/disk-encryption\|NixOS disk encryption]] | how-to | LUKS on NixOS — declarative initrd unlocking, TPM auto-unlock with systemd-cryptenroll, and remote unlock over SSH |
| [[linux/distributions/nixos/gitops\|NixOS with GitOps]] | how-to | A configuration repository as the source of truth — repository layout, CI that builds every host, staged rollout, and binary caches |
| [[linux/distributions/nixos/hardening\|NixOS hardening]] | reference | What the declarative model gives you for free, systemd sandboxing, kernel and network hardening, AppArmor, auditing, and where the store's readability bites |
| [[linux/distributions/nixos/impermanence\|NixOS impermanence]] | how-to | An empty root filesystem at every boot, and a list of the few paths that stay - the configuration, what to keep, and how it goes wrong |
| [[linux/distributions/nixos/introduction\|What NixOS is]] | concept | A distribution built on a purely functional package manager — the store, atomic generations, and what you give up in exchange |
| [[linux/distributions/nixos/server\|NixOS as a server]] | how-to | Service modules, secrets that must not go in the store, deployment tooling, and building a system image |
| [[linux/distributions/nixos/sops\|Secrets with sops-nix]] | how-to | Encrypted secrets in the configuration repository — age keys derived from SSH keys, decryption at activation into /run/secrets, and what the host key being the root of trust implies |
| [[linux/distributions/nixos/testing\|Testing NixOS configurations]] | how-to | Checking a configuration before it reaches a machine — build and dry-activate, throwaway VMs with build-vm, automated NixOS VM tests in nix flake check, and building ISO and disk images |
| [[linux/distributions/nixos/workstation\|NixOS as a workstation]] | how-to | Desktop environments, home-manager for user configuration, per-project dev shells, and running binaries that expect a normal filesystem |

Part of [[linux/distributions/index|Distributions]].
