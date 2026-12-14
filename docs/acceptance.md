# Acceptance record

Automated checks establish compilation, API compatibility, ownership safety and
offline rendering. Live acceptance remains separate for every skin.

| Area | Required acceptance |
| --- | --- |
| Appearance | Frames, backgrounds, fonts, gauges, buttons, tabs, lists and all control states |
| Missing windows | New client and addon windows retain working controls and selected styling |
| Switching | Login and in-world selection, repeated changes, failed-load recovery, persistence and zoning |
| Layout | Move, resize, lock, fade, minimize, close, reopen and restore |
| Inventory | Bags, stacks, equipment, cursor, bank, merchants, loot and confirmations |
| Spells | Book, gems, memorization, casting, cooldowns and buff menus |
| Social | Chat links, filters/history, group, raid, guild and invitations |
| Tasks | Journal, tracker, rewards, shared roster, expeditions and adventures |
| Navigation | Map, Find, options, quantity entry, focus and physical controllers |

Features need an implemented host model and action. A skin cannot implement
missing gameplay support by drawing controls. Absent source art must remain
visible in diagnostics.

Captures and player-derived data stay outside tracked files.
See [validation](validation.md) for executed checks and measured coverage.

## Comparing classic client captures

Collect each pair independently. Load the original XML in the classic client
and the corresponding interface in Hailstone. Use the same display resolution,
UI scale, font settings, window size, position and control state. Keep the
pointer clear for normal-state captures. Record hover, press and disabled
states separately. Hide personal information before taking screenshots.

Use opaque 8-bit RGB or RGBA PNG files. Keep two external directories with
the same structure, for example `classic/default/hud.png` and
`hailstone/default/hud.png`. Use skin IDs from `skins.json`. Each directory
must contain only the requested cases.

```sh
python tools/compare_classic.py --classic /captures/classic --candidate /captures/hailstone --scenes hud inventory
```

The default is all 20 skins. Use `--skins default vert-stock` for a named
subset. The checker reports changed pixels and a bounding rectangle with
exclusive right and bottom edges. It rejects missing, extra, aliased, blank,
transparent, resized relative to the other side, or damaged inputs. It applies
no resizing, color tolerance or masks. Different world backgrounds count as
differences. For a single control, use the same independently recorded
rectangle on both sides and name that control as the scene. A matching
control establishes only that rectangle in the tested state. Retain both
original captures and the crop coordinates outside the repository.

For stateful controls, supply one lossless image per named state, such as
`default/check-normal.png` and `default/check-checked.png` in each tree.
Use the distinctness check only for controls where every listed state should
look different. It rejects repeated RGB content even if the files were
encoded differently.

```sh
python tools/compare_classic.py --classic /captures/classic --candidate /captures/hailstone --scenes check --states normal hovered pressed disabled checked --distinct-states
```

## Verifying cached draws

Run `tools/verify_render_matrix.py replay` with the regular `--fixture`,
`--candidate`, `--builtins`, `--game` and a new `--output` directory. The
external fixture must enable window replay when `PACK_REPLAY=1` and emit
`KEPT <window name> <positive count>` for reused callbacks. The comparison
checks for actual HUD reuse, forced redraw on the control side, nonempty
triangle and icon captures, exact geometry, icon bounds and rendered pixels.
Keep the fixture's animation clock in step with native redraw deadlines.
The two captures come from one Hailstone installation. This check can catch
cache regressions but cannot establish fidelity to the classic client.

## Measuring performance

Use an isolated install and the same native fixture, build, scene data,
resolution and scale for the built-in Modern control and every skin. Run
on an otherwise idle machine. Use a new output directory on each run.

```sh
python tools/verify_render_matrix.py performance --fixture /path/to/fixture --candidate /path/to/profile --builtins /path/to/ui --game /path/to/game --frames 360 --check-budget --output /results/run1
```

This enables HUD replay and requires evidence of reuse. The script saves
individual timings to `samples.csv` and scores the median of three trials
per HUD scene in `budget.csv`. Each skin must be within 10% of Modern's
steady median and 20% of Modern's changing 95th percentile. Missing samples
or a failed limit fail the run. Use `--cached-hud` alone for exploratory
measurements. Lua timing excludes GPU and presentation work.
