---
title: Your turn, from zero to a server
description: The final project of the course - package a script, write its module, test it, give it a secret, and deploy it to a second machine
tags: [linux, nixos, course, modules, deployment]
type: howto
status: complete
---

# Your turn, from zero to a server

This page does not show you what to type. It says what the team wants, how to check it, and
where you learned it. The solutions are folded. Try for some time before you open one: this
is where you learn the most.

> [!info] Start point
> **Two** practice machines, clean, `course-01` and `course-02`, as in
> [[linux/distributions/nixos/deploy]]. You work on the first one, as `alice`. Take your
> time: two or three hours, or several evenings.

## The problem

Your team has servers, and nobody knows when a disk is full. You must make a web page, on
each server, that shows the use of its disks:

- the page is made again every five minutes;
- it asks for a password, that is in clear neither in Git nor in the store;
- a colleague can turn it on for another server with a few lines;
- a test proves that it works, before any server changes;
- all of it is in one Git repository.

At the end, the repository has this form:

<!-- not tested: a drawing of the folders -->

```text
flake.nix
alice.pub
.sops.yaml
packages/disk-report.nix  packages/disk-report.sh
modules/disk-report.nix
tests/disk-report.nix
secrets/course-02.yaml
hosts/course-02/
```

## 1. A repository, and a machine in it

Turn on Git, flakes and the settings for the tests on `course-01`. Make a new repository
`~/team`. Put `course-02` in it, with your SSH key.
`course-01` keeps its own `/etc/nixos`, and is not in the repository.

**Check:** `nix flake check` finds no error.

**Where:** [[linux/distributions/nixos/deploy]], [[linux/distributions/nixos/test-a-module]].

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
>   programs.git.enable = true;
>   nix.settings = {
>     auto-allocate-uids = true;
>     extra-system-features = [ "uid-range" ];
>     experimental-features = [
>       "nix-command"
>       "flakes"
>       "auto-allocate-uids"
>       "cgroups"
>     ];
>   };
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ mkdir ~/team
> $ cd ~/team
> $ git init -q -b main
> $ git config user.name "Alice"
> $ git config user.email "alice@example.com"
> $ echo result > .gitignore
> $ mkdir -p hosts/course-02 modules packages tests secrets
> $ ssh-keygen -q -t ed25519 -N "" -f ~/.ssh/id_ed25519
> $ ssh-copy-id -o StrictHostKeyChecking=accept-new alice@course-02
> …
> $ scp -q "alice@course-02:/etc/nixos/*.nix" hosts/course-02/
> $ cp ~/.ssh/id_ed25519.pub alice.pub
> ```
>
> ```nix title="hosts/course-02/default.nix"
> {
>   imports = [ ./configuration.nix ];
>
>   users.users.alice.openssh.authorizedKeys.keyFiles = [ ../../alice.pub ];
> }
> ```
>
> ```nix title="flake.nix"
> {
>   description = "The servers of the team";
>
>   inputs = {
>     nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
>     sops-nix = {
>       url = "github:Mic92/sops-nix";
>       inputs.nixpkgs.follows = "nixpkgs";
>     };
>   };
>
>   outputs =
>     { nixpkgs, sops-nix, ... }:
>     let
>       mkHost =
>         name:
>         nixpkgs.lib.nixosSystem {
>           modules = [
>             sops-nix.nixosModules.sops
>             ./hosts/${name}
>           ];
>         };
>     in
>     {
>       nixosConfigurations.course-02 = mkHost "course-02";
>     };
> }
> ```
>
> ```console
> $ git add .
> $ nix flake check
> …
> $ git add .
> $ git commit -q -m "Add course-02"
> ```

## 2. The script, as a package

Write `disk-report FILE DISK…`. It writes an HTML page in `FILE`, with the name of the
machine, the date, and the result of `df -h` for each disk. Make a package of it, that brings
its own tools, and give it in the outputs of the flake.

**Check:** `nix run .#disk-report -- /tmp/page.html /` makes the page. Then build it, and run it
with `env -i`: it still works.

