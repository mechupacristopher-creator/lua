# Eze Hub — AKAYUKI: Steel Blossoms Red

Sword combat hub for [AKAYUKI: Steel Blossoms Red](https://www.roblox.com/games/137434708718714/).

## Loader

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/loader.lua"))()
```

Toggle the panel with **RightControl**. The combat features work while you're locked on to someone, and attacks go at your lock-on target.

## Features

**Combat**
- Auto Attack: slashes at the head from the side their blade isn't covering, thrusts when they're a bit further away
- Auto Parry: predicts where their blade is going and puts yours in the way
- Auto Guard: keeps your blade between their blade and their head
- Auto Counter: strikes back right after a parry, and punishes swings that miss
- Auto Draw Cut that reacts to how fast you and they are closing in, with optional Dash-In Draw Cut (dashes at them and draws in one move)
- Auto Lock-On
- No Stun: keep blocking and guarding while stunned (attacks wait until the stun ends)
- Fast Sword with speed slider (above 1.5x the server may refuse some hits)
- Attack, slash, draw cut and parry range sliders
- Optional targeting of training dummies

**Visuals**
- Player and dummy ESP with name, distance, blood and poise
- Warning when someone is locked on to you, purple outline on your own target
- Fullbright and No Fog

All features are off by default and settings are saved.
