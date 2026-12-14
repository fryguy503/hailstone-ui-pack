"""Compare every catalogued UI on an offline Hailstone repaint fixture.

The caller supplies the fixture built for their client, its installed Modern UI
and the installed addon profiles. All settings, logs and captures produced here
go to a new output directory.
"""
import argparse
import csv
import hashlib
import json
import math
import struct
from functools import lru_cache
from itertools import zip_longest
import os
from pathlib import Path
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from decimal import Decimal
from statistics import median


PRIORITY = ("default", "duxaui-stock", "nemesis-stock", "vert-stock")
METRICS = ("lua.p50", "lua.p95", "lua.p99", "lua.allocB", "vertices", "commands")
SCENES = ("hud20", "hud20-dynamic", "inventory")
HUD_BUDGET = {"hud20": ("lua.p50", Decimal("1.10")), "hud20-dynamic": ("lua.p95", Decimal("1.20"))}
VERIFY_PACK = """assert(not hs.UI.plugins.Get("plugin:ui-pack-native"))
local context = assert(rawget(_G, "hailstone_skin_context"))
return "ok " .. string.lower(context.profile.id)
"""
VERIFY_MODERN = """assert(not rawget(_G, "hailstone_skin_context"))
assert(hs.UI.windows.Shown("OptionsWindow") ~= true)
return "ok modern"
"""
CLOSE = """for _,screen in ipairs({"BreathWindow","PlayerWindow","GroupWindow","TargetWindow","ExtendedTargetWnd","Chat1","BuffWindow","ShortDurationBuffWindow","CastSpellWnd","HotButtonWnd","CastingWindow","AggroMeterWnd","CompassWindow","EQMainWnd","InventoryWindow"}) do
  hs.UI.windows.Show(screen,false)
end
ui.SetSetting("hud.minimap","0")
return "ready closed"
"""


def write_csv(path, rows):
    with path.open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(file, fieldnames=rows[0])
        writer.writeheader()
        writer.writerows(rows)


def evaluate_budget(rows, skins):
    """Score already verified cached HUD samples, including csv.DictReader rows.

    Use one shared Modern control series per scene. The caller verifies replay
    in each fixture log before supplying the timings. A trial ID is optional
    for independent sweeps. Reject incomplete or malformed comparisons.
    """
    skins = list(skins)
    if (not skins or any(not isinstance(skin, str) or not skin.strip() or skin.casefold() == "modern" for skin in skins)
            or len({skin.casefold() for skin in skins}) != len(skins)):
        raise ValueError("Expected a nonempty list of unique candidate skins separate from Modern")
    samples = {}
    trials = set()
    for row in rows:
        scene, variant = row.get("scene"), row.get("variant")
        if scene not in HUD_BUDGET or variant not in ("modern", "new"):
            continue
        skin = None if variant == "modern" else row.get("skin")
        if variant == "new" and skin not in skins:
            continue
        key = scene, skin
        label = f"{scene} {skin or 'Modern'}"
        if row.get("cached_hud", True) not in (True, "True", "1"):
            raise ValueError(f"Uncached sample for {label}")
        if "trial" in row:
            trial = str(row["trial"])
            if (key, trial) in trials:
                raise ValueError(f"Duplicate trial {trial} for {label}")
            trials.add((key, trial))
        metric = HUD_BUDGET[scene][0]
        try:
            value = float(row[metric])
        except (KeyError, TypeError, ValueError, OverflowError) as exc:
            raise ValueError(f"Missing or invalid {metric} for {label}") from exc
        if not math.isfinite(value) or value <= 0 or isinstance(row[metric], bool):
            raise ValueError(f"Expected finite positive {metric} for {label}, got {value}")
        # Preserve the fixture's decimal rounding at the inclusive thresholds.
        samples.setdefault(key, []).append(Decimal(str(value)))

    results = []
    for skin in skins:
        for scene, (metric, limit) in HUD_BUDGET.items():
            control = samples.get((scene, None))
            candidate = samples.get((scene, skin))
            if not control:
                raise ValueError(f"Missing Modern control for {scene}")
            if not candidate:
                raise ValueError(f"Missing candidate {skin} for {scene}")
            baseline, measured = median(control), median(candidate)
            ratio = float(measured / baseline)
            if not math.isfinite(ratio) or ratio <= 0:
                raise ValueError(f"Invalid {metric} ratio for {skin} in {scene}")
            results.append(dict(skin=skin, scene=scene, metric=metric,
                                modern_trials=len(control), candidate_trials=len(candidate),
                                modern_ms=float(baseline), candidate_ms=float(measured),
                                ratio=ratio, limit=float(limit), passed=measured <= baseline * limit))
    return results


