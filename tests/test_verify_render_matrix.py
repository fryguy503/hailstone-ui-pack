"""Offline capture comparisons and cached HUD release budgets."""
import csv
import hashlib
import io
import json
from argparse import Namespace
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
import struct
from subprocess import CompletedProcess
import sys
import tempfile
import unittest
from unittest.mock import patch

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from portable_layouts import ROOT, literal, read_lua
import verify_render_matrix as matrix
from verify_render_matrix import check_replay, compare_captures, evaluate_budget, installed_page


class HudBudgetTest(unittest.TestCase):
    def setUp(self):
        self.rows = []
        for scene, metric in (("hud20", "lua.p50"), ("hud20-dynamic", "lua.p95")):
            for variant, skin, values in (("modern", "default", (0.25, 0.3, 9)),
                                          ("new", "default", (0.3, 0.36)),
                                          ("new", "other", (0.36, 0.29, 1))):
                for trial, value in enumerate(values, 1):
                    self.rows.append(dict(variant=variant, skin=skin, scene=scene, trial=str(trial),
                                          cached_hud="True", **{metric: str(value)}))

    def test_median_per_variant_and_inclusive_limits(self):
        rows = self.rows + [dict(variant="old", scene="hud20", skin="default"),
                            dict(variant="new", scene="closed", skin="default")]
        results = evaluate_budget(rows, ["default", "other"])
        self.assertEqual(len(results), 4)
        steady, changing, other_steady, other_changing = results
        self.assertEqual((steady["modern_trials"], steady["candidate_trials"]), (3, 2))
        self.assertEqual((steady["modern_ms"], steady["candidate_ms"]), (0.3, 0.33))
        self.assertEqual((steady["metric"], steady["ratio"], steady["passed"]), ("lua.p50", 1.1, True))
        self.assertTrue(changing["passed"])
        self.assertFalse(other_steady["passed"])
        self.assertEqual((other_changing["metric"], other_changing["ratio"], other_changing["passed"]),
                         ("lua.p95", 1.2, True))
        self.rows[-3]["lua.p95"] = "0.3601"
        self.assertFalse(evaluate_budget(self.rows, ["other"])[1]["passed"])

    def test_missing_control_candidate_or_duplicate_trial_rejected(self):
        for variant in ("modern", "new"):
            for scene in ("hud20", "hud20-dynamic"):
                with self.subTest(variant=variant, scene=scene):
                    rows = [r for r in self.rows if r["variant"] != variant or r["scene"] != scene]
                    with self.assertRaisesRegex(ValueError, scene):
                        evaluate_budget(rows, ["default"])
        with self.assertRaisesRegex(ValueError, "missing-skin"):
            evaluate_budget(self.rows, ["default", "missing-skin"])
        with self.assertRaisesRegex(ValueError, "Duplicate trial"):
            evaluate_budget(self.rows + self.rows[:1], ["default"])
        for skins in ([], [None], [""], ["Modern"], ["default", "Default"]):
            with self.subTest(skins=skins), self.assertRaises(ValueError):
                evaluate_budget(self.rows, skins)

    def test_one_bad_trial_cannot_hide_in_a_valid_median(self):
        for index, metric in ((0, "lua.p50"), (-1, "lua.p95")):
            row = self.rows[index]
            for bad in (0, -1, "nan", float("inf"), True, None, "invalid"):
                with self.subTest(index=index, bad=bad), self.assertRaisesRegex(ValueError, metric):
                    row[metric] = bad
                    evaluate_budget(self.rows, ["default", "other"])
            del row[metric]
            with self.assertRaisesRegex(ValueError, metric):
                evaluate_budget(self.rows, ["default", "other"])
            row[metric] = 1
        self.rows[0]["cached_hud"] = False
        with self.assertRaisesRegex(ValueError, "Uncached"):
            evaluate_budget(self.rows, ["default"])

    def test_offline_sweep_accepts_independent_samples_without_trial_ids(self):
        for row in self.rows:
            del row["trial"], row["cached_hud"]
        self.assertTrue(all(r["passed"] for r in evaluate_budget(iter(self.rows), ["default"])))

    def test_budget_mode_forces_replay_and_reports_every_catalog_skin(self):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            catalog = root / "catalog.json"
            skins = [*matrix.PRIORITY, "other"]
            catalog.write_text(json.dumps({"skins": [{"id": skin} for skin in skins]}))
            options = ["--catalog", str(catalog)]
            for key in ("fixture", "candidate", "builtins", "game"):
                options += [f"--{key}", str(root / key)]

            def run(name, *flags, mode="performance"):
                return matrix.main([mode, *options, "--output", str(root/name), *flags])

            def trial(args, profile, folder, skin, scene, frames, *, replay):
                self.assertEqual(replay, expected_replay)
                return {"lua.p50": 1, "lua.p95": slow if skin == "other" else 1, "lua.allocB": 100}

            stderr = io.StringIO()
            with patch.object(matrix, "paint", side_effect=trial), redirect_stderr(stderr), redirect_stdout(io.StringIO()):
                expected_replay, slow = True, 1.21
                self.assertEqual(run("failed", "--check-budget"), 1)
                with (root/"failed/budget.csv").open(newline="", encoding="utf-8") as file:
                    rows = list(csv.DictReader(file))
                self.assertEqual(len(rows), 2*len(skins))
                self.assertEqual([(r["skin"], r["scene"]) for r in rows if r["passed"] == "False"],
                                 [("other", "hud20-dynamic")])
                self.assertTrue(all(r["candidate_trials"] == r["modern_trials"] == "3" for r in rows))
                self.assertIn("FAIL other hud20-dynamic lua.p95", stderr.getvalue())
                slow = 1.2
                self.assertEqual(run("passed", "--check-budget", "--cached-hud"), 0)
                slow = float("nan")
                self.assertEqual(run("invalid", "--check-budget"), 1)
                self.assertIn("finite positive lua.p95", stderr.getvalue())
                self.assertEqual(run("cached", "--cached-hud"), 0)
                self.assertFalse((root/"cached/budget.csv").exists())
                expected_replay = None
                self.assertEqual(run("legacy"), 0)
                self.assertFalse((root/"legacy/budget.csv").exists())
                with self.assertRaises(SystemExit):
                    run("wrong-mode", "--check-budget", mode="replay")

    def test_replay_evidence_required_only_for_performance_hud_scenes(self):
        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            args = Namespace(mode="performance", output=root, fixture="fixture",
                             builtins="builtins", game="game", timing_workers=1)

            def fixture(command, *, env, stdout, stderr):
                self.assertEqual(env["PACK_REPLAY"], "1")
                stats = " ".join(key + " 1" for key in matrix.METRICS)
                stdout.write(f"KEPT Login 10\nRESULT {stats}\nFINISH ok modern\n".encode())
                return CompletedProcess(command, 0)

            with patch.object(matrix.subprocess, "run", side_effect=fixture):
                for scene in ("inventory", "closed", "idle"):
                    matrix.paint(args, root, root/scene, "modern", scene, 10, replay=True)
                for scene in ("hud20", "hud20-dynamic"):
                    with self.assertRaisesRegex(RuntimeError, "No HUD window replay"):
                        matrix.paint(args, root, root/scene, "modern", scene, 10, replay=True)


