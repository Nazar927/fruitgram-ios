"""Exit code 0 when a screenshot is almost one plain colour (nothing opened).

Usage: python3 blank_screen.py screenshot.png [left top right bottom]
The numbers are shares of the screen (0..1): only this part is looked at.
"""
import collections
import struct
import subprocess
import sys
import tempfile
from pathlib import Path


def pixels(data, part=(0, 0, 1, 1)):
    start, = struct.unpack_from("<I", data, 10)
    width, height = struct.unpack_from("<2i", data, 18)
    depth = struct.unpack_from("<H", data, 28)[0] // 8
    line = (width * depth + 3) // 4 * 4
    rows, left, right = abs(height), int(part[0] * width), int(part[2] * width)
    for row in range(int(part[1] * rows), int(part[3] * rows)):
        # The usual BMP goes from the bottom up.
        y = rows - 1 - row if height > 0 else row
        for x in range(left, right):
            at = start + y * line + x * depth
            yield data[at:at + 3]


def main():
    small = Path(tempfile.mkdtemp()) / "small.bmp"
    done = subprocess.run(["sips", "-s", "format", "bmp", "-Z", "200", sys.argv[1], "--out", str(small)],
                          capture_output=True)
    if done.returncode != 0 or not small.exists():
        print("no screenshot to look at")
        return 1
    part = tuple(float(item) for item in sys.argv[2:6]) or (0, 0, 1, 1)
    counts = collections.Counter(pixels(small.read_bytes(), part))
    share = counts.most_common(1)[0][1] / sum(counts.values())
    return 0 if share > (0.97 if len(sys.argv) == 2 else 0.99) else 1


if __name__ == "__main__":
    sys.exit(main())
