-- Offline rotation simulator: compares rotations side by side.
--
--   lua tests/sim.lua <blood|frost|unholy|retribution|protection|arms|fury|enhancement|shadow|fire|arcane|affliction|destruction|elemental|balance|combat|assassination|feral_combat|marksmanship|survival|beast_mastery|subtlety|frost_mage|demonology|protection_warrior> [options] [rotation files...]
--
-- Without files it simulates the spec's default rotation. With files, each
-- file is simulated (add "default" to include the default for comparison).
-- Options:
--   --seconds N     fight length (300)
--   --runs N        fights to average (20)
--   --enemies N     targets for AoE lists (1)
--   --seed N        first random seed (1)
--   --no-cooldowns  as if cooldowns were toggled off
--
-- Uses a typical 3.3.5 build for the spec (below) and the mocked client
-- from the test suite; the numbers are proxies, not damage.
package.path = "./tests/?.lua;" .. package.path
local Mock = require("wowmock")

local BUILDS = {
    demonology = {
        class = "WARLOCK", power = { type = 0, current = 20000, max = 20000 },
        talents = {
            { name = "Affliction", talents = { { "Improved Corruption", 5 } } },
            { name = "Demonology", talents = { { "Metamorphosis", 1 }, { "Decimation", 2 }, { "Molten Core", 3 },
                { "Demonic Empowerment", 1 }, { "Nemesis", 3 }, { "Summon Felguard", 1 } } },
            { name = "Destruction", talents = { { "Bane", 5 } } },
        },
        spells = { "Shadow Bolt", "Incinerate", "Soul Fire", "Immolate", "Corruption", "Curse of Doom", "Curse of Agony",
            "Metamorphosis", "Immolation Aura", "Demonic Empowerment", "Life Tap", "Fel Armor", "Demon Skin", "Searing Pain" },
    },
    frost_mage = {
        class = "MAGE", spec = "frost", power = { type = 0, current = 20000, max = 20000 },
        talents = {
            { name = "Arcane", talents = { { "Arcane Focus", 3 } } },
            { name = "Fire", talents = {} },
            { name = "Frost", talents = { { "Improved Frostbolt", 5 }, { "Fingers of Frost", 2 }, { "Brain Freeze", 3 },
                { "Deep Freeze", 1 }, { "Ice Floes", 3 }, { "Icy Veins", 1 }, { "Cold Snap", 1 },
                { "Summon Water Elemental", 1 } } },
        },
        spells = { "Frostbolt", "Frostfire Bolt", "Ice Lance", "Deep Freeze", "Icy Veins", "Cold Snap",
            "Summon Water Elemental", "Mirror Image", "Evocation", "Molten Armor", "Counterspell", "Arcane Intellect", "Scorch" },
    },
    subtlety = {
        class = "ROGUE", power = { type = 3, current = 100, max = 100 },
        talents = {
            { name = "Assassination", talents = { { "Malice", 5 } } },
            { name = "Combat", talents = { { "Precision", 5 } } },
            { name = "Subtlety", talents = { { "Shadow Dance", 1 }, { "Premeditation", 1 }, { "Hemorrhage", 1 },
                { "Slaughter from the Shadows", 5 }, { "Relentless Strikes", 5 }, { "Honor Among Thieves", 3 } } },
        },
        spells = { "Hemorrhage", "Backstab", "Ambush", "Premeditation", "Shadow Dance", "Slice and Dice", "Rupture",
            "Eviscerate", "Kick", "Sinister Strike" },
    },
    beast_mastery = {
        class = "HUNTER", power = { type = 0, current = 22000, max = 22000 },
        talents = {
            { name = "Beast Mastery", talents = { { "Bestial Wrath", 1 }, { "The Beast Within", 1 }, { "Longevity", 3 },
                { "Ferocious Inspiration", 3 }, { "Kindred Spirits", 5 } } },
            { name = "Marksmanship", talents = { { "Lethal Shots", 5 } } },
            { name = "Survival", talents = { { "Catlike Reflexes", 3 } } },
        },
        spells = { "Steady Shot", "Arcane Shot", "Aimed Shot", "Multi-Shot", "Serpent Sting", "Kill Shot", "Hunter's Mark",
            "Rapid Fire", "Kill Command", "Bestial Wrath", "Aspect of the Dragonhawk", "Aspect of the Viper", "Auto Shot" },
    },
    survival = {
        class = "HUNTER", power = { type = 0, current = 22000, max = 22000 },
        talents = {
            { name = "Beast Mastery", talents = { { "Improved Aspect of the Hawk", 5 } } },
            { name = "Marksmanship", talents = { { "Lethal Shots", 5 } } },
            { name = "Survival", talents = { { "Lock and Load", 3 }, { "Explosive Shot", 1 }, { "Black Arrow", 1 },
                { "Hunting Party", 5 }, { "Expose Weakness", 3 } } },
        },
        spells = { "Explosive Shot", "Black Arrow", "Steady Shot", "Arcane Shot", "Aimed Shot", "Multi-Shot", "Serpent Sting",
            "Kill Shot", "Hunter's Mark", "Rapid Fire", "Kill Command", "Aspect of the Dragonhawk", "Aspect of the Viper",
            "Auto Shot" },
    },
    marksmanship = {
        class = "HUNTER", power = { type = 0, current = 22000, max = 22000 },
        talents = {
            { name = "Beast Mastery", talents = { { "Improved Aspect of the Hawk", 5 } } },
            { name = "Marksmanship", talents = { { "Chimera Shot", 1 }, { "Rapid Killing", 2 }, { "Readiness", 1 },
                { "Silencing Shot", 1 }, { "Aimed Shot", 1 } } },
            { name = "Survival", talents = { { "Hunting Party", 5 } } },
        },
        spells = { "Steady Shot", "Arcane Shot", "Chimera Shot", "Aimed Shot", "Multi-Shot", "Serpent Sting", "Kill Shot",
            "Hunter's Mark", "Silencing Shot", "Rapid Fire", "Readiness", "Kill Command", "Aspect of the Dragonhawk",
            "Aspect of the Viper", "Auto Shot" },
    },
    feral_combat = {
        class = "DRUID", power = { type = 3, current = 100, max = 100 },
        talents = {
            { name = "Balance", talents = { { "Starlight Wrath", 2 } } },
            { name = "Feral Combat", talents = { { "Ferocity", 5 }, { "Shredding Attacks", 2 }, { "King of the Jungle", 3 },
                { "Berserk", 1 }, { "Mangle", 1 }, { "Improved Mangle", 3 }, { "Primal Fury", 2 } } },
            { name = "Restoration", talents = { { "Omen of Clarity", 1 } } },
        },
        glyphs = { "Glyph of Omen of Clarity", "Glyph of Rip" },
        spells = { "Cat Form", "Mangle (Cat)", "Shred", "Rake", "Rip", "Savage Roar", "Ferocious Bite", "Tiger's Fury",
            "Berserk", "Faerie Fire (Feral)", "Mark of the Wild", "Swipe (Cat)" },
    },
    assassination = {
        class = "ROGUE", power = { type = 3, current = 100, max = 100 },
        talents = {
            { name = "Assassination", talents = { { "Mutilate", 1 }, { "Seal Fate", 5 }, { "Cold Blood", 1 },
                { "Hunger for Blood", 1 }, { "Focused Attacks", 3 }, { "Improved Slice and Dice", 2 }, { "Malice", 5 },
                { "Overkill", 1 } } },
            { name = "Combat", talents = { { "Precision", 5 } } },
            { name = "Subtlety", talents = { { "Relentless Strikes", 5 }, { "Elusiveness", 2 } } },
        },
        spells = { "Mutilate", "Envenom", "Hunger for Blood", "Cold Blood", "Slice and Dice", "Rupture", "Eviscerate",
            "Kick", "Sinister Strike", "Vanish" },
    },
    combat = {
        class = "ROGUE", power = { type = 3, current = 100, max = 100 },
        talents = {
            { name = "Assassination", talents = { { "Malice", 5 } } },
            { name = "Combat", talents = { { "Improved Sinister Strike", 2 }, { "Vitality", 3 }, { "Combat Potency", 5 },
                { "Killing Spree", 1 }, { "Adrenaline Rush", 1 }, { "Blade Flurry", 1 }, { "Improved Slice and Dice", 2 } } },
            { name = "Subtlety", talents = {} },
        },
        spells = { "Sinister Strike", "Slice and Dice", "Rupture", "Eviscerate", "Killing Spree", "Adrenaline Rush",
            "Blade Flurry", "Kick" },
    },
    balance = {
        class = "DRUID", power = { type = 0, current = 20000, max = 20000 },
        talents = {
            { name = "Balance", talents = { { "Starlight Wrath", 5 }, { "Eclipse", 3 }, { "Nature's Splendor", 1 },
                { "Moonkin Form", 1 }, { "Starfall", 1 }, { "Force of Nature", 1 }, { "Improved Faerie Fire", 3 } } },
            { name = "Feral Combat", talents = {} },
            { name = "Restoration", talents = { { "Intensity", 3 } } },
        },
        spells = { "Wrath", "Starfire", "Moonfire", "Insect Swarm", "Faerie Fire", "Starfall", "Force of Nature",
            "Hurricane", "Moonkin Form", "Entangling Roots", "Mark of the Wild" },
    },
    elemental = {
        class = "SHAMAN", power = { type = 0, current = 22000, max = 22000 },
        talents = {
            { name = "Elemental", talents = { { "Lightning Mastery", 5 }, { "Elemental Mastery", 1 }, { "Thunderstorm", 1 },
                { "Totem of Wrath", 1 }, { "Lava Flows", 3 }, { "Reverberation", 5 } } },
            { name = "Enhancement", talents = { { "Ancestral Knowledge", 5 } } },
            { name = "Restoration", talents = {} },
        },
        spells = { "Lava Burst", "Lightning Bolt", "Chain Lightning", "Flame Shock", "Earth Shock", "Frost Shock",
            "Thunderstorm", "Elemental Mastery", "Totem of Wrath", "Fire Elemental Totem", "Water Shield", "Wind Shear",
            "Lesser Healing Wave", "Lightning Shield" },
    },
    destruction = {
        class = "WARLOCK", power = { type = 0, current = 20000, max = 20000 },
        talents = {
            { name = "Affliction", talents = { { "Improved Curse of Agony", 2 } } },
            { name = "Demonology", talents = { { "Demonic Embrace", 3 } } },
            { name = "Destruction", talents = { { "Bane", 5 }, { "Emberstorm", 5 }, { "Backdraft", 3 }, { "Conflagrate", 1 },
                { "Chaos Bolt", 1 }, { "Ruin", 5 }, { "Devastation", 1 } } },
        },
        spells = { "Immolate", "Conflagrate", "Chaos Bolt", "Incinerate", "Curse of Doom", "Curse of Agony", "Corruption",
            "Shadow Bolt", "Seed of Corruption", "Searing Pain", "Life Tap", "Fel Armor", "Demon Skin" },
    },
    affliction = {
        class = "WARLOCK", power = { type = 0, current = 20000, max = 20000 },
        talents = {
            { name = "Affliction", talents = { { "Everlasting Affliction", 5 }, { "Haunt", 1 }, { "Unstable Affliction", 1 },
                { "Pandemic", 1 }, { "Shadow Embrace", 5 } } },
            { name = "Demonology", talents = { { "Demonic Embrace", 3 } } },
            { name = "Destruction", talents = { { "Bane", 5 } } },
        },
        spells = { "Haunt", "Corruption", "Unstable Affliction", "Curse of Agony", "Curse of the Elements", "Shadow Bolt",
            "Drain Soul", "Seed of Corruption", "Searing Pain", "Life Tap", "Fel Armor", "Demon Skin" },
    },
    arcane = {
        class = "MAGE", power = { type = 0, current = 20000, max = 20000 },
        talents = {
            { name = "Arcane", talents = { { "Missile Barrage", 5 }, { "Arcane Flows", 2 }, { "Arcane Power", 1 },
                { "Presence of Mind", 1 }, { "Arcane Empowerment", 3 } } },
            { name = "Fire", talents = { { "Improved Fireball", 2 } } },
            { name = "Frost", talents = {} },
        },
        spells = { "Arcane Blast", "Arcane Missiles", "Arcane Barrage", "Arcane Power", "Presence of Mind",
            "Mirror Image", "Evocation", "Molten Armor", "Counterspell", "Arcane Intellect", "Scorch", "Fireball" },
    },
    fire = {
        class = "MAGE", power = { type = 0, current = 20000, max = 20000 },
        talents = {
            { name = "Arcane", talents = { { "Arcane Focus", 3 } } },
            { name = "Fire", talents = { { "Improved Fireball", 5 }, { "Improved Scorch", 3 }, { "Hot Streak", 3 },
                { "Living Bomb", 1 }, { "Combustion", 1 } } },
            { name = "Frost", talents = {} },
        },
        spells = { "Fireball", "Pyroblast", "Living Bomb", "Scorch", "Fire Blast", "Flamestrike", "Combustion",
            "Mirror Image", "Evocation", "Molten Armor", "Counterspell", "Arcane Intellect" },
    },
    shadow = {
        class = "PRIEST", power = { type = 0, current = 22000, max = 22000 },
        talents = {
            { name = "Discipline", talents = { { "Twin Disciplines", 5 } } },
            { name = "Holy", talents = {} },
            { name = "Shadow", talents = { { "Improved Mind Blast", 5 }, { "Pain and Suffering", 3 }, { "Vampiric Touch", 1 },
                { "Shadowform", 1 }, { "Dispersion", 1 }, { "Misery", 3 } } },
        },
        spells = { "Vampiric Touch", "Shadow Word: Pain", "Devouring Plague", "Mind Blast", "Mind Flay", "Mind Sear",
            "Shadow Word: Death", "Shadowfiend", "Dispersion", "Shadowform", "Inner Fire", "Vampiric Embrace",
            "Silence", "Power Word: Fortitude" },
    },
    enhancement = {
        class = "SHAMAN", power = { type = 0, current = 20000, max = 20000 },
        talents = {
            { name = "Elemental", talents = { { "Convection", 5 }, { "Reverberation", 5 } } },
            { name = "Enhancement", talents = { { "Maelstrom Weapon", 5 }, { "Improved Fire Nova", 2 }, { "Stormstrike", 1 },
                { "Lava Lash", 1 }, { "Feral Spirit", 1 }, { "Shamanistic Rage", 1 }, { "Dual Wield", 1 } } },
            { name = "Restoration", talents = {} },
        },
        spells = { "Stormstrike", "Lava Lash", "Earth Shock", "Flame Shock", "Frost Shock", "Lightning Bolt",
            "Chain Lightning", "Fire Nova", "Magma Totem", "Searing Totem", "Lightning Shield", "Feral Spirit",
            "Shamanistic Rage", "Wind Shear" },
    },
    arms = {
        class = "WARRIOR", power = { type = 1, current = 20, max = 100 },
        talents = {
            { name = "Arms", talents = { { "Improved Heroic Strike", 3 }, { "Taste for Blood", 3 }, { "Sudden Death", 3 },
                { "Improved Mortal Strike", 3 }, { "Unrelenting Assault", 2 }, { "Bladestorm", 1 }, { "Mortal Strike", 1 } } },
            { name = "Fury", talents = { { "Improved Berserker Rage", 2 } } },
            { name = "Protection", talents = {} },
        },
        spells = { "Mortal Strike", "Rend", "Overpower", "Bladestorm", "Sweeping Strikes", "Slam", "Execute",
            "Heroic Strike", "Cleave", "Battle Shout", "Bloodrage", "Berserker Rage", "Hamstring", "Pummel" },
    },
    fury = {
        class = "WARRIOR", power = { type = 1, current = 20, max = 100 },
        talents = {
            { name = "Arms", talents = { { "Improved Heroic Strike", 3 } } },
            { name = "Fury", talents = { { "Bloodsurge", 3 }, { "Intensify Rage", 3 }, { "Improved Berserker Rage", 2 },
                { "Death Wish", 1 }, { "Bloodthirst", 1 }, { "Titan's Grip", 1 } } },
            { name = "Protection", talents = {} },
        },
        spells = { "Bloodthirst", "Whirlwind", "Slam", "Execute", "Heroic Strike", "Cleave", "Battle Shout",
            "Bloodrage", "Berserker Rage", "Death Wish", "Recklessness", "Pummel", "Hamstring" },
    },
    protection_warrior = {
        class = "WARRIOR", spec = "protection", power = { type = 1, current = 20, max = 100 },
        talents = {
            { name = "Arms", talents = { { "Improved Heroic Strike", 3 } } },
            { name = "Fury", talents = {} },
            { name = "Protection", talents = { { "Improved Thunder Clap", 3 }, { "Shield Mastery", 2 },
                { "Concussion Blow", 1 }, { "Devastate", 1 }, { "Blood and Thunder", 2 }, { "Sword and Board", 3 },
                { "Shockwave", 1 } } },
        },
        spells = { "Shield Slam", "Revenge", "Devastate", "Thunder Clap", "Demoralizing Shout", "Concussion Blow",
            "Shockwave", "Shield Block", "Last Stand", "Shield Wall", "Heroic Throw", "Defensive Stance", "Shield Bash",
            "Heroic Strike", "Cleave", "Commanding Shout", "Battle Shout", "Bloodrage", "Hamstring" },
    },
    retribution = {
        class = "PALADIN", power = { type = 0, current = 25000, max = 25000 },
        talents = {
            { name = "Holy", talents = { { "Divine Intellect", 5 } } },
            { name = "Protection", talents = { { "Divine Strength", 5 } } },
            { name = "Retribution", talents = { { "Improved Judgements", 2 }, { "The Art of War", 2 },
                { "Sanctified Wrath", 2 }, { "Judgements of the Wise", 3 } } },
        },
        spells = { "Crusader Strike", "Divine Storm", "Judgement of Light", "Consecration", "Exorcism",
            "Hammer of Wrath", "Holy Wrath", "Avenging Wrath", "Divine Plea", "Seal of Vengeance", "Blessing of Might" },
    },
    protection = {
        class = "PALADIN", power = { type = 0, current = 10000, max = 10000 },
        talents = {
            { name = "Holy", talents = {} },
            { name = "Protection", talents = { { "Holy Shield", 1 }, { "Avenger's Shield", 1 },
                { "Hammer of the Righteous", 1 }, { "Guarded by the Light", 2 }, { "Sacred Duty", 2 },
                { "Divine Guardian", 2 }, { "Touched by the Light", 3 } } },
            { name = "Retribution", talents = { { "Improved Judgements", 2 } } },
        },
        spells = { "Shield of Righteousness", "Hammer of the Righteous", "Holy Shield", "Avenger's Shield",
            "Righteous Fury", "Sacred Shield", "Divine Protection", "Judgement of Light", "Consecration",
            "Hammer of Wrath", "Holy Wrath", "Avenging Wrath", "Divine Plea", "Seal of Vengeance", "Blessing of Might" },
    },
    blood = {
        talents = {
            { name = "Blood", talents = { { "Heart Strike", 1 }, { "Dancing Rune Weapon", 1 }, { "Hysteria", 1 },
                { "Rune Tap", 1 }, { "Vampiric Blood", 1 }, { "Butchery", 2 }, { "Subversion", 3 },
                { "Bladed Armor", 5 }, { "Blood-Caked Blade", 3 }, { "Veteran of the Third War", 3 },
                { "Might of Mograine", 3 }, { "Bloody Vengeance", 3 }, { "Improved Death Strike", 2 },
                { "Sudden Doom", 3 }, { "Blood Gorged", 5 }, { "Dark Conviction", 5 } } },
            { name = "Frost", talents = { { "Improved Icy Touch", 3 } } },
            { name = "Unholy", talents = { { "Epidemic", 2 }, { "Virulence", 3 }, { "Morbidity", 3 } } },
        },
        spells = { "Icy Touch", "Plague Strike", "Heart Strike", "Death Strike", "Death Coil", "Pestilence",
            "Blood Boil", "Death and Decay", "Horn of Winter", "Blood Tap", "Empower Rune Weapon",
            "Dancing Rune Weapon", "Hysteria", "Rune Tap", "Vampiric Blood", "Rune Strike", "Mind Freeze" },
    },
    frost = {
        talents = {
            { name = "Blood", talents = { { "Subversion", 3 }, { "Butchery", 2 } } },
            { name = "Frost", talents = { { "Blood of the North", 3 }, { "Killing Machine", 5 },
                { "Chill of the Grave", 2 }, { "Rime", 3 }, { "Unbreakable Armor", 1 }, { "Deathchill", 1 },
                { "Howling Blast", 1 }, { "Frost Strike", 1 }, { "Icy Talons", 5 }, { "Merciless Combat", 2 } } },
            { name = "Unholy", talents = { { "Epidemic", 2 } } },
        },
        spells = { "Icy Touch", "Plague Strike", "Obliterate", "Frost Strike", "Howling Blast", "Blood Strike",
            "Pestilence", "Blood Boil", "Death and Decay", "Horn of Winter", "Blood Tap", "Unbreakable Armor",
            "Empower Rune Weapon", "Deathchill", "Death Coil", "Mind Freeze" },
    },
    unholy = {
        talents = {
            { name = "Blood", talents = { { "Subversion", 3 } } },
            { name = "Frost", talents = { { "Icy Talons", 5 } } },
            { name = "Unholy", talents = { { "Reaping", 3 }, { "Desolation", 5 }, { "Dirge", 2 },
                { "Master of Ghouls", 1 }, { "Epidemic", 2 }, { "Ghoul Frenzy", 1 }, { "Bone Shield", 1 },
                { "Summon Gargoyle", 1 }, { "Morbidity", 3 } } },
        },
        spells = { "Icy Touch", "Plague Strike", "Scourge Strike", "Blood Strike", "Death Coil", "Pestilence",
            "Blood Boil", "Death and Decay", "Horn of Winter", "Raise Dead", "Ghoul Frenzy", "Summon Gargoyle",
            "Bone Shield", "Blood Tap", "Empower Rune Weapon", "Mind Freeze" },
    },
}

