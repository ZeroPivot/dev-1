# Selenite game examples

These complete, asset-free Ruby games ship in both the full Selenite package
and the standalone `selenite-game` package. From a source checkout, run one
with `cargo run --bin selenite --features scripting -- --game examples/games/FILE.rb`;
from a portable bundle, use `./run.sh --game examples/games/FILE.rb`.

To copy every game into the current grid as a Ruby cell, run this once from
the repository or bundle root:

```sh
./run.sh --script examples/games/add_games_to_grid.rb --profile default
```

For another profile, replace `default`; for a direct save, use
`--grid /path/to/save.json`. Each script is copied into the grid's managed
assets, so it remains available after moving the Selenite package. Right-click
an imported Ruby cell and choose **Run as game**. Running the installer again
skips game filenames already in the grid.

All games use a design canvas that scales uniformly with a resizable window;
different aspect ratios are letterboxed, and mouse input maps back to the
game's canvas. **F11** toggles fullscreen and **F3** shows FPS/frame-time
diagnostics. Pong demonstrates the equivalent setup with the raw raylib API.

| Game | What it demonstrates | Controls |
| --- | --- | --- |
| [Bubble Vault](bubble_vault.rb) | Original bubble-shooter, matching clusters, dropping groups, five stages, saved records | Mouse aim/click, Space shoot, X swap, P pause |
| [Crystal Caverns](crystal_caverns.rb) | Multi-level platforming, collisions, enemies, lives, and persistent records | A/D or arrows to move, Space/W/Up to jump, P to pause |
| [Starfall](starfall.rb) | Arcade shooting, escalating waves, enemy patterns, pickups, persistent high scores | A/D or arrows to move, Space to shoot, Shift to boost, P to pause |
| [Clockwork Keep](clockwork_keep.rb) | Four-room Sokoban puzzle, crate pushing, undo, move counts, saved records | Arrows/WASD move, Z undo, R reset room |
| [Brickbreaker](brickbreaker.rb) | 12-stage brick breaking, paddle physics, upgrades, lives, saved records | A/D or arrows move, Space launch, P pause, R restart |
| [Gem Trail](gem_trail.rb) | Persistent collection, grid-authored levels, camera and HUD | WASD/arrows to move, R to restart |
| [Revenant World](revenant_world.rb) | BSP rooms, streamed persistent partitions and checkpoints | WASD/arrows to move, P to pause, C to checkpoint |
| [Cooperative Gems](multiplayer.rb) | Authoritative multiplayer and shared game state | WASD/arrows to move |
| [Collector](collector.rb) | Grid cells as pickups and inventory integration | WASD/arrows to move |
| [Pong](pong.rb) | A classic game using the raylib-bindings style API | W/S and Up/Down, Space to serve |

Bubble Vault, Crystal Caverns, Starfall, Clockwork Keep, and Brickbreaker
store their records in a `game-data/` folder beside the script. Keep that
folder with the game when moving a save between machines; standalone game
export includes it automatically.
