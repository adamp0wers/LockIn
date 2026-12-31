# Lock In! for WoW Forever

Research dated 28 December 2026 · Target client 1.60.1 · Interface 16001

**A raid or party leader can share a two-dimensional plan with members who have the addon.** Each client draws the icons and arrows locally. Send the plan before the pull, keep the last complete copy available during the fight and let the leader revise it between attempts. No separate server or account is needed for this design.

## What the evidence supports

| Capability | Evidence and design consequence |
| --- | --- |
| Edit a board | Forever has [draggable frames, textures and lines][frames] and [line endpoints and thickness][lines]. Give each token an icon and label. The canvas draws a line and a directional arrowhead. |
| Share the plan | [Forever's chat API][chat] supports registering an addon prefix, sending a payload and receiving `CHAT_MSG_ADDON` with the sender and channel. Use `PARTY` or `RAID` for premade groups. Check the actual group category before using `INSTANCE_CHAT` for a matchmade group. |
| Restrict editing | Resolve the event sender against the current roster and check [`UnitIsGroupLeader`][unit] or the current raid assistant rank from `UnitIsGroupAssistant`. A shared prefix alone grants no authority. [Forever uses surnames][names], so a first name alone is insufficient. Reject ambiguous identities and recheck when leadership changes. |
| Reference a plan during a fight | A local copy can be displayed without further messages. [Chat restrictions][locks] can block communication during an encounter. A player's combat flag alone does not tell us if a send will work. |
| Show actual player locations | [`UnitPosition` is restricted in instances][position]. The planner uses assigned tokens. Automatic dots require readable coordinates and a verified world origin. This build has no calibrated arenas. |

### Comparable Forever releases

I inspected the manifests and relevant Lua files in two published packages, without installing or running them.

- [BennyBoard 0.32.0][bennyfile] lists interface 16001. `RaidWhiteboardGroup.lua` handles group channels and leadership. `RaidWhiteboardSync.lua` registers a prefix and uses addon messages. Its [project page][benny] describes arrows, saved phases and personal assignments.
- [Whiteboard Forever 1.8.1][whitefile] lists the same interface. `Comm.lua` selects a group channel, queues messages, handles throttling and checks the sender. The [project page][white] describes movable role and raid markers.

[Strategy Board][strategy] is the closest quick comparison for a new group. Its author describes dragging icons, drawing arrows and following the presenter. Use `/cboard` and **Share → Start live sharing** with matching versions. [Joardee Raid Assignments][joardee] illustrates the alternative of sending a prepared plan tailored to individuals. These are authors' descriptions. No in-game test was performed.

## Lock In! 1.0.2

The [install guide](README.md) covers the Forever package and [offline preview](README.md#browser-preview). The [CurseForge checklist](docs/CURSEFORGE.md) covers the listing, packaging and review of third-party materials. The leader starts live mode once. Raid assistants may edit the same plan concurrently. Viewers receive every phase of the selected plan, followed by unfinished movements and committed changes. They can review received phases locally during a pause.

The user-supplied Hyjal Summit handoff provides the reference layouts and tactics. The 13 background diagrams are [drawn from simple geometry](tools/arenas/plans.cjs). [Media credits](LockIn/Media/Credits.txt) are included in the ZIP. The addon loads local textures and starting positions. It does not open a website or require an external service. A complete plan identifies the encounter, tank setup, active phase and edits. This lets each client reuse its own copy of the art. The client supplies enemy portraits, spell artwork and role atlases. Legacy custom boards are available only through an explicit command or an older save.

### Boss picker and raid progress

Old Gloomlurker and Council of Thorns use the last layout selected for each encounter on that character. The existing save keys and message fields still distinguish the two legacy layouts so a character can upgrade without overwriting either draft. In a live session an assistant can pick a boss, and the leader resolves the saved layout. A member returning from private inspection follows the layout being presented.

[EncounterCatalog.lua](LockIn/EncounterCatalog.lua) registers a raid with its own map ID, ordered items and navigation callback. The search index includes official titles, actors, forms, wings, locations and named abilities. A query only filters the local list. [Picker.lua](LockIn/Picker.lua) reuses thirteen rows in Gallery, List and Spotlight. Searches remain intact while switching views and clear on reopen. The saved preference belongs to the character. Gallery is the default. The picker supports additional raids and paged results. Only Hyjal ships here. Sharing another raid would also need its arenas, plan storage and a versioned message format that distinguishes raids.

[Hyjal encounter IDs](https://forever.wowcoach.gg/dungeons/hyjal-summit/) were checked against the [Forever 1.60.1.71619 client records](https://wago.tools/db2/DungeonEncounter/csv?build=1.60.1.71619). Hyjal Summit is [map 2981](https://wago.tools/db2/Map/csv?build=1.60.1.71619). The first two guide entries correspond to 3337 and 3344. The second client record, 3338, is Old Gloomlurker at position 5. Anara and Minderel are recorded as Priestess of the Eclipse and The Restoration of Ala’ro. Defeat is per encounter, including fights with multiple actors.

[RaidProgress.lua](LockIn/RaidProgress.lua) keeps a local visit in memory. Nothing about defeated bosses is sent, inferred from guide order or stored in saved plans.

1. [GetInstanceInfo](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/InstanceDocumentation.lua) gives the instance type, current difficulty and map. The addon limits checks to matching raids and clears the visit on loading screens, instance exit or difficulty change.
2. Prefer the [current instance lock dialog](https://warcraft.wiki.gg/wiki/API%3AGetInstanceLockTimeRemainingEncounter) when the client exposes recognizable names. Read its third return, the killed flag. Ignore eligibility and old extensions. Keep that snapshot through the dialog closing. Match normalized encounter titles to the catalog. The order of the lock rows can differ from the guide. Unknown localized names can limit this source.
3. Otherwise, follow [Blizzard’s journal lookup](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_EncounterJournal/Mainline/Blizzard_EncounterJournal.lua) and call [C_RaidLocks.IsEncounterComplete](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/RaidLocksDocumentation.lua) with map, **dungeon encounter ID** and active difficulty. Fill only missing results from a nonexpired, locked [saved instance](https://warcraft.wiki.gg/wiki/API%3AGetSavedInstanceInfo) on that exact map and difficulty. RequestRaidInfo is limited to one request per thirty seconds outside combat. UPDATE_INSTANCE_INFO never starts a request. The map identifies the raid type. It does not expose a unique copy ID. A character's lock can differ from a new group before the offer arrives.
4. [BOSS_KILL and successful ENCOUNTER_END](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/EncounterInfoDocumentation.lua) update the specific ID immediately. A pull clears a stale result for that fight. A wipe adds nothing. Duplicate confirmations count once. Totals are shown only when every encounter is known. The count remains independent of picker filtering.

The `#picker=gallery&cleared=1,3,5,8,12` preview URL fragment injects a simulated visit into both browser clients. Clear the hash to leave that instance. The eight native [progress tests](tests/raid_progress.lua) use simulated APIs. The [browser suite](tests/picker_preview.cjs) reads actual rendered lines over the names. Verify a fresh run and a late join in the live Forever client before publication.

### Briefing and encounter loot

[Briefing.lua](LockIn/Briefing.lua) holds the encounter reference alongside the current map. The legacy guide command expands that same panel. [Loot.lua](LockIn/Loot.lua) filters a local [snapshot](LockIn/LootData.lua) by encounter, item, slot, class and level. See [loot sources and sample sizes](docs/hyjal/LOOT.md). The search, scope and current page stay in memory and never enter the plan or its messages.

On hover the client renders its own [item hyperlink](https://warcraft.wiki.gg/wiki/API_GameTooltip_SetHyperlink). An uncached item can use the [client item API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ItemDocumentation.lua) to request data. A result must match the still-visible row, item ID and tooltip owner. The preview has a text fallback and no client item cache.

The game's chat-link modifier defaults to Shift. A left-click with that modifier passes the full localized item link to [WoW Forever's chat function](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua#L569-L580). The player decides whether to send the draft. An uncached link can wait up to two seconds while the row stays under the pointer and keyboard focus stays on the same control. Changing pages or closing the panel cancels the request.

Each **Draft /rw** action uses the one-line, 255-byte validation in [Warnings.lua](LockIn/Warnings.lua). It checks for unfinished text before asking [the game to open chat](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua#L416-L473). WoW handles the player's decision to send or cancel. The offline preview shows a selected command instead.

### Map copy

[MapCopy.lua](LockIn/MapCopy.lua) draws a frozen copy of the committed page on a 720 × 440 logical-unit canvas. The title and phase are inside a gold edge. Win+Shift+S instructions, Done and Escape are below it. The leader or solo author makes a rectangular selection using Windows. The addon does not invoke the screenshot API, monitor files or access the clipboard.

Closing the preview leaves the leader’s live window open. Combat, a page change, losing permission and a display change dismiss the overlay. Unfinished edits, the briefing, roster, temporary selections, pings and reactions are excluded from the card.

The browser uses an independent drawing of the committed page, then offers the PNG to its clipboard API in the original click. A denied write opens the same image for manual copying.

### Message size and delivery

All clients share a 720 × 400 logical board regardless of UI scale. Larger plans use 200-byte parts or compact edits relative to a known revision. A receiver assembles the parts before replacing the previous plan.

| Message | Purpose |
| --- | --- |
| `S` or `D` | Complete plan part or edit relative to a known revision. An edit can include alternate starting revisions so a viewer can skip a lost update. Both messages can carry a pending movement when space allows. |
| `V` | Unfinished move, selection drag, new marker, arrow, endpoint edit or cancellation. Receivers discard old samples and smooth movement locally. |
| `H` or `Q` | Heartbeat or recovery request. A recipient can request missing parts or a correction from its current revision. One broadcast can answer multiple requests. |
| `R` or `X` | A receipt and periodic presence update, or a leader end notice. Small plans fit in the end notice to guard against a lost final change. |
| `J` | A temporary assistant stroke tied to the exact shared revision. Each recipient validates the author’s raid rank. |
| `E` and `K` | An assistant’s proposed change and the leader’s acknowledgement. Larger proposals arrive in bounded parts. Acknowledgements can cover several editors. |
| `Re` | A member or assistant reaction for a specific session, boss setup, phase and timestamp. One broadcast goes to the group with no acknowledgement. The leader receives only. |
| `Pg` | Leader-only pings with a session ID, server timestamp, encounter setup, phase ID and sequence number. A single point can use the original coordinates. A batch carries up to 36 positions and their individual ages. |
| `Rh`, `Qh`, `Rm` | Former leader’s inventory of shared boards, current leader’s request for a missing board or acknowledgement, and bounded repair parts. |
| `Rr` | The leader’s compact ready-check responses and map states indexed by the current group roster. A cancellation clears the previous check. |
| `Qv` or `Rv` | Manual pre-session version query and staggered replies. Versions travel with presence updates while live. |
| `Qb1`, `Mb1`, `Bb1` | Raid-only discovery or repair request, the leader’s inventory, and parts of saved boss layouts. |

Custom names use reserved, unreferenced entries in the plan’s name dictionary. The phase and marker ID tie a caption to its token. A name leaves the token type, role number, actor and any player assignment intact. The current protocol also carries up to eight named phases. Stable IDs keep saved layouts attached to their phases across renames. A plan is limited to 12,000 encoded bytes across all phases. On load the older opening page and edited pages are retained. Exact matches to unused guide placements are discarded.

Version 1.0.2 keeps the `EncounterCoord5` prefix. Both the raid leader and the member need 1.0.2 to share saved layouts before a briefing. Version 1.0.1 supports live marker sizes, danger paint and rapid pings. Clients running 0.5.x or 1.0.0 can join but may discard the new details on save. Clients on 0.4.x or earlier cannot participate in these sessions. The sender reserves space for the prefix and caps the payload at 239 bytes. It sends short bursts and reduces the sample rate as it approaches the [message allowance][send]. Releasing the mouse prioritizes the completed position. A successful [send result][results] only confirms that the client accepted the message. **Joined** counts clients that replied at least once in this session.

The addon matches `CHAT_MSG_ADDON` senders against complete first names and surnames, consistent with [Forever field reports][fullnames]. It checks `C_ChatInfo.InChatMessagingLockdown()`, pauses during an active encounter and respects the send result. `AreOutgoingAddonChatMessagesRestricted()` is included in diagnostics. [A Forever addon author observed delivery even when that flag was true][flag]. The implementation handles late joins, temporarily unavailable identities and interrupted transfers.

### Saved encounter maps

[LeaderMaps.lua](LockIn/LeaderMaps.lua) ties the received library to the current raid and leader. It accepts inventory and data only from the verified leader. Each inventory has one checksum per encounter. Unchanged maps remain in memory, and a complete validated replacement becomes visible in one step. Missing parts are requested after a staggered delay. The sender reserves capacity for live updates and shares the existing chat limiter. A member can also refresh from the map source button. These packets never enter presentation, attendance or ready-check state.

[RaidSetup.lua](LockIn/RaidSetup.lua) builds those public maps only from the selected variant’s saved phases. The separate `LOCKIN1-` clipboard code includes both variants, working drafts, saved phase titles and raid warning overrides. The reader checks bounds, checksum, encounter order, phase IDs and individual layouts before the player confirms an import. The checksum detects copying mistakes. It does not establish authorship. Treat codes as readable text containing player names and assignments.

### Leadership changes

[Handoff.lua](LockIn/Handoff.lua) remembers one complete body per presented encounter and tank setup. A verified promotion in the same group creates a fresh session from these copies. Other members retain a read-only picture while the new leader sends its first complete snapshot. Old movement samples and ready-check replies do not carry over. A transient loss of rank information freezes edits while the roster resolves.

A late joiner or someone missing a final update can request the affected layouts from the former leader. The inventory contains numeric encounter keys and short change checksums. Sender authorization comes from rechecking names, membership, prior authority, session and current rank. Only validated complete snapshots reach the map. Released changes merge against the last received board when edits are independent. A direct conflict keeps the new leader’s edit. Unfinished pointer motions do not become placements. If the former leader has left, only the copies received before departure are available.

The transferred maps live in a separate character workspace. The addon never sends the entire SavedVariables file. Personal drafts, manual checkpoints, raid warnings, notes and local settings are outside the transfer. Ability markers use the original encounter row number. The game supplies its texture and the overlay renderer uses local effect data. A selection gesture transmits token and arrow membership plus one displacement.

[Reactions.lua](LockIn/Reactions.lua) checks the actual sender, the live session, boss setup and stable phase ID. A one-second sender limit, sequence checks and a short expiry keep reactions independent of readiness and layout traffic. [Emotes.lua](LockIn/Emotes.lua) reuses up to 40 noninteractive animated textures. Closed windows, private inspection, suspended sharing and ended sessions hide the layer.

Pings appear immediately for the leader. The sender batches rapid clicks after plan updates and repairs, reserving capacity for the session heartbeat. Unsent clicks expire after 1.5 seconds. The receiver uses the age of each point to fade the rings independently over three seconds. Up to 64 rings are reused. Pings stay outside the saved map, undo history and export canvas.

### Concurrent editors

[Collab.lua](LockIn/Collab.lua) accepts suggestions only from current raid assistants. A leader is the authority for the shared history and the sole sender of published revisions. A co-editor starts from the received plan, keeping their own draft separate. A request to change bosses identifies the encounter. The leader ignores the sender’s legacy setup preference when loading the saved plan. It never sends a private encounter to the raid.

[Merge.lua](LockIn/Merge.lua) compares the proposed edit and the current plan with the original shared revision. Independent marker, arrow, label and phase edits can survive simultaneous gestures. An overlap that cannot be resolved safely leaves the shared version in place and tells the editor to check the board. Changes queued during local gestures are validated again before commit. Assistant proposals have sequence numbers, acknowledgements, bounded retries and a size limit. Older proposals cannot override later revisions after losing rank or leaving the session.

[Plans.lua](LockIn/Plans.lua) keeps an autosaved working plan, Undo history and explicit layout checkpoints separate. A checkpoint belongs to one character, encounter, tank setup and phase ID. An old baseline uses the opening phase key. The warning override belongs to the character and encounter. Editing a warning or saving a checkpoint sends no chat.

### Readiness and versions

[Presence.lua](LockIn/Presence.lua) sends a version, encounter, tank setup, phase and display state. Examples include a visible board, closed frame or different phase. The roster supplies the sender's identity. Reports expire after 65 seconds without an update. A changed phase requires a new confirmation. Moving a marker does not. A private check runs for up to eight seconds, with a 15-second cooldown and a two-minute result lifetime. The newest semantic version reported by the group is the comparison point. No web release service is queried.

On a leader's **Start live** button click, [Ready.lua](LockIn/Ready.lua) requests [the native ready check](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_CompactRaidFrames/Mainline/Blizzard_CompactRaidFrameManager.lua) after verifying authority, a clear combat and encounter state, an idle check and a 15-second local cooldown. The request runs synchronously from the click. Incoming network messages cannot request a check. The addon never answers one on behalf of a player.

[Blizzard's ready-check frame](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_FrameXML/Mainline/ReadyCheck.lua#L20-L67) plays the recipient cue. The addon plays the same [ready-check sound kit](https://github.com/Gethe/wow-ui-source/blob/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_SharedXML/Mainline/SoundKitConstants.lua#L85) on the initiating client after the game confirms the check. Native events and the first board packet can arrive in either order. Members associate a check with the same leader within five seconds of the opening board. An independent check by that same leader in this short interval can look identical. The leader relays a compact snapshot of answers and map status. This gives everyone the same pinnable roster even when only the initiating client receives native replies. Each packet carries a session ID, revision, sequence, timestamp, roster signature and expiry. It contains one answer and one map code per roster entry, with no names in the snapshot. Clients reject stale or mismatched reports. Updates are batched, so a fresh answer can arrive before the matching viewing update. The count combines affirmative replies with the current map and phase. Results expire 60 seconds after completion. No answer is inferred from a version or presence report.

### Spell previews

[AbilityHover.lua](LockIn/AbilityHover.lua) draws local, temporary cues on the board. It converts yards using the visible arena crop and a separate scale for each axis. No live world origin is needed for a distance between two planned markers. [The per-ability research](docs/ABILITY-RANGES.md) separates known effect sizes from example targets, raid-wide effects and unverified dimensions. The source data compiles with `node tools/ranges/build.cjs`. Use `--check` to verify the generated Lua.

### Position limits

Automatic pre-pull positions require a readable world position and a verified projection onto the selected arena. The current diagrams have no calibrated world origins. The game hides the layer. No live coordinates are saved or sent.

The [Forever unit API](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua#L2714-L2730) and [Forever Dungeon Routes' position code](https://github.com/Checkov23/ForeverDungeonRoutes/blob/27f74e296dd2c2c72550a8aa7b0b1d1288dc7a2a/ForeverDungeonRoutes/Position.lua#L1-L24) explain why a pre-pull instance reading can be unavailable. Only the preview and automated fixtures inject synthetic anchors. A native minimap dot does not establish that the addon can read that location.

### Window, minimap and deployment

- The reference is [Forever build 71619][build] and the [1.60.1 interface number][interface]. Blizzard lists [1.60.2 as a test realm][ptr] at the research date. Check the fourth return value of `/dump GetBuildInfo()` on the target client when updating the manifest.
- The [table of contents file][toc] declares the Lua modules in load order. [SavedVariables][saved] are per character, read at `PLAYER_LOGIN`. The client discovers [Bindings.xml][bindings] separately. No key is assigned by default.
- The launcher and AddOns list use one icon. Button visibility and position are per character. Two non-interactive rings pulse when a leader’s complete map is available but closed, or the viewer missed a paired ready check. Opening the map never submits an answer. The manifest also supplies [AddOn Compartment callbacks][compartment]. [Settings][settings] uses a canvas category with a standalone panel available as a fallback.
- Each member extracts the same `LockIn` folder under the active [Forever installation][install], restarts WoW and enables the addon at character selection. For edits to already loaded Lua files, use `/reload`. See [Blizzard’s addon policy][policy] on free, readable code and limiting chat traffic.

The extracted ZIP has a single directory, `LockIn`. It contains the manifest, `Bindings.xml`, the runtime Lua modules, 13 arena diagrams, target marks, UI textures, and credits. No font, preview scripts, generated spell substitutes or external executables are included.

The offline tests cover two to forty simulated clients. Actual delivery, latency, native rendering and encounter restrictions still need an in-game test. See [First in-game test](README.md#first-in-game-test).

[settings]: https://raw.githubusercontent.com/Gethe/wow-ui-source/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_Settings_Shared/Blizzard_ImplementationReadme.lua
[compartment]: https://raw.githubusercontent.com/Gethe/wow-ui-source/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_Minimap/Mainline/AddonCompartment.lua
[bindings]: https://warcraft.wiki.gg/wiki/Creating_key_bindings

[fullnames]: https://www.curseforge.com/wow/addons/friend-compass/files/10293194
[flag]: https://github.com/luisjedev/wow-forever-addons/blob/main/docs/BLIZZARD_API.md

[frames]: https://raw.githubusercontent.com/Gethe/wow-ui-source/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleFrameAPIDocumentation.lua
[lines]: https://raw.githubusercontent.com/Gethe/wow-ui-source/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleLineAPIDocumentation.lua
[chat]: https://raw.githubusercontent.com/Gethe/wow-ui-source/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua
[unit]: https://raw.githubusercontent.com/Gethe/wow-ui-source/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua
[names]: https://warcraft.wiki.gg/wiki/API_GetUnitName
[locks]: https://raw.githubusercontent.com/Gethe/wow-ui-source/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/SecretPredicatesDocumentation.lua
[position]: https://warcraft.wiki.gg/wiki/API_UnitPosition
[bennyfile]: https://www.curseforge.com/wow/addons/bennyboard/files/9187020
[benny]: https://www.curseforge.com/wow/addons/bennyboard
[whitefile]: https://www.curseforge.com/wow/addons/whiteboard-forever/files/10009684
[white]: https://www.curseforge.com/wow/addons/whiteboard-forever
[strategy]: https://www.curseforge.com/wow/addons/strategy-board
[joardee]: https://www.curseforge.com/wow/addons/joardee-raid-assignments
[send]: https://warcraft.wiki.gg/wiki/API_C_ChatInfo.SendAddonMessage
[results]: https://raw.githubusercontent.com/Gethe/wow-ui-source/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatConstantsDocumentation.lua
[build]: https://github.com/Gethe/wow-ui-source/commit/2b3f09328bec9bc7ccc08aa3a15090d0307d86ac
[interface]: https://raw.githubusercontent.com/Ketho/BlizzardInterfaceResources/forever/README.md
[ptr]: https://us.forums.blizzard.com/en/wow/t/ptr-patch-1602-development-notes/2453136
[toc]: https://warcraft.wiki.gg/wiki/The_TOC_Format
[saved]: https://warcraft.wiki.gg/wiki/Saved_Variables
[install]: https://foreverbase.org/en/addons/install/
[policy]: https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534/1
