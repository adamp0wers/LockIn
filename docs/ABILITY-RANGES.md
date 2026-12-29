# Ability previews

Open a boss map, keep **Abilities** visible and hover a spell’s name, description or icon. Move away to clear the preview. Click the icon to see the reference URL. A hover is local and temporary. A viewer, an assistant and the leader can each inspect different spells without changing the shared board.

[Bandalar frontal](../dist/EncounterCoordinator-0.5.1-overview.png) · [Player spread](../dist/EncounterCoordinator-0.5.1-spread.png) · [Minderel and both Huntresses](../dist/EncounterCoordinator-0.5.1-minderel.png)

## Placement

With edit permission, drag the spell name, description or image to the map. Repeat for another location. Each copy has an independent position and optional caption. Hover one copy to inspect it, or the briefing row to highlight the planned locations together. Right-click an individual copy to erase it. Select several with **Move** by dragging across empty ground. A group move keeps their spacing and attachments.

[Spore-Scarred](../dist/EncounterCoordinator-0.5.1-spores.png) initially shows six small green patches. These illustrate lingering hazards and the need for an open route. The example count and patch dimensions are not verified game measurements. Placing your own copies replaces those examples. Their locations persist with the phase. Compare [two selected landing sites](../dist/EncounterCoordinator-0.5.1-placements.png).

## Reading the overlay

- **Coral** marks an area to avoid or a player who needs room. **Gold** indicates an interaction, target or coverage area that needs attention. Follow the text when a tank, healer or assigned player has a different job.
- Patches are irregular ground symbols. Chain effects connect example targets. A pulsing outline is a cue for repeated damage, and a cross or X indicates a dispel or interrupt. The caption gives the effect size in yards when a measurement is supported. Circles show radii. Cone labels give reach and full angle. A path shows a measured width. An effect covering the raid tints the whole map.
- **Example** identifies a possible target, facing or landing point. Frontals face the T1 marker, another tank if T1 is absent, or north if there is no direction to follow. Move T1 to change the example facing. A free Star marks an example player, impact or direction for Boulder Toss. A Star attached to a marker stays an assignment.
- Without a free Star, player and ground examples use an available player, DPS or healer marker or a labeled sample point. Add examples use a placed Adds token when available. Marked targets are illustrative. Aqua arrows indicate a suggested response. Cast-colored arrows show incoming or forced movement. The caption distinguishes the effect from the tactical response.
- A named caster must be on the map for a boss-centered area. Place its portrait from the toolbar if prompted. On Minderel, Lunar Rage marks the two possible Huntress locations. Move away from the one actually casting. Crystallize highlights friendly Ala’ro.
- **Target only** uses brackets. **Range unverified** gives a location cue without drawing a guessed boundary. Terrain, facing, targets and timing in these diagrams are approximate. The overlay cannot detect safe ground during the live encounter.

## Coverage in 0.5.1

Each of the 100 entries across 13 encounters has a diagram, an impact description and an action. There are 48 entries with a sourced radius or width, including seven effects treated as raid-wide. The remaining entries include 35 target cues, four additional raid-wide effects and 13 spatial mechanics with an unverified dimension.

| Presentation | Entries |
| --- | ---: |
| Measured circles and player separation | 36 |
| Measured cones | 4 |
| Measured path width | 1 |
| Raid-wide | 11 |
| Target or individual actor | 35 |
| Spatial effect with unverified size | 13 |

For Anara’s Lunar Fire and Umbral Fire, the solid 20-yard boundary covers the pulses. The dashed 10-yard boundary marks the burst after the [December hotfix](https://us.forums.blizzard.com/en/wow/t/wow-forever-hotfixes-december-18-2026/2403040/1). For Rotting Breath, the outer 15-yard cone covers damage and the inner 10-yard arc marks reduced healing. The [encounter research](ranges/01-04.md) records the disagreement between client data and tooltip text.

## Per-ability evidence

| Encounters | Measurements and sources |
| --- | --- |
| 01–04 | [Bandalar, Ancient of Decay, Time-Lost Battalion and Sylvestris Dusksong](ranges/01-04.md) |
| 05–08 | [Old Gloomlurker, Gharalis, Kathris and Anara Chillwind](ranges/05-08.md) |
| 09–11 | [Elder Minderel, Tracker Stillwind and Council of Thorns](ranges/09-11.md) |
| 12–13 | [Nythus and The Wild King](ranges/12-13.md) |

Measurements use effect radii and target restrictions where available. A spell’s cast range, a guide’s recommended spacing or the distance from the boss to a spawn cannot establish the radius of a hazard. [ArenaPosition.lua](../EncounterCoordinator/ArenaPosition.lua) converts yards independently on each axis using the room’s scale and crop. This conversion needs no player coordinates. Actual world positions remain hidden on uncalibrated maps.

## Maintenance

The source rows are in [tools/ranges](../tools/ranges). Each row has a source link plus an impact, diagram pattern, tactical cue and exact name from the encounter’s spell index. Update the relevant evidence note when a hotfix changes a number. Generate the shipped data with `node tools/ranges/build.cjs` and verify it with `node tools/ranges/build.cjs --check`. [Lua tests](../tests/ability_hover.lua) check coverage and geometry. [Placement tests](../tests/effect_patterns.lua) check repeated spell copies, clipping and pool reuse. [Browser tests](../tests/ability_hover.cjs) exercise the two-client preview.
