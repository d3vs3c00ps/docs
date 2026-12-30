# Writing the Nix and NixOS course

Rules for the lessons in `content/dev/nix/` and `content/linux/distributions/nixos/`.
This file is not published. The order of the lessons is `COURSE` in
`scripts/generate-mocs.mjs`.

## The reader

A junior system administrator. Knows the shell, SSH, systemd, a package manager and a
little Git. Does not write software, and does not like pages that suppose it. Reads
English as a second language. Wants to run real servers with NixOS at the end.

## A lesson

One page, 30 to 45 minutes. The steps stay under 200 lines; with the exercises, a page
stays under 320, or 400 when most of it is files to write. In part 6, the folded box that makes
the flake again adds up to 70 lines, and `capstone` is a project of several evenings. In this
order:

1. **Opening**: what you can do at the end, in one sentence.
2. **Start point**: which machine, which files. A lesson never needs a file that only an
   earlier lesson made: it shows it again.
3. **The problem**: a situation an administrator knows.
4. **Steps**: numbered headings. Each one is: type this, look at this, here is why. One
   new idea per step.
5. **`## Break it`**: cause a real error on purpose, read it, repair it.
6. **`## If you see this`**: a table of two or three errors that a typo in this lesson
   really gives, and what to do. A hidden check reproduces each one; never fake it with
   `echo`. For a long error, say which line matters.
7. **`## Exercises`**: two or three. Hint and solution are folded callouts.
8. **`## Questions`**: three short questions, answers folded.
9. **`## Recap`**: the new words and commands, in one table.

## Words

- Short sentences, common words. One idea per sentence.
- Explain each Nix word where it first appears, in bold. It then goes in the glossary.
- Compare with systemd, apt, dnf, Ansible or the shell. Never with a programming language.
- Never write "simply", "just", "obviously" or "as you know".
- When a page shows code the reader cannot understand yet, say so: "copy it as it is".
- "Break it" has one difficulty: the error. No new tool or syntax around it.
- At most three warnings per page. A warning says what goes wrong and what to do.
- State what is true now. No history of the page, no "in an earlier version".
- Original text only. nix.dev and Nix Pills are CC BY-SA: link to them, copy nothing.

## Code

- **The page is the test.** `tests/lib/lesson.py` follows it from top to bottom and
  compares every output. Its header lists the kinds of blocks.
- Show the output the reader will see. Cut long ones with `…`.
- To change a file, the title says how: `(add after TEXT)`, `(add in TEXT)` for a line that
  opens a set, a list or a text, `(change TEXT)`, `(remove)`. The words around it say it too.
- A block that cannot be tested needs `<!-- not tested: reason -->` above it, and the page
  tells the reader what differs.
- Until the lesson `pinning`: `<nixpkgs>` and the channel. After it: flakes.
- Style: [the best practices guide](content/dev/nix/best-practices.md), formatted with
  `nixfmt`.
- The user is `alice`, with `sudo`. No root login over SSH.

## Before a lesson is done

1. `task test NOTE=<lesson>` passes, and `task check` too.
2. Someone who knows Nix has checked that what it says is true.
3. Someone in the role of the reader has followed it with only the lessons before it, and
   every place where they stopped or guessed is repaired.
4. Lessons on a machine also run on `course-01` (`nix-lab`), for what a container hides:
   boot, disks, firewall.
