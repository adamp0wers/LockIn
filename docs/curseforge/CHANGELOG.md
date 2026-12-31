# Lock In! 1.0.2

Update the raid to **1.0.2** to browse the leader’s saved Hyjal maps before the briefing. Open Lock In! with `/lockin` or the minimap button.

- **Browse saved maps.** When you join a raid, pick any boss and phase to see the leader’s last saved layout. Leaders can use **Save layout** on each phase. Unfinished edits stay private until you save or start live.
- **Share a raid setup.** Open **••• → Export raid setup** to copy all 13 encounters into one code. The code includes drafts, saved layouts, player assignments and custom warnings. Private notes stay on your character.
- **Review imports.** Choose **••• → Import raid setup** and review the contents before confirming. **Restore previous setup** brings back the setup you replaced.
- **Find Ping easily.** Ping stays between Danger and Tank on the editing toolbar. It’s gray until you’re presenting live.
- **Spot the minimap button.** The smaller icon pulses on hover. A gold ring still draws attention to a missed briefing.

The loot check covered all 13 encounters. All 231 entries and their recorded drop rates are unchanged. This release targets WoW Forever 1.60.1.

## 1.0.1

Update everyone in the raid to **1.0.1** for marker sizes, danger paint and rapid pings. Open the board with `/lockin` or the minimap button.

- **Resize markers and text.** With Move selected, click a marker and drag a gold handle. The corner changes the icon size. The side changes the font size. Hold Shift to resize both, or right-click a handle to reset it.
- **Paint dangerous areas.** Choose Danger and drag to shade the ground red. Markers remain visible. Right-click a stroke to remove it, or use Undo. Paint and sizes carry over to saved layouts, live maps and Copy map.
- **Ping several spots.** The leader can select Ping map once and click repeatedly. Each gold ring fades after three seconds. Right-click or press Escape to finish. Alt-click also works with other tools selected.
- **Spot extra enemies.** Adds now uses a round badge with three helmeted enemies, both on the toolbar and on the map.
- **Keep reminders private.** Private notes now sits to the right of Loot in Briefing. Only you can see what you write there.

The loot check covered all 13 Hyjal encounters. All 231 entries and their recorded drop rates are unchanged. This release targets WoW Forever 1.60.1.

## 1.0.0

Open Lock In! with `/lockin` or the red minimap button. Everyone in a live briefing needs the addon. Use version 1.0.0 across the group for all features.

- Plan all 13 Hyjal Summit encounters in one Briefing panel. Share markers, movement arrows and assignments, then check who has the map open and who answered Ready.
- Look for a pulsing minimap button when your raid leader shares a map and your board is closed or you miss the ready check. Click to return without changing your answer.
- Search loot by boss or across the raid. Hover for a WoW tooltip and the observed drop counts. Shift-click to link an item in chat.
- As leader, Alt-click the map or use **Ping map** to point out a position for three seconds. In **Quick calls**, use **Draft /rw** to prepare a raid warning and review it before sending.
- Choose **Copy map** for a clean view, then press **Win+Shift+S** to copy it on Windows. No helper is required.

This release targets WoW Forever 1.60.1. Your saved plans, settings and key bindings carry over from Lock In! 0.5.3.

## 0.5.3 (Alpha)

- Encounter Coordinator is now Lock In! Open the board with `/lockin` or the minimap button. The earlier commands `/ec` and `/ecoord` still work.
- Added six minimap icons. Icon 31 has red chevrons and a white exclamation mark on black. Previously selected icons keep their numbers.
- The addon folder is now `LockIn`. If you used an earlier build, close WoW and move the old `EncounterCoordinator` addon folder out of AddOns. Before first login, copy each character’s `SavedVariables/EncounterCoordinator.lua` to `SavedVariables/LockIn.lua` to keep their plans. Keep the old file and do not overwrite an existing LockIn.lua.
- The live message format and key bindings are unchanged from 0.5.2.

## 0.5.2 (legacy package)

