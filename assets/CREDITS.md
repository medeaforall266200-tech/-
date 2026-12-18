# Credits and asset licenses

All third-party assets below are included in the offline project under the licenses listed. Imported GLB files contain the selected source meshes, textures, and/or animation clips; source links are provided for verification.

| Included asset | Creator / source | License | Source |
|---|---|---|---|
| Rigged male/female modular characters (`models/characters/*.glb`) | System G6 / Qoma (optional attribution) | CC0 | [OpenGameArt — Modular RPG Characters](https://opengameart.org/content/modular-rpg-characters) |
| Ruined arch, temple ruin, and wall segment (`models/ruins/*.glb`) | Ron Kapaun / 3 Tier Digital Studios | CC0 | [OpenGameArt — 3TD Fantasy Ruins Pack](https://opengameart.org/content/3td-fantasy-ruins-pack); the original CC0 EULA is included at [`licenses/3TD_CC0_License_EULA.pdf`](licenses/3TD_CC0_License_EULA.pdf) |
| Rock063 PBR maps (`textures/rock063/`) | AmbientCG | CC0 | [Rock063 source page](https://ambientcg.com/view?id=Rock063) · [AmbientCG license](https://docs.ambientcg.com/license/) |
| Slate floor diffuse and OpenGL normal maps (`textures/slate_floor/`) | Dimitrios Savva / Poly Haven | CC0 | [Poly Haven — Slate Floor](https://polyhaven.com/a/slate_floor) |
| Jab and Leap slash frames (`vfx/slash_*.png`) | MetaShinryu | CC0 | [OpenGameArt — High resolution slash effects](https://opengameart.org/content/high-resolution-slash-effects) |
| Selected combat, spell, monster, and water WAVs (`audio/`) | Tuomo Untinen; OpenGameArt upload by Reemax | CC-BY 3.0 | [OpenGameArt — RPG Sound Package](https://opengameart.org/content/rpg-sound-package) |

## Changes made for this project

- Character blends were reduced to one selected body/head/hair/wardrobe set per GLB, scaled to approximately 2 m tall, and exported with the shared rig plus selected idle, run, jump, and dual-wield clips. The original body assets remain replaceable under the showcase's `GLB_Swap_Anchor` contract.
- The three ruin DAE assets were converted to GLB. Their absolute Windows texture references were repaired to local relative paths before export; collision meshes and lower-detail duplicates were excluded, and available tangent-space normal maps were wired into the exported materials.
- The two downloaded PBR sets are 2K source maps. Audio playback in the showcase is preview-only (`F6` combat swing, `F7` darkness spell); it does not affect gameplay systems.

For Godot and fonts already present in the project, see `../THIRD_PARTY_NOTICES.md`.
