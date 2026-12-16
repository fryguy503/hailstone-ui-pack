# Hailstone UI Pack

Twenty selectable Lua interfaces with source artwork, frames, controls and fonts.
They appear in Hailstone's normal **Interface** list at login and in Options.
No script startup command or Autorun entry is required.

Default, Default Old, AYA, Delta, Drakah Pers Adeptus, Duxa UI, Graphite,
IB, Lodidodi, Lords, Nemesis, PO2, PO2 Alternate, QQ Custom, QQ UI,
SARS, Sparxx, Takus, Vert, WoW

The empty Velious source folder is excluded by request. See [skins.json](skins.json).

## Install

In Hailstone 0.7.5-beta or later, install `fryguy503/hailstone-ui-pack`
through the **Add-ons** window.
Then choose a skin from the normal **User Interface** list at login or in
Options. All twenty interfaces are included in the addon download.

No Python, source-layout compiler, local installer, `/lua` command or Autorun
entry is required. Updates and reinstalling use the same Add-ons window.
Existing accounts, other addons, saved window positions and sizes remain intact.
Use the frame menu's **Reset size** or **Reset position** to restore authored defaults.

Use the modular Lua UI client described in [client requirements](client/README.md).
UI addons can operate client controls through the public API. Hailstone reserves
some actions for its built-in UI. Install only code you trust.

### Rendering support

Hailstone UI Pack includes the renderer for all twenty skins. It reuses authored
frame geometry and Extended Target layouts through the client's modular UI API.
The standard Add-ons update supplies the renderer to existing installs and uses
the same interface IDs. On servers that enforce an add-on allowlist, the pack
uses the existing `fryguy503/hailstone-ui-pack` entry.

**Alt+right-click** a supported window and choose **Use Modern layout** to
use Modern's controls for that window. Clear it to restore the skin's layout.
The choice is remembered for each character, skin and window. See
[choosing Modern controls](docs/interfaces.md#choosing-modern-controls) for
tray presets, hotbar paging and click-through windows.

The pack uses Hailstone's HUD cache where available. Client builds differ
in which controls can reuse a draw. See [client requirements](client/README.md)
and [validation](docs/validation.md) for the test configurations and limits.

## How the interfaces work

The package includes its Lua presentation tables, PNG artwork and shared rendering helpers.
The client loads Lua directly; it does not parse the source game's XML or build
layouts in the player's data folder. Actions and state use the standard `hs.UI` API.

Source presenters use the compiled control geometry for inventory, player,
target, group, chat, hotbars, item displays, buffs, spell gems and extended
targets, alongside the audited dialogs and status windows. Frames retain their
independent corners and edge artwork; captions reserve readable space for the
selected font. Source controls call the host's item, chat, spell and window
services rather than imitating game state.

Item displays arrange the source's runtime-positioned templates after reading
the item: headers wrap beside the icon, stat labels and values occupy separate
columns, and augment rows follow the stats. Fonts, colors, tabs and icon sizes
come from the selected skin. Narrow or scaled windows scroll the complete body.
Currency decals use their authored size and offset inside the full clickable
button. Closing a bag retires its current draw before its model can be removed
or reassigned.

Additional client features remain reachable through **Client tools...** in a
source window's context menu. Windows without a compatible source presenter keep
their working built-in body with selected frames, fonts and control artwork.
Custom skins inherit missing layout data from Default and functionality from Modern.

First-use HUD placement prefers the source coordinates and moves unsaved windows
to reduce collisions while keeping their computed size and orientation. Saved
window moves take precedence. Small viewports may still require manual adjustment.
Existing saved sizes also take precedence. Use the frame menu's **Reset size**
to restore a skin's source dimensions, or **Reset position** for its initial placement.

## 1.0.0 release candidate

Alt+right-click a frame and choose **Skin layouts...** to save layouts,
preview changes, snap windows to a grid or switch between Classic and
Enhanced controls. Use **Tools** for Modern managers and active add-ons.
See [layouts, import and recovery](docs/features.md).

**1.0.0-rc.3** uses Hailstone's target identity to keep another actor's
aggro out of the Target window. The Tools menu checks that an add-on
action still belongs to the selected entry. Both changes use UI API 1.27
when available. Applying a skin layout also refreshes Modern's placement
cache for windows with different HUD scales.

The previous stable release is 0.2.0. Importing Classic positions and showing
the equipped character need a client with the [optional host APIs](docs/interfaces.md).
A skin's own artwork takes precedence. The equipment drop area remains
available when the client cannot draw the character.

The 18 Classic references cover inventory, hotbar, chat and backpack layouts. Text,
opacity, artwork and some control positions still differ. See
[validation results](docs/validation.md) and [acceptance checks](docs/acceptance.md).

## Package contents

The root manifest links to the matching GitHub release asset
`ui-pack-<version>.zip`. It contains twenty
interface descriptors, shared Lua code, shared PNG artwork and bounded Lua layout
modules under each interface's `lib/layouts/` directory. Missing layout modules
or referenced image files prevent a
release from being built. Normal startup never reads a private `ui-data/`
conversion, so an earlier local conversion cannot silently replace the installed layouts.

Raw XML, accounts, server settings, private plugins, caches and logs are not
addon payloads. Legacy local conversion and preview tools remain available to
maintainers; they are not an installation step for players.

## Build and verify

```powershell
$env:HAILSTONE_CLIENT_ROOT = 'C:\src\hailstone-client'
python tools/generate_catalog.py --check
python tools/package_addon.py --out artifacts/release --release --root-manifest
python -m unittest discover -s tests -p "test_*.py" -v
```

Sign the staged manifest with the existing add-on key, then copy the
signed manifest to the repository root. Publish the signed manifest and
ZIP from `artifacts/release/` together with the matching Nemesis source
supplement listed in the third-party notices.

The populated HUD uses a texture page in each skin's artwork folder on older
clients. The page combines complete source sheets and repeats the outer texels
for bilinear filtering. Clients with content-addressed texture lookup use the
individual sheets. The same sheets also supply missing-page fallbacks.

Run `python tools/build_hud_pages.py` with Pillow to regenerate the pages from
the included source artwork. To update one skin's working set, pass its catalog
ID with `--skin` and its stock-client captures with `--draw-stream`.

After a local installation, capture isolated login previews:

```powershell
python tools/preview_matrix.py --client "C:\Hailstone\hailstone.exe" --game-dir "C:\Games\Client" --seed-data "C:\HailstoneData" --output "C:\TestPackages\SkinPreviews"
```

Each capture uses neutral settings and a fresh UI-only registry. It does not copy
accounts or personal settings. These are login-only previews. Gameplay layout
review requires populated window models and separate captures; it must not be
inferred from this command. See [Windows test packaging](docs/windows-preview-package.md).

## License

Original addon code and tools are MIT licensed. Built-in helpers are imported
at runtime and retain the client's license. Visual resources retain their
respective rights; the addon code license does not relicense those resources.
