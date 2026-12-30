"""Follow a course lesson from top to bottom, as a reader does, and check what it shows.

Runs as root on the practice machine (tests/nixos/learn.nix); commands run as alice.
Called by lesson.sh. The page's own code blocks are the test:

  ```console              each "$ command" runs in one shell, kept for the whole lesson.
                          The lines below it are the expected output. With none, or
                          only "…", the command must succeed. A command that ends with \\ goes on.
                          "$ nix repl" opens the REPL that later blocks type into.
  ```text                 "nix-repl> expression", on one line, then the expected answer.
  ```nix title="f.nix"    the file is written, whole. An absolute path is written as root.
  ```nix title="f.nix (add)"
                          the lines go before the last "}" of the file.
  ```nix title="f.nix (add after TEXT)"
                          the lines go after the only line that contains TEXT.
  ```nix title="f.nix (add in TEXT)"
                          the same, when that line opens a set, a list or a text.
  ```nix title="f.nix (change TEXT)"
                          the lines replace the only line that contains TEXT.
  ```nix title="f.nix (remove)"
                          these lines, found once, are taken out.
  ```nix                  must be valid Nix syntax.
  ```mermaid              ignored.

In an expected output, "…" stands for any text, and a line with only "…" for any lines.
A block after a line <!-- not tested: reason --> is skipped, with that reason. With
<!-- not tested in a container: reason -->, it runs on the virtual machine only.
<!-- check: command => text --> runs a command the reader does not see, and wants the text
in its output. Each error in the table "If you see this" needs one.
Any other block is an error: nothing on a page goes unchecked by accident.
"""

import os
import pwd
import re
import subprocess
import sys

MARK = "@@lesson-end@@"
ANSI = re.compile(r"\x1b\[[0-9;?]*[a-zA-Z]|\x1b\][^\x07]*\x07")
SECTIONS = ["## Break it", "## If you see this", "## Exercises", "## Questions", "## Recap"]
USER = "alice"

count = failed = 0


def report(ok, name, *details, skip=None):
    global count, failed
    count += 1
    print(f"{'ok' if ok else 'not ok'} {count} - {name}" + (f" # SKIP {skip}" if skip else ""))
    if not ok:
        failed += 1
        for d in details:
            for line in str(d).splitlines():
                print(f"#   {line}")
    sys.stdout.flush()


def parse(text):
    """The code blocks: language, title, first line number, text, reason to skip."""
    blocks, block, skip = [], None, None
    for n, raw in enumerate(text.splitlines(), 1):
        # In a block, remove only its own quote marks: a build log also begins with ">".
        depth = block["quoted"] if block else 9
        quoted = re.match(r"(?:\s*>){1,%d} ?" % depth, raw) if depth else None
        line = raw[quoted.end():] if quoted else raw
        fence = re.match(r"\s*(`{3,})(.*)$", line)
        if block is None:
            m = re.match(r"\s*<!-- not tested(?: in a container)?: (.*) -->", line)
            if m and "not tested in" in line and not os.path.exists("/run/systemd/container"):
                m = None
            check = re.match(r"\s*<!-- check: (.*) => (.*) -->", line)
            if m:
                skip = m[1]
            elif check:
                blocks.append(dict(lang="check", title=None, n=n, lines=list(check.groups()), skip=None))
            elif fence:
                lang, _, meta = fence[2].strip().partition(" ")
                title = re.search(r'title="([^"]*)"', meta)
                block = dict(lang=lang, title=title and title[1], n=n + 1, lines=[], skip=skip,
                             quoted=quoted[0].count(">") if quoted else 0, fence=fence[1])
                skip = None
            elif line.strip():
                skip = None
        elif fence and not fence[2].strip() and len(fence[1]) >= len(block["fence"]):
            blocks.append(block)
            block = None
        else:
            block["lines"].append(line)
    return blocks


def matches(expected, actual):
    lines = [l.rstrip() for l in expected]
    while lines and not lines[-1]:
        lines.pop()
    pattern = ""
    for line in lines:
        if line.strip() == "…":
            pattern += r"(?:.*\n)*?"
        else:
            pattern += ".*?".join(re.escape(p) for p in line.split("…")) + r"\n"
    text = "\n".join(l.rstrip() for l in actual.strip("\n").splitlines()) + "\n"
    return re.fullmatch(pattern, text) is not None


class Process:
    """A program that reads commands on its input. run() returns what one of them prints."""

    def __init__(self, args, **kw):
        self.p = subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, text=True, bufsize=1, **kw)

    def run(self, text, end):
        self.p.stdin.write(text + "\n" + end + "\n")
        self.p.stdin.flush()
        out = ""
        for line in self.p.stdout:
            line = ANSI.sub("", line).replace("\r", "")
            if MARK in line:
                before, _, status = line.partition(MARK)
                return (out + before).rstrip('"'), status.strip(' "\n')
            out += line
        raise EOFError(out)


