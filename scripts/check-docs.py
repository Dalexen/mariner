#!/usr/bin/env python3
"""Checks that every line of code in Mariner is documented.

A line counts as documented when it carries a comment, or when a comment stands directly above it.
Lines that only close something, such as a bracket, need no comment. Neither do the lines inside a
longer text, because a comment there would become part of the text.
"""
import pathlib  # Finds and reads the files.
import re  # Recognises comments.
import sys  # Reports the result to the shell.

ROOT = pathlib.Path(__file__).resolve().parent.parent  # The project's folder.
SKIP = {"build", "dist", ".build", ".git", ".swiftpm"}  # Folders that hold no source code.
SLASHES = {".swift", ".js", ".mjs"}  # Languages with // comments.
HASHES = {".sh", ".py", ".ini", ".manifest", ".ftl", ".properties"}  # Languages with # comments.
MARKUP = {".html", ".xhtml", ".plist"}  # Languages with <!-- --> comments.
CLOSING = re.compile(r"^<(\?xml |!doctype html)|^[\s\]\[(){}<>;,\"'`]*$|^\s*(</[\w:-]+>\s*)+$|^\s*(done|fi|esac|else|then|EOF|E|;;)\s*$")  # Lines that only close or divide, and first lines that must stay first.


def comment_in(line, kind):  # Called for every line.
    """Tells whether a line holds a comment."""
    if kind in SLASHES:  # Swift and JavaScript.
        return bool(re.search(r"(^|[^:])//|/\*|\*/|^\s*\*", line))  # A web address is no comment.
    if kind in HASHES:  # Shell, Python and settings.
        return bool(re.search(r"(^|\s)[#;]", line))  # The sign has to stand on its own.
    if kind == ".css":  # Style sheets.
        return "/*" in line or "*/" in line  # The only form that CSS has.
    return "<!--" in line or "-->" in line  # HTML and its relatives.


def undocumented(path):  # Called for every file.
    """Lists the lines of one file that lack a comment."""
    kind = path.suffix  # Decides which comments count.
    missing = []  # The result.
    above = False  # Whether the line above was a comment of its own.
    text = None  # The sign that ends the longer text we are in, if any.
    block = False  # Whether we are inside a comment of several lines.
    for number, line in enumerate(path.read_text().splitlines(), 1):  # From top to bottom.
        inside = text is not None  # Remember how the line began.
        for mark in ('"""', "`") if kind in SLASHES else ('"""',) if kind == ".py" else ():  # Signs around longer texts.
            if text in (None, mark) and line.count(mark) % 2:  # An odd number opens or closes one.
                text = None if text else mark  # Switch.
        begins = {".css": "/*"}.get(kind, "<!--") if kind == ".css" or kind in MARKUP else "\0"  # How a long comment begins.
        ends = {".css": "*/"}.get(kind, "-->")  # How it ends.
        was_block = block  # Remember this as well.
        if begins in line and ends not in line.split(begins)[-1]:  # It goes on below.
            block = True  # Everything is a comment from here.
        elif block and ends in line:  # It ends here.
            block = False  # Code follows.
        bare = line.strip()  # Without the indentation.
        own = bare.startswith(("//", "#", ";", "/*", "<!--", '"""')) or was_block or (inside and kind == ".py")  # A line that is nothing but a comment.
        if bare and not own and not inside and not CLOSING.match(line) and not comment_in(line, kind) and not above:  # Code without an explanation.
            missing.append((number, bare))  # Report it.
        above = own or (above and not bare)  # An empty line does not separate them.
    return missing  # Empty if all is well.


def main():
    """Checks every file and lists the gaps."""
    kinds = SLASHES | HASHES | MARKUP | {".css"}  # Everything that is code.
    files = [path for path in sorted(ROOT.rglob("*")) if path.suffix in kinds and not SKIP & set(path.relative_to(ROOT).parts)]  # All source files.
    total = 0  # Counts the gaps.
    for path in files:  # One after the other.
        for number, line in undocumented(path):  # Each gap.
            total += 1  # Count it.
            print(f"{path.relative_to(ROOT)}:{number}: {line[:100]}")  # Say where.
    print(f"{len(files)} files checked, {total} undocumented lines")  # The summary.
    sys.exit(1 if total else 0)  # Fails the build if there is a gap.


main()  # Go.
