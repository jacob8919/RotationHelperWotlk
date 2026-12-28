local ADDON_NAME, ns = ...

-- Default Protection Paladin (tank) priority for 3.3.5a: the "969" rotation.
--
-- Two buttons with a 6 second cooldown, Shield of Righteousness and Hammer
-- of the Righteous, alternate 3 seconds apart; every GCD between them goes
-- to one of three buttons used every 9 seconds: Holy Shield, Consecration
-- and Judgement (8 second cooldowns, with Improved Judgements). That fills
-- every GCD:  ShoR - 9 - HotR - 9 - ShoR - 9 - HotR - 9 ...
--
-- The same rules as WoWSims' Protection Paladin rotation:
--   - a 6 second button only goes when the other one is at most 3 seconds
--     away (a little more, so a shorter spell GCD doesn't break the rhythm);
--     otherwise the GCD belongs to a 9;
--   - a 6 that's due within half a second of the GCD ending is waited for,
--     rather than pushing it back a whole GCD behind a 9;
--   - Hammer of Wrath below 20% takes a 9's place.
-- Holy Shield goes first among the 9s when it's about to run out, so the
-- block chance never drops. Divine Plea is cast once and kept up by your
-- melee hits (Guarded by the Light). Avenger's Shield opens the fight and
-- otherwise only fills a GCD nothing else wants.
--
-- 3+ enemies: the same rhythm, which wastes no GCD, with the area damage
-- first: Hammer of the Righteous opens, Consecration leads the 9s, and Holy
-- Wrath (undead and demons) and Avenger's Shield (unless glyphed to hit one
-- target) go before Judgement.
--
-- Righteous Fury and a seal are asked for when missing (any seal counts;
-- Seal of Vengeance or Corruption is suggested). Divine Protection comes up
-- at low health (a setting), off the GCD, unless Forbearance is on you.
ns.RegisterAPL("PALADIN", "protection", "Protection (default)", [[
## Out of combat
actions.precombat=righteous_fury,if=option.righteous_fury&!buff.righteous_fury.up
actions.precombat+=/seal_of_vengeance,if=!buff.seal.up
actions.precombat+=/seal_of_corruption,if=!buff.seal.up
# With a pull timer (DBM/BigWigs or /rh pull): Sacred Shield (if you keep it
# up), Holy Shield 3 seconds out, Divine Plea and a potion right at the pull.
actions.precombat+=/sacred_shield,if=option.sacred_shield&pull.active&pull.remains<=6&buff.sacred_shield.remains<20
actions.precombat+=/holy_shield,if=pull.active&pull.remains<=3
actions.precombat+=/divine_plea,if=pull.active&pull.remains<=1.5&!buff.divine_plea.up
actions.precombat+=/potion,if=toggle.cooldowns&pull.active&pull.remains<=1.5

## Main priority
actions=righteous_fury,if=option.righteous_fury&!buff.righteous_fury.up
actions+=/seal_of_vengeance,if=!buff.seal.up
actions+=/seal_of_corruption,if=!buff.seal.up
# Half damage for 12 seconds when your health gets low (off the GCD).
actions+=/divine_protection,if=health.pct<option.divine_protection_health
# Big cooldowns follow the CD toggle (bosses only by default).
actions+=/call_action_list,name=cooldowns,if=toggle.cooldowns
# The pull: Avenger's Shield from range.
actions+=/avengers_shield,if=time<2
# The 6s: each goes only when the other is at most 3 seconds away, which
# keeps them 3 seconds apart with a GCD for a 9 in between. On 3+ enemies
# Hammer of the Righteous goes first when both are ready.
actions+=/hammer_of_the_righteous,if=active_enemies>=3&cooldown.shield_of_righteousness.remains<=3.2
actions+=/shield_of_righteousness,if=cooldown.hammer_of_the_righteous.remains<=3.2
actions+=/hammer_of_the_righteous,if=cooldown.shield_of_righteousness.remains<=3.2
# A 6 whose turn it is, due within half a second of the GCD ending: wait for
# it instead of pushing it a whole GCD back behind a 9.
actions+=/wait,sec=cooldown.shield_of_righteousness.remains,if=cooldown.shield_of_righteousness.remains>gcd.remains&cooldown.shield_of_righteousness.remains<=gcd.remains+0.5&cooldown.hammer_of_the_righteous.remains-cooldown.shield_of_righteousness.remains<=3.2
actions+=/wait,sec=cooldown.hammer_of_the_righteous.remains,if=cooldown.hammer_of_the_righteous.remains>gcd.remains&cooldown.hammer_of_the_righteous.remains<=gcd.remains+0.5&cooldown.shield_of_righteousness.remains-cooldown.hammer_of_the_righteous.remains<=3.2
# The 9s. Holy Shield first when it would run out before the next one.
actions+=/holy_shield,if=buff.holy_shield.remains<3
# Divine Plea: once it's up your melee hits keep it up (Guarded by the
# Light). Threat first on the pull, unless mana is already short.
actions+=/divine_plea,if=!buff.divine_plea.up&(talent.guarded_by_the_light.enabled&(time>8|mana.pct<50)|mana.pct<40)
actions+=/sacred_shield,if=option.sacred_shield&!buff.sacred_shield.up
actions+=/hammer_of_wrath,if=target.health.pct<20
# On 1-2 enemies Consecration is the first thing to drop when mana is short.
actions+=/consecration,if=active_enemies>=3|mana.pct>=option.consecration_mana
actions+=/holy_shield
actions+=/holy_wrath,if=active_enemies>=3&(target.type.undead|target.type.demon)
# With the glyph it only hits one target.
actions+=/avengers_shield,if=active_enemies>=3&!glyph.avengers_shield.enabled
actions+=/judgement
# Nothing above is ready: fill the GCD.
actions+=/avengers_shield
actions+=/holy_wrath,if=target.type.undead|target.type.demon
actions+=/shield_of_righteousness
actions+=/hammer_of_the_righteous

## Cooldowns
# Avenging Wrath for threat (a setting: Divine Protection can't be used for
# 30 seconds after it).
actions.cooldowns=avenging_wrath,if=option.avenging_wrath
actions.cooldowns+=/trinket1
actions.cooldowns+=/trinket2
actions.cooldowns+=/gloves
]], {
    { key = "divine_protection_health", name = "Divine Protection below health %", type = "range", default = 35,
      min = 0, max = 100, step = 5, desc = "Suggest Divine Protection when your health is below this (0 never suggests it)." },
    { key = "sacred_shield", name = "Keep Sacred Shield on yourself", type = "toggle", default = false,
      desc = "Recast Sacred Shield when it's not on you. Leave off when a Holy Paladin keeps theirs on you." },
    { key = "avenging_wrath", name = "Avenging Wrath for threat", type = "toggle", default = true,
      desc = "Suggest Avenging Wrath with the cooldowns. Divine Protection can't be used for 30 seconds after it." },
    { key = "consecration_mana", name = "Consecration above mana %", type = "range", default = 20,
      min = 0, max = 100, step = 5, desc = "On 1-2 enemies, skip Consecration below this much mana, keeping it for the cheaper buttons (0 always uses it)." },
    { key = "righteous_fury", name = "Remind me of Righteous Fury", type = "toggle", default = true,
      desc = "Suggest Righteous Fury when it's missing. Turn off when you're not tanking." },
})
