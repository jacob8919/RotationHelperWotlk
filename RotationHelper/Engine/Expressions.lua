local ADDON_NAME, ns = ...

-- Binds APL names to getters over the state. Every getter is
-- `function(state) -> number` and reads the state *as of state.now*, so the
-- runner can check a condition at a future time by moving state.now.
--
-- Supported names:
--   buff.KEY.up|down|react|remains|stack       (player buffs)
--   debuff.KEY.* / dot.KEY.*  (+ .ticking)     (our debuffs on the target)
--   cooldown.KEY.ready|up|remains|ready_for|duration
--   pull.active|remains, burst.active|remains
--   runic_power, runic_power.deficit|max|pct
--   runes.blood|unholy|frost|death|total        (ready runes; "rune" works too)
--   runes.TYPE.time_to_N                        (seconds until N of that type are ready)
--   energy/rage/mana(.deficit|.max|.time_to_N)
--   gcd, gcd.remains, time, active_enemies, moving, pet.alive
--   target.health.pct, target.time_to_die
--   talent.KEY.enabled|rank, glyph.KEY.enabled
--   set_bonus.NAME                              (pieces of an item set equipped)
--   toggle.cooldowns
--   option.KEY(.VALUE)                         (rotation settings; Recommender:Compile, Engine/APLOptions.lua)
local Expressions = {}
ns.Expressions = Expressions

local huge, max = math.huge, math.max

local function B(value) return value and 1 or 0 end

---------------------------------------------------------------------------
-- Auras
---------------------------------------------------------------------------
local AURA_FIELDS = {
    up = function(rec, now) return B(rec and rec.expires > now) end,
    down = function(rec, now) return B(not (rec and rec.expires > now)) end,
    remains = function(rec, now)
        if not rec or rec.expires <= now then return 0 end
        return rec.expires == huge and 9999 or rec.expires - now
    end,
    stack = function(rec, now) return (rec and rec.expires > now) and rec.stacks or 0 end,
}
AURA_FIELDS.react = AURA_FIELDS.up
AURA_FIELDS.ticking = AURA_FIELDS.up

local function AuraGetter(parts, classData, listName)
    local key, field = parts[2], parts[3]
    local def = key and classData.auras[key]
    local wantDebuff = listName == "debuffs"
    if not def then return nil, "unknown aura '" .. tostring(key) .. "'" end
    if (def.debuff or false) ~= wantDebuff then
        return nil, ("'%s' is a %s; use %s.%s"):format(key, def.debuff and "debuff" or "buff",
            def.debuff and "dot" or "buff", key)
    end
    local fn = AURA_FIELDS[field or ""]
    if not fn or #parts > 3 then
        return nil, ("unknown field '%s' (use up, down, remains or stack)"):format(tostring(field))
    end
    return function(s) return fn(s[listName][key], s.now) end
end

---------------------------------------------------------------------------
-- Runes
---------------------------------------------------------------------------
local RUNE_TYPES = { blood = true, unholy = true, frost = true, death = true, total = true }

local function RunesReadyAt(s, runeType, at)
    local n = 0
    for i = 1, #s.runes do
        local rune = s.runes[i]
        if rune.readyAt <= at and (runeType == "total" or rune.type == runeType) then n = n + 1 end
    end
    return n
end

-- Seconds until `count` runes of the type are ready (huge if never).
local readyTimes = {}
local function TimeToRunes(s, runeType, count)
    local n = 0
    for i = 1, #s.runes do
        local rune = s.runes[i]
        if runeType == "total" or rune.type == runeType then
            n = n + 1
            readyTimes[n] = rune.readyAt
        end
    end
    if n < count then return huge end
    for i = n + 1, #readyTimes do readyTimes[i] = nil end
    table.sort(readyTimes)
    return max(0, readyTimes[count] - s.now)
end

local function RuneGetter(parts)
    local runeType = parts[2]
    if not RUNE_TYPES[runeType or ""] then
        return nil, "unknown rune type '" .. tostring(runeType) .. "' (use blood, unholy, frost, death or total)"
    end
    if #parts == 2 then
        return function(s) return RunesReadyAt(s, runeType, s.now) end
    end
    local count = #parts == 3 and tonumber((parts[3] or ""):match("^time_to_(%d)$"))
    if not count or count < 1 or count > 6 then
        return nil, "unknown rune field '" .. tostring(parts[3]) .. "' (use time_to_1 .. time_to_6)"
    end
    return function(s) return TimeToRunes(s, runeType, count) end