class HudPageArtworkTest(unittest.TestCase):
    def test_nemesis_group_button_states_are_packed_at_source_resolution(self):
        # The compact Group window can clip this button out of a normal HUD capture.
        layouts = ROOT / "layouts/Nemesis-stock"
        index = read_lua(layouts / "index.lua")
        cells = read_lua(layouts / "hud-page.lua")["cells"]
        with Image.open(ROOT / "assets/pages/Nemesis-stock.png") as page:
            for state in ("Normal", "Flyby", "Pressed", "PressedFlyby"):
                with self.subTest(state=state):
                    frames = index["animations"]["A_LFGBtn" + state]["frames"]
                    self.assertTrue(frames)
                    for frame in frames:
                        source = index["images"][frame["image"]]["interface_path"]
                        self.assertIn(source, cells)
                        cell_x, cell_y, _, _ = cells[source]
                        rect = frame["rect"]
                        x, y, w, h = (rect[key] for key in ("x", "y", "w", "h"))
                        with Image.open(ROOT / source) as image:
                            expected = image.crop((x, y, x + w, y + h)).convert("RGBA")
                        packed = page.crop((cell_x + x, cell_y + y, cell_x + x + w, cell_y + y + h))
                        self.assertEqual(packed.tobytes(), expected.tobytes())


