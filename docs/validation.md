# Lua conversion validation

The normal addon ships all twenty Lua layout sets. Startup uses its installed
`lib/layouts/` modules and approved Default inheritance, without a local compiler
or private `ui-data/` setup. No XML renderer is shipped or used.

## Version 1.0.0-rc.3

Windows checks used Lua 5.4 and Hailstone `a8600167`. The fixtures cover
same-name targets, missing actors, known zero aggro, stale plugin menu
tokens and layout changes with separate Modern owners. The tests also
exercise the older menu and target APIs. The upstream package tool
accepted all 1,256 files. The only payload changes from RC2 are the layout
manager, the status presenter and the Nemesis source notice. The local
installer accepted both a clean install and the RC2 upgrade. The inactive
Lua bootstrap resolved all 3,281 layouts in the twenty upgraded skins.

The API and Lua contract tests also passed on Hailstone `ede265377` (UI
API 1.28). A Lua check paired that revision's Modern layout solver with
the pack's placement rules and synthetic frames at 800×600, 1280×720,
1920×1080 and 720×1280. At 100% and 125% scale, positions stayed in
bounds and repeated solves kept the player and target frames separate.

In a synthetic Target window, the Lua size and draw path used about
0.055 KiB per call pair in both releases. Two passes of 5,000 calls
after 500 warm-up calls each measured 10.2–11.2 µs for RC2 and 10.8–11.2 µs
for RC3 with a matching meter. Alternating a matching and mismatched meter
measured 10.2–11.4 µs and 11.4–11.8 µs respectively. Only RC3 hid the
mismatched reading. The fixture used a stub host and draw sink and
excluded client allocations, graphics and network work. Live interaction
and the full HUD budget still need in-client testing.

## Version 1.0.0-rc.2

This build remains a release candidate. The high-cost frames exceed the
changing HUD budget. The Classic screenshots allow geometric comparisons
in the states they show. They do not establish identical pixels.

### Backpack and input checks

The Takus eight-slot backpack now measures 68 × 134 in two columns by
default. A saved 35 × 266 size produces one column at a 33-pixel pitch.
The native fixture opened a synthetic eight-slot bag through the host.
Right-clicking the border, Alt+right-clicking the border and Alt+right-clicking
the gap between slots all reached the actual frame menu. Clicking Close
in each replay dispatched one standard Done action and retired the bag.
These were scripted ImGui events.

The measurements now match the column count and row pitch of 17 of
the 18 Classic bag references. The remaining capture highlights Nemesis
with 42-pixel spacing. The bundled Nemesis Stock uses 31-pixel cells
and a 2-pixel gap. It retains its authored dimensions. Inventory grid
offsets match in 18 of 18 once aligned to the outer window, with a
median edge correlation of 0.709. Hotbar offsets, fonts, opacity and
artwork still differ. PO2 Alternate and QQ Custom have no paired captures.

### Health and target updates

The companion client at `d3c93356` keeps stock spell names and decorations
through isolated health updates. Label overrides, mixed health reads and
active timers still request redraws. The traces below count frames on which
the buff window drew during 100 health-only changes per skin. Times are
median Lua HUD CPU milliseconds for those frames. The final column counts
target switches in the second candidate's 18 slowest frames overall.

| Skin | Buff draws RC1 → RC2 | Health ms RC1 → RC2 | Switches |
| --- | ---: | ---: | ---: |
| Modern | 0 → 0 | 0.731 → 0.726 | 17 |
| Default | 0 → 0 | 1.452 → 1.449 | 14 |
| Duxa | 100 → 0 | 2.669 → 1.798 | 17 |
| Graphite | 100 → 0 | 3.530 → 2.004 | 18 |
| Lodidodi | 100 → 0 | 4.417 → 3.005 | 17 |
| WoW | 100 → 0 | 2.515 → 1.951 | 18 |

The same scene as RC1 produced the following medians of three trials.
Timings are in milliseconds. The last column shows Lua allocation per
changing frame in bytes, rounded to the nearest byte.

| Interface | Steady p50 | Changing p50 | Changing p95 | Bytes |
| --- | ---: | ---: | ---: | ---: |
| Modern | 0.0946 | 0.5633 | 1.4160 | 732 |
| Default | 0.0799 | 0.0753 | 2.6082 | 1,044 |
| Duxa | 0.0830 | 0.0761 | 3.2798 | 941 |
| Nemesis Stock | 0.0520 | 0.0731 | 3.1212 | 265 |
| Vert | 0.0551 | 0.0751 | 2.9639 | 1,081 |
| Graphite | 0.3779 | 0.4201 | 4.2033 | 489 |
| Lodidodi | 0.0472 | 0.0777 | 5.1830 | 1,835 |
| WoW | 0.0466 | 0.0735 | 3.3727 | 363 |

19 of 20 skins met the steady target. Graphite's active casting timer
continues to repaint its hotbar. All 20 changing medians were lower than
Modern's. No skin met the 1.6992 ms changing p95 limit. Switching targets
20 times in 360 frames invalidates the general game revision on more than
5% of frames. Effects, names, hit targets and attached windows must all stay
current when a target changes. These measurements use serialized sampling
with other work running on the machine. Compare skins within a run.

