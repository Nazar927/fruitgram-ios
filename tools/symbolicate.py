"""Puts function names of the app into files made by the "sample" tool.

Usage: python3 symbolicate.py <folder with .dSYM> file...
"""
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

UNKNOWN = re.compile(r"\?\?\?\s+\(in ([^)]+)\)\s+load address (0x[0-9a-f]+) \+ (0x[0-9a-f]+)")
OTHER_NAMES = {"Fruitgram": "Telegram"}


def main():
    symbols = {p.name: p for p in Path(sys.argv[1]).rglob("Contents/Resources/DWARF/*")}
    print("symbols for:", ", ".join(sorted(symbols)))
    for name in sys.argv[2:]:
        path = Path(name)
        text = path.read_text(errors="replace")
        wanted = defaultdict(set)
        for image, base, offset in UNKNOWN.findall(text):
            wanted[image, base].add(offset)
        names = {}
        for (image, base), offsets in wanted.items():
            dwarf = symbols.get(image) or symbols.get(OTHER_NAMES.get(image, ""))
            if dwarf is None:
                continue
            offsets = sorted(offsets)
            # The address of a call is right before the address it returns to.
            found = subprocess.run(["atos", "-arch", "arm64", "-o", str(dwarf), "-l", base]
                                   + [hex(int(base, 16) + int(o, 16) - 4) for o in offsets],
                                   capture_output=True, text=True).stdout.splitlines()
            names.update({(image, base, o): f for o, f in zip(offsets, found)})
        text = UNKNOWN.sub(lambda m: names.get(m.groups(), m.group(0)), text)
        path.write_text(text)
        print(f"{path.name}: {len(names)} names")


main()