def check_replay(output, replay, log):
    # Closed windows are kept too. Require a callback from the populated HUD.
    kept = re.findall(r"^KEPT (.+) ([1-9]\d*)$", output, re.M)
    if replay and not any(name in {"Player", "Group", "Hotbuttons", "Buffs", "Spell Gems",
                                   "Extended Target", "Chat 1", "Target", "Songs"} for name, _ in kept):
        raise RuntimeError(f"No HUD window replay reported by the fixture: {log}")
    if not replay and kept:
        raise RuntimeError(f"Forced redraw unexpectedly reused a window: {log}")


def paint(args, profile, folder, skin, scene, frames, size=(1920, 1080), scale=1, capture=False, *, replay=None):
    folder.mkdir(parents=True, exist_ok=False)
    modern = skin == "modern"
    end = args.output / ("verify-modern.lua" if modern else "verify-pack.lua")
    setup = folder / "setup.lua"
    setup.write_text(f'ui.SetSetting("hud.scale","{scale:g}")\n' +
                     (CLOSE if scene == "closed" else 'return "ready scaled"'), encoding="utf-8")
    command = [args.fixture, profile, args.builtins, args.game, folder, "modern" if modern else f"addon.ui-pack.{skin}",
               scene, str(frames), "matrix", "-", setup, "*" if capture else "-", end]
    env = dict(os.environ, UI_PACK_QA_WIDTH=str(size[0]), UI_PACK_QA_HEIGHT=str(size[1]))
    if replay is not None:
        env.pop("PACK_REPLAY", None)
        if replay:
            env["PACK_REPLAY"] = "1"
    if args.timing_workers > 1 and not capture:
        env["UI_PACK_QA_TIMING_GATE"] = "1"
    log = folder / "run.log"
    with log.open("wb") as file:
        result = subprocess.run(command, env=env, stdout=file, stderr=subprocess.STDOUT)
    output = log.read_text(encoding="utf-8", errors="replace")
    if (result.returncode or f"FINISH ok {skin}" not in output.splitlines()
            or re.search(r"\[error\]|runtime error|stack traceback|Lua error:", output, re.I)):
        raise RuntimeError(f"{skin} {scene} failed. See {log}")
    if args.timing_workers > 1 and not capture and "TIMING serialized core mask " not in output:
        raise RuntimeError(f"Fixture does not support serialized timing on a reserved core: {log}")
    if replay is not None and (getattr(args, "mode", None) != "performance" or scene in HUD_BUDGET):
        check_replay(output, replay, log)
    try:
        stats = next(line for line in output.splitlines() if line.startswith("RESULT ")).split()
        return {key: float(stats[stats.index(key) + 1]) for key in METRICS}
    except (StopIteration, IndexError, ValueError) as exc:
        raise RuntimeError(f"Missing or invalid fixture results in {log}") from exc


ASSET_NAME = re.compile(r"[0-9a-f]{64}\.png")
UV_TEXEL_TOLERANCE = 0.00035


