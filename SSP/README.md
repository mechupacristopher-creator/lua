# Eze Hub — Street Soccer Pro

Silent aim and auto play hub for [Street Soccer Pro](https://www.roblox.com/games/119242658671952/).

## Loader

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/SSP/ssp_hub.lua"))()
```

Hide or show the menu with **RightControl** (phones: tap the **EH** button). The UI settings let you change the accent color, glass opacity, blur, scale and toggle key.

## Features

**Aim**
- Silent Aim: aim anywhere while charging (other players see your real aim); on release the shot is re-aimed into the corner the keeper is least likely to reach
- Curve %: how much the shot bends in from outside the post (0-100%)
- Fake Out Keeper: picks the corner away from where your body visibly points, so keepers who read your aim dive the wrong way
- Height is solved for your charge, so the ball crosses the line at the chosen corner height (Auto / High / Low)
- Power shots keep the aim through the windup
- Works from long range (kickoff power shots, penalties) — Max Distance slider
- Silent Aim for bicycle kicks and volleys: goes for the top corners (with its own self-correction) so the ball keeps its pace
- Far post from the wings (left of goal aims right and vice versa); from the middle the keeper read picks the open corner
- Curves that would clip the side boards or the end wall are rejected automatically
- Show Target marker and a last-shot readout

**Keeper**
- Auto Save: when you're the goalkeeper, predicts where the shot (curve included) crosses your line and dives at the last moment; only dives for shots on target, leaps for high balls coming straight at you, and dives at attackers who get within 7 studs of your goal
- Shooter read: reads the opponent's real aim (body rotation + replicated aim offset) while they hold or charge the ball and shows where on your line they're aiming
- Auto Position (off by default): moves along your line toward where the shooter is aiming, blended with covering the angle where the ball is heading, and runs out for slow loose balls near your goal when you're closest (only when you're not moving yourself)
- Auto Pass: with the ball in your hands, passes to the farthest teammate nobody is marking, even when a closer teammate stands in the same line
- Auto Pick Position: grabs the Striker or Goalkeeper slot in the lineup whenever it's free

**Dribble**
- Auto Dribble: counters with the game's dribble move only when an opponent actually slides at you while you have the ball, with timing for point-blank tackles
- Auto Tackle: locks onto the ball carrier, predicts where they'll be and only slides when the hit is certain, steering the slide even while you're moving (lock-on range slider)
- Tackle Timing: After Dribble (default) waits for the carrier to use their dribble and slides right as it ends, so you don't get countered; Instant slides as soon as the hit is certain
- Defensive Lock-On: runs goal-side of the ball carrier and holds that spot over your joystick. Modes: hold a key (V by default), Toggle (key or the on-screen LOCK button on phones) or Always; pair it with Auto Tackle
- Auto Chase Loose Ball: runs to the first point on a loose ball's path you can reach (range slider)
- Auto Jump Block: jumps into shots heading for your goal that pass at head height next to you

## Notes

- Everything starts **off**; settings are stored in `ssp_aim_cfg.json` in your executor's workspace.
- Running the script again replaces the previous copy.
- While any auto feature is on, the game won't tag you as AFK for letting the script play.
- Light on performance: the game data is looked up once instead of over and over in lobbies and at match start.
- Aim is solved with the game's own ball physics, so it follows your shot traits.
