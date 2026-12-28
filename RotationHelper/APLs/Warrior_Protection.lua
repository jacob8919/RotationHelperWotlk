local ADDON_NAME, ns = ...

-- Default Protection Warrior (tank) priority for 3.3.5a on Whitemane, where
-- the tree was reworked ("Rebuffed", see docs/WHITEMANE.md). Threat first:
-- measured with Whitemane's WoWSims (tools/wowsims-protwar).
--
-- One enemy:
--   Concussion Blow on a boss. On Whitemane it hits seven times as hard on
--     targets that can't be stunned, which makes it the hardest hit there is
--     (15-20% more threat than a rotation without it).
--   Shield Slam, then Revenge.
--   Thunder Clap and Demoralizing Shout when their debuffs run out.
--   Shockwave, then Devastate to fill the rest; Heroic Throw when there's
--     no rage for anything.
--   Heroic Strike on the next swing with rage to spare.
--
-- Two or more: Cleave instead of Heroic Strike, and Thunder Clap and
-- Shockwave first, on cooldown. With Blood and Thunder each Thunder Clap
-- also puts Rend on everything it hits, so Rend never needs a button.
--
-- Shield Block is used on cooldown (a setting): it doubles the block value
-- for 10 seconds, which is Shield Slam damage as much as it is mitigation.
-- Last Stand and Shield Wall come up at low health (settings), and
-- Defensive Stance and your shout when they're missing.
ns.RegisterAPL("WARRIOR", "protection", "Protection (default)", [[
## Out of combat
actions.precombat=defensive_stance,if=option.defensive_stance&!stance.defensive
# Rage for the shout.
actions.precombat+=/bloodrage,if=rage<10&(option.shout.commanding&!buff.commanding_shout.up|option.shout.battle&!buff.battle_shout.up&!buff.blessing_of_might.up)
actions.precombat+=/commanding_shout,if=option.shout.commanding&!buff.commanding_shout.up
actions.precombat+=/battle_shout,if=option.shout.battle&!buff.battle_shout.up&!buff.blessing_of_might.up
# With a pull timer (DBM/BigWigs or /rh pull): Shield Block and a potion
# right at the pull.
actions.precombat+=/shield_block,if=option.shield_block&pull.active&pull.remains<=1.5
actions.precombat+=/potion,if=toggle.cooldowns&pull.active&pull.remains<=1.5

## Main priority
actions=defensive_stance,if=option.defensive_stance&!stance.defensive
# Off the GCD: the defensive cooldowns at low health, Shield Block on
# cooldown once the fight is on, Bloodrage when rage is short.
actions+=/last_stand,if=health.pct<option.last_stand_health
actions+=/shield_wall,if=health.pct<option.shield_wall_health
actions+=/shield_block,if=option.shield_block&time>0
actions+=/bloodrage,if=toggle.short_cooldowns&rage<30
# Trinkets follow the CD toggle (bosses only by default).
actions+=/call_action_list,name=cooldowns,if=toggle.cooldowns
# On the next swing, with rage to spare.
actions+=/cleave,if=active_enemies>=2&rage>=option.cleave_rage
actions+=/heroic_strike,if=active_enemies<2&rage>=option.hs_rage
actions+=/run_action_list,name=aoe,if=active_enemies>=2
# Seven times the damage on a target that can't be stunned.
actions+=/concussion_blow,if=target.boss
actions+=/shield_slam
actions+=/revenge
# The debuffs, before they run out.
actions+=/thunder_clap,if=debuff.thunder_clap.remains<3
actions+=/demoralizing_shout,if=option.demo_shout&debuff.demoralizing_shout.remains<3&target.time_to_die>8
actions+=/shockwave
actions+=/commanding_shout,if=option.shout.commanding&!buff.commanding_shout.up
actions+=/battle_shout,if=option.shout.battle&!buff.battle_shout.up&!buff.blessing_of_might.up
# Anything else: a stun, and about what a Devastate does.
actions+=/concussion_blow
actions+=/devastate
# No rage for anything: it costs none.
actions+=/heroic_throw

## Two or more enemies
# What hits all of them first; Revenge hits two (Improved Revenge).
actions.aoe=thunder_clap
actions.aoe+=/shockwave
actions.aoe+=/revenge
actions.aoe+=/concussion_blow,if=target.boss
actions.aoe+=/shield_slam
actions.aoe+=/commanding_shout,if=option.shout.commanding&!buff.commanding_shout.up
actions.aoe+=/battle_shout,if=option.shout.battle&!buff.battle_shout.up&!buff.blessing_of_might.up
actions.aoe+=/demoralizing_shout,if=option.demo_shout&debuff.demoralizing_shout.remains<3&target.time_to_die>8
actions.aoe+=/concussion_blow
actions.aoe+=/devastate
actions.aoe+=/heroic_throw

## Cooldowns
actions.cooldowns=trinket1
actions.cooldowns+=/trinket2
actions.cooldowns+=/gloves
]], {
    { key = "hs_rage", name = "Heroic Strike at rage", type = "range", default = 40, min = 20, max = 100, step = 5,
      desc = "Queue Heroic Strike (one enemy) from this much rage. 30 is a touch better on a raid boss, where rage never runs out (+0.2% threat); 40-50 everywhere else (+1 to 1.5%)." },
    { key = "cleave_rage", name = "Cleave at rage", type = "range", default = 40, min = 20, max = 100, step = 5,
      desc = "Queue Cleave (two or more enemies) from this much rage." },
    { key = "shield_block", name = "Shield Block on cooldown", type = "toggle", default = true,
      desc = "Suggest Shield Block whenever it's ready: 2-3% more threat (Shield Slam hits with the doubled block value) on top of the blocking. Turn off to keep it for the big hits yourself." },
    { key = "demo_shout", name = "Keep Demoralizing Shout up", type = "toggle", default = true,
      desc = "Recast Demoralizing Shout when it runs out. It costs almost 3% threat. Someone else's shout or a bear's Demoralizing Roar is seen and not overwritten; turn this off when the debuff comes from a source the addon doesn't see (a Warlock's Curse of Weakness, a Paladin's Vindication)." },
    { key = "shout", name = "Shout", type = "select", default = "commanding",
      values = { commanding = "Commanding Shout", battle = "Battle Shout", none = "None (someone else shouts)" },
      desc = "The shout to keep up." },
    { key = "last_stand_health", name = "Last Stand below health %", type = "range", default = 30,
      min = 0, max = 100, step = 5, desc = "Suggest Last Stand when your health is below this (0 never suggests it)." },
    { key = "shield_wall_health", name = "Shield Wall below health %", type = "range", default = 20,
      min = 0, max = 100, step = 5, desc = "Suggest Shield Wall when your health is below this (0 never suggests it)." },
    { key = "defensive_stance", name = "Remind me of Defensive Stance", type = "toggle", default = true,
      desc = "Suggest Defensive Stance when you're not in it." },
})
