# Interface selection and extension

This is a `ui` addon. The native addon registry discovers twenty `ui.ini` entries.
Stable IDs are lower-case, for example `addon.ui-pack.duxaui-stock`. Default
inherits `builtin:modern`; the other nineteen inherit Default. There is no startup
script, slash command or XML runtime.

Code and presentation data belong to the installed addon under
`ui-addons/ui-pack/`. Each interface owns `lib/layouts/index.lua` and its bounded
lazy buckets. Normal startup loads these Lua table modules directly from the
interface's code root. `hs.UI.interfaces.LoadBase` imports approved code helpers
and Default's layout buckets. Caller authority and window ownership remain intact.
Legacy `ui-data/<stable-interface-id>/` output is not read by these portable
profiles and cannot override the installed layout set.

Each entry supplies profile metadata and shared Lua helpers. The runtime loads
one bundled data index and only the buckets needed. Release preparation resolves
layout facts, templates, attributes, resources and anchors ahead of time.
Identical plans are shared with Default and grouped into bounded files. A release
build fails if an index or referenced bucket is absent; players never run this build step.

Source controls bind to `hs.UI.windows` models and domain APIs. Body replacement
requires an explicit per-model behavioral audit; API availability and a known
control name alone cannot prove that an action is handled.

The source presenters cover inventory and its slot gestures, player and target
status, group rows, chat output and links, hotbar grids, item displays, buffs,
spell gems and extended targets. Audited air, casting, aggro, aura, respawn,
text-entry and confirmation presentations remain available. Source geometry,
anchors and flow strategies place the controls; live host state supplies values,
visibility and actions. Missing capabilities or unsupported graphs retain a
working inherited presentation and a diagnostic.

Item-display files contain templates that the original window code positioned
at runtime. The shared item presenter performs that placement from the live
`hs.UI.windows` values, retaining each source's typography, tabs, icon dimensions
and column proportions. It measures and wraps headers, stat values, socket
descriptions and action captions; one responsive viewport owns scrolling.
Prepared layouts use bounded caches keyed by content, width, font and scale.

## Choosing Modern controls

In any of the twenty skins, **Alt+right-click** a window with a classic layout
and choose **Use Modern layout** to use its Modern controls in place. Clear the
same checkmark to return. For a click-through HUD frame, turn on **Layout mode
(show every frame)** from another HUD frame's menu first. **Client tools...**
opens the inherited controls separately for a one-off task.

The choice is saved for that character, skin and window. For example, you can
switch just one hotbar or bag. Both layouts use the same saved position and
scale keys. Their dimensions, anchors and default positions can differ.

- Use the Modern layout for Unit Frame Manager presets and custom buff or song
  trays. The classic layout follows the skin's own control placement. The
  Modern tray's frame menu includes **Buff & Song Bar Manager**.
- On a Modern hotbar, **Modern hotbar options** controls button size, spacing,
  visible slots, labels, borders and automatic paging where the client supports
  them. A page override of zero turns it off. Range cues apply to all bars.
- New or unmatched windows keep their inherited controls with the skin's
  decoration. Plugin-supplied controls keep their own callbacks. A window with
  only a classic presentation has no Modern switch.

Checks against Hailstone `bd477bfc` exercised switching both ways with all
12 built-in unit frame presets on Player, Target, Party and Extended Targets,
plus 13 tray presets on both buffs and songs. These checks used the client's
preset code with simulated settings and window calls. Pixel alignment and live
input still need in-game verification.

## Placement and artwork

Chrome and content share one outer rectangle. Natural artwork dimensions are
independent for every corner and side cap; a wide corner does not stretch the
side strip. A short ornamental title strip does not force seven-pixel captions:
the selected font reserves its own readable band while the artwork keeps its
natural height. Source titlebar/border flags remain effective.

Window textures repeat at their authored dimensions from the client area's
upper left. Partial tiles crop to their own atlas cell. The title sits between
the side strips and the close button uses the same coordinates for drawing
and input. Inventory uses the strip font, evenly spaced tabs and shortened
captions with full-name tooltips. Page borders and nested panels affect the
placement of both visible controls and their clickable areas.

