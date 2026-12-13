"""The offline capture comparison accepts only identity-preserving atlas remaps."""
import hashlib
from pathlib import Path
import struct
import sys
import tempfile
import unittest

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from portable_layouts import ROOT, literal, read_lua
from verify_render_matrix import check_replay, compare_captures, installed_page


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
