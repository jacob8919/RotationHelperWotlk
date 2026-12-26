-- Protection Paladin (tank): the 969 rotation. Shield of Righteousness and
-- Hammer of the Righteous alternate 3 seconds apart, with Holy Shield,
-- Consecration and Judgement in the GCDs between them.
local T = require("testlib")
local test, eq, truthy, falsy, newAddon = T.test, T.eq, T.truthy, T.falsy, T.newAddon

local SPELLS = { "Shield of Righteousness", "Hammer of the Righteous", "Holy Shield", "Avenger's Shield",
    "Righteous Fury", "Sacred Shield", "Divine Protection", "Judgement of Light", "Judgement of Wisdom",
    "Judgement of Justice", "Consecration", "Hammer of Wrath", "Holy Wrath", "Avenging Wrath", "Divine Plea",
    "Seal of Vengeance", "Seal of Command", "Exorcism", "Blessing of Might" }

local GLYPH_AVENGERS_SHIELD = 54930

local function near(actual, expected, what, tolerance)
    if type(actual) ~= "number" or math.abs(actual - expected) > (tolerance or 1e-6) then
        error(("%s: expected %s, got %s"):format(what, tostring(expected), tostring(actual)), 2)
    end
end

-- A 0/53/18 tank, 10 seconds into a boss fight, with Righteous Fury, Seal of
-- Vengeance, Divine Plea and Holy Shield (6 seconds left, on cooldown) up.
-- opts: outOfCombat, time (seconds into the fight), noBuffs, noPlea,
-- noHolyShield, cooldowns, mana, without = { spell names not learned },
-- talents = { extra Retribution talents replaced }, glyph.
local function Fight(opts)
    opts = opts or {}
    local s, RH = newAddon({ class = "PALADIN" })
    s.talentTabs = {
        { name = "Holy", talents = {} },
        { name = "Protection", talents = { { "Holy Shield", 1 }, { "Avenger's Shield", 1 },
            { "Hammer of the Righteous", 1 }, { "Guarded by the Light", opts.guarded or 2 }, { "Sacred Duty", 2 },
            { "Divine Guardian", 2 }, { "Touched by the Light", 3 } } },
        { name = "Retribution", talents = opts.retribution or { { "Improved Judgements", 2 } } },
    }
    s.power = { type = 0, current = opts.mana or 10000, max = 10000 }
    local skip = {}
    for _, name in ipairs(opts.without or {}) do skip[name] = true end
    for _, name in ipairs(SPELLS) do
        if not skip[name] then s:Learn(name) end
    end
    s.hasTarget = true
    if opts.glyph then
        s.glyphs[1] = GLYPH_AVENGERS_SHIELD
        s.spells[GLYPH_AVENGERS_SHIELD] = { "Glyph of Avenger's Shield", "i" }
    end
    s:FireEvent("PLAYER_TALENT_UPDATE")
    RH.db.profile.toggles.cooldowns = opts.cooldowns or false
    RH.db.profile.display.numIcons = 5
    if not opts.noBuffs then
        s:AddAura("player", { name = "Righteous Fury", spellId = 25780, duration = 0, expires = 0 })
        s:AddAura("player", { name = "Seal of Vengeance", spellId = 31801, duration = 1800, expires = s.time + 1800 })
    end
    if opts.outOfCombat then return s, RH end
    s:FireEvent("PLAYER_REGEN_DISABLED")
    s:Tick(opts.time or 10)
    if not opts.noPlea then
        s:AddAura("player", { name = "Divine Plea", spellId = 54428, duration = 15, expires = s.time + 15 })
    end
    if not opts.noHolyShield then
        s:AddAura("player", { name = "Holy Shield", spellId = 48952, count = 8, duration = 10, expires = s.time + 6 })
        s.cooldowns["Holy Shield"] = { s.time - 4, 8 }
    end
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

local function Option(s, key, value) s.ns.APLOptions.Set("protection", key, value) end

local function Eval(s, text)
    local resolve = s.ns.Expressions.CreateResolver(s.env.RotationHelper.classData)
    local fn, message = s.ns.APL.Compiler.CompileExpression(text, resolve)
    if not fn then error("compile failed: " .. message, 2) end
    return fn(s.ns.State:Reset())
end

