# Eze Hub — Practical Basketball

Auto green and utility hub for [Practical Basketball](https://www.roblox.com/games/80681221431821/) (works in Private Gym too).

## Loader

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/PB/pb_hub.lua"))()
```

Toggle the panel with **RightControl**.

## Features

**Shooting**
- Auto Green: hold or tap E and the shot is released for you, with ping compensation
- Timing Offset slider and Auto Calibrate (learns from every Early / Late result, separately for each shot type: jumpers, fadeaways, moving shots, layups)
- Server Clock Timing (off by default, recommended): times the release from the server's meter clock, so it holds up at high ping and on stepbacks and moving shots
- Auto Shoot with range, Anti Contest (only shoots with open space)
- Auto Self Lob: throws yourself a lob when you drive at the rim
- Shot Glide and Gather Glide

**Dribbling**
- Dribble Glide
- Auto Ankle Breaker (uses a dribble move when a defender gets close)
- Combo builder: pick moves from a list (Add / Remove Last / Clear), play with a key or button, optional loop; each move waits for the last one to finish

**Defense**
- Auto Guard: plays full-court defense by moving your player like the keyboard would (walks and sprints, no teleporting), stays between the ball handler and the hoop they attack, keeps a gap, recovers to the rim when beaten and predicts their dribble moves (learns each one over time); press any movement key to take over
- Auto Block (range and delay): only jumps on real shots, pump fakes are ignored
- Auto Steal, Auto Rebound

**Player**
- Speed Boost, Infinite Stamina, Always Sprint
- Custom FOV, Fullbright, Remove Post Effects, Anti AFK

## Not tested in a match yet

The combo builder, and the latest guard changes (rim recovery, perimeter gap, dribble-move prediction).

## Notes

- Everything starts **off**; settings are stored in `pg_hub_cfg.json` in your executor's workspace.
- Running the script again replaces the previous copy.
