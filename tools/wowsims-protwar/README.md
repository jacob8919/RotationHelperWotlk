# Protection Warrior rotations vs WoWSims (threat)

Compares the addon's Protection Warrior priority with WoWSims WotLK's, using WoWSims'
damage and threat model. Our priority is translated into a WoWSims rotation (APL) by
`aplgen.py`, so each rule can be tried in the sim before it goes into
`RotationHelper/APLs/Warrior_Protection.lua`.

Whitemane reworked the Protection tree ("Rebuffed": Concussion Blow hits seven times as
hard on bosses, Blood and Thunder, more block value from Shield Mastery, rage from
Shield Specialization, no Focused Rage). Only **Whitemane's fork of WoWSims** models that, so
build on it; stock WoWSims doesn't know the talents and stops with "Couldn't find proto
field for talent".

```
../wowsims-feral/setup.sh                              # once: Go and protoc into ~/.cache/rotationhelper-wowsims
WOWSIMS_DIR=~/path/to/whitemanes-wowsims ./setup.sh    # builds protwarcmp on the fork (nothing is written into it)
./run.sh                    # one enemy: WoWSims' priority against the addon's, P1 to P4 gear
./run.sh -hit 8000          # ...being hit as in a dungeon, where rage is short
./run.sh aoe                # 2, 3 and 5 enemies
./run.sh try '{"hs30": {"hs_rage": 30}, "no_demo": {"demo": false}}'   # ideas
./run.sh try '{"no_cleave": {"cleave_at": null}}' 3 -hit 8000          # ...on 3 enemies
```

`protwarcmp` options: `-gear` (`preraid`, `p1` to `p4`: WoWSims' gear sets; or a gear
set JSON), `-talents`, `-glyphs` (three of
`blocking,vigilance,devastate,revenge,heroicstrike,cleaving,resonatingpower,shockwave,sunderarmor,rending`),
`-targets`, `-hit` and `-swing` (each enemy's melee damage before armor, and seconds
between swings), `-dur` and `-var` (fight length and its +/- in seconds), `-rage`
(starting rage), `-iters`, `-seed`, `-detail` (every action's casts and threat). Every
rotation runs with the same seed, so the differences between them are more precise than
the +/- shown. `run.sh` takes `GEARS="p1 p4"` and `ITERS=2000`.

Each line shows threat per second, with several enemies the lowest enemy's share of it
(the one most likely to run off), damage, damage taken, how often the tank died, and
casts per minute.

The setup is WoWSims' own for Protection: a Human in its "Standard" talents
(15/3/53 with Blood and Thunder and Sword and Board) and glyphs (Blocking, Vigilance,
Devastate), Commanding Shout, full raid buffs without Bloodlust, an Elixir of Expertise
and of Protection, Indestructible Potions, fights of 2 to 5 minutes. The warrior tanks
every enemy, and applies Thunder Clap, Demoralizing Shout and Sunder Armor himself:
nobody else's are on the boss. `-hit 65000` (the default) is WoWSims' 25-player raid
boss; rage is never short there. With `-hit 8000` it is, as in dungeons and on trash.

**Why "wowsims" isn't WoWSims' default file:** the fork always uses Shattering Throw,
which needs Battle Stance, and its default priority never goes back to Defensive
Stance: no Revenge, no Shield Block, 3,900 threat per second instead of 10,200. Both
rotations here are kept in Defensive Stance and don't throw.

**Limits:**
- Every enemy in the sim is a boss, so Concussion Blow gets its Whitemane bonus on each.
  On real trash it only stuns; the addon puts it at the bottom there (`target.boss`).
- WoWSims' rotations can't count enemies, so `aplgen.py` is told how many there are and
  picks the one-enemy or the pack priority, as the addon does at 2.
- Shockwave and Thunder Clap hit every enemy; in game Shockwave is a cone.
- WoWSims runs the first usable line of a priority list; the addon shows the line that
  becomes usable soonest. That's the same thing for a player who presses the icon as
  soon as it's ready.
- Whitemane called its Protection changes "not final" (Painkiller will be nerfed), and
  the fork is a model of them, not the server.
