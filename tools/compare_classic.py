"""Compare independent classic and Hailstone captures at <skin>/<scene>.png.

Both directories must contain exactly the requested matrix. Supply original,
unscaled 8-bit RGB or opaque RGBA PNGs. Pixel equality cannot establish provenance.
Difference bounds are zero-based with exclusive right and bottom edges.
With --states, supply every <skin>/<scene>-<state>.png combination.
"""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import re

from PIL import Image, ImageChops


ROOT = Path(__file__).resolve().parents[1]


def names(values):
    keys = {name.casefold() for name in values}
    if not keys or len(keys) != len(values) or any(
            not re.fullmatch(r"[a-z0-9][a-z0-9_.-]*", name) for name in keys):
        raise ValueError(f"Invalid or duplicate names: {values}")
    return keys


def inventory(root, skins, scenes, seen, errors):
    files, folders = {}, set()
    for folder in sorted(root.iterdir()):
        skin = folder.name.casefold()
        if skin not in skins:
            errors.append(f"extra entry: {folder}")
            continue
        if skin in folders or folder.resolve() != folder or not folder.is_dir():
            errors.append(f"invalid or aliased skin folder: {folder}")
            continue
        folders.add(skin)
        for path in sorted(folder.iterdir()):
            key = skin, path.stem.casefold()
            if path.suffix.lower() != ".png" or key[1] not in scenes:
                errors.append(f"extra entry: {path}")
                continue
            if key in files or path.resolve() != path or not path.is_file():
                errors.append(f"invalid or aliased capture: {path}")
                continue
            stat = path.stat()
            identity = stat.st_dev, stat.st_ino
            if identity in seen:
                errors.append(f"aliased capture: {path} and {seen[identity]}")
                continue
            seen[identity] = path
            files[key] = path
    return files


def capture(path):
    with path.open("rb") as source:
        header = source.read(25)
        # Pillow silently reduces 16-bit RGB PNGs to eight bits per channel.
        if not header.startswith(b"\x89PNG\r\n\x1a\n") or header[24:] != b"\x08":
            raise ValueError("expected an 8-bit PNG")
        # Pillow's verify() stops before checking the final IEND chunk.
        source.seek(-12, 2)
        if source.read() != b"\0\0\0\0IEND\xaeB\x60\x82":
            raise ValueError("invalid PNG ending")
        with Image.open(source) as image:
            if image.mode not in ("RGB", "RGBA") or image.n_frames != 1 or "transparency" in image.info:
                raise ValueError("expected a single opaque RGB or RGBA PNG")
            image.verify()
        with Image.open(source) as image:
            if image.mode == "RGBA" and image.getchannel("A").getextrema() != (255, 255):
                raise ValueError("non-opaque pixels")
            rgb = image.convert("RGB")
    if all(low == high for low, high in rgb.getextrema()):
        raise ValueError("blank RGB capture")
    return rgb


def compare(classic, candidate, skins, scenes, *, distinct_groups=None):
    errors, seen, passed = [], {}, 0
    sides = [(root, inventory(root, skins, scenes, seen, errors)) for root in (classic, candidate)]
    for skin in sorted(skins):
        state_pixels = {}
        for scene in sorted(scenes):
            name = f"{skin}/{scene}.png"
            pair = []
            for root, files in sides:
                path = files.get((skin, scene))
                if path is None:
                    errors.append(f"missing capture: {root / name}")
                    continue
                try:
                    rgb = capture(path)
                    pair.append(rgb)
                    if distinct_groups is not None:
                        # Compare decoded pixels so PNG metadata and RGB versus
                        # opaque RGBA encoding cannot disguise a reused capture.
                        key = root, distinct_groups[scene], rgb.size, sha256(rgb.tobytes()).digest()
                        if key in state_pixels:
                            errors.append(f"duplicate state pixels: {path} and {state_pixels[key]}")
                        else:
                            state_pixels[key] = path
                except (ValueError, SyntaxError, OSError, Image.DecompressionBombError) as exc:
                    errors.append(f"invalid capture: {path}: {exc}")
            if len(pair) != 2:
                continue
            before, after = pair
            if before.size != after.size:
                errors.append(f"{name} dimensions: classic={before.size} candidate={after.size}")
                continue
            r, g, b = ImageChops.difference(before, after).split()
            mask = ImageChops.lighter(r, ImageChops.lighter(g, b))
            total = mask.width * mask.height
            count = total - mask.histogram()[0]
            print(f"{name} {mask.width}x{mask.height} changed={count}/{total} bounds={mask.getbbox()}")
            if not count:
                passed += 1
    for error in errors:
        print(error)
    required = len(skins) * len(scenes)
    print(f"{passed}/{required} exact pairs, {len(errors)} input errors")
    return passed == required and not errors


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--classic", type=Path, required=True)
    parser.add_argument("--candidate", type=Path, required=True)
    parser.add_argument("--scenes", nargs="+", required=True, help="Required filename stems")
    parser.add_argument("--states", nargs="+", help="Require each named state for every scene, e.g. normal hovered pressed disabled")
    parser.add_argument("--distinct-states", action="store_true",
                        help="Reject repeated RGB captures within each skin and scene on either side")
    parser.add_argument("--skins", nargs="+", help="Explicit subset of skin IDs (default: entire catalog)")
    args = parser.parse_args(argv)
    try:
        catalog = json.loads((ROOT / "skins.json").read_text(encoding="utf-8"))
        ids = names([skin["id"] for skin in catalog["skins"]])
        skins = names(args.skins) if args.skins else ids
        scenes = names(args.scenes)
        distinct_groups = None
        if args.states:
            states = names(args.states)
            # Reject overlapping stems, so one pair cannot satisfy two checks.
            groups = [(f"{scene}-{state}", scene) for scene in scenes for state in states]
            scenes = names([stem for stem, _ in groups])
            if args.distinct_states:
                distinct_groups = dict(groups)
        if args.distinct_states and (not args.states or len(args.states) < 2):
            parser.error("--distinct-states requires at least two named states")
        if not skins <= ids:
            parser.error(f"Unknown skins: {sorted(skins - ids)}")
        classic, candidate = args.classic.resolve(), args.candidate.resolve()
        for root in (classic, candidate):
            if not root.is_dir() or root.is_relative_to(ROOT) or ROOT.is_relative_to(root):
                parser.error(f"Expected an external capture directory: {root}")
        if classic.is_relative_to(candidate) or candidate.is_relative_to(classic):
            parser.error("Capture roots must be distinct and non-overlapping")
        return 0 if compare(classic, candidate, skins, scenes, distinct_groups=distinct_groups) else 1
    except (ValueError, OSError, RuntimeError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    raise SystemExit(main())
