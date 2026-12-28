# Handoff: RotationHelper changes for Whitemane Frostmourne (Feral Druid, AoE, dual display, bear)

## Context

- **Addon:** RotationHelper, a Hekili-style rotation helper for the WoW 3.3.5a (WotLK) client.
  Upstream: https://github.com/rynosuki/RotationHelperWotlk
- **Base commit:** `b25aa650e84fb177483967372c289e3bc84ec9b6` (2026-09-29). The changes below are
  committed on top of it in the fork https://github.com/jacob8919/RotationHelperWotlk.
- **Server:** Whitemane's **Frostmourne** realm (WotLK, progressive). Its class changes are listed in
  "Frostmourne Beta Class Changes" (2026-08-22): https://whitemane.gg/en/news/beta-class-changes
  Whitemane says these are beta changes and not final.
- **User:** plays Feral Druid; previously used Hekili on retail/Classic and wanted the same experience
  on 3.3.5a. Their requests, in order:
  1. Support Whitemane's new **Glyph of Omen of Clarity** in the Feral rotation.
  2. A **Feral AoE** priority.
  3. A **second display that always shows the AoE suggestion** next to the single-target one (Hekili's
     "dual display").
  4. **Separate size settings** for that AoE display.
  5. A **bear tanking** rotation, single target and AoE.
- **Delivered as:** `RotationHelper-feral-bear-v3.zip` (the `RotationHelper` addon folder, to unzip into
  `Interface\AddOns`). Earlier zips (`-feral-glyph`, `-feral-aoe-dual`, `-feral-aoe-dual-v2`) are
  superseded by v3.

> **Nothing here has been run in the real game client.** Everything was verified with the repo's
> offline test suite (a mocked WoW API in `tests/wowmock.lua`) plus a compile check of every Lua file.
> The first thing to do with user feedback is to compare in-game suggestions against these notes.

## Note on the README

The upstream README says only Death Knight is supported. That's stale: the repo has rotations (APLs) for
most classes, including a Feral cat rotation. An early answer to the user repeated the README's claim and
was corrected once the code was inspected.

---

## 1. Glyph of Omen of Clarity (Whitemane custom glyph)

**Server change:** new major glyph. With the Omen of Clarity talent, casting Faerie Fire (Feral) always
procs Clearcasting (not on players or their pets).

**Decisions**
- **No spell ID needed.** `Engine/Spec.lua` reads glyphs by name (`GetGlyphSocketInfo` → `GetSpellInfo` →
  snake_case, minus `glyph_of_`), so the custom glyph shows up automatically as
  `glyph.omen_of_clarity`. Its real spell ID on Whitemane is unknown; tests use a fake ID (999001) with
  the right name.
- **Prediction:** `faerie_fire_feral.apply` (in `Classes/Druid.lua`) now also applies the `clearcasting`
  buff (15s) when the glyph and the `omen_of_clarity` talent are both present, so predicted queues show the
  free ability that follows.
- **Rotation (cat):**
  - Spend Clearcasting on Shred right away (Mangle if the "Not behind the target" option is on), after
    Savage Roar/Rip upkeep but before Rake. That frees Faerie Fire's 6s cooldown to proc it again.
  - Faerie Fire on cooldown when Clearcasting isn't up and energy < 90, so it doesn't cap energy.
  - All new lines are gated on `glyph.omen_of_clarity.enabled`, so **without the glyph the cat
    rotation is unchanged**.
- **Simulator result (180s, 2 runs):** about 17 → 24 Shreds per minute with the glyph, Faerie Fire about
  9.7 per minute. Treat this as directional only, since the sim's Omen proc model is approximate.

## 2. Feral (cat) AoE priority

**Decisions**
- New ability `swipe_cat` (spell 62078, 50 energy − Ferocity; no combo point).
- `actions+=/run_action_list,name=aoe,if=active_enemies>=3`, placed right after Tiger's Fury. On trash
  packs, single-target debuffs (FF, Mangle, Rip) aren't worth it.
- `aoe` list: keep Savage Roar up (it also buffs Swipe), using Mangle to get the point if needed;
  Clearcasting → Swipe; Faerie Fire for Clearcasting with the glyph; Swipe.
- The 3+ threshold matches the addon's existing convention (`Targets:ActiveEnemies` and the other specs'
  AoE lists).
- Sim on 5 targets: 15+ Swipes per minute, no Shreds.

## 3. Dual display (Hekili-style single target + AoE)

The addon already had AoE switching (one display; mode auto/single/aoe via the status chip, `/rh aoe`
or a keybind). The user wanted Hekili's dual display, with both visible at once.

**Behavior**
- `display.dualDisplay` (default **off**). Toggle it with `/rh dual`, the Display options checkbox, or the
  new "Toggle Dual Display" keybind.
- When it's on, the **main display is forced to single target** (`State:Reset` passes `"single"` to
  `Targets:ActiveEnemies`), whatever `toggles.aoeMode` says, and the status chip shows "ST". This copies
  Hekili, where Primary is single target and AOE is AoE.
- A **second display** (`UI/AoEDisplay.lua`, frame `RotationHelperAoEDisplay`, tagged "AoE") always shows
  the AoE prediction: the real enemy count when 3 or more, otherwise 3 (`ActiveEnemies(..., "aoe", ...)`).
- It follows the same show/hide rules as the main display (unlocked preview, test mode, hide out of
  combat, active).

**Implementation decisions**
- `Recommender:Predict(count, trace, enemies)`: the optional `enemies` argument overrides
  `v.activeEnemies` on the virtual state and writes to a **separate pool** (`aoeRecommendations` /
  `aoeEntries`), so the main tables aren't overwritten. The DK rune prediction (`predictedRunes`) is only
  updated by the main pass. `Recommender:Update` runs the AoE pass only when dual display is on and stores
  it in `RH.aoeRecommendations`, which the error-reset clears as well.
- The second display is a **separate module** instead of a refactor of `UI/Display.lua` (833 lines with
  many extras: cast slot, procs, waste/threat borders, mouse mode). It reuses `Display.CreateButton`,
  `Display.SetButtonSize` and `Display:UpdateButton`, which gives it keybind text, range tint, the
  cooldown swipe and the hold label. **Not included on the AoE display:** status chips, cast slot, proc
  glow/badge, in-range alternative, waste/threat borders, timeline layout, the press flash (it only
  animates on `Display.buttons[1]`) and the extras (rune bar, cooldown strip).
  - Possible follow-up: proc glow on the AoE icons (`Display:UpdateProcs` is tied to `self.buttons`).
- A spec without an AoE list just shows the same priority on both displays. That's harmless.

## 4. Separate AoE display sizing

- New profile keys: `display.aoeScale` (1.0), `aoeIconSize` (50), `aoeQueueScale` (0.8), `aoeNumIcons`
  (4), and `aoePoint` (`CENTER`, 0, −240) for its position. Each falls back to the main value if nil.
- Options: an "AoE display (dual display)" section under Layout, hidden unless dual display is on.
- Commands: `/rh aoescale <0.5-3>`, `/rh aoeicons <1-5>`. "Reset position" resets both displays.
- **Spacing, queue direction and colors stay shared** on purpose, to keep the options short. They're easy
  to split later in the same way.
- The AoE prediction count uses `aoeNumIcons`.

## 5. Bear tanking (single target + AoE)

**Key decision: one rotation that switches on form, not a separate spec or profile.** Bear and cat are
the same talent spec (`feral_combat`), and the addon picks rotations per spec. So the main list starts
with `run_action_list,name=bear,if=buff.bear_form.up`. Shifting switches the suggestions with nothing to
configure, and it works with the dual display, which shows bear ST and bear AoE together. The rotation is
renamed **"Feral cat & bear (default)"**. Users with a saved custom Feral APL keep theirs, which has no
bear section.

**Engine changes needed**
- **Form-aware GCD:** `classData.baseGcd` may now be a function `(state, spec)`, supported in both
  `Engine/Cooldowns.lua` and `Engine/Sim.lua`. Druid returns 1.5 in Bear Form, 1.0 for Feral otherwise
  (cat), and nil for casters, which keeps the existing hasted-GCD path. The real GCD read from the client
  while one is running still takes priority.
- **Rage:** `classData.rageIncome = 10` for Druids. The engine already reads rage per form
  (`UnitPowerType`) and learns income during combat, the same way it does for Warriors.
- Cat Form/precombat no longer push a bear into Cat Form (`!buff.bear_form.up` guards).

**Abilities added** (`Classes/Druid.lua`, top ranks for 3.3.5a)