end

---------------------------------------------------------------------------
-- Everything else
---------------------------------------------------------------------------
-- The class's power (runic power, mana, rage) at the moment being checked.
local function Power(s) return ns.Resources.PowerAt(s, s.now) end
local function PowerDeficit(s) return s.powerMax - ns.Resources.PowerAt(s, s.now) end
local function PowerMax(s) return s.powerMax end
local function PowerPct(s) return s.powerMax > 0 and ns.Resources.PowerAt(s, s.now) / s.powerMax * 100 or 0 end

-- Names with no parameters, e.g. "gcd.remains".
local SIMPLE = {
    runic_power = Power,
    ["runic_power.deficit"] = PowerDeficit,
    ["runic_power.max"] = PowerMax,
    ["runic_power.pct"] = PowerPct,
    -- Mana and rage: the same numbers, for classes that use them. Rage
    -- counts the expected income up to the moment the condition is checked.
    mana = Power,
    ["mana.deficit"] = PowerDeficit,
    ["mana.max"] = PowerMax,
    ["mana.pct"] = PowerPct,
    rage = Power,
    ["rage.deficit"] = PowerDeficit,
    ["rage.max"] = PowerMax,
    -- Energy (Rogue, cat), with its regeneration up to the moment checked.
    energy = Power,
    ["energy.deficit"] = PowerDeficit,
    ["energy.max"] = PowerMax,
    combo_points = function(s) return s.comboPoints or 0 end,
    -- Hunters: seconds until the next Auto Shot (0 when Auto Shot is off).
    ["auto_shot.remains"] = function(s)
        local shot = ns.AutoShot and ns.AutoShot.NextAt(s, s.now)
        return shot and max(0, shot - s.now) or 0
    end,
    -- Warrior stances (GetShapeshiftForm: 1 battle, 2 defensive, 3 berserker).
    ["stance.battle"] = function(s) return B(s.form == 1) end,
    ["stance.defensive"] = function(s) return B(s.form == 2) end,
    ["stance.berserker"] = function(s) return B(s.form == 3) end,
    gcd = function(s) return s.gcdDuration end,
    ["gcd.remains"] = function(s) return max(0, s.gcdEnd - s.now) end,
    time = function(s) return s.combatStart and max(0, s.now - s.combatStart) or 0 end,
    active_enemies = function(s) return s.activeEnemies end,
    moving = function(s) return B(s.moving) end,
    ["pet.alive"] = function(s) return B(s.petAlive) end,
    -- Pull timer (DBM/BigWigs or /rh pull): active while counting down.
    -- Times are absolute, so conditions checked at a future moment see the
    -- countdown as it will be then.
    ["pull.active"] = function(s) return B(s.pullAt ~= nil) end,
    ["pull.remains"] = function(s) return s.pullAt and max(0, s.pullAt - s.now) or 0 end,
    -- Burst window: a notable damage buff is up (Engine/Burst.lua).
    ["burst.active"] = function(s) return B((s.burstUntil or 0) > s.now) end,
    ["burst.remains"] = function(s) return max(0, (s.burstUntil or 0) - s.now) end,
    ["target.health.pct"] = function(s) return s.target.healthPct end,
    ["health.pct"] = function(s) return s.healthPct or 100 end, -- yours
    -- 3600 when unknown or the target isn't losing health.
    ["target.time_to_die"] = function(s) return s.target.timeToDie end,
    -- The target is a boss (skull level, "worldboss" or a known boss name,
    -- Engine/Bosses.lua): immune to stuns, for one (Concussion Blow).
    ["target.boss"] = function(s) return B(ns.State.IsBossFight(s.target)) end,
    ["toggle.cooldowns"] = function(s) return B(s.cooldownsEnabled) end,
    -- The CD toggle alone (no boss check): for short cooldowns used on trash too.
    ["toggle.short_cooldowns"] = function(s) return B(s.shortCooldownsEnabled ~= false) end,
    -- Consumables allowed right now (the POT toggle; bosses only by default).
    ["toggle.consumables"] = function(s) return B(s.consumablesAllowed ~= false) end,
    -- Enemies with all of the class's spreadable dots (diseases), the
    -- target included (Engine/Dots.lua).
    diseased_enemies = function(s) return ns.Dots.Diseased(s) end,
}