After the other test jobs finished, three additional rounds rotated the
order of Modern, Default and WoW, running one at a time. The median of the
three changing p95 values was 1.3446 ms for Modern, 2.4839 ms for Default
and 2.9550 ms for WoW. Neither skin reached the 1.6135 ms limit.

### Rendering and compatibility

- All 88 cached and forced draw pairs matched in RGB, geometry and icon
  bounds in the same Hailstone scenarios as RC1. This compares two
  Hailstone rendering paths.
- Both Vulkan adapters produced nonempty images for Modern and all 20
  skins. Across the 20 skins the median GPU p50 was 0.0870 ms on AMD and
  0.0271 ms on NVIDIA. Modern measured 0.0348 and 0.0287 ms respectively.
  The 42 runs used the same offscreen workload as RC1.
- All 200 Modern body selections and 64 input dispatches passed. The input
  comparison used an earlier compatible host. All twenty skins also
  opened inventory with the earlier Lua bridge without the new portrait
  or occupied-slot APIs.
- An independent rebuild matched the package byte for byte. The fresh
  install, upgrade from 0.2.0 and reinstall each matched 1,256 files.
  Both updates retained the test position. Only Lua files and the
  attribution notice changed inside the archive relative to 0.2.0.

### Test scope

Both Windows and Linux passed all eight client test groups, including
mock-server tests. Windows used local game assets. Linux did not. Neither
used recorded vectors. The add-on passed 153 tests on Windows and both
skipped symlink tests on Linux. The isolated Linux client checks also
passed. The Linux build warned in three unchanged files. Windows used
native MSVC. No client was connected to a live server. A physical controller,
live character appearance, and all combinations of Modern and Classic
input remain outside this coverage.

## Version 1.0.0-rc.1

This candidate remains below the stable release threshold. The package
contains twenty interfaces. It updates Lua and attribution files only.
The release archive retains the 0.2.0 artwork and layout resources.

### Offline checks

- Native installation, update from 0.2.0 and reinstall each matched all
  1,256 installed files against the archive. A saved test position survived
  update and reinstall.
- The add-on suite passed 153 tests on Windows and its two skipped symlink
  cases under Ubuntu. The companion client at `b3bb15e5` passed eight test
  groups each on Linux and Windows. A Windows script timeout under load
  required a separate run of the eighth group with normal temporary paths.
  The tests include an in-process mock server. Windows used local game
  assets. Linux did not. Neither run used optional recorded combat vectors.
- An isolated character profile exercised save, restart, grid snapping,
  free dragging with Shift, scaling, position import, stale preview
  rejection and undo. Resizing from 3440 × 1440 to 1024 × 768 at 150%
  canceled the obsolete preview without writing positions. At 800 × 600
  and 200%, scrolling brought Apply into view and the click applied once.
- The compatible input host dispatched 16 icon actions and 48 other
  control actions across Default, Duxa, Nemesis and Vert. Those checks
  compare target actions and hit identities. Absolute coordinates can move.
- All twenty skins selected the Modern body for inventory, player, group,
  target, extended target, the first hotbar, buffs, songs, spell gems and
  the first chat window while retaining the skinned breath window. The 200
  selections establish routing, not gameplay coverage for every action.
- All 88 native cached versus forced draws matched exactly in geometry,
  icon bounds and RGB pixels. The comparison found a one-frame discrepancy
  in chat while developing this candidate. The scrollbar now follows the
  settled child range before replay. Cases cover all skins at 1920 × 1080
  (100%) and 1280 × 720 (125%) in HUD and inventory scenes, plus a changing
  HUD and 1600 × 900 (75%) inventory in the four priority skins.

### Modern CPU comparison

The workload used 20 extended targets, a full group, spell gems, effects,
hotbuttons and an active cast. Changing health updates every third frame.
The selected target changes 20 times over 360 frames. The test used a
Windows Release host, 1920 × 1080 at scale 1, 60 warm-up frames and three
trials per skin per HUD. It required actual window reuse. The reported
time is the median across trials of the named Lua CPU statistic, in ms.

| Interface | Steady p50 | Changing p50 | Changing p95 |
| --- | ---: | ---: | ---: |
| Modern | 0.0983 | 1.0680 | 2.9539 |
| Default | 0.0902 | 0.1595 | 4.9483 |
| Duxa | 0.0461 | 0.1402 | 6.1801 |
| Nemesis | 0.0622 | 0.1090 | 4.7436 |
| Vert | 0.0758 | 0.1047 | 4.5910 |
| Drakah Pers Adeptus | 0.0687 | 0.0994 | 4.2035 |
| Graphite | 0.4084 | 1.0392 | 9.4198 |
| Lodidodi | 0.0829 | 0.1845 | 10.4452 |