@lru_cache(maxsize=64)
def skin_directory(profile, skin):
    root = profile / "ui-addons/ui-pack/ui"
    matches = [path for path in root.iterdir() if path.is_dir() and path.name.casefold() == skin.casefold()]
    if len(matches) != 1:
        raise ValueError(f"Missing or ambiguous installed skin {skin!r} in {root}")
    return matches[0]


@lru_cache(maxsize=64)
def installed_page(profile, skin):
    from PIL import Image
    from portable_layouts import read_lua
    folder = skin_directory(profile, skin)
    path = folder / "lib/layouts/hud-page.lua"
    if not path.exists():
        return None
    page = read_lua(path)
    if (page["skin"].casefold() != skin.casefold() or
            not re.fullmatch(r"assets/[0-9a-f]{64}\.png", page["path"])):
        raise ValueError(f"Invalid HUD page in {path}")
    atlas = folder / page["path"]
    page_name = atlas.name
    if hashlib.sha256(atlas.read_bytes()).hexdigest() != atlas.stem:
        raise ValueError(f"HUD page digest mismatch in {atlas}")
    with Image.open(atlas) as image:
        if image.size != (page["w"], page["h"]):
            raise ValueError(f"HUD page dimensions differ from {path}")
        rgba = image.convert("RGBA")
        for name, (x, y, w, h) in page["cells"].items():
            if (not re.fullmatch(r"assets/[0-9a-f]{64}\.png", name) or
                    not (0 < w and 0 < h and 0 <= x <= rgba.width-w and 0 <= y <= rgba.height-h)):
                raise ValueError(f"Invalid HUD page cell {name} in {path}")
            crop = rgba.crop((x, y, x+w, y+h))
            digest = hashlib.sha256(struct.pack("<II", w, h) + crop.tobytes()).hexdigest()
            if digest != Path(name).stem:
                raise ValueError(f"HUD page cell does not contain {name} in {atlas}")
    return page_name + "#" + atlas.stem, page


@lru_cache(maxsize=2048)
def source_texture(profile, skin, token):
    name, separator, expected = token.partition("#")
    if not separator or not ASSET_NAME.fullmatch(name):
        raise ValueError(f"Invalid standalone texture identity {token!r}")
    for folder in (skin_directory(profile, skin), skin_directory(profile, "default")):
        file = folder / "assets" / name
        if file.is_file():
            if hashlib.sha256(file.read_bytes()).hexdigest() != expected:
                break
            from PIL import Image
            with Image.open(file) as image:
                rgba = image.convert("RGBA")
                digest = hashlib.sha256(struct.pack("<II", *rgba.size) + rgba.tobytes()).hexdigest()
                if digest == file.stem:
                    return "assets/" + name, rgba.size
            break
    raise ValueError(f"Standalone texture identity differs from the installed {token!r}")


def source_coordinates(profile, skin, token, points):
    page_info = installed_page(profile, skin)
    if page_info is None or page_info[0] != token:
        name, (w, h) = source_texture(profile, skin, token)
        return name, [(u*w, v*h) for u, v in points]
    page = page_info[1]
    coords = [(u*page["w"], v*page["h"]) for u, v in points]
    matches = []
    for name, (x, y, w, h) in page["cells"].items():
        if all(x-UV_TEXEL_TOLERANCE <= u <= x+w+UV_TEXEL_TOLERANCE and
               y-UV_TEXEL_TOLERANCE <= v <= y+h+UV_TEXEL_TOLERANCE for u, v in coords):
            matches.append((name, [(u-x, v-y) for u, v in coords]))
    if len(matches) != 1:
        raise ValueError(f"Triangle does not belong to exactly one cell in {page['path']}")
    return matches[0]