-- energy.time_to_N (and rage., mana.): seconds until the power reaches N
-- with the expected regeneration (or income), 0 if it's there already, and
-- a huge number if it never gets there. For pooling:
-- wait,sec=energy.time_to_75,if=cooldown.shadow_dance.remains<energy.time_to_75
local function PowerTimeGetter(parts)
    local amount = #parts == 2 and tonumber(parts[2]:match("^time_to_(%d+)$"))
    if not amount then
        return nil, "use " .. parts[1] .. ", " .. parts[1] .. ".deficit or " .. parts[1] .. ".time_to_N"
    end
    return function(s)
        if amount > s.powerMax then return huge end
        local at = ns.Resources.TimeFor(s, amount)
        if not at then return huge end
        -- TimeFor counts from the last reading; now may be later.
        return max(0, at - s.now)
    end
end

-- active_dot.KEY: enemies with that dot, the target included.
local function ActiveDotGetter(parts, classData)
    local key = parts[2]
    local aura = key and classData.auras[key]
    if #parts ~= 2 or not (aura and aura.debuff) then
        return nil, "use active_dot.NAME with a dot, e.g. active_dot.frost_fever"
    end
    return function(s) return ns.Dots.Count(s, key) end
end

local function CooldownGetter(parts, classData)
    local key, field = parts[2], parts[3]
    if not (key and classData.abilities[key]) then
        return nil, "unknown ability '" .. tostring(key) .. "'"
    end
    if #parts ~= 3 then return nil, "use cooldown." .. key .. ".ready or .remains" end
    if field == "ready" or field == "up" then
        return function(s)
            local cd = s.cooldowns[key]
            return B(not cd or cd.readyAt <= s.now)
        end
    elseif field == "remains" then
        return function(s)
            local cd = s.cooldowns[key]
            return cd and max(0, cd.readyAt - s.now) or 0
        end
    elseif field == "ready_for" then
        -- Seconds it has been ready (0 while on cooldown).
        return function(s)
            local since = s.readySince and s.readySince[key]
            return since and max(0, s.now - since) or 0
        end
    elseif field == "duration" then
        local base = classData.abilities[key].cooldown or 0
        return function(s)
            local cd = s.cooldowns[key]
            return cd and cd.duration or base
        end
    end
    return nil, "unknown cooldown field '" .. tostring(field) .. "' (use ready, remains, ready_for or duration)"
end

-- Talents and glyphs come from the Spec module, not the state; they can't
-- change mid-evaluation. Names aren't validated, as the talent list is
-- only known once the talent API has loaded.
local function TalentGetter(parts)
    local key, field = parts[2], parts[3]
    if #parts ~= 3 or (field ~= "enabled" and field ~= "rank") then
        return nil, "use talent.NAME.enabled or talent.NAME.rank"
    end
    local Spec = ns.Spec
    if field == "rank" then return function() return Spec:TalentRank(key) end end
    return function() return B(Spec:TalentRank(key) > 0) end
end

local function GlyphGetter(parts)
    if #parts ~= 3 or parts[3] ~= "enabled" then return nil, "use glyph.NAME.enabled" end
    local key, Spec = parts[2], ns.Spec
    return function() return B(Spec:HasGlyph(key)) end
end

-- set_bonus.NAME: how many pieces of an item set (classData.itemSets) are
-- equipped, e.g. set_bonus.tier9_balance>=2. Read by Engine/Items.lua when
-- your gear changes.
local function SetBonusGetter(parts, classData)
    local key = parts[2]
    if #parts ~= 2 or not (classData.itemSets and classData.itemSets[key]) then
        return nil, "unknown item set '" .. tostring(key) .. "' (use set_bonus.NAME, a set in the class data's itemSets)"
    end
    return function()
        local Items = ns.Items
        return Items and Items.setPieces[key] or 0
    end
