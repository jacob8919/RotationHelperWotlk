# Action priority lists (APLs)

RotationHelper rotations use the SimulationCraft APL format with a few 3.3.5-specific names.
The default Frost rotation, in [RotationHelper/APLs/DeathKnight_Frost.lua](../RotationHelper/APLs/DeathKnight_Frost.lua),
is a good worked example.

## How a recommendation is chosen

1. Out of combat, the `precombat` list runs first. The main list (`actions=`) needs a living,
   hostile target.
2. For every ability line, the addon works out **when** that ability could be used, from the GCD,
   its cooldown, runes (death runes pay for any type) and runic power. It then checks the line's
   `if=` condition **at that moment**. So `if=dot.frost_fever.remains<2` looks at the disease as it
   will be when the ability is actually castable.
3. The ability usable **soonest** is recommended. Between abilities usable at the same time, the
   higher line wins. Off-GCD abilities (Unbreakable Armor, Blood Tap, Empower Rune Weapon, Deathchill)
   can be recommended during the GCD.
4. For the queue icons, the addon simulates using that ability (spends its runes and runic power,
   starts its cooldown and the GCD, applies its debuff, uses up the procs it consumes, creates death
   runes) and runs the list again.

You don't need conditions for resources: an ability you can't afford is never recommended as
"ready now", and it's shown with a countdown when it's the next thing to become usable.

## Lines

```
# A comment
actions.precombat=horn_of_winter,if=!buff.horn_of_winter.up
actions=call_action_list,name=cooldowns,if=toggle.cooldowns
actions+=/obliterate,if=runes.frost=2|runes.unholy=2
actions+=/frost_strike/howling_blast
actions.cooldowns=unbreakable_armor
```

| Form | Meaning |
|---|---|
| `actions=...` | Starts (or replaces) the main list. |
| `actions+=/...` | Adds to the main list. |
| `actions.NAME=...` / `actions.NAME+=/...` | The same for the list called NAME. |
| `a/b/c` | Several actions on one line. |
| `# ...` | A comment. |

Each action is `name,option=value,option=value`.

| Option | Meaning |
|---|---|
| `if=EXPR` | Only use this line when EXPR is true. |
| `line_cd=SECONDS` | Skip this line for SECONDS after the ability was last used. |

Channels with ticks (Mind Flay, Drain Soul, Hurricane) are cut short after a tick when a line
above the channel wants to go then: at each tick the rotation is asked what it would pick with the
channel ending there, and if that's something else, usable right then, the channel ends at that
tick. So a DoT refresh or Mind Blast doesn't wait for the whole channel.

## Special actions

| Action | Meaning |
|---|---|
| `call_action_list,name=X` | Run list X. If it recommends nothing, carry on below. |
| `run_action_list,name=X` | Run list X and stop here: nothing below is considered. |
| `variable,name=X,value=EXPR` | Set variable X; read it as `variable.X`. |
| `variable,name=X,op=OP,value=EXPR` | OP is `set`, `add`, `sub`, `mul`, `div`, `min`, `max` or `reset` (no value). |
| `variable,name=X,op=setif,condition=C,value=A,value_else=B` | X = C ? A : B. |
| `wait,sec=EXPR` | Nothing below this line may be recommended for EXPR seconds. Useful for pooling. |
| `use_item,slot=13` / `slot=14` / `slot=10` | The same as `trinket1` / `trinket2` / `gloves`. Other slots are an error. |
| `auto_attack`, `snapshot_stats`, `flask`, `food`, `augmentation`, `use_items` | Accepted and ignored, so SimC exports load. |

## Expressions

Every value is a number; true is 1 and false is 0. So `buff.a.up+buff.b.up>=2` counts buffs.

| Operator | Meaning |
|---|---|
| `&` `\|` `^` `!` | and, or, xor, not (`&&` and `\|\|` also work) |
| `=` `!=` `<` `<=` `>` `>=` | comparisons (`==` also works) |
| `+` `-` `*` | arithmetic |
| `%` | **division** (`/` separates actions), divide by zero gives 0 |
| `%%` | modulo |
| `@` | absolute value |
| `( )` | grouping |