local function Usage(message)
    if message then print(message) end
    print("usage: lua tests/sim.lua <blood|frost|unholy|retribution|protection|arms|fury|enhancement|shadow|fire|arcane|affliction|destruction|elemental|balance|combat|assassination|feral_combat|marksmanship|survival|beast_mastery|subtlety|frost_mage|demonology|protection_warrior> [--seconds N] [--runs N] [--enemies N] [--seed N] "
        .. "[--no-cooldowns] [default] [rotation files...]")
    os.exit(1)
end

-- Arguments
local specKey = arg[1]
local build = BUILDS[specKey or ""]
if not build then Usage(specKey and ("unknown spec '" .. specKey .. "'") or nil) end
local opts, runs, files = { seconds = 300, seed = 1, enemies = 1 }, 20, {}
local i = 2
while arg[i] do
    local a = arg[i]
    if a == "--seconds" then opts.seconds = tonumber(arg[i + 1]); i = i + 1
    elseif a == "--runs" then runs = tonumber(arg[i + 1]); i = i + 1
    elseif a == "--enemies" then opts.enemies = tonumber(arg[i + 1]); i = i + 1
    elseif a == "--seed" then opts.seed = tonumber(arg[i + 1]); i = i + 1
    elseif a == "--no-cooldowns" then opts.cooldowns = false
    elseif a:sub(1, 2) == "--" then Usage("unknown option " .. a)
    else files[#files + 1] = a end
    i = i + 1
end
if #files == 0 then files[1] = "default" end

-- A mocked client with the build
local s = Mock.NewSession({ class = build.class })
if build.power then s.power = build.power end
s.talentTabs = build.talents
s:LoadAddon()
s:Learn(unpack(build.spells))
-- Glyphs by name (a build's `glyphs`), as the addon finds them.
for socket, name in ipairs(build.glyphs or {}) do
    local id = 999000 + socket
    s.glyphs[socket] = id
    s.spells[id] = { name, "i" }
end
if build.glyphs then s:FireEvent("PLAYER_TALENT_UPDATE") end
local ns = s.ns
local treeKey = build.spec or specKey
if ns.Spec.key ~= treeKey then Usage("the build didn't come out as " .. treeKey) end

-- Compile each rotation
local rotations = {}
for _, file in ipairs(files) do
    local text
    if file == "default" then
        text = ns.APLs[build.class or "DEATHKNIGHT"][treeKey].text
    else
        local f = io.open(file, "r")
        if not f then Usage("can't read " .. file) end
        text = f:read("*a")
        f:close()
    end
    local apl = ns.Recommender:Compile(text, treeKey)
    if #apl.errors > 0 then
        print(file .. " has errors:")
        for _, err in ipairs(apl.errors) do print("  " .. ns.APL.Compiler.FormatError(err)) end
        os.exit(1)
    end
    rotations[#rotations + 1] = { name = file, summary = ns.Sim.Summarize(apl, opts, runs) }
end

-- Side-by-side table
local rows = {
    { "Time spent casting %", function(sm) return sm.gcdUsage end },
}
if not build.class then -- Death Knights
    rows[#rows + 1] = { "Rune pairs full s/min", function(sm) return sm.runeWaste end }
    rows[#rows + 1] = { "Runic power at cap s/min", function(sm) return sm.rpCapped end }
    rows[#rows + 1] = { "Runic power lost /min", function(sm) return sm.rpLost end }
end
local first = rotations[1].summary
for d = 1, #first.debuffs do
    rows[#rows + 1] = { first.debuffs[d].key .. " uptime %", function(sm) return sm.debuffs[d].uptime end }
end
for p = 1, #first.procs do
    local aura = first.procs[p].aura
    if first.procs[p].wasted then
        rows[#rows + 1] = { aura .. " wasted /fight", function(sm) return sm.procs[p].wasted end }
    else
        rows[#rows + 1] = { aura .. " per fight", function(sm) return sm.procs[p].gained end }
    end
end
local abilities, seen = {}, {}
for _, r in ipairs(rotations) do
    for _, c in ipairs(r.summary.casts) do
        if not seen[c.key] then seen[c.key] = true; abilities[#abilities + 1] = c.key end
    end
end
for _, key in ipairs(abilities) do
    rows[#rows + 1] = { key .. " /min", function(sm)
        for _, c in ipairs(sm.casts) do if c.key == key then return c.perMinute end end
        return 0
    end }
end

print(("%s, %d fights of %ds, %d enemies%s"):format(specKey, runs, opts.seconds, opts.enemies,
    opts.cooldowns == false and ", cooldowns off" or ""))
local header = ("%-28s"):format("")
for _, r in ipairs(rotations) do header = header .. ("%14s"):format(r.name:sub(-14)) end
print(header)
for _, row in ipairs(rows) do
    local line = ("%-28s"):format(row[1])
    for _, r in ipairs(rotations) do line = line .. ("%14.1f"):format(row[2](r.summary)) end
    print(line)
end
