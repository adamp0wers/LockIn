# <img src="dist/LockIn-400.png" width="40" height="40" alt=""> Lock In! 1.0.2

Before a pull, the raid leader can share a Hyjal Summit map, show assignments and check who has the map open and who answered Ready. Each participant needs the addon.

[Addon files](LockIn) · [Minimap](#minimap-and-type) · [Release notes](docs/curseforge/CHANGELOG.md) · [Loot sources](docs/hyjal/LOOT.md) · [Raid reference](docs/RAID-TERMS.md) · [Technical notes](FOREVER-ADDONS.md) · [CurseForge project notes](docs/CURSEFORGE.md)

## Install

[Download Lock In! 1.0.2 on CurseForge](https://www.curseforge.com/wow/addons/lock-in/files/10762395) · [Changes in 1.0.2](docs/curseforge/CHANGELOG.md)

1. Close WoW. If you used **Encounter Coordinator**, follow the upgrade steps below before logging in.
2. Extract `LockIn-1.0.2-Forever.zip` into your Forever client's `Interface\AddOns` directory. From a source checkout, copy just the [LockIn folder](LockIn). The file path should end in `_forever_\Interface\AddOns\LockIn\LockIn.toc`. See [Forever’s install guide](https://foreverbase.org/en/addons/install/).
3. Enable **Lock In!** at character selection. Click the minimap button or enter `/lockin` to open the board. The commands `/ec` and `/ecoord` still work.

Use **1.0.2 on every client** to browse the leader’s saved layouts before a briefing. Players on 1.0.1 can still join live sessions. Older 0.5.x and 1.0.0 clients can lose marker sizes and danger paint when saving a plan. This build targets Forever 1.60.1 (interface 16001).

### Upgrading from Encounter Coordinator

With WoW closed, move the old `EncounterCoordinator` folder out of `Interface\AddOns`. Leave the original saved files intact. To keep plans and settings, **before first login** open each character’s `_forever_\WTF\Account\<account>\<realm>\<character>\SavedVariables` folder and copy `EncounterCoordinator.lua` to `LockIn.lua` in the same directory. Skip characters without an old file. Never overwrite an existing `LockIn.lua`. The addon reads the copied settings and saves future changes under `LockInDB`.

### Minimap and type

- Left-click to toggle the board. Drag to move the button around the minimap. Right-click for Settings, or use **••• → Settings** or `/lockin settings`.
- Hover over the minimap icon to make it pulse and flash. An expanding gold ring that continues after you move away means your leader is sharing a map while your board is closed, or you missed the associated ready check. Click to return to the map. Opening it leaves your ready-check answer unchanged. An explicit **Not ready** counts as an answer.
- The minimap and AddOns list use the same red, black and white Lock In! icon. **Reset minimap button** restores its position and visibility.
- The browser uses Segoe UI where installed. The distributable addon uses the localized game font until a licensed local font is enabled. The ZIP contains no Microsoft font. To use Segoe UI on your own Windows installation, close WoW and use the [local setup script](tools/Use-SegoeUI.ps1) with the installed folder. Replace the example path as needed. The script supports `-WhatIf` and a different licensed `-FontPath`. Keep any local font private. See [Microsoft’s font FAQ](https://learn.microsoft.com/en-us/typography/fonts/font-faq).

```powershell
.\tools\Use-SegoeUI.ps1 -AddonPath 'C:\Games\World of Warcraft\_forever_\Interface\AddOns\LockIn'
```

On first load, the addon keeps the opening layout and edited pages from a 0.3.x character. Untouched guide phases drop out. Your old encounter-wide baseline is available on the opening phase. Keep a backup of your SavedVariables if you want to return to the older version.

## Choose a boss

Old Gloomlurker and Council of Thorns open the last layout used for each boss. Older alternate drafts and checkpoints stay saved. Place as many **Tank** markers as you need.

Click the boss name to open Gallery. List puts each encounter on one line. Spotlight shows the highlighted boss and its ability icons. A new character starts with Gallery and remembers the last view used. You can change views while typing.

- Search by boss, actor, spell, location, wing, raid or exact encounter number. Try **#09**, **Ala’ro**, **Priestess of the Eclipse** or **Spore-Scarred**. Use ↑ and ↓ to highlight a result. Press Enter to open its map or Escape to close. The raid selector supports **All raids**. This build includes Hyjal Summit.
- Inside Hyjal, a line through a boss name means the client reported a kill. The gold check identifies the current map. Open any defeated boss for review. The count below the raid name covers the whole raid, even while filtering. See the [browser preview](#browser-preview) for a simulated instance.
- Progress comes from this character’s in-game instance information. Only identified kills get a line. Unavailable records stay unmarked. If only some encounters are known the count omits the total. The addon keeps progress out of the saved plans.
- Search, hover and changes of view stay local. Opening a different encounter affects a live presentation when you are an editor. Other members can inspect privately and choose **Return to live**.

## Browse saved maps before a briefing

Join a raid and open **/lockin**. Choose any boss or phase. The green **Leader** button means you’re looking at a layout saved by the current raid leader. Hover to see their name or click to request an update. **Syncing** means a transfer is in progress. **Starter** shows the original positions when there is no saved layout or the leader has no compatible addon. Both players need a build with saved map sharing.

The leader uses **Save layout** on each phase they want to share. This also chooses the encounter’s layout when it has two variants. New phases, renamed titles and edits stay in the working draft until saved. Deleting a saved phase removes it from the shared list. Undo restores it.

Members browse independently. Their own drafts stay on their characters. The addon keeps the received maps in memory until the leader changes or the player leaves. Receiving maps does not open the window, start a ready check or count as viewing a live briefing. Assistants can switch between **Open my drafts** and **Browse leader maps** under **•••**.

### Transfer an entire setup

1. On the author's character, open **••• → Export raid setup**. Press **Ctrl+C** to copy the selected code. A nonleader sees **Export my setup** for their own book. Keep the whole `LOCKIN1-` code in one plain text file.
2. On the receiving character, finish any live session. Open **••• → Import raid setup**, paste with **Ctrl+V**, then choose **Review**. Check the boss, layout, phase and warning counts before choosing **Import**.
3. **••• → Restore previous setup** switches back to the last setup. Restoring also keeps a copy of the setup you replaced.

The code includes all 13 encounters and 15 layouts, phase names and order, working drafts, saved checkpoints, markers, player assignments, labels, sizes, arrows, danger paint and custom raid warnings. It can contain player names and unfinished work. Share it with people you trust. Private notes, custom scratch boards, window settings, ready checks and chat history stay out of the code.

## Run a briefing

1. Click the boss name, or use the adjacent arrows to move between encounters. A new plan starts with one **Phase 1**. Select **+ Phase** to add a named layout or use **Copy to next phase** to begin with the current placements.
2. Place markers and draw movement privately. Use **Abilities** to preview where an attack lands. **Private notes**, to the right of **Loot**, shows positioning advice and personal reminders for this boss. Only you can see what you write. Lock In! saves it on this character and leaves it out of live updates and copied maps. Use **Label** to put shared text on the map. The [raid reference](docs/RAID-TERMS.md) covers all 13 encounters.
3. Use **Check versions** while grouped to compare reported versions before sharing. A version marked current matches the newest version reported by this group. Unknown means the addon has no recent answer. It cannot check a public release service.
4. As party or raid leader, click **Start live** once. The board opens for members who have auto-open enabled, deferred in combat. The click also requests WoW’s native ready check when available. WoW plays the recipient cue. The leader gets the same sound when the game confirms the check. A blocked check leaves the board usable. The `/lockin live` command starts the map without requesting the native check.
5. The raid leader and any current raid assistants can edit at the same time. Markers move and arrows grow as you draw. The group follows changes to the boss or phase. A change to the same object can conflict. If the addon asks you to retry, use the updated shared board. Members can inspect other maps privately and use **Return to live** to follow the presentation.
6. **Stop live** or close the leader’s window to end sharing. Members retain the last complete plan. They can use **Return** while following the presentation or **Last plan** afterward.

**Start live** presents the leader’s current working plan, including edits made since the last save. An assistant’s own working draft returns when the session ends or the assistant loses edit rights. A member without assist can still open the complete roster.

### Find a drop in Briefing

Select **Loot** between **Quick calls** and **Private notes**. **Boss** lists drops for the current encounter. **Raid** searches all 13 Hyjal bosses without changing the live map. Search by name, item ID, slot, type or token class. Try `leather boots`, `priest token`, `ilvl 75` or `280603`. Use the mouse wheel or the page arrows to browse. Escape in the search box clears the filter and releases the keyboard.

Hover over a row for the game's item tooltip and the recorded count below the table. **Shift-click** anywhere on the row to insert the item link at the cursor in chat. If chat is closed, WoW opens a draft. Press Enter to send or Escape to cancel. If you changed the game's chat-link shortcut, use that modifier instead.

**Observed** gives the proportion of public records containing the item. A dash means a reliable rate is unavailable. Quest-only items can require progress on a quest. The [loot sources](docs/hyjal/LOOT.md) list the samples and exceptions for each boss.

### Pings, audience reactions and leadership

**Ping map** stays between **Danger** and **Tank** on the editing toolbar. It’s gray until you’re presenting live. Select it once and click as many spots as you like. Each click creates its own gold ring that pulses and fades over three seconds. Right-click the map, press Escape, click **Ping map** again or choose another tool to finish. You can also **Alt-click** repeatedly without switching tools.

Pings appear immediately for the leader. Lock In! groups fast clicks for viewers on the same encounter and phase. Board changes take priority on a busy connection, so older pings may expire before being shared. Pings leave markers, undo history and saved layouts untouched.

Use the [two-player preview](#browser-preview) with `#handoff` to try audience reactions. The person and pencil toggle assistant rank. The adjacent crown passes leadership. The three center buttons change which windows you see.

- While the leader presents, members and assistants open the smiley at the lower right of their live map. Choose Up Vote, Down Vote, Cry, Laugh, Love, Clap, Wow, Thinking, Angry or Celebrate. Each player can send once per second. Everyone watching that encounter and phase sees the larger icon rise and fade over 3.1 seconds. The leader receives reactions without a send button.
- Reactions are temporary. They do not change assignments, send a ready reply, affect undo or appear in a map export. An unsent reaction expires after one second if live map traffic takes priority.
- When WoW changes leaders during a live session, the new leader continues the last complete map, active phase and other encounters shown during the session. A rank change cancels unfinished gestures and uses current assistant permissions. The new leader can edit immediately once a complete board is available. No second ready check starts.
- The new leader's working copies stay separate from personal drafts. After stopping the presentation, use **••• → Open my drafts** or **Open last raid maps**. Unshown personal drafts, checkpoints, notes and warning text stay on their original character. Combat restrictions can delay delivery. If the previous leader disconnects before an edit reaches anyone else, that unsent edit cannot be recovered.

### Ready count

Use `#roster` in the [browser preview](#browser-preview) to compare the two pinned rosters and see a sample decline. Both players have the current map open. One has answered Ready and one has answered Not ready.

**2 of 10 ready** means two players have both a positive native ready-check result and the leader’s current map and phase open. The initiator counts automatically. The badge turns green when everyone meets both conditions. Everyone can hover for the same roster. Click to keep it open while replies arrive. Click again or click outside to dismiss it. Players needing attention appear first. Separate columns show **Live map**, **WoW check** and **Version**. A player can be viewing the correct map and still have answered **Not ready**. An unanswered prompt shows **Waiting**, then **No reply** after the check ends.

If the game never confirms a check, or 60 seconds pass after it finishes, the badge reports **viewing**. An open map alone does not establish that a player acknowledged an assignment. During a pause, **last seen** identifies the last known count. Version checks and readiness are independent.

### Phases and saved layouts

- Start with **Phase 1**. Click the selected phase to rename it. **+ Phase** creates a new page with the opening actor positions. Use up to eight unique phase names of up to 20 characters each. Hover a numbered button to read its full name. **••• → Delete phase** removes the selected phase after confirmation. The last phase cannot be removed.
- **Save layout** (disk) stores a checkpoint for this encounter and phase. If you lead a raid, members receive this saved phase automatically. Your working plan continues to autosave separately. **Load layout** (folder) restores the checkpoint on the selected phase. Your checkpoint follows a rename. Loading changes the live map if you are editing it.
- **Copy to next phase** (page with arrow) duplicates the current markers, names, labels, sizes, danger paint and arrows. It selects the next phase and adds one when needed. It asks before replacing an existing phase. **Undo** reverses that change. The next phase’s saved checkpoint is preserved.
- In **Briefing → Quick calls**, choose **Draft /rw** beside any call or the encounter's raid warning. WoW opens the command in chat. Review it and press Enter to send, or Escape to cancel. If you already have a draft, finish or cancel it first.
- Beside **Raid warning**, **Edit** changes the warning for this character. Save a blank field to restore the default. **Copy** selects the complete command for Ctrl+C. A manual setup export includes custom warnings. Automatic map sharing excludes them. Private notes always stay local.

### Copy a map to Discord

The leader or a solo author can copy a clean image of the current phase. The map includes committed danger paint, markers, movement arrows, placed abilities, names and labels at their chosen sizes. The brush cursor, resize handles, briefing, roster, selections, pings, floating reactions and private notes stay out.

1. Before combat, click **Copy map** beside **Save layout**. The map stays still while the live session continues.
2. Press **Win+Shift+S** on Windows. Choose a rectangular snip and drag around the gold border, leaving the instructions outside your selection.
3. Click **Done** or press **Escape** to return to the board. Paste with **Ctrl+V** in Discord and review the image before sending.

No extra app or folder setup is needed. Lock In! never takes a screenshot or sends the image. A phase, encounter or leadership change can close the preview.

### Ability ranges

Hover an ability row or its icon. The preview follows the placed boss, tank or sample target. A free **Star** sets the example location for player or ground effects. A main tank marker sets the example facing for frontal attacks. Only the person hovering sees the overlay. Click a spell icon for its reference URL.

Drag a row or spell icon from **Abilities** to place a copy on the map. Repeat to show several landing sites. Hover a copy to inspect that location or the row to see your placements together. The caption describes what happens and how to respond. Spore-Scarred shows six illustrative patches until you supply your own positions.

The diagrams use an approximate scale. Unverified areas use symbols without a measured boundary. [Range notes and sources](docs/ABILITY-RANGES.md) list the measurement and positioning assumptions. On **Elder Minderel**, the green **Ala’ro** marker is the friendly bear to heal. Use **Adds** for hostile waves.

### Map controls

With **Move** selected, click an icon to show its gold handles. Drag the diagonal handle outward to enlarge the icon. Drag the side handle on the text to change the font size. For a standalone label, hover over the text to reveal its handle. Drag the body to move the marker or label.

- Hold **Shift** when you start dragging to resize both parts together. Drag a box around a group first to resize several placements in one edit. Hover over the selected marker you want to use as the starting point.
- Sizes range from 60% to 200% in 10-point steps. Right-click a handle to restore 100%. Press Escape during a drag to cancel it.
- Choose **Danger** (red exclamation mark) to paint underneath placements. Click once for a spot or drag to cover an area. Overlapping passes keep the same transparency. Right-click in Danger mode to remove the most recent stroke at that spot, even under an icon. Select Move or click Danger again to finish. The limit is 24 strokes per phase, subject to the shared plan size limit.
- A drag counts as one Undo. Resizing and paint follow the phase into saved layouts and the live presentation. Everyone needs the updated addon to see these edits. The 1.0.0 release can display the underlying markers but drops the extra details when it re-saves a plan.

| Control | Effect |
| --- | --- |
| Copy map | [Snip the current map](#copy-a-map-to-discord) with Win+Shift+S. |
| Ping map | As the live leader, click repeatedly to place three-second rings. Right-click or press Escape to finish. Alt-click works with any tool selected. |
| Tank, Healer, DPS | Place numbered role markers. Older melee and ranged markers migrate to DPS while retaining locations and links. |
| Move → double-click an icon | Edit the name directly under the icon, up to 20 characters. Enter or clicking away saves. Escape cancels and an empty name restores the default. A name changes the caption only. |
| Boss portrait | Place a named actor. Long captions shorten under the marker. Hover over its palette portrait for the full name. |
| Adds | Place a repeatable cluster for extra enemies. Mark separate spawns, pickups or kite paths. Where known, the tooltip lists the relevant enemies. |
| Raid markers | Drag the visible symbol straight onto the map. Click to open all eight, then drag any symbol from the tray. The bar remembers your choice. Drop on a unit to attach it. Reusing a symbol moves the same mark. This leaves in-game target marks unchanged. |
| Move → drag on empty ground | Draw a selection box, then drag a selected object to move the group. Escape or right-click cancels. Undo reverses a group move in one step. |
| Players & groups | Select a named member or group. On crowded maps, hover over a player icon to read a shortened name in full. **My spot** highlights your assigned marker or group. |
| Move, Arrow, Erase | Drag to move or draw. Begin on a marker to anchor an arrow. Right-click an item to erase it. Right-click first cancels an unfinished action. |
| Undo and Redo | Restore or repeat a local edit, including Clear and Reset. Changes are sent while live. |
| ••• → Clear map | Empty just the active phase. |
| ••• → Reset map | Restore that phase’s original boss placements. Appears only when the map differs. |
| Briefing | Review Abilities, Roles, Quick calls, Loot and Private notes beside the map. |

The window border has a gold edge between dark outlines. It surrounds the map and standalone settings. It scales with the window and stays outside the drawing area.

Legacy custom slots remain accessible through `/lockin generic` for existing saves. That command ends a live Hyjal session before loading another private plan.

### Automatic positions

Assigned tokens are part of the plan. Automatic player dots form a separate pre-pull layer. They require readable `UnitPosition` data in Hyjal Summit and a verified projection onto the current map. If either is missing, no dot is drawn. Combat, encounter start and hidden windows clear the layer. There is no manual positioning fallback. Coordinates are never saved or sent.

The 13 diagrams have no verified world origins, so actual positions stay hidden in this build. The browser’s **••• → Player positions** demonstration uses simulated coordinates and anchors. See [technical limits](FOREVER-ADDONS.md#position-limits).

### Communication

WoW routes dedicated addon messages through the active group. Nobody joins a public chat channel. The leader sends a complete plan and then changes, movement samples and heartbeats. Every client draws from its own local assets. When encounter or chat restrictions suspend delivery, members can review the last complete plan. Leave the presentation running to synchronize when restrictions end. The [transport notes](FOREVER-ADDONS.md) describe messages, identity checks and recovery.

Use `/lockin`, `/ec` or `/ecoord` with any of these commands.

| Command | Result |
| --- | --- |
| `/lockin`, `/lockin map` | Toggle the window or open the boss map. |
| `/lockin briefing` | Toggle the pinned briefing. |
| `/lockin live`, `/lockin stop` | Present the board without a new ready check or end sharing. |
| `/lockin positions` | Toggle automatic dots if available. |
| `/lockin settings` | Change the minimap button visibility, automatic opening, personal highlight or scale. |
| `/lockin minimap show`, `hide`, `reset` | Show, hide or restore the minimap button. |
| `/lockin reset` | Recenter and reset the scale without clearing plans. |
| `/lockin status` | Report version, font, coordinate availability, raid progress when known, channel, restrictions and packet counts locally. |

## Browser preview

Open `dist/LockIn-preview.html` after the [preview build](#rebuild-and-test). Choose **Both views**. It starts with a simulated completed two-person ready check. Stop and restart using **Start live** to answer as the other player. Click the ready number on both clients to compare the two rosters. The person-and-pencil control beside the minimap icon promotes the simulated member to raid assistant. Draw on either map. Click the same control again to return to member access. The game sound plays only in WoW. The crossed swords simulate an encounter pause.

The preview runs two copies of the packaged Lua. Its data resets on reload. Named boss images load from [Hyjal](https://hyjal.cc/dungeons/hyjal-summit) and [Method](https://www.method.gg/wow-forever/raids/hyjal-summit) when a matching image and network access are available. Missing or offline images and exported PNGs use local identifiers. In game, the client renders creature display IDs and supplies the actual spell textures. The browser preview shows a short item summary in place of the in-game tooltip. It can copy PNG images directly when clipboard access is available. The extra **Save PNG** control downloads the active map from the browser.

Append `#boss=5`, `#boss=11`, `#handoff` or `#roster` to the local preview URL to start a specific test. Use `#picker=gallery&cleared=1,3,5,8,12` to simulate five defeated bosses.

## First in-game test

The local tests cover Lua 5.1, simulated group messaging and the browser. Actual game rendering, audio, server delivery and coordinate access require a Forever client.

Before starting live, save a marked phase on the leader. Move a marker again without saving. Join with a second client and check that it sees only the saved placement while browsing other bosses. Click Save layout again and check that the member’s view updates. Try the same flow in the browser preview with `#setup` appended to the URL.

1. Form a raid on matching versions. Give one player assist and leave another as a member. Verify **Check versions** and one native prompt per recipient from **Start live**. Pin the roster on all three clients. Compare a decline, an unanswered check and a closed map.
2. Have the leader drag a tank while the assistant draws a linked arrow. Check a member’s view during and after the gestures. Demote the assistant and check that editing stops. Test right-click erase, Undo, Reset, Clear and recovery after a reload.
3. With Move selected, double-click a tank, enter a name and verify both clients agree. Switch phases, return and verify the name. Clear it to restore the number. Check the open-map count on each client. End the presentation and confirm that subsequent edits remain private.
4. Save the opening layout, copy it forward, rename the second phase and move a marker. Verify that each layout loads independently. Edit and restore a warning without posting to chat. Hover Wild Slash, Lunar Rage and Lunar Fire. Confirm that the preview clears when the mouse leaves.
5. Choose Diamond and drag it to a named player. Drag the remembered Diamond from the toolbar to a different player. Add two copies of an ability, select both and move them. Transfer leadership immediately after releasing the drag. Verify the new leader can revisit the other bosses and phases.
6. Have a member and an assistant react at the same time. Verify the leader sees the animations and has no send button. Pass the crown and check that the button switches sides. Verify the roster and layout remain unchanged.
7. Repeat inside Hyjal. Check `/lockin status` before the pull. Confirm hidden dots when coordinates are unavailable, pause during the encounter and recovery afterward. Transfer leadership and verify editing changes hands.
8. Join an already-started Hyjal raid. Compare all three views with the instance lock, including Old Gloomlurker and Anara. Wipe, kill a boss, reopen the picker, reload the UI and zone out. Verify that a wipe adds nothing and the lines disappear outside the raid.
9. Close the member’s board during a live presentation. Check for a pulsing minimap button, click it to return, and confirm that the ready answer stays the same. Let another check expire unanswered with the board open.
10. In Briefing, search Loot for `token` across the raid. Check the game’s tooltip on a first hover and while paging. Shift-click a drop with chat closed, then Shift-click another with the cursor inside an existing draft. Check for one link per click and press Escape to discard the draft. Confirm the leader’s boss and phase remain unchanged.
11. As leader, click **Copy map**, press Win+Shift+S and snip the marked map. Verify the image in a paste preview, then cancel the post. Check both Done and Escape keep the presentation live.
12. As leader, Alt-click a marker with Erase selected. Verify it stays put. Select **Ping map** once and click a trail of spots quickly. On both clients, look for several gold rings at once, each fading in turn after three seconds. Press Escape and check that the board stays open with Erase selected.
13. In **Quick calls**, click **Draft /rw** beside a call. Check the text, try a second call with the first draft still open, then cancel with Escape. Repeat with the edited raid warning. No message should be sent.

## Review loot before packaging

### Update the starting maps from an author’s export

Save the full code to a UTF-8 text file outside the repository. With Python and the Lua 5.1 test dependency `lupa`, run `python tools/raid_defaults.py path/to/setup.txt`. Review each fight, the named assignments, warnings and differences between working phases and saved layouts. Check map labels for personal details before publishing.

Run `python tools/raid_defaults.py path/to/setup.txt --apply` to replace only `LockIn/DefaultSetup.lua`. The template keeps saved phases and custom raid warnings. Layouts with no saved phase use the original starting positions. A fresh character gets the template on first login. Existing characters keep their own books. Test with `python -m unittest discover -s tests -p "test_raid_defaults.py"` and `python tools/build.py --test`. Keep the raw export out of releases.

### Prepare a release

Start each release with the intended version in the TOC and Main.lua. From the repository root, run the Python 3.10+ updater. Only this first step needs Internet access. It reads the [14 Wowhead Forever tables and both guides](docs/hyjal/LOOT.md) using the Python standard library. The game uses a local snapshot.

```powershell
python tools/loot_update.py review
```

**Show the owner the report and wait for a decision before packaging**, including when there are no changes. Open `dist/loot-review/review.html` to compare old and new counts, sample sizes and observed rates. Search by boss, item or ID. Check newly discovered drops, source disagreements, known exceptions and the exact file edits. The same directory contains `review.json` and `changes.diff`. Review files stay local and outside the addon.

After the owner chooses to apply the proposal, replace `REVIEW_ID` with the 12 characters shown in that report.

```powershell
python tools/loot_update.py approve REVIEW_ID
python tools/loot_update.py status
```

Approval applies only the displayed edits to `LockIn/LootData.lua`, its [source notes](docs/hyjal/LOOT.md) and the bundled credits. The live AddOns junction sees approved file changes immediately. Use `/reload` if the game is running. The updater never reads or writes character saves. It does not package, push or upload.

If a page fails, retry the review. To deliberately keep the entire installed snapshot, the owner can choose `python tools/loot_update.py approve REVIEW_ID --keep-current` even after an incomplete check. Held records and unconfirmed candidates are excluded from proposals. Missing items are never automatically removed.

The ZIP builder and CurseForge check require the approved report for this version and these loot files. Starting a new review cancels the previous approval. Changes to the version, loot data, source notes, credits, report or diff require a new review. Publishing requires a separate decision.

## Rebuild and test

Local tests use Python 3.10+ and Lua 5.1 or the Python package `lupa`. The game requires none of these tools. These checks work offline, including while a decision is pending, and create no package.

```powershell
python -m unittest discover -s tests -p "test_loot_update.py"
python tools/build.py --test
```

After the [loot review](#review-loot-before-packaging) and the owner's go-ahead, build and check the local release.

```powershell
python tools/build.py
python tools/curseforge_check.py
```

The builder tests the extracted ZIP before replacing the local package. To verify the single launcher icon and 400-pixel project avatar, use Node with `sharp`. Omit `--check` to regenerate them from [the official artwork](tools/icons/LockIn.svg).

```powershell
node tools/icons/build.cjs --check
```

The full importer and simulated game preview also use Playwright, the [private Hyjal reference mirror](tools/hyjal/MIRROR-NOTE.md) and [import dependencies](tools/hyjal/README.md). The preview checks the packaged Lua and loads checksum-pinned [Fengari](https://github.com/fengari-lua/fengari-web) packages at build time.

```powershell
node tools/arenas/render.cjs --check
node tools/arenas/compare.cjs
node tools/hyjal/import.cjs --check
node tools/ranges/build.cjs --check
node tools/hyjal_art/build.cjs --check
node tools/hyjal_art/emotes.cjs --check
node tools/hyjal_art/portraits.cjs --check
python tools/preview/build.py
node tools/navigation/build.cjs
node tests/preview.cjs
node tests/ability_hover.cjs
node tests/transfer_preview.cjs
node tests/markers_preview.cjs
node tests/board_tools.cjs
node tests/preview_shell.cjs
node tests/picker_preview.cjs
node tests/loot_preview.cjs
node tests/live_tools.cjs
node tests/map_copy.cjs
node tests/navigation.cjs
node tests/native_capture.cjs
```
