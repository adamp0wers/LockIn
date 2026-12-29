# Publishing Encounter Coordinator on CurseForge

Prepared 29 December 2026 for local build **0.5.2**. No project or file has been submitted. Only the Forever addon ZIP belongs in the addon file upload. Keep the optional Windows Map Clipboard executable, companion ZIP and browser simulations separate.

**The ZIP is for local testing.** Before a public upload, resolve the rights questions below, choose a license for this project and verify the build in WoW Forever. Passing the package checks establishes the file structure. Only an actual login and group test can confirm client behavior.

## Author dashboard

| Field | Proposed value |
| --- | --- |
| Name | **Encounter Coordinator**. Confirm availability in the author form. |
| Game and class | World of Warcraft → Addons |
| Categories | Boss Encounters, then Map & Minimap |
| Flavor and version | WoW Forever → 1.60.1. Check the current dropdown against the client tested. Interface 16001 belongs in the TOC. |
| Avatar | [Original 400 × 400 PNG](../dist/EncounterCoordinator-400.png) using the same arrow-and-star artwork as the launcher |
| Summary and description | [English listing draft](curseforge/LISTING.md). Use the separate fields. Update the credits to match the final bundle. |
| File and display name | [Local test archive](../dist/EncounterCoordinator-0.5.2-Forever.zip) · Encounter Coordinator 0.5.2 |
| Changelog | [File notes](curseforge/CHANGELOG.md) |
| Runtime dependencies | No separate addon required. Each participant needs their own compatible installation. |
| Project license | Pending the owner’s choice and third-party review. Keep notices for separately licensed material. |
| Release control | Select manual release if the publication date needs to stay under your control. |

[CurseForge’s Forever Dungeon Routes page](https://www.curseforge.com/wow/addons/forever-dungeon-routes) shows the current Forever flavor, version and categories. The [submission guide](https://support.curseforge.com/support/solutions/articles/9000199552) and [moderation policies](https://support.curseforge.com/support/solutions/articles/9000197279-moderation-policies) cover English metadata, project names, avatar requirements and changelogs.

## Review before upload

[CurseForge’s content policy](https://support.curseforge.com/support/solutions/articles/9000197279-moderation-policies) requires authorization under a license or direct permission for covered third-party content, along with credit. The [author terms](https://legal.overwolf.com/docs/curseforge/mod-authors-terms/) describe the rights the uploader must hold and the notices to include.

| Material in 0.5.2 | Finding and next step |
| --- | --- |
| 13 arena diagrams | The addon ships original diagrams rendered from [arena geometry](../tools/arenas/plans.cjs). Original reference images and the local comparison page stay outside the ZIP. |
| Encounter text and setups | The Trample handoff supplied the strategy text and layouts. The archive contains no separate redistribution license that I could find. Confirm the project can publish that material. If needed, write independent instructions from verified encounter mechanics. |
| Eight raid marks and role fallbacks | Check the redistribution basis for the bundled art. The [raid target symbols](https://warcraft.wiki.gg/wiki/Raid_target_icon) are game assets. Prefer the client’s own textures or original substitutes where available. |
| Arena scale and portrait data | The [creature references and scale data](https://github.com/Checkov23/ForeverDungeonRoutes/blob/27f74e296dd2c2c72550a8aa7b0b1d1288dc7a2a/ForeverDungeonRoutes/Data/Guides.lua) are credited. Review any adapted code or protected data against the [license at the referenced revision](https://github.com/Checkov23/ForeverDungeonRoutes/blob/27f74e296dd2c2c72550a8aa7b0b1d1288dc7a2a/LICENSE). Do not assign one blanket project license to every asset. |
| Logo, UI and local extras | The project logo is an original vector rendered to PNG. The [credits](../EncounterCoordinator/Media/Credits.txt) identify generated minimap illustrations. Game portraits, spell textures and Microsoft font files are excluded from the ZIP. Keep browser demos, test fixtures, the handoff and the font setup script outside the upload. |

Keep the addon free, its Lua readable, and in-game displays free of ads and requests for donations. See [Blizzard’s UI Add-On Development Policy](https://us.forums.blizzard.com/en/wow/t/ui-add-on-development-policy/24534/1) and [CurseForge’s code and file safety requirements](https://support.curseforge.com/support/solutions/articles/9000305672-code-and-file-safety-policy).

## Submit and verify

1. Run the [build and test commands](../README.md#rebuild-and-test) and `python tools/curseforge_check.py`. Inspect the final credits. Test the extracted ZIP in a clean Forever AddOns folder, then on a second client. Verify the minimap, portraits, map sync, ready check, encounter pause and recovery. Check saved 0.3.x and 0.4.0 characters, assistant edits, leadership transfer, repeated ability markers, all eight raid symbols, group moves, the audience reaction tray and a declined check on a member’s pinned roster. Verify all three picker styles, the current-instance strikethroughs on a late join, and a clean leader screenshot. Use 0.5.2 on all test clients.
2. Sign in to the [author dashboard](https://authors.curseforge.com/#/projects/create/choose-game) and start one project with the fields above. Review the [third-party distribution setting](https://support.curseforge.com/support/solutions/articles/9000207877-world-of-warcraft-addons-faq-and-troubleshooting) before choosing it. Do not add download links for outside files to the description.
3. Use actual in-game screenshots for the public gallery when available. The [two-client preview](../dist/EncounterCoordinator-0.5.2-two-views.png) is a local simulation. If using a simulated capture, clearly label it and verify permissions for everything shown. The project avatar is a separate upload.
4. In **Files**, upload only the final ZIP. Choose the tested Forever game version and enter the changelog. Select **Release** when the build is ready for normal app installs. An approved project needs a Release file, a game version, and Experimental switched off to appear in the app. Beta alone does not meet that requirement. [Submission steps](https://support.curseforge.com/support/solutions/articles/9000197241) and [WoW app requirements](https://support.curseforge.com/support/solutions/articles/9000196615-known-issues).
5. CurseForge reviews the project page and file separately. Respond to requested changes in the dashboard. If the file enters manual review, wait for its result without duplicating the submission. Publish when ready if manual release was chosen. [Project and file statuses](https://support.curseforge.com/support/solutions/articles/9000197905-project-statuses-101).
6. Install through the CurseForge app into the Forever profile. Check the installed path ends in `Interface\AddOns\EncounterCoordinator\EncounterCoordinator.toc`, confirm the displayed version and run the same two-client check. Share the resulting project page with the raid after verification.

## Future updates

Use the existing project’s Files tab. Increment the version in the TOC and Main.lua together. Rebuild, check the exact ZIP and attach a changelog. The [official Upload API](https://support.curseforge.com/support/solutions/articles/9000197321-curseforge-upload-api) also supports later file uploads with a project ID and an author token. A manual first submission needs no API token. Keep credentials out of the addon and shared project files.
