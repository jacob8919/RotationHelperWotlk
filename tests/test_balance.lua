-- Balance Druid: Eclipse (and the last one, remembered), DoTs (Moonfire by
-- glyph, set bonus or setting), Starfall, Hurricane, the potion.
local T = require("testlib")
local test, eq, truthy, falsy, newAddon = T.test, T.eq, T.truthy, T.falsy, T.newAddon

local SPELLS = { "Wrath", "Starfire", "Moonfire", "Insect Swarm", "Faerie Fire", "Starfall", "Force of Nature",
    "Hurricane", "Moonkin Form", "Entangling Roots", "Mark of the Wild" }

local function near(actual, expected, what, tolerance)
    if type(actual) ~= "number" or math.abs(actual - expected) > (tolerance or 1e-6) then
        error(("%s: expected %s, got %s"):format(what, tostring(expected), tostring(actual)), 2)
    end
end

local GLYPH_OF_STARFIRE = 54845
-- Tier 9 Balance: an Alliance piece (the first of the set's IDs), Horde pieces (the last).
local TIER9 = { [1] = 48158, [3] = 48187, [5] = 48176 }

-- A Moonkin in combat with a boss; `setUp` puts Faerie Fire, Insect Swarm and
-- Moonfire up and Starfall on cooldown. opts: cooldowns, glyph (of Starfire),
-- tier9 (pieces equipped, up to 3).
local function Fight(opts)
    opts = opts or {}
    local s, RH = newAddon({ class = "DRUID" })
    s.talentTabs = {
        { name = "Balance", talents = { { "Starlight Wrath", 5 }, { "Eclipse", 3 }, { "Nature's Splendor", 1 },
            { "Moonkin Form", 1 }, { "Starfall", 1 }, { "Force of Nature", 1 }, { "Improved Faerie Fire", 3 } } },
        { name = "Feral Combat", talents = {} },
        { name = "Restoration", talents = { { "Intensity", 3 } } },
    }
    s.power = { type = 0, current = 20000, max = 20000 }
    s:Learn(unpack(SPELLS))
    s.hasTarget = true
    if opts.glyph then
        s.glyphs[1] = GLYPH_OF_STARFIRE
        s.spells[GLYPH_OF_STARFIRE] = { "Glyph of Starfire", "i" }
    end
    local pieces = 0
    for slot, itemID in pairs(TIER9) do
        if pieces < (opts.tier9 or 0) then
            s.equipped[slot] = itemID
            pieces = pieces + 1
        end
    end
    s.equipped[16] = 45000 -- a staff: not part of the set
    s:FireEvent("PLAYER_EQUIPMENT_CHANGED")
    s:FireEvent("PLAYER_TALENT_UPDATE")
    s:FireEvent("PLAYER_REGEN_DISABLED")
    RH.db.profile.toggles.cooldowns = opts.cooldowns or false
    s:AddAura("player", { name = "Moonkin Form", spellId = 24858, duration = 0, expires = 0 })
    if opts.setUp then
        s:AddAura("target", { name = "Faerie Fire", spellId = 770, duration = 300, expires = s.time + 200, harmful = true })
        s:AddAura("target", { name = "Insect Swarm", spellId = 48468, duration = 14, expires = s.time + 12, harmful = true })
        s:AddAura("target", { name = "Moonfire", spellId = 48463, duration = 15, expires = s.time + 12, harmful = true })
        s.cooldowns["Starfall"] = { s.time, 90 }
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

local function Eval(s, text)
    local resolve = s.ns.Expressions.CreateResolver(s.env.RotationHelper.classData)
    local fn, message = s.ns.APL.Compiler.CompileExpression(text, resolve)
    if not fn then error("compile failed: " .. message, 2) end
    return fn(s.ns.State:Reset())
end

local function Eclipse(s, which, remains)
    local name, id = "Eclipse (Lunar)", 48518
    if which == "solar" then name, id = "Eclipse (Solar)", 48517 end
    s:AddAura("player", { name = name, spellId = id, duration = 15, expires = s.time + remains })
end

test("druid: class data and the Balance rotation load cleanly", function()
    local s, RH = Fight()
    eq(#RH.classData.badSpellIds, 0, "spell IDs")
    eq(s.ns.Spec.key, "balance", "spec")
    local apl = s.ns.Recommender:GetAPL()
    eq(apl.name, "Balance (default)", "rotation")
    eq(#apl.errors, 0, "compiles")
    Queue(s, 1)
    eq(#RH.errors, 0, "no errors while running (" .. tostring(RH.errors[1] and RH.errors[1].message) .. ")")
end)

local function Option(s, key, value) s.ns.APLOptions.Set("balance", key, value) end

test("opener: Starfall, Faerie Fire, Insect Swarm, then Wrath (Moonfire with the Glyph of Starfire)", function()
    local s = Fight({ cooldowns = true })
    s.cooldowns["Force of Nature"] = { s.time, 180 }
    eq(Queue(s, 4), "starfall, faerie_fire +1.5, insect_swarm +3.0, wrath +4.5", "opener")
    s = Fight({ cooldowns = true, glyph = true })
    s.cooldowns["Force of Nature"] = { s.time, 180 }
    eq(Queue(s, 4), "starfall, faerie_fire +1.5, insect_swarm +3.0, moonfire +4.5", "opener with the glyph")
end)

-- Faerie Fire and Insect Swarm up, Starfall on cooldown, no Moonfire.
local function NoMoonfire(opts)
    local s, RH = Fight(opts)
    s:AddAura("target", { name = "Faerie Fire", spellId = 770, duration = 300, expires = s.time + 200, harmful = true })
    s:AddAura("target", { name = "Insect Swarm", spellId = 48468, duration = 14, expires = s.time + 12, harmful = true })
    s.cooldowns["Starfall"] = { s.time, 90 }
    return s, RH
end

test("Moonfire is kept up with the Glyph of Starfire or 2 pieces of Tier 9 (a setting)", function()
    local s = NoMoonfire()
    eq(Queue(s, 1), "wrath", "no glyph, no set: Wrath does more")
    s = NoMoonfire({ glyph = true })
    eq(Queue(s, 1), "moonfire", "Glyph of Starfire")
    s = NoMoonfire({ tier9 = 1 })
    eq(Queue(s, 1), "wrath", "1 piece of Tier 9")
    s = NoMoonfire({ tier9 = 2 })
    eq(Queue(s, 1), "moonfire", "2 pieces of Tier 9")
    -- Not on a target about to die.
    s.ns.Targets.TimeToDie = function() return 6 end
    eq(Queue(s, 1), "wrath", "6 seconds to live")
    -- The setting overrides both ways.
    s = NoMoonfire()
    Option(s, "moonfire", "always")
    eq(Queue(s, 1), "moonfire", "always")
    Option(s, "moonfire", "auto")
    s = NoMoonfire({ glyph = true, tier9 = 3 })
    Option(s, "moonfire", "never")
    eq(Queue(s, 1), "wrath", "never")
    -- Moving: it's the instant to press, whatever the setting.
    s.speed = 7
    eq(Queue(s, 1), "moonfire", "never, but moving")
    Option(s, "moonfire", "auto")
end)

test("set_bonus.NAME counts the equipped pieces of an item set", function()
    local s = Fight({ tier9 = 3 })
    eq(Eval(s, "set_bonus.tier9_balance"), 3, "3 pieces")
    eq(Eval(s, "set_bonus.tier9_balance>=2"), 1, "2 piece bonus")
    eq(Eval(s, "set_bonus.tier9_balance>=4"), 0, "no 4 piece bonus")
    -- Taking a piece off.
    s.equipped[1] = nil
    s:FireEvent("PLAYER_EQUIPMENT_CHANGED")
    eq(Eval(s, "set_bonus.tier9_balance"), 2, "2 pieces")
    s = Fight()
    eq(Eval(s, "set_bonus.tier9_balance"), 0, "none")
    local resolve = s.ns.Expressions.CreateResolver(s.env.RotationHelper.classData)
    local fn, message = s.ns.APL.Compiler.CompileExpression("set_bonus.tier99", resolve)
    falsy(fn, "an unknown set doesn't compile")
    truthy(tostring(message):find("unknown item set", 1, true), "message: " .. tostring(message))
end)

test("the review reports Moonfire's uptime only when the rotation keeps it up", function()
    local s, RH = Fight()
    eq(table.concat(RH:ReviewDebuffs(), ","), "insect_swarm", "no glyph")
    truthy(RH:ReviewDebuffs() == RH:ReviewDebuffs(), "the same table every time")
    Option(s, "moonfire", "always")
    eq(table.concat(RH:ReviewDebuffs(), ","), "moonfire,insect_swarm", "always")
    Option(s, "moonfire", "auto")
    s, RH = Fight({ glyph = true })
    eq(table.concat(RH:ReviewDebuffs(), ","), "moonfire,insect_swarm", "glyph")
    Option(s, "moonfire", "never")
    eq(table.concat(RH:ReviewDebuffs(), ","), "insect_swarm", "never")
    Option(s, "moonfire", "auto")
    s, RH = Fight({ tier9 = 2 })
    eq(table.concat(RH:ReviewDebuffs(), ","), "moonfire,insect_swarm", "Tier 9")
end)

test("the potion: with Bloodlust, in a Lunar Eclipse with 8 seconds left, or at the end", function()
    local s, RH = Fight({ setUp = true, cooldowns = true })
    s.cooldowns["Force of Nature"] = { s.time, 180 }
    s.bags[40211] = 2
    s:FireEvent("BAG_UPDATE")
    falsy(Queue(s, 1) == "potion", "nothing up")
    Eclipse(s, "solar", 14)
    falsy(Queue(s, 1) == "potion", "Solar Eclipse")
    s.auras.player[#s.auras.player] = nil
    Eclipse(s, "lunar", 7)
    falsy(Queue(s, 1) == "potion", "7 seconds of Lunar Eclipse left")
    s.auras.player[#s.auras.player] = nil
    Eclipse(s, "lunar", 14)
    eq(Queue(s, 1), "potion", "Lunar Eclipse")
    s.auras.player[#s.auras.player] = nil
    s:AddAura("player", { name = "Bloodlust", spellId = 2825, duration = 40, expires = s.time + 40 })
    eq(Queue(s, 1), "potion", "Bloodlust")
end)

local function Enemies(s, count) s.ns.Targets.ActiveEnemies = function() return count end end

test("Hurricane from 5 enemies (a setting)", function()
    local s = Fight({ setUp = true })
    Enemies(s, 4)
    falsy(Queue(s, 1) == "hurricane", "4 enemies")
    Enemies(s, 5)
    eq(Queue(s, 1), "hurricane", "5 enemies")
    Option(s, "hurricane_enemies", 7)
    falsy(Queue(s, 1) == "hurricane", "5 enemies, set to 7")
    Enemies(s, 7)
    eq(Queue(s, 1), "hurricane", "7 enemies, set to 7")
    Option(s, "hurricane_enemies", 3)
    Enemies(s, 3)
    eq(Queue(s, 1), "hurricane", "3 enemies, set to 3")
    Option(s, "hurricane_enemies", 5)
    -- Starfall first when it's ready.
    s = Fight({ cooldowns = true })
    s.cooldowns["Force of Nature"] = { s.time, 180 }
    Enemies(s, 5)
    eq(Queue(s, 2), "starfall, hurricane +1.5", "Starfall, then Hurricane")
end)

test("Eclipse: Starfire in Lunar, Wrath in Solar", function()
    local s = Fight({ setUp = true })
    Eclipse(s, "lunar", 10)
    eq(Queue(s, 1), "starfire", "Lunar")
    near(Eval(s, "action.starfire.cast_time"), 3.0, "Starlight Wrath 5/5")
    s = Fight({ setUp = true })
    Eclipse(s, "solar", 10)
    eq(Queue(s, 1), "wrath", "Solar")
end)

test("between eclipses: the spell of the last one", function()
    local s = Fight({ setUp = true })
    eq(Queue(s, 1), "wrath", "no Eclipse yet: Wrath (to proc Lunar)")
    Eclipse(s, "lunar", 2)
    Queue(s, 1)
    s.auras.player[#s.auras.player] = nil -- Lunar ran out
    eq(Eval(s, "last.lunar_eclipse"), 1, "last was Lunar")
    eq(Queue(s, 1), "starfire", "keep casting Starfire (to proc Solar)")
    Eclipse(s, "solar", 2)
    Queue(s, 1)
    s.auras.player[#s.auras.player] = nil
    eq(Eval(s, "last.solar_eclipse"), 1, "last was Solar")
    eq(Queue(s, 1), "wrath", "back to Wrath")
end)

test("someone else's Faerie Fire counts; Moonfire while moving", function()
    local s = Fight()
    s:AddAura("target", { name = "Faerie Fire (Feral)", spellId = 16857, duration = 300, expires = s.time + 200,
        harmful = true, caster = "raid3" })
    falsy(Queue(s, 3):find("faerie_fire", 1, true), "a feral's Faerie Fire")
    s = Fight({ setUp = true })
    s.speed = 7
    eq(Queue(s, 1), "moonfire", "moving")
end)

test("simulator: Balance cycles eclipses", function()
    local s = Fight()
    local summary = s.ns.Sim.Summarize(s.ns.Recommender:GetAPL(), { seconds = 180, cooldowns = true }, 2)
    local casts, procs = {}, {}
    for _, c in ipairs(summary.casts) do casts[c.key] = c.perMinute end
    for _, p in ipairs(summary.procs) do procs[p.aura] = p.gained end
    truthy(summary.gcdUsage > 95, "time spent casting " .. summary.gcdUsage)
    truthy((casts.starfire or 0) > 4 and (casts.wrath or 0) > 8, ("Starfire %s, Wrath %s per minute"):format(
        tostring(casts.starfire), tostring(casts.wrath)))
    truthy((procs.lunar_eclipse or 0) >= 2 and (procs.solar_eclipse or 0) >= 2, "both eclipses proc")
    eq(#summary.debuffs, 1, "only Insect Swarm is reported")
    for _, d in ipairs(summary.debuffs) do truthy(d.uptime > 85, d.key .. " uptime " .. d.uptime) end
    eq(casts.moonfire, nil, "no Moonfire without the glyph")
    -- With the Glyph of Starfire: Moonfire too.
    s = Fight({ glyph = true })
    summary = s.ns.Sim.Summarize(s.ns.Recommender:GetAPL(), { seconds = 180, cooldowns = true }, 2)
    eq(#summary.debuffs, 2, "Moonfire and Insect Swarm are reported")
    for _, d in ipairs(summary.debuffs) do truthy(d.uptime > 85, "glyph: " .. d.key .. " uptime " .. d.uptime) end
end)
