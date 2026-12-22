#!/usr/bin/env python3
"""Lint the ASH sources. With a KoLmafia jar or executable, also run the suite."""

import argparse
import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
IMPORT_DIRS = ("relay", "scripts")

STATEMENTS = {
    "if", "while", "foreach", "for", "switch", "case", "return", "repeat",
    "until", "else", "elseif", "try", "finally", "catch", "do", "in", "by",
    "remove", "new", "exit", "break", "continue", "sort", "default", "typedef",
    "static", "and", "or", "not", "delete", "print",
}

TYPES = {
    "void", "boolean", "int", "float", "string", "buffer", "matcher", "item",
    "effect", "skill", "familiar", "location", "monster", "slot", "element",
    "class", "stat", "phylum", "coinmaster", "thrall", "servant", "vykea",
    "path", "bounty", "modifier", "record", "aggregate",
}

DEF = re.compile(
    r"^[ \t]*([A-Za-z_][A-Za-z0-9_]*)(?:\s*\[[^\]]*\])?\s+([a-zA-Z_][a-zA-Z0-9_]*)\s*\(",
    re.M,
)
CALL = re.compile(r"(?<![A-Za-z0-9_$.])(?<!new )([a-zA-Z_][a-zA-Z0-9_]*)\s*\(")
RECORD = re.compile(r"^[ \t]*record\s+([a-zA-Z_][a-zA-Z0-9_]*)", re.M)
IMPORT = re.compile(r"^\s*import\s+<([^>]+)>", re.M)

# From KoLmafia Parser.reservedWords. Fields may use these, variables may not.
RESERVED = {
    "aggregate", "boolean", "bounty", "break", "buffer", "by", "case",
    "catch", "class", "coinmaster", "contains", "continue", "default",
    "downto", "effect", "element", "else", "exit", "false", "familiar",
    "finally", "float", "for", "foreach", "from", "if", "in", "int",
    "item", "location", "matcher", "modifier", "monster", "new", "path",
    "phylum", "record", "remove", "repeat", "return", "rng", "servant",
    "skill", "slot", "stat", "static", "string", "switch", "thrall",
    "true", "try", "typedef", "until", "upto", "var", "void", "vykea",
    "while",
}

DECL = re.compile(
    r"\b([A-Za-z_][A-Za-z0-9_]*)(\s*\[[^\]]*\])?\s+(?:\.\.\.\s*)?([A-Za-z_][A-Za-z0-9_]*)\s*(?=[;=,)])"
)

RECORD_BODY = re.compile(r"\brecord\s+[A-Za-z_][A-Za-z0-9_]*\s*\{[^}]*\}", re.S)
PLURAL = re.compile(r"\$[A-Za-z_][A-Za-z0-9_]*\s*\[[^\]]*\]", re.S)

# Match strings before comments so // inside an XPath cannot hide a call.
NON_CODE = re.compile(r'"(?:[^"\\\n]|\\.)*"|//[^\n]*')


def mask(match):
    return "0" + "\n" * match[0].count("\n")


def lint(files):
    sources = {p: NON_CODE.sub(mask, p.read_text(encoding="utf-8")) for p in files}
    imports = {}
    definitions = {}
    problems = []
    for path, code in sources.items():
        imports[path] = set()
        for name in IMPORT.findall(code):
            targets = [Path(folder) / name for folder in IMPORT_DIRS]
            matches = [target for target in targets if target in sources]
            if len(matches) != 1:
                problems.append(f"{path}: expected one installed copy of <{name}>")
            imports[path].update(matches)

        names = {name.lower(): 0 for name in RECORD.findall(code)}
        for match in DEF.finditer(code):
            if match[1].lower() not in STATEMENTS:
                names.setdefault(match[2].lower(), match.start())
        definitions[path] = names

        declarations = PLURAL.sub(mask, RECORD_BODY.sub(mask, code))
        for number, line in enumerate(declarations.splitlines(), 1):
            for kind, _, name in DECL.findall(line):
                if kind.lower() in RESERVED - TYPES:
                    continue
                if name.lower() in RESERVED:
                    problems.append(f"{path}:{number}: reserved variable name {name}")

    all_names = set().union(*definitions.values())
    for path, code in sources.items():
        pending = list(imports[path])
        seen = {path}
        available = set()
        while pending:
            dep = pending.pop()
            if dep not in seen:
                seen.add(dep)
                available.update(definitions[dep])
                pending.extend(imports[dep])

        for call in CALL.finditer(code):
            name = call[1].lower()
            if name in STATEMENTS or name in TYPES or name in available:
                continue
            # ASH builtins are lowercase. Project functions use mixed case.
            if name not in all_names and call[1] == name:
                continue
            position = definitions[path].get(name)
            if position is None or position > call.start():
                line = code.count("\n", 0, call.start()) + 1
                problems.append(f"{path}:{line}: {call[1]}() not defined or imported before use")
    return problems


def run_client(client):
    """Use an isolated installation. KoLmafia may exit zero on ASH errors."""
    command = ["java", "-jar", str(client)] if client.suffix == ".jar" else [str(client)]
    scripts = sorted(p.name for p in Path("scripts").glob("*.ash"))
    scripts.extend(["lchat.ash", "mchat.ash", "proc_public.ash"])
    commands = [f"verify {name}" for name in scripts] + ["exit"]
    with TemporaryDirectory() as work:
        Path(work, "settings").mkdir()
        subprocess.run(["sh", "tools/dev-install.sh", work], check=True)
        opts = '-DuseCWDasROOT=true -Djava.awt.headless=true -Duser.home="' + work + '"'
        result = subprocess.run(
            [*command, "--CLI", "tests/proc_name.test.ash"],
            input="\n".join(commands) + "\n", cwd=work,
            env={**os.environ, "JAVA_TOOL_OPTIONS": opts}, timeout=90,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
        )

    output = result.stdout
    passed = re.search(r"^proc_name: all cases passed \(\d+\)", output, re.M)
    if result.returncode or not passed or output.count("Script verification complete.") != len(scripts):
        sys.exit(output + "\nKoLmafia tests or script verification failed.")
    print(f"{passed[0]}, verified {len(scripts)} entry points")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("client", nargs="?", type=Path, help="KoLmafia jar or executable")
    args = parser.parse_args()
    if args.client:
        args.client = args.client.resolve()
        if not args.client.is_file():
            parser.error(f"cannot find {args.client}")
    os.chdir(ROOT)
    files = sorted(p for folder in (*IMPORT_DIRS, "tests") for p in Path(folder).rglob("*.ash"))
    problems = lint(files)
    if problems:
        sys.exit("\n".join(problems))
    print(f"Static checks passed for {len(files)} ASH files", flush=True)
    if args.client:
        run_client(args.client)


if __name__ == "__main__":
    main()
