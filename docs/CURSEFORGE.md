# Lock In! on CurseForge

Use the existing [project 1917139](https://authors.curseforge.com/#/projects/1917139/files) for updates. The project URL is [wow/addons/lock-in](https://www.curseforge.com/wow/addons/lock-in). Public access depends on moderation and publication.

## Project settings

| Field | Value |
| --- | --- |
| Name | Lock In! |
| Game | World of Warcraft → Addons → WoW Forever 1.60.1 (interface 16001) |
| Categories | Boss Encounters, Map & Minimap |
| Avatar | [Official icon, 400 × 400 PNG](../dist/LockIn-400.png) |
| Summary and description | [English listing](curseforge/LISTING.md) |
| Source | [adamp0wers/LockIn](https://github.com/adamp0wers/LockIn) |
| Project license | All Rights Reserved. Keep notices for separately licensed material. |
| Third-party distribution | Disabled |
| Runtime dependencies | No separate addon required. Each participant needs a compatible installation. |

## Release files

[Lock In! 1.0.2](https://www.curseforge.com/wow/addons/lock-in/files/10762395) is a public **Release** for WoW Forever 1.60.1. The downloaded `LockIn-1.0.2-Forever.zip` matches the tested build from [source commit 97f65ca](https://github.com/adamp0wers/LockIn/commit/97f65ca666deaf7616e73f939472199ccc704c90). [File notes](curseforge/CHANGELOG.md) · [Author record](https://authors.curseforge.com/#/projects/1917139/files/10762395)

SHA-256 `298133cd058ef76e7687a115639a959e69aca01bc4da1d787746f3d3dcb68d08`

[Lock In! 1.0.1](https://www.curseforge.com/wow/addons/lock-in/files/10757265) is a public **Release** for WoW Forever 1.60.1. The downloaded `LockIn-1.0.1-Forever.zip` matches the tested build from [source commit 266cda6](https://github.com/adamp0wers/LockIn/commit/266cda68e4fd9a751c47033dcf7628185ae9c7bf). [File notes](curseforge/CHANGELOG.md#101) · [Author record](https://authors.curseforge.com/#/projects/1917139/files/10757265)

SHA-256 `dfb69324b7da303636e3e3e4775cbdb44fb50fb13f8709ff602d62dce9ae01ad`

[Lock In! 1.0.0](https://www.curseforge.com/wow/addons/lock-in/files/10748177) is a public **Release** for WoW Forever 1.60.1. The downloaded `LockIn-1.0.0-Forever.zip` matches the tested build from [source commit 03c1582](https://github.com/adamp0wers/LockIn/commit/03c1582200e5df957b91baa4212aa13e4bcd7d69). [File notes](curseforge/CHANGELOG.md) · [Author record](https://authors.curseforge.com/#/projects/1917139/files/10748177)

SHA-256 `95b2cb1a02d404472ca8e09bb25530fcb4b6ac79982252b040e24a4b77623ab9`

## Earlier Alpha files

- [Lock In! 0.5.3](https://authors.curseforge.com/#/projects/1917139/files/10719011) uses `LockIn-0.5.3-Forever.zip`. Submitted on 29 December 2026 as **Alpha** with **manual publication after approval**. Leave it on hold until the owner chooses to publish. [File notes](curseforge/CHANGELOG.md)
- [Lock In! 0.5.2 (legacy package)](https://authors.curseforge.com/#/projects/1917139/files/10717288) retains its original `EncounterCoordinator-0.5.2-Forever.zip` and addon folder. See the [upgrade instructions](../README.md#upgrading-from-encounter-coordinator).

The author dashboard shows current moderation status. The project and its files are reviewed separately. Avoid duplicate uploads during review. See [project and file statuses](https://support.curseforge.com/support/solutions/articles/9000197905-project-statuses-101).

## Review before publication

[CurseForge’s content policy](https://support.curseforge.com/support/solutions/articles/9000197279-moderation-policies) requires authorization under a license or direct permission for covered third-party content, along with credit. The [author terms](https://legal.overwolf.com/docs/curseforge/mod-authors-terms/) describe the rights the uploader must hold and the notices to include.

| Material in 1.0.0 | Finding and next step |
| --- | --- |
| 13 arena diagrams | The addon ships original diagrams rendered from [arena geometry](../tools/arenas/plans.cjs). Original reference images and the local comparison page stay outside the ZIP. |
| Encounter text and setups | The Trample handoff supplied the strategy text and layouts. Confirm redistribution permission before publication. If needed, write independent instructions from verified encounter mechanics. |
| Eight raid marks and role fallbacks | Check the redistribution basis for the bundled art. The [raid target symbols](https://warcraft.wiki.gg/wiki/Raid_target_icon) are game assets. Prefer the client’s own textures or original substitutes where available. |
| Arena scale and portrait data | The [creature references and scale data](https://github.com/Checkov23/ForeverDungeonRoutes/blob/27f74e296dd2c2c72550a8aa7b0b1d1288dc7a2a/ForeverDungeonRoutes/Data/Guides.lua) are credited. Review any adapted code or protected data against the [license at the referenced revision](https://github.com/Checkov23/ForeverDungeonRoutes/blob/27f74e296dd2c2c72550a8aa7b0b1d1288dc7a2a/LICENSE). Do not assign one blanket project license to every asset. |
| Logo, UI and local extras | The project logo and launcher use the same [vector artwork](../tools/icons/LockIn.svg). The [credits](../LockIn/Media/Credits.txt) include encounter and loot references. Game portraits, item art, spell textures and Microsoft font files are excluded from the ZIP. Keep browser demos, test fixtures, the handoff and the font setup script outside the upload. |

Keep the addon free, its Lua readable, and in-game displays free of ads and requests for donations. See [Blizzard’s UI Add-On Development Policy](https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534/1) and [CurseForge’s code and file safety requirements](https://support.curseforge.com/support/solutions/articles/9000305672-code-and-file-safety-policy).

## Checks for a future release

Before building a ZIP, set the intended version and [review the loot](../README.md#review-loot-before-packaging) with `python tools/loot_update.py review`. Show the owner the changes and the review ID, even if nothing changed. Wait for approval of that report and permission to package. Confirm `python tools/loot_update.py status` passes. A loot decision never authorizes a GitHub push or CurseForge upload.

1. Use the [build and test commands](../README.md#rebuild-and-test). Verify the version in the TOC and Main.lua, the changelog, the credits and the exact ZIP. Only the Forever addon ZIP belongs in the file upload. Keep the font setup script, browser simulations and reference files separate.
2. Follow the [in-game test plan](../README.md#first-in-game-test) on matching Forever clients. Check clean installs and upgrades, saved plans, the official launcher, live reminders, map snipping, loot search, item tooltips, ready checks, encounter recovery and leadership transfer. Verify `Interface\AddOns\LockIn\LockIn.toc` and `/lockin status`. Use actual in-game screenshots for the public gallery.
3. Publish the approved source and documentation to GitHub through the GitHub MCP connector. Check the remote commit against the tested source. Keep packaged ZIPs on CurseForge only.
4. Use the [CurseForge Upload API](https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-upload-api) for project `1917139`. Submit the verified ZIP once with the tested game version, matching changelog and approved publication settings. For a public release, set `releaseType` to `release` and `isMarkedForManualRelease` to `false`. Keep credentials out of the addon and repository.
5. Record the returned file ID. When the release is public, compare the downloaded ZIP’s SHA-256 with the tested build, update the README download link and verify installation in a Forever profile. See [WoW app requirements](https://support.curseforge.com/support/solutions/articles/9000196615-known-issues).