class Reader:
    def __init__(self):
        askpass = "/tmp/lesson-askpass"
        with open(askpass, "w") as f:
            f.write(f"#!/bin/sh\necho {USER}\n")
        os.chmod(askpass, 0o755)
        # nixos-rebuild --ask-sudo-password asks with Python's getpass, which wants a terminal.
        os.makedirs("/tmp/lesson-python", exist_ok=True)
        with open("/tmp/lesson-python/getpass.py", "w") as f:
            f.write("import os\ndef getpass(prompt='', stream=None):\n"
                    f"    print(prompt, flush=True)\n    return os.environ.get('LESSON_PASSWORD', '{USER}')\n")
        # The same for sudo at the other end of "ssh -t": this ssh gives it a terminal, and answers.
        os.makedirs("/tmp/lesson-bin", exist_ok=True)
        with open("/tmp/lesson-bin/ssh", "w") as f:
            f.write(f"""#!{os.path.realpath(sys.executable)}
import os, pty, sys
real = "/run/current-system/sw/bin/ssh"
if "-t" not in sys.argv: os.execv(real, sys.argv)
def read(fd):
    data = os.read(fd, 4096)
    if b"password for" in data: os.write(fd, b"{USER}\\n")
    return data
sys.exit(os.waitstatus_to_exitcode(pty.spawn([real] + sys.argv[1:], read)))
""")
        os.chmod("/tmp/lesson-bin/ssh", 0o755)
        self.sh = Process(["su", "-", USER])
        self.command(f'export SUDO_ASKPASS={askpass} SSH_ASKPASS={askpass} SSH_ASKPASS_REQUIRE=force PYTHONPATH=/tmp/lesson-python PATH=/tmp/lesson-bin:$PATH TERM=dumb PAGER=cat; sudo() {{ command sudo -A "$@"; }}')
        self.repl = None
        self.command("sudo true")  # sudo's first message comes once: not in a lesson's output

    def command(self, text):
        # Input from /dev/null: a program must not read the commands that come next.
        return self.sh.run(f"{{ {text}\n}} </dev/null", f"printf '{MARK}%s\\n' $?")

    def cwd(self):
        return self.command("pwd")[0].strip()

    def open_repl(self, text):
        # sh -c "exec …" keeps quotes in the command working.
        self.repl = Process(["su", "-", USER, "-c", f"cd {self.cwd()} && exec {text}"])
        out, _ = self.repl.run("", f'"{MARK}"')
        return out

    def path(self, name):
        name = os.path.expanduser(name.replace("~", f"/home/{USER}", 1))
        return name if name.startswith("/") else os.path.join(self.cwd(), name)

    def write(self, name, lines, how, target=None):
        path = self.path(name)
        text = "\n".join(lines) + "\n"
        if target or how == "remove":
            with open(path) as f:
                old = f.read().splitlines()
            size = 1 if target else len(lines)
            at = [i for i in range(len(old)) if (target in old[i] if target else old[i:i + size] == lines)]
            # A line that is TEXT, and nothing more, wins over the ones that contain it.
            at = [i for i in at if old[i].strip() == target] or at
            if len(at) != 1:
                raise ValueError(f"{len(at)} places in {name} match '{target or lines[0]}'")
            i = at[0]
            if how in ("add in", "add after") and (how == "add in") != old[i].rstrip().endswith(("{", "[", "''")):
                raise ValueError(f"'{target}': write 'add in' for a line that opens a set, a list or a text")
            new = {"add after": [old[i], *lines], "add in": [old[i], *lines], "change": lines, "remove": []}[how]
            text = "\n".join(old[:i] + new + old[i + size:]) + "\n"
        elif how == "add":
            with open(path) as f:
                old = f.read()
            i = old.rstrip().rfind("}")
            text = old[:i].rstrip("\n") + "\n\n" + text + old[i:]
        with open(path, "w") as f:
            f.write(text)
        if path.startswith("/home/"):
            u = pwd.getpwnam(USER)
            os.chown(path, u.pw_uid, u.pw_gid)


def split(lines, prompt):
    """[(first line offset, input, expected lines)] of a block with prompts."""
    items = []
    more = False
    for i, line in enumerate(lines):
        if line.startswith(prompt):
            if re.search(r"<<-?['\"]?\w", line):
                raise ValueError("a here-document: write the file in a block with a title")
            items.append([i, line[len(prompt):], []])
            more = line.endswith("\\")
        elif not items:
            raise ValueError(f"text before the first '{prompt}'")
        elif more:
            items[-1][1] += "\n" + line
            more = line.endswith("\\")
        else:
            items[-1][2].append(line)
    return items