def compare_triangles(reference, candidate, skin, old, new):
    remapped = []
    maximum_error = 0.0
    triangles = 0
    owner = "unlabelled draw list"
    with (old/"visible-stream.txt").open(encoding="utf-8") as before, (new/"visible-stream.txt").open(encoding="utf-8") as after:
        for a, b in zip_longest(before, after):
            if a and a.startswith("LIST "):
                # Prefer ImGui's stable ID over a chat title or character name.
                owner = a[5:].strip().rsplit("###", 1)[-1]
            if a and a.startswith("TRI "):
                triangles += 1
            if a == b:
                continue
            where = f"{owner}, triangle {triangles}"
            if not a or not b or not a.startswith("TRI ") or not b.startswith("TRI "):
                if a and b and a.startswith("V ") and b.startswith("V "):
                    first, second = a.split(), b.split()
                    if len(first) == len(second) == 6:
                        labels = ("x", "y", "u", "v", "color")
                        for label, left, right in zip(labels, first[1:], second[1:]):
                            if left != right:
                                raise ValueError(f"{where}, vertex {label} differs ({left} vs {right})")
                raise ValueError(f"{where}, triangle order, vertex, or window differs")
            left, right = a.split(), b.split()
            if len(left) != 6 or len(right) != 6 or left[2:] != right[2:] or left[1] == right[1]:
                raise ValueError(f"{where}, triangle clipping or identity differs")
            if not any(page and page[0] == token for page, token in
                       ((installed_page(reference, skin), left[1]), (installed_page(candidate, skin), right[1]))):
                raise ValueError("Triangle texture changed without a HUD page")
            uv_a, uv_b, vertices = [], [], []
            for _ in range(3):
                v1, v2 = before.readline().split(), after.readline().split()
                if (len(v1) != 6 or len(v2) != 6 or v1[0] != "V" or
                        v1[:3] != v2[:3] or v1[5:] != v2[5:]):
                    raise ValueError(f"{where}, triangle geometry or vertex color differs")
                vertices.append(tuple(map(float.fromhex, v1[1:3])))
                uv_a.append(tuple(map(float.fromhex, v1[3:5])))
                uv_b.append(tuple(map(float.fromhex, v2[3:5])))
            name_a, points_a = source_coordinates(reference, skin, left[1], uv_a)
            name_b, points_b = source_coordinates(candidate, skin, right[1], uv_b)
            if name_a != name_b:
                raise ValueError(f"Original texture changed from {name_a} to {name_b}")
            for (ax, ay), (bx, by) in zip(points_a, points_b):
                for delta in (abs(ax-bx), abs(ay-by)):
                    if not delta < UV_TEXEL_TOLERANCE:
                        raise ValueError(f"Source UV changed by {delta} texels on {name_a}")
                    maximum_error = max(maximum_error, delta)
            xs, ys = zip(*vertices)
            x0, y0, x1, y1 = map(float.fromhex, left[2:])
            remapped.append((math.floor(max(x0, min(xs))), math.floor(max(y0, min(ys))),
                             math.ceil(min(x1, max(xs))), math.ceil(min(y1, max(ys)))))
    if not triangles:
        raise ValueError("No visible triangles captured")
    return remapped, maximum_error


