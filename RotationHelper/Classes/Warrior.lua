local ADDON_NAME, ns = ...

-- Warrior data for 3.3.5a. Spell IDs are the highest rank.
--
-- Rage (`rage`, `rageCost`, `rageGain`): costs are checked like runic power,
-- but rage keeps coming in from white hits, so an ability short on rage
-- waits for the expected income (learned during the fight; `rageIncome`
-- per second until there's data). See Classes/DeathKnight.lua for the
-- other ability fields; `nextSwing` marks on-next-swing attacks (Heroic
-- Strike, Cleave), which aren't suggested again while one is queued.

-- Intensify Rage: -11% cooldown per rank on Bloodrage, Berserker Rage,
-- Recklessness and Death Wish.
local function IntensifyRage(base)
    return function(spec) return base * (1 - 0.11 * spec:TalentRank("intensify_rage")) end
end

-- Protection: the debuffs the fight review reports, with Demoralizing Shout
-- only while the rotation keeps it up (a setting).
local PROTECTION_DEBUFFS, PROTECTION_DEBUFFS_NO_DEMO = { "thunder_clap", "demoralizing_shout" }, { "thunder_clap" }
local function ProtectionDebuffs()
    if ns.APLOptions.Get("protection", "demo_shout") == false then return PROTECTION_DEBUFFS_NO_DEMO end
    return PROTECTION_DEBUFFS
end

ns.RegisterClass("WARRIOR", {
    -- A spell with no cooldown; its cooldown is the GCD.
    gcdSpell = 1715, -- Hamstring
    rageIncome = 12, -- rage per second in combat until the real income is known
    -- Pummel needs Berserker Stance; a tank in Defensive Stance has Shield Bash.
    interrupt = { arms = "pummel", fury = "pummel", protection = "shield_bash" },
    procs = { "bloodsurge", "taste_for_blood", "sudden_death", "sword_and_board" },
    majorCooldowns = { "death_wish", "recklessness", "bladestorm" },
    reviewDebuffs = { arms = { "rend" }, protection = ProtectionDebuffs },
    -- Stance expected before a pull, per spec (1 battle, 2 defensive, 3 berserker).
    prepullForm = {
        arms = { form = 1, label = "Battle Stance" },
        fury = { form = 3, label = "Berserker Stance" },
        protection = { form = 2, label = "Defensive Stance" },
    },

    -- For the simulator: rage income of 15 per second, Berserker Stance, and
    -- Bloodsurge (Slam!) from Bloodthirst, Whirlwind and Heroic Strike hits.
    simPower = { type = "rage", max = 100, start = 20, regen = 15 },
    simForm = { arms = 1, fury = 3, protection = 2 },
    -- Seconds between main-hand swings (a queued Heroic Strike lands on the next).
    simSwing = { arms = 3.3, fury = 2.5, protection = 1.6 },
    simProcs = {
        { aura = "bloodsurge", duration = 5, on = { bloodthirst = true, whirlwind = true, heroic_strike = true },
          chance = function(spec) return ({ 0.07, 0.13, 0.20 })[spec:TalentRank("bloodsurge")] or 0 end },
        -- Arms: Taste for Blood from Rend ticks (at most one every 6 seconds),
        -- Sudden Death from melee hits.
        { aura = "taste_for_blood", duration = 9,
          perMinute = function(spec) return 3.3 * spec:TalentRank("taste_for_blood") end },
        { aura = "sudden_death", duration = 10,
          perMinute = function(spec) return spec:TalentRank("sudden_death") end },
        -- Protection: a tank blocks, dodges or parries most swings, so Revenge
        -- is nearly always lit; Sword and Board from Devastate and Revenge.
        { usable = "revenge", perMinute = function(spec) return spec.key == "protection" and 40 or 0 end },
        { aura = "sword_and_board", duration = 5, resetCooldown = "shield_slam",
          on = { devastate = true, revenge = true },
          chance = function(spec) return 0.1 * spec:TalentRank("sword_and_board") end },
    },

    specs = { arms = true, fury = true, protection = true },

    abilities = {
        bloodthirst = { id = 23881, rage = 20, cooldown = 4 },
        -- Glyph of Whirlwind: -2 seconds.
        whirlwind = { id = 1680, rage = 25, cooldown = 10, requiresForm = 3,
            cooldownFn = function(spec) return spec:HasGlyph("whirlwind") and 8 or 10 end },
        -- A 1.5s cast, instant with Bloodsurge (the rotation only uses it then).
        slam = { id = 47475, rage = 15, consumes = { "bloodsurge" } },
        -- Below 20% health, or any time with Sudden Death (the rotation checks);
        -- uses up to 30 extra rage for more damage.
        execute = { id = 47471, rage = 15, consumes = { "sudden_death" },
            apply = function(s, spec, fx) s.power = math.max(0, s.power - 30) end },
        -- On the next swing; Improved Heroic Strike: -1 rage per rank.
        heroic_strike = { id = 47450, offGcd = true, nextSwing = true,
            rageCost = function(spec) return 15 - spec:TalentRank("improved_heroic_strike") end },
        cleave = { id = 47520, rage = 20, offGcd = true, nextSwing = true },
        battle_shout = { id = 47436, rage = 10,
            apply = function(s, spec, fx) fx.ApplyBuff(s, "battle_shout", 120) end },
        commanding_shout = { id = 47440, rage = 10,
            apply = function(s, spec, fx) fx.ApplyBuff(s, "commanding_shout", 120) end },
        -- 20 rage (10 at once, 10 over 10 seconds).
        bloodrage = { id = 2687, cooldown = 60, cooldownFn = IntensifyRage(60), offGcd = true,
            rageGain = function(spec) return 20 end },
        -- Improved Berserker Rage: 10 rage per rank.
        berserker_rage = { id = 18499, cooldown = 30, cooldownFn = IntensifyRage(30), offGcd = true,
            rageGain = function(spec) return 10 * spec:TalentRank("improved_berserker_rage") end,
            apply = function(s, spec, fx) fx.ApplyBuff(s, "berserker_rage", 10) end },
        death_wish = { id = 12292, rage = 10, cooldown = 180, cooldownFn = IntensifyRage(180), offGcd = true,
            apply = function(s, spec, fx) fx.ApplyBuff(s, "death_wish", 30) end },
        recklessness = { id = 1719, cooldown = 300, cooldownFn = IntensifyRage(300), offGcd = true, requiresForm = 3,
            apply = function(s, spec, fx) fx.ApplyBuff(s, "recklessness", 12, 3) end },
        pummel = { id = 6552, rage = 10, cooldown = 10, offGcd = true, requiresForm = 3 },
        -- Only after a kill (usable when the game allows it).
        victory_rush = { id = 34428, reactive = true },

        -- Arms
        -- Improved Mortal Strike: -1 second at 3/3.
        mortal_strike = { id = 47486, rage = 30, cooldown = 6,
            cooldownFn = function(spec) return 6 - spec:TalentRank("improved_mortal_strike") / 3 end },
        -- Glyph of Rending: +6 seconds.
        rend = { id = 47465, rage = 10,
            apply = function(s, spec, fx) fx.ApplyDebuff(s, "rend", spec:HasGlyph("rending") and 21 or 15) end },
        -- Battle Stance; after the target dodges, or with Taste for Blood.
        -- Unrelenting Assault: -2 seconds cooldown per rank.
        overpower = { id = 7384, rage = 5, cooldown = 5, requiresForm = 1, reactive = true,
            usableWith = "taste_for_blood", consumes = { "taste_for_blood" },
            cooldownFn = function(spec) return 5 - 2 * spec:TalentRank("unrelenting_assault") end },
        -- 6 seconds of spinning: nothing else can be used meanwhile.
        -- Glyph of Bladestorm: -15 seconds.
        bladestorm = { id = 46924, rage = 25, cooldown = 90,
            cooldownFn = function(spec) return spec:HasGlyph("bladestorm") and 75 or 90 end,
            apply = function(s, spec, fx) s.gcdEnd = math.max(s.gcdEnd, s.now + 6) end },
        -- Glyph of Sweeping Strikes: no rage cost.
        sweeping_strikes = { id = 12328, cooldown = 30, offGcd = true,
            rageCost = function(spec) return spec:HasGlyph("sweeping_strikes") and 0 or 30 end,
            apply = function(s, spec, fx) fx.ApplyBuff(s, "sweeping_strikes", 10) end },

        -- Protection (Whitemane's changes are in docs/WHITEMANE.md)
        -- Free with Sword and Board, which also resets its cooldown.
        shield_slam = { id = 47488, rage = 20, cooldown = 6, freeWith = "sword_and_board" },
        -- Defensive Stance, after a block, dodge or parry.
        revenge = { id = 57823, rage = 5, cooldown = 5, requiresForm = 2, reactive = true },
        -- Puncture: -1 rage per rank.
        devastate = { id = 47498,
            rageCost = function(spec) return 15 - spec:TalentRank("puncture") end },
        -- Improved Thunder Clap: -1/2/4 rage. Whitemane's Blood and Thunder
        -- (2/2: always) puts Rend on every enemy it hits.
        thunder_clap = { id = 47502, cooldown = 6,
            rageCost = function(spec) return 20 - (({ 1, 2, 4 })[spec:TalentRank("improved_thunder_clap")] or 0) end,
            apply = function(s, spec, fx)
                fx.ApplyDebuff(s, "thunder_clap", 30)
                if spec:TalentRank("blood_and_thunder") >= 2 then
                    fx.ApplyDebuff(s, "rend", spec:HasGlyph("rending") and 21 or 15)
                end
            end },
        -- Booming Voice: +25% duration per rank.
        demoralizing_shout = { id = 47437, rage = 10,
            apply = function(s, spec, fx)
                fx.ApplyDebuff(s, "demoralizing_shout", 30 * (1 + 0.25 * spec:TalentRank("booming_voice")))
            end },
        -- A 5 second stun; on Whitemane it hits seven times as hard on
        -- targets that can't be stunned (bosses).
        concussion_blow = { id = 12809, rage = 15, cooldown = 30 },
        -- A cone in front of you. Glyph of Shockwave: -3 seconds.
        shockwave = { id = 46968, rage = 15, cooldown = 20,
            cooldownFn = function(spec) return spec:HasGlyph("shockwave") and 17 or 20 end },
        -- 10 seconds of blocking everything for twice as much, which is also
        -- Shield Slam damage. Shield Mastery: -10 seconds per rank.
        shield_block = { id = 2565, cooldown = 60, offGcd = true, requiresForm = 2,
            cooldownFn = function(spec) return 60 - 10 * spec:TalentRank("shield_mastery") end,
            apply = function(s, spec, fx) fx.ApplyBuff(s, "shield_block", 10) end },
        -- Glyph of Last Stand: -1 minute.
        last_stand = { id = 12975, cooldown = 180, offGcd = true,
            cooldownFn = function(spec) return spec:HasGlyph("last_stand") and 120 or 180 end,
            apply = function(s, spec, fx) fx.ApplyBuff(s, "last_stand", 20) end },
        -- Improved Disciplines: -30 seconds per rank; Glyph of Shield Wall: -2 minutes.
        shield_wall = { id = 871, cooldown = 300, offGcd = true, requiresForm = 2,
            cooldownFn = function(spec)
                return 300 - 30 * spec:TalentRank("improved_disciplines") - (spec:HasGlyph("shield_wall") and 120 or 0)
            end,
            apply = function(s, spec, fx) fx.ApplyBuff(s, "shield_wall", 12) end },
        -- Thrown from range, no rage.
        heroic_throw = { id = 57755, cooldown = 60 },
        -- Stances share a 1 second cooldown and aren't on the GCD.
        defensive_stance = { id = 71, cooldown = 1, offGcd = true,
            apply = function(s, spec, fx) s.form = 2 end },
        -- The interrupt with a shield (Battle or Defensive Stance).
        shield_bash = { id = 72, rage = 10, cooldown = 12, offGcd = true },
    },

    auras = {
        bloodsurge = { id = 46916 },          -- "Slam!": next Slam is instant
        taste_for_blood = { id = 60503 },     -- Overpower usable
        sudden_death = { id = 52437 },        -- Execute usable at any health
        sweeping_strikes = { id = 12328 },
        rend = { id = 47465, debuff = true },
        death_wish = { id = 12292 },
        recklessness = { id = 1719 },
        berserker_rage = { id = 18499 },
        battle_shout = { id = 47436 },
        commanding_shout = { id = 47440 },
        blessing_of_might = { ids = { 48932, 48934 } }, -- replaces Battle Shout
        -- Protection
        sword_and_board = { id = 50227 },      -- Shield Slam ready and free
        shield_block = { id = 2565 },
        last_stand = { id = 12976 },
        shield_wall = { id = 871 },
        -- The slow and the attack power debuff count from anyone (another
        -- warrior, or a bear's Demoralizing Roar).
        thunder_clap = { id = 47502, debuff = true, anySource = true },
        demoralizing_shout = { ids = { 47437, 48560 }, debuff = true, anySource = true },
        bloodlust = { ids = { 2825, 32182 } },
    },
})
