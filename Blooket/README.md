# Eze Hub — Blooket

Browser script for Blooket (not Roblox).

## How to run

1. Join a game on play.blooket.com.
2. Press **F12**, open **Console**, paste [`eze_blooket.js`](eze_blooket.js), press Enter.
3. The panel shows up top-right. Pasting again replaces the old copy.

Everything is off by default; settings and learned answers are saved per game mode.

## Features

- **Highlight right answer** — learns the right answer of every question after it's answered once (right or wrong), then outlines it in green and dims the rest.
- **Auto answer** — clicks the known right answer for you.
- **Fast auto play** — plays the whole loop on its own with no animations: answers, opens chests / claims fish / claims outputs, picks the richest player on Take/Swap, picks a password and hacks in Cyber Hack.
- **Cyber Hack password memory** — remembers which password worked (or didn't) for each player, so after one right guess every hack on them is right.
- **Forget answers** — clears the learned answers.

Tested in Gold Quest, Fishing Frenzy and Cyber Hack.

Rewards (chest, fish, output) are picked by Blooket's server before you choose, so they can't be forced. A set is learned after one pass through its questions.
