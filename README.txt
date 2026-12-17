LODE RUNNER - 10 BIOMES EDITION

Open project.godot in Godot 4.x and run Main.tscn.

CONTROLS
- Arrow keys / WASD: move and climb
- SPACE or Z: dig right
- X: dig left
- ESC: pause
- F11: toggle fullscreen
- R: restart after game over / victory
- 1 / 2 / 3: select difficulty

FEATURES
- 10 hand-built stages with distinct biome palettes and procedural scenery:
  Frost Mines, Lost Temple, Violet Abyss, Abandoned Factory, Sand Catacombs,
  Sunken City, Fire Dungeon, Space Station, Golden Palace, Copper Caves.
- Guards use shortest-path pursuit, lightly anticipate the player's last movement,
  and move 25% faster than the previous build.
- Three lives are restored at the start of each level.
- Collectible bonuses, digging, ladders, surface access and fullscreen support.

The project uses the original game art assets. Biome scenery is drawn procedurally
in Main.gd, so no additional asset downloads are required.

BLOCK MATERIALS
- Each biome now renders three deterministic detailed block variants.
- The materials are visual-only; tile collision, digging, ladder traversal,
  gravity and level geometry are unchanged.
- Biomes: ice, mossy temple stone, violet crystal, factory steel, sandstone,
  coral stone, magma basalt, neon alloy, gold marble and copper ore.


BIOME HAZARDS (10 BIOMES)
Each biome now has a signature hazard with a visible 1.6-second warning.
Hazards are medium difficulty and non-lethal: touching an active hazard slows
player movement briefly; hearts are never removed. Underwater currents can
nudge the player one safe tile sideways. Hazards repeat periodically and use
biome-specific visual cues.