| key | spell ID | notes |
|---|---|---|
| `bear_form` | 9634 | aura matches Dire Bear Form 9634 or Bear Form 5487 |
| `mangle_bear` | 48564 | 20 rage − Ferocity; cooldown 6 − 0.5 × Improved Mangle; Berserk resets its cooldown in prediction (see below) |
| `lacerate` | 48568 | 15 rage − Shredding Attacks; adds a stack, max 5, 15s |
| `swipe_bear` | 48562 | 20 rage − Ferocity |
| `maul` | 48480 | next swing, off the GCD, 15 rage − Ferocity; not suggested again while queued (existing `nextSwing` handling) |
| `demoralizing_roar` | 48560 | 10 rage; the aura also counts a Warrior's Demoralizing Shout 47437 (`anySource`) |
| `enrage` | 5229 | off the GCD, cooldown 60, +20 rage |
| `survival_instincts` | 61336 | off the GCD, cooldown 180 (added to `majorCooldowns`) |
| `barkskin` | 22812 | off the GCD, cooldown 60 |
| `frenzied_regeneration` | 22842 | defined but not used by the rotation |

- **Berserk + Mangle:** the engine's `ignoreCooldownWith` consumes a buff stack, which would wrongly
  remove Berserk, so it wasn't used. `mangle_bear.apply` instead resets its own cooldown when Berserk is
  up. In game, the client's real cooldown is read anyway.

**Priority** (`APLs/Druid_Feral.lua`, lists `bear` and `bear_aoe`)
- `bear`: Berserk (CD toggle) → Enrage when rage < `enrage_rage` → Survival Instincts < 30% HP /
  Barkskin < 50% HP (option `defensives`) → trinkets (CD toggle) → **Maul when rage ≥ `maul_rage`** (off
  the GCD, shown alongside) → AoE list at 3+ enemies → Mangle → Faerie Fire (Feral) on cooldown →
  Demoralizing Roar if missing (option `demo_roar`) → Lacerate if < 5 stacks or < 4s left → Swipe when
  rage ≥ `swipe_rage` → Lacerate.
- `bear_aoe`: Mangle during Berserk (3 targets, no cooldown) → Swipe → Demoralizing Roar → Mangle → Faerie
  Fire → Lacerate.