class AtlasCaptureTest(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        root = Path(scratch.name)
        self.old, self.new = root/"before", root/"after"
        self.reference, self.candidate = root/"reference", root/"candidate"
        skin = Path("ui-addons/ui-pack/ui/DuxaUI-stock")
        original = self.reference/skin
        (self.reference/"ui-addons/ui-pack/ui/default").mkdir(parents=True)
        packed = self.candidate/skin
        self.layouts = packed/"lib/layouts"
        self.layouts.mkdir(parents=True)
        (original/"assets").mkdir(parents=True)
        (packed/"assets").mkdir()
        source = Image.new("RGBA", (2, 2), (32, 64, 96, 0))
        source.putpixel((0, 0), (0, 255, 0, 128))
        identity = hashlib.sha256(struct.pack("<II", 2, 2) + source.tobytes()).hexdigest()
        name = identity + ".png"
        source_file = original/"assets"/name
        source.save(source_file)
        self.source_token = name + "#" + hashlib.sha256(source_file.read_bytes()).hexdigest()
        atlas = Image.new("RGBA", (8, 8))
        atlas.paste(source, (2, 2))
        temporary = packed/"assets/page.png"
        atlas.save(temporary)
        digest = hashlib.sha256(temporary.read_bytes()).hexdigest()
        filename = digest + ".png"
        temporary.rename(packed/"assets"/filename)
        self.page_token = filename + "#" + digest
        self.page = dict(skin="DuxaUI-stock", path="assets/"+filename, w=8, h=8,
                         cells={"assets/"+name: [2, 2, 2, 2]})
        self.write_page()
        for folder, token, uv in ((self.old, self.source_token, (0.0, 1.0)), (self.new, self.page_token, (0.25, 0.5))):
            folder.mkdir()
            Image.new("RGB", (8, 8)).save(folder/"capture.png")
            (folder/"icons.csv").write_text("window,sheet,x,y,w,h,u0,v0,u1,v1\nBuffs,sheet,1,2,3,3,0,0,1,1\n")
            lo, hi = (float.hex(v) for v in uv)
            trace = (f"LIST Buffs\nTRI {token} 0x0p0 0x0p0 0x4p0 0x4p0\n"
                     f"V 0x0p0 0x0p0 {lo} {lo} 42\nV 0x4p0 0x0p0 {hi} {lo} 42\nV 0x0p0 0x4p0 {lo} {hi} 42\n")
            (folder/"visible-stream.txt").write_text(trace)

    def write_page(self):
        (self.layouts/"hud-page.lua").write_text("return " + literal(self.page))
        installed_page.cache_clear()

    def compare(self):
        return compare_captures(self.reference, self.candidate, "duxaui-stock", self.old, self.new, (8, 8))

    def test_replay_reports_first_shifted_vertex_and_stable_window_id(self):
        original = (self.old/"visible-stream.txt").read_text().replace("LIST Buffs", "LIST Title###modern.Chat1")
        (self.old/"visible-stream.txt").write_text(original)
        (self.new/"visible-stream.txt").write_text(original.replace("V 0x0p0 0x0p0", "V 0x0p0 0x1p0", 1))
        result = self.compare()
        self.assertFalse(result["geometry"])
        self.assertIn("modern.Chat1, triangle 1, vertex y differs", result["geometry_error"])
        self.assertNotIn("Title", result["geometry_error"])

    def pixel(self, x, y, value):
        image = Image.new("RGB", (8, 8))
        image.putpixel((x, y), (value, 0, 0))
        image.save(self.new/"capture.png")

    def test_packed_source_and_bounded_filter_rounding(self):
        self.pixel(1, 1, 1)
        result = self.compare()
        self.assertTrue(result["geometry"] and result["pixels"] and result["icons"])
        self.assertEqual(result["remapped_triangles"], 1)
        self.pixel(1, 1, 2)
        self.assertFalse(self.compare()["pixels"])
        self.pixel(6, 6, 1)
        self.assertFalse(self.compare()["pixels"])

    def test_no_page_change_requires_equal_pixels_and_uvs(self):
        path = self.new/"visible-stream.txt"
        path.write_bytes((self.old/"visible-stream.txt").read_bytes())
        self.pixel(1, 1, 1)
        self.assertFalse(self.compare()["pixels"])
        path.write_text(path.read_text().replace("0x1.0000000000000p+0", "0x0p0", 1))
        self.assertFalse(self.compare()["geometry"])

    def test_uv_color_clip_order_and_texture_identity(self):
        path = self.new/"visible-stream.txt"
        trace = path.read_text()
        for a, b in ((self.page_token, self.page_token[:-1]+"?"), ("LIST Buffs", "LIST Songs"),
                     ("0x4p0 0x4p0", "0x3p0 0x4p0"), (" 42\n", " 43\n"),
                     ("0x1.0000000000000p-1", "0x1.0000000000000p-2")):
            with self.subTest(change=a):
                path.write_text(trace.replace(a, b, 1))
                self.assertFalse(self.compare()["geometry"])
        path.write_text(trace)
        self.page["cells"][next(iter(self.page["cells"]))][0] = 3
        self.write_page()
        self.assertFalse(self.compare()["geometry"])

    def test_empty_recordings_cannot_establish_parity(self):
        for folder in (self.old, self.new):
            (folder/"icons.csv").write_text("window,sheet,x,y,w,h,u0,v0,u1,v1\n")
            (folder/"visible-stream.txt").write_text("LIST Buffs\n")
        result = self.compare()
        self.assertFalse(result["icons"])
        self.assertFalse(result["geometry"])

    def test_replay_requires_a_hud_draw_and_a_separate_forced_control(self):
        for log in ("", "KEPT Login 12", "KEPT Buffs 0", "KEPT Hotbuttons 2 12"):
            with self.assertRaises(RuntimeError):
                check_replay(log, True, self.new)
        check_replay("KEPT Chat 1 8\n", True, self.new)
        check_replay("", False, self.old)
        with self.assertRaises(RuntimeError):
            check_replay("KEPT Chat 1 8\n", False, self.old)

    def test_icons_require_exact_uvs_and_square_bounds(self):
        original = (self.old/"icons.csv").read_text()
        (self.new/"icons.csv").write_text(original.replace(",0,0,1,1", ",0,0,0.5,1"))
        self.assertFalse(self.compare()["icons"])
        for folder in (self.old, self.new):
            (folder/"icons.csv").write_text(original.replace(",3,3,", ",6,3,"))
        self.assertFalse(self.compare()["icons"])
