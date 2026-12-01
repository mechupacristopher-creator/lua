# Eze Hub — UTD

Tower defense macro for UTD.

## Loader

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/UTD/eze_hub_utd.lua"))()
```

Toggle the panel with **RightControl** (change it in the **UI Settings** tab). Drag the bottom-right corner to resize; on mobile, **UI Settings → Mobile** adds floating buttons for toggles.

## Features

**Main**
- Auto Start Match, then Replay / Next / nothing when the match ends (Next falls back to Replay when the game doesn't offer it; goes back to the lobby when replays run out)
- Two modes: **Auto** (places units next to the path) or **Recorded** (replays a run you recorded on that map)
- Auto Bounty: takes the hardest bounty, plays it on Hard with 30 waves, claims the reward
- Infinite Tower support
- Auto fish in the lobby

**Units**
- Auto place with per-unit on/off and limits
- Auto dragons (turns on the game's own auto button) and Auto Shen Long
- Auto ability
- Auto pick path for units with paths (Bomb Girl, Krumi, Claudius…): choose Path 1 or Path 2 per unit, uses the other one if a unique path is already taken

**Recording**
- Record your placements and sells per map, rename, delete
- Dungeons: one recording per dungeon map (Dungeon map 1 = floors 1-10, map 2 = 11-20, …), shared by Normal and Hardcore
- Edit steps without re-recording: change slot, move a placement by clicking the map, reorder, delete
- Add a step with **+**: press it, place the unit in-game, and that placement is inserted into the macro

**Dungeon**
- Auto Farm Dungeon (Hardcore switch, on by default; off plays Normal): enters from the lobby, climbs floors with Replay, and after the floor you pick ("Reset after floor", default 20) goes back to the lobby, claims the reward pool and starts again from Floor 1
- Losing a floor also goes back to the lobby: Hardcore restarts at Floor 1, Normal retries from the checkpoint
- Auto pick dungeon cards
- Shows the current floor and the rubies in the pool

**Cards**
- Editable priority list for dungeon cards

## Notes

- Settings and recordings are saved per account in `td_macro_cfg_<UserId>.json` in your executor's workspace.
- Two accounts in the same match won't stack units on the same spot.
- Reloads itself after teleports; running it again replaces the previous copy.