def compare_captures(reference, candidate, skin, old, new, size):
    from PIL import Image, ImageChops, ImageDraw
    error = ""
    try:
        rectangles, epsilon = compare_triangles(reference, candidate, skin, old, new)
    except ValueError as exc:
        error, rectangles, epsilon = str(exc), [], 0.0
    with Image.open(old/"capture.png") as before, Image.open(new/"capture.png") as after:
        if before.size != size or after.size != size:
            raise ValueError(f"Fixture did not honor {size} in {new}")
        difference = ImageChops.difference(before.convert("RGB"), after.convert("RGB"))
        bounds = difference.getbbox()
        peak = max(hi for _, hi in difference.getextrema())
        pixels = peak == 0
        if peak == 1 and rectangles:
            # Round only pixels touched by a remapped, clipped triangle's screen bounds.
            affected = Image.new("L", size)
            draw = ImageDraw.Draw(affected)
            for x0, y0, x1, y1 in rectangles:
                if x0 < x1 and y0 < y1:
                    draw.rectangle((x0, y0, x1-1, y1-1), fill=255)
            pixels = Image.composite(Image.new("RGB", size), difference, affected).getbbox() is None
    icons = (old/"icons.csv").read_bytes() == (new/"icons.csv").read_bytes()
    if icons:
        with (new/"icons.csv").open(encoding="utf-8", newline="") as file:
            records = csv.DictReader(file)
            if records.fieldnames != ["window", "sheet", "x", "y", "w", "h", "u0", "v0", "u1", "v1"]:
                raise ValueError(f"Invalid spell icon capture in {new}")
            icons = False
            for icon in records:
                w, h = float(icon["w"]), float(icon["h"])
                icons = w > 0 and h > 0 and abs(w - h) <= 0.001
                if not icons:
                    break
    return dict(pixels=pixels, geometry=not error, icons=icons, max_rgb_difference=peak,
                remapped_triangles=len(rectangles), max_source_texel_error=epsilon,
                difference_bounds=str(bounds or ""), geometry_error=error)


def compare(args, case):
    skin, scene, size, scale = case
    name = f"{skin}_{scene}_{size[0]}x{size[1]}_{scale:g}"
    folder = args.output / name
    for label, data in (("reference", args.reference), ("candidate", args.candidate)):
        paint(args, data, folder / label, skin, scene, 12, size, scale, capture=True,
              replay=args.mode == "replay" and label == "candidate")
    row = dict(skin=skin, scene=scene, width=size[0], height=size[1], hud_scale=scale,
               **compare_captures(args.reference, args.candidate, skin, folder/"reference", folder/"candidate", size),
               image=f"{name}/candidate/capture.png")
    (folder / "result.json").write_text(json.dumps(row), encoding="utf-8")
    print(name, "pixels", row["pixels"], "triangles", row["geometry"], "icons", row["icons"], flush=True)
    return row


def appearance(args, skins):
    cases = [(skin, scene, size, scale) for skin in skins for scene in ("hud20", "inventory")
             for size, scale in (((1920, 1080), 1), ((1280, 720), 1.25))]
    cases += [(skin, "hud20-dynamic", (1920, 1080), 1) for skin in PRIORITY]
    cases += [(skin, "inventory", (1600, 900), 0.75) for skin in PRIORITY]
    rows = []
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        for row in pool.map(lambda case: compare(args, case), cases):
            rows.append(row)
            write_csv(args.output / "summary.csv", rows)
            if row["geometry_error"]:
                print(f"{row['image']} {row['geometry_error']}", file=sys.stderr)
    return all(row["pixels"] and row["geometry"] and row["icons"] for row in rows)