This build still uses the `EncounterCoordinator` folder and `/ec`. The new `LockIn` folder and `/lockin` command start with version 0.5.3.

- Removed the tank-count selector from the map and raid guide for Old Gloomlurker and Council of Thorns. Copied maps show the boss and phase without a tank count. The Tank marker is still available.
- Each encounter opens the most recently used layout. Older alternate drafts and checkpoints remain saved. When an assistant changes bosses during a live briefing, the raid follows the leader’s saved layout.

## 0.5.1

- Click the boss name to open Gallery. Switch to List or Spotlight without losing the current search. Each character remembers its last view.
- Search by boss, encounter number, alternate title, actor, wing, location, raid or ability. The raid selector currently contains Hyjal Summit.
- Inside Hyjal, defeated bosses have crossed-out names and dimmed portraits. The gold check marks the open map. Progress comes from the local client and leaves saved layouts untouched.
- The leader or a solo author can click **Copy map** beside **Save layout** before a pull. WoW saves a marked screenshot. Clipboard support on Windows requires the separate optional helper.
- Audience reactions are larger and float for 3.1 seconds. The one-second cooldown stays the same.

Update every client for these features. The 0.5.0 live message format and saved layouts are unchanged.

## 0.5.0

Use 0.5.0 on every client. Live messages have changed. Keep the per-character SavedVariables file when updating from 0.4.0.

- Pass raid lead during a live briefing to transfer the current encounter, setup, phases and other maps shared in that session. Personal drafts stay separate. While stopped, the new leader can switch between personal drafts and received maps in the menu.
- Drag abilities from the briefing to place multiple copies. Hover a spell to see its effect and response, or hover a placed copy for its specific location. Unverified dimensions are labeled. Spore-Scarred shows example patches until you place your own.
- Drag on empty ground with Move to select a group, then drag a selected item. Double-click an icon to edit its name in place.
- Drag the current raid symbol directly from the toolbar, or click it and drag any of the eight choices. A mark follows the unit it is dropped on. Player frames and attached marks are smaller. Hover a shortened player caption’s icon for the full name.
- Audience members and assistants can send one of ten floating reactions per second while watching a live map. The leader sees the reactions without a send button. Reactions leave no saved markup or ready replies.

## 0.4.0

Install 0.4.0 on every client for a live briefing. The new message format is incompatible with 0.3.x. Keep character SavedVariables on upgrade.

- Open the window with `/ec`, `/ecoord` or the minimap button.
- Raid assistants can draw and edit alongside the leader during a live briefing. Current members can inspect the same roster, pin it and see each person’s WoW reply, map status and reported version.
- Switch bosses with the arrows beside the title. Long boss labels under portraits now shorten to fit.
- A new encounter plan starts with one phase. Add, rename and delete phases. Save or restore a layout per phase and tank setup. Copy to the next phase, including a new one. The upgrade keeps edited pages from older plans.
- Edit each encounter’s raid warning in Quick calls or the guide. The addon keeps the text local and leaves sending to the player.
- Elder Minderel’s opening map includes friendly Ala’ro. Hover abilities to see local positioning cues, measured areas where available and sample targets. Unverified distances have no drawn boundary.

## 0.3.3

- Added a continuous gold border with dark outlines to the boss map, raid guide and standalone settings. The native game settings panel keeps its own frame.
- Kept the full drawing area inside the border at both briefing widths and at all window scales.
- No changes to saved plans or live messages. Custom names require 0.3.2 or later.

## 0.3.2

- Replaced all 13 arena backgrounds with low-detail diagrams. Removed the floor maps, route view and related controls.
- Added phase buttons next to the boss name. The active phase is highlighted. Live members follow the leader.
- With Move selected, the leader can double-click a marker to give it a name up to 20 characters. Enter saves, Escape cancels and saving a blank name restores the default.
- Names follow the marker through movement, undo and live updates. Use 0.3.2 on all clients to see custom names. Versions 0.3.0 and 0.3.1 show the default labels.

Automatic player positions stay hidden on arenas without verified world coordinates. Live sharing can pause during an encounter.
