# Eze Hub — fight in a town

Combat hub for [fight in a town](https://www.roblox.com/games/8839087061/).

## Loader

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/FIAT/fightinatown_hub.lua"))()
```

Toggle the panel with **RightControl**. Fists must be out (key 1) for the combat features.

## Features

**Auto Perfect Dodge**
- Dodges punches, heavies and grabs/tackles right before they land (a perfect dodge stuns the attacker)
- Only when the attacker is in range and facing you
- Smart direction (sidestep away, straight back from lunges) or fixed Left / Right / Back
- Range and timing offset sliders

**Punish**
- Auto Punish after a perfect dodge (Heavy or M1)
- Auto Hit Wasted Dashes: hits enemies right after their dash ends, only if they land in reach
- Auto Grab After Perfect Dodge: grabs the stunned attacker first; punish hits instead while grab is on cooldown or out of range
- Keep Fists Out

**Parkour**
- Parkour Reach: ledge grabs and vaults trigger from farther away
- Climb Height: grab ledges higher above you
- No Wall Run Speed Loss / Infinite Wall Run (look up to climb walls)
- No Parkour Cooldowns (vault, ledge, wall run, slide, jump)
- No Hard Landing Lock
- Endless Slide
- No Fall Ragdoll

**Visuals**
- Player ESP with health-colored outline and name / HP / distance / style tag

**Vault Code**
- Shows the code papers around the map
- Auto takes papers you walk past and enters the code when you reach the bunker keypad

**Hitbox**
- Hitbox Extender with extra reach / width sliders

All features are off by default and settings are saved.
