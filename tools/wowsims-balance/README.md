# Balance Druid rotations vs WoWSims

Compares the addon's Balance Druid priority with WoWSims WotLK's rotations, using
WoWSims' damage model. Our priority is translated into a WoWSims rotation (APL) by
`aplgen.py`, so each change can be tried in the sim before it goes into
`RotationHelper/APLs/Druid_Balance.lua`.

```
../wowsims-feral/setup.sh   # once: Go, protoc and WoWSims into ~/.cache/rotationhelper-wowsims
./setup.sh                  # builds balancecmp on that checkout
./run.sh                    # one target: WoWSims' three rotations, the addon before and after tuning
./run.sh -lust=false -glyphs focus,insectswarm,starfall   # other setups
./run.sh aoe                # 3 to 8 targets: the single-target rotation against Hurricane
./run.sh try '{"no_swarm": {"insect_swarm": null}, "starfall_low": {"starfall": "low"}}'   # ideas
```

`WOWSIMS_DIR=~/path/to/whitemanes-wowsims ./setup.sh` builds on Whitemane's fork of
WoWSims instead (nothing is written into that checkout). Whitemane changed nothing for
Balance, but the fork's item data differs; the numbers in `docs/WHITEMANE.md` section 13
are from it. `setup.sh` also overlays a one-line fix: WoWSims crashes when a Moonkin
casts Hurricane (its Omen of Clarity code asks the tick for a DoT it doesn't have).

`balancecmp` options: `-gear` (`p1` to `p4`: WoWSims' gear set, talents and glyphs of
that phase; or a gear set JSON), `-glyphs` (three of
`focus,starfire,insectswarm,moonfire,starfall,hurricane,monsoon`), `-talents`,
`-targets`, `-dur` and `-var` (fight length and its +/- in seconds), `-lust=false`,
`-prepot=false` (no potion before the pull), `-potion wildmagic` (instead of Speed),
`-iters`, `-seed`. Every rotation runs with the same seed, so the differences between
them are more precise than the +/- shown. `run.sh` takes `GEARS="p1 p4"` and
`ITERS=2000`.

The setup is WoWSims' own for Balance: a Tauren, full raid buffs with Bloodlust 5
seconds in, someone else's Faerie Fire, flask, food, a Wild Magic potion before the
pull and a Speed potion in the fight, fights of 2 to 5 minutes. Every rotation gets
the same pull: a Wrath cast so that it lands as the fight starts (the addon doesn't
suggest that).

The addon's Moonfire rule looks at the character (Glyph of Starfire, 2 pieces of
Tier 9); `aplgen.py` takes that from the gear set and `-glyphs`, which `run.sh` passes
on. To try an idea, add an option to `addon()` in `aplgen.py` and run it with
`./run.sh try`.

**Limits:** WoWSims runs the first usable line of a priority list; the addon shows the
line that becomes usable soonest. That's the same thing for a player who presses the
icon as soon as it's ready. With several targets the DoTs go on one target only, in
both. Hyperspeed Accelerators (engineering gloves) are used on cooldown by every
rotation here; WoWSims' own save them for a Lunar Eclipse, which is worth about 0.5%.