def run_block(reader, b):
    lang, lines, where = b["lang"], b["lines"], f"line {b['n']}"
    first = next((l for l in lines if l.strip()), "")
    if b["skip"]:
        report(True, f"{where}: {first.strip()[:60]}", skip=b["skip"])
    elif lang == "mermaid":
        return
    elif lang == "check":
        out, _ = reader.command(lines[0])
        report(lines[1] in out, f"{where}: {lines[1]}", f"$ {lines[0]}", out)
    elif b["title"]:
        name, how, target = re.fullmatch(
            r"(.*?)(?: \((add after|add in|change|add|remove)(?: (.+))?\))?", b["title"]).groups()
        if re.search(r"[ (]", name):
            raise ValueError(f"bad file name in title: {b['title']}")
        reader.write(name, lines, how, target)
        report(True, f"{where}: {how or 'write'} {name}")
    elif lang == "console":
        for i, cmd, expected in split(lines, "$ "):
            name = f"line {b['n'] + i}: $ {cmd.splitlines()[0]}"
            if re.match(r"nix repl\b", cmd):
                out, status = reader.open_repl(cmd), "0"
            else:
                out, status = reader.command(cmd)
            shown = [l for l in expected if l.strip()]
            # An error behind a lone "…" would pass unseen: show it on the page, or succeed.
            if all(l.strip() == "…" for l in shown):
                report(status == "0", name, f"exit {status}", out)
            else:
                report(matches(expected, out), name, "the page shows:", *expected, "the command prints:", out)
    elif first.startswith("nix-repl>"):
        if reader.repl is None:
            raise ValueError("no '$ nix repl' before this block")
        for i, text, expected in split(lines, "nix-repl> "):
            out, _ = reader.repl.run(text, f'"{MARK}"')
            ok = matches(expected, out) if any(l.strip() for l in expected) else "error:" not in out
            report(ok, f"line {b['n'] + i}: nix-repl> {text}", "the page shows:", *expected, "Nix prints:", out)
    elif lang == "nix":
        r = subprocess.run(["nix-instantiate", "--parse", "-"], input="\n".join(lines), text=True, capture_output=True)
        report(r.returncode == 0, f"{where}: valid Nix", r.stderr)
    else:
        report(False, f"{where}: a '{lang or 'plain'}' block that nothing checks", first)


def self_check():
    """The driver must refuse wrong outputs, or every lesson would pass."""
    assert matches(["a", "…", "d"], "a\nb\nc\nd\n") and matches(["a…c"], "abc")
    log = parse("> ```console\n> $ x\n>   > y\n> ```")[0]
    assert log["lines"] == ["$ x", "  > y"], log
    assert matches(["…"], "") and matches(["a", ""], "a\n\n")
    assert not matches(["42"], "43") and not matches(["42"], "42\nmore") and not matches(["a", "b"], "a")
    page = "> ```nix title=\"f.nix\"\n> { }\n> ```\n<!-- not tested: why -->\n```console\n$ x\n```\n"
    first, second = parse(page)
    assert (first["title"], first["lines"], first["skip"]) == ("f.nix", ["{ }"], None)
    assert (second["lang"], second["skip"], second["n"]) == ("console", "why", 6)


def main():
    self_check()
    with open(sys.argv[1]) as f:
        text = f.read()
    # A reference page is followed the same way, but it has its own sections.
    lesson = not re.search(r"^type: reference$", text, re.M)
    missing = [s for s in SECTIONS if lesson and not re.search(f"^{re.escape(s)}$", text, re.M)]
    report(not missing, "the lesson has every section", f"missing: {', '.join(missing)}")
    warnings = len(re.findall(r"^> \[!(?:warning|danger)\]", text, re.M))
    report(warnings <= 3, "at most 3 warnings", f"it has {warnings}")

    # The first column of the table holds the errors, as inline code.
    table = re.search(r"^## If you see this$(.*?)(?=^## |\Z)", text, re.M | re.S)
    errors = re.findall(r"^\| `([^`]+)`", table[1] if table else "", re.M)
    checked = [b["lines"][1] for b in parse(text) if b["lang"] == "check"]
    unchecked = [e for e in errors if e not in checked]
    report((errors or not lesson) and not unchecked, "each error of the table has a check", *unchecked)

    reader = Reader()
    for b in parse(text):
        try:
            run_block(reader, b)
        except (EOFError, ValueError, OSError) as e:
            report(False, f"line {b['n']}: cannot follow this block", type(e).__name__, e)
            break
    print(f"1..{count}")
    sys.exit(1 if failed else 0)


main()
