local ADDON_NAME, ns = ...

-- Default Shadow Priest priority for 3.3.5a:
--   Shadowfiend on cooldown > Vampiric Touch (recast so it lands as the old one
--   ends) > Devouring Plague > Mind Blast > Shadow Word: Pain (Mind Flay keeps
--   it up with Pain and Suffering) > Mind Flay
-- With 3 or more enemies Mind Sear takes over from Mind Flay and Mind Blast.
-- Casts wait for the cast before; Mind Flay is cut short after a tick for
-- anything above it. While moving only instants are suggested (Shadow Word: Death).
-- The rules were measured with WoWSims (tools/wowsims-shadow, docs/WHITEMANE.md).
ns.RegisterAPL("PRIEST", "shadow", "Shadow (default)", [[
## Out of combat
actions.precombat=shadowform,if=!buff.shadowform.up
actions.precombat+=/inner_fire,if=!buff.inner_fire.up
actions.precombat+=/vampiric_embrace,if=!buff.vampiric_embrace.up
actions.precombat+=/potion,if=toggle.cooldowns&pull.active&pull.remains<=1.5

## Main priority
actions=shadowform,if=!buff.shadowform.up
# Big cooldowns follow the CD toggle (bosses only by default).
actions+=/call_action_list,name=cooldowns,if=toggle.cooldowns
# Mana (used on trash too).
actions+=/shadowfiend,if=mana.pct<50
actions+=/dispersion,if=mana.pct<10
actions+=/run_action_list,name=aoe,if=active_enemies>=3
# Mind Flay is cut after a tick when something above it is due. Vampiric
# Touch when the new one would land as the old one ends, and no sooner: an
# early one throws away the old one's last tick. Devouring Plague if it would
# run out during a whole Mind Flay.
actions+=/vampiric_touch,if=dot.vampiric_touch.remains<=action.vampiric_touch.cast_time&target.time_to_die>6
actions+=/devouring_plague,if=dot.devouring_plague.remains<action.mind_flay.cast_time&target.time_to_die>8
actions+=/mind_blast
# Once up, Mind Flay keeps it going (Pain and Suffering).
actions+=/shadow_word_pain,if=!dot.shadow_word_pain.up&target.time_to_die>6
actions+=/shadow_word_death,if=moving
actions+=/mind_flay

## Cooldowns
# Shadowfiend is damage first: on cooldown it comes out twice in a long fight,
# and the first one catches Bloodlust and the opening trinkets.
actions.cooldowns=shadowfiend,if=option.shadowfiend&target.time_to_die>15
actions.cooldowns+=/berserking
actions.cooldowns+=/trinket1
actions.cooldowns+=/trinket2
actions.cooldowns+=/gloves
actions.cooldowns+=/potion,if=buff.bloodlust.up|target.time_to_die<30

## 3+ targets: Mind Sear (it doesn't hit the target itself, which keeps its DoTs
## while they still pay: all three up to 4 enemies, none from 6)
actions.aoe=vampiric_touch,if=active_enemies<=5&dot.vampiric_touch.remains<=action.vampiric_touch.cast_time&target.time_to_die>6
actions.aoe+=/devouring_plague,if=active_enemies<=5&!dot.devouring_plague.up&target.time_to_die>8
actions.aoe+=/shadow_word_pain,if=active_enemies<=4&!dot.shadow_word_pain.up&target.time_to_die>6
actions.aoe+=/shadow_word_death,if=moving
actions.aoe+=/mind_sear
]], {
    { key = "shadowfiend", type = "toggle", default = true, name = "Shadowfiend on cooldown",
      desc = "Use Shadowfiend as a damage cooldown, whenever it is ready (with the CD toggle). Off: only below 50% mana." },
})
