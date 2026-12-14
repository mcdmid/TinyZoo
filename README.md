# Tiny Zoo

A cosy voxel zoo tycoon for Roblox. Code is written in Luau and synced into Studio with [Rojo](https://rojo.space).

## Folder layout

| Folder | Goes to in Studio | What's in it |
| --- | --- | --- |
| `src/shared` | ReplicatedStorage > Shared | `Config` (all the tuning numbers) |
| `src/server` | ServerScriptService > Server | Server services (`Services/*`) |
| `src/client` | StarterPlayerScripts > Client | UI (`UI/*`) |
| `assets/*` | ReplicatedStorage > Assets | Model files (`.rbxm`), synced separately, see below |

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

## Updating models

Model folders live in the place itself, because the normal sync would remove them. Whenever a file in `assets/` changes:

1. Run `rojo serve assets.project.json`.
2. In Studio, Rojo plugin: **Connect**, wait for it to finish, then **Disconnect**.
3. Press **Ctrl+S**.

## Publishing

1. Merge the PR. In GitHub Desktop: **Current branch > main**, then **Fetch origin**, then **Pull origin**.
2. If models changed, do **Updating models** first.
3. Run `rojo serve`, **Connect**, then **Disconnect**.
4. Press **Play** while disconnected (this is exactly what gets published) and check it works.
5. **Ctrl+S**, then **File > Publish to Roblox**.

## Fresh save slot

To start everyone from zero while testing, bump `Config.DataStoreName` (for example `_v1` to `_v2`).