19 of 20 skins met the steady limit of 1.10 times Modern. Graphite's
hotbar includes an active timer and repainted throughout the test.
All twenty changing medians were lower than Modern's. Only WoW met the
changing p95 limit of 1.20 times Modern, measuring 3.5388 ms. This leaves
the performance gate open. The timing worker serialized samples on one
logical processor, with other workloads active on the machine. Modern's
changing p95 ranged from 1.5760 to 3.4510 ms. Treat the precise ratios
as provisional and repeat on an idle system before drawing conclusions
about small differences. See [performance checks](acceptance.md#measuring-performance).

In an independent frame trace, target switches accounted for 13 of Default's
18 slowest frames, 16 for Duxa, 16 for Graphite, 14 for Lodidodi and 17 for
WoW. Modern also spent 14 of its slowest 18 frames on switches. The fixture
bumps the general game revision on each switch. That invalidates more windows
than a health update alone. In this trace Default's median time was 0.0693 ms
without a new update, 1.4521 ms with only health changes and 3.1025 ms on a
target switch. The corresponding Modern values were 0.5476, 0.7306 and
1.6892 ms. A change to the active target must still invalidate old effects,
names, click targets and timers together.

For a second comparison on the same candidate, three sequential runs
rotated the order of Modern, Default and WoW. Median changing p95 was
1.8099 ms for Modern, 2.7350 ms for Default and 3.9734 ms for WoW. Both
skins exceeded the 2.1719 ms limit. WoW's apparent pass in the larger
sweep did not repeat.

### Offscreen rendering

Both Vulkan adapters returned nonempty readbacks in all 42 runs, covering
Modern and each of the 20 skins at 1920 × 1080. Each run warmed up for 80
frames and sampled 240. On AMD, the median of the skins' median GPU times
was 0.0864 ms, with 0.0358 ms for Modern. On NVIDIA it was 0.0318 ms,
with 0.0328 ms for Modern. These timings cover replay of the synthetic
HUD draw lists. They exclude Lua layout, a populated world, the character
portrait and display presentation.

### Classic coverage

The 18 supplied references show one state per skin. After aligning each
inventory's outer frame, all 18 equipment grids matched the measured
relative offset. This is a geometry check. The median normalized
correlation for the slot edges was 0.709. The comparison uses a different
character, equipment, background and a CPU fixture font atlas. There is
no pixel equality result against Classic. The PO2 Alternate and QQ Custom
interfaces have no corresponding Classic reference.

Earlier eight-slot bag probes matched the observed column count and pitch
in 16 of 18 cases, including cases with narrow saved widths. The supplied
Nemesis capture uses a different variant from Nemesis Stock. Takus used a
single column in the reference and three in the fixture. Hotbar controls,
font rasterization, opacity and artwork still differ. The extra space in
QQ UI preserves access to slots. Exact Classic hover, press, checked and
disabled states remain unverified.

The tests do not cover a live server, a physical controller or the equipped
character's appearance on a live GPU model. Client-restricted editors
remain accessible through the built-in interface. See [layouts and
recovery](features.md) and [client restrictions](interfaces.md#client-restrictions).

## Version 0.2.0

Preview 17 was the internal test build for 0.2.0. The public release has
the same Lua files, layouts and artwork. Only the third-party notice inside
the package changed to name the stable Nemesis source archive.

The add-on and the test client are separate changes. The client patch on
`bd477bfc` allows reuse of stable child artwork, gauges, capability queries
and idle cooldowns. The pack uses frame-local memoization, shared read
tracking, window appearance and scheduled animation frames when available.
Older clients retain their existing paths. Installing the add-on alone
does not upgrade Hailstone.

### HUD cost

The table shows milliseconds of Lua UI CPU time in an offline Windows
Release build at 1920 × 1080, scale 1. Each cell gives the median and
95th percentile across 360 repaints after 60 warm-up frames. The fixture
serialized samples on one logical processor. Modern was measured before
and after each group. The table gives the range of those two controls.
The populated HUD included a group, spell gems, effects and 20 extended
targets. The changing scenario updated health every third repaint and
periodically switched targets. This measures UI work, excluding world
rendering, input latency and loading.

| Client and interface | Populated HUD p50 / p95 | Changing HUD p50 / p95 |
| --- | ---: | ---: |
| Bastion `a6282543` Modern | 0.192–0.220 / 0.275–0.401 | 0.646–0.701 / 1.387–1.429 |
| Bastion Preview 16 Default | 2.362 / 2.837 | 2.361 / 2.845 |
| Bastion Preview 17 Default | 1.423 / 2.033 | 1.848 / 3.150 |
| Bastion Preview 17 Duxa | 1.945 / 2.194 | 2.013 / 3.383 |
| Bastion Preview 17 Nemesis | 2.048 / 2.375 | 2.026 / 2.908 |
| Bastion Preview 17 Vert | 1.759 / 1.993 | 1.868 / 3.024 |
| Unmodified `bd477bfc` Modern | 0.194–0.197 / 0.260–0.272 | 0.655–0.705 / 1.388–1.607 |
| Unmodified Preview 16 Default | 2.482 / 3.451 | 2.430 / 3.593 |
| Unmodified Preview 17 Default | 1.417 / 1.742 | 1.539 / 2.763 |
| Unmodified Preview 17 Duxa | 1.968 / 2.210 | 2.183 / 3.591 |
| Unmodified Preview 17 Nemesis | 1.961 / 2.185 | 2.190 / 3.340 |
| Unmodified Preview 17 Vert | 1.799 / 2.049 | 2.396 / 3.874 |
| Patched client Modern | 0.143 / 0.235–0.276 | 0.676–0.692 / 1.424–1.428 |
| Patched client Preview 16 Default | 2.385 / 2.679 | 2.385 / 3.201 |
| Patched client Preview 17 Default | 0.174 / 0.256 | 0.255 / 2.747 |
| Patched client Preview 17 Duxa | 0.162 / 0.245 | 0.218 / 3.358 |
| Patched client Preview 17 Nemesis | 0.169 / 0.218 | 0.224 / 2.945 |
| Patched client Preview 17 Vert | 0.168 / 0.233 | 0.229 / 2.928 |

On the same Bastion build the add-on reduced Default's steady median by
40%. Its changing HUD p95 rose from 2.845 to 3.150 ms. Compare each
client with its own Modern control. Bastion uses a different revision.

The unmodified and patched upstream controls used the same fixture and
engine objects except for the Lua bridge, rebuilt from `bd477bfc` for
the unmodified control. With Preview 17 installed, patching the bridge
reduced Default's steady median from 1.417 to 0.174 ms. Its changing HUD
p95 barely moved, from 2.763 to 2.747 ms. This is still well above Modern.

On the patched client the four settled layouts each allocated about 144
Lua bytes per repaint against Modern's 240. During changes, simultaneous
window redraws still cost more at p95. Target effects that change the
window height trigger another layout solve. Changing-scene allocation
ranged from 279 to 2,229 bytes per repaint against Modern's 850.
In the separate 20-skin sweep, active timer gauges kept windows drawing
in Drakah, Graphite, Lodidodi and Lords. Results for one skin or an
unchanged frame do not predict combat performance for the full catalog.

In the changing Default scene on the patched client, the per-window p95
was 0.530 ms for Target, 0.341 for Group, 0.331 for Extended Target and
0.289 for Buffs. These percentiles describe different samples and cannot
be added. Shared health and game updates invalidate multiple windows
together, even when the median repaint can reuse their previous draws.

### Vulkan draw cost

An offscreen test drew a fixed populated HUD list 240 times after 80
warm-ups on each GPU at 1920 × 1080. The six measured skins were Default,
Duxa, Nemesis, Vert, Graphite and Lodidodi. The test used stand-in textures
and ran alongside other offline checks. It excludes world rendering,
asset uploads and presentation. Each cell is in milliseconds.

| GPU | Modern p50 / p95 | Default p50 / p95 | Six skins, p50 range |
| --- | ---: | ---: | ---: |
| Radeon RX 9070 XT | 0.0347 / 0.0355 | 0.0614 / 0.0621 | 0.0614–0.1699 |
| GeForce RTX 3070 | 0.0389 / 0.1321 | 0.0256 / 0.0276 | 0.0154–0.0481 |

Default issued 286 draws across 18 textures. Modern issued 122 across
eight. These timings apply only to the captured batch and devices.

### Classic references

Eighteen classic-client captures were paired with independent Hailstone
inventory renders. The highlighted load-window entries identify the skins.
The entry labelled Nemesis was compared with Nemesis-stock. PO2 Alternate
and QQ Custom have only Hailstone captures. Saved window positions, items,
class, backdrop and opacity differ between the two clients.

The comparison used original-scale luminance edges. First align each outer
frame. Then find the best integer translation for the group of slot borders,
the upper controls and the lower controls independently. The slot mask uses
four-pixel edge bands to reduce the effect of different item icons. This
compares each grid as a group. It cannot establish exact equality for an
individual cell, a glyph or a complete frame.

The first pass found a four-pixel horizontal and two-pixel vertical slot
offset on twelve skins. AYA, Duxa and Vert needed two pixels on each axis.
Lodidodi and QQ UI needed just the vertical correction. Graphite has a
nested panel with its own border and right anchors. Its gear needed to move
eight pixels left and six down. Default, Vert and WoW also had a 25-pixel
offset on the bottom controls. The source XML for those three skins does
not include the runtime Find Item action shown in the references.

On the corrected build all 18 grids, upper control groups and lower control
groups had a best translation of (0, 0) relative to the outer frame. The
median normalized correlation of the slot edges at that position rose from
−0.052 to 0.709 during the inset correction. This is a placement diagnostic,
not a percentage of matching pixels. Of 594 traced rectangles, 591 moved
as predicted. The other three are supplemental slots in QQ UI. The fixture
also opened Advanced Inventory through the new Find Item action in each
of the three affected skins.

The first hotbar has a separate placement test. The parent layout had
overridden the horizontal template and displaced the buttons four pixels
on each axis. The regression measures all twelve rectangles in Default's
single row and Delta's eleven-plus-one arrangement. The first button starts
at (9, 9) and (11, 11) respectively. Saved sizes vary between captures.

### Coverage and outstanding checks

- The local conversion audit matched 3,281 effective windows across
  573 layout files and checked 457 artwork files. Twelve artwork paths
  remain unresolved across AYA, Default Old, Delta, Duxa, Graphite and
  Vert. Compatible shared images are tracked separately.
- All 88 Hailstone draw comparisons matched in pixels, triangle order,
  clipping and icon rectangles. These covered the HUD and inventory in
  every skin at 1920 × 1080 (100%) and 1280 × 720 (125%), plus four
  changing HUDs and four 1600 × 900 inventories (75%). Delta and WoW
  initially differed when simulated time advanced ahead of the native
  redraw deadlines. Both matched with paced animation frames.
- The offline fixture uses simulated player state, a CPU font and texture
  adapter and local artwork. Comparing a forced draw with a cached draw
  tests consistency inside Hailstone. [Classic screenshot acceptance](acceptance.md#comparing-classic-client-captures)
  requires matching state in both clients. Font metrics, focus opacity,
  the missing character preview and source clipping need separate review.
  Full visual identity has not been demonstrated.
- The input fixture retained all 64 expected actions and targets on
  Default, Duxa, Nemesis and Vert. Pointer positions moved with the frame
  insets and Vert's song icon. The model tests covered all 2,400 hotbar
  actions across 200 bars, including 2,392 authored controls and eight
  supplementary actions on QQ UI, 400 Delta bag cells and 101 embedded
  inventory bindings. Five QQ UI cells remain fully outside their
  authored hotbar clip. The tests do not establish
  live item movement or physical controller behavior.
- The native installer verified 1,236 files and 20 interface roots on a
  fresh profile, upgrade from Preview 16 and reinstall. The saved layout
  fixture survived both updates. See [client restrictions](interfaces.md#client-restrictions)
  for the controls that require the built-in interface.
- The installed client fixture selected the Modern layout for Inventory,
  Player, Group, Target, Extended Target, Hotbar 1, Buffs, Songs, Spell
  Gems and Chat 1 on all twenty skins. All 200 choices reached the Modern
  path. Breath kept its skin presentation. This verifies routing, not
  every gesture or the availability of built-in-only editors.

## Preview 16

Preview 16 uses the original scalar Player property readers on every client.
Two counterbalanced sessions per skin alternated both paths inside one VM, in
ten-repaint blocks. Across 3,200 repaints, Preview 15's optional classification
path took 5.4–8.0% more Player-window CPU for Default, Duxa, Nemesis and Vert.
Preview 16 keeps the fixed Player geometry traversal and ordinary native reads.
All 20 skins retain their IDs, artwork, input handling and icon scaling.
All 88 final capture comparisons matched Preview 15 pixel-for-pixel, including
clip bounds, draw order and spell icon rectangles. The 64 tested input events
also matched. Native fresh install, upgrade and reinstall registered all 20
pack choices alongside both built-ins.

## Preview 15

The standard add-on installs all 20 interfaces. A fresh native install, an upgrade
from public Preview 9 and a reinstall registered all 20 in Options alongside
Modern and Gamepad. The upgrade preserved the saved-layout fixture and passed
the native file-ownership check.

All 88 release capture comparisons passed against the preceding Preview 14
candidate. The checker matched triangle order, clipping, geometry and spell icon
crops for all 20 skins. The largest filtered color difference was 1/255 and the
largest source-coordinate difference was below 0.000063 texels.

The spell bar and buff windows retain square icons and the original texture
crops. Per-skin HUD texture pages retain source resolution and ordering.
Nemesis’s looking-for-group button includes the original normal, hover, pressed
and pressed-hover images. Duxa reuses geometry for its fixed Player layout and
continues to read current game values each repaint. On compatible clients, the
pack can also skip native reads for Player controls the host identifies as fully
authored. Other clients use the individual window-property APIs.

On a native client with the optional Player query, all 20 populated HUDs
produced identical PNGs and draw streams with the query enabled and disabled.
The Duxa fixture also covered a replaced property reader and clicking Player HP.
All 64 priority-skin input events matched the preceding candidate.

During development, a populated Plane of Knowledge loopback comparison on the
installed Windows client measured Preview 12 and the Preview 14 candidate in
alternating trials. Duxa’s average game-frame time fell from 11.79 to 6.05 ms
and Default’s from 6.51 to 4.95 ms. For those two skins, Windows private commit
increased by 127–129 MiB while working set changed by less than 2 MiB. Frame
time depends on client build, HUD refresh rate and visible windows. The four
priority skins still spent more CPU per populated repaint than Modern.

## Preview 10 local performance and appearance checks

`tools/verify_render_matrix.py` derives its test list from `skins.json`. Every
skin renders a populated HUD and an open inventory at 1920×1080 with 100% HUD
scale and at 1280×720 with 125% scale. Default, Duxa, Nemesis and Vert also
render changing party and target values and a 75% inventory. Each comparison
validates the selected interface, captured RGB pixels, clipped textured triangles,
and each drawn spell icon's square rectangle, sheet and UV crop. The fixture must
emit `capture.png`, `visible-stream.txt` and `icons.csv` per capture.

When a skin combines source textures on a HUD page, the comparison reads the page
descriptor and PNG from the installed profile. It verifies each cell's original
RGBA digest, checks the standalone texture identity and converts both sets of
UVs back to source texels. Draw order, vertices, colors, clip rectangles and
icon records must still match. The UV tolerance is less than 0.00035 source
texels. RGB rounding can differ by one level within the clipped screen bounds of
a remapped triangle. Comparisons with no remapped triangles require identical
RGB pixels. The summary records the largest RGB and source-UV differences.

The offline benchmark measures Lua time and allocation per repaint
against Modern, with extra trials for those four skins and sparse and closed HUDs.
The local QA replay bundle supplies the client-matched fixture and the two
reference profiles. Run its `Run-UI-Pack-Checks.ps1` to reproduce both matrices.

`tools/audit_appearance.py --game-dir GAME --seed VERIFIED_CONVERSION --report report.json`
checks the installed presentation graphs, original image hashes and decoded
pixels per skin. It lists shared images and unavailable source images separately.
Visual regression comparisons use Preview 9 with the documented artwork,
caption and Nemesis party-panel corrections. Original XML and atlas checks
provide independent evidence for those corrections. The offline fixture uses
Arial at the host's UI font sizes and measures the interface without world rendering.

## Preview 9 renderer consolidation

The standard package renders all twenty interfaces through the client Lua API.
Frame instructions keep authored piece order, tint and atlas coordinates. The
renderer retains piece geometry by size and scale and resolves the current
texture handle each frame. Extended Target reuses authored coverage and geometry
while reading live values and handling native window actions. HUD placement
preserves source coordinates, saved moves, and source-order tie breaks when it
searches for a position around existing windows.

The Preview 8 to Preview 9 managed upgrade preserved the saved-layout fixture.
The Preview 9 archive booted all twenty interfaces and resolved 3,281 layout
graphs. All 968 interface descriptors, presentation modules and artwork files
compared byte-for-byte with Preview 8. Tests cover atlas replacement, animated
pieces, live target data, hover and release, nested draw scopes, and placement
with ties and unavoidable overlap.

The focused chrome benchmark used five paired warmed runs of 2,500 Lua frames
with 12 windows and 210 sprite quads per frame. Median idle chrome time fell from
0.300 to 0.108 ms/frame, with allocation falling from 16.898 KB/frame to zero.
Moving and fading the windows took 0.433 versus 0.122 ms/frame and allocated
58.688 versus 0.703 KB/frame. Closed windows issued no artwork lookups or draws
and allocated zero in either version. The fixture used a stub host and produced
identical draw traces.

The placement solver returned the same window rectangles as Preview 8 over 220
deterministic dense layouts, including saved positions, fractional scale,
overlap fallback and clamped duplicates. Two runs per version averaged about
28.0 and 0.90 ms per solve respectively, with 97% fewer Lua bytes allocated per
solve.

The installed packages produced identical raster images and visible triangle
streams for all twenty populated HUDs in a headless client fixture. Default,
Duxa UI and Lodidodi also matched with Inventory open. These comparisons use
synthetic gameplay data and exercise actual client drawing. Live gameplay and
direct comparisons against the original client remain outside this check.

The populated Default HUD used the same host, data and settings, with two
warmed 240-frame runs per variant in pack, companion, candidate, candidate,
companion, pack order. Values are headless Lua CPU measurements.

| Default HUD | Preview 8 | Preview 8 with native companion | Preview 9 |
| --- | ---: | ---: | ---: |
| Steady median draw time | 6.976 ms | 5.810 ms | 5.566 ms |
| Steady p95 draw time | 8.446 ms | 6.646 ms | 7.367 ms |
| Steady Lua bytes/frame | 129,576 | 131,965 | 100,453 |
| Changing targets median draw time | 7.506 ms | 7.125 ms | 5.604 ms |
| Changing targets p95 draw time | 20.691 ms | 18.089 ms | 6.835 ms |

With target IDs and health changing, Preview 8 and Preview 9 had matching
rasters and triangle streams at frame 240. The standalone versions went from
23.377 to 7.593 ms at p99 and from 156,770 to 101,810 Lua bytes/frame. The
earlier DLL replay was faster for idle Extended Target in isolation: 0.567 ms
median against Preview 9's 1.096 ms. Stable native row data is read every draw
in Preview 9 so updates and interaction use the same renderer.

## Preview 4 drawing and lifecycle regressions

Currency controls exercise authored `DecalOffset`/`DecalSize` at multiple scales,
including live host UV cells and explicit zero sizes. Button caption alignment
and offsets are checked independently of the full action rectangle. A live item
icon replaces the source's red/blue grid-placeholder background with the selected
neutral item well while retaining explicit host and other state artwork.

The item-display matrix uses every real source plan: 240 populated layouts cover
220/400/640-pixel widths, 0.75/1.5 scales, sparse and dense 26-row stat grids,
heroic values, seven sockets, long translated captions and multiple font faces.
Assertions check full text fit, containment, nonoverlap, retained source fonts
and defaults, bounded caches, and scroll cleanup after errors. Rich text uses
its actual content viewport and invalidates wrapped heights on resize.

Bag tests close during chrome, Done actions and held/release phases; compacted
bag indices, destruction, reopen, empty contents and world containers are covered.
Retired frames cannot continue reading or acting on a replacement bag. Genuine
draw errors retain the screen and original diagnostic. The HUD uses a presenter's
scroll-ownership hook to avoid nested item-display scroll viewports.

The final preview 4 Windows suite ran 126 tests: 124 passed with two expected
symlink-permission skips. Renderer fixtures passed 98 cases / 3,065 assertions;
source presenters passed 2,511,473 assertions across the populated matrix, and
model/HUD lifecycle fixtures passed 287 assertions. Native addon installation
accepted the final archive; upgrading preview 3 preserved an unrelated addon,
user files, profile settings and activation/update flags.

Private populated captures exercise the real client Lua host, window models,
Dear ImGui glyph/layout generation and source renderer. Their textures are
decoded with the client codecs and the draw triangles are rasterized on the CPU;
they use synthetic items and an explicit Arial font set without running Vulkan
or a game session. All twenty skins render inventory and two item displays;
Default, Duxa and Graphite also exercise narrow and scaled item views. These
captures validate the reported presentation cases, not live gameplay or GPU
driver behavior. Capture files and fixtures remain outside the published addon.

## Clean addon installation

Release checks build and extract the actual archive into an otherwise empty
installation, then run every real `zz_pack.lua` entry and resolve its bundled
window graphs. The test also places poisoned old local-conversion files in
`ui-data/` and verifies that startup never reads them. Indexes and referenced
buckets are mandatory package inputs. These tests establish startup/package
completeness; their inactive UI/base stubs do not establish native rendering or
live gameplay acceptance.

The portable dataset contains 491 Lua modules and 3,281 effective window graphs
across twenty skins, including Default inheritance. An independent comparison
with the verified preceding conversion preserved the public presentation fields:
geometry, anchors, control order, text, fonts, colors, semantic IDs, slots,
artwork references and type defaults. Provenance and private diagnostics are
excluded from the portable tables.

Artwork packaging preserves decoded RGBA pixels, including alpha, in 457 shared
PNG files totaling 15,129,355 bytes. Of 559 logical resource references, 547 resolve
to bundled artwork; twelve absent originals retain the selected styling
fallback. The [resource inventory](../assets/manifest.json) records those cases
and six compatible shared-art aliases. These are package and data checks,
not a new twenty-skin native visual pass.

The preview 3 Windows suite ran 126 tests: 124 passed and two skipped because the
host could not create test symlinks. This includes the actual extracted-addon
clean/poisoned-data startup tests for all twenty skins, release determinism,
required artwork/inventory checks and the client API contracts. The renderer
fixture passed 90 cases and 2,690 assertions against the UI API 1.7 client.

## Preceding source-layout preview validation

The preceding source-layout revision added presenters for primary gameplay windows:
inventory, player, target, group, chat, hotbars, item displays, buffs, spell gems
and extended targets. Source frames now preserve independent corner and side-cap
sizes. Readable caption metrics are separate from ornamental title-strip height.
Additional inherited behavior remains accessible through **Client tools...**.
Unsaved HUD placement prefers source coordinates and packs around saved window
positions, the minimap and menu. It preserves the computed sizes/orientation and
leaves dialog layering intact; limited viewport space can still require manual
adjustment. Saved positions take precedence.

The Windows suite has 105 tests: 103 pass and two skip for host symlink permissions.
The standalone Lua fixtures include renderer 87 cases / 2,451 assertions,
chrome 16 / 574, inherited helpers 24 / 974, source presenters 268 assertions,
status presenters 158 and stock-model presenters 140. Checks cover asymmetric
frames, short title strips, per-slot art, nested background layering, source
geometry, action phases, list drag indices and cleanup after Lua errors.

The final CPU rendering audit paints 220 unique skin/window graphs in 378 runs:
200 primary-family runs, 40 single-live-socket variants and 138 status-window
runs. All stacks balance and no action callbacks execute. Canonical hit checks
verify reachable inventory/hotbar slots and nonoverlapping augment sockets;
437 populated buff/gem slots appear exactly once and 230 group/extended-target
row checks pass. This caught and corrected named-but-clipped slots, zero-size
templates, overlapping socket prototypes and fractional-scale wrapping.

The private gallery uses 273 local artwork files and verifies source, payload,
trace and output hashes. Its fonts, host values and item/spell icon handles are
approximations or synthetic fixtures. It uses independent gallery placement,
not the native HUD solver. These CPU images establish source-painter geometry
and artwork evidence; they do not establish native readability or interaction.

A structural sweep uses the real compiled graphs with explicitly synthesized
typed host responses. All 100 primary-family graphs across twenty skins pass.
The broader sweep admits 1,516 of 1,560 graphs across 74 model contracts plus
the five primary families. Forty-four graphs require controls not published by
the host; those retain themed working client presenters. Twenty unavailable
source roots are recorded separately. This sweep dispatches no actions and
does not establish real-model admission or visual acceptance.

Native checks on the preceding C5 Lua runtime accepted Default and Duxa HUD and
inventory captures. Both recorded actual source admission for the seven visible
primary/status windows, without Lua or artwork errors. Earlier captures exposed
placement, clipping and nested background ordering problems; those candidates
were rejected and corrected before these accepted checkpoints.

Nemesis produced source-layout pixels, but its capture failed the foreground
guard. One unchanged retry stopped during character-select scene loading with
Vulkan `VkResult -4` before gameplay. Further GPU launches were stopped; the
full twenty-skin native matrix, smaller viewport cases and ItemDisplay captures
were **not completed**. This is limited native evidence, not full acceptance.
The exact client and all 895 C5 payload files remained unchanged. The final C6
slot/accessibility fixes and shared-art fallbacks have CPU validation only.

The capture fixture uses an unchanged client, real ImGui/Vulkan rendering and
local game textures, with synthetic loopback-only gameplay models and fresh data.
It copies no real accounts or saved player layouts. Gameplay, viewport and
controller acceptance remain separate checks; the twenty-skin native matrix
must be completed before claiming a pack-wide native visual pass.

## Measured source coverage

- 3,409 original input files were hashed before and after compilation, unchanged.
- 9,224 expanded screen plans plus twenty indices were generated.
- Plans contain 183,803 expanded control instances.
- All 128 literal client window models and dynamic Chat/Bag families were compared
  with source screens. Default has 123 exact literal matches; other skins have
  122. Newer or differently named windows use styled built-in presenters.
- Data uses bounded buckets and Default deduplication. Files stay below the
  client's 4 MiB source limit and installation data below 64 MiB.

Source quirks produce diagnostics: duplicate singleton locations/sizes use the
last declaration; backup definitions cannot override active definitions;
malformed numeric/boolean suffixes are reported. Legitimate repeated fields
retain their order.

## Earlier preview: rendering and compatibility

Checks cover templates, texture coordinates, child artwork, anchors, gauges,
slots, gems, lists, tabs, text inputs, sliders, state changes and safe adaptation
for unsupported layouts. Helper wrappers preserve return values, IDs, disabled
state, ImGui stacks and context ownership. The API audit checks referenced
methods against actual client bindings.

In the earlier frozen preview, pregame cards and inherited dialogs received selected source frames. Inventory,
spell book, chat, maps, tasks and buff menus preserve enhanced client behavior
with selected styling. Its conservative compatibility gate permitted seven
audited model families: air, casting, aggro, auras, respawn, text prompts and
confirmations. A real-plan audit draws 137 of 140 model/skin combinations; three
unusual status layouts safely retain their functional alternatives. Other compiled
layouts supplied per-window artwork while their working client bodies were retained.
These seven-family results do not describe the revised gameplay presenters above.

## Earlier frozen preview: executed checks

- Windows Python suite: 101 tests passed, with two host symlink-privilege skips.
- Linux Python suite: 101 tests passed; the Windows launcher and three standalone
  Lua runners were skipped. Native symlink/path cases ran successfully; Lua
  renderer/helper/menu suites ran on Windows.
- Lua renderer: 61 cases / 1,804 assertions; inherited helpers: 24 / 981;
  menu adapter: six / 233.
- Actual Windows Vulkan login captures: all twenty selected interfaces loaded
  correctly using client `3cb82fa2`, with no UI or artwork errors. The 815 seed
  files and executable remained unchanged.
- All twenty captures were reviewed as a contact sheet; Default, Default Old,
  Duxa and Graphite were also inspected at full size after the selector fixes.

These counts describe the earlier `0.2.0-preview.1` runtime, independently from the
new source-layout revision or subsequent client API extensions. Its twenty login
captures are startup/artwork evidence, not acceptance of the revised gameplay
bodies. Capture reports and hashes accompany local artifacts.

## Missing original artwork

Delta's `DX_Target.png` was recovered from a matching downloaded variant and is
included in the portable PNG resources. AYA's `border.dds` and
Duxa's `default_book01.tga` through `default_book04.tga` remain missing. They use
coherent selected-skin fallback styling with explicit diagnostics. Unrelated
same-name files are not counted as original art.

QQ Custom's missing `CS_Buttons.bmp` uses QQUI's compatible 256-by-256 sheet;
QQUI's missing `Buff_Background.tga` uses Duxa's compatible 64-by-128 sheet.
Their referenced animation definitions and crop pixels were compared. These
are shared-art fallbacks, not recovered same-skin originals. Existing originals
always take precedence and mismatched fallback dimensions are rejected.
QQ Custom's missing `classic_pieces01.tga` uses QQUI's sheet after matching all
21 named animation/crop contracts. AYA and SARS use Default's drag-item sheet
for the matching platinum frame; QQUI uses Default's sheet for both matching
crystal frames. These recoveries are restricted to the verified source contracts.
Graphite's missing `window_pieces21.tga` remains diagnosed: candidate atlases
have different or transparent role-icon cells and are not substituted.
The resource inventory also lists other absent legacy sheets rather than
treating an unrelated same-name file as the original.

## Validation boundaries

The artifact report records executed Python/Lua checks, the scene captured and
the exact client revision. Login captures exercise Lua loading, artwork and
the account screen; they do not exercise live inventory, combat, zoning or
controller navigation. Synthetic gameplay captures exercise populated models and
actual rendered pixels, but do not prove live combat, server workflows or every
gesture. Those remain in the [acceptance matrix](acceptance.md). The inventory
character preview remains an explicit host-API gap.

Git contains the Lua runtime, portable presentation tables and the resources
required by the addon. Private development snapshots and screenshots remain
separate local artifacts. No player layouts, account records or client API patch
are included.