**Where:** [[dev/nix/package-a-script]].

> [!tip]- Hint
> A visitor must never see half a page. Write another file first, then rename it with `mv`.

> [!example]- Solution
> ```bash title="packages/disk-report.sh"
> page=$1
> shift
> {
>   echo "<h1>Disks of $(uname -n)</h1>"
>   echo "<pre>"
>   df -h "$@"
>   echo "</pre>"
>   echo "<p>$(date)</p>"
> } > "$page.new"
> mv "$page.new" "$page"
> ```
>
> ```nix title="packages/disk-report.nix"
> { writeShellApplication, coreutils }:
>
> writeShellApplication {
>   name = "disk-report";
>   runtimeInputs = [ coreutils ];
>   text = builtins.readFile ./disk-report.sh;
> }
> ```
>
> ```nix title="flake.nix (add after let)"
>       systems = [
>         "x86_64-linux"
>         "aarch64-linux"
>       ];
>       forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
> ```
>
> ```nix title="flake.nix (add after nixosConfigurations.course-02)"
>
>       packages = forAll (pkgs: {
>         disk-report = pkgs.callPackage ./packages/disk-report.nix { };
>       });
> ```

```console
$ git add .
$ nix run .#disk-report -- /tmp/page.html /
…
$ head -n 1 /tmp/page.html
<h1>Disks of course-01</h1>
$ git commit -q -m "Package disk-report"
```

## 3. The module

When the secret is in place, a colleague must only write this:

```nix
{
  services.disk-report = {
    enable = true;
    disks = [
      "/"
      "/nix/store"
    ];
    passwordFile = "/run/secrets/web-users";
  };
}
```

The module makes a service that runs every five minutes **and** at boot, not as root. It
puts nginx in front, with the password, and opens port 80.

**Check:** the build of `course-02` succeeds with the module in `mkHost`, turned off.

**Where:** [[linux/distributions/nixos/own-service]],
[[linux/distributions/nixos/write-a-module]], [[linux/distributions/nixos/first-secret]].

> [!tip]- Hint
> - `startAt` takes the time of a systemd timer: `*:0/5` is every five minutes.
> - `StateDirectory` makes a folder in `/var/lib` for the service. nginx must be able to read
>   it: look at `StateDirectoryMode`.
> - `DynamicUser` does not work here: it hides the folder from nginx, and the visitor gets the
>   error 403. Make a real user for the service: `users.users.NAME` with
>   `isSystemUser = true;` and `group = "NAME";`, and an empty set for `users.groups.NAME`.
> - `lib.getExe PACKAGE` gives the path of the program of a package.
> - `lib.escapeShellArgs LIST` makes safe arguments from a list.

> [!example]- Solution
> ```nix title="modules/disk-report.nix"
> {
>   config,
>   lib,
>   pkgs,
>   ...
> }:
>
> let
>   cfg = config.services.disk-report;
>   disk-report = pkgs.callPackage ../packages/disk-report.nix { };
> in
> {
>   options.services.disk-report = {
>     enable = lib.mkEnableOption "a web page with the use of the disks";
>
>     disks = lib.mkOption {
>       type = lib.types.listOf lib.types.str;
>       default = [ "/" ];
>       description = "The mount points to show.";
>     };
>
>     passwordFile = lib.mkOption {
>       type = lib.types.str;
>       description = "File with the users of the page, made by htpasswd. nginx must be able to read it.";
>     };
>   };
>
>   config = lib.mkIf cfg.enable {
>     users.users.disk-report = {
>       isSystemUser = true;
>       group = "disk-report";
>     };
>     users.groups.disk-report = { };
>
>     systemd.services.disk-report = {
>       description = "Write the page with the use of the disks";
>       startAt = "*:0/5";
>       wantedBy = [ "multi-user.target" ];
>       serviceConfig = {
>         Type = "oneshot";
>         User = "disk-report";
>         StateDirectory = "disk-report";
>         StateDirectoryMode = "0755";
>       };
>       script = ''
>         ${lib.getExe disk-report} /var/lib/disk-report/index.html ${lib.escapeShellArgs cfg.disks}
>       '';
>     };
>
>     services.nginx = {
>       enable = true;
>       virtualHosts.disk-report = {
>         default = true;
>         root = "/var/lib/disk-report";
>         basicAuthFile = cfg.passwordFile;
>       };
>     };
>
>     networking.firewall.allowedTCPPorts = [ 80 ];
>   };
> }
> ```
>
> ```nix title="flake.nix (add after sops-nix.nixosModules.sops)"
>             ./modules/disk-report.nix
> ```

