"""Collects the license notices that are only in the comments of OpenCV's sources.

Usage: python3 -I scripts/collect-notices.py <sources of OpenCV> <module>...
Writes each different notice once, with the files that carry it.
"""
import io
import pathlib
import re
import sys

COMMENT = re.compile(r"/\*.*?\*/|(?:^[ \t]*//[^\n]*\n)+", re.S | re.M)
CONDITIONS = re.compile(
    r"redistribution|permission is hereby|permission to use|public domain|warranty|warranties", re.I)


def clean(comment):
    lines = []
    for line in comment.strip().splitlines():
        line = re.sub(r"^\s*(/\*+M?/*|//+[MF]*[/!<]*|\*+(?!\w))?", "", line)
        lines.append(re.sub(r"[\s*/\\]+$", "", line))
    text = "\n".join(lines)
    indent = [len(l) - len(l.lstrip()) for l in lines if l.strip()]
    if indent:
        text = "\n".join(l[min(indent):] for l in lines)
    return re.sub(r"\n{3,}", "\n\n", text).strip("\n")


def main(root, modules):
    found = {}
    for module in modules:
        folder = root / "modules" / module
        for part in ("include", "src", "3rdparty"):
            for file in sorted((folder / part).rglob("*")):
                # OpenCL, CUDA and the tests are not in the library.
                if file.suffix not in (".c", ".cpp", ".h", ".hpp") or not file.is_file():
                    continue
                for match in COMMENT.finditer(file.read_text("utf-8", "replace")):
                    text = clean(match.group())
                    if re.search("copyright", text, re.I) and CONDITIONS.search(text):
                        key = re.sub(r"\W+", " ", text).lower()
                        found.setdefault(key, (text, []))[1].append(file.relative_to(root).as_posix())
    for text, files in found.values():
        more = " and %d more" % (len(files) - 3) if len(files) > 3 else ""
        print("=" * 100)
        print(", ".join(files[:3]) + more)
        print()
        print(text)
        print()


sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", newline="\n")
main(pathlib.Path(sys.argv[1]), sys.argv[2:])
