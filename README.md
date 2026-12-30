# Tiny Zoo

A cosy voxel zoo tycoon for Roblox. Code is written in Luau and synced into Studio with [Rojo](https://rojo.space).

## Folder layout

| Folder | Goes to in Studio | What's in it |
| --- | --- | --- |
| `src/shared` | ReplicatedStorage > Shared | `Config` (all the tuning numbers), `PenCatalog` (enclosures), `ZooPlots` (plot positions) |
| `src/server` | ServerScriptService > Server | Server services (`Services/*`) |
| `src/client` | StarterPlayerScripts > Client | UI (`UI/*`) |
| `assets/*` | ReplicatedStorage > Assets | Model files (`.rbxm`): WorldKit, Pens, Creatures, Characters. Synced separately, see below |
| `blender/` | (not synced) | Python scripts that build every voxel model in Blender |
| `art/export/` | (not synced) | FBX files and Studio setup scripts made by `blender/` |

Remotes are listed in `default.project.json` under ReplicatedStorage > Remotes.

How data works: the server keeps each player's data in `PlayerData` and copies it onto Player attributes (for example `Coins`). The client UI only reads those attributes.

## One-time setup

1. Install Rojo 7.7.1 (or newer 7.x) and the Rojo plugin for Studio. With [Rokit](https://github.com/rojo-rbx/rokit), run `rokit install` in this folder.
2. In Studio, publish the place once, then turn on **File > Experience Settings > Security > Enable Studio Access to API Services**, so saving works while testing.

## Testing a change (pull request)

1. In GitHub Desktop, click **Current branch** and pick the PR's branch.
2. In a terminal in this folder, run `rojo serve`.
3. In Studio, open the **Rojo** plugin and click **Connect**.
4. Press **Play**. The **Dev** dropdown (top-right, Studio only) has test buttons.

## Importing new models into Studio

Rojo can't sync MeshParts (plugins aren't allowed to set a MeshPart's mesh), so models live in the place itself, under ReplicatedStorage > Assets. The `.rbxm` files in `assets/` are backups in git.

Do this when a PR changes anything in `art/export/`. Each model set (WorldKit, Pens, Creatures, Characters) has a `<Set>_All.fbx` and a `<Set>_setup.lua`. For each set:

1. In Studio: **Home** tab > **Import 3D**. Pick `art/export/<Set>_All.fbx`.
2. In the import window, untick **Merge Meshes**. Click **Import**.
3. In the Explorer, click the model it just added (named after the file).
4. Open `art/export/<Set>_setup.lua` in Notepad, press **Ctrl+A**, **Ctrl+C**.
5. Click in the **Command Bar**, **Ctrl+V**, press **Enter**. The Output says `<Set> ready in ReplicatedStorage > Assets: N pieces. Missing: none`.
6. Right-click the model (now in ReplicatedStorage > Assets > `<Set>`) > **Save to File...** and save it over `assets/<Set>/<Set>.rbxm`.

Then **Ctrl+S**, and commit the `.rbxm` files in GitHub Desktop.

## Restoring models from the backups

On a new place or PC: right-click **Workspace** > **Insert from File...** and pick each `assets/<Set>/<Set>.rbxm`. Then paste `art/export/restore_assets.lua` into the Command Bar and press Enter. **Ctrl+S**.

## Publishing

1. Merge the PR. In GitHub Desktop: **Current branch > main**, then **Fetch origin**, then **Pull origin**.
2. If models changed, do **Importing new models into Studio** first.
3. Run `rojo serve`, **Connect**, then **Disconnect**.
4. Press **Play** while disconnected (this is exactly what gets published) and check it works.
5. **Ctrl+S**, then **File > Publish to Roblox**.

## Rebuilding the models from code

The voxel models are made by Python scripts, so they can be reused in other games. To rebuild after changing `blender/`:

```
pip install bpy pillow
python blender/build_tinyzoo.py            # FBX sets, setup scripts, src/shared/MapLayout.luau
python blender/build_tinyzoo.py --preview  # also renders art/export/preview_*.png
```

`blender/kit/` is the reusable part: `lib.py` (voxels), `blocks.py`, `env.py`, `pens.py`, `animals.py` (pieces) and `roblox_export.py` (greedy meshing, one shared palette texture, FBX export, Studio setup script). Scale is 1 block = 16 voxels = 5 studs, so a 1-block visitor is the same height as a player.

## Animals (all 200 launch animals)

The animals are built by `blender/build_animals.py` from one spec per animal in `blender/kit/zoo200.py` (body plans in `blender/kit/kit.py`). Everything lands in `art/export/animals/`:

- `Animals_<NN>_<Zone>.fbx`: one file per zone, each mesh named after its animal (for example `CheetahCub`).
- `Animals_setup.lua`: one Command Bar script that works for every zone file.
- `Animals.blend`: every model in Blender, one collection per zone.
- `preview_<NN>_<Zone>.png`: renders of the exported meshes.
- `src/shared/AnimalCatalog.luau` (generated): every animal's Id, name, zone, rarity and size, for the game code.

To bring a zone into Studio (start with `Animals_01_Garden.fbx`):

1. **Home** tab > **Import 3D**. Pick `art/export/animals/Animals_01_Garden.fbx`.
2. In the import window, untick **Merge Meshes**. Click **Import**.
3. In the Explorer, click the model it just added.
4. Open `art/export/animals/Animals_setup.lua` in Notepad, press **Ctrl+A**, **Ctrl+C**.
5. Click in the **Command Bar**, **Ctrl+V**, press **Enter**. The Output says `10 animals ready in ReplicatedStorage > Assets > Animals (01_Garden)`.
6. **Ctrl+S**.

Repeat for any other zone. Each run only replaces that zone's animals.

To rebuild after changing an animal: `python blender/build_animals.py --preview`.

## First play: plots, enclosures and the animal gacha

- A new zoo starts with 100 coins (`Config.StartingCoins`) and four empty plots (`src/shared/ZooPlots.luau`).
- Walk up to a plot and press **E** (or tap the prompt) to open **Build an enclosure**. Each empty plot offers `PenCatalog.Choices()`: the Garden enclosure in a real game, all 20 zone enclosures when testing in Studio (`Config.Dev.AllEnclosures`). Prices are in `src/shared/PenCatalog.luau`.
- The enclosure pops in piece by piece, then the gacha opens: a reel of silhouetted animals from the enclosure's zone spins, slows down and lands on the animal you win. Spin price, odds and spin time are in `Config.Gacha`.
- A built enclosure with room (max 4 animals) shows an **Add an animal** prompt that opens the gacha again.
- A full enclosure shows **Spin again**. After the spin the reel shows the four animals living there: tap one to set it free and keep the new animal, or sell the new one (`Config.Gacha.SellInSpins`). The **Always sell** toggles (Common, Uncommon, Rare) sell those straight away next time. Closing without choosing sells it.
- To add a new enclosure: build and save it with the pen kit (below), then add an entry to `PenCatalog.Pens` with `Design = "<saved name>"` and add its id to `StarterChoices`.
- Enclosures are built facing the visitors' path, so plots on the right-hand side get them turned round.
- Each server's zoo belongs to the first player who joins (for now). Their saved plots are built; other players can look round but not build.
- The Dev dropdown's **Reset my data** empties the plots again, so you can replay the first-play flow.

## Fresh save slot

To start everyone from zero while testing, bump `Config.DataStoreName` (for example `_v1` to `_v2`).

## Hand-editing the animals (Blender master file)

`art/master/Animals_Master.blend` holds all 200 animals, one collection per zone, each split into separate blocks (eyes, ears, legs...) ready to tweak by hand
(it has a READ ME text inside: open the Scripting tab to see it). It is now the master copy of the animal models.
After editing, run `blender/master/export_master.py` inside Blender (Scripting tab > Open > Run Script).
It rewrites `art/export/animals/Animals_*.fbx`, `AnimalPalette.png`, `Animals_setup.lua` and the sizes in
`src/shared/AnimalCatalog.luau`; then re-import the changed zones in Studio. Don't re-run `build_animals.py`
for the models after hand edits, or it will overwrite them.

## Zone enclosures and the Enclosure upgrades menu

Players buy an enclosure for a plot: a 5x5 zone-themed floor with a fence all the way round (no gate).
Visitors on the path next to it view the animals and pay. `blender/build_enclosures.py` makes all 20
(`--preview` also renders `art/export/enclosures/preview_enclosures.png`) and writes
`src/shared/EnclosureSet.luau`, which `PenCatalog` turns into the `<Zone>_Enclosure` choices.

Import (once, and again after a rebuild):

1. **Home** tab > **Import 3D**. Pick `art/export/enclosures/Enclosures_All.fbx`. Untick **Merge Meshes**. **Import**.
2. Click the imported model in the Explorer.
3. Paste `art/export/enclosures/Enclosures_setup.lua` into the Command Bar, press **Ctrl+Enter**, then **Ctrl+S**.
   Output: `Enclosures ready in ReplicatedStorage > Assets: 68 pieces. Missing: none`.

Press **F** at a built enclosure for **Enclosure upgrades**:

- **Gacha luck**: one luck level per zone (max 5), bought with coins. Each level moves odds from Common
  to the rarer animals. Prices and the shift per level are in `Config.Luck`; the gacha shows the boosted odds.
- **Decorate**: every pen kit piece for that zone (sleeping nook, climb blocks, props, little decor).
  Pick one and a green/red ghost follows the mouse, snapped to the 5x5 grid. Click to buy and place,
  **R** to turn, **X** for pick up mode (refund), **Q** or **Done** to finish. Phones: tap to move the ghost,
  tap the same spot again to place. Rules (`src/shared/DecorKit.luau`): inside the 5x5, only stack on full
  climb blocks, nothing taller than 3 blocks (`Config.Decor.MaxHeight`). Prices per kind are in `Config.Decor`.
  **Pool** (Lily Pond, free, at most half the enclosure, `Config.Decor.MaxPoolShare`): a water floor block, 10% mud at the bottom and 90% water. It replaces that cell's floor
  tile (the Pond floor is cut into 25 tiles for this), gets mud walls on sides with no pool next door, and only
  little decor such as lily pads can go on it. Add `POOL_ZONES` entries in `build_enclosures.py` to give other zones one.
  Decor is only for looks; animals walk round it. It saves per enclosure in `Plots[n].Decor`.
  The pieces come from `ReplicatedStorage > Assets > PenKit`, so the pen kit must be imported (below).

### Combining two enclosures

Two of the same enclosure placed exactly side by side on bought land can be joined into one (Build > Enclosures >
**Combine two**, or **Combine** on the Decorate page). It costs `Config.CombineCostTimes` (2) times that enclosure's
price. The fence between them opens and up to 8 animals share the whole place. Each half keeps its own plot
number and decor grid in the save: the lead half (`Join`) has the sign and all the animals, the second half
(`JoinedTo`) is only more room. It moves, turns and is removed as one, and can't be split again.

Placing or moving an enclosure beside a match lines it up when it's a square out, and turns either sign round if it
faces the side they share (`ZooLand.FitEnclosure`; decor inside stays where it is). The hint says when the two can be
combined, or when it's one square short. FBX models come into Roblox facing backwards, so `PenCatalog.PieceAt` turns
the open fences half round.

The open-sided fences are their own small set, made by `blender/build_open_fences.py`. Combining stays hidden until
they're imported:

1. **Home** tab > **Import 3D**. Pick `art/export/openfences/OpenFences_All.fbx`. Untick **Merge Meshes**. **Import**.
2. Click the imported model in the Explorer.
3. In the Command Bar run `require(game.ServerScriptService.Server.StudioTools.OpenFencesSetup)()`, then **Ctrl+S**.
   Output: `OpenFences ready in ReplicatedStorage > Assets: 21 pieces. Missing: none`.

## Land, build mode and the economy

- **Amenities** (`src/shared/Amenities.luau`, `AmenityModels.luau`, `server/Services/AmenityService.luau`,
  client `ZooBuildMenu` + `AmenityPlacer`): the Build button opens a menu of toilets, snack
  stalls, ice cream carts and cleaners' sheds (prices and numbers in `Config.Amenities`). They go
  on grass the player owns (not paths or plots; in the starter area, the two grass strips by the
  entrance) on the 5-stud grid; pick-up gives the coins back. Visitors start needing toilets,
  snacks and tidiness at set visitor counts; how well those are met is their **happiness**
  (HUD, under the rating), which scales what they pay (75% to 110%). Food amenities also sell
  snacks. Unhappy visitors sometimes show a thought bubble of what they want.
- **Daily boost**: the enclosure upgrades menu (F at an enclosure) has a Boost tab. Once a
  day (UTC) the player picks an enclosure and its viewing fees double for 10 minutes
  (`Config.Boost`), with sparkles over it.
- **Visitor chatter**: visitors sometimes say something in a speech bubble at an enclosure, or
  mention what the zoo is missing. Lines (English and Tagalog) are in `src/shared/VisitorLines.luau`.
- **Day and night** (`client/World/DayNight.luau`, `Config.DayNight`): soft warm lighting with a
  14-minute day and 6-minute dusk/night/dawn, worked out on each device from the server clock.
  It turns off depth of field and keeps bloom light, for phones.
- **Zookeeper Nikki** (`ZookeeperService`): after the tutorial she stands at the entrance and
  sometimes walks the paths to check on an enclosure. After 10 minutes without using Build
  (and with coins for a piece) she walks over and suggests it (`Config.Zookeeper`).

- **Land** (`src/shared/ZooAreas.luau`, `src/server/Services/LandService.luau`): fields with
  crops, hay and trees surround the zoo. Fully bought, the zoo is one rectangle inside a hedge:
  5 x 2 areas of four plots each (40 plots), with grass round the plots for paths, decor and
  amenities. Nine areas are for sale (North Meadow, West Field, East Field, Orchard, Sunny
  Slope, Far West Woods, Far East Woods, Bluebell Wood, Hilltop; prices in `Config.Areas`).
  Each one has a fence and a For Sale sign; buying it lays grass, cobbled paths and four lawn
  plots. Plots are numbered 1-40 (1-4 are the starter map's); new areas only go at the end.
- **Plot signs**: every plot has a little round-topped wooden sign on its path side. Its
  prompts are on the sign: build / add an animal (E) and upgrades (F).
- **Build mode**: the round Build button on the right of the screen opens the decor pieces for
  your nearest enclosure. The camera and character move as normal while building. Block
  pieces (climb blocks, dens, pools) snap to the 5x5 grid; little decor and props move freely.
- **Fences**: players can jump over enclosure fences (no invisible walls round the plots).
- **Economy**: prices grow zone by zone (`Config.ZonePrices`, `src/shared/Economy.luau`), and a
  zone's enclosure unlocks once you've built the zone before it. The visitor cap grows with
  enclosures and land (`Config.Visitors.Cap`). To see how long each zone takes, run
  `python tools/economy_sim.py` (keep its numbers in step with Config).

## Pen kit (build pens by hand, like Minecraft)

`blender/build_penkit.py` makes a kit of block pieces for every zone (260 pieces, list in
`art/export/penkit/pieces.md`): `Floor`, `Floor2`, `Water`, `Fence`, `FenceCorner`, `Gate`, `Climb`,
`ClimbHalf`, a sleeping `Den` (where animals go to sleep) and a few props (Garden: Hutch, Flowers, Carrots, Tree, Pebbles...). There is also a **Premium** row (any zone): clear glass `GlassWall`, `GlassCorner` and `GlassGate`,
each a gold frame with a see-through pane inside the same Model. Every piece is a Model
whose invisible `Cell` box is exactly 5 studs per block, so with grid snap on they click together.

Rebuild: `python blender/build_penkit.py --preview`. Outputs in `art/export/penkit/`:
`PenKit_All.fbx`, `PenKit_setup.lua`, `SavePen.lua`, previews.

Import (once, and again after a rebuild):

1. **Home** tab > **Import 3D**. Pick `art/export/penkit/PenKit_All.fbx`. Untick **Merge Meshes**. **Import**.
2. Click the imported model in the Explorer.
3. Paste `art/export/penkit/PenKit_setup.lua` into the Command Bar, press **Ctrl+Enter**.
   Output: `Pen kit ready: 263 pieces ... Missing: none`.

That makes `ReplicatedStorage > Assets > PenKit` and `Workspace > PenWorkshop` (400 studs west of the zoo):
a **Palette** with one row per zone, and **Plots** `Example` (a finished Garden pen), `Garden`, `Spare1`, `Spare2`.
Running the setup again refreshes the palette but never touches your plots.

Building: set **Model** tab > **Move** to 5 studs and **Rotate** to 90. Select a palette piece, **Ctrl+D**,
drag it onto your plot, **Ctrl+R** to turn it. Drag every piece into the plot's Model in the Explorer.
Floors go on the plot base; everything else goes on top of the floor. The visitors' path is on the east side.

Saving: select the plot, paste `art/export/penkit/SavePen.lua` into the Command Bar, **Ctrl+Enter**, then **Ctrl+S**.
It copies the pen into `ReplicatedStorage > Assets > PenDesigns > <plot name>`. Saved designs become enclosure
choices through `Design` in `src/shared/PenCatalog.luau`: a design called `Garden` is used for **Cosy Garden Meadow**
and one called `GardenSimple` for **Garden Meadow**. If a design isn't saved, that choice uses its built-in pieces.
The workshop is deleted when the game starts.

## Music credit

Background music: "Towball's Crossing Deluxe!" by Timothy Willis (royalty-free). Put this credit in the game description when the game is published. Track ids live in `Config.Music` in `src/shared/Config.luau`.