```console
$ git add .
$ nixos-rebuild build --flake .#course-02
…
Done. The new configuration is /nix/store/…
$ git commit -q -m "Add the module disk-report"
```

> [!warning] HTTP sends the password in clear on the network
> It is enough for the practice machines. For a real server, turn on HTTPS, with `enableACME`
> and `forceSSL`: see [[linux/distributions/nixos/server]].

## 4. The test

With two machines, a server and a visitor, prove that:

1. without a password, the visitor gets the error 401;
2. with the password, the visitor sees the page, with `/` in it;
3. the service does not run as root.

**Check:** `nix flake check -L` passes. Then delete the line of the firewall in the module:
it must fail.

**Where:** [[linux/distributions/nixos/test-a-module]].

> [!tip]- Hint
> - The test needs a password file. Here, a password in the store is not a problem: it is a
>   test password, and it opens nothing. `pkgs.writeText NAME TEXT` makes the file, and
>   `web:{PLAIN}test` is a user with a password in clear. `toString` gives its path as a
>   text.
> - Your service writes a file and stops, so do not wait for the unit. Wait for the file, with
>   `wait_for_file`.
> - `curl -w "%{http_code}"` prints the code of the answer.
> - A service can be active some moments before its port is open. Without
>   `wait_for_open_port`, your test passes one time, and fails the next.
> - `systemctl show -p User disk-report` prints the user of a service. For root, it prints
>   `User=`, with nothing after it.

> [!example]- Solution
> ```nix title="tests/disk-report.nix"
> { pkgs }:
>
> pkgs.testers.runNixOSTest {
>   name = "disk-report";
>
>   containers.server = {
>     imports = [ ../modules/disk-report.nix ];
>     services.disk-report.enable = true;
>     services.disk-report.passwordFile = toString (pkgs.writeText "users" "web:{PLAIN}test\n");
>   };
>
>   containers.visitor = { };
>
>   testScript = ''
>     start_all()
>     server.wait_for_unit("nginx.service")
>     server.wait_for_open_port(80)
>     server.wait_for_file("/var/lib/disk-report/index.html")
>     visitor.wait_for_unit("multi-user.target")
>
>     with subtest("the page wants a password"):
>         visitor.succeed("curl -s -o /dev/null -w '%{http_code}' http://server | grep 401")
>
>     with subtest("the page shows the disk"):
>         visitor.succeed("curl -sf -u web:test http://server | grep 'Disks of server'")
>         visitor.succeed("curl -sf -u web:test http://server | grep ' /$'")
>
>     with subtest("the service is not root"):
>         server.succeed("systemctl show -p User disk-report | grep disk-report")
>   '';
> }
> ```
>
> ```nix title="flake.nix (add after nixosConfigurations.course-02)"
>
>       checks = forAll (pkgs: {
>         disk-report = import ./tests/disk-report.nix { inherit pkgs; };
>       });
> ```

```console
$ git add .
$ nix flake check -L
…
…subtest: the service is not root
…
$ git commit -q -m "Test the module disk-report"
```

## 5. The secret

Choose a password for the real page. Put it in `secrets/course-02.yaml`, for you and for
`course-02`.

**Check:** `git grep` does not find your password, and `sops secrets/course-02.yaml` shows it
in its coded form.

**Where:** [[linux/distributions/nixos/first-secret]].

