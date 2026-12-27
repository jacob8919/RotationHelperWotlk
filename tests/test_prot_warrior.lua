-- Protection Warrior (tank) on Whitemane: Concussion Blow first on bosses,
-- Shield Slam, Revenge, the debuffs, Shockwave, Devastate; Cleave and Thunder
-- Clap on cooldown on two or more enemies.
local T = require("testlib")
local test, eq, truthy, falsy, newAddon = T.test, T.eq, T.truthy, T.falsy, T.newAddon

local SPELLS = { "Shield Slam", "Revenge", "Devastate", "Thunder Clap", "Demoralizing Shout", "Concussion Blow",
    "Shockwave", "Shield Block", "Last Stand", "Shield Wall", "Heroic Throw", "Defensive Stance", "Shield Bash",
    "Heroic Strike", "Cleave", "Commanding Shout", "Battle Shout", "Bloodrage", "Hamstring" }

local GLYPH_SHOCKWAVE = 63325

local function near(actual, expected, what, tolerance)
    if type(actual) ~= "number" or math.abs(actual - expected) > (tolerance or 1e-6) then
        error(("%s: expected %s, got %s"):format(what, tostring(expected), tostring(actual)), 2)
    end
end

-- A deep Protection tank in Defensive Stance, in combat with a boss, with 30
-- rage (under the Heroic Strike setting), Commanding Shout up, Thunder Clap
-- and Demoralizing Shout on the boss, Revenge lit and Shield Block on
-- cooldown.
-- opts: rage, form, outOfCombat, trash (the target is no boss), noShout,
-- noDebuffs, noRevenge, blockReady, cooldowns, enemies, without = { spell
-- names not learned }, protection = { the Protection talents }, glyph.
local function Fight(opts)
    opts = opts or {}
    local s, RH = newAddon({ class = "WARRIOR" })
    s.talentTabs = {
        { name = "Arms", talents = { { "Improved Heroic Strike", 3 } } },
        { name = "Fury", talents = {} },
        { name = "Protection", talents = opts.protection or { { "Improved Thunder Clap", 3 }, { "Shield Mastery", 2 },
            { "Concussion Blow", 1 }, { "Devastate", 1 }, { "Blood and Thunder", 2 }, { "Sword and Board", 3 },
            { "Shockwave", 1 }, { "Vitality", 3 } } },
    }
    s.power = { type = 1, current = opts.rage or 30, max = 100 }
    s.form = opts.form or 2
    local skip = {}
    for _, name in ipairs(opts.without or {}) do skip[name] = true end
    for _, name in ipairs(SPELLS) do
        if not skip[name] then s:Learn(name) end
    end
    s.hasTarget = true
    if opts.trash then
        s.target.name, s.target.level, s.target.classification = "Risen Ghoul", 80, "elite"
    end
    if opts.glyph then
        s.glyphs[1] = GLYPH_SHOCKWAVE
        s.spells[GLYPH_SHOCKWAVE] = { "Glyph of Shockwave", "i" }
    end
    s:FireEvent("PLAYER_TALENT_UPDATE")
    RH.db.profile.toggles.cooldowns = opts.cooldowns or false
    RH.db.profile.display.numIcons = 5
    if opts.enemies then s.ns.Targets.ActiveEnemies = function() return opts.enemies end end
    if not opts.noShout then
        s:AddAura("player", { name = "Commanding Shout", spellId = 47440, duration = 120, expires = s.time + 100 })
    end
    if opts.outOfCombat then return s, RH end
    s:FireEvent("PLAYER_REGEN_DISABLED")
    if not opts.noDebuffs then
        s:AddAura("target", { name = "Thunder Clap", spellId = 47502, duration = 30, expires = s.time + 20, harmful = true })
        s:AddAura("target", { name = "Demoralizing Shout", spellId = 47437, duration = 30, expires = s.time + 20, harmful = true })
    end
    if not opts.noRevenge then s.usable["Revenge"] = true end
    if not opts.blockReady then s.cooldowns["Shield Block"] = { s.time - 5, 40 } end
    return s, RH
end

