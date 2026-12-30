---
title: Check, then roll out
description: Check every machine with one command, run it in CI, and deploy to one server first with a script that goes back when the service does not answer
tags: [linux, nixos, course, cicd, deployment]
type: howto
status: complete
---

# Check, then roll out

At the end of this lesson, a bad change stops before your servers, or on the first one only,
and this one repairs itself.

> [!info] Start point
> **Two** practice machines, `course-01` and `course-02`, as in
> [[linux/distributions/nixos/deploy]]. You work on the first one, as `alice`. Go back to
> clean machines, then open the next box. Do not continue from another lesson: the files are
> different.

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
>
> Then add the second machine:
>
> ```console
> $ ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/id_ed25519
> $ ssh-copy-id -o StrictHostKeyChecking=accept-new alice@course-02
> …
> $ mkdir -p hosts/course-02
> $ scp -q "alice@course-02:/etc/nixos/*.nix" hosts/course-02/
> $ cp ~/.ssh/id_ed25519.pub alice.pub
> ```
>
> ```nix title="hosts/course-02/remote.nix"
> {
>   users.users.alice.openssh.authorizedKeys.keyFiles = [ ../../alice.pub ];
> }
> ```
>
> ```nix title="hosts/course-02/configuration.nix (add after ./lab.nix)"
>     ./remote.nix
> ```

## The problem

You have ten servers and one command that changes them. So a mistake also needs one command
to reach all of them. And you are now three people who change this repository.

Two questions, then. Who checks a change before it leaves? And if it is still bad, how many
servers does it break?

## 1. Give the second machine a duty

A web page, that you can check from outside:

```nix title="hosts/course-02/web.nix"
{ pkgs, ... }:

{
  services.nginx.enable = true;
  services.nginx.virtualHosts.default.root = pkgs.writeTextDir "index.html" "Welcome\n";
  networking.firewall.allowedTCPPorts = [ 80 ];
}
```

```nix title="hosts/course-02/configuration.nix (add after ./remote.nix)"
    ./web.nix
```

## 2. One command that checks everything

`nix flake check` runs what is in `checks`. Put every machine in it:

```nix title="flake.nix"
{
  description = "My machines";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { self, nixpkgs, ... }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      nixosConfigurations.course-01 = nixpkgs.lib.nixosSystem {
        modules = [ ./configuration.nix ];
      };

      nixosConfigurations.course-02 = nixpkgs.lib.nixosSystem {
        modules = [ ./hosts/course-02/configuration.nix ];
      };

      formatter = forAll (pkgs: pkgs.nixfmt-tree);

      checks = forAll (
        pkgs: builtins.mapAttrs (name: host: host.config.system.build.toplevel) self.nixosConfigurations
      );
    };
}
```

| New line | Meaning |
| --- | --- |
| `self` | this flake itself, to read its own outputs |
| `builtins.mapAttrs` | do the same thing to each attribute. Here: from a machine, take its whole system |
| `formatter` | the program behind `nix fmt`, that puts all your files in the same style |

```console
$ git add .
$ nix fmt
…
$ nix flake check
…
$ git add .
$ git commit -q -m "Check every machine"
```

It builds the two systems, whole. A typing mistake, an option that does not exist, a package
that is broken: you learn it here, for every machine, and none of them has changed. You can
add your tests of [[linux/distributions/nixos/test-a-module]] too: `//` joins two sets, so
write `// { web = import ./tests/web.nix { inherit pkgs; }; }` after the `mapAttrs`. (With Intel and
ARM machines in one repository, each kind must be checked on its own kind.)

## 3. Let another machine run it

People forget. A **CI** server (continuous integration) runs the command at each push, and
shows a red cross on the bad ones. The whole recipe is one command, so the file is short. For
GitHub:

<!-- not tested: it runs on GitHub -->

```yaml
# .github/workflows/check.yaml
name: check
on: [push, pull_request]

jobs:
  check:
    runs-on: ubuntu-24.04-arm # for an ARM machine. For Intel: ubuntu-24.04
    steps:
      - uses: actions/checkout@v7
      - uses: cachix/install-nix-action@v32
      - run: nix flake check -L
```

