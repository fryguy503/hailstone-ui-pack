"""All captures here are synthetic and confined to a temporary directory."""
from contextlib import redirect_stderr, redirect_stdout
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from compare_classic import ROOT, main


def write(path, mode="RGB", size=(5, 4)):
    path.parent.mkdir(parents=True, exist_ok=True)
    image = Image.new("RGB", size, (40, 16, 80))
    image.putpixel((0, 0), (41, 16, 80))
    image.convert(mode).save(path)


class CompareClassicTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.classic = Path(scratch.name) / "classic"
        self.candidate = Path(scratch.name) / "candidate"
        self.reference = self.classic / "default/hud.png"
        self.actual = self.candidate / "default/hud.png"
        write(self.reference)
        write(self.actual, "RGBA")

    def run_check(self, *options, expected=1, classic=None, candidate=None):
        out = io.StringIO()
        with redirect_stdout(out), redirect_stderr(out):
            try:
                status = main(["--classic", str(classic or self.classic),
                               "--candidate", str(candidate or self.candidate), *options])
            except SystemExit as exc:
                status = exc.code
        self.assertEqual(status, expected, out.getvalue())
        return out.getvalue()

    def subset(self, expected=1):
        return self.run_check("--skins", "default", "--scenes", "hud", expected=expected)

    def test_equal_rgb_pixels_in_distinct_encodings_read_only(self):
        paths = list(self.classic.parent.rglob("*.png"))
        original = {p: (p.read_bytes(), p.stat().st_mtime_ns) for p in paths}
        self.assertIn("changed=0/20 bounds=None", self.subset(expected=0))
        self.assertEqual(original, {p: (p.read_bytes(), p.stat().st_mtime_ns)
                                    for p in self.classic.parent.rglob("*") if p.is_file()})

    def test_default_requires_all_twenty_ids_and_every_scene(self):
        self.assertIn("1/40 exact pairs", self.run_check("--scenes", "hud", "inventory"))
        catalog = json.loads((ROOT / "skins.json").read_text(encoding="utf-8"))
        for skin in catalog["skins"]:
            for scene in ("hud", "inventory"):
                write(self.classic / skin["id"] / f"{scene}.png")
                write(self.candidate / skin["id"].lower() / f"{scene}.png")
        out = self.run_check("--scenes", "hud", "inventory", expected=0)
        self.assertIn("40/40 exact pairs", out)

    def test_count_pixels_once_across_channels_and_bound_sparse_changes(self):
        with Image.open(self.reference) as image:
            image.putpixel((2, 1), (41, 17, 81))
            image.putpixel((1, 3), (40, 17, 80))
            image.putpixel((4, 2), (40, 16, 79))
            image.save(self.actual)
        self.assertIn("changed=3/20 bounds=(1, 1, 5, 4)", self.subset())

    def test_no_resizing(self):
        write(self.actual, size=(4, 5))
        self.assertIn("dimensions: classic=(5, 4) candidate=(4, 5)", self.subset())

    def test_control_matrix_has_one_original_scale_pair_per_scene_and_state(self):
        for path in (self.reference, self.actual):
            path.unlink()
            for scene in ("combo", "slider"):
                for state in ("normal", "hovered", "pressed", "disabled"):
                    write(path.with_name(f"{scene}-{state}.png"))
        options = ("--skins", "default", "--scenes", "combo", "slider",
                   "--states", "normal", "hovered", "pressed", "disabled")
        self.assertIn("8/8 exact pairs", self.run_check(*options, expected=0))
        self.actual.with_name("slider-disabled.png").unlink()
        write(self.actual.with_name("combo-pressed.png"), size=(6, 4))
        out = self.run_check(*options)
        self.assertIn("slider-disabled.png", out)
        self.assertIn("combo-pressed.png dimensions", out)
        self.assertIn("6/8 exact pairs", out)

    def test_overlapping_or_invalid_state_names_are_rejected(self):
        for states in (("hovered", "HOVERED"), ("../pressed",), ("menu-active", "active")):
            self.run_check("--scenes", "frame", "frame-menu", "--states", *states, expected=2)

    def test_optional_distinct_state_gate_compares_decoded_pixels_within_each_scene(self):
        for path in (self.reference, self.actual):
            path.unlink()
            for scene in ("arrow", "button"):
                write(path.with_name(f"{scene}-normal.png"))
                write(path.with_name(f"{scene}-hovered.png"), "RGBA")
        options = ("--skins", "default", "--scenes", "arrow", "button", "--states", "normal", "hovered")
        self.assertIn("4/4 exact pairs", self.run_check(*options, expected=0))
        output = self.run_check(*options, "--distinct-states")
        self.assertEqual(output.count("duplicate state pixels"), 4)
        with Image.open(self.reference.with_name("arrow-normal.png")) as source:
            source.putpixel((1, 1), (40, 16, 81))
            for path in (self.reference, self.actual):
                for scene in ("arrow", "button"):
                    source.save(path.with_name(f"{scene}-hovered.png"))
                if path == self.reference:
                    output = self.run_check(*options, "--distinct-states")
                    self.assertEqual(output.count("duplicate state pixels"), 2)
        self.assertIn("4/4 exact pairs", self.run_check(*options, "--distinct-states", expected=0))
        for states in ((), ("--states", "normal")):
            self.run_check("--scenes", "arrow", "--distinct-states", *states, expected=2)

    def test_missing_extra_and_unselected_files_rejected(self):
        self.actual.rename(self.actual.with_name("other.png"))
        write(self.classic / "unknown/hud.png")
        write(self.candidate / "default_old/hud.png")
        out = self.subset()
        for message in ("missing capture", "other.png", "unknown", "default_old"):
            self.assertIn(message, out)

    def test_blank_transparent_indexed_and_broken_images_rejected(self):
        Image.new("RGB", (5, 4), (10, 20, 30)).save(self.actual)
        self.assertIn("blank RGB", self.subset())
        with Image.open(self.reference) as image:
            image.putalpha(254)
            image.save(self.actual)
        self.assertIn("non-opaque", self.subset())
        write(self.actual, "P")
        self.assertIn("opaque RGB", self.subset())
        self.actual.write_bytes(b"not a png")
        self.assertIn("invalid capture", self.subset())
        for cut in (1, 12):
            self.actual.write_bytes(self.reference.read_bytes()[:-cut])
            self.assertIn("invalid capture", self.subset())

    def test_animation_is_not_a_single_capture(self):
        with Image.open(self.reference) as image:
            image.save(self.actual, save_all=True, append_images=[Image.new("RGB", image.size)])
        self.assertIn("single opaque RGB", self.subset())

    def test_hardlinked_captures_cannot_pass(self):
        self.actual.unlink()
        try:
            os.link(self.reference, self.actual)
        except PermissionError:
            # Restricted Windows profiles can deny link creation even in temp.
            # Simulate the same file identity without skipping the assertion.
            write(self.actual)
            stat = Path.stat
            with patch.object(Path, "stat", lambda p: stat(self.reference if p == self.actual else p)):
                self.assertIn("aliased capture", self.subset())
        else:
            self.assertIn("aliased capture", self.subset())

    def test_invalid_cli_subsets_scenes_and_roots(self):
        for options in ((), ("--scenes", "../hud"), ("--scenes", "hud", "HUD"),
                        ("--scenes", "hud", "--skins", "unknown"),
                        ("--scenes", "hud", "--skins", "default", "Default")):
            with self.subTest(options=options):
                self.run_check(*options, expected=2)
        for root in (ROOT, self.classic, self.classic / "default", self.candidate / "absent"):
            with self.subTest(root=root):
                self.run_check("--scenes", "hud", candidate=root, expected=2)


if __name__ == "__main__":
    unittest.main()
