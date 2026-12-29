---
title: Your first service
description: Run a web server on NixOS, open the firewall, find its logs and files, and read a type error
tags: [linux, nixos, course, systemd, nginx]
type: howto
status: complete
---

# Your first service

At the end of this lesson, your machine serves a web page, and you know where to look when
a service does not work.

> [!info] Start point
> Your practice machine, as `alice`, in its clean state. You know what an option and a
> module are, from [[linux/distributions/nixos/find-packages-and-options]].

## The problem

To run a web server on a classic distribution, you install a package, edit files in
`/etc/nginx`, enable the unit, start it, and open the firewall. Each step is easy to
forget, and nothing says later which steps you did.

On NixOS, all of this is a few lines in one place.

## 1. Turn it on

First make a page. This is **data**: your content, not the configuration. It lives in
`/var`, and NixOS does not touch it.

```console
$ sudo mkdir -p /var/www/hello
$ echo '<h1>Hello from NixOS</h1>' | sudo tee /var/www/hello/index.html
<h1>Hello from NixOS</h1>
```

Then describe the server:

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"

  services.nginx = {
    enable = true;
    virtualHosts."course-01" = {
      root = "/var/www/hello";
    };
  };
```

`services.nginx` is a set of options. `virtualHosts` holds one set for each site. The name
of the site is between quotes, because it is a name that you choose. Real names have dots,
such as `"www.example.com"`, and then the quotes are necessary.

```console
$ sudo nixos-rebuild switch
…
the following new units were started: nginx.service…
…
$ curl -s http://localhost
<h1>Hello from NixOS</h1>
```

You did not install, enable or start anything by hand. (`-s` hides the progress of the
download.) You asked for `localhost`, not `course-01`: with one site only, nginx uses it
for every name.

Always check like this. `Done` says that the new system is in place, not that each service
works.

> [!warning] Keep the quotes around the folder
> `root = /var/www/hello;` also works, but means something else: Nix **copies** the folder
> to the store. Later, you change the page, and the site still shows the old one.

## 2. Open the firewall

NixOS has a firewall, and it is on. It accepts SSH and ping, and refuses the rest. List the
open ports:

```console
$ sudo iptables -S nixos-fw | grep dport
-A nixos-fw -p tcp -m tcp --dport 22 -j nixos-fw-accept
```

Port 80 is not in the list. `curl` worked because it ran on the machine itself. From
another computer, there is no answer. Open the port:

```nix title="/etc/nixos/configuration.nix (add after services.openssh.enable)"
  networking.firewall.allowedTCPPorts = [ 80 ];
```

```console
$ sudo nixos-rebuild switch
…
$ sudo iptables -S nixos-fw | grep dport
-A nixos-fw -p tcp -m tcp --dport 22 -j nixos-fw-accept
-A nixos-fw -p tcp -m tcp --dport 80 -j nixos-fw-accept
```

You wrote only `80`, and port 22 is still open. When two files set the same list, NixOS
puts the lists together. The SSH module asks for 22, and you ask for 80.

With the virtual machine, check from your own computer. (In the container, skip this.)

<!-- not tested: runs on the reader's computer, not on the practice machine -->
```bash
curl http://192.168.64.40
```

> [!note] Not every module opens its port
> The SSH module does it alone. The nginx module does not. Many modules have an option
> `openFirewall`: search for it.

## 3. Look at what NixOS made

A service on NixOS is a normal systemd service. The commands are the ones you know:

```console
$ systemctl status nginx
● nginx.service - Nginx Web Server
     Loaded: loaded (/etc/systemd/system/nginx.service; enabled…)
     Active: active (running)…
…
$ sudo journalctl -u nginx
…
… Started Nginx Web Server.
…
```

The configuration of nginx is at its usual place, but it is a link:

```console
$ readlink -f /etc/nginx/nginx.conf
/nix/store/…-nginx.conf
```

NixOS wrote this file from your options, and put it in the store. You cannot edit it. You
can read it, to see what an option really does:

```console
$ grep /var/www/hello /etc/nginx/nginx.conf
…root /var/www/hello;
```

Most files of `/etc` are links like this one.

## 4. Remove it

Set `enable` to `false`, or delete the lines. The unit, its user and its configuration go
away. `/var/www/hello` stays: a rebuild does not delete your data. You will do this in an
exercise.

## Break it

A port looks like a number or like a text? Write it as a text:

```nix title="/etc/nixos/configuration.nix (change allowedTCPPorts)"
  networking.firewall.allowedTCPPorts = [ "80" ];
```

```console
$ sudo nixos-rebuild switch
…
…error: A definition for option `networking.firewall.allowedTCPPorts…' is not of type `16 bit unsigned integer; between 0 and 65535 (both inclusive)'. Definition values:
       - In `/etc/nixos/configuration.nix': "80"
…
```

