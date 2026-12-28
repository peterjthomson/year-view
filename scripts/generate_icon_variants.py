"""Generate appearance assets from Year View's existing 5 × 6 calendar mark.

No image libraries required. The default iOS icon and legacy macOS iconset
remain untouched; the mask is supplied by the system for modern variants.
"""
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SIZE = 1024
ASSETS = ROOT / "YearView/Assets.xcassets/AppIcon.appiconset"
LAYERS = ROOT / "Resources/IconLayers"
COLS = [(247, 341), (356, 450), (465, 559), (574, 668), (683, 777)]
ROWS = [(241, 325), (340, 417), (432, 509), (524, 601), (616, 693), (708, 785)]


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def write_png(path, *, transparent):
    # RGBA foreground for Dark (Apple supplies the dark background); opaque
    # monochrome for Tinted (Apple maps the luminance into the selected tint).
    color_type = 6 if transparent else 2
    background = b"\x00\x00\x00\x00" if transparent else b"\x00\x00\x00"
    foreground = b"\xff\xff\xff\xff" if transparent else b"\xff\xff\xff"
    output = bytearray()
    for y in range(SIZE):
        line = bytearray(background * SIZE)
        if any(top <= y < bottom for top, bottom in ROWS):
            for left, right in COLS:
                channels = len(foreground)
                line[left * channels:right * channels] = foreground * (right - left)
        output.extend(b"\x00" + line)
    header = struct.pack(">IIBBBBB", SIZE, SIZE, 8, color_type, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) +
                     chunk(b"sRGB", b"\x00") + chunk(b"IDAT", zlib.compress(output, 9)) + chunk(b"IEND", b""))


def main():
    write_png(ASSETS / "AppIcon-iOS-Dark.png", transparent=True)
    write_png(ASSETS / "AppIcon-iOS-Tinted.png", transparent=False)

    # Unmasked, flat SVG layer ready to import into Apple's Icon Composer.
    # Existing default art is unchanged and legacy macOS assets stay active.
    rectangles = "\n".join(
        f'  <rect x="{left}" y="{top}" width="{right - left}" height="{bottom - top}"/>'
        for top, bottom in ROWS for left, right in COLS
    )
    LAYERS.mkdir(exist_ok=True)
    (LAYERS / "CalendarGrid.svg").write_text(
        '<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\n'
        ' <g fill="#fff">\n' + rectangles + '\n </g>\n</svg>\n'
    )


if __name__ == "__main__":
    main()