test("protection: class data and the rotation load cleanly", function()
    local s, RH = Fight()
    eq(#RH.classData.badSpellIds, 0, "spell IDs")
    eq(s.ns.Spec.key, "protection", "spec")
    truthy(s.ns.Spec.supported, "supported")
    local apl = s.ns.Recommender:GetAPL()
    eq(apl.name, "Protection (default)", "rotation")
    eq(#apl.errors, 0, "compiles")
    Queue(s, 1)
    eq(#RH.errors, 0, "no errors while running (" .. tostring(RH.errors[1] and RH.errors[1].message) .. ")")
end)

test("969: the 6s alternate 3 seconds apart with a 9 between them, no GCD empty", function()
    local s = Fight()
    eq(Queue(s, 5), "shield_of_righteousness, consecration +1.5, hammer_of_the_righteous +3.0, "
        .. "holy_shield +4.5, shield_of_righteousness +6.0", "ShoR - 9 - HotR - 9 - ShoR")
    -- Shield of Righteousness just used: the next GCD is a 9's, though the Hammer is ready.
    s.cooldowns["Shield of Righteousness"] = { s.time, 6 }
    s.cooldowns["Blessing of Might"] = { s.time, 1.5 }
    eq(Queue(s, 4), "consecration +1.4, hammer_of_the_righteous +2.9, holy_shield +4.4, shield_of_righteousness +5.9",
        "after ShoR")
    -- 3 seconds later it's the Hammer's turn.
    s.cooldowns["Blessing of Might"] = nil
    s.cooldowns["Shield of Righteousness"] = { s.time - 3, 6 }
    eq(Queue(s, 2), "hammer_of_the_righteous, consecration +1.5", "the other 6 is 3 seconds away")
end)

test("969: Hammer of the Righteous first works the same", function()
    local s = Fight()
    s.cooldowns["Hammer of the Righteous"] = { s.time - 3, 6 }
    eq(Queue(s, 4), "shield_of_righteousness, consecration +1.5, hammer_of_the_righteous +3.0, holy_shield +4.5",
        "the Hammer 3 seconds away")
    s.cooldowns["Hammer of the Righteous"] = { s.time - 1.4, 6 }
    eq(Queue(s, 3), "consecration, shield_of_righteousness +1.5, judgement +3.0", "the Hammer 1.5 seconds ago: a 9 first")
end)

test("969: a 6 due just after the GCD is waited for, when it's its turn", function()
    local s = Fight()
    -- The GCD ends in 0.3 seconds, Shield of Righteousness is back in 0.6, the Hammer in 3.6.
    s.cooldowns["Blessing of Might"] = { s.time - 1.1, 1.5 }
    s.cooldowns["Shield of Righteousness"] = { s.time - 5.3, 6 }
    s.cooldowns["Hammer of the Righteous"] = { s.time - 2.3, 6 }
    eq(Queue(s, 3), "shield_of_righteousness +0.6, consecration +2.1, hammer_of_the_righteous +3.6",
        "wait 0.3 seconds for it")
    -- Too far off: a 9 goes now.
    s.cooldowns["Shield of Righteousness"] = { s.time - 4.5, 6 }
    s.cooldowns["Hammer of the Righteous"] = { s.time - 1.5, 6 }
    eq(Queue(s, 2), "consecration +0.2, shield_of_righteousness +1.7", "1.2 seconds past the GCD: no wait")
    -- Not its turn (the other 6 would be over 3 seconds away): no wait either.
    s.cooldowns["Shield of Righteousness"] = { s.time - 5.3, 6 }
    s.cooldowns["Hammer of the Righteous"] = { s.time - 0.5, 6 }
    eq(Queue(s, 1), "consecration +0.1", "not its turn")
end)

test("969: the wait covers the latency lookahead (the GCD shown ending early)", function()
    local s, RH = Fight()
    RH.db.profile.latency.mode = "fixed"
    RH.db.profile.latency.fixedMs = 300
    -- Shield of Righteousness and the GCD end together, 0.4 seconds from now;
    -- the display ends the GCD 0.3 seconds early.
    s.cooldowns["Blessing of Might"] = { s.time - 1.0, 1.5 }
    s.cooldowns["Shield of Righteousness"] = { s.time - 5.5, 6 }
    s.cooldowns["Hammer of the Righteous"] = { s.time - 2.5, 6 }
    eq(Queue(s, 2), "shield_of_righteousness +0.4, consecration +1.9", "not a 9 squeezed in front of it")
end)

test("the pull: Avenger's Shield, then threat before Divine Plea", function()
    local s = Fight({ time = 0, noPlea = true, noHolyShield = true })
    eq(Queue(s, 5), "avengers_shield, shield_of_righteousness +1.5, holy_shield +3.0, "
        .. "hammer_of_the_righteous +4.5, consecration +6.0", "opener")
    s = Fight({ outOfCombat = true })
    eq(Queue(s, 2), "avengers_shield, shield_of_righteousness +1.5", "out of combat with a target")
    -- Past the first seconds it's only a filler.
    s = Fight()
    falsy(Queue(s, 5):find("avengers_shield"), "not in the rotation")
    for _, name in ipairs({ "Shield of Righteousness", "Hammer of the Righteous", "Consecration", "Judgement of Light" }) do
        s.cooldowns[name] = { s.time, 6 }
    end
    eq(Queue(s, 1), "avengers_shield", "nothing else ready")
end)

test("Righteous Fury and a seal when missing; the setting turns the reminder off", function()
    local s = Fight({ outOfCombat = true, noBuffs = true })
    eq(Queue(s, 3), "righteous_fury, seal_of_vengeance +1.5, avengers_shield +3.0", "out of combat")
    s = Fight({ noBuffs = true })
    eq(Queue(s, 3), "righteous_fury, seal_of_vengeance +1.5, shield_of_righteousness +3.0", "in combat")
    s:AddAura("player", { name = "Seal of Command", spellId = 20375, duration = 1800, expires = s.time + 1800 })
    eq(Queue(s, 2), "righteous_fury, shield_of_righteousness +1.5", "any seal counts")
    Option(s, "righteous_fury", false)
    eq(Queue(s, 1), "shield_of_righteousness", "reminder off")
end)

test("Holy Shield never drops: first among the 9s when it's about to run out", function()
    local s = Fight()
    s.target.health = 15
    s.cooldowns["Shield of Righteousness"] = { s.time, 6 }
    eq(Queue(s, 1), "hammer_of_wrath", "6 seconds left: Hammer of Wrath (execute) first")
    s.auras.player[4].expires = s.time + 2
    s.cooldowns["Holy Shield"] = nil
    eq(Queue(s, 3), "holy_shield, hammer_of_wrath +1.5, hammer_of_the_righteous +3.0", "2 seconds left")
    -- The prediction knows it's back up for 10 seconds.
    local st = s.ns.State:Virtual()
    s.ns.Abilities.Apply(st, "holy_shield", st.now)
    near(st.buffs.holy_shield.expires, st.now + 10, "10 seconds")
    eq(st.buffs.holy_shield.stacks, 8, "8 charges")
    near(st.cooldowns.holy_shield.readyAt, st.now + 8, "8 second cooldown")
end)

test("Hammer of Wrath below 20% takes a 9's place, not a 6's", function()
    local s = Fight()
    s.target.health = 15
    eq(Queue(s, 3), "shield_of_righteousness, hammer_of_wrath +1.5, hammer_of_the_righteous +3.0", "execute")
    s.target.health = 60
    falsy(Queue(s, 5):find("hammer_of_wrath"), "above 20%")
end)

test("Divine Plea: kept up, after the first seconds; melee keeps it up with Guarded by the Light", function()
    local s = Fight({ noPlea = true })
    eq(Queue(s, 2), "shield_of_righteousness, divine_plea +1.5", "missing 10 seconds in: the next 9")
    local st = s.ns.State:Virtual()
    s.ns.Abilities.Apply(st, "divine_plea", st.now)
    truthy(st.buffs.divine_plea.expires > st.now + 60, "the prediction keeps it up")
    s = Fight({ noPlea = true, time = 3 })
    falsy(Queue(s, 5):find("divine_plea"), "3 seconds in: threat first")
    s.power.current = 4000
    eq(Queue(s, 2), "shield_of_righteousness, divine_plea +1.5", "unless mana is short")
    -- Without the talent it only runs 15 seconds: for mana, not on cooldown.
    s = Fight({ noPlea = true, guarded = 0 })
    falsy(Queue(s, 5):find("divine_plea"), "no Guarded by the Light, full mana")
    s.power.current = 3000
    truthy(Queue(s, 3):find("divine_plea"), "no Guarded by the Light, 30% mana")
    st = s.ns.State:Virtual()
    s.ns.Abilities.Apply(st, "divine_plea", st.now)
    near(st.buffs.divine_plea.expires, st.now + 15, "15 seconds")
end)

test("Sacred Shield only with the setting on, and anyone's counts", function()
    local s = Fight()
    falsy(Queue(s, 5):find("sacred_shield"), "off by default")
    Option(s, "sacred_shield", true)
    eq(Queue(s, 2), "shield_of_righteousness, sacred_shield +1.5", "on: a 9's GCD")
    s:AddAura("player", { name = "Sacred Shield", spellId = 53601, duration = 60, expires = s.time + 40, caster = "raid5" })
    falsy(Queue(s, 5):find("sacred_shield"), "a Holy Paladin's is on you")
    local st = s.ns.State:Virtual()
    s.ns.Abilities.Apply(st, "sacred_shield", st.now)
    near(st.buffs.sacred_shield.expires, st.now + 60, "60 seconds with Divine Guardian 2/2")
end)

test("Consecration is dropped first when mana is short (a setting); never on 3+ enemies", function()
    local s, RH = Fight()
    s.power.current = 1500 -- 15%
    eq(Queue(s, 3), "shield_of_righteousness, judgement +1.5, hammer_of_the_righteous +3.0",
        "below 20% mana: Judgement instead")
    Option(s, "consecration_mana", 0)
    eq(Queue(s, 2), "shield_of_righteousness, consecration +1.5", "setting at 0")
    Option(s, "consecration_mana", 20)
    RH.db.profile.toggles.aoeMode = "aoe"
    eq(Queue(s, 2), "hammer_of_the_righteous, consecration +1.5", "3+ enemies")
end)

test("3+ enemies: Hammer of the Righteous opens, Consecration, Holy Wrath and Avenger's Shield before Judgement", function()
    local s, RH = Fight()
    RH.db.profile.toggles.aoeMode = "aoe"
    -- Holy Shield just cast, so it isn't due in this queue.
    local function FreshHolyShield(session)
        session.auras.player[4].expires = session.time + 10
        session.cooldowns["Holy Shield"] = { session.time, 8 }
    end
    FreshHolyShield(s)
    eq(Queue(s, 5), "hammer_of_the_righteous, consecration +1.5, shield_of_righteousness +3.0, "
        .. "avengers_shield +4.5, hammer_of_the_righteous +6.0", "the same rhythm, area damage first")
    s.target.creatureType = "Undead"
    eq(Queue(s, 4), "hammer_of_the_righteous, consecration +1.5, shield_of_righteousness +3.0, holy_wrath +4.5",
        "undead: Holy Wrath")
    s = Fight({ glyph = true })
    truthy(s.ns.Spec:HasGlyph("avengers_shield"), "glyph read")
    s.env.RotationHelper.db.profile.toggles.aoeMode = "aoe"
    FreshHolyShield(s)
    eq(Queue(s, 4), "hammer_of_the_righteous, consecration +1.5, shield_of_righteousness +3.0, judgement +4.5",
        "Glyph of Avenger's Shield (one target): not in the AoE rotation")
end)

test("Divine Protection at low health, off the GCD; not with Forbearance; the setting", function()
    local s, RH = Fight()
    s.player.health = 6000 -- 30%
    eq(Queue(s, 2), "divine_protection, shield_of_righteousness", "30% health")
    eq(s.ns.Abilities.CooldownDuration(RH.classData.abilities.divine_protection), 120, "Sacred Duty 2/2: 2 minutes")
    -- Using it puts Forbearance on you; the prediction knows.
    local st = s.ns.State:Virtual()
    s.ns.Abilities.Apply(st, "divine_protection", st.now)
    near(st.buffs.forbearance.expires, st.now + 120, "Forbearance")
    -- Forbearance (a debuff on you) from Lay on Hands or a Hand of Protection.
    s:AddAura("player", { name = "Forbearance", spellId = 25771, duration = 120, expires = s.time + 90, harmful = true })
    eq(Eval(s, "buff.forbearance.up"), 1, "Forbearance read")
    eq(Queue(s, 1), "shield_of_righteousness", "Forbearance: not suggested")
    s.auras.player[#s.auras.player] = nil
    Option(s, "divine_protection_health", 0)
    eq(Queue(s, 1), "shield_of_righteousness", "setting at 0: never")
    Option(s, "divine_protection_health", 60)
    s.player.health = 11000 -- 55%
    eq(Queue(s, 1), "divine_protection", "setting at 60%")
end)

test("cooldowns: Avenging Wrath with the toggle, unless turned off in the settings", function()
    local s = Fight({ cooldowns = true })
    eq(Queue(s, 2), "avenging_wrath, shield_of_righteousness", "off the GCD")
    Option(s, "avenging_wrath", false)
    eq(Queue(s, 1), "shield_of_righteousness", "setting off")
    s = Fight()
    falsy(Queue(s, 5):find("avenging_wrath"), "cooldowns toggled off")
end)

test("pull timer: Holy Shield 3 seconds out, Divine Plea at the pull", function()
    local s = Fight({ outOfCombat = true })
    s:Slash("ACECONSOLE_RH", "pull 10")
    eq(Queue(s, 1), "avengers_shield", "10 seconds out: nothing yet")
    s:Tick(7)
    eq(Queue(s, 1), "holy_shield", "3 seconds out")
    s.cooldowns["Holy Shield"] = { s.time, 8 }
    s:Tick(1.5)
    eq(Queue(s, 1), "divine_plea", "at the pull")
end)

test("Judgement follows the General setting; costs and cooldowns", function()
    local s, RH = Fight()
    local A, abilities = s.ns.Abilities, RH.classData.abilities
    eq(abilities.judgement.name, "Judgement of Light", "default")
    RH.db.profile.variants.judgement = "wisdom"
    RH:OnConfigChanged()
    eq(abilities.judgement.name, "Judgement of Wisdom", "wisdom")
    eq(A.CooldownDuration(abilities.judgement), 8, "Improved Judgements 2/2")
    eq(A.CooldownDuration(abilities.shield_of_righteousness), 6, "Shield of Righteousness")
    eq(A.CooldownDuration(abilities.hammer_of_the_righteous), 6, "Hammer of the Righteous")
    eq(A.CooldownDuration(abilities.avengers_shield), 30, "Avenger's Shield")
    near(A.PowerCost(abilities.shield_of_righteousness), 0.06 * 4394, "6% of base mana")
    near(A.PowerCost(abilities.avengers_shield), 0.26 * 4394, "26% of base mana")
end)

test("missing buttons leave no hole: no Hammer of the Righteous, no Holy Shield, slow Judgement", function()
    local s = Fight({ without = { "Hammer of the Righteous", "Holy Shield" }, noHolyShield = true, retribution = {} })
    eq(s.ns.Abilities.CooldownDuration(s.env.RotationHelper.classData.abilities.judgement), 10, "no Improved Judgements")
    eq(Queue(s, 3), "shield_of_righteousness, consecration +1.5, judgement +3.0", "what there is, in order")
    s = Fight({ without = { "Shield of Righteousness" } })
    eq(Queue(s, 3), "hammer_of_the_righteous, consecration +1.5, judgement +3.0", "below level 75")
end)

test("simulator: every GCD used, the 6s ten times a minute, the 9s every 9 seconds", function()
    local s = Fight()
    local Sim = s.ns.Sim
    local summary = Sim.Summarize(s.ns.Recommender:GetAPL(), { seconds = 180, cooldowns = true }, 2)
    truthy(summary.gcdUsage > 99, "time spent casting " .. summary.gcdUsage)
    local casts = {}
    for _, c in ipairs(summary.casts) do casts[c.key] = c.perMinute end
    truthy((casts.shield_of_righteousness or 0) >= 9.5, "Shield of Righteousness per minute " .. tostring(casts.shield_of_righteousness))
    truthy((casts.hammer_of_the_righteous or 0) >= 9.5, "Hammer of the Righteous per minute " .. tostring(casts.hammer_of_the_righteous))
    for _, key in ipairs({ "holy_shield", "consecration", "judgement" }) do
        truthy((casts[key] or 0) >= 6, key .. " per minute " .. tostring(casts[key]))
    end
    truthy((casts.divine_plea or 0) <= 0.5, "Divine Plea once (" .. tostring(casts.divine_plea) .. " per minute)")
    -- Several enemies: still no GCD empty.
    summary = Sim.Summarize(s.ns.Recommender:GetAPL(), { seconds = 180, cooldowns = true, enemies = 4 }, 2)
    truthy(summary.gcdUsage > 99, "4 enemies: time spent casting " .. summary.gcdUsage)
end)

test("Retribution is untouched: its own rotation, no tank buttons", function()
    local s, RH = newAddon({ class = "PALADIN" })
    s.talentTabs = {
        { name = "Holy", talents = {} },
        { name = "Protection", talents = { { "Divine Strength", 5 } } },
        { name = "Retribution", talents = { { "Crusader Strike", 1 }, { "Divine Storm", 1 }, { "Crusade", 3 },
            { "Improved Judgements", 2 } } },
    }
    s.power = { type = 0, current = 20000, max = 20000 }
    s:Learn("Crusader Strike", "Divine Storm", "Judgement of Light", "Consecration", "Seal of Vengeance",
        "Righteous Fury", "Divine Protection", "Blessing of Might")
    s.hasTarget = true
    s:FireEvent("PLAYER_TALENT_UPDATE")
    s:FireEvent("PLAYER_REGEN_DISABLED")
    s.player.health = 2000
    eq(s.ns.Recommender:GetAPL().name, "Retribution (default)", "rotation")
    local queue = Queue(s, 4)
    falsy(queue:find("righteous_fury") or queue:find("divine_protection"), "no tank buttons: " .. queue)
end)
