# Feral rotations vs WoWSims

Compares the addon's Feral cat and bear tank priorities with WoWSims WotLK's
rotations, using WoWSims' damage and threat model. Our priority is translated into a
WoWSims rotation (APL) by `aplgen.py`, so each change can be tried in the sim
before it goes into `RotationHelper/APLs/Druid_Feral.lua`.

```
./setup.sh   # once: Go, protoc and WoWSims into ~/.cache/rotationhelper-wowsims (~1 minute)
WOWSIMS_DIR=~/projects/wowsims-rebuffed ./setup.sh   # also build on Whitemane's fork of WoWSims
./run.sh     # cat: WoWSims' rotation vs the addon before and after tuning, 10,000 fights
./run.sh -gear p3 -dur 90     # other gear / fight length
./run.sh pack -gear p2        # cat on 3 to 8 enemies
./run.sh bear                 # bear tank threat, 1 and 3 targets
./run.sh bear -whitemane=false   # with stock WotLK threat values
```

**Whitemane's fork** of WoWSims has what Whitemane changed for cats: Ferocious Bite's 5% more
damage, Embersoul (finishers give back 4 energy per combo point) and the upgraded items in its
gear sets (`p2`, `p2_4set` and `p3` carry Embersoul). With `WOWSIMS_DIR` set, `setup.sh` builds
the tool on that checkout as `feralcmp-wm` without writing anything into it (the tool's file is
overlaid at build time), and `run.sh` then uses it for the cat. The bear runs stay on the
upstream checkout, where `whitemane-threat.patch` applies.

**Whitemane threat:** `whitemane-threat.patch` (applied by `setup.sh`) adds
Whitemane Frostmourne's bear changes to WoWSims behind `-whitemane` (on by default):
Bear Form threat ×1.65/1.45 (their 45% → 65%), Swipe (Bear) threat multiplier 1.65,
Faerie Fire (Feral) bonus threat +10%. For bears the tool prints threat per second,
and on several targets the lowest target's share (what matters for holding a pack).
WoWSims' default boss barely hits in this setup, so damage taken isn't compared.

`feralcmp` options: `-spec` (`cat` or `tank`), `-targets`, `-whitemane`, `-gear` (a gear set of the
checkout by name: `preraid`, `p1` to `p4`, on the fork also `p2_4set`; or a gear set JSON file),
`-mainhand` (another weapon by item ID, e.g. `128858` for Embersoul), `-talents`, `-front` (cat in
front of the target: no Shred), `-dur` and `-var` (fight length and its +/- in seconds), `-glyphs`
(`ooc,shred,rip,berserk,savageroar,maul,survivalinstincts,frenziedregen`, three of them; cat
default `ooc,shred,rip`, tank `maul,survivalinstincts,frenziedregen`), `-self=false` (someone else
keeps up Mangle, Faerie Fire and the attack power debuff), `-detail` (each ability's share of the
damage), `-iters`, `-seed`. Every rotation runs with the same seed, so the differences between
them are more precise than the +/- shown.

To try an idea, add an option to `addon()` (cat) or `bear()` in `aplgen.py`, add a variant with it
to `run.sh`, and compare. The setup: a Tauren with the WoWSims standard talents (cat or tank), P1 gear,
full raid buffs, 100 ms latency, no consumables. `run.sh` compares over fights of 2 to 5 minutes
(`-dur 210 -var 90`): at one fixed length, differences of 1% have reversed at another.
`addon()`'s options cover the one-target priority, the 3+ enemies list (`aoe_*`), the Omen
glyph (`glyph`), "not behind the target" (`front`) and a pre-pull Berserk; its defaults are the
rotation as it was before any tuning, and `run.sh` holds the option sets of each later version.

**Limits:** WoWSims runs the first usable line of a priority list; the addon shows
the line that becomes usable soonest. That's the same thing for a player who presses
the icon as soon as it's ready, but conditions are checked at slightly different
moments. The Glyph of Omen of Clarity in WoWSims (WotLK Classic, spell 206580) has
the effect Whitemane describes for its glyph.