Precedence, loosest first: `|` `^` > `&` > comparisons > `+ -` > `* % %%` > unary `! - @`.

`||` works as "or" too.

## Names

### Auras

| Name | Value |
|---|---|
| `buff.NAME.up` / `.down` / `.react` | 1 if the buff is (not) on you |
| `buff.NAME.remains` | seconds left (0 if missing, 9999 if permanent) |
| `buff.NAME.stack` | stacks (0 if missing) |
| `dot.NAME.up` / `.ticking` / `.remains` / `.stack` | the same for your debuffs on the target |
| `debuff.NAME.*` | same as `dot.NAME.*` |

Death Knight auras: buffs `killing_machine`, `freezing_fog` (Rime), `unbreakable_armor`,
`deathchill`, `horn_of_winter`, `desolation`, `bone_shield`, `blood_presence`, `frost_presence`,
`unholy_presence`, `bloodlust` (also Heroism); debuffs `frost_fever`, `blood_plague`.

### Cooldowns

| Name | Value |
|---|---|
| `cooldown.NAME.ready` / `.up` | 1 if off cooldown (always 1 for abilities without one) |
| `cooldown.NAME.remains` | seconds until ready |
| `cooldown.NAME.duration` | the cooldown's length |
| `cooldown.NAME.ready_for` | seconds since it came off cooldown (0 while on cooldown). Use it to hold a cooldown for a burst window, but not forever. |

### Runes and runic power

