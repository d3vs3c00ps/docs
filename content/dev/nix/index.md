---
title: "Learn Nix and NixOS"
description: "A course for system administrators who do not write software: the Nix language, packages and NixOS machines, one small step at a time. Each lesson is tested. Start at the first one."
tags: [nix]
type: moc
status: complete
---

<!-- generated-moc -->

# Learn Nix and NixOS

A course for system administrators who do not write software: the Nix language, packages and NixOS machines, one small step at a time. Each lesson is tested. Start at the first one.

## Part 1: First steps

1. [[dev/nix/practice-setup|Set up your practice machine]]
2. [[dev/nix/first-steps|First steps with Nix]]
3. [[dev/nix/store|The store]]

## Part 2: Your first machine

4. [[linux/distributions/nixos/first-configuration|Your first configuration]]
5. [[linux/distributions/nixos/generations|Go back to an older system]]
6. [[linux/distributions/nixos/find-packages-and-options|Find packages and options]]
7. [[linux/distributions/nixos/first-service|Your first service]]
8. [[linux/distributions/nixos/users-and-ssh|Users and SSH keys]]
9. [[linux/distributions/nixos/keep-it-running|Keep the machine running]]

## Reference notes

| Note | | What it covers |
| --- | --- | --- |
| [[dev/nix/derivations\|Derivations]] | concept | The build recipe underneath everything — how a store path's hash is computed, the difference between evaluation and building, and what reproducibility actually means here |
| [[dev/nix/language\|The Nix language]] | concept | Attribute sets, functions, laziness, let and with, the module system, and the syntax that trips everyone up |

Part of [[dev/index|Development]].