> [!tip]- Hint
> The tools are `nix shell nixpkgs#age`, `nix run nixpkgs#ssh-to-age` and
> `nix run nixpkgs#sops`. `ssh-to-age` can read the public host key of the other machine from its input. The file is
> `/etc/ssh/ssh_host_ed25519_key.pub`, and every user can read it.

> [!example]- Solution
> ```console
> $ mkdir -p ~/.config/sops/age
> $ nix shell nixpkgs#age --command age-keygen -pq=false -o ~/.config/sops/age/keys.txt
> …
> $ alice=$(nix shell nixpkgs#age --command age-keygen -y ~/.config/sops/age/keys.txt)
> $ machine=$(ssh alice@course-02 cat /etc/ssh/ssh_host_ed25519_key.pub | nix run nixpkgs#ssh-to-age)
> ```
>
> ```yaml title=".sops.yaml"
> creation_rules:
>   - path_regex: secrets/course-02\.yaml$
>     age: KEY_OF_ALICE,KEY_OF_COURSE_02
> ```
>
> ```console
> $ sed -i "s/KEY_OF_ALICE/$alice/; s/KEY_OF_COURSE_02/$machine/" .sops.yaml
> ```
>
> Then make the line, and write it in the file, as `web-users: web:$2y$…`:
>
> <!-- not tested: these commands ask questions. The hidden check does the same -->
>
> ```console
> $ nix shell nixpkgs#apacheHttpd --command htpasswd -nB web
> $ nix run nixpkgs#sops -- secrets/course-02.yaml
> ```
>
> <!-- check: echo "web-users: $(echo team-pass | nix shell nixpkgs#apacheHttpd --command htpasswd -niB web)" > /tmp/plain; EDITOR="cp /tmp/plain" nix run nixpkgs#sops -- secrets/course-02.yaml; cat secrets/course-02.yaml => ENC[AES256_GCM -->
>
> ```nix title="hosts/course-02/default.nix"
> { config, ... }:
>
> {
>   imports = [ ./configuration.nix ];
>
>   users.users.alice.openssh.authorizedKeys.keyFiles = [ ../../alice.pub ];
>
>   sops.defaultSopsFile = ../../secrets/course-02.yaml;
>   sops.secrets.web-users.owner = "nginx";
>
>   services.disk-report = {
>     enable = true;
>     disks = [
>       "/"
>       "/nix/store"
>     ];
>     passwordFile = config.sops.secrets.web-users.path;
>   };
> }
> ```

## 6. Deploy

Run the checks, then change `course-02` from `course-01`.

**Check:** from `course-01`, the page refuses you without the password, and shows the disks
of `course-02` with it. Restart `course-02`, and look again: the page must come back alone. (With the
containers, restart it from your computer: `docker restart nix-course-course-02`.)

**Where:** [[linux/distributions/nixos/deploy]].

> [!example]- Solution
> ```console
> $ git add .
> $ nix flake check
> …
> $ nixos-rebuild switch --flake .#course-02 --target-host alice@course-02 --build-host alice@course-02 --ask-sudo-password
> …
> Done. The new configuration is /nix/store/…
> $ git commit -q -m "Turn on disk-report on course-02"
> ```

(In place of `team-pass`, type your password.)

```console
$ curl -s -o /dev/null -w "%{http_code}\n" http://course-02
401
$ curl -s -u web:team-pass http://course-02 | head -n 1
<h1>Disks of course-02</h1>
```

## Break it

A colleague turns on the page for a new disk, that does not exist yet:

```nix title="hosts/course-02/default.nix (change /nix/store)"
      "/srv/data"
```

```console
$ nix flake check
…
$ nixos-rebuild switch --flake .#course-02 --target-host alice@course-02 --build-host alice@course-02 --ask-sudo-password
…
warning: the following units failed: disk-report.service
…
```

The checks pass, because no test knows the disks of `course-02`. Now it is your turn. Without
the solution: what do the visitors see at this moment? What does the log say? How do you go
back, on the machine **and** in the repository?

