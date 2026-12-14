# Skin layouts

**Alt+right-click** a skinned HUD frame and choose **Skin layouts...** in
any of the twenty skins. If every frame is hidden, open **Layout Profiles**
from Options and Alt+right-click that dialog. To move a click-through frame,
turn on **Layout mode (show every frame)** under **Arrange**.

## Save a setup

1. In **Saved**, enter a name and choose **Save current**. Each character
   can keep up to 16 layouts per skin. Use up to 48 letters, digits, spaces,
   underscores or hyphens. Reusing a name asks before replacing it.
2. Select a layout and choose **Preview and load**. On a different display,
   leave **Scale positions to this display** checked to adjust coordinates
   proportionally. Clear it to use the saved pixel positions.
3. Review the changes, then choose **Apply changes** or **Cancel**. **Undo
   last layout change** previews the previous settings for just the affected
   fields, even after you close the editor. Applying another change replaces
   this single undo point. Renaming and deleting a saved layout have their
   own confirmation and no undo.

The snapshot includes saved positions, sizes, scales, opacity, fading,
roll-up, frame locks, Modern layout choices, hotbar buttons per row and
global HUD, minimap and grid preferences. Window-specific manager designs,
bindings, actions and chat channels stay separate. For shared profiles with
visibility and chat settings, use **Shared Layout Profiles...** where the
client offers it. On older clients you may need to close a dialog before
changing its saved position.

## Arrange windows

**Classic** restores each skin's controls wherever a classic layout exists.
**Enhanced** uses Modern controls inside the skin for combat frames, chat,
hotbars, spells, inventory and bags. Both keep saved positions and sizes.
To make a smaller change, Alt+right-click one supported frame and toggle
**Use Modern layout**. The frame's default dimensions or anchors can differ
between layouts.

- **Snap to grid** aligns dragged edges at intervals of 4 to 64 design
  pixels. Hold Shift as you drag to place a window freely.
- **Reset windows** targets the frame you opened the editor from, a category
  such as chat or hotbars, or all windows. Choose positions, sizes,
  appearance and locks, or the full set of window settings. Resetting
  appearance also clears the per-window Modern layout preference.

## Import Classic positions

In **Import**, select a window or category and choose **Preview Classic
positions**. The client reads this character's saved Classic layout. The
default preserves windows you already placed. Clear **Keep windows I have
already placed** to include those windows too.

Review the outline preview where available and the list of changes. Applying
the import changes positions only. The skin keeps its own sizes and visibility,
so the resulting frame outlines can differ. Missing or unusable positions
are skipped. Nothing writes to your game folder. This feature needs a
Hailstone build with Classic position support and a matching saved layout.

## Modern tools and add-ons

Open **Tools** for available managers, Lua Scripts, Options, and menu entries
from active plugins. Add-on settings live in **Options → Addons**. The host
dispatches each menu entry to the plugin that supplied it.

You can also Alt+right-click chat for **Chat Window Manager**, inventory,
bags or the bank for **Advanced Inventory**, and supported unit frames or
buff trays for their managers. Apply a manager preset and select **Use
Modern layout** on that frame to see its custom design. A Modern hotbar's
frame menu includes **Modern hotbar options**. Some features, including the
hotbar binding editor and Nameplate Manager, require built-in Modern.
See [Modern controls and restrictions](interfaces.md#choosing-modern-controls).

## Narrow backpacks

Takus starts an ordinary eight-slot backpack with two columns. At 100%
scale, resize it to 35 × 266 for a single column. There is no title bar
on this bag. Alt+right-click its border or the gap between slots and
choose **Close**. The menu uses the same bag action as **Done**. Bags
that lack a usable frame or close action keep their button.

## Controllers and recovery

With a connected controller, **Interface → Use controller here** requests
menu focus for this editor on supported clients. Use the back button shown
on the Interface tab to cancel a preview or close the focused editor.
Keyboard Escape also works. For controller navigation throughout the game,
choose the built-in **Gamepad** interface.

**Interface** shows which interface the client requested and which actually
loaded. When switching is available, choose built-in **Modern** or
**Gamepad** and confirm the change for this server. A skin that fails before
it starts cannot show its editor. Select **Modern** in the login screen's
interface list, update or reinstall the pack through **Add-ons**, then
select your skin again.