- **Why Swipe leads AoE and FF is on cooldown:** Whitemane raised Swipe (Bear)'s threat multiplier from
  1.5 to 1.65, Faerie Fire (Feral) bear threat by 10%, and the Bear Form threat bonus from 45% to 65%.
  (Frenzied Regeneration was also changed to 1% HP per rage in PvE only. It isn't in the rotation.)
- **Rotation options** (Feral): `maul_rage` 40, `swipe_rage` 40, `enrage_rage` 20 (0 never suggests it),
  `demo_roar` on, `defensives` on. The existing `not_behind` option is cat only.
- **Not covered:** no bear sim profile (`simPower` is per spec and Feral's is energy), so bear is checked
  by queue tests, not sim numbers. Threat-based choices (for example Maul vs Swipe with a co-tank) and
  Frenzied Regeneration usage were left out.


## 6. Fix (2026-10-10): blank display / recharging trinket at 5 combo points (cat)

**Reported in game:** (1) near the end of a mob with 5 combo points, the whole display went blank;
(2) on a dungeon boss, right after popping trinkets, the trinket was suggested again while on cooldown,
with Mangle after it.

**Cause (one bug, both symptoms):** the runner checks a line's condition at the moment the ability
becomes usable, not later. At 5 points with Rip/Savage Roar too short to Bite (< 8s) but not due (> 2s),
or on a mob dying too soon for Rip (Rip needs `time_to_die>10`, Bite needed Rip up), no cat line matched:
`shred,if=energy>80` is checked when Shred becomes affordable (~42 energy), so it never fired. With
nothing usable, the display was blank on trash; on bosses (CDs on) the unconditional `trinket1` line
won with a ~115s wait, followed by Mangle once the virtual debuff had expired by then. The gap existed in
the original upstream cat rotation too.

**Fix (`APLs/Druid_Feral.lua` only):**
- `ferocious_bite,if=combo_points=5&target.time_to_die<=10` right after the Rip line.
- At the end of the main list, a pooling block at 5 points: `variable pool` = min(Rip − 2s, Savage Roar −
  2s, `energy.time_to_80`), then `wait,sec=variable.pool`, then Savage Roar / Rip (`remains<2.1`, for
  float rounding at the wait's end) and Shred/Mangle at `energy>=75`. It replaces the old
  `shred/mangle_cat,if=energy>80` lines. The display now shows the next finisher counting down (or Shred
  when energy is about to cap) instead of going blank.

**Tests:** `tests/test_feral_gaps.lua`, registered after `test_feral` in `tests/run.lua`. It includes a sweep over combo points, energy,
Rip/Roar timers, time to die and the not-behind option, with a recharging trinket. It fails 6 checks on
the old rotation and all pass on the new one. Full suite: 590 passed, 1 failed (the known `test_fury`
rounding failure). Run this time with the upstream tests at the base commit plus mock spell entries for
the bear/Swipe IDs, using lupa in a uv venv.


## 7. DPS tuning with WoWSims (2026-10-11)

**Method:** the addon's cat priority was translated into a WoWSims WotLK rotation and simulated
against WoWSims' expert feral rotation (`tools/wowsims-feral/`). WoWSims already models this glyph:
WotLK Classic added a Glyph of Omen of Clarity (spell 206580) with the effect Whitemane describes.
Setup: P1 gear, the WoWSims standard talents, OoC + Shred + Rip glyphs, full raid buffs, the druid
keeping up Mangle and Faerie Fire, 3 minute fights, 10,000 fights per rotation, same seed. WoWSims'
pre-pull Clearcasting and Berserk were removed for a fair comparison.

| Rotation | DPS |
|---|---|
| WoWSims expert rotation | 7,666 |
| Addon before tuning | 7,486 (−2.3%) |
| **Addon after tuning** | **7,599 (−0.9%)**, +1.5% over before |

The gain held at +1.1% to +1.6% with pre-raid and P3 gear, 90 second and 5 minute fights, without
Glyph of Shred, without the Omen glyph, and with Mangle/Faerie Fire from someone else. (The Omen glyph
itself is worth about +15% DPS.)

**Changes kept** (each tested alone, then together):
- Ferocious Bite at 5 points when Rip and Savage Roar have over **5s** left (was 8s): +43.
- Rake only **once it's off** (was under 1s left): +33.
- At 5 points, **refresh Savage Roar early** when it would run out within 4s of Rip (Rip ≤ 10s
  left), so the new 34s Roar lasts past the next Rip: +25.
- With the glyph, **hold Shred/Rake for Faerie Fire** coming off cooldown in under 0.5s (energy
  under 80, no Clearcasting): +10.
- While pooling at 5 points, Shred from **70** energy (was 80): +9. Glyph Faerie Fire below **87**
  energy (was 90): +4.

**Tried and rejected:** Rip or Roar only after they fall off (−26 to −46); not spending Clearcasting
on Shred first (−62); no Bite with Clearcasting or above 67 energy (−82); Berserk on cooldown
instead of with Tiger's Fury (−16); holding Shred to save energy for Rake (−22); Tiger's Fury at 20
or 40 energy (no change); Bite energy caps (no gain).

**What's left (~1%):** WoWSims plans energy around every upcoming refresh at once and projects
Rip's length with Glyph of Shred extensions. That's hard to express as a priority list.


## 8. Bear tank tuning with WoWSims (2026-10-11)

**Method:** the bear lists were translated into WoWSims rotations and compared on threat per second
(TPS), with WoWSims' tank talents, P1 tank gear and glyphs (Maul, Survival Instincts, Frenzied
Regeneration), the druid keeping up its own Mangle, Faerie Fire and Demoralizing Roar, 3 minute fights.
WoWSims was patched with Whitemane's threat changes (`tools/wowsims-feral/whitemane-threat.patch`):
Bear Form ×1.65/1.45, Swipe (Bear) ×1.65 (WoWSims had 1.0; Whitemane says it was 1.5), Faerie Fire
(Feral) bonus threat 632 → 695. On several targets the measure is the **lowest** target's threat.

| Rotation | 1 target | 3 targets, lowest mob | 5 targets, lowest mob |
|---|---|---|---|
| WoWSims tank rotation | 6,230 | 204 (single-target only) | 391 |
| Addon before | 6,061 | 1,592 | 1,543 |
| **Addon after** | **6,249 (+3.1%)** | **1,763 (+10.7%)** | **1,709 (+10.8%)** |

Single target also: P3 gear +1.4%, stock WotLK threat +4.6%, 90s fights +3.2%; ahead of WoWSims'
rotation in each. (Whitemane's changes add ~15% single-target threat and ~80% Swipe AoE threat.)

**Changes kept:**
- **Wait for Mangle** when it's under 1s away instead of filling with Lacerate: +151 alone.
- **Wait for Faerie Fire** under 1.5s away before a filler Lacerate: +116 alone.
- **Maul from 25 rage** on 1–2 targets (was 40; option `maul_rage`); **40 on 3+** (new option
  `aoe_maul_rage`), where Swipe needs the rage.
- **AoE: Swipe on every GCD** — the "Mangle in Berserk" line was dropped (it cost the lowest mob 5–11%).

**Tried and not kept:** Faerie Fire above Mangle, Enrage on cooldown, Swipe from 25 rage (≤ +8 once
the above were in); refreshing Lacerate earlier (8s, or at 1.5s on top), Swipe above Lacerate, Maul at
50+ or Swipe at 60 (worse); Mangle or Demoralizing Roar first in AoE (worse for the lowest mob).

---

## 9. The Hekili look (2026-10-16)

The user asked for the display to look like Hekili "end to end": the icons, the cooldowns over
them, the whole feel. Hekili's UI.lua/Options.lua (the Cataclysm port at
`J:\reformat 9-5-24\wow\Interface\AddOns\Hekili`) and the user's own saved Hekili settings
(`WTF\Account\...\SavedVariables\Hekili.lua`: Primary 32px with a 30px queue 1px apart, AOE
display at +91,-140 in reactive mode, Cooldowns/Interrupts/Defensives displays) were the reference.

**What was built (UI/):**

- `Display.lua` rewritten around Hekili's button: the icon fills the button, a border frame sits
  outside it one frame level lower (1px black by default, class color optional), the texture is
  zoomed 30%, corner texts in Arial Narrow 12 outlined (keybind top right at (1,-1), delay top
  left, enemy count bottom right, caption bottom). Queued icons show their spell's **real**
  cooldown (GCD included, `GetSpellCooldown`); the main icon's swipe runs from the real
  cooldown/cast/GCD start to the predicted press time (Hekili's "extend"). Delay text/dot only when
  the wait is beyond that (`Moment`). Out of range = desaturated + red, unusable = grey
  (`IsUsableSpell`'s notEnoughMana too). `ButtonHilight-Square` while `IsCurrentSpell`.
  Enemy count follows Hekili's rules (1 in single mode, red/blue when forced).
- `Glow.lua`: Hekili's three glow styles for 3.3.5 (LibCustomGlow needs retail frame pools and
  mask textures): the autocast shine (4 rings x 4 sparkles from `UI-ItemSockets`, period 8s), a
  pixel glow (8 lines, own perimeter math, 2 textures per line instead of masks), and the game's
  own `ActionBarButtonSpellActivationAlert` (only shown/hidden, never animated out, so the frame
  never lands in Blizzard's overlay pool; a static ring stands in where the template is missing).
- `Mover.lua`: the unlocked look, a black 80% box with a class-colored 1px border and the display
  name in 18pt outlined text; drag moves, right-click opens the Display tab; grey border for a
  display that's off. `Display.Perimeter` picks the outermost buttons from the layout.
- `Notify.lua`: "Cooldowns: ON" etc. in gold Arial Narrow 20 at screen center, fading over 3s
  (`ns.Notify`). Chat still gets the message (tests and logs rely on it).
- `Interrupt.lua` is now its own movable display ("Interrupts", default -55,-225);
  `CooldownDisplay.lua` is new ("Cooldowns", default 0,-280): with `display.separateCooldowns`,
  `Recommender:Update` runs the main prediction with both cooldown toggles off and a second run
  with them on, and `RH.cooldownRecommendation` is the first `majorCooldowns` entry of that run.
- `AoEDisplay.lua`: `reactiveAoE` (Hekili's reactive mode) hides it below 3 enemies;
  `RH.detectedEnemies` (the count before the AoE mode's say) is set by the Recommender for the
  corner counts.
- Presets (`Display.PRESETS`, `/rh preset`, two buttons in the options): `hekili` (stock: 50px,
  5px gap, 3 icons, Hekili's positions) and `grambam` (the user's compact sizes/positions, dual
  display reactive). Values stay editable; `display.preset` remembers the last one for "Reset
  positions".
- Defaults are the stock Hekili look; our extras (status line, cast slot, proc badge, press
  flash, hold caption, in-range alternative, waste/threat borders, rune bar, cooldown strip,
  timeline) are kept as options, **off by default**. `queueScale` became `queueSize` (pixels),
  `noResources` default is Hekili's grey, `outOfRange` pure red.

**Not ported:** SpellFlash (flashing the action bar buttons; off by default in Hekili and a large
library), Masque support, Hekili's "captions" from the APL (our caption slot carries the hold
word), the per-element font pickers (one font size for all corners).

**Test harness notes:** `wowmock.lua`'s `geterrorhandler` now records and prints errors raised
inside Ace callbacks (module `OnEnable`, messages) instead of raising from the handler, which
`xpcall` silently swallowed; `testlib.newAddon` fails if loading raised any. It also sets
`numIcons = 4` after loading because the spec tests read four predictions (the default is 3).
That surfaced a fixture bug in `test_affliction.lua` (a string damage amount), fixed.

## 10. Tiger's Fury (2026-10-17)

**Reported in game:** the cat rotation never suggested Tiger's Fury (60 energy with King of the Jungle 3/3).

**Causes:** the line was `tigers_fury,if=toggle.short_cooldowns&energy<30`, so it vanished whenever the
cooldown toggle was off, and also whenever the separate cooldowns display was on (its main-display run
turns both cooldown flags off). Tiger's Fury is a 30 second energy button, not a cooldown to save, and
Hekili's Wrath feral list has it unconditional too. The prediction also didn't know that Tiger's Fury
can't be used while Berserk is up.

**WoWSims** (`tools/wowsims-feral/run.sh tf`, same setup as section 7, 10,000 fights each):

| Tiger's Fury rule | DPS |
|---|---|
| never (what the toggle-off display amounted to) | 6,996 (−7.9%) |
| below 20 energy | 7,594 |
| below 30 (the old line, toggle on) | 7,599 |
| **below 40** | **7,600** |
| below 40, below 30 with Clearcasting | 7,599 |
| below 30, below 15 with Clearcasting (Hekili's line) | 7,598 |
| below 50 | 7,596 |

The threshold barely matters (+/− 2.3 is the noise); using it at all is worth about 8%. WoWSims'
expert rotation uses it when the 60 energy won't cap by the time the GCD is over (`40 − 10 × GCD left`,
10 lower with Clearcasting since the next ability is free), never during Berserk, and that's the rule
now, checked off the GCD so the icon appears the moment the energy allows.

**Changes:**
- `APLs/Druid_Feral.lua`: `tigers_fury,if=energy<40-10*gcd.remains-10*buff.clearcasting.up`, no toggle.
- `Classes/Druid.lua`: `blockedBy = "berserk"` on Tiger's Fury; new ability field in
  `Engine/Abilities.lua` (`ReadyAt` waits for the buff to end, `limitedBy` = the aura key), shown as a
  "BERSERK" hold caption and "waiting on Berserk to end" in the tooltip.
- Berserk's rule is unchanged (right after a Tiger's Fury, or when it won't be back during Berserk).
- `tools/wowsims-feral/aplgen.py`: `tf_energy` (None = never), `tf_cc`, `tf_berserk_block` options;
  `run.sh tf` runs the table above.

**Tests:** `tests/test_feral.lua` (thresholds with and without a running GCD, Clearcasting, toggle off and
separate cooldowns display, blocked during Berserk, Berserk after Tiger's Fury); the gap tests put Tiger's
Fury on cooldown since at 30 energy it now comes first. 648 passed, 1 failed (the known `test_fury` rounding; the
garbage-count test in `test_perf` sits at its limit under lupa and passes on its own).


## 11. Protection Paladin (2026-12-26)

**Asked for:** a Protection Paladin rotation; the addon had none (`protection = false`).

**Whitemane:** the Frostmourne class post has no Protection changes. Paladins got Glyph of Reckoning
(Hand of Reckoning stops taunting and can damage untauntable targets), seal DoTs from Crusader Strike
and Divine Storm, and a Divine Storm reset on Fanaticism: none of it touches the tank rotation. Hand
of Reckoning only does damage to a target that isn't on you, so it's left out.

**Reference:** WoWSims' Protection Paladin rotation (`ui/protection_paladin/apls/default.apl.json`,
the same in Whitemane's fork): Shield of Righteousness when the Hammer is at most 3 seconds away and
the other way round, Hammer of Wrath, a short wait for a 6 that's about to be ready, then Consecration,
Holy Shield, Judgement.

**What's in `APLs/Paladin_Protection.lua`** (one list for one and several targets):
- **The 6s:** each only when the other is at most 3.2 seconds away (3 plus room for a shorter spell
  GCD). On 3+ enemies the Hammer goes first when both are ready.
- **Waiting for a 6:** the addon recommends what's usable *soonest*, and the 6s come off cooldown
  exactly when the GCD ends, so with the latency lookahead (the GCD shown ending up to 0.4 seconds
  early) a 9 would always get in front. Two `wait` lines hold the GCD for a 6 that's due within 0.5
  seconds of the GCD ending, if it's that 6's turn. WoWSims waits 0.35 seconds for the same reason.
- **The 9s:** Holy Shield when it has under 3 seconds left (it never drops) > Divine Plea when it's
  not up (after the first 8 seconds of a fight, or below 50% mana) > Sacred Shield (setting, off) >
  Hammer of Wrath below 20% > Consecration (on 1-2 enemies only above the `consecration_mana`
  setting, 20%) > Holy Shield > on 3+ enemies Holy Wrath (undead, demons) and Avenger's Shield
  (not with its glyph) > Judgement.
- **Fillers** when nothing is ready (Judgement without Improved Judgements, low level): Avenger's
  Shield, Holy Wrath, either 6.
- **Around it:** Righteous Fury (setting) and a seal when missing; Avenger's Shield in the first 2
  seconds and out of combat (the pull); Avenging Wrath with the CD toggle (setting, on); trinkets;
  Divine Protection below 35% health (setting; 0 = never), off the GCD. With a pull timer: Sacred
  Shield, Holy Shield at 3 seconds, Divine Plea and a potion at the pull.

**Class data** (`Classes/Paladin.lua`): `shield_of_righteousness` 61411, `hammer_of_the_righteous`
53595, `holy_shield` 48952, `avengers_shield` 48827, `righteous_fury` 25780, `sacred_shield` 53601,
`divine_protection` 498 (cooldown with Sacred Duty; `blockedBy = "forbearance"`), aura `forbearance`
25771 (`onPlayer`, so `hasPlayerDebuffs`). Divine Plea's predicted buff lasts with Guarded by the
Light. `simPower` is per spec now (Protection: 10,000 mana, 280 a second).

**Offline simulator** (`lua tests/sim.lua protection`): 100% of the time casting on 1 and 4 enemies,
both 6s about 10 a minute, each 9 about 6.6 a minute.

**Not done:** no WoWSims threat comparison (the rotation follows WoWSims' own, so there was little
to tune); the spell GCD shortened by haste is only known while it runs (the queue past the next
icon assumes 1.5 seconds); the 30 second lockout between Avenging Wrath and Divine Protection isn't
read; nothing checks that a shield is equipped. **Nothing was run in the game client.**

**Tests:** `tests/test_protection.lua` (20). Removing the wait lines, the 3.2 second rule, the Holy
Shield upkeep line or the Forbearance block each fails a test.

## 12. Shadow Priest tuning with WoWSims (2026-12-26)

**Asked for:** go over the Shadow Priest rotation and see if it can be improved.

**Whitemane:** the Frostmourne class post has one Priest change, the Glyph of Quick Pain (Shadow
Word: Pain ticks faster with haste and lasts that much shorter). Whitemane's fork of WoWSims models
it (and gives the Glyph of Shadow Word: Pain the same effect). Mind Flay still refreshes the DoT, so
the rotation doesn't change for it. All numbers below are from that fork.

**How:** `tools/wowsims-shadow/` translates the addon's priority into a WoWSims rotation, one option
per rule, and runs it against the original with the same gear, buffs and seed (10,000 fights of 2 to
5 minutes, WoWSims' P1 to P4 gear sets, Bloodlust at the pull).

**Changed** (`APLs/Priest_Shadow.lua`):

1. **Vampiric Touch is recast later:** when it has at most its cast time left (`remains<=cast_time`),
   so the new one lands as the old one ends. It was cast up to a second earlier ("a tick of slack"),
   but a recast restarts the DoT's tick timer, so landing early throws away most of the old one's
   last tick, and means more Vampiric Touch casts a minute (5.9 → 5.4) in place of Mind Flay.
   Landing a little late costs far less.
2. **Shadowfiend on cooldown** with the CD toggle (first in the cooldowns list; not on a target with
   under 15 seconds to live), instead of only below 50% mana: it's damage, the first one catches
   Bloodlust, and a fight over 5 minutes gets two. New setting `shadowfiend` (on); off, or with the
   CD toggle off, it's still used below 50% mana.
3. **Several enemies:** Mind Sear from **3** enemies (was 4; the forced AoE mode counts as 3, so it
   did nothing for Shadow before). The target keeps Vampiric Touch and Devouring Plague up to 5
   enemies and Shadow Word: Pain up to 4 (nothing refreshes it without Mind Flay); from 6 it's Mind
   Sear alone. The list had no Devouring Plague before. Mind Sear is now cut after a tick for a DoT,
   like Mind Flay (`ticks = 5` in `Classes/Priest.lua`). Shadow Word: Death while moving.

| DPS, one target | P1 | P2 | P3 | P4 |
|---|---|---|---|---|
| WoWSims' default rotation | 7850 | 9072 | 11007 | 15754 |
| Addon before | 7737 | 9121 | 10797 | 15086 |
| Only the Vampiric Touch change | 7899 | 9381 | 10824 | 15439 |
| Only the Shadowfiend change | 7936 | 9418 | 11065 | 15275 |
| **Addon now** | **8015 (+3.6%)** | **9560 (+4.8%)** | **11154 (+3.3%)** | **15632 (+3.6%)** |
| Without Bloodlust: before → now | 7394 → 7570 | 8762 → 8960 | 10269 → 10515 | 14398 → 14826 |

| DPS, several targets (P2 gear, fights of 25 to 65 s) | 3 | 4 | 5 | 6 | 8 |
|---|---|---|---|---|---|
| Addon before | 10420 | 14926 | 18981 | 23023 | 31104 |
| **Addon now** | **13195 (+27%)** | **16721 (+12%)** | **20758 (+9%)** | **24362 (+6%)** | **33554 (+8%)** |

(The +/- of each number is 2 to 5 dps on one target and 10 to 30 on several. Part of the multi-target
gain is the Shadowfiend change.)

**Tried and left as it was** (dps against the rotation with changes 1 and 2, P1 / P2 / P3 / P4,
3 minute fights):
- Devouring Plague only once it has run out (WoWSims' rule): +8 / −44 / −51 / +2. Its recast does
  damage of its own, so recasting during the last Mind Flay costs little.
- No Mind Blast (WoWSims' default has it switched off): −130 / −537 / −221 / +100. It only wins
  with the 4-piece Tier 10 bonus *and* Bloodlust (checked by switching the bonus off in the sim:
  −1.3% without it; with it +0.6% with Bloodlust, −0.5% without). Not worth a rule.
- Mind Blast above the DoTs: +9 / −7 / −105 / −16. Waiting 0.3 s for Mind Blast instead of starting
  a Mind Flay: −46 / −91 / −42 / −53.
- Waiting 0.1 s for Vampiric Touch to be due instead of starting a Mind Flay: +50 / 0 / 0 / +5, and
  −30 on P2 with slower reactions (250 ms). Not worth a `wait` line.
- Shadow Word: Pain only at 5 stacks of Shadow Weaving: under ±10 (by the time it's cast after
  Vampiric Touch, Devouring Plague and Mind Blast the stacks are there). Inner Focus before a Mind
  Flay: −8 / −4 (P1 / P2). Shadow Word: Death as a filler: +41 / −36 / −55 / −227.
- Shadowfiend after the DoTs instead of first: the same without Bloodlust, 80 to 200 lower with it.

**Tests** (`tests/test_shadow.lua`, 14): the Vampiric Touch timing (with haste), the Mind Flay cut
for it, Shadowfiend with the toggle / setting / mana / time to die, the list for 3, 4, 5 and 6
enemies, the Mind Sear cut, and a simulated fight on 3 enemies. Putting back the second of slack,
the mana-only Shadowfiend, the 4 enemy threshold, or removing Mind Sear's ticks each fails a test.

**Not done:**
- **Nothing was run in the game client.** The tick timer restart on a recast is how 3.3.5 works and
  how WoWSims models it; if Whitemane's server differs, change 1 is the one to check: Vampiric
  Touch should show up as its timer runs out, and the first tick after a recast should come a full
  tick later.
- No Vampiric Touch before the pull (cast at about 1.5 seconds on a pull timer, it's worth 10 to 50
  dps): the addon has no pre-cast of a damage spell yet.
- On several enemies the DoTs go on your target only. Vampiric Touch on every enemy that lives
  long enough does more (WoWSims' own multi-target rotations do that), but the addon only tracks
  DoTs on the target.
- On fights of 3 minutes and more against 4 enemies, WoWSims runs out of mana for part of the
  fight (6 to 11%) with this list. Shadowfiend below 50% mana and Dispersion below 10% are
  still there, but nothing saves mana ahead of time.
- The prediction refreshes Shadow Word: Pain when a Mind Flay *ends* (the game does it when it
  starts), and Shadow Weaving stacks aren't predicted. Neither changes what's shown.

## 13. Balance Druid tuning with WoWSims (2026-12-26)

**Asked for:** look over the Balance rotation for potential improvements.

**Whitemane:** the Frostmourne class post changes nothing for Balance (its only Balance item is the
cosmetic Glyph of Stars). Numbers below are from Whitemane's fork of WoWSims; stock WoWSims agrees
in direction (+1.4% in P1 gear, +2.1% in P4).

**How:** `tools/wowsims-balance/`, like section 12: the addon's priority as a WoWSims rotation, one
option per rule, 10,000 fights of 2 to 5 minutes, WoWSims' P1 to P4 gear, talents and glyphs.

**Where it stood:** the rotation was already within 1.3% of WoWSims' own in P1 to P3 gear (ahead in
P2) and 3% behind in P4. The Eclipse logic needed nothing.

**Changed:**

1. **Moonfire only when it pays** (`APLs/Druid_Balance.lua`). Keeping it up costs a cast every 15
   seconds. That's worth it with the **Glyph of Starfire** (Starfire keeps it going) or **2 pieces
   of Tier 9** (its ticks crit); without either, a Wrath or Starfire in its place does more. New
   setting `moonfire`: `auto` (that rule, the default), `always`, `never`. Moonfire while moving
   stays. Damage with Moonfire kept up, against without:

   | Glyphs (with Starfall) | P1 | P2 | P3 (Tier 9) | P4 |
   |---|---|---|---|---|
   | Focus + Insect Swarm | −137 | −56 | +420 | −307 |
   | Focus + Moonfire | −44 | +31 | +651 | −207 |
   | Starfire + Insect Swarm | +25 | +68 | +616 | −56 |
   | Starfire + Moonfire | +145 | +188 | +890 | +87 |

   The Glyph of Moonfire alone isn't enough, so it isn't part of the rule.
2. **The potion also in a Lunar Eclipse** with more than 8 seconds left (it was: with Bloodlust, or
   in the last 30 seconds). Every cast in a Lunar Eclipse is a Starfire, where a Potion of Speed
   does the most: +27 to +85 dps when the potion would otherwise wait for the end of the fight
   (nothing changes when it goes out with Bloodlust at the pull). With a Potion of Wild Magic the
   timing makes no difference (under 20 dps either way).
3. **Hurricane's enemy count is a setting**, `hurricane_enemies` (still 5). Hurricane does the same
   to every enemy whatever the gear, while the single-target rotation (with Starfall) grows with it,
   so the break-even moves: 4 enemies in P1 and P2 gear, 6 in P3, 7 in P4.

   | Hurricane against the single-target rotation (fights of 25 to 65 s) | 4 | 5 | 6 | 7 |
   |---|---|---|---|---|
   | P1 | +8% | +25% | +40% | +54% |
   | P2 | +2% | +18% | +34% | +48% |
   | P3 | −18% | −6% | +5% | +15% |
   | P4 | −26% | −15% | −4% | +5% |

| DPS, one target | P1 | P2 | P3 | P4 |
|---|---|---|---|---|
| WoWSims' rotations (best of its three) | 8860 | 9919 | 12759 | 16158 |
| Addon before | 8749 | 9964 | 12737 | 15661 |
| **Addon now** | **8910 (+1.8%)** | **10000 (+0.4%)** | **12784 (+0.4%)** | **16042 (+2.4%)** |
| Without Bloodlust: before → now | 8433 → 8568 | 9559 → 9591 | 12297 → 12348 | 15089 → 15470 |

(+/- 3 to 5 dps. P2 and P3 have the Glyph of Starfire, so only the potion changes there. With the
Glyph of Focus in P2 gear: 9920 → 10005.)

**New in the engine:**
- `set_bonus.NAME`: how many pieces of an item set are equipped (`Engine/Items.lua`, read when the
  gear changes; `Engine/Expressions.lua`). Sets are listed in the class data as item IDs or ID
  ranges: `itemSets = { tier9_balance = { { 48158, 48187 } } }` (Malfurion's / Runetotem's Regalia,
  all three item levels).
- A spec's `reviewDebuffs` entry may be a function, so the fight review and the simulator report
  Moonfire's uptime only when the rotation keeps it up (`Core.lua`, `Classes/Druid.lua`).

**Tried and left as it was** (dps, P1 / P2 / P3 / P4):
- Starfire between Eclipses while Lunar's cooldown runs (WoWSims' rule) instead of "after a Lunar
  Eclipse": −71 / −100 / −116 / −128.
- Insect Swarm only outside Eclipses: −18 / −13 / +20 / +15. WoWSims' rule (in Lunar only with 11
  seconds left, in Solar with 2) or only when a Starfire wouldn't land in the Eclipse anyway: under
  ±35.
- Moonfire only outside Eclipses: +64 / +17 / −162 / +84: less than the rule above gains in P1 and
  P4 (+134, +312), and a loss with Tier 9.
- Starfall below the Eclipse casts: −84 / −76 / −156 / −166.
- No Insect Swarm at all: −171 / −124 / +54 / −154.
- Typhoon on several enemies: between −3.4% and +2.3% up to 6 enemies, and it knocks them back.

**Tests** (`tests/test_balance.lua`, 11): Moonfire by glyph, set pieces and setting; `set_bonus`
(pieces counted, a piece taken off, an unknown set doesn't compile); the review's DoT list; the
potion; Hurricane's setting. Putting Moonfire back to always, dropping the set rule, the Lunar
potion, the Hurricane setting, the review rule, or breaking ID ranges each fails a test.

**Not done:**
- **Nothing was run in the game client.** To check: `/rh` settings show "Moonfire" and "Hurricane
  from this many enemies"; with 2 pieces of Tier 9 or the Glyph of Starfire Moonfire is suggested,
  without them it isn't (except while moving).
- Hyperspeed Accelerators aren't suggested (only trinkets are). Saving them for a Lunar Eclipse is
  worth 0.3 to 0.7%.
- No Wrath before the pull (as for Shadow: no pre-cast of a damage spell yet).
- The Glyph of Starfire's extension of Moonfire isn't predicted, so the icons after the next one
  can show a Moonfire that the Starfire before it will have extended. The next icon reads the real
  timer.
- The Hurricane count isn't picked from the gear; the setting's text says which to use.
- Other set bonuses (Tier 8's instant Starfire, Tier 10) change nothing in the priority.

## 14. Protection Warrior (2026-12-26)

**Asked for:** a Warrior tank rotation, taking Whitemane's Protection Warrior changes into account.

**Whitemane's changes** (class post of 2026-08-22, "not final": Painkiller will be nerfed), and what
each means for the buttons:

| Change | For the rotation |
|---|---|
| **Concussion Blow** deals +600% damage to targets permanently immune to stuns | The hardest hit a tank has on a boss: first in the priority there. Worth 15 to 20% threat. |
| **Blood and Thunder** (new, 2 points): Thunder Clap affects every target with Rend | Rend never needs a button. On packs Thunder Clap goes on cooldown anyway. |
| **Shield Mastery**: block value +20/40% (was 15/30%); Shield Block still every 40 s | Shield Slam hits with your block value, and Shield Block doubles it: on cooldown it's 2 to 3% threat. |
| **Shield Specialization**: 7 rage on a block, dodge or parry; **Focused Rage** removed | Costs are the base ones (Shield Slam 20, Devastate 15); rage is plentiful when a boss hits you, short when little does. Hence the Heroic Strike threshold. |
| **Improved Defensive Stance** (Enrage on block, dodge, parry), **Critical Block** trained instead of talented, **Vitality**, **Damage Shield**, **Painkiller**, **Unbroken Rage** | Passive: nothing to press. |

**How:** `tools/wowsims-protwar/`, like sections 12 and 13, on **Whitemane's fork of WoWSims**, which
models all of the above (stock WoWSims doesn't know the talents). Threat per second, 5,000 fights of
2 to 5 minutes, WoWSims' P1 to P4 tank gear and "Standard" talents (15/3/53), no Bloodlust, the
warrior applying his own debuffs. WoWSims' own priority is the yardstick: Shield Slam, Revenge,
Thunder Clap and Demoralizing Shout for their debuffs, Devastate, Heroic Strike from 30 rage. It
has no Concussion Blow, Shockwave or Cleave. (Run as shipped, the fork's default also throws
Shattering Throw, which leaves the tank in Battle Stance for the whole fight; both rotations here
are kept in Defensive Stance.)

**The rotation** (`APLs/Warrior_Protection.lua`):

- **One enemy:** Concussion Blow on a boss → Shield Slam → Revenge → Thunder Clap and Demoralizing
  Shout when their debuffs have under 3 seconds left → Shockwave → Devastate. Heroic Throw when
  there's no rage for anything. Heroic Strike on the next swing from 40 rage.
- **Two or more:** Cleave instead of Heroic Strike, and Thunder Clap → Shockwave → Revenge →
  Concussion Blow (boss) → Shield Slam → Devastate.
- **Not a boss:** Concussion Blow is a 5 second stun that hits like a Devastate, so it sits just
  above Devastate.
- **Off the GCD:** Shield Block on cooldown once the fight is on (and at the pull with a pull timer),
  Last Stand below 30% health, Shield Wall below 20%, Bloodrage under 30 rage.
- **Reminders:** Defensive Stance, and Commanding Shout (or Battle Shout, or none).
- **Settings:** `hs_rage` (40), `cleave_rage` (40), `shield_block`, `demo_shout`, `shout`,
  `last_stand_health` (30), `shield_wall_health` (20), `defensive_stance`.
- The interrupt icon is Shield Bash (Pummel needs Berserker Stance).

| Threat per second, one enemy | P1 | P2 | P3 | P4 |
|---|---|---|---|---|
| Raid boss: WoWSims' priority | 10204 | 10199 | 11010 | 12396 |
| Raid boss: **the addon's** | **11724 (+14.9%)** | **11793 (+15.6%)** | **12987 (+18.0%)** | **14853 (+19.8%)** |
| Dungeon (rage is short): WoWSims' priority | 9201 | 9236 | 10132 | 11551 |
| Dungeon: **the addon's** | **10832 (+17.7%)** | **10949 (+18.6%)** | **12232 (+20.7%)** | **14137 (+22.4%)** |

(+/- 5 to 9. Nearly all of the gain is Concussion Blow: the addon's priority without it scores
10103 in P1 and 12441 in P4 on the raid boss, within 1% of WoWSims'.)

| Packs (dungeon damage): total threat / the lowest enemy's | 2 enemies | 3 | 5 |
|---|---|---|---|
| P1: the one-enemy priority | 14153 / 2651 | 15717 / 1021 | 18221 / 1001 |
| P1: **the pack priority** | **14930 / 4682** | **17703 / 1908** | **22979 / 1866** |
| P4: the one-enemy priority | 18227 / 3477 | 20195 / 1472 | 23973 / 1452 |
| P4: **the pack priority** | **19685 / 6176** | **23273 / 2694** | **30345 / 2638** |

(3,000 fights each.) The lowest enemy is the one that runs off to a healer, and it gets almost
twice the threat. (Cleave
and Revenge hit two enemies, so from three on the others live on Thunder Clap, Shockwave and
Damage Shield. Every enemy in the sim is a boss, so the totals include Concussion Blow's bonus.)

**What each rule is worth** (threat, P1 / P4 gear, raid boss unless said):
- Concussion Blow first on a boss: +16% / +19%. Just above Devastate instead: 1.6% / 1.8% less.
- Shield Block on cooldown, against never: +2.4% / +1.9% (+2.3% / +2.3% in a dungeon).
- Heroic Strike from 30, 40, 50 rage: 11748 / 11724 / 11681 on a raid boss, 10697 / 10859 / 10869
  in a dungeon (P1). 40 loses 0.2% where rage is endless and gains 1.1 to 1.5% where it isn't.
- Cleave from 2 enemies, against Heroic Strike (P1): +3.8% total, +45% on the second enemy. Cleave
  from 20 / 30 / 40 / 50 rage on 2 enemies: 14472 / 14787 / 14934 / 14966.
- Thunder Clap on cooldown on packs (P1): +1.8% total and +14% on the lowest enemy at 2, +5% and
  +53% at 3.
- Demoralizing Shout kept up costs 2.6% / 2.9% (a GCD every 30 seconds): it's there for the damage
  you take, and a setting.

**Tried and left out** (threat, P1 / P4):
- Rend by hand on one enemy: −1.4% / −1.3%.
- Thunder Clap on one enemy to keep Blood and Thunder's Rend up: −0.1% / +0.1%.
- Thunder Clap on cooldown on one enemy: −2.5% / −2.0%.
- Shockwave on one enemy is a wash (−0.3% in P1, +0.8% in P4: it scales with attack power). It stays
  in, below the debuffs.
- Heroic Throw above Devastate: −0.3% / +0.1%. It's only the no-rage filler.
- Revenge before Shield Slam: −0.4% / −0.3%.
- Shield Block only when Shield Slam is ready: +0.2% (not worth a rule).
- Bloodrage on cooldown, against never: nothing on a raid boss (±0.1%), +0.8% / +0.3% in a
  dungeon. Kept, under 30 rage.

**New in the engine:**
- `target.boss`: the target is a boss (skull level, or a known boss name: `Engine/Bosses.lua` has
  the raid and dungeon bosses, and General > Extra bosses takes more). `Engine/Expressions.lua`.
- `freeWith` also covers rage, mana and energy, not only runes: Shield Slam costs nothing with
  Sword and Board, and the prediction uses the proc up (`Engine/Abilities.lua`).
- The class data's `interrupt` may be a table with one ability per spec (`UI/Interrupt.lua`).
- Simulator: `simProcs` entries with `usable = "ability"` light up a reactive ability at random
  (`Engine/Sim.lua`), so `lua tests/sim.lua protection_warrior` uses Revenge. Its casts per minute
  match WoWSims' (Shield Slam 11.5 against 11.5, Revenge 9.5 / 9.4, Devastate 10.0 / 10.1).

**Class data** (`Classes/Warrior.lua`): Shield Slam, Revenge, Devastate, Thunder Clap (Rend with
Blood and Thunder 2/2), Demoralizing Shout, Concussion Blow, Shockwave, Shield Block (Shield
Mastery), Last Stand, Shield Wall, Heroic Throw, Defensive Stance, Shield Bash; Sword and Board;
Thunder Clap's and Demoralizing Shout's debuffs from anyone (a bear's Demoralizing Roar counts);
the pre-pull checklist wants Defensive Stance; the fight review reports both debuffs.

**Tests** (`tests/test_prot_warrior.lua`, 21): the order on a boss, on trash and on packs;
`target.boss`; the debuffs (timing, other players', the setting, dying targets); Heroic Strike and
Cleave thresholds; Sword and Board's free Shield Slam; Revenge and Shield Block need Defensive
Stance; the stance reminder; Shield Block not before the fight; Last Stand and Shield Wall; shouts;
Bloodrage; Heroic Throw; cooldowns and glyphs; the Shield Bash interrupt; a simulated fight.
Breaking any of 22 rules (Concussion Blow's place, the debuff timing, the pack threshold, each
setting, Blood and Thunder's rank, the free Shield Slam, ...) fails a test.

**Not checked in game.** In particular: that Concussion Blow's bonus applies to dungeon bosses as it
does to raid bosses, and that Blood and Thunder applies Rend without one already on the target (the
post says "affect every target with Rend"; the fork applies it). Neither changes the priority much:
on a target without the bonus Concussion Blow only moves down, and Rend isn't cast by hand either
way.

## 15. Feral cat, second pass with WoWSims (2026-12-27)

**What Whitemane changed for cats.** The class post (section 14's source) has one cat entry, the
Glyph of Omen of Clarity (section 1). Whitemane's fork of WoWSims adds what the post doesn't list:
Ferocious Bite deals 5% more damage, the upgraded items, and **Embersoul, Scythe of the Cat God**
(items 128858 and 315010, the weapon of the fork's Ulduar and Trial gear sets): "Your finishing
moves restore 4 energy per combo point spent."

**Method.** `tools/wowsims-feral` now also builds on the fork (`WOWSIMS_DIR=... ./setup.sh`, nothing
written into it). Same setup as section 7, but fights of 2 to 5 minutes (210 s +/- 90) and the
fork's gear sets. One enemy, 10,000 fights per rotation, same seed; "WoWSims" is its own expert
rotation without its pre-pull Clearcasting and Berserk.

| Gear | WoWSims | Addon before | **Addon now** | Gain |
|---|---|---|---|---|
| P1 | 7,776 | 7,725 | **7,767** | +0.55% |
| P2 (Embersoul) | 10,011 | 9,998 | **10,056** | +0.59% |
| P2, 4 pieces of Tier 8 (Embersoul) | 9,950 | 9,956 | **10,024** | +0.68% |
| P3 (upgraded Embersoul) | 12,292 | 12,268 | **12,312** | +0.36% |
| P4 | 15,947 | 15,788 | **15,907** | +0.75% |

The rotation was already within 1% of WoWSims' expert rotation; it is now level with it (-0.1% and
-0.3% without Embersoul, +0.2% to +0.7% with it).

3 and more enemies (`./run.sh pack`, 2,000 fights each, every enemy a boss for the whole fight):

| Enemies | P1 | P2 | P4 |
|---|---|---|---|
| 3 | 8,399 -> 8,621 (+2.6%) | 10,831 -> 11,180 (+3.2%) | 19,064 -> 20,295 (+6.5%) |
| 4 | 10,332 -> 10,521 (+1.8%) | 13,393 -> 13,740 (+2.6%) | 23,519 -> 24,783 (+5.4%) |
| 5 | 12,220 -> 12,420 (+1.6%) | 15,859 -> 16,201 (+2.2%) | 27,765 -> 29,155 (+5.0%) |
| 6 | 14,089 -> 14,332 (+1.7%) | 18,336 -> 18,747 (+2.2%) | 32,068 -> 33,646 (+4.9%) |
| 8 | 17,849 -> 18,185 (+1.9%) | 23,230 -> 23,838 (+2.6%) | 40,662 -> 42,708 (+5.0%) |

**Changes kept**

- **Clearcasting goes on Shred at 5 points too** (it was Shred only below 5 points), ahead of Rip,
  Bite and the early Roar. Before, a Clearcasting at 5 points paid for a Rip (30 energy) or a Bite
  (35) instead of a Shred (37), or sat unused while the rotation pooled for Rip, which also kept
  the glyph's Faerie Fire from proccing the next one. +0.55% (P1) and +0.75% (P4) without
  Embersoul, +0.05% to +0.25% with it. The glyph is no longer a condition: without it the same
  rule is worth +0.6% (P1) or nothing (P2).
- **With Embersoul, no Faerie Fire during Berserk above 15 energy.** The energy the weapon gives
  back makes GCDs the limit during Berserk, and Faerie Fire's free Shred saves only half a Shred
  there. +0.3% to +0.5% with the weapon (P2, P2 4 pieces, P3); without it 0 (P1) or -0.1% (P4),
  so the rule checks the weapon (`set_bonus.embersoul`).
- **3+ enemies: Rake builds Savage Roar's point** (it was Mangle): its bleed is worth more.
  +1.3% to +1.7% on any pack, +5% in Tier 10 (Rake's ticks crit there).
- **Rake stays on the target on packs of up to 4** (and not on a target about to die). Against
  Rake only as the builder: +0.4% to +1.1% at 3 enemies, -0.3% (P1) to +0.7% (P2) at 4, a loss
  from 5 (P1) or 8 (P2).
- **Savage Roar on packs in its last second** (it was 2 seconds), and its Rake builder too: -0.1%
  to +0.4% in P1 and P2, -0.4% to +0.2% in P4.
- **Swipe waits for a Faerie Fire under 0.9 seconds away** (energy under 80, with the glyph),
  and Faerie Fire below 87 energy as on one enemy: +0.1% to +0.5% together.

On 2 enemies the one-target priority stays: Swipe as the filler there loses 11% (6,930 against
7,772 in P1).

**Not behind the target** (the setting): Clearcasting stays on Mangle only below 5 points, since
Mangle is cheap and at 5 points the finisher gains more from it (Mangle at 5 points: -0.4% to
-0.7%). The Embersoul rule is worth +0.7% there (P2: 7,966 -> 8,022).

**Tried and rejected** (5,000 fights each, against the rotation with the Clearcasting change unless
noted; P1 / P2 / P4)

| Idea | Result |
|---|---|
| Bite with Rip and Roar over 3 s or 4 s (WoWSims' fork uses 2 s) | -0.1% to +0.04% |
| Bite with over 7 s | -0.05% / -0.3% / -0.15% |
| No Bite above 67 energy (WoWSims' rule) | -0.05% / -0.6% / -0.07% |
| During Berserk, Bite only at 25 energy or less (WoWSims' rule; before the Clearcasting change) | -0.2% / -0.4% / -0.15% |
| Shred only with energy left over after the coming refreshes (WoWSims' "excess energy") | -0.3% / -0.1% / -0.2% |
| Rip once it has fallen off | -0.25% / -0.5% / -0.4% |
| Rip under 1 s or 3 s | -0.1% to -0.3% |
| Roar under 0.1 s, 1 s or 3 s | -0.2% to +0.1% |
| No early Roar at 5 points; other windows for it | -0.2% to -0.4%; -0.2% to +0.1% |
| Berserk only with Rip up and no Clearcasting (before the Clearcasting change) | -0.1% / +0.1% / 0 |
| Faerie Fire below 80 or 95 energy; builders waiting 0 or 0.9 s for it | -0.25% to +0.1% |
| Berserk 1 second before the pull (what WoWSims' rotation does) | -0.2% / +0.3% / +0.15% |
| Berserk first in the fight, without waiting for Tiger's Fury | -0.7% / -0.2% / -0.2% |
| Packs: the Mangle debuff on the target | +0.5% to +0.9% at 3 enemies, a loss from 5 |
| Packs: Rip or Bite with spare points | -1% to 0 |

**Glyphs** (not a rotation matter, but measured on the way): Omen of Clarity + Shred + **Savage
Roar** beats Omen of Clarity + Shred + Rip by 0.7% (P1: 7,827 against 7,773) to 0.9% (P2: 10,149
against 10,056); Berserk instead of either is behind (7,724 and 7,693 in P1).

**Changes**

- `APLs/Druid_Feral.lua`: `shred,if=buff.clearcasting.up&!option.not_behind` right after the
  Savage Roar line; the Embersoul condition on the glyph's Faerie Fire; the new `aoe` list.
- `Classes/Druid.lua`: `itemSets.embersoul` (one "piece" = the weapon is equipped), and Rip, Savage
  Roar and Ferocious Bite predict the energy it gives back (Bite: after its extra 30 energy is
  used). For the simulator, Primal Fury's second combo point on a crit.
- `tests/sim.lua`: a build may list `glyphs` by name; the Feral build has the Omen and Rip glyphs
  and Primal Fury. `lua tests/sim.lua feral_combat` now casts like WoWSims' copy of the rotation
  (Shred 21.9 a minute against 21.4, Faerie Fire 9.6 / 9.5, Rake 5.6 / 5.6, Savage Roar 2.4 / 2.4;
  on 3 enemies Rake 5.9 / 5.8, Savage Roar 2.9 / 2.5). Rip is cast more often there (3.6 against
  2.1): Glyph of Shred's longer Rip isn't simulated.
- `tools/wowsims-feral`: builds on the fork, `./run.sh pack`, options for the pack list, the
  glyph, "not behind", the weapon (`-mainhand`) and each idea above.

**Tests** (`tests/test_feral.lua`, 32): Clearcasting at 5 points (before Rip, before Bite, while
pooling, after a Savage Roar that's running out; without the glyph; Mangle and the finisher when
not behind); Embersoul's energy (Rip, Savage Roar at 2 points, Bite, the upgraded weapon) and its
Faerie Fire rule in Berserk; the pack list (Rake as the builder, Rake on packs of up to 4 and not
on a dying target, Savage Roar's last second, Swipe waiting for Faerie Fire). Breaking any of 22
of these rules fails a test. `tests/test_dual.lua` expected Mangle as the pack list's builder and
now expects Rake. Full run: 708 passed, 1 failed (the known `test_fury` rounding).

**Not checked in game.** Embersoul's effect and item IDs come from the fork, not from the game
client; if the weapon isn't recognised, `set_bonus.embersoul` stays 0 and the rotation is the one
without it. Whitemane's tier pieces have their own item IDs (upgraded versions), so the addon
doesn't predict Tier 7 to 10 bonuses (Rip's and Savage Roar's longer durations, Rip's lower cost);
what's on the target and on you is read from the game, so only the icons after the first are off.

## 16. Keybinds on bar addon buttons (2026-12-27)

**Reported in game:** on a Shadow Priest with Dominos, Shadow Word: Death is on a button bound to G,
and the icon shows no key.

**Cause:** G is a click binding, `CLICK BonusActionButton7:LeftButton` (Dominos reuses Blizzard's
bonus bar buttons for its bar 2, and binds keys to its buttons that way). `UI/Keybinds.lua` looked
for click bindings by walking the binding list (`GetNumBindings` / `GetBinding`), but in the client
that list only has the commands of the Key Bindings window; a click binding is only found by asking
`GetBindingKey` for that button. So no key bound straight to a Dominos or Bartender button was ever
shown; keys on Blizzard's own commands (`ACTIONBUTTON3`, `MULTIACTIONBAR3BUTTON7`, ...) were. The
tests passed because the mock listed click bindings in `GetBinding`, which the game doesn't.

**Fix**

- `UI/Keybinds.lua`: the action buttons with a click binding are found by going over every frame
  (`EnumerateFrames`): a named button with an action slot, or a spell or macro attribute, and a key
  on `CLICK <name>:LeftButton`. That covers any bar addon without a list of button names. It's
  done once, and again when bindings change (`UPDATE_BINDINGS`, `PLAYER_ENTERING_WORLD`), not on
  every bar change, and never during a fight (it waits for the end). The dead branch for click
  commands in the binding list is gone.
- `/rh keys` lists the click-bound buttons it found: key, spell, and "(hidden)" for a bar that isn't
  shown.
- `tests/wowmock.lua`: `GetBinding` no longer lists click bindings; `EnumerateFrames` and
  `IsObjectType`. With that alone, 4 of the old keybind tests failed like the game did.

**Tests** (`tests/test_keybinds.lua`, 21): a Dominos bar 2 button and one of Dominos' own; the
binding list without click bindings; only action buttons count (not a unit frame bound to a key,
not a hidden bar); a key bound later is found, and bar changes don't search the frames again; no
search during a fight. Breaking any of 10 of these fails a test. Full run: 714 passed, 1 failed (the
known `test_fury` rounding).

**Not checked in game.** If a key still doesn't show, `/rh keys` says which buttons were found.

## 17. Engineering gloves (2026-12-27)

**Asked:** whether the addon suggests engineering gloves. It didn't: only trinkets and potions were
item abilities. The Hyperspeed Acceleration buff already counted as a burst window, nothing more.

**Added**

- `Classes/Shared.lua`: `gloves` (slot 10, 1 minute, off the global cooldown), for every class.
- `Engine/Items.lua`: a tinker's use effect belongs to the enchant, not the item, so the item has no
  use spell. Hyperspeed Accelerators are known by their enchant ID in the gloves' link (3604, as in
  WoWSims); any other use effect on the gloves by the "Use:" line of the tooltip, classified like
  a trinket's. Only a damage effect is suggested, so Reticulated Armor Webbing isn't, and
  Hand-Mounted Pyro Rocket isn't either (its text names none of the stats looked for). The trinket
  setting doesn't apply to gloves; they have their own.
- Options, General > Trinkets and gloves: "Suggest engineering gloves" (on by default); the list
  below it says how the gloves were read.
- Every rotation with trinket lines got `gloves` after `trinket2`, with the same condition (26
  lines in 25 rotations). `use_item,slot=10` is the same thing.
- Display: an equipped item's cooldown is read from its slot (`GetInventoryItemCooldown`), since a
  tinker's may not be found by item ID. The cooldown strip shows the gloves after the trinkets.
- Keybinds: a macro that uses an item (`/use 10`, `/use 13`) gives that item its key when the
  macro has no spell (`GetMacroItem`); a macro's spell still comes first.

**Tests:** `tests/test_phase_e.lua` (gloves with and without a tinker, in the rotation, cooldown
from the slot, the enchant ID, the setting, armor tinker, every rotation has the line), `test_phase_f.lua` (strip),
`test_keybinds.lua` (item on a bar, item in a macro). Breaking any of 18 of these fails a test.
Full run: 721 passed, 1 failed (the known `test_fury` rounding).

**Not checked in game.** If the gloves aren't suggested, Options > General lists how they were
read.

## Files changed

| File | Change |
|---|---|
| `RotationHelper/APLs/Druid_Feral.lua` | Glyph lines, cat `aoe` list, `bear` / `bear_aoe` lists, form switch, new options, header comments, rename |
| `RotationHelper/Classes/Druid.lua` | `swipe_cat`, bear abilities and auras, glyph Clearcasting on FF, form-aware `baseGcd`, `rageIncome`, helpers `BearCost` / `AddLacerate` / `InBearForm` |
| `RotationHelper/Engine/Cooldowns.lua`, `Engine/Sim.lua` | `baseGcd` may be a function |
| `RotationHelper/Engine/Recommender.lua` | AoE prediction pass and separate pools; `RH.aoeRecommendations` |
| `RotationHelper/Engine/State.lua` | Main display forced to single target in dual mode |
| `RotationHelper/UI/AoEDisplay.lua` | **New:** second display module |
| `RotationHelper/UI/Display.lua` | Status chip shows "ST" in dual mode |
| `RotationHelper/UI/Options.lua` | Dual display toggle, AoE size section, Reset position covers both |
| `RotationHelper/Core.lua` | Defaults, `ToggleDualDisplay`, `SetAoEScale`, `SetAoEIconCount`, slash commands and help, binding name |
| `RotationHelper/Bindings.xml` | `ROTATIONHELPER_TOGGLE_DUAL` |
| `RotationHelper/RotationHelper.toc` | Loads `UI\AoEDisplay.lua` after `UI\DisplayMouse.lua` |
| `tests/test_feral.lua` | Glyph tests, cat AoE tests, rotation name |
| `tests/test_feral_gaps.lua` | **New:** 5 combo point gap tests (section 6) |
| `tests/test_bear.lua` | **New:** bear tests |
| `tests/test_dual.lua` | **New:** dual display and AoE sizing tests |
| `tests/wowmock.lua` | Mock spell entries for Swipe (Cat) and the bear spells |
| `tests/run.lua` | Registers `test_feral_gaps`, `test_bear`, `test_dual` |
| `tools/wowsims-feral/` | **New:** rotation comparison against WoWSims (sections 7 and 8) |
| `RotationHelper/APLs/Paladin_Protection.lua`, `Classes/Paladin.lua`, `tests/test_protection.lua` | **New / changed:** Protection Paladin (section 11) |
| `RotationHelper/APLs/Priest_Shadow.lua`, `Classes/Priest.lua`, `tests/test_shadow.lua` | Shadow Priest tuning (section 12) |
| `tools/wowsims-shadow/` | **New:** Shadow Priest rotation comparison against WoWSims (section 12) |
| `RotationHelper/APLs/Druid_Balance.lua`, `Classes/Druid.lua`, `tests/test_balance.lua` | Balance tuning (section 13) |
| `RotationHelper/Engine/Items.lua`, `Engine/Expressions.lua`, `Core.lua` | `set_bonus.NAME` (item sets); `reviewDebuffs` entries may be functions (section 13) |
| `tools/wowsims-balance/` | **New:** Balance Druid rotation comparison against WoWSims (section 13) |
| `RotationHelper/APLs/Warrior_Protection.lua`, `tests/test_prot_warrior.lua` | **New:** Protection Warrior (section 14) |
| `RotationHelper/Classes/Warrior.lua` | Protection abilities and auras, per-spec interrupt, stance, simulator data (section 14) |
| `RotationHelper/Engine/Expressions.lua`, `Engine/Abilities.lua`, `Engine/Sim.lua`, `UI/Interrupt.lua` | `target.boss`; `freeWith` for rage; reactive abilities in the simulator; an interrupt per spec (section 14) |
| `tools/wowsims-protwar/` | **New:** Protection Warrior threat comparison against Whitemane's WoWSims (section 14) |
| `RotationHelper/APLs/Druid_Feral.lua`, `Classes/Druid.lua`, `tests/test_feral.lua` | Feral cat, second pass: Clearcasting at 5 points, Embersoul, the pack list (section 15) |
| `RotationHelper/UI/Keybinds.lua`, `tests/test_keybinds.lua`, `tests/wowmock.lua` | Keys bound straight to a bar addon's buttons (section 16) |
| `RotationHelper/Classes/Shared.lua`, `Engine/Items.lua`, `APLs/*.lua`, `UI/Options.lua` | Engineering gloves (section 17) |
| `tests/sim.lua` | A build's `glyphs`; the Feral build with glyphs and Primal Fury (section 15) |
| `tools/wowsims-feral/` | Builds on Whitemane's fork too (`threat_upstream.go` keeps the bear patch upstream only); `run.sh pack` (section 15) |

> The glyph, cat AoE, bear and dual display tests were lost with the original session and rewritten
> on 2026-10-11. Each feature was broken on purpose once to check that a test fails.

## Testing

- **How the tests were run:** without a `lua` binary, using lupa (it bundles Lua 5.1; on WSL:
  `uv venv` then `uv pip install lupa`), plus a tiny Python runner that `chdir`s to the repo and
  `loadfile`s `tests/run.lua`.
- `tests/test_syntax.lua` uses `io.popen('dir /s /b ...')`, which is **Windows only**. It was skipped,
  and every addon `.lua` file was compiled with `loadfile` instead (116 files, 0 errors).
  `Bindings.xml` was checked as valid XML.
- **Result (2026-10-16, after the Hekili look):** 643 passed, 1 failed (the `test_fury` rounding
  case below). `test_review`'s garbage check sits right at its 16-byte limit under lupa and can
  flip either way.
- **Result (2026-10-11, all tests in this repo):** 618 passed, 1 failed (`test_syntax` skipped). The failure, `test_fury.lua` "rage: short on rage means waiting for
  the expected income" (expects +1.3, gets +1.2), **was already failing before any changes.** It looks
  like a rounding or floating-point difference, possibly specific to this Lua runtime, and it's
  unrelated to this work.

## Suggested next steps

1. **In-game check on Whitemane:** glyph detection (does `/rh` show `glyph.omen_of_clarity`?), the bear
   GCD (1.5) and rage income, Maul's queued state, and the AoE display's position and size.
2. Confirm the custom glyph's in-game name is exactly "Glyph of Omen of Clarity", since detection is by
   name.
3. Possibly add proc glow to the AoE display, and separate spacing/direction settings if the user asks.
4. Possibly add a bear sim profile (per-form `simPower`) to tune the Maul and Swipe rage thresholds.
5. Update the upstream README (support list, dual display, bear) if this goes upstream as a PR.
6. Whitemane said more class tweaks are coming. Check the news page and changelog for further Druid
   changes.
