---
title: "Learn Nix and NixOS"
description: "A course for system administrators who do not write software: the Nix language, packages and NixOS machines, one small step at a time. Each lesson is tested. Start at the first one, and keep three pages near you: the glossary, the commands and, after part 3, the best practices."
tags: [nix]
type: moc
status: complete
---

<!-- generated-moc -->

# Learn Nix and NixOS

A course for system administrators who do not write software: the Nix language, packages and NixOS machines, one small step at a time. Each lesson is tested. Start at the first one, and keep three pages near you: the [[dev/nix/glossary|glossary]], the [[dev/nix/commands|commands]] and, after part 3, the [[dev/nix/best-practices|best practices]].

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

## Part 3: The language, on your machine

10. [[dev/nix/values|Values]]
11. [[dev/nix/names-and-strings|Names and texts]]
12. [[linux/distributions/nixos/split-configuration|Several files, in Git]]
13. [[dev/nix/functions|Functions]]
14. [[dev/nix/function-arguments|Arguments with names]]
15. [[linux/distributions/nixos/own-service|Your own service]]
16. [[dev/nix/transform-data|From one list to a whole configuration]]
17. [[dev/nix/files-and-laziness|Several files, and only what is needed]]
18. [[dev/nix/reading-errors|Read any Nix error]]
19. [[linux/distributions/nixos/module-system|How NixOS puts the files together]]
20. [[linux/distributions/nixos/write-a-module|Write your own module]]
21. [[linux/distributions/nixos/module-settings|Settings for any program]]

## Part 4: Fixed versions, and one place for everything

22. [[dev/nix/pinning|The same version everywhere]]
23. [[dev/nix/flakes|Flakes]]
24. [[linux/distributions/nixos/flake-configuration|Your machine as a flake]]
25. [[linux/distributions/nixos/upgrades-and-data|Upgrades and data]]
26. [[dev/nix/dev-shells|A shell for each project]]
27. [[linux/distributions/nixos/home-manager|Your home folder too]]
28. [[linux/distributions/nixos/workstation-apps|Programs that expect another Linux]]

## Part 5: Make packages

29. [[dev/nix/package-a-script|Package a script]]
30. [[dev/nix/first-derivation|What a package really is]]
31. [[dev/nix/package-from-source|Package a program from its source]]
32. [[dev/nix/package-a-go-program|Package a Go program]]
33. [[dev/nix/package-a-python-program|Package a Python program]]
34. [[dev/nix/package-a-binary|Package a program that is already built]]
35. [[dev/nix/change-a-package|Change a package of nixpkgs]]
36. [[dev/nix/closures-and-caches|Closures and binary caches]]

## Part 6: Run real servers

37. [[linux/distributions/nixos/first-secret|Your first secret]]
38. [[linux/distributions/nixos/deploy|Change another machine from here]]
39. [[linux/distributions/nixos/several-hosts|One repository for all your machines]]
40. [[linux/distributions/nixos/test-a-module|Test before you deploy]]
41. [[linux/distributions/nixos/ci-and-rollout|Check, then roll out]]
42. [[linux/distributions/nixos/install-with-disko|Install a machine from the repository]]
43. [[linux/distributions/nixos/capstone|Your turn, from zero to a server]]

## Reference notes

| Note | | What it covers |
| --- | --- | --- |
| [[dev/nix/best-practices\|Best practices for Nix files]] | reference | Twenty rules for Nix code that you can still read and trust in two years - what to avoid, what to write in its place, and which tool finds the mistake |
| [[dev/nix/commands\|Nix commands, old and new]] | reference | The nix-build and nix-shell commands beside the nix build and nix shell ones, by task, and which one to use |
| [[dev/nix/derivations\|Derivations]] | concept | The build recipe underneath everything — how a store path's hash is computed, the difference between evaluation and building, and what reproducibility actually means here |
| [[dev/nix/glossary\|Nix and NixOS glossary]] | reference | Every Nix word of the course in one or two sentences, with the lesson that explains it |
| [[dev/nix/language\|The Nix language]] | concept | Attribute sets, functions, laziness, let and with, the module system, and the syntax that trips everyone up |

Part of [[dev/index|Development]].
