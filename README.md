# Sincerity Hub

**One loader. It detects the game and starts the right script automatically.**

## Load

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/cleveroZe/sincerity-hub/main/loader.luau"))()
```

## Supported games

| Game | Universe ID | Module |
| --- | --- | --- |
| Murder Mystery 2 | 66654135 | games/mm2.luau |
| Dandy's World | 5569032992 | games/dandys.luau |
| RoChess | 10773907070, 10768845402 | games/rochess.luau |

## How it works

- `loader.luau` reads `games.json` from this repository.
- It compares `game.GameId` and `game.PlaceId` with the lists in `games.json`.
- A matching entry is loaded from its `module` path.
- After a teleport the loader is queued again with `queue_on_teleport`.

## Files

- `loader.luau` - obfuscated loader (base64 + XOR bootstrap; this is the one you execute)
- `loader.source.luau` - readable source of the loader
- `games.json` - supported game list, editable without touching the loader
- `games/mm2.luau` - Murder Mystery 2 module
- `games/dandys.luau` - Dandy's World module
- `games/rochess.luau` - RoChess module

## Adding a game

1. Put the game script in `games/<name>.luau`.
2. Add an entry to `games.json`:

```json
{
  "name": "My Game",
  "universes": [123456789],
  "places": [987654321],
  "module": "games/mygame.luau"
}
```

3. Commit and push. The loader does not need to be replaced or re-obfuscated.

`games.json` is fetched with a cache-busting `?t=` timestamp and falls back to jsDelivr if raw GitHub is unavailable.
