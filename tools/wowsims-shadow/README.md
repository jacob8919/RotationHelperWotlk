# Shadow Priest rotations vs WoWSims

Compares the addon's Shadow Priest priority with WoWSims WotLK's rotation, using WoWSims'
damage model. Our priority is translated into a WoWSims rotation (APL) by `aplgen.py`,
so each change can be tried in the sim before it goes into
`RotationHelper/APLs/Priest_Shadow.lua`.

```
../wowsims-feral/setup.sh   # once: Go, protoc and WoWSims into ~/.cache/rotationhelper-wowsims
./setup.sh                  # builds shadowcmp on that checkout
./run.sh                    # one target: WoWSims' rotation, the addon before and after tuning
./run.sh -lust=false -dur 300 -var 30    # other fights
./run.sh aoe                # 3 to 8 targets, the addon before and after
./run.sh try '{"dp_now": {"dp": 0}, "no_mb": {"mb": false}}'   # ideas, on top of the addon's rotation
./run.sh try '{"swp_too": {"aoe_dots": {"vt": 5, "dp": 5, "swp": 9}}}' 5 -dur 45 -var 20   # with 5 targets
```

**Whitemane:** `WOWSIMS_DIR=~/path/to/whitemanes-wowsims ./setup.sh` builds on Whitemane's
fork of WoWSims instead (nothing is written into that checkout). There, Shadow Word:
Pain ticks faster with haste with the Glyph of Shadow Word: Pain or the Glyph of Quick
Pain (`-glyphs shadow,mindflay,quickpain`). The numbers in `docs/WHITEMANE.md` section 12
are from that fork.

`shadowcmp` options: `-gear` (`p1` to `p4`, or a WoWSims gear set JSON; `preraid` has an
item the database lacks), `-targets`, `-dur` and `-var` (fight length and its +/- in
seconds), `-lust=false`, `-glyphs` (three of `shadow,mindflay,swp,quickpain,dispersion,swd`),
`-clip` (ms between cutting Mind Flay and the next cast, 100), `-talents`, `-iters`,
`-seed`. Every rotation runs with the same seed, so the differences between them are
more precise than the +/- shown. `run.sh` takes `GEARS="p1 p4"` and `ITERS=2000`.

The setup: an Undead with WoWSims' standard Shadow talents and glyphs (Shadow, Mind
Flay, Shadow Word: Pain), full raid buffs with Bloodlust at the pull, flask, food, a
Wild Magic potion before the pull and a Speed potion after a minute, fights of 2 to 5
minutes. Every rotation gets the same pull: Vampiric Touch cast so that it lands as the
fight starts (the addon doesn't suggest that; it's worth 10 to 50 dps).

To try an idea, add an option to `addon()` in `aplgen.py` and run it with `./run.sh try`.
Compare over a range of fight lengths (the default): with one fixed length, whichever
rotation happens to end on a fresh DoT looks 1% better than it is.

**Limits:** WoWSims runs the first usable line of a priority list; the addon shows the
line that becomes usable soonest. That's the same thing for a player who presses the
icon as soon as it's ready, but conditions are checked at slightly different moments.
Both cut Mind Flay and Mind Sear only at a tick. With several targets the DoTs go on
one target (the addon's main icon is about your target); WoWSims' own multi-target
rotations put Vampiric Touch on every target, which does more than either.
