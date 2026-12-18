# Imported animation clips

The selected character clips are embedded in their GLB files so each rig and its matching animations travel together:

- `kain_sekht.glb`, `human_male_npc.glb`: idle, run, jump, combat idle, and dual-wield cast.
- `human_female_npc.glb`, `human_female_robe.glb`: idle, run, jump, combat idle, and dual-wield cast.

The preview scene sets each imported `AnimationPlayer` to its matching idle clip when the asset provides it. Gameplay state names remain independent of these source animation names; see `assets/egypt_art/art_asset_manifest.json` and `scripts/art/visual_swap_slot.gd`.
