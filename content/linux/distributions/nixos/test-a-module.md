---
title: Test before you deploy
description: Write a NixOS test that starts real machines in containers, checks your module from another machine, and runs in seconds
tags: [linux, nixos, course, modules, testing]
type: howto
status: complete
---

# Test before you deploy

At the end of this lesson, one command starts two small machines, checks that your module
works, and throws them away.

> [!info] Start point
> Your practice machine, as `alice`, with the flake `~/machine`. You can write a module,
> from [[linux/distributions/nixos/write-a-module]]. The second machine is not needed.
> Go back to a clean machine, then open the next box. Do not continue from another lesson:
> the files are different.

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

A build that succeeds proves that the files are good. It does not prove that the service
answers. You have seen it in this course: a closed firewall, a missing table, a page without
its password. Each time, the rebuild said `Done`.

So after each change you open the page, you look at the log, and you try the port. By hand,
on a real server, and one day you forget.

NixOS can do this check for you, on machines that live for ten seconds. The project itself
does it: more than a hundred of these tests must pass before each update that you receive.

## 1. The module to test

A web page, with the port open:

```nix title="web.nix"
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.roles.web;
in
{
  options.roles.web = {
    enable = lib.mkEnableOption "the web server of the team";

    text = lib.mkOption {
      type = lib.types.str;
      default = "Welcome";
      description = "The text of the first page.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.nginx.enable = true;
    services.nginx.virtualHosts.default.root = pkgs.writeTextDir "index.html" "${cfg.text}\n";
    networking.firewall.allowedTCPPorts = [ 80 ];
  };
}
```

Turn it on, on your own machine:

```nix title="configuration.nix (add after ./lab.nix)"
    ./web.nix
```

```nix title="configuration.nix (add after services.openssh.enable)"
  roles.web.enable = true;
```

## 2. Prepare Nix

The test machines will be **containers**: a system with its own services and its own network,
that uses the kernel of your machine. Nix starts them inside a build, and for this it needs
three settings:

```nix title="configuration.nix (change nix.settings.experimental-features = [)"
  nix.settings.auto-allocate-uids = true;
  nix.settings.extra-system-features = [ "uid-range" ];
  nix.settings.experimental-features = [
    "auto-allocate-uids"
    "cgroups"
```

```console
$ git add .
$ sudo nixos-rebuild switch --flake .
…
Done. The new configuration is /nix/store/…
```

(It removes about thirty users `nixbld`. This is normal: Nix now makes its users when it needs
them.) Copy the settings as they are. They let a build have its own users, as a whole system needs.

## 3. Write the test

```console
$ mkdir tests
```

```nix title="tests/web.nix"
{ pkgs }:

pkgs.testers.runNixOSTest {
  name = "web";

  containers.server = {
    imports = [ ../web.nix ];
    roles.web.enable = true;
    roles.web.text = "All good";
  };

  testScript = ''
    server.wait_for_unit("nginx.service")
    server.wait_for_open_port(80)
    server.succeed("curl -f http://localhost | grep 'All good'")
  '';
}
```

A test has two parts. `containers` describes machines, each one with a name and a normal
NixOS configuration. `testScript` is the list of what must be true.

The script is written in Python, but you need only a few lines. Each one begins with the name
of a machine:

| Line | Meaning |
| --- | --- |
| `server.wait_for_unit("X")` | wait until systemd says that `X` is active |
| `server.wait_for_open_port(80)` | wait until something listens. A service can be active a moment before |
| `server.wait_for_file("/PATH")` | wait until this file exists. Good for a service that writes a file and stops |
| `server.succeed("COMMAND")` | run this shell command. If it fails, the test fails |
| `server.fail("COMMAND")` | the opposite: this command must fail |

The word between `succeed(" ")` is the shell that you know.

## 4. Run it

A flake has an output for tests, `checks`:

```nix title="flake.nix"
{
  description = "My machines";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs =
    { nixpkgs, ... }:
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

      checks = forAll (pkgs: {
        web = import ./tests/web.nix { inherit pkgs; };
      });
    };
}
```

```console
$ git add .
$ nix flake check -L
…
…server: must succeed: curl -f http://localhost | grep 'All good'
…
…test script finished in …s
…
```

`nix flake check` builds everything in `checks` for your processor. `-L` shows the log. Read
it once: this is a whole NixOS that boots, with its own systemd, in some seconds.

Run it again:

```console
$ nix flake check
…
```

It is immediate. A test is a derivation, as a package: if nothing changed, the result is in
the store. Change one word in `web.nix`, and only then does it run again.

## 5. Look from outside

The first test asks the server about itself. A visitor comes from another machine. Add one:

```nix title="tests/web.nix"
{ pkgs }:

pkgs.testers.runNixOSTest {
  name = "web";

  containers.server = {
    imports = [ ../web.nix ];
    roles.web.enable = true;
    roles.web.text = "All good";
  };

  containers.client = { };

  testScript = ''
    start_all()
    server.wait_for_unit("nginx.service")
    server.wait_for_open_port(80)
    client.wait_for_unit("multi-user.target")

    with subtest("a visitor sees the page"):
        client.succeed("curl -f --max-time 5 http://server | grep 'All good'")

    with subtest("nothing else is open"):
        client.fail("curl --max-time 2 http://server:8080")
  '';
}
```

