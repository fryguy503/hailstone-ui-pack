"""Compare each skin's installed presentation data and artwork with its source.

Run against a verified local conversion and the original game assets. The JSON
report includes per-skin original, shared and missing resource counts. Source
files and player settings are only read.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from portable_assets import open_source_image, safe_image
from portable_layouts import ROOT, audit_layouts


def validate(game: Path, seed: Path, report_path: Path) -> dict:
    from PIL import Image

    layouts_report = audit_layouts(seed.resolve(), ROOT / "layouts", report_path.with_suffix(".layouts.json"))
    manifest = json.loads((ROOT / "assets/manifest.json").read_text(encoding="utf-8"))
    rows = {skin["id"]: {**skin, "original_images": 0, "shared_images": 0, "missing": [], "errors": []}
            for skin in layouts_report["skins"]}
    layers = [*sorted((seed / "servers").glob("*/assets")), game]
    for logical, resource in manifest["resources"].items():
        source_name = resource.get("shared_from", logical)
        source = next((path for layer in layers if (path := safe_image(layer, source_name))), None)
        error = None
        if source is None:
            error = f"Reference image unavailable: {source_name}"
        elif hashlib.sha256(source.read_bytes()).hexdigest() != resource["source_sha256"]:
            error = f"Reference content changed: {source_name}"
        else:
            installed = safe_image(ROOT, resource["interface_path"])
            if installed is None:
                error = f"Packaged image unavailable: {logical}"
            else:
                with open_source_image(source) as original, Image.open(installed) as shipped:
                    if original.size != shipped.size or original.convert("RGBA").tobytes() != shipped.convert("RGBA").tobytes():
                        error = f"Decoded pixels differ: {logical}"
        for skin in resource["skins"]:
            if error:
                rows[skin]["errors"].append(error)
            else:
                rows[skin]["shared_images" if "shared_from" in resource else "original_images"] += 1

    for resource in manifest["unresolved"]:
        for skin in resource["skins"]:
            rows[skin]["missing"].append(resource["logical"])
    result = {"all_equal": all(row["equal"] and not row["errors"] for row in rows.values()),
              "skins": list(rows.values()), "verified_layout_files": layouts_report["verified_source_files"],
              "effective_windows": layouts_report["effective_windows"], "artwork_files": len(manifest["assets"])}
    report_path.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    return result


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--game-dir", type=Path, required=True)
    parser.add_argument("--seed", type=Path, required=True, help="Verified local source conversion")
    parser.add_argument("--report", type=Path, required=True, help="Output JSON report")
    args = parser.parse_args()
    result = validate(args.game_dir, args.seed, args.report)
    print(f"{len(result['skins'])} skins, {result['effective_windows']} layouts, "
          f"{result['artwork_files']} distinct images. All resolved sources match: {result['all_equal']}")
    return 0 if result["all_equal"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
