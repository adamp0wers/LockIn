# Hyjal reference files

The importer reads a private `tools/hyjal/source/` mirror. The following files are referenced in the range notes. The addon package can be built directly from [LockIn](../../LockIn) without that mirror.

### spellIndex

`source/spellIndex.json` supplies the spell names and references used by the [ability data](../../LockIn/AbilityData.lua).

### encounters

`source/encounters.json` contains the original encounter notes used in the [map briefing](../../LockIn/Hyjal.lua).

### roomPlans

`source/roomPlans.json` contains the starting assignments. The addon ships the [generated layouts](../../LockIn/Hyjal.lua) and its own arena diagrams. Reference illustrations stay in the private mirror.