Read the last `error:`

1. **What**: a value is not of the right **type**. Each option accepts one kind of value.
2. **Wanted**: a whole number (`integer`) between 0 and 65535.
3. **Found**: `"80"`, with quotes. It is a text, not a number.

Remove the quotes, and rebuild:

```nix title="/etc/nixos/configuration.nix (change allowedTCPPorts)"
  networking.firewall.allowedTCPPorts = [ 80 ];
```

```console
$ sudo nixos-rebuild switch
…
```

`nixos-option` shows the type of an option, before you make the mistake.

## If you see this

| Error | What to do |
| --- | --- |
| `is not of type` | Look at the value after `Definition values`. A number and `true` have no quotes. A list needs `[ ]`, even for one value |
| `Failed to restart nginx.service` | The new system is in use, but nginx is down: it refuses its configuration. Read `sudo journalctl -u nginx`. Repair the file, or go back with `--rollback` |
| `403 Forbidden` | nginx runs, but finds no `index.html` in the folder of `root` |

<!-- check: cd /tmp && sed 's/= \[ 80 \]/= 80/; s,\./,/etc/nixos/,' /etc/nixos/configuration.nix > t.nix && nixos-rebuild build -I nixos-config=t.nix => is not of type -->
<!-- check: cd /tmp && sed 's/enable = true;$/&/; /root =/a extraConfig = "bad_word on;";' /etc/nixos/configuration.nix | sed 's,\./,/etc/nixos/,' > t.nix && sudo nixos-rebuild switch -I nixos-config=/tmp/t.nix; cd; sudo nixos-rebuild switch >/dev/null 2>&1 => Failed to restart nginx.service -->
<!-- check: sudo mv /var/www/hello/index.html /tmp && curl -s http://localhost; sudo mv /tmp/index.html /var/www/hello => 403 Forbidden -->

## Exercises

**1.** Serve the page on port 8080 in place of port 80. The option is
`services.nginx.defaultHTTPListenPort`. Do not forget the firewall.

> [!tip]- Hint
> This option goes inside the braces of `services.nginx`, without the beginning of its
> name.

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (change allowedTCPPorts)"
>   networking.firewall.allowedTCPPorts = [ 8080 ];
> ```
>
> ```nix title="/etc/nixos/configuration.nix (add in services.nginx = {)"
>     defaultHTTPListenPort = 8080;
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ curl -s http://localhost:8080
> <h1>Hello from NixOS</h1>
> ```

**2.** Change the text of the page. Do you need a rebuild?

> [!example]- Solution
> ```console
> $ echo '<h1>Changed</h1>' | sudo tee /var/www/hello/index.html
> <h1>Changed</h1>
> $ curl -s http://localhost:8080
> <h1>Changed</h1>
> ```
> No. The page is data, in `/var`. A rebuild is for the configuration only.

**3.** Turn nginx off with one word. What is left on the machine?

> [!tip]- Hint
> There are several `enable`. Take the one inside `services.nginx`.

> [!example]- Solution
> ```nix title="/etc/nixos/configuration.nix (change enable = true;)"
>     enable = false;
> ```
>
> ```console
> $ sudo nixos-rebuild switch
> …
> $ systemctl status nginx
> Unit nginx.service could not be found.
> $ ls /var/www/hello
> index.html
> ```
> The service is gone, and the data is still there. The firewall also still opens 8080:
> it is another option, so you must remove it yourself.

## Questions

1. The page works with `curl` on the machine, but not from your laptop. Where do you look?
2. You want to add a line to `nginx.conf`. Can you edit the file?
3. NixOS says `is not of type`, with the value `"yes"`. What was the option waiting for?

> [!success]- Answers
> 1. The firewall: `networking.firewall.allowedTCPPorts`.
> 2. No, it is in the store. Find the option that writes this line.
> 3. Probably `true`, without quotes. The type in the message says it.

## Recap

| New | Meaning |
| --- | --- |
| `services.NAME.enable = true;` | run a service |
| `services.nginx.virtualHosts` | the sites of nginx, one set for each |
| `networking.firewall.allowedTCPPorts` | the TCP ports open to other computers |
| type | the kind of value an option accepts |
| `readlink -f /etc/…` | the file in the store behind a file of `/etc` |
| data | your files, in `/var` and `/home`: a rebuild does not delete them, and a rollback does not bring them back |

<!-- uplink -->
Part of [[linux/distributions/nixos/index|NixOS]].

Lesson 7 of 36. Previous: [[linux/distributions/nixos/find-packages-and-options|Find packages and options]]. Next: [[linux/distributions/nixos/users-and-ssh|Users and SSH keys]].
