local ADDON_NAME, ns = ...

-- Default Feral (cat) Druid priority for 3.3.5a:
--   Faerie Fire and Mangle debuffs (anyone's count) > Savage Roar (even at 1
--   point; at 5 points refreshed early when it would run out with Rip) >
--   Clearcasting on Shred, whatever the points > Rip at 5 points > Rake once
--   it's off > Ferocious Bite at 5 points when Rip and Savage Roar have over 5
--   seconds left (or the target is about to die) > Shred to build points > at
--   5 points, pool for the next Rip or Savage Roar (Shredding rather than
--   capping energy)
-- Tuned with WoWSims WotLK, lately on Whitemane's fork of it
-- (docs/WHITEMANE.md, "DPS tuning" and "Feral cat, second pass").
-- Mangle instead of Shred when you can't get behind (a setting).
-- Tiger's Fury (60 energy with King of the Jungle, about +8% DPS) whenever
-- the energy won't cap by the end of the GCD (10 less with Clearcasting, a
-- free ability coming); it can't be used during Berserk. Never on the CD
-- toggle: it's part of the rotation. Berserk (with the big cooldowns) right
-- after a Tiger's Fury, so the next one comes back once Berserk is over.
-- With Whitemane's Glyph of Omen of Clarity: Faerie Fire on cooldown for a
-- guaranteed Clearcasting, spent on Shred straight away.
-- With Embersoul (Whitemane's scythe: finishers give back 4 energy a point):
-- no Faerie Fire during Berserk above 15 energy.
-- 3+ enemies: Savage Roar (its point from Rake), Rake on the target on packs
-- of up to 4, then Swipe (Cat).
--
-- In Bear Form (Dire Bear Form) the bear tanking priority runs instead, so
-- the same rotation covers cat DPS and bear tanking; just shift.
--   Mangle (Bear) on cooldown (waiting for it when it's under a second away) >
--   Faerie Fire (Feral) on cooldown > Demoralizing Roar (anyone's, a
--   Warrior's shout too) > Lacerate to 5 stacks and before it runs out >
--   Swipe (Bear) with spare rage > Lacerate (unless Faerie Fire is under 1.5
--   seconds away)
-- Maul goes on the next swing with spare rage (off the GCD, next to the
-- others): from 25 rage, from 40 on 3+ enemies where Swipe needs the rage.
-- 3+ enemies: Swipe (Bear) on every GCD it can.
-- Whitemane buffed Swipe (Bear), Faerie Fire (Feral) and the Bear Form
-- threat bonus, so Swipe is a strong AoE threat button there.
ns.RegisterAPL("DRUID", "feral_combat", "Feral cat & bear (default)", [[
## Out of combat
actions.precombat=cat_form,if=!buff.cat_form.up&!buff.bear_form.up
actions.precombat+=/potion,if=toggle.cooldowns&pull.active&pull.remains<=1.5&!buff.bear_form.up

## Main priority
# Bear Form: the tanking priority.
actions=run_action_list,name=bear,if=buff.bear_form.up
actions+=/cat_form,if=!buff.cat_form.up
# Big cooldowns follow the CD toggle (bosses only by default).
actions+=/call_action_list,name=cooldowns,if=toggle.cooldowns
# Tiger's Fury: 60 energy, as soon as it won't cap by the end of the GCD (10
# a second comes in; with Clearcasting the next ability is free, so 10 less).
# The display checks it off the GCD, whenever the energy allows.
actions+=/tigers_fury,if=energy<40-10*gcd.remains-10*buff.clearcasting.up
actions+=/run_action_list,name=aoe,if=active_enemies>=3
actions+=/faerie_fire_feral,if=!debuff.faerie_fire.up
actions+=/mangle_cat,if=!debuff.mangle.up
actions+=/savage_roar,if=buff.savage_roar.remains<2
# Clearcasting goes on Shred, the most expensive button, at 5 points too:
# ahead of Rip, Bite and the early Roar, and never left waiting while pooling
# (with the glyph, Faerie Fire can't proc another one until it's spent).
actions+=/shred,if=buff.clearcasting.up&!option.not_behind
# At 5 points, a Roar that would run out with Rip: refresh it now, so the new
# one (34s) lasts well past the next Rip instead of both coming due together.
actions+=/savage_roar,if=combo_points=5&dot.rip.up&dot.rip.remains<=10&buff.savage_roar.remains<=dot.rip.remains+4&target.time_to_die>20
actions+=/rip,if=combo_points=5&dot.rip.remains<2&target.time_to_die>10
# Dying before a Rip would finish: Bite instead.
actions+=/ferocious_bite,if=combo_points=5&target.time_to_die<=10
# Not behind: Mangle is cheap, so at 5 points Clearcasting is worth more on
# the finisher (with the glyph, Mangle right away below 5 points).
actions+=/mangle_cat,if=glyph.omen_of_clarity.enabled&buff.clearcasting.up&option.not_behind&combo_points<5
# With the glyph, hold builders for Faerie Fire coming off cooldown in under
# half a second (unless energy is high): its free Shred is worth the wait.
actions+=/variable,name=ff_soon,value=glyph.omen_of_clarity.enabled&talent.omen_of_clarity.enabled&cooldown.faerie_fire_feral.remains>0&cooldown.faerie_fire_feral.remains<0.5&energy<80&!buff.clearcasting.up
actions+=/rake,if=!dot.rake.up&target.time_to_die>9&!variable.ff_soon
# ...and Faerie Fire on cooldown for a free Clearcasting (not when about to cap energy).
# With Embersoul (Whitemane's scythe: finishers give energy back) Berserk has
# more energy than GCDs, so Faerie Fire only below 15 energy during it.
actions+=/faerie_fire_feral,if=glyph.omen_of_clarity.enabled&talent.omen_of_clarity.enabled&!buff.clearcasting.up&energy<87&(set_bonus.embersoul<1|!buff.berserk.up|energy<15)
actions+=/ferocious_bite,if=combo_points=5&dot.rip.remains>5&buff.savage_roar.remains>5
actions+=/shred,if=!option.not_behind&combo_points<5&!variable.ff_soon
actions+=/mangle_cat,if=option.not_behind&combo_points<5&!variable.ff_soon
# At 5 points, Rip and Savage Roar too short for Bite but not due yet: pool
# energy until whichever runs out first, or Shred before energy caps. Lines
# are checked when they become usable, so without the wait nothing here would
# match and the display would go blank (or show a recharging trinket).
actions+=/variable,name=pool,value=dot.rip.remains-2,if=combo_points=5
actions+=/variable,name=pool,op=min,value=buff.savage_roar.remains-2,if=combo_points=5
actions+=/variable,name=pool,op=min,value=energy.time_to_70,if=combo_points=5
actions+=/wait,sec=variable.pool,if=combo_points=5
# (2.1, not 2: the wait ends at 2 seconds left, give or take rounding.)
actions+=/savage_roar,if=combo_points=5&buff.savage_roar.remains<2.1
actions+=/rip,if=combo_points=5&dot.rip.remains<2.1&target.time_to_die>10
actions+=/shred,if=!option.not_behind&energy>=65
actions+=/mangle_cat,if=option.not_behind&energy>=65

## Cooldowns
# Berserk right after Tiger's Fury (or when Tiger's Fury won't be back during
# it): Tiger's Fury can't be used while Berserk is up.
actions.cooldowns=berserk,if=buff.tigers_fury.up|cooldown.tigers_fury.remains>15
actions.cooldowns+=/berserking
actions.cooldowns+=/trinket1
actions.cooldowns+=/trinket2
actions.cooldowns+=/gloves
actions.cooldowns+=/potion,if=buff.bloodlust.up|buff.berserk.up|target.time_to_die<30

## 3+ targets
# Savage Roar up (it boosts Swipe too) at one point, built with Rake when Roar
# is about to run out: Rake's bleed is worth more than a Mangle. On packs of
# up to 4 Rake also stays on the target (there its bleed beats a Swipe). With
# the glyph, Faerie Fire's Clearcasting makes a Swipe free, and Swipe waits
# for a Faerie Fire under a second away.
actions.aoe=savage_roar,if=buff.savage_roar.remains<1&combo_points>=1
actions.aoe+=/rake,if=buff.savage_roar.remains<1&combo_points=0
actions.aoe+=/swipe_cat,if=buff.clearcasting.up
actions.aoe+=/rake,if=!dot.rake.up&active_enemies<=4&target.time_to_die>9
actions.aoe+=/faerie_fire_feral,if=glyph.omen_of_clarity.enabled&talent.omen_of_clarity.enabled&!buff.clearcasting.up&energy<87
actions.aoe+=/variable,name=ff_soon,value=glyph.omen_of_clarity.enabled&talent.omen_of_clarity.enabled&cooldown.faerie_fire_feral.remains>0&cooldown.faerie_fire_feral.remains<0.9&energy<80&!buff.clearcasting.up
actions.aoe+=/swipe_cat,if=!variable.ff_soon

## Bear tanking
actions.bear=berserk,if=toggle.cooldowns
actions.bear+=/enrage,if=toggle.short_cooldowns&rage<option.enrage_rage
# Defensives when health gets low (a setting).
actions.bear+=/survival_instincts,if=option.defensives&health.pct<30
actions.bear+=/barkskin,if=option.defensives&health.pct<50
actions.bear+=/trinket1,if=toggle.cooldowns
actions.bear+=/trinket2,if=toggle.cooldowns
actions.bear+=/gloves,if=toggle.cooldowns
# Spare rage goes into the next swing (on 3+ enemies, rage for Swipe first).
actions.bear+=/maul,if=rage>=option.maul_rage&active_enemies<3
actions.bear+=/maul,if=rage>=option.aoe_maul_rage&active_enemies>=3
actions.bear+=/run_action_list,name=bear_aoe,if=active_enemies>=3
actions.bear+=/mangle_bear
# Mangle is the biggest threat button: rather than filling with Lacerate,
# wait for it when it's under a second away.
actions.bear+=/wait,sec=cooldown.mangle_bear.remains,if=cooldown.mangle_bear.remains>0&cooldown.mangle_bear.remains<1
actions.bear+=/faerie_fire_feral
actions.bear+=/demoralizing_roar,if=option.demo_roar&!debuff.demoralizing_roar.up
actions.bear+=/lacerate,if=debuff.lacerate.stack<5|debuff.lacerate.remains<4
actions.bear+=/swipe_bear,if=rage>=option.swipe_rage
# Likewise Faerie Fire under 1.5 seconds away beats a filler Lacerate.
actions.bear+=/wait,sec=cooldown.faerie_fire_feral.remains,if=cooldown.faerie_fire_feral.remains>0&cooldown.faerie_fire_feral.remains<1.5
actions.bear+=/lacerate

## Bear, 3+ targets
# Swipe on every GCD it can: the lowest-threat mob gets the most that way
# (Mangle in Berserk was tried and costs it threat).
actions.bear_aoe=swipe_bear
actions.bear_aoe+=/demoralizing_roar,if=option.demo_roar&!debuff.demoralizing_roar.up
actions.bear_aoe+=/mangle_bear
actions.bear_aoe+=/faerie_fire_feral
actions.bear_aoe+=/lacerate
]], {
    { key = "not_behind", name = "Not behind the target", type = "toggle", default = false,
      desc = "Mangle instead of Shred, e.g. on a boss you can't get behind." },
    { key = "maul_rage", name = "Bear: Maul at rage", type = "range", default = 25, min = 15, max = 100, step = 5,
      desc = "Queue Maul from this much rage (1-2 enemies)." },
    { key = "aoe_maul_rage", name = "Bear: Maul at rage (3+ enemies)", type = "range", default = 40, min = 15, max = 100, step = 5,
      desc = "Queue Maul from this much rage on 3+ enemies, keeping rage for Swipe." },
    { key = "swipe_rage", name = "Bear: Swipe filler at rage", type = "range", default = 40, min = 15, max = 100, step = 5,
      desc = "On one target, Swipe (Bear) as filler from this much rage (otherwise Lacerate)." },
    { key = "enrage_rage", name = "Bear: Enrage below rage", type = "range", default = 20, min = 0, max = 100, step = 5,
      desc = "Use Enrage when rage is below this (0 never suggests it)." },
    { key = "demo_roar", name = "Bear: keep Demoralizing Roar up", type = "toggle", default = true,
      desc = "Turn off when another tank or a Warrior keeps the attack power debuff up." },
    { key = "defensives", name = "Bear: defensives at low health", type = "toggle", default = true,
      desc = "Survival Instincts below 30% health, Barkskin below 50%." },
})