| Name | Value |
|---|---|
| `runes.blood` / `.frost` / `.unholy` | ready runes of exactly that type (death runes not included) |
| `runes.death` | ready death runes |
| `runes.total` | all ready runes |
| `runes.TYPE.time_to_N` | seconds until N runes of that type are ready (N = 1-6) |
| `runic_power` | current runic power |
| `runic_power.deficit` / `.max` / `.pct` | missing, maximum, percent |
| `mana`, `mana.deficit` / `.max` / `.pct` | the same for mana users (Paladin) |
| `rage`, `rage.deficit` / `.max` | rage (Warrior), including the expected income up to the moment the condition is checked |
| `stance.battle` / `.defensive` / `.berserker` | 1 in that Warrior stance |
| `energy`, `energy.deficit` / `.max` | energy (Rogue), including its regeneration up to the moment checked |
| `energy.time_to_N` (also `rage.`, `mana.`) | seconds until you have N, with the expected regeneration or income (0 if you have it; a huge number if never). For pooling: `wait,sec=cooldown.shadow_dance.remains,if=cooldown.shadow_dance.remains<energy.time_to_90` |
| `combo_points` | combo points on your target |
| `auto_shot.remains` | seconds until your next Auto Shot (Hunter; 0 when it's off) |
| `totem.fire.up` / `.remains` (also `earth`, `water`, `air`) | your totem of that element |
| `totem.NAME.up` / `.remains` | a specific totem, e.g. `totem.magma_totem.remains` |
| `action.NAME.cast_time` | the ability's cast or channel time with your spell haste (0 for instants) |
| `action.NAME.execute_time` | that, or the GCD if longer: how long using it keeps you busy |
| `last.NAME` | 1 if NAME was the most recent of its group, even after it ran out (Balance: `last.lunar_eclipse` / `last.solar_eclipse`) |

`rune.` works the same as `runes.`.

### Everything else

| Name | Value |
|---|---|
| `gcd` | GCD length (1.5, or 1.0 in Unholy Presence) |
| `gcd.remains` | seconds left on the current GCD |
| `time` | seconds since combat started |
| `active_enemies` | enemies counted (see AoE detection in the README) |
| `active_dot.NAME` | enemies with that dot of yours, the target included (other enemies tracked from the combat log), e.g. `active_dot.frost_fever` |
| `diseased_enemies` | enemies with all of your spreadable diseases (Frost Fever and Blood Plague), the target included. `diseased_enemies<active_enemies` means Pestilence has someone to spread to. |
| `moving` | 1 while moving |
| `pet.alive` | 1 while your pet (ghoul) is out and alive |
| `target.health.pct` | target health percent |
| `health.pct` | your own health percent (for defensives like Rune Tap) |
| `target.type.NAME` | 1 if the target is that creature type, e.g. `target.type.undead`, `target.type.demon` |
| `target.time_to_die` | estimated seconds until the target dies (3600 if unknown, e.g. training dummies) |
| `target.boss` | 1 if the target is a boss: skull level, or a known boss name (dungeon bosses; more under General). Bosses can't be stunned, which is what Concussion Blow wants on Whitemane. |
| `talent.NAME.enabled` / `.rank` | talent by name, e.g. `talent.blood_of_the_north.rank` |
| `glyph.NAME.enabled` | glyph by name without "Glyph of", e.g. `glyph.disease.enabled` |
| `set_bonus.NAME` | pieces of an item set equipped (sets are in the class data's `itemSets`), e.g. `set_bonus.tier9_balance>=2` |
| `toggle.cooldowns` | 1 when cooldowns are toggled on and (by default) in a boss fight |
| `toggle.short_cooldowns` | 1 when the CD toggle is on, boss fight or not: for short cooldowns used on trash too |
| `toggle.consumables` | 1 when consumables may be used now: toggled on and (by default) in a boss fight. `potion` checks this by itself. |
| `pull.active` | 1 while a pull timer runs (DBM, BigWigs or `/rh pull N`), and for 2 seconds after it reaches 0 |
| `pull.remains` | seconds until the pull (0 without a timer) |
| `burst.active` | 1 while a burst buff is on you: Bloodlust/Heroism, Hyperspeed Acceleration, racials, Potion of Speed, common trinket procs, plus any added in the options |
| `burst.remains` | seconds left on the longest burst buff |
| `variable.NAME` | a variable set by a `variable` action (0 if unset) |
| `option.NAME` | a setting of the spec's rotation (Rotation tab > Settings): a number, or 1/0 for a checkbox |
| `option.NAME.VALUE` | 1 if a choice setting is set to VALUE, e.g. `option.curse.elements` |

Talent and glyph names are the in-game names in lowercase, with spaces and punctuation replaced
by `_`. `/rh snapshot` lists your talents and glyphs in exactly this form.

### Settings

The default rotations declare settings (a rage threshold, which curse to use) that players change
on the Rotation tab without touching the rotation. A custom rotation for the same spec can read
them too. Unknown names are compile errors listing the known ones. The settings per spec:

| Spec | Settings |
|---|---|
| Fury, Arms | `hs_rage`, `cleave_rage`: Heroic Strike / Cleave from this much rage |
| Arcane | `blast_above`: keep casting Arcane Blast above this mana %; `evocation_below` |
| Affliction, Destruction, Demonology | `curse`: `auto` (Doom on long fights, else Agony), `agony`, `doom`, `elements`, `none` |
| Assassination | `finish_at`: finishers at 3–5 combo points |
| Feral, Subtlety | `not_behind`: Mangle instead of Shred / Hemorrhage instead of Backstab and Ambush |
| Blood | `rune_tap_health`, `vampiric_blood_health` (tanking) |
| Protection Paladin | `divine_protection_health` (0 never), `sacred_shield`, `avenging_wrath`, `consecration_mana`, `righteous_fury` |
| Protection Warrior | `hs_rage`, `cleave_rage`, `shield_block` (on cooldown), `demo_shout`, `shout`: `commanding`, `battle`, `none`; `last_stand_health`, `shield_wall_health` (0 never), `defensive_stance` (the reminder) |
| Shadow Priest | `shadowfiend` (on cooldown; off: only below 50% mana) |
| Balance | `moonfire`: `auto` (with the Glyph of Starfire or 2 pieces of Tier 9), `always`, `never`; `hurricane_enemies` |
| Unholy | `gargoyle_wait`: how long a ready Gargoyle waits for a burst window |
| Hunters | `viper_below`, `dragonhawk_above`: aspect switching by mana % |

### Abilities

Death Knight: `icy_touch`, `plague_strike`, `obliterate`, `frost_strike`, `howling_blast`,
`scourge_strike`, `blood_strike`, `pestilence`, `blood_boil`, `death_and_decay`, `death_coil`,
`death_strike`, `horn_of_winter`, `blood_tap`, `unbreakable_armor`, `empower_rune_weapon`,
`deathchill`, `ghoul_frenzy`, `summon_gargoyle`, `bone_shield`, `army_of_the_dead`, `raise_dead`,
`mind_freeze`, `heart_strike`, `rune_strike`, `dancing_rune_weapon`, `hysteria`, `rune_tap`,
`vampiric_blood`.

`rune_strike` is only considered while the game allows it (after you dodge or parry) and it isn't
already queued for your next swing.

Paladin: `crusader_strike`, `divine_storm`, `judgement` (Light, Wisdom or Justice, as chosen on the
General tab), `consecration`, `exorcism`, `hammer_of_wrath`, `holy_wrath`, `avenging_wrath`,
`divine_plea`, `seal_of_vengeance`, `seal_of_corruption`, `seal_of_command`,
`seal_of_righteousness`. `buff.seal.up` is 1 while any seal is up. Protection: `shield_of_righteousness`,
`hammer_of_the_righteous`, `holy_shield` (`buff.holy_shield`), `avengers_shield`, `righteous_fury`,
`sacred_shield` (anyone's on you counts), `divine_protection` (off the GCD; not while `buff.forbearance.up`,
the debuff on yourself).

Warrior: `bloodthirst`, `whirlwind`, `slam` (use it with `buff.bloodsurge.up`), `execute`,
`heroic_strike`, `cleave`, `battle_shout`, `commanding_shout`, `bloodrage`, `berserker_rage`,
`death_wish`, `recklessness`, `pummel`, `victory_rush`, `mortal_strike`, `rend` (`dot.rend`),
`overpower` (after a dodge or with `buff.taste_for_blood`), `bladestorm`, `sweeping_strikes`.
Protection: `shield_slam` (free with `buff.sword_and_board`), `revenge` (after a block, dodge or
parry), `devastate`, `thunder_clap` (`debuff.thunder_clap`), `demoralizing_shout`
(`debuff.demoralizing_shout`; a bear's Demoralizing Roar counts), `concussion_blow`, `shockwave`,
`heroic_throw`, `shield_block`, `last_stand`, `shield_wall` (all three off the GCD),
`defensive_stance`, `shield_bash`.
Abilities that need a stance (Overpower: Battle; Whirlwind, Pummel, Recklessness: Berserker) are
skipped in the wrong one. Heroic Strike and Cleave are on the next
swing: they're off the GCD and not suggested again while one is queued.

Shaman: `stormstrike`, `lava_lash`, `earth_shock`, `flame_shock` (`dot.flame_shock`), `frost_shock`
(the shocks share a cooldown), `lightning_bolt` and `chain_lightning` (use them with
`buff.maelstrom_weapon.stack=5`), `fire_nova` (needs `totem.fire.up`), `magma_totem`,
`searing_totem`, `lightning_shield`, `feral_spirit`, `shamanistic_rage`, `wind_shear`, `lava_burst`,
`thunderstorm`, `elemental_mastery`, `totem_of_wrath`, `fire_elemental_totem`, `water_shield`.
Lightning Bolt and Chain Lightning are casts (Lightning Mastery shortens them), instant with 5
Maelstrom Weapon stacks.

Priest: `vampiric_touch`, `shadow_word_pain`, `devouring_plague` (all `dot.*`), `mind_blast`,
`mind_flay`, `mind_sear`, `shadow_word_death`, `shadowfiend`, `dispersion`, `shadowform`,
`inner_fire`, `vampiric_embrace`, `silence`. Abilities with a cast time aren't suggested while
you're moving, and the next ability waits for the cast or channel to finish.

Mage: `fireball`, `pyroblast` (instant with `buff.hot_streak`), `living_bomb` (`dot.living_bomb`),
`scorch` (`debuff.improved_scorch`: anyone's, or Winter's Chill / Shadow Mastery), `fire_blast`,
`flamestrike`, `combustion`, `mirror_image`, `evocation`, `molten_armor`, `counterspell`,
`arcane_blast` (`buff.arcane_blast.stack`: the stacks on you; each makes it cost more; instant
with Presence of Mind), `arcane_missiles` (fast and free with `buff.missile_barrage`),
`arcane_barrage`, `arcane_power`, `presence_of_mind`, `frostbolt`, `frostfire_bolt` (instant and free
with `buff.brain_freeze`), `ice_lance`, `deep_freeze` (on a frozen target or with
`buff.fingers_of_frost`), `icy_veins`, `cold_snap`, `summon_water_elemental`.

Warlock: `haunt`, `corruption`, `unstable_affliction`, `curse_of_agony`, `curse_of_the_elements`
(anyone's, or Earth and Moon / Ebon Plague, counts as `debuff.curse_of_the_elements`), `shadow_bolt`,
`drain_soul` (treated one 3-second tick at a time), `seed_of_corruption`, `searing_pain`, `life_tap`,
`fel_armor`, `immolate`, `conflagrate` (needs `dot.immolate.up`; uses it up without Glyph of
Conflagrate), `chaos_bolt`, `incinerate`, `curse_of_doom`. `buff.backdraft.stack` counts the faster
casts left. Demonology: `metamorphosis`, `immolation_aura` (use it with `buff.metamorphosis.up`),
`soul_fire` (fast with `buff.decimation`), `demonic_empowerment` (needs your demon); Incinerate is
faster with `buff.molten_core`, which it uses a charge of.

Druid: `wrath`, `starfire` (`buff.lunar_eclipse`, `buff.solar_eclipse`), `moonfire`, `insect_swarm`,
`faerie_fire` (anyone's counts), `starfall`, `force_of_nature`, `hurricane`, `moonkin_form`,
`cat_form`, `mangle_cat` (`debuff.mangle`: anyone's Mangle or Trauma), `shred`, `rake`, `rip`,
`savage_roar`, `ferocious_bite`, `tigers_fury`, `berserk`, `faerie_fire_feral`.

Rogue: `sinister_strike`, `slice_and_dice`, `rupture` (`dot.rupture`), `eviscerate` (finishers need
at least 1 combo point and use them all), `killing_spree`, `adrenaline_rush`, `blade_flurry`, `kick`,
`mutilate` (2 points), `envenom`, `hunger_for_blood` (needs a bleed: `dot.rupture.up` or
`debuff.bleed.up`, anyone's), `cold_blood`, `vanish` (with Overkill: `buff.overkill`, 30% faster energy), `hemorrhage` (`debuff.hemorrhage`), `backstab`, `ambush`
and `premeditation` (in stealth or during `buff.shadow_dance`), `shadow_dance`.

Hunter: `steady_shot` (waits for an Auto Shot it would delay, when that's cheaper), `arcane_shot`,
`chimera_shot` (refreshes Serpent Sting), `aimed_shot` and `multi_shot` (shared cooldown),
`serpent_sting`, `kill_shot`, `hunters_mark` (anyone's counts), `silencing_shot`, `rapid_fire`,
`readiness`, `kill_command`, `aspect_of_the_dragonhawk`, `aspect_of_the_viper`, `explosive_shot`
(free and without its cooldown with `buff.lock_and_load`, two charges), `black_arrow`,
`bestial_wrath` (Kill Command and Bestial Wrath need your pet; `buff.the_beast_within` halves
your costs).

Every class: `trinket1` / `trinket2` (the trinket in slot 13 / 14, only if its use effect helps
damage, unless changed under General > Trinkets and gloves),
`gloves` (the gloves' engineering tinker, if it helps damage: Hyperspeed Accelerators),
`potion` (Potion of Speed, or Indestructible Potion, from your bags; once per combat),
`blood_fury`, `berserking`, `arcane_torrent` (only if your race has it). Lines for things you
don't have are skipped.

Abilities you don't have (talents you didn't take) are skipped automatically, and so are
abilities that need a pet (Ghoul Frenzy) while you have none.