def performance(args, skins):
    budget = getattr(args, "check_budget", False)
    cached = budget or getattr(args, "cached_hud", False)

    def sample(case):
        skin, scene, variant, trial = case
        profile = args.prior if variant == "old" else args.candidate
        folder = args.output / f"{skin}-{variant}-{scene}-{trial}"
        stats = paint(args, profile, folder, "modern" if variant == "modern" else skin, scene, args.frames,
                      replay=True if cached else None)
        if cached:
            stats["cached_hud"] = True
        print(scene, skin, variant, trial, stats["lua.p50"], stats["lua.allocB"], flush=True)
        return dict(skin=skin, scene=scene, variant=variant, trial=trial, **stats)

    cases = []
    for scene in (*SCENES, "idle", "closed"):
        group = PRIORITY if scene in ("idle", "closed") else skins
        cases.append(("default", scene, "modern", 1))
        for i, skin in enumerate(group):
            versions = ["old", "new"] if args.prior and skin in PRIORITY else ["new"]
            if i % 2: versions.reverse()
            for version in versions:
                cases.append((skin, scene, version, 1))
            if skin in PRIORITY:
                for version in reversed(versions):
                    cases.append((skin, scene, version, 2))
            if budget and scene in HUD_BUDGET:
                # Match the three Modern controls for every scored skin.
                if skin not in PRIORITY:
                    cases.append((skin, scene, "new", 2))
                cases.append((skin, scene, "new", 3))
            if i + 1 == len(group) // 2: cases.append(("default", scene, "modern", 2))
        cases.append(("default", scene, "modern", 3))
    rows = []
    with ThreadPoolExecutor(max_workers=args.timing_workers) as pool:
        for row in pool.map(sample, cases):
            rows.append(row)
            write_csv(args.output / "samples.csv", rows)
    if budget:
        results = evaluate_budget(rows, skins)
        report = args.output / "budget.csv"
        write_csv(report, results)
        failed = [row for row in results if not row["passed"]]
        for row in failed:
            print(f"FAIL {row['skin']} {row['scene']} {row['metric']} "
                  f"{row['candidate_ms']:g} ms vs Modern {row['modern_ms']:g} ms "
                  f"({row['ratio']}x exceeds {row['limit']:g}x)", file=sys.stderr)
        print(f"Cached HUD budget {len(results)-len(failed)}/{len(results)} passed. See {report}")
        return not failed
    return True


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("appearance", "replay", "performance"),
                        help="replay compares the candidate's forced redraw with cached HUD draws")
    for name in ("fixture", "candidate", "builtins", "game", "output"):
        parser.add_argument("--" + name, type=Path, required=True)
    parser.add_argument("--catalog", type=Path, default=Path(__file__).resolve().parents[1] / "skins.json")
    parser.add_argument("--reference", type=Path, help="Accepted appearance reference profile")
    parser.add_argument("--prior", type=Path, help="Also benchmark four priority skins from this older release")
    parser.add_argument("--cached-hud", action="store_true",
                        help="Force replay in performance mode and verify cached draws in both HUD scenes")
    parser.add_argument("--check-budget", action="store_true",
                        help="Require each skin's median steady p50 <= 1.10x and changing p95 <= 1.20x Modern "
                             "over three trials. Implies --cached-hud and writes budget.csv")
    parser.add_argument("--frames", type=int, default=240)
    parser.add_argument("--jobs", type=int, default=3, help="Parallel image comparisons; timings run sequentially")
    parser.add_argument("--timing-workers", type=int, default=1,
                        help="Overlap startup using a fixture with serialized single-core sampling")
    args = parser.parse_args(argv)
    if (args.cached_hud or args.check_budget) and args.mode != "performance":
        parser.error("--cached-hud and --check-budget require performance mode")
    if args.mode == "appearance" and args.reference is None:
        parser.error("appearance requires --reference")
    if args.mode == "replay":
        if args.reference or args.prior:
            parser.error("replay uses the same installed --candidate for both draws")
        args.reference = args.candidate
    if min(args.frames, args.jobs, args.timing_workers) < 1:
        parser.error("frame and worker counts must be positive")
    ids = [skin["id"].lower() for skin in json.loads(args.catalog.read_text(encoding="utf-8"))["skins"]]
    if args.check_budget and ("modern" in ids or any(not skin.strip() for skin in ids)):
        parser.error("a budget requires named candidate skins separate from the Modern control")
    if not set(PRIORITY).issubset(ids) or len(ids) != len(set(ids)):
        parser.error("catalog must contain each priority skin and unique IDs")
    skins = list(PRIORITY) + [name for name in ids if name not in PRIORITY]
    args.output.mkdir(parents=True, exist_ok=False)
    (args.output / "verify-pack.lua").write_text(VERIFY_PACK, encoding="utf-8")
    (args.output / "verify-modern.lua").write_text(VERIFY_MODERN, encoding="utf-8")
    try:
        return 0 if (performance if args.mode == "performance" else appearance)(args, skins) else 1
    except (RuntimeError, ValueError) as exc:
        if not (args.cached_hud or args.check_budget):
            raise
        print(f"Cached HUD performance check failed. {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
