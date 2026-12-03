"""Rebuild the HUD texture pages from the existing portable RGBA source sheets.

An existing skin's hud-page.lua records its measured working set. To refresh
that selection, pass --skin and one or more stock fixture draw-stream files.
The installer and package builder need only the checked-in outputs.
"""
import argparse
import hashlib
import io
import re
from pathlib import Path

from PIL import Image
from portable_layouts import HEADER, ROOT, literal, read_lua


def arrange(images):
    """Fit whole sheets and one clamp-to-edge texel into a single tight page."""
    pieces = sorted(((name, im.width + 2, im.height + 2) for name, im in images.items()),
                    key=lambda piece: (-piece[2], -piece[1], piece[0]))
    best = None
    # All possible widths ending at a source boundary are sums of padded
    # widths. Avoid stepping through thousands of unrelated pixel widths.
    widths = {0}
    for _, sw, _ in pieces:
        widths |= {w + sw for w in widths if w + sw <= 2048}
    for width in sorted(widths):
        if width < max(p[1] for p in pieces):
            continue
        positions, placed = {}, []
        for name, sw, sh in pieces:
            candidates = []
            for x in {0, *(right for _, _, right, _ in placed)}:
                if x + sw > width:
                    continue
                top = max((bottom for left, _, right, bottom in placed
                           if x < right and x + sw > left), default=0)
                candidates.append((top, x))
            top, x = min(candidates)
            placed.append((x, top, x + sw, top + sh))
            positions[name] = [x + 1, top + 1, sw - 2, sh - 2]
        width = max(r for _, _, r, _ in placed)
        height = max(b for _, _, _, b in placed)
        if height <= 2048:
            score = width * height, max(width, height), width
            if best is None or score < best[0]:
                best = score, (width, height), positions
    if best is None:
        raise ValueError("The selected HUD artwork exceeds one 2048x2048 page")
    return best[1:]


def bake(assets, keys):
    images = {}
    for key in sorted(keys):
        if not re.fullmatch(r"assets/[0-9a-f]{64}\.png", key):
            raise ValueError(f"Invalid source asset {key}")
        with Image.open(assets / key[7:]) as source:
            images[key] = source.convert("RGBA")
    size, cells = arrange(images)
    page = Image.new("RGBA", size)
    for key, (x, y, w, h) in cells.items():
        source = images[key]
        page.paste(source, (x, y))
        for sy, dy in ((0, y - 1), (h - 1, y + h)):
            page.paste(source.crop((0, sy, w, sy + 1)), (x, dy))
        for sx, dx in ((0, x - 1), (w - 1, x + w)):
            page.paste(source.crop((sx, 0, sx + 1, h)), (dx, y))
            for sy, dy in ((0, y - 1), (h - 1, y + h)):
                page.putpixel((dx, dy), source.getpixel((sx, sy)))
    buffer = io.BytesIO()
    page.save(buffer, format="PNG", compress_level=9, optimize=True)
    data = buffer.getvalue()
    with Image.open(io.BytesIO(data)) as decoded:
        for key, (x, y, w, h) in cells.items():
            original = images[key]
            for left, top, right, bottom in ((0, 0, w, h), (-1, 0, 0, h), (w, 0, w+1, h),
                                              (-1, -1, w+1, 0), (-1, h, w+1, h+1)):
                crop = decoded.crop((x+left, y+top, x+right, y+bottom))
                if (left, top, right, bottom) == (0, 0, w, h):
                    expected = original.tobytes()
                else:
                    expected = bytes(c for v in range(top, bottom) for u in range(left, right)
                                     for c in original.getpixel((max(0, min(w-1, u)), max(0, min(h-1, v)))))
                if crop.tobytes() != expected:
                    raise ValueError(f"HUD page changed source pixels or edge samples for {key}")
    return size, cells, data


def write_skin(root, skin, keys):
    folder = root / "layouts" / skin
    if folder.parent != root / "layouts" or not (folder / "index.lua").is_file():
        raise ValueError("Unknown packaged skin")
    (w, h), cells, data = bake(root / "assets", keys)
    filename = hashlib.sha256(data).hexdigest() + ".png"
    pages = root / "assets/pages"
    pages.mkdir(exist_ok=True)
    (pages / (skin + ".png")).write_bytes(data)
    definition = dict(skin=skin, path="assets/" + filename, w=w, h=h, cells=cells)
    (folder / "hud-page.lua").write_text(HEADER + literal(definition) + "\n", encoding="utf-8", newline="\n")
    return filename


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--skin")
    parser.add_argument("--draw-stream", action="append", type=Path)
    args = parser.parse_args()
    if args.draw_stream:
        if not args.skin:
            parser.error("--draw-stream requires --skin")
        names = set()
        for stream in args.draw_stream:
            names.update(re.findall(r"^DRAW [^\n]+?\b([0-9a-f]{64}\.png)#", stream.read_text(), re.M))
        write_skin(ROOT, args.skin, {"assets/" + name for name in names})
    else:
        for definition in sorted((ROOT / "layouts").glob("*/hud-page.lua")):
            if not args.skin or args.skin == definition.parent.name:
                write_skin(ROOT, definition.parent.name, read_lua(definition)["cells"])