end

-- totem.ELEMENT.up / .remains (fire, earth, water, air), or totem.KEY.up /
-- .remains for a specific totem ability (totem.magma_totem.remains).
local ELEMENTS = { fire = true, earth = true, water = true, air = true }
local function TotemGetter(parts, classData)
    local what, field = parts[2], parts[3]
    if #parts ~= 3 or (field ~= "up" and field ~= "remains") then
        return nil, "use totem.fire.up / .remains, or totem.NAME.up / .remains"
    end
    local element, key = what, nil
    if not ELEMENTS[what] then
        local ability = classData.abilities[what]
        if not (ability and ability.totem) then return nil, "unknown totem '" .. tostring(what) .. "'" end
        element, key = ability.totem, what
    end
    local function Remains(s)
        local keys = s.totemKey
        if not keys or not keys[element] or (key and keys[element] ~= key) then return 0 end
        return max(0, s.totemExpires[element] - s.now)
    end
    if field == "remains" then return Remains end
    return function(s) return B(Remains(s) > 0) end
end

-- action.KEY.cast_time: its (hasted) cast or channel time; execute_time:
-- that or the GCD, whichever is longer. For refreshing a DoT just before it
-- runs out: vampiric_touch,if=dot.vampiric_touch.remains<action.vampiric_touch.cast_time
local function ActionGetter(parts, classData)
    local key, field = parts[2], parts[3]
    local ability = key and classData.abilities[key]
    if not ability then return nil, "unknown ability '" .. tostring(key) .. "'" end
    if #parts ~= 3 then return nil, "use action." .. key .. ".cast_time or .execute_time" end
    if field == "cast_time" then
        return function(s) return ns.Abilities.CastTime(s, ability) end
    elseif field == "execute_time" then
        return function(s)
            return max(ns.Abilities.Gcd(s, ability), ns.Abilities.CastTime(s, ability))
        end
    end
    return nil, "unknown action field '" .. tostring(field) .. "' (use cast_time or execute_time)"
end

-- last.KEY: 1 if KEY is the most recent buff of the class's lastAuraGroup
-- (Balance: last.lunar_eclipse after Lunar Eclipse, even once it ran out).
local function LastGetter(parts, classData)
    local key = parts[2]
    local group = classData.lastAuraGroup
    local known = false
    for _, k in ipairs(group or {}) do if k == key then known = true end end
    if #parts ~= 2 or not known then return nil, "use last.NAME with one of: " .. table.concat(group or {}, ", ") end
    return function(s) return B(s.lastAura == key) end
end

-- target.type.NAME: the target's creature type, e.g. target.type.undead.
local function TargetGetter(parts)
    if #parts == 3 and parts[2] == "type" then
        local wanted = parts[3]
        return function(s) return B(s.target.creatureType == wanted) end
    end
    return nil, "unknown target name (use target.health.pct, target.time_to_die, target.boss or target.type.NAME)"
end

local PREFIXES = {
    buff = function(parts, classData) return AuraGetter(parts, classData, "buffs") end,
    debuff = function(parts, classData) return AuraGetter(parts, classData, "debuffs") end,
    dot = function(parts, classData) return AuraGetter(parts, classData, "debuffs") end,
    cooldown = CooldownGetter,
    runes = RuneGetter,
    rune = RuneGetter,
    talent = TalentGetter,
    glyph = GlyphGetter,
    set_bonus = SetBonusGetter,
    active_dot = ActiveDotGetter,
    target = TargetGetter,
    totem = TotemGetter,
    action = ActionGetter,
    last = LastGetter,
    energy = PowerTimeGetter,
    rage = PowerTimeGetter,
    mana = PowerTimeGetter,
}

-- Returns resolve(name) -> getter, or nil + message.
function Expressions.CreateResolver(classData)
    return function(name)
        if SIMPLE[name] then return SIMPLE[name] end
        local parts = {}
        for part in name:gmatch("[^%.]+") do parts[#parts + 1] = part end
        local prefix = PREFIXES[parts[1]]
        if prefix then return prefix(parts, classData) end
        return nil, "unknown name '" .. name .. "'"
    end
end
