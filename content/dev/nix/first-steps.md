---
title: First steps with Nix
description: Run a program without installing it, ask Nix questions in nix repl, write a first .nix file and read a first error
tags: [nix, course]
type: howto
status: complete
---

# First steps with Nix

At the end of this lesson, you can run a program without installing it, ask Nix a
question, and write a small `.nix` file.

> [!info] Start point
> Your practice machine, as `alice`, after [[dev/nix/practice-setup]]. You need no file
> from before.

## The problem

You need a tool for five minutes on a server. With `apt` or `dnf` you install it, use it,
and forget it. Two years later nobody knows why it is there, or if it is safe to remove.

And the server itself? Its packages, files and services are the result of hundreds of
commands typed over the years. No file says what the server should be.

**Nix** works on both problems. It is a package manager, like `apt`. It is also a small
language, to write down what you want. This lesson shows a little of each.

## 1. Run a program without installing it

`cowsay` draws a cow that speaks. You do not have it. Ask Nix to run it anyway:

```console
$ nix-shell -p cowsay --run "cowsay hello"
…
 _______
< hello >
 -------
        \   ^__^
         \  (oo)\_______
            (__)\       )\/\
                ||----w |
                ||     ||
```

The first lines, cut here, say that Nix downloads `cowsay`. `-p` names the package, and
`--run` gives the command.

Now try to use it the normal way:

```console
$ cowsay hello
…cowsay: command not found
```

It is not installed. `nix-shell` made it available for one command, and changed nothing
else on the machine. Where did the download go? That is the next lesson,
[[dev/nix/store|the store]].

## 2. Ask Nix a question

Open a conversation with Nix. This tool is the **REPL**: it reads a line, answers, and
waits for the next one.

```console
$ nix repl
Nix …
Type :? for help.
```

Type what follows `nix-repl>`, then Enter:

```text
nix-repl> 6 * 7
42
nix-repl> "web" + "-01"
"web-01"
```

You wrote an **expression**: something Nix can work out. The answer is its **value**.
Text goes between double quotes, and `+` puts two texts together.

A shell script is a list of actions: do this, then do that. An expression does nothing to
your machine. It is a question with one answer. As long as nothing it reads has changed,
the answer is the same each time.

## 3. Give a name to a value

```text
nix-repl> port = 8080

nix-repl> port + 1
8081
```

The first line gives no answer: it only makes the name `port`. After that, `port` means
`8080`.

Leave the REPL with `:q`, or with Ctrl+D.

## 4. Write it in a file

What you type in the REPL is lost when you leave. To keep it, use a file. Make a folder
for this lesson:

```console
$ mkdir -p ~/first-steps
$ cd ~/first-steps
```

Create the file `server.nix` with your editor (`nano server.nix` or `vim server.nix`):

```nix title="server.nix"
{
  name = "web-01";
  port = 8080;
}
```

The braces `{ }` hold several names with their values. Each line ends with a semicolon,
the last one too. This is an **attribute set**, and each `name = value;` is an
**attribute**. Most of a NixOS configuration file is one large attribute set.

Ask for the value of the file:

```console
$ nix-instantiate --eval server.nix
{ name = "web-01"; port = 8080; }
```

`--eval` means **evaluate**: work out the value. You can ask for one attribute with `-A`:

```console
$ nix-instantiate --eval server.nix -A port
8080
```

A set can be inside another set. A dot then goes one level down: `services.openssh` means
`openssh`, inside `services`.

## 5. Ask your own machine

Your practice machine is described by files like this one. Ask for its name, and if the
SSH server is on. Copy the commands as they are. You do not need to understand
`<nixpkgs/nixos>` yet. Look at the end: `config.services.openssh.enable` is a path of
names, from the biggest to the smallest.

```console
$ nix-instantiate --eval '<nixpkgs/nixos>' -A config.networking.hostName
"course-01"
$ nix-instantiate --eval '<nixpkgs/nixos>' -A config.services.openssh.enable
true
```

You did not ask the running system, as `hostname` or `systemctl` do. You asked its
**description**. On NixOS, the description comes first, and the machine is made from it.

## Break it

The most common mistake in Nix is a missing semicolon. Make it now, on purpose: remove
the `;` after `8080`.

```nix title="server.nix"
{
  name = "web-01";
  port = 8080
}
```

```console
$ nix-instantiate --eval server.nix
error: syntax error, unexpected '}', expecting ';'
       at /home/alice/first-steps/server.nix:4:1:
            3|   port = 8080
            4| }
             | ^
…
```

Read it in this order:

1. **What**: `unexpected '}', expecting ';'`. Nix found `}` where it wanted `;`.
2. **Where**: `server.nix:4:1` is line 4, column 1. The `^` points at the place.
3. **So**: the mistake is *before* that place, at the end of line 3.

Nix reports where it got lost, not where you forgot something. With a missing `;`, look at
the end of the line above.

## If you see this

| Error | What to do |
| --- | --- |
| `unexpected '='` | A `;` is missing on the line above, as with `unexpected '}'` |
| `undefined variable 'example'` | A text without its double quotes: Nix looks for a name |
| `does not exist` | You are in another folder: `cd ~/first-steps` |

<!-- check: nix-instantiate --eval -E '{ name = "web-01" port = 8080; }' => unexpected '=' -->
<!-- check: nix-instantiate --eval --strict -E '{ domain = example.com; }' => undefined variable 'example' -->
<!-- check: cd / && nix-instantiate --eval server.nix; cd ~/first-steps => does not exist -->

## Exercises

**1.** Repair `server.nix`, and add an attribute `domain` with the value `example.com`. Ask
Nix for `domain` only.

> [!tip]- Hint
> `example.com` is a text, so it needs double quotes. The line ends like the others.

> [!example]- Solution
> ```nix title="server.nix"
> {
>   name = "web-01";
>   port = 8080;
>   domain = "example.com";
> }
> ```
>
> ```console
> $ nix-instantiate --eval server.nix -A domain
> "example.com"
> ```

**2.** Ask for an attribute that does not exist: `prot`. What does Nix propose?

> [!example]- Solution
> ```console
> $ nix-instantiate --eval server.nix -A prot
> error: attribute 'prot' in selection path 'prot' not found
>        Did you mean port?
> ```

**3.** Run `htop --version` without installing `htop`.

> [!example]- Solution
> ```console
> $ nix-shell -p htop --run "htop --version"
> …
> htop 3.…
> ```

## Questions

1. After `nix-shell -p cowsay --run …`, why does `cowsay` alone fail?
2. What is the difference between an expression and its value?
3. Nix says `unexpected '}', expecting ';'` at line 12. Where do you look first?

> [!success]- Answers
> 1. `nix-shell` makes the program available for that command only. It is not installed.
> 2. The expression is the question, such as `6 * 7`. The value is the answer, `42`.
> 3. At the end of the line before, line 11.

## Recap

| New | Meaning |
| --- | --- |
| `nix-shell -p NAME --run "…"` | run a command with a package, without installing it |
| `nix repl` | ask Nix questions, one line at a time |
| `nix-instantiate --eval FILE -A NAME` | the value of a file, or of one attribute in it |
| expression, value | the question, and its answer |
| evaluate | work out the value of an expression |
| attribute set | `{ name = value; }`, several names with their values |

<!-- uplink -->
Part of [[dev/nix/index|Learn Nix and NixOS]].

Lesson 2 of 36. Previous: [[dev/nix/practice-setup|Set up your practice machine]]. Next: [[dev/nix/store|The store]].