The file `.woodpecker.yaml` of [nix-lab](https://github.com/d3vs3c00ps/nix-lab) does the
same on a server of the lab. Whatever the CI server is, keep the logic in the flake. Then
you can run the same check on your own machine, before the push. If `checks` has tests with
`containers`, the CI server needs their Nix settings too: here, in `extra_nix_config`.

## 4. Deploy to one server first

The checks are good. Now the change goes to the servers, but not to all at once. The first
one is called the **canary**: if something is wrong, only this one suffers. After each
server, ask the only question that matters: does the service answer?

```bash title="rollout.sh"
#!/usr/bin/env bash
# Usage: ./rollout.sh HOST...   The first host is the canary.
set -euo pipefail
[ $# -gt 0 ] || { echo "Which hosts?" >&2; exit 1; }

deploy() {
  nixos-rebuild switch --flake ".#$1" --target-host "alice@$1" \
    --build-host "alice@$1" --ask-sudo-password
}

go_back() {
  ssh -t "alice@$1" "sudo sh -c 'nix-env -p /nix/var/nix/profiles/system --set $2 && $2/bin/switch-to-configuration switch'"
}

healthy() {
  sleep 2
  curl --fail --silent --show-error --max-time 5 --output /dev/null "http://$1"
}

for host in "$@"; do
  echo "=== $host"
  before=$(ssh "alice@$host" readlink -f /run/current-system)
  if deploy "$host" && healthy "$host"; then
    echo "=== $host is healthy"
  else
    echo "=== $host is not healthy: going back, and stopping here"
    go_back "$host" "$before"
    exit 1
  fi
done
```

It is a shell script that you can read. `deploy` is the command of the last lessons.
`healthy` opens the page from here, as a visitor. If the deploy fails, or if the page does
not come, the server goes back, and `exit 1` stops the loop: the next servers do not change.

Why not `--rollback`? It goes to the generation before, and that one can be bad too: think of
a bad change, then a bad repair. So the script writes down the system that runs **before** it
touches anything, and `go_back` puts this one back, with the two commands that
`nixos-rebuild` uses inside.

```console
$ chmod +x rollout.sh
$ ./rollout.sh course-02
=== course-02
…
=== course-02 is healthy
$ curl -s http://course-02
Welcome
$ git add .
$ git commit -q -m "Roll out with a check"
```

With more servers: `./rollout.sh web-01 web-02 web-03`. For each one, it asks for the password.
When this becomes too much, the tools at the end of this page can help.

## Break it

The mistake of the last lesson, again. It passes the build, so it passes `nix flake check`:

```nix title="hosts/course-02/web.nix"
{ pkgs, ... }:

{
  services.nginx.enable = true;
  services.nginx.virtualHosts.default.root =
    pkgs.writeTextDir "index.html" "Welcome to the new page\n";
}
```

```console
$ nix flake check
…
$ ./rollout.sh course-02
=== course-02
…
curl: (28) …
=== course-02 is not healthy: going back, and stopping here
…
$ curl -s http://course-02
Welcome
```

The old page is back. You only typed the password again, because the script asks for it
before it goes back: stay in front of your screen. The visitors lost some seconds, on one server.
Look at the message of `curl`: a time-out means that nobody answered, so think of the
firewall. `Connection refused` means that the port is open and no program listens.

Your repository still has the bad change. The machine and the repository are now different,
and this must not last. Undo the change there too:

```console
$ git restore hosts/course-02/web.nix
$ ./rollout.sh course-02
…
=== course-02 is healthy
```

## Push, or pull?

Here, one place **pushes** the changes. There is another way: each machine **pulls** the
repository, each night, and rebuilds itself:

<!-- not tested: it needs a repository on a server -->

```nix
{
  system.autoUpgrade = {
    enable = true;
    flake = "github:alice/machines";
    dates = "04:00";
  };
}
```

| | Push | Pull |
| --- | --- | --- |
| Who can change the servers | the machine with your SSH key | everybody who can push to the repository |
| A canary, a check, a way back | yes, in your script | no: each machine is alone |
| Machines behind a router, laptops | difficult | easy |

For servers, begin with push. Programs such as `deploy-rs` and `colmena` do what
`rollout.sh` does, for many machines at once. Now you know what they do inside.

## If you see this

| Error | What to do |
| --- | --- |
| `Connection timed out` | The firewall, or a wrong address |
| `Could not connect to server` | The machine answers, but no program listens on this port. Look at the service |
| `Could not resolve hostname` | A mistake in the name, or nobody knows this machine |

<!-- check: curl --max-time 3 http://course-02:8080 => Connection timed out -->
<!-- check: curl http://localhost:8080 => Could not connect to server -->
<!-- check: ./rollout.sh course-03 => Could not resolve hostname -->

## Exercises

**1.** The script must refuse to start if a change is not in a commit. Why is this a good
rule, and how do you write it?

> [!tip]- Hint
> `git status --porcelain` prints nothing when all is clean.

> [!example]- Solution
> ```bash title="rollout.sh (add after set -euo pipefail)"
>
> if [ -n "$(git status --porcelain)" ]; then
>   echo "Commit your changes first" >&2
>   exit 1
> fi
> ```
>
> ```console
> $ ./rollout.sh course-02
> Commit your changes first
> $ git commit -q -a -m "Refuse a dirty tree"
> ```
> With this rule, what runs on a server is always in the history. Push it too, so that
> somebody else can find it.

**2.** Run the checks before the first server, in the script.

> [!example]- Solution
> ```bash title="rollout.sh (add after # Usage:)"
> # Checks every machine before it changes one.
> ```
>
> ```bash title="rollout.sh (change for host in)"
> nix flake check
>
> for host in "$@"; do
> ```
>
> ```console
> $ git commit -q -a -m "Check first"
> $ ./rollout.sh course-02
> …
> === course-02 is healthy
> ```

**3.** Update nixpkgs each week, with the same safety. Write the list of the steps.

> [!example]- Solution
> 1. `nix flake update`, in a new branch.
> 2. Push: the CI server builds every machine with the new versions.
> 3. Read what changes, with `nix store diff-closures`, as in
>    [[linux/distributions/nixos/upgrades-and-data]].
> 4. Merge, then `./rollout.sh`, the canary first.
>
> A CI server can do the first two steps alone, on a timer.

## Questions

1. What does `nix flake check` prove here, and what does it not prove?
2. Why is the question of `healthy` asked from `course-01`, and not from the server?
3. After a rollback by the script, what must you still do?

> [!success]- Answers
> 1. Every machine can be built. Not that the services answer.
> 2. To see what a visitor sees, with the network and the firewall between.
> 3. Undo or repair the change in the repository.

## Recap

| New | Meaning |
| --- | --- |
| `checks` with every machine | build all of them, change none |
| `formatter`, `nix fmt` | one style for all the files |
| CI | a server that runs the checks at each push |
| canary | the first server, that takes the risk |
| `system.autoUpgrade` | each machine updates itself |

The reference is [[linux/distributions/nixos/gitops]].

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 41 of 43. Previous: [[linux/distributions/nixos/test-a-module|Test before you deploy]]. Next: [[linux/distributions/nixos/install-with-disko|Install a machine from the repository]].
