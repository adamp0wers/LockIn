# Encounter Coordinator 0.5.2

[Installable ZIP](dist/EncounterCoordinator-0.5.2-Forever.zip) · [Interactive preview](dist/EncounterCoordinator-0.5.2-preview.html) · [Boss picker](dist/EncounterCoordinator-pickers.html#picker=gallery&cleared=1,3,5,8,12) · [Optional Windows helper](dist/EncounterCoordinator-0.5.2-MapClipboard-Windows.zip) · [Compare arena diagrams](dist/EncounterCoordinator-arenas.html) · [Minimap icons](dist/EncounterCoordinator-arrows.html) · [CurseForge checklist](docs/CURSEFORGE.md) · [Raid reference](docs/RAID-TERMS.md) · [Technical notes](FOREVER-ADDONS.md)

## Install

1. Install **0.5.2 on every client** for this test. This update keeps the 0.5.0 live message format. Clients on 0.4.x or earlier need an update to join. Existing drafts and saved layouts still load. [Public release checks](docs/CURSEFORGE.md) remain open.
2. With WoW closed, replace the old addon folder with the one from this ZIP. Extract the `EncounterCoordinator` folder under the active Forever client’s `Interface\AddOns`. Verify the path ends in `_forever_\Interface\AddOns\EncounterCoordinator\EncounterCoordinator.toc`. Keep the character’s SavedVariables on upgrades.
3. Enable **Encounter Coordinator** in AddOns at character selection. After login, open it with the minimap button or `/ec`. If another addon already uses `/ec`, use `/ecoord`. Both accept the same commands. The package targets interface **16001**. See [Forever’s install guide](https://foreverbase.org/en/addons/install/) for folder locations.

### Minimap and type

- Click the button to open or close the board. Drag it around the minimap. Right-click it for Settings, also available from **••• → Settings** or `/ecoord settings`. Choose any of the 30 circular icons. The selected image and angle are personal to that character. **Reset minimap button** restores the arrow and gold star (23), position and visibility. The AddOns list also uses icon 23. Existing icon preferences keep their numbers.
- [Compare arrow icons](dist/EncounterCoordinator-arrows.html) shows Pathfinder and choices 21–30 side by side at 16, 24, 34 and 48 px. [Original icons](dist/EncounterCoordinator-icons.html) shows choices 01–20. Select a button on the minimap or in the grid. **Selected** isolates that choice. **Try in addon preview** opens the simulated board with that number. In WoW, use the same number in Settings to save it. The game uses a single 34-unit button scaled with your UI.
- The browser uses Segoe UI where installed. The distributable addon uses the localized game font until a licensed local font is enabled. The ZIP contains no Microsoft font. To use Segoe UI on your own Windows installation, close WoW and use the [local setup script](dist/Use-SegoeUI.ps1) with the installed folder. Replace the example path as needed. The script supports `-WhatIf` and a different licensed `-FontPath`. Keep any local font private. See [Microsoft’s font FAQ](https://learn.microsoft.com/en-us/typography/fonts/font-faq).

```powershell
.\dist\Use-SegoeUI.ps1 -AddonPath 'C:\Games\World of Warcraft\_forever_\Interface\AddOns\EncounterCoordinator'
```

On first load, the addon keeps the opening layout and edited pages from a 0.3.x character. Untouched guide phases drop out. Your old encounter-wide baseline is available on the opening phase. Keep a backup of your SavedVariables if you want to return to the older version.

## Choose a boss

[Old Gloomlurker](dist/EncounterCoordinator-0.5.2-preview.html#boss=5) and [Council of Thorns](dist/EncounterCoordinator-0.5.2-preview.html#boss=11) open the last layout used for each boss. Older alternate drafts and checkpoints stay saved. Place as many **Tank** markers as you need.

Click the boss name to open [Gallery](dist/EncounterCoordinator-0.5.2-preview.html#picker=gallery). [List](dist/EncounterCoordinator-0.5.2-preview.html#picker=list) puts each encounter on one line. [Spotlight](dist/EncounterCoordinator-0.5.2-preview.html#picker=spotlight) shows the highlighted boss and its ability icons. A new character starts with Gallery and remembers the last view used. You can change views while typing.

- Search by boss, actor, spell, location, wing, raid or exact encounter number. Try **#09**, **Ala’ro**, **Priestess of the Eclipse** or **Spore-Scarred**. Use ↑ and ↓ to highlight a result. Press Enter to open its map or Escape to close. The raid selector supports **All raids**. This build includes Hyjal Summit.
- Inside Hyjal, a line through a boss name means the client reported a kill. The gold check identifies the current map. Open any defeated boss for review. The count below the raid name covers the whole raid, even while filtering. [Try five simulated kills](dist/EncounterCoordinator-pickers.html#picker=gallery&cleared=1,3,5,8,12).
- Progress comes from this character’s in-game instance information. Only identified kills get a line. Unavailable records stay unmarked. If only some encounters are known the count omits the total. The addon keeps progress out of the saved plans.
- Search, hover and changes of view stay local. Opening a different encounter affects a live presentation when you are an editor. Other members can inspect privately and choose **Return to live**.

## Run a briefing

1. Click the boss name, or use the adjacent arrows to move between encounters. A new plan starts with one **Phase 1**. Select **+ Phase** to add a named layout or use **Copy to next phase** to begin with the current placements.
2. Place markers and draw movement privately. Use **Abilities** to preview where an attack lands. **Notes** holds the opening positioning advice and your private assignments. Put shared text on the map with **Label**. The [raid reference](docs/RAID-TERMS.md) covers all 13 encounters.
3. Use **Check versions** while grouped to compare reported versions before sharing. A version marked current matches the newest version reported by this group. Unknown means the addon has no recent answer. It cannot check a public release service.
4. As party or raid leader, click **Start live** once. The board opens for members who have auto-open enabled, deferred in combat. The click also requests WoW’s native ready check when available. WoW plays the recipient cue. The leader gets the same sound when the game confirms the check. A blocked check leaves the board usable. The `/ecoord live` command starts the map without requesting the native check.
5. The raid leader and any current raid assistants can edit at the same time. Markers move and arrows grow as you draw. The group follows changes to the boss or phase. A change to the same object can conflict. If the addon asks you to retry, use the updated shared board. Members can inspect abilities, browse the guide and use **Return** to follow the presentation.
6. **Stop live** or close the leader’s window to end sharing. Members retain the last complete plan. They can use **Return** while following the presentation or **Last plan** afterward.

The leader starts and ends sharing. The leader’s current plan is the shared copy. An assistant’s own working draft returns when the session ends or the assistant loses edit rights. A member without assist can still open the complete roster.

### Audience reactions and leadership

Use the [two-player preview](dist/EncounterCoordinator-0.5.2-preview.html#handoff) to try [audience reactions](dist/EncounterCoordinator-0.5.2-reactions.png). The person and pencil toggle assistant rank. The adjacent crown passes leadership. The three center buttons change which windows you see.

- While the leader presents, members and assistants open the smiley at the lower right of their live map. Choose Up Vote, Down Vote, Cry, Laugh, Love, Clap, Wow, Thinking, Angry or Celebrate. Each player can send once per second. Everyone watching that encounter and phase sees the larger icon rise and fade over 3.1 seconds. The leader receives reactions without a send button.
- Reactions are temporary. They do not change assignments, send a ready reply, affect undo or appear in a map export. An unsent reaction expires after one second if live map traffic takes priority.
- When WoW changes leaders during a live session, the new leader continues the last complete map, active phase and other encounters shown during the session. A rank change cancels unfinished gestures and uses current assistant permissions. The new leader can edit immediately once a complete board is available. No second ready check starts.
- The new leader's working copies stay separate from personal drafts. After stopping the presentation, use **••• → Open my drafts** or **Open last raid maps**. Unshown personal drafts, checkpoints, notes and warning text stay on their original character. Combat restrictions can delay delivery. If the previous leader disconnects before an edit reaches anyone else, that unsent edit cannot be recovered.

### Ready count

[Compare the two pinned rosters](dist/EncounterCoordinator-0.5.2-preview.html#roster) to see a sample decline. Both players have the current map open. One has answered Ready and one has answered Not ready.

**2 of 10 ready** means two players have both a positive native ready-check result and the leader’s current map and phase open. The initiator counts automatically. The badge turns green when everyone meets both conditions. Everyone can hover for the [same roster](dist/EncounterCoordinator-0.5.2-ready.png). Click to keep it open while replies arrive. Click again or click outside to dismiss it. Players needing attention appear first. Separate columns show **Live map**, **WoW check** and **Version**. A player can be viewing the correct map and still have answered **Not ready**. An unanswered prompt shows **Waiting**, then **No reply** after the check ends.

If the game never confirms a check, or 60 seconds pass after it finishes, the badge reports **viewing**. An open map alone does not establish that a player acknowledged an assignment. During a pause, **last seen** identifies the last known count. Version checks and readiness are independent.

### Phases and saved layouts

- Start with **Phase 1**. Click the selected phase to rename it. **+ Phase** creates a new page with the opening actor positions. Use up to eight unique phase names of up to 20 characters each. Hover a numbered button to read its full name. **••• → Delete phase** removes the selected phase after confirmation. The last phase cannot be removed.
- **Save layout** (disk) stores a personal checkpoint for this encounter and phase. Your working plan continues to autosave separately. **Load layout** (folder) restores the checkpoint on the selected phase. Your checkpoint follows a rename. Loading changes the live map if you are editing it.
- **Copy to next phase** (page with arrow) duplicates the current markers, names, labels and arrows and selects the next phase. It adds a phase when needed. It asks before replacing an existing phase. **Undo** reverses that change. The next phase’s saved checkpoint is preserved.
- Use **Quick calls → Edit /rw** to change this character’s raid warning for the encounter. Saving a blank field restores the default. **Copy /rw** selects a complete command. Press Ctrl+C, then paste it into the game chat to send it yourself. Warning edits and private notes stay local.

### Copy a map to Discord

The leader or a solo author can use **Copy map**, the clipboard beside **Save layout**. It captures the boss, phase, committed markers, movement arrows and placed abilities. The briefing, roster, temporary selections, floating reactions and private notes stay out. Read any placed player names and labels before sharing.

1. On Windows, extract the separate [Map Clipboard ZIP](dist/EncounterCoordinator-0.5.2-MapClipboard-Windows.zip). Open `MapClipboard.exe`, click [Choose folder](dist/EncounterCoordinator-0.5.2-helper.png), select your Forever client’s `_forever_\Screenshots` folder, confirm **Watching** and minimize to the tray. Only the person copying needs the helper. It saves your folder choice and does not start with Windows.
2. Before combat click **Copy map**. WoW briefly displays the card and saves a screenshot. The helper checks only new WoW screenshots in the chosen folder for all twelve marks, crops the [map card](dist/EncounterCoordinator-0.5.2-map.png) and puts the image on the clipboard. The game’s original screenshot remains on disk.
3. Wait for **Map copied** or a new **Last copy** time in the helper. In Discord press Ctrl+V, review the image and send it yourself. The addon cannot confirm a clipboard update. If a screenshot is skipped, the old clipboard contents may still be present.

The helper is an unsigned local Windows build with source included. Keep it outside `Interface\AddOns`. It has no upload or chat function. Close it to stop watching. Without it the in-game button still saves a screenshot. The browser preview can copy a PNG directly and shows the image for manual copying if the browser declines. [Setup and troubleshooting](tools/clipboard/README.txt)

### Ability ranges

Hover an ability row or its icon. The preview follows the placed boss, tank or sample target. A free **Star** sets the example location for player or ground effects. A main tank marker sets the example facing for frontal attacks. Only the person hovering sees the overlay. Click a spell icon for its reference URL.

Drag a row or spell icon from **Abilities** to place a copy on the map. Repeat to show several landing sites. Hover a copy to inspect that location or the row to see your placements together. The caption describes what happens and how to respond. [Spore-Scarred](dist/EncounterCoordinator-0.5.2-spores.png) shows six illustrative patches until you supply your own positions.

The diagrams use an approximate scale. Unverified areas use symbols without a measured boundary. [Range notes and sources](docs/ABILITY-RANGES.md) list the measurement and positioning assumptions. On **Elder Minderel**, the green **Ala’ro** marker is the friendly bear to heal. Use **Adds** for hostile waves.

### Map controls

| Control | Effect |
| --- | --- |
| Copy map | Capture the current phase. See [Windows setup](#copy-a-map-to-discord) for pasting in Discord. |
| Tank, Healer, DPS | Place numbered role markers. Older melee and ranged markers migrate to DPS while retaining locations and links. |
| Move → double-click an icon | Edit the name directly under the icon, up to 20 characters. Enter or clicking away saves. Escape cancels and an empty name restores the default. A name changes the caption only. |
| Boss portrait | Place a named actor. Long captions shorten under the marker. Hover over its palette portrait for the full name. |
| Adds | Place a repeatable cluster for extra enemies. Mark separate spawns, pickups or kite paths. Where known, the tooltip lists the relevant enemies. |
| Raid markers | Drag the visible symbol straight onto the map. Click to open all eight, then drag any symbol from the tray. The bar remembers your choice. Drop on a unit to attach it. Reusing a symbol moves the same mark. This leaves in-game target marks unchanged. |
| Move → drag on empty ground | Draw a selection box, then drag a selected object to move the group. Escape or right-click cancels. Undo reverses a group move in one step. |
| Players & groups | Select a named member or group. On [crowded maps](dist/EncounterCoordinator-0.5.2-40-player.png), hover over a player icon to read a shortened name in full. **My spot** highlights your assigned marker or group. |
| Move, Arrow, Erase | Drag to move or draw. Begin on a marker to anchor an arrow. Right-click an item to erase it. Right-click first cancels an unfinished action. |
| Undo and Redo | Restore or repeat a local edit, including Clear and Reset. Changes are sent while live. |
| ••• → Clear map | Empty just the active phase. |
| ••• → Reset map | Restore that phase’s original boss placements. Appears only when the map differs. |
| ••• → Raid guide | Read the full guide or prepare a raid warning for manual copying. |

The [window border](dist/EncounterCoordinator-0.5.2-overview.png) has a gold edge between dark outlines. It surrounds the map, guide and standalone settings. It scales with the window and stays outside the drawing area.

Legacy custom slots remain accessible through `/ec generic` for existing saves. That command ends a live Hyjal session before loading another private plan.

### Automatic positions

Assigned tokens are part of the plan. Automatic player dots form a separate pre-pull layer. They require readable `UnitPosition` data in Hyjal Summit and a verified projection onto the current map. If either is missing, no dot is drawn. Combat, encounter start and hidden windows clear the layer. There is no manual positioning fallback. Coordinates are never saved or sent.

The 13 diagrams have no verified world origins, so actual positions stay hidden in this build. The browser’s **••• → Player positions** demonstration uses simulated coordinates and anchors. See [technical limits](FOREVER-ADDONS.md#position-limits).

### Communication

WoW routes dedicated addon messages through the active group. Nobody joins a public chat channel. The leader sends a complete plan and then changes, movement samples and heartbeats. Every client draws from its own local assets. When encounter or chat restrictions suspend delivery, members can review the last complete plan. Leave the presentation running to synchronize when restrictions end. The [transport notes](FOREVER-ADDONS.md) describe messages, identity checks and recovery.

Use `/ec` or `/ecoord` with any of these commands.

| Command | Result |
| --- | --- |
| `/ec`, `/ec map` | Toggle the window or open the boss map. |
| `/ec briefing` | Toggle the pinned briefing. |
| `/ec guide` | Open the full guide. |
| `/ec live`, `/ec stop` | Present the board without a new ready check or end sharing. |
| `/ec positions` | Toggle automatic dots if available. |
| `/ec settings` | Change the minimap icon, automatic opening, personal highlight or scale. |
| `/ec minimap show`, `hide`, `reset` | Show, hide or restore the minimap button. |
| `/ec reset` | Recenter and reset the scale without clearing plans. |
| `/ec status` | Report version, font, coordinate availability, raid progress when known, channel, restrictions and packet counts locally. |

## Browser preview

Choose **Both views** in the [preview](dist/EncounterCoordinator-0.5.2-preview.html). It starts with a simulated completed two-person ready check. Stop and restart using **Start live** to answer as the other player. Click the ready number on both clients to compare the two rosters. The person-and-pencil control beside the minimap icon promotes the simulated member to raid assistant. Draw on either map. Click the same control again to return to member access. The game sound plays only in WoW. The crossed swords simulate an encounter pause.

The preview runs two copies of the packaged Lua. Its data resets on reload. Named boss images load from [Hyjal](https://hyjal.cc/dungeons/hyjal-summit) and [Method](https://www.method.gg/wow-forever/raids/hyjal-summit) when a matching image and network access are available. Missing or offline images and exported PNGs use local identifiers. In game, the client renders creature display IDs and supplies the actual spell textures. The extra **Save PNG** control downloads the active map from the browser.

![Simulated leader and assistant](dist/EncounterCoordinator-0.5.2-two-views.png)

## First in-game test

The local tests cover Lua 5.1, simulated group messaging and the browser. Actual game rendering, audio, server delivery and coordinate access require a Forever client.

1. Form a raid on matching versions. Give one player assist and leave another as a member. Verify **Check versions** and one native prompt per recipient from **Start live**. Pin the roster on all three clients. Compare a decline, an unanswered check and a closed map.
2. Have the leader drag a tank while the assistant draws a linked arrow. Check a member’s view during and after the gestures. Demote the assistant and check that editing stops. Test right-click erase, Undo, Reset, Clear and recovery after a reload.
3. With Move selected, double-click a tank, enter a name and verify both clients agree. Switch phases, return and verify the name. Clear it to restore the number. Check the open-map count on each client. End the presentation and confirm that subsequent edits remain private.
4. Save the opening layout, copy it forward, rename the second phase and move a marker. Verify that each layout loads independently. Edit and restore a warning without posting to chat. Hover Wild Slash, Lunar Rage and Lunar Fire. Confirm that the preview clears when the mouse leaves.
5. Choose Diamond and drag it to a named player. Drag the remembered Diamond from the toolbar to a different player. Add two copies of an ability, select both and move them. Transfer leadership immediately after releasing the drag. Verify the new leader can revisit the other bosses and phases.
6. Have a member and an assistant react at the same time. Verify the leader sees the animations and has no send button. Pass the crown and check that the button switches sides. Verify the roster and layout remain unchanged.
7. Repeat inside Hyjal. Check `/ecoord status` before the pull. Confirm hidden dots when coordinates are unavailable, pause during the encounter and recovery afterward. Transfer leadership and verify editing changes hands.
8. Join an already-started Hyjal raid. Compare all three views with the instance lock, including Old Gloomlurker and Anara. Wipe, kill a boss, reopen the picker, reload the UI and zone out. Verify that a wipe adds nothing and the lines disappear outside the raid.
9. As leader, test Copy map on a marked layout with the helper watching. Verify the map in Discord’s paste preview, then cancel the post. Check that a normal WoW screenshot leaves the clipboard alone.

## Rebuild and test

Use Python 3 with Lua 5.1 or the Python package `lupa`, Node with `sharp` and Playwright, and the [Hyjal import dependencies](tools/hyjal/README.md). The game requires none of these developer tools.

```powershell
node tools/arenas/render.cjs --check
node tools/arenas/compare.cjs --check
node tools/hyjal/import.cjs --check
node tools/ranges/build.cjs --check
node tools/hyjal_art/build.cjs --check
node tools/hyjal_art/emotes.cjs --check
node tools/hyjal_art/portraits.cjs --check
node tools/icons/build.cjs
python tools/build.py
python tools/preview/build.py
# Optional Windows build with .NET Framework 4.8
python tools/clipboard/build.py
python tools/curseforge_check.py
node tests/preview.cjs
node tests/ability_hover.cjs
node tests/transfer_preview.cjs
node tests/markers_preview.cjs
node tests/preview_shell.cjs
node tests/picker_preview.cjs
node tests/map_copy.cjs
node tests/choices.cjs
node tests/navigation.cjs
```

The builder tests the extracted ZIP before replacing the release. The preview builder verifies its source against that ZIP and loads checksum-pinned [Fengari](https://github.com/fengari-lua/fengari-web) packages at build time. The development-only [navigation](dist/EncounterCoordinator-navigation.html) and [font](dist/EncounterCoordinator-fonts.html) comparisons preserve the earlier design trials.
