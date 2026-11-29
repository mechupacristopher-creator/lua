# Eze Hub — Basketball Duels

Hub for [Basketball Duels](https://www.roblox.com/games/134954408729617/).

## Loader

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/BD/bd_hub.lua"))()
```

Toggle the panel with **RightControl**.

## Features

**Shooting**
- Auto Green: hold shoot and the hub releases at the green point (jumpers, layups, floaters, dunks)
- Contest Immunity: tries to have your shot judged with the defender at their farthest recent spot

**Dribble**
- Auto Ankle Breaker: crosses over when the defender reaches or slides near you
- No Dribble Cooldown

**Defense**
- Auto Steal and Auto Block with range sliders
- Hitbox Extender: extra reach for steals and blocks

**Farm**
- Auto Join AFK World, Anti AFK
- Auto Claim Rewards, redeem codes

## Notes

- Everything starts **off**. Settings are saved, and toggles stay on across match teleports.
- Running the script again replaces the previous copy.
- Auto Green was tested in practice mode only. Online duels, Contest Immunity, Auto Ankle Breaker, No Dribble Cooldown, Auto Steal, Auto Block, Hitbox Extender and Auto Join AFK World are **untested**.
- Contest Immunity and Hitbox Extender send altered data to the server. The server may reject it or flag the account.
- No Dribble Cooldown only changes your own client, so it likely does nothing against real players.