local function Queue(s, count)
    s:Tick(0.1)
    local out = {}
    for i, e in ipairs(s.env.RotationHelper.recommendations or {}) do
        if i > count then break end
        out[#out + 1] = e.wait < 0.05 and e.name or ("%s +%.1f"):format(e.name, e.wait)
    end
    return table.concat(out, ", ")
end

local function Eval(s, text, offset)
    local resolve = s.ns.Expressions.CreateResolver(s.env.RotationHelper.classData)
    local fn, message = s.ns.APL.Compiler.CompileExpression(text, resolve)
    if not fn then error("compile failed: " .. message, 2) end
    local st = s.ns.State:Reset()
    st.now = st.now + (offset or 0)
    return fn(st)
end

local function Option(s, key, value) s.ns.APLOptions.Set("protection", key, value) end

-- Puts abilities on cooldown for the given seconds: Cooldown(s, { ["Shield Slam"] = 4 }).
local function Cooldown(s, list)
    for name, seconds in pairs(list) do s.cooldowns[name] = { s.time, seconds } end
end

test("protection warrior: class data and the rotation load cleanly", function()
    local s, RH = Fight()
    eq(#RH.classData.badSpellIds, 0, "spell IDs")
    eq(s.ns.Spec.key, "protection", "spec")
    local apl = s.ns.Recommender:GetAPL()
    eq(apl.name, "Protection (default)", "rotation")
    eq(#apl.errors, 0, "compiles (" .. tostring(apl.errors[1] and apl.errors[1].message) .. ")")
    Queue(s, 1)
    eq(#RH.errors, 0, "no errors while running (" .. tostring(RH.errors[1] and RH.errors[1].message) .. ")")
end)

test("a boss: Concussion Blow first, then Shield Slam, Revenge, Shockwave, Devastate", function()
    local s = Fight({ rage = 100 })
    Option(s, "hs_rage", 100) -- the GCD buttons alone
    s.power.current = 99
    eq(Queue(s, 5), "concussion_blow, shield_slam +1.5, revenge +3.0, shockwave +4.5, devastate +6.0", "the order")
    Cooldown(s, { ["Concussion Blow"] = 25 })
    eq(Queue(s, 1), "shield_slam", "Concussion Blow on cooldown")
    Cooldown(s, { ["Shield Slam"] = 6 })
    eq(Queue(s, 1), "revenge", "Shield Slam on cooldown")
    s.usable["Revenge"] = false
    eq(Queue(s, 1), "shockwave", "no block, dodge or parry: no Revenge")
    Cooldown(s, { ["Shockwave"] = 20 })
    eq(Queue(s, 1), "devastate", "the filler")
end)

test("target.boss: Concussion Blow only leads on a target that can't be stunned", function()
    local s = Fight()
    eq(Eval(s, "target.boss"), 1, "a raid boss")
    eq(Queue(s, 1), "concussion_blow", "first on a boss")
    local t = Fight({ trash = true })
    eq(Eval(t, "target.boss"), 0, "an elite")
    eq(Queue(t, 1), "shield_slam", "not first on trash")
    Cooldown(t, { ["Shield Slam"] = 6, ["Shockwave"] = 20 })
    t.usable["Revenge"] = false
    eq(Queue(t, 2), "concussion_blow, devastate +1.5", "on trash it's a stun worth a Devastate")
    -- A dungeon boss by name (Engine/Bosses.lua).
    t.target.name = "Lord Marrowgar"
    eq(Eval(t, "target.boss"), 1, "a known boss name")
end)

test("the debuffs: Thunder Clap and Demoralizing Shout when they're about to run out, before Shockwave", function()
    local s = Fight({ noDebuffs = true })
    Cooldown(s, { ["Concussion Blow"] = 25, ["Shield Slam"] = 6 })
    s.usable["Revenge"] = false
    eq(Queue(s, 3), "thunder_clap, demoralizing_shout +1.5, shockwave +3.0", "both missing")
    s:AddAura("target", { name = "Thunder Clap", spellId = 47502, duration = 30, expires = s.time + 2.5, harmful = true })
    s:AddAura("target", { name = "Demoralizing Shout", spellId = 47437, duration = 30, expires = s.time + 12, harmful = true })
    eq(Queue(s, 2), "thunder_clap, shockwave +1.5", "Thunder Clap with 2.5 seconds left")
    s.auras.target = {}
    s:AddAura("target", { name = "Thunder Clap", spellId = 47502, duration = 30, expires = s.time + 12, harmful = true })
    s:AddAura("target", { name = "Demoralizing Shout", spellId = 47437, duration = 30, expires = s.time + 3.5, harmful = true })
    eq(Queue(s, 1), "shockwave", "3.5 seconds left: not yet")
    -- Shield Slam and Revenge still come first.
    local t = Fight({ noDebuffs = true })
    Cooldown(t, { ["Concussion Blow"] = 25 })
    eq(Queue(t, 3), "shield_slam, revenge +1.5, thunder_clap +3.0", "after Shield Slam and Revenge")
end)

test("the debuffs count from anyone; Demoralizing Shout is a setting and skipped on a dying target", function()
    local s, RH = Fight({ noDebuffs = true })
    Cooldown(s, { ["Concussion Blow"] = 25, ["Shield Slam"] = 6, ["Shockwave"] = 20 })
    s.usable["Revenge"] = false
    s:AddAura("target", { name = "Thunder Clap", spellId = 47502, duration = 30, expires = s.time + 20, harmful = true,
        caster = "raid2" })
    s:AddAura("target", { name = "Demoralizing Roar", spellId = 48560, duration = 30, expires = s.time + 20, harmful = true,
        caster = "raid3" })
    eq(Queue(s, 1), "devastate", "another warrior's Thunder Clap, a bear's Demoralizing Roar")
    s.auras.target = {}
    s:AddAura("target", { name = "Thunder Clap", spellId = 47502, duration = 30, expires = s.time + 20, harmful = true })
    eq(Queue(s, 1), "demoralizing_shout", "missing")
    eq(table.concat(RH:ReviewDebuffs(), ","), "thunder_clap,demoralizing_shout", "the review reports both")
    s.ns.Targets.TimeToDie = function() return 5 end
    eq(Queue(s, 1), "devastate", "dead in 5 seconds: not worth a GCD")
    s.ns.Targets.TimeToDie = function() return 3600 end
    Option(s, "demo_shout", false)
    eq(Queue(s, 1), "devastate", "setting off")
    eq(table.concat(RH:ReviewDebuffs(), ","), "thunder_clap", "and the review leaves it out")
end)

test("Heroic Strike on the next swing from the rage setting; not again while queued", function()
    local s = Fight({ rage = 45 })
    eq(Queue(s, 2), "heroic_strike, concussion_blow", "45 rage, the setting is 40")
    s.power.current = 35
    eq(Queue(s, 1), "concussion_blow", "35 rage: kept for the GCD buttons")
    Option(s, "hs_rage", 30)
    eq(Queue(s, 2), "heroic_strike, concussion_blow", "the setting at 30")
    s.current["Heroic Strike"] = true
    falsy(Queue(s, 3):find("heroic_strike"), "queued already")
    eq(s.ns.Abilities.PowerCost(s.env.RotationHelper.classData.abilities.heroic_strike), 12, "Improved Heroic Strike 3/3")
end)

test("two or more enemies: Cleave, Thunder Clap on cooldown, Shockwave, Revenge, then the rest", function()
    local s = Fight({ rage = 100, enemies = 2 })
    Option(s, "cleave_rage", 100)
    s.power.current = 99
    eq(Queue(s, 4), "thunder_clap, shockwave +1.5, revenge +3.0, concussion_blow +4.5", "the pack order")
    Cooldown(s, { ["Thunder Clap"] = 6, ["Shockwave"] = 20, ["Concussion Blow"] = 30 })
    s.usable["Revenge"] = false
    eq(Queue(s, 2), "shield_slam, devastate +1.5", "then Shield Slam and Devastate")
    s.cooldowns, s.usable["Revenge"] = {}, true
    s.cooldowns["Shield Block"] = { s.time - 5, 40 }
    Option(s, "cleave_rage", 40)
    eq(Queue(s, 2), "cleave, thunder_clap", "Cleave from the rage setting")
    falsy(Queue(s, 5):find("heroic_strike"), "never Heroic Strike on a pack")
    s.power.current = 30
    eq(Queue(s, 1), "thunder_clap", "30 rage: no Cleave")
    -- Thunder Clap on cooldown, whatever its debuff has left.
    Cooldown(s, { ["Thunder Clap"] = 6 })
    eq(Queue(s, 1), "shockwave", "Thunder Clap on cooldown")
    -- One enemy: Thunder Clap only for its debuff.
    local one = Fight({ rage = 30 })
    falsy(Queue(one, 4):find("thunder_clap"), "one enemy, debuff up: no Thunder Clap")
end)

test("a pack of trash: Concussion Blow drops to the bottom", function()
    local s = Fight({ enemies = 3, trash = true })
    Cooldown(s, { ["Thunder Clap"] = 6, ["Shockwave"] = 20 })
    eq(Queue(s, 4), "revenge, shield_slam +1.5, concussion_blow +3.0, devastate +4.5", "after Shield Slam")
end)

test("Thunder Clap: rage with Improved Thunder Clap; Blood and Thunder 2/2 puts Rend up", function()
    local s, RH = Fight()
    local A, abilities = s.ns.Abilities, RH.classData.abilities
    eq(A.PowerCost(abilities.thunder_clap), 16, "Improved Thunder Clap 3/3: 4 less")
    Queue(s, 1)
    local st = s.ns.State:Virtual()
    A.Apply(st, "thunder_clap", st.now)
    near(st.debuffs.thunder_clap.expires, st.now + 30, "the slow for 30 seconds")
    near(st.debuffs.rend.expires, st.now + 15, "Rend from Blood and Thunder")
    near(st.cooldowns.thunder_clap.readyAt, st.now + 6, "6 second cooldown")
    -- 1/2 is a coin flip, and without the talent there's no Rend.
    local t, RH2 = Fight({ protection = { { "Improved Thunder Clap", 1 }, { "Blood and Thunder", 1 }, { "Devastate", 1 } } })
    eq(t.ns.Abilities.PowerCost(RH2.classData.abilities.thunder_clap), 19, "Improved Thunder Clap 1/3")
    Queue(t, 1)
    local st2 = t.ns.State:Virtual()
    t.ns.Abilities.Apply(st2, "thunder_clap", st2.now)
    falsy(st2.debuffs.rend and st2.debuffs.rend.expires > st2.now, "1/2: not counted on")
end)

test("Sword and Board: Shield Slam is free while it's up, and the proc is used", function()
    local s, RH = Fight({ rage = 5 })
    local A, slam = s.ns.Abilities, RH.classData.abilities.shield_slam
    Cooldown(s, { ["Concussion Blow"] = 25 })
    s.usable["Revenge"] = false
    local st = s.ns.State:Reset()
    eq(A.PowerCost(slam, st), 20, "20 rage")
    truthy(Queue(s, 1) ~= "shield_slam", "5 rage: Shield Slam has to wait")
    s:AddAura("player", { name = "Sword and Board", spellId = 50227, duration = 5, expires = s.time + 5 })
    eq(Queue(s, 1), "shield_slam", "free with the proc")
    st = s.ns.State:Virtual()
    eq(A.PowerCost(slam, st), 0, "no rage")
    A.Apply(st, "shield_slam", st.now)
    falsy(st.buffs.sword_and_board and st.buffs.sword_and_board.expires > st.now, "used up")
    near(st.power, 5, "the rage is kept", 0.5)
end)

test("Revenge: Defensive Stance and only after a block, dodge or parry", function()
    local s = Fight({ noRevenge = true })
    Cooldown(s, { ["Concussion Blow"] = 25, ["Shield Slam"] = 6 })
    falsy(Queue(s, 4):find("revenge"), "not lit")
    s.usable["Revenge"] = true
    eq(Queue(s, 1), "revenge", "lit")
    local st = s.ns.State:Reset()
    st.form = 1
    local t, reason = s.ns.Abilities.ReadyAt(st, "revenge")
    eq(reason, "wrong stance", "Battle Stance")
end)

test("Defensive Stance when you're not in it (a setting), in and out of combat", function()
    local s, RH = Fight({ form = 1 })
    eq(Queue(s, 1), "defensive_stance", "Battle Stance in combat")
    local st = s.ns.State:Virtual()
    s.ns.Abilities.Apply(st, "defensive_stance", st.now)
    eq(st.form, 2, "the prediction is in Defensive Stance afterwards")
    Option(s, "defensive_stance", false)
    truthy(Queue(s, 1) ~= "defensive_stance", "setting off")
    local out = Fight({ form = 3, outOfCombat = true })
    eq(Queue(out, 1), "defensive_stance", "out of combat")
    -- The pre-pull checklist wants it too.
    out:Tick(0.1)
    local RHo = out.env.RotationHelper
    truthy(RHo.checklist and table.concat(RHo.checklist, ", "):find("Defensive Stance", 1, true), "checklist")
end)

test("Shield Block on cooldown, off the GCD; Shield Mastery shortens it; the setting", function()
    local s, RH = Fight({ blockReady = true })
    eq(Queue(s, 2), "shield_block, concussion_blow", "ready: alongside the GCD button")
    eq(s.ns.Abilities.CooldownDuration(RH.classData.abilities.shield_block), 40, "Shield Mastery 2/2: 40 seconds")
    Option(s, "shield_block", false)
    eq(Queue(s, 1), "concussion_blow", "setting off")
    local t, RH2 = Fight({ protection = { { "Devastate", 1 } } })
    eq(t.ns.Abilities.CooldownDuration(RH2.classData.abilities.shield_block), 60, "without Shield Mastery: a minute")
    -- Not in Battle Stance.
    local st = s.ns.State:Reset()
    st.form = 1
    local _, reason = s.ns.Abilities.ReadyAt(st, "shield_block")
    eq(reason, "wrong stance", "Battle Stance")
end)

test("Last Stand and Shield Wall at low health, off the GCD; the settings", function()
    local s = Fight()
    s.player.health = 5000 -- 25%
    eq(Queue(s, 2), "last_stand, concussion_blow", "25%: Last Stand")
    s.player.health = 3000 -- 15%
    eq(Queue(s, 3), "last_stand, shield_wall, concussion_blow", "15%: both")
    Cooldown(s, { ["Last Stand"] = 180 })
    eq(Queue(s, 2), "shield_wall, concussion_blow", "Last Stand used")
    Option(s, "shield_wall_health", 0)
    eq(Queue(s, 1), "concussion_blow", "0 never suggests it")
    s.player.health = 9000 -- 45%
    Cooldown(s, { ["Last Stand"] = 0 })
    Option(s, "last_stand_health", 50)
    eq(Queue(s, 1), "last_stand", "the setting at 50%")
end)

test("the shout: Commanding Shout by default, Battle Shout or none by the setting", function()
    local s = Fight({ noShout = true })
    Cooldown(s, { ["Concussion Blow"] = 25, ["Shield Slam"] = 6, ["Shockwave"] = 20 })
    s.usable["Revenge"] = false
    eq(Queue(s, 1), "commanding_shout", "missing in combat")
    Option(s, "shout", "battle")
    eq(Queue(s, 1), "battle_shout", "Battle Shout")
    s:AddAura("player", { name = "Greater Blessing of Might", spellId = 48934, duration = 1800, expires = s.time + 900 })
    eq(Queue(s, 1), "devastate", "a Paladin's Might replaces it")
    Option(s, "shout", "none")
    s.auras.player = {}
    eq(Queue(s, 1), "devastate", "none")
    -- Out of combat: Bloodrage for the rage, then the shout.
    local out = Fight({ outOfCombat = true, noShout = true, rage = 0 })
    eq(Queue(out, 1), "bloodrage", "no rage for the shout")
    out.power.current = 20
    eq(Queue(out, 1), "commanding_shout", "20 rage")
    out:AddAura("player", { name = "Commanding Shout", spellId = 47440, duration = 120, expires = out.time + 120 })
    eq(Queue(out, 1), "concussion_blow", "all set: the opener")
end)

test("Bloodrage in combat when rage is short (the CD toggle)", function()
    local s, RH = Fight({ rage = 10, cooldowns = true })
    eq(Queue(s, 1), "bloodrage", "10 rage")
    RH.db.profile.toggles.cooldowns = false
    falsy(Queue(s, 3):find("bloodrage"), "cooldowns off")
    RH.db.profile.toggles.cooldowns = true
    s.power.current = 35
    truthy(Queue(s, 1) ~= "bloodrage", "35 rage: not needed")
end)

test("no rage for anything: Heroic Throw costs none", function()
    local s = Fight({ rage = 0 })
    Cooldown(s, { ["Concussion Blow"] = 25, ["Shield Slam"] = 6, ["Shockwave"] = 20, ["Bloodrage"] = 60 })
    s.usable["Revenge"] = false
    eq(Queue(s, 1), "heroic_throw", "0 rage")
    s.power.current = 30
    eq(Queue(s, 1), "devastate", "with rage: Devastate")
end)

test("Shield Block isn't asked for before the fight, except right at the pull with a timer", function()
    local s = Fight({ outOfCombat = true, blockReady = true })
    eq(Queue(s, 1), "concussion_blow", "a boss targeted, no timer: the opener, no Shield Block")
    falsy(Queue(s, 5):find("shield_block"), "nowhere in the queue")
    s:Slash("ACECONSOLE_RH", "pull 10")
    truthy(Queue(s, 1) ~= "shield_block", "10 seconds out: not yet")
    s:Tick(8.9)
    eq(Queue(s, 1), "shield_block", "a second before the pull")
end)

test("cooldowns and glyphs: Shockwave 20 seconds (17 glyphed), Concussion Blow 30, Revenge 5", function()
    local s, RH = Fight()
    local A, abilities = s.ns.Abilities, RH.classData.abilities
    eq(A.CooldownDuration(abilities.shockwave), 20, "Shockwave")
    eq(A.CooldownDuration(abilities.concussion_blow), 30, "Concussion Blow")
    eq(A.CooldownDuration(abilities.revenge), 5, "Revenge")
    eq(A.CooldownDuration(abilities.shield_slam), 6, "Shield Slam")
    eq(A.CooldownDuration(abilities.last_stand), 180, "Last Stand")
    eq(A.CooldownDuration(abilities.shield_wall), 300, "Shield Wall")
    eq(A.PowerCost(abilities.devastate), 15, "Devastate")
    local g, RH2 = Fight({ glyph = true })
    eq(g.ns.Abilities.CooldownDuration(RH2.classData.abilities.shockwave), 17, "Glyph of Shockwave")
end)

test("the interrupt is Shield Bash for Protection, Pummel for the others", function()
    local s, RH = Fight()
    s:Slash("ACECONSOLE_RH", "lock")
    s.targetCast = { name = "Shadow Bolt", endsIn = 2 }
    s:FireEvent("UNIT_SPELLCAST_START", "target")
    s:Tick(0.1)
    local entry = s.ns.Interrupt:GetEntry(s.ns.State:Reset(), s.time)
    truthy(entry, "shown in Defensive Stance")
    eq(entry.name, "shield_bash", "Shield Bash")
    eq(RH.classData.interrupt.fury, "pummel", "Fury keeps Pummel")
end)

test("the simulator: every GCD used, debuffs kept up, Revenge and Sword and Board come up", function()
    local s = Fight()
    local apl = s.ns.Recommender:GetAPL()
    local summary = s.ns.Sim.Summarize(apl, { seconds = 180 }, 5)
    truthy(summary.gcdUsage > 99, "always something to press (" .. summary.gcdUsage .. "%)")
    local casts, debuffs = {}, {}
    for _, c in ipairs(summary.casts) do casts[c.key] = c.perMinute end
    for _, d in ipairs(summary.debuffs) do debuffs[d.key] = d.uptime end
    truthy(debuffs.thunder_clap > 90 and debuffs.demoralizing_shout > 90,
        ("debuffs up (%s%%, %s%%)"):format(tostring(debuffs.thunder_clap), tostring(debuffs.demoralizing_shout)))
    truthy(casts.concussion_blow > 1.9, "Concussion Blow on cooldown (" .. tostring(casts.concussion_blow) .. "/min)")
    truthy(casts.shield_slam > 10.5, "Shield Slam past its cooldown with Sword and Board (" .. tostring(casts.shield_slam) .. "/min)")
    truthy((casts.revenge or 0) > 8, "Revenge comes up (" .. tostring(casts.revenge) .. "/min)")
    truthy(casts.thunder_clap < 3, "Thunder Clap only for its debuff (" .. tostring(casts.thunder_clap) .. "/min)")
    -- A pack: Thunder Clap on cooldown, Cleave, no Heroic Strike.
    local pack = s.ns.Sim.Summarize(apl, { seconds = 180, enemies = 4 }, 5)
    casts = {}
    for _, c in ipairs(pack.casts) do casts[c.key] = c.perMinute end
    truthy(casts.thunder_clap > 9, "Thunder Clap on cooldown (" .. tostring(casts.thunder_clap) .. "/min)")
    truthy((casts.cleave or 0) > 5 and not casts.heroic_strike, "Cleave, no Heroic Strike")
end)