`client` is an empty NixOS. The two machines are on a private network, and know each other by
name. `start_all()` starts them together. `subtest` gives a title to a group of lines: you
find it in the log when something fails. The spaces at the beginning of these lines matter.

```console
$ nix flake check -L
…
…subtest: nothing else is open
…
```

## Break it

You clean the module, and you delete a line that looks useless:

```nix title="web.nix (remove)"
    networking.firewall.allowedTCPPorts = [ 80 ];
```

```console
$ nixos-rebuild build --flake .
…
Done. The new configuration is /nix/store/…
$ nix flake check -L
…
…RequestedAssertionFailed: command `curl -f --max-time 5 http://server | grep 'All good'` failed (exit code …)
…
```

The build says that all is well. The test says what a visitor would say. And with the first
form of the test, only on `server`, you would see nothing: `localhost` does not pass through
the firewall.

To read a failed test, look for the line with `!!!` or `RequestedAssertionFailed`. It gives
the command. Above it, `subtest` tells you what the command was for. Put the line back:

```nix title="web.nix (add after services.nginx.enable)"
    networking.firewall.allowedTCPPorts = [ 80 ];
```

```console
$ nix flake check
…
$ git add .
$ git commit -q -m "A web role, with its test"
```

## Containers or virtual machines?

In `runNixOSTest`, you can write `nodes` in place of `containers`. Each machine is then a
virtual machine:

| | `containers` | `nodes` |
| --- | --- | --- |
| Starts in | some seconds | half a minute |
| Needs | the settings of step 2 | `/dev/kvm`: a real machine, or a virtual one that allows it |
| Can test | services, ports, users, files | also the kernel, the boot, the disks, `sudo` |

Begin with containers. Most tests that you find in nixpkgs and in older pages use `nodes`,
and the script is the same.

## If you see this

| Error | What to do |
| --- | --- |
| `uid-range` | The settings of step 2 are missing on the machine that builds |
| `RequestedAssertionFailed` | A line of your test is not true. The message gives the command |
| `used when not defined` | In the script, a machine has a wrong name. Use the names of `containers` |

<!-- check: sed 's/All good"/All new"/' tests/web.nix > tests/new.nix; sudo nix-build --no-out-link --option system-features nixos-test -E 'import /home/alice/machine/tests/new.nix { pkgs = import <nixpkgs> { }; }' => uid-range -->
<!-- check: sed 's/All good.\")/All bad\x27")/' tests/web.nix > tests/bad.nix; nix-build --no-out-link -E 'import ./tests/bad.nix { pkgs = import <nixpkgs> { }; }' => RequestedAssertionFailed -->
<!-- check: sed 's/client.fail/visitor.fail/' tests/web.nix > tests/bad.nix; nix-build --no-out-link -E 'import ./tests/bad.nix { pkgs = import <nixpkgs> { }; }' => used when not defined -->

## Exercises

**1.** When the role is off, there must be no web server. Test it.

> [!tip]- Hint
> Add a third machine, that imports the module and does not turn it on.
> `systemctl is-active nginx` fails when the service does not run.

> [!example]- Solution
> ```nix title="tests/web.nix (add after containers.client)"
>   containers.other = {
>     imports = [ ../web.nix ];
>   };
> ```
>
> ```nix title="tests/web.nix (add after client.wait_for_unit)"
>
>     with subtest("the role is off by default"):
>         other.wait_for_unit("multi-user.target")
>         other.fail("systemctl is-active nginx")
> ```
>
> ```console
> $ nix flake check -L
> …
> …subtest: the role is off by default
> …
> ```

**2.** Your module has an option `text` with a special character, such as `&`. Does it
arrive as it is?

> [!example]- Solution
> ```nix title="tests/web.nix (change roles.web.text)"
>     roles.web.text = "All good & ready";
> ```
>
> ```console
> $ nix flake check -L
> …
> ```
> It passes, because the test looks for `All good` only. A test proves what it asks, and
> nothing more. Change the text after `grep` too.

**3.** Find the test of nginx in nixpkgs, and read what it checks.

> [!tip]- Hint
> The tests are in the folder `nixos/tests`, on GitHub.

> [!example]- Solution
> It is [nginx.nix](https://github.com/NixOS/nixpkgs/blob/nixos-26.11/nixos/tests/nginx.nix).
> You recognise `testScript`, `wait_for_unit` and `succeed`. When you do not know how to test a service, begin with the one of nixpkgs.

## Questions

1. The rebuild says `Done`. What do you know, and what do you not know?
2. Why is there a machine `client`?
3. You run the test again, and it takes no time. Why?

> [!success]- Answers
> 1. The files are good, and the services started. You do not know if a visitor sees the
>    page.
> 2. To pass through the network and the firewall, as a visitor does.
> 3. Nothing changed, so the result is already in the store.

## Recap

| New | Meaning |
| --- | --- |
| `pkgs.testers.runNixOSTest` | a test with whole NixOS machines |
| `containers`, `nodes` | the machines of the test: containers, or virtual machines |
| `testScript` | what must be true |
| `checks` | the output of a flake for tests |
| `nix flake check -L` | run them, with the log |

The reference is [[linux/distributions/nixos/testing]].

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 40 of 43. Previous: [[linux/distributions/nixos/several-hosts|One repository for all your machines]]. Next: [[linux/distributions/nixos/ci-and-rollout|Check, then roll out]].
