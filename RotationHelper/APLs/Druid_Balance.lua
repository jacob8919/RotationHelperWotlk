local ADDON_NAME, ns = ...

-- Default Balance Druid priority for 3.3.5a:
--   Faerie Fire (unless someone's is up) > Insect Swarm > Moonfire (only with
--   the Glyph of Starfire or 2 pieces of Tier 9) >
--   Starfire in Lunar Eclipse / Wrath in Solar Eclipse >
--   between eclipses: keep casting the spell of the last one (Starfire after
--   Lunar, to proc Solar; Wrath after Solar, to proc Lunar)
-- Starfall on cooldown (trash too), Force of Nature with the big cooldowns.
-- The rules were measured with WoWSims (tools/wowsims-balance, docs/WHITEMANE.md).
ns.RegisterAPL("DRUID", "balance", "Balance (default)", [[
## Out of combat
actions.precombat=moonkin_form,if=!buff.moonkin_form.up
actions.precombat+=/potion,if=toggle.cooldowns&pull.active&pull.remains<=1.5

## Main priority
actions=moonkin_form,if=!buff.moonkin_form.up
# Big cooldowns follow the CD toggle (bosses only by default).
actions+=/call_action_list,name=cooldowns,if=toggle.cooldowns
actions+=/starfall,if=toggle.short_cooldowns
# Hurricane overtakes the rest at 4 enemies in early gear and at 7 in the best (a setting).
actions+=/hurricane,if=active_enemies>=option.hurricane_enemies
actions+=/faerie_fire,if=!debuff.faerie_fire.up
actions+=/insect_swarm,if=!dot.insect_swarm.up&target.time_to_die>8
# Moonfire costs a cast every 15 seconds, more than it gives back, unless
# Starfire keeps it going (its glyph) or its ticks crit (2 pieces of Tier 9).
actions+=/moonfire,if=!dot.moonfire.up&target.time_to_die>8&(option.moonfire.always|option.moonfire.auto&(glyph.starfire.enabled|set_bonus.tier9_balance>=2))
actions+=/starfire,if=buff.lunar_eclipse.up
actions+=/wrath,if=buff.solar_eclipse.up
# Between eclipses: the spell of the last one, which procs the other.
actions+=/starfire,if=last.lunar_eclipse
actions+=/moonfire,if=moving
actions+=/wrath

## Cooldowns
actions.cooldowns=force_of_nature
actions.cooldowns+=/berserking
actions.cooldowns+=/trinket1
actions.cooldowns+=/trinket2
actions.cooldowns+=/gloves
# A Potion of Speed is worth the most in a Lunar Eclipse: every cast in it is a Starfire.
actions.cooldowns+=/potion,if=buff.bloodlust.up|buff.lunar_eclipse.remains>8|target.time_to_die<30
]], {
    { key = "moonfire", name = "Moonfire", type = "select", default = "auto",
      values = { auto = "With the Glyph of Starfire or 2 pieces of Tier 9", always = "Always keep it up",
          never = "Only while moving" },
      desc = "Keeping Moonfire up costs a cast every 15 seconds. It pays with the Glyph of Starfire (Starfire keeps it going) or 2 pieces of Tier 9 (its ticks can crit); without them Wrath and Starfire do more." },
    { key = "hurricane_enemies", name = "Hurricane from this many enemies", type = "range", default = 5,
      min = 3, max = 10, step = 1,
      desc = "Hurricane does the same to every enemy whatever your gear, so the better your gear, the more enemies it takes: about 4 in Naxxramas and Ulduar gear, 6 in Trial of the Crusader gear, 7 in Icecrown gear." },
})
