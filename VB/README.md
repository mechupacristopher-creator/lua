# Eze Hub — Volleyball: Spike Evolved

Spike hub for [Volleyball: Spike Evolved](https://www.roblox.com/games/73956715002927/).

## Loader

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/VB/vb_hub.lua"))()
```

Toggle the panel with **RightControl**.

## Features

**Attack**
- Silent Aim: every spike goes to the spot the other team needs the longest to reach, using where each player is running, how fast your spike travels and any blocker in the air at the net. No settings to tune
- Aim Style: Open Spot (default) or Corners & Lines (the old aim: corners, lines and cuts furthest from everyone)
- Serves always go deep and open
- Every spike and serve picks a different near-best spot, so defenders can't read you; high contacts spike steep and short when the net area is open
- Lines and corners count; high contacts (3.6 m+) can go short and steep, low contacts go past the 10-foot line
- Takes over every aim packet (spike, aim updates and curve), so the server only ever sees the hub's target, wherever your mouse is
- Curve: bends deep spikes out and back in (needs the Curve trait)
- Mid-Spike Redirect: re-aims the ball right after contact to wherever is most open at that moment (needs the Curve trait)
- Aim Serves Too
- Instant Turn: your character snaps to its facing instead of turning slowly
- Auto Spike Timing: swings at the best contact for your style when the ball is yours; also hits your serves (just toss)
- Auto Approach + Jump: runs under the set and jumps on time for your style (Thunder taps early for the perfect double-tap, Beast Pounce starts from the back for momentum)
- Long Reach: hits the ball from far away in the air by snapping next to it for the contact and back; with Auto Spike Timing it waits for the best height, otherwise it fires when you click

**Defense**
- Auto Bump, Auto Dive and Auto Move To Ball

**Style**
- Thunder Auto Double-Tap: tap jump once and the hub presses the second tap at the perfect moment for the +48% Thunder jump
- Azure Charge + Release: starts charging on takeoff and releases in the Dragon window before the hover runs out
- Jump Boost

## Notes

- Everything starts **off**. Settings are saved.
- Running the script again replaces the previous copy.
- Auto Load After Teleport (Misc tab, on by default): the hub loads itself again when you move to another server, like joining a casual match from the lobby.
