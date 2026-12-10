# Eze Hub — Rob Rush

Combat, ESP, auto rob and troll hub for [Rob Rush](https://www.roblox.com/games/134478737307892/). Works in Looty Bay and Looty Sands.

## Loader

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/RR/robrush_hub.lua"))()
```

Or use the universal loader:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/loader.lua"))()
```

Toggle the panel with **RightControl**. On phones, tap the **EH** button.

## Features

**Combat**
- Silent Aim (FOV circle, hit chance)
- Aimbot (aim key, While Shooting mode, smoothing, FOV) with an on-screen AIM button on phones
- Targeting: head/torso, team check (Police vs Criminal), visible check

**Visuals**
- ESP for cops, robbers, civilians and cars (box, name, health, distance)
- Bank and every store and place in Looty Bay
- Robbable loot within a range you pick, colored by type, with hold times and where to sell

**Rob**
- Auto Rob: puts on your mask, walks to the nearest loot, robs it the normal way and sells at the nearest Money exchanger or Fence when your bag is almost full. No teleporting.
- Rob All In Reach: steals every loot spot in reach at once

**Troll**
- Speed Boost, Spin, Touch Fling, Follow Player, Car Fly

## Notes

- Everything starts **off** and settings are saved.
- Running the script again replaces the previous copy.
- Auto Rob doesn't watch for players. If you die, you drop your bag.
- The game checks your position. Very high speed can pause your actions for a while.