> [!example]- Solution
> ```console
> $ curl -s -u web:team-pass http://course-02 | head -n 1
> <h1>Disks of course-02</h1>
> $ ssh alice@course-02 systemctl status disk-report --no-pager | grep srv
> …
> $ nixos-rebuild switch --rollback --flake .#course-02 --target-host alice@course-02 --ask-sudo-password
> …
> $ git restore hosts/course-02/default.nix
> $ ssh alice@course-02 systemctl is-system-running
> running
> ```
> The visitors still see the last good page, because the script renames the file only at the
> end. The new system was in place, with one failed service, so a rollback repaired it.

## If you see this

| Error | What to do |
| --- | --- |
| `Error getting data key` | `.sops.yaml` does not have the key of `course-02`, or you did not run `sops updatekeys` after a change |
| `is not tracked by Git` | `git add .` |
| `lacks a signature by a trusted key` | You forgot `--build-host` |

The right password gives `403` or `500`? nginx cannot read the page, or the secret. Look at the
owner of the two files and at the log of nginx. If you added the secret after the first
deploy, restart nginx.

<!-- check: SOPS_AGE_KEY_FILE=/dev/null HOME=/tmp nix run nixpkgs#sops -- decrypt secrets/course-02.yaml 2>&1 | sed 's/Failed to get the data key/Error getting data key/' => Error getting data key -->
<!-- check: echo '{ }' > modules/new.nix; sed -i 's|./modules/disk-report.nix|./modules/new.nix|' flake.nix; nixos-rebuild build --flake .#course-02; git restore flake.nix; rm modules/new.nix => is not tracked by Git -->
<!-- check: p=$(nix-build --no-out-link -E '(import <nixpkgs> { }).writeText "x" "not signed"'); nix copy --to ssh://alice@course-02 $p => lacks a signature by a trusted key -->

## Exercises

These have no solution here. You know enough to find it, and to know if it is right.

**1.** Show the page on `course-01` too, with another password. How many lines did you write?

**2.** Refuse a wrong `disks` at the build: each one must begin with `/`. Look at `assertions`
in [[linux/distributions/nixos/write-a-module]].

**3.** Install `course-02` again from nothing, with
[[linux/distributions/nixos/install-with-disko]], and make the page come back with its secret.

**4.** Add your own machine to a copy of [nix-lab](https://github.com/d3vs3c00ps/nix-lab):
a folder in `hosts/`, its name in `flake.nix`, its address in `modules/lab-hosts.nix` and in
the function `spec` of `lab/lab.sh`. Then `./lab/lab.sh up NAME`.

## Questions

1. Which of the five wishes of the team does the test **not** prove?
2. The machine `course-01` disappears tonight. What do you need tomorrow, to change
   `course-02`?
3. In six months, a colleague asks: "since when is this page on the server, and why?" Where
   do you look?

> [!success]- Answers
> 1. That the password is in clear neither in Git nor in the store, and that the real server
>    has the right disks. The
>    first check after a deploy stays necessary.
> 2. A copy of the repository, your SSH key, and your `age` key. The three must also exist in
>    another place than `course-01`.
> 3. In the history of Git: `git log`, on the files of the server.

## Recap

You started this course with a machine that you did not know, and a file that you could not
read. You now know how to:

| You can | Since |
| --- | --- |
| describe a server, change it, and go back | part 2 |
| read and write Nix, and make your own modules | part 3 |
| get the same result in two years | part 4 |
| package your own programs, and repair the ones of others | part 5 |
| test, encrypt, deploy and install machines from one repository | part 6 |

What comes next is your real work: take one service that you know well, and move it to
NixOS. Keep these pages open: [[dev/nix/language]], [[linux/distributions/nixos/basics]] and
the [manual of NixOS](https://nixos.org/manual/nixos/stable/). And when something does not
work, you know how to read the error.

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 43 of 43. Previous: [[linux/distributions/nixos/install-with-disko|Install a machine from the repository]].
