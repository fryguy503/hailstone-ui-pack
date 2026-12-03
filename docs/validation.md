# Lua conversion validation

The normal addon ships all twenty Lua layout sets. Startup uses its installed
`lib/layouts/` modules and approved Default inheritance, without a local compiler
or private `ui-data/` setup. No XML renderer is shipped or used.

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