Default, Vert and WoW include the two lower action rows seen in the classic
captures. The original 428 × 500 layout lacks the runtime **Find Item**
control. On clients with Advanced Inventory, the presenter makes room for
the rows and connects **Find Item** to that searchable window. The source
layout stays intact. QQ UI keeps a separate row for three inventory slots
its layout omits or gives zero size. Its first four hotbars also expose
actions 11 and 12 after their ten original buttons.

Hotbars use the active horizontal, vertical or hidden-spinner template to
reserve room for page controls. Its layout flags keep parent containers
from stretching the button grid into the spinner. Resize Delta or Vert
to eleven columns for the two-row arrangement in the reference captures.
The initial arrangement uses the skin's dimensions and saved settings.

Crystal actions follow the host's live availability. The Plot Items and
Achievements controls open the corresponding client windows when available.

Source coordinates are preferred initial placement data. The unsaved HUD solver
uses a deterministic priority order and packs main HUD windows around saved
`hud.pos` rectangles, the minimap and the menu. This placement step preserves the
computed window dimensions and orientation; it does not rearrange the controls
inside them. Dialog and transient-overlay layering is unchanged. Saved moves
remain authoritative. When the viewport cannot fit everything, the solver chooses
the least-overlapping candidate rather than promising an overlap-free layout.
Moving or resizing windows keeps per-character UI state, so fresh-install captures
must be distinguished from an existing player's saved layout.

## Optional host APIs

Each integration is detected at runtime. Installing the pack alone cannot
upgrade an older host.

- UI API 1.27 provides `hs.UI.session.TargetIdentity` and
  `hs.UI.plugins.MenuActivate`. The Target window checks whether the
  aggro meter belongs to the selected actor, even when two actors share
  a name. The Tools menu uses each entry's token and ignores a click if
  the entry has gone away. Earlier clients use matching nonempty labels
  and the plugin's current menu position.
- `hs.UI.character.Portrait` supplies the equipped player's current texture.
  The source equipment-drop target remains active when the texture is
  unavailable. A source illustration such as AYA's is preserved.
- `hs.UI.windows.ClassicPlacement` asks the client to read positions for
  this character. The editor previews returned positions before applying
  them. Cancel, resize or a change to the underlying layout invalidates
  the proposal. The pack has no access to arbitrary files.
- `hs.UI.layoutProfiles.Refresh` lets a layout change move an already
  open dialog. On hosts without it, close the affected dialog before
  applying a position change.
- `hs.UI.buffs.Occupied` and `hs.UI.character.GroupGauges` reduce individual
  model lookups. Older hosts use individual reads. Timers, targeting,
  effects and interaction stay with the host.
- `ui.CompileImageLayout` and `ui.DrawImageLayout` reuse relative image
  rectangles with the current draw's textures, clip and opacity. The Lua
  draw path remains available. Size and crop changes invalidate geometry.

On upstream Hailstone `a8600167`, Classic position import and the equipped
portrait are unavailable. Equipment drops, skin settings and the client's
shared layout profiles remain available. The pack uses individual buff and
group reads on this revision.

See [Skin layouts](features.md) for profile scope and available client tools.
The built-in client retains control of restricted editors and plugin actions.

Maintainers add skins through the catalogue, generated profiles, portable Lua
layouts and visual resources, then verify clean addon startup, model bindings,
visual states and live interactions. New features
can use new `hs.UI` methods while inherited presenters remain available.

The client distinguishes requested selection, loaded selection and errors.
Missing or failed entries remain visible with their status. A parsed source
layout is not proof of working interactions.

## Client restrictions

Selecting Modern controls inside a skin leaves the addon's permissions unchanged.
In Hailstone `bd477bfc`, the EQ menu reserves the Hotbar, Buff & Song Bar and
Nameplate Manager entries for built-in interfaces. Use built-in Modern for
the nameplate editor, hotbar key binding drafts, staged action swaps and
immediate hotbar layout saves. The host also restricts sign-in, plugin consent
and server management.

Install UI addons only from trusted sources. They can perform game actions.
`caps none` means the addon requests no ScriptHost capabilities. Loose folders
do not grant registry ownership.
