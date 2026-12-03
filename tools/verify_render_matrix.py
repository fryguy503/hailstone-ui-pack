"""Compare every catalogued UI on an offline Hailstone repaint fixture.

The caller supplies the fixture built for their client, its installed Modern UI
and the installed addon profiles. All settings, logs and captures produced here
go to a new output directory.
"""
import argparse
import csv
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
from concurrent.futures import ThreadPoolExecutor


PRIORITY = ("default", "duxaui-stock", "nemesis-stock", "vert-stock")
METRICS = ("lua.p50", "lua.p95", "lua.p99", "lua.allocB", "vertices", "commands")
SCENES = ("hud20", "hud20-dynamic", "inventory")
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


def paint(args, profile, folder, skin, scene, frames, size=(1920, 1080), scale=1, capture=False):
    folder.mkdir(parents=True, exist_ok=False)
    modern = skin == "modern"
    end = args.output / ("verify-modern.lua" if modern else "verify-pack.lua")
    setup = folder / "setup.lua"
    setup.write_text(f'ui.SetSetting("hud.scale","{scale:g}")\n' +
                     (CLOSE if scene == "closed" else 'return "ready scaled"'), encoding="utf-8")
    command = [args.fixture, profile, args.builtins, args.game, folder, "modern" if modern else f"addon.ui-pack.{skin}",
               scene, str(frames), "matrix", "-", setup, "*" if capture else "-", end]
    env = dict(os.environ, UI_PACK_QA_WIDTH=str(size[0]), UI_PACK_QA_HEIGHT=str(size[1]))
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
    stats = next(line for line in output.splitlines() if line.startswith("RESULT ")).split()
    return {key: float(stats[stats.index(key) + 1]) for key in METRICS}


def compare(args, case):
    from PIL import Image, ImageChops
    skin, scene, size, scale = case
    name = f"{skin}_{scene}_{size[0]}x{size[1]}_{scale:g}"
    folder = args.output / name
    for label, data in (("reference", args.reference), ("candidate", args.candidate)):
        paint(args, data, folder / label, skin, scene, 12, size, scale, capture=True)
    with Image.open(folder / "reference/capture.png") as before, Image.open(folder / "candidate/capture.png") as after:
        if before.size != size or after.size != size:
            raise ValueError(f"Fixture did not honor {size} on {name}")
        bounds = ImageChops.difference(before.convert("RGB"), after.convert("RGB")).getbbox()
    def geometry(label):
        with (folder / label / "visible-stream.txt").open("rb") as file:
            return hashlib.file_digest(file, "sha256").digest()
    row = dict(skin=skin, scene=scene, width=size[0], height=size[1], hud_scale=scale,
               pixels=bounds is None, geometry=geometry("candidate") == geometry("reference"),
               difference_bounds=str(bounds or ""), image=f"{name}/candidate/capture.png")
    (folder / "result.json").write_text(json.dumps(row), encoding="utf-8")
    print(name, "pixels", row["pixels"], "triangles", row["geometry"], flush=True)
    return row


def appearance(args, skins):
    cases = [(skin, scene, size, scale) for skin in skins for scene in ("hud20", "inventory")
             for size, scale in (((1920, 1080), 1), ((1280, 720), 1.25))]
    cases += [(skin, "hud20-dynamic", (1920, 1080), 1) for skin in PRIORITY]
    cases += [(skin, "inventory", (1600, 900), 0.75) for skin in PRIORITY]
    with ThreadPoolExecutor(max_workers=args.jobs) as pool:
        rows = list(pool.map(lambda case: compare(args, case), cases))
    write_csv(args.output / "summary.csv", rows)
    return all(row["pixels"] and row["geometry"] for row in rows)


def performance(args, skins):
    def sample(case):
        skin, scene, variant, trial = case
        profile = args.prior if variant == "old" else args.candidate
        folder = args.output / f"{skin}-{variant}-{scene}-{trial}"
        stats = paint(args, profile, folder, "modern" if variant == "modern" else skin, scene, args.frames)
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
            if i + 1 == len(group) // 2: cases.append(("default", scene, "modern", 2))
        cases.append(("default", scene, "modern", 3))
    rows = []
    with ThreadPoolExecutor(max_workers=args.timing_workers) as pool:
        for row in pool.map(sample, cases):
            rows.append(row)
            write_csv(args.output / "samples.csv", rows)
    return True


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("appearance", "performance"))
    for name in ("fixture", "candidate", "builtins", "game", "output"):
        parser.add_argument("--" + name, type=Path, required=True)
    parser.add_argument("--catalog", type=Path, default=Path(__file__).resolve().parents[1] / "skins.json")
    parser.add_argument("--reference", type=Path, help="Accepted appearance reference profile")
    parser.add_argument("--prior", type=Path, help="Also benchmark four priority skins from this older release")
    parser.add_argument("--frames", type=int, default=240)
    parser.add_argument("--jobs", type=int, default=3, help="Parallel image comparisons; timings run sequentially")
    parser.add_argument("--timing-workers", type=int, default=1,
                        help="Overlap startup using a fixture with serialized single-core sampling")
    args = parser.parse_args()
    if args.mode == "appearance" and args.reference is None:
        parser.error("appearance requires --reference")
    if min(args.frames, args.jobs, args.timing_workers) < 1:
        parser.error("frame and worker counts must be positive")
    ids = [skin["id"].lower() for skin in json.loads(args.catalog.read_text(encoding="utf-8"))["skins"]]
    if not set(PRIORITY).issubset(ids) or len(ids) != len(set(ids)):
        parser.error("catalog must contain each priority skin and unique IDs")
    skins = list(PRIORITY) + [name for name in ids if name not in PRIORITY]
    args.output.mkdir(parents=True, exist_ok=False)
    (args.output / "verify-pack.lua").write_text(VERIFY_PACK, encoding="utf-8")
    (args.output / "verify-modern.lua").write_text(VERIFY_MODERN, encoding="utf-8")
    return 0 if (appearance if args.mode == "appearance" else performance)(args, skins) else 1


if __name__ == "__main__":
    raise SystemExit(main())
