local T = require("testlib")
local test, eq, falsy, newAddon = T.test, T.eq, T.falsy, T.newAddon

local function keybinds(s) return s.ns.Keybinds end

test("FormatKey abbreviates modifiers and special keys", function()
    local s = newAddon()
    local F = keybinds(s).FormatKey
    eq(F("SHIFT-3"), "S3", "shift")
    eq(F("CTRL-ALT-Q"), "CAQ", "ctrl+alt")
    eq(F("BUTTON4"), "M4", "mouse button")
    eq(F("MOUSEWHEELUP"), "MwU", "wheel up")
    eq(F("SHIFT-MOUSEWHEELDOWN"), "SMwD", "shift+wheel down")
    eq(F("NUMPADPLUS"), "N+", "numpad plus")
    eq(F("f"), "F", "uppercased")
end)

test("finds keys on the default action bars", function()
    local s = newAddon()
    s:PlaceSpell(3, 51425, "ACTIONBUTTON3", "3")
    s:PlaceSpell(27, 55268, "MULTIACTIONBAR3BUTTON3", "SHIFT-E")
    s:PlaceSpell(62, 49909, "MULTIACTIONBAR1BUTTON2", "CTRL-2")
    local K = keybinds(s)
    eq(K:Get("Obliterate"), "3", "main bar")
    eq(K:Get("Frost Strike"), "SE", "right bar")
    eq(K:Get("Icy Touch"), "C2", "bottom left bar")
    falsy(K:Get("Howling Blast"), "spell not on bars")
end)

test("unbound slots are skipped in favour of a bound copy", function()
    local s = newAddon()
    s:PlaceSpell(1, 51425) -- no binding
    s:PlaceSpell(5, 51425, "ACTIONBUTTON5", "5")
    eq(keybinds(s):Get("Obliterate"), "5", "bound slot wins")
end)

test("macros resolve through GetMacroSpell", function()
    local s = newAddon()
    s.actions[4] = { "macro", 7 }
    s.macros[7] = "Howling Blast"
    s.bindings.ACTIONBUTTON4 = "Q"
    s:FireEvent("UPDATE_MACROS")
    eq(keybinds(s):Get("Howling Blast"), "Q", "macro")
end)

test("bar addons: CLICK bindings to their buttons' action slots", function()
    local s = newAddon()
    local button = s.env.CreateFrame("CheckButton", "BT4Button3")
    button.action = 3
    s:PlaceSpell(3, 51425)
    s.bindings["CLICK BT4Button3:LeftButton"] = "SHIFT-F"
    s:FireEvent("UPDATE_BINDINGS")
    eq(keybinds(s):Get("Obliterate"), "SF", "Bartender-style button")
end)

test("bar addons: action slot from the secure attribute", function()
    local s = newAddon()
    local button = s.env.CreateFrame("CheckButton", "ElvUI_Bar1Button4")
    button:SetAttribute("action", 4)
    s:PlaceSpell(4, 55268)
    s.bindings["CLICK ElvUI_Bar1Button4:LeftButton"] = "E"
    s:FireEvent("UPDATE_BINDINGS")
    eq(keybinds(s):Get("Frost Strike"), "E", "attribute slot")
end)

test("ElvUI: override bindings through the hidden Blizzard buttons' commands", function()
    local s = newAddon()
    s.env.ElvUI = {}
    -- ElvUI hides the Blizzard bars; the keys stay on their commands.
    local blizzard = s.env.CreateFrame("CheckButton", "ActionButton3")
    blizzard.action = 3
    blizzard:Hide()
    -- Buttons as ElvUI-WotLK's LibActionButton makes them: button.action
    -- is 0 on all of them, the slot is the state's action.
    local function Elv(bar, i, slot, target)
        local b = s.env.CreateFrame("CheckButton", ("ElvUI_Bar%dButton%d"):format(bar, i))
        b.action = 0
        b:SetAttribute("type", "action")
        b._state_type, b._state_action = "action", slot
        b.keyBoundTarget = target
        return b
    end
    -- ElvUI-WotLK's commands: bar 2 MULTIACTIONBAR2BUTTON, bar 3
    -- MULTIACTIONBAR1BUTTON, bar 6 ELVUIBAR6BUTTON.
    Elv(1, 3, 3, "ACTIONBUTTON3")
    Elv(2, 1, 13, "MULTIACTIONBAR2BUTTON1")
    Elv(3, 2, 26, nil) -- no keyBoundTarget: ElvUI's default command for bar 3
    local spellButton = Elv(4, 1, nil, "MULTIACTIONBAR4BUTTON1")
    spellButton._state_type, spellButton._state_action = "spell", 49909
    local hidden = Elv(5, 1, 50, "MULTIACTIONBAR3BUTTON1")
    hidden:Hide()
    Elv(6, 6, 66, "ELVUIBAR6BUTTON6")
    local exit = Elv(1, 12, 12, "ACTIONBUTTON12")
    exit._state_type, exit._state_action = "custom", {} -- the vehicle exit button
    s:PlaceSpell(3, 51425, "ACTIONBUTTON3", "3")
    s:PlaceSpell(13, 55268, "MULTIACTIONBAR2BUTTON1", "SHIFT-1")
    s:PlaceSpell(26, 51411, "MULTIACTIONBAR1BUTTON2", "CTRL-Q")
    s:PlaceSpell(50, 45529, "MULTIACTIONBAR3BUTTON1", "F")
    s:PlaceSpell(66, 57623, "ELVUIBAR6BUTTON6", "ALT-E")
    s:PlaceSpell(12, 49184, "ACTIONBUTTON12", "=")
    s.bindings.MULTIACTIONBAR4BUTTON1 = "G"
    s:FireEvent("UPDATE_BINDINGS")
    local K = keybinds(s)
    eq(K:Get("Obliterate"), "3", "bar 1 via ACTIONBUTTON3")
    eq(K:Get("Frost Strike"), "S1", "bar 2")
    eq(K:Get("Howling Blast"), "CQ", "default command when the button doesn't say")
    eq(K:Get("Icy Touch"), "G", "a spell state")
    eq(K:Get("Horn of Winter"), "AE", "bar 6's own command")
    falsy(K:Get("Blood Tap"), "hidden bar skipped")
end)

test("DragonUI-style extra bar buttons with a spell or macro attribute", function()
    local s = newAddon()
    local spellButton = s.env.CreateFrame("CheckButton", "DragonUIExtraBarButton1")
    spellButton:SetAttribute("type", "spell")
    spellButton:SetAttribute("spell", "Howling Blast")
    local idButton = s.env.CreateFrame("CheckButton", "DragonUIExtraBarButton2")
    idButton:SetAttribute("type", "spell")
    idButton:SetAttribute("spell", 49909)
    local macroButton = s.env.CreateFrame("CheckButton", "DragonUIExtraBarButton3")
    macroButton:SetAttribute("type", "macro")
    macroButton:SetAttribute("macro", 5)
    s.macros[5] = "Plague Strike"
    s.bindings["CLICK DragonUIExtraBarButton1:LeftButton"] = "Z"
    s.bindings["CLICK DragonUIExtraBarButton2:LeftButton"] = "X"
    s.bindings["CLICK DragonUIExtraBarButton3:LeftButton"] = "C"
    s:FireEvent("UPDATE_BINDINGS")
    local K = keybinds(s)
    eq(K:Get("Howling Blast"), "Z", "spell name attribute")
    eq(K:Get("Icy Touch"), "X", "spell ID attribute")
    eq(K:Get("Plague Strike"), "C", "macro attribute")
end)

test("hidden buttons are skipped (Blizzard bars replaced by a bar addon)", function()
    local s = newAddon()
    local blizzard = s.env.CreateFrame("CheckButton", "ActionButton3")
    blizzard.action = 3
    blizzard:Hide()
    local bt4 = s.env.CreateFrame("CheckButton", "BT4Button3")
    bt4.action = 3
    s:PlaceSpell(3, 51425, "ACTIONBUTTON3", "3")
    s.bindings["CLICK BT4Button3:LeftButton"] = "SHIFT-F"
    s:FireEvent("UPDATE_BINDINGS")
    eq(keybinds(s):Get("Obliterate"), "SF", "only the visible button's key")
end)

test("unknown CLICK buttons are ignored", function()
    local s = newAddon()
    s.bindings["CLICK NoSuchButton:LeftButton"] = "Q"
    s:FireEvent("UPDATE_BINDINGS")
    eq(keybinds(s):Get("Obliterate"), nil, "nothing")
end)

test("Blizzard buttons follow bar paging", function()
    local s = newAddon()
    local button = s.env.CreateFrame("CheckButton", "ActionButton3")
    button.action = 75 -- a bonus bar page
    s:PlaceSpell(75, 55268, "ACTIONBUTTON3", "3")
    s:PlaceSpell(3, 51425)
    eq(keybinds(s):Get("Frost Strike"), "3", "the current page's spell")
    eq(keybinds(s):Get("Obliterate"), nil, "not the page-1 spell")
end)

test("ACTIONBUTTON12 is slot 12, not ACTIONBUTTON1 + 2", function()
    local s = newAddon()
    s:PlaceSpell(12, 51425, "ACTIONBUTTON12", "=")
    eq(keybinds(s):Get("Obliterate"), "=", "slot 12")
end)

test("binding changes rebuild the map", function()
    local s = newAddon()
    s:PlaceSpell(3, 51425, "ACTIONBUTTON3", "3")
    local K = keybinds(s)
    eq(K:Get("Obliterate"), "3", "before")
    s.bindings.ACTIONBUTTON3 = "R"
    eq(K:Get("Obliterate"), "3", "cached until an event")
    s:FireEvent("UPDATE_BINDINGS")
    eq(K:Get("Obliterate"), "R", "after UPDATE_BINDINGS")
end)

test("/rh keys lists what was found", function()
    local s = newAddon()
    s:PlaceSpell(3, 51425, "ACTIONBUTTON3", "3")
    s:Slash("ACECONSOLE_RH", "keys")
    T.truthy(s:ChatContains("Keybinds found for 1 spells"), "header")
    T.truthy(s:ChatContains("Obliterate: 3"), "the key")
end)

test("ElvUI: the button's own key text when the binding can't be found", function()
    local s = newAddon()
    s.env.ElvUI = {}
    local b = s.env.CreateFrame("CheckButton", "ElvUI_Bar6Button6")
    b.action = 0
    b._state_type, b._state_action = "action", 66
    b.keyBoundTarget = "SOMECUSTOMCOMMAND6" -- not bound as far as we can see
    b.HotKey = { GetText = function() return "AE" end }
    local noKey = s.env.CreateFrame("CheckButton", "ElvUI_Bar6Button7")
    noKey.action = 0
    noKey._state_type, noKey._state_action = "action", 67
    noKey.HotKey = { GetText = function() return "\226\151\143" end } -- the range dot
    s:PlaceSpell(66, 57623)
    s:PlaceSpell(67, 51425)
    s:FireEvent("UPDATE_BINDINGS")
    eq(keybinds(s):Get("Horn of Winter"), "AE", "the key shown on the button")
    eq(keybinds(s):Get("Obliterate"), nil, "a range dot isn't a key")
    -- /rh keys says what it found on each ElvUI button.
    s:Slash("ACECONSOLE_RH", "keys")
    T.truthy(s:ChatContains("ElvUI buttons with a spell:"), "section")
    T.truthy(s:ChatContains("Bar 6 button 6: Horn of Winter, bound through SOMECUSTOMCOMMAND6: AE"), "the button")
    T.truthy(s:ChatContains("Bar 6 button 7: Obliterate, bound through ELVUIBAR6BUTTON7: no key"), "no key")
end)

---------------------------------------------------------------------------
-- Click bindings (Dominos, Bartender4): not in the binding list, so the
-- buttons themselves are found and asked.
---------------------------------------------------------------------------
-- A Dominos button: a Blizzard action button it reuses (BonusActionButton7
-- is button 7 of its bar 2) or one of its own, with its slot in button.action.
local function DominosButton(s, name, slot)
    local b = s.env.CreateFrame("CheckButton", name, nil, "ActionBarButtonTemplate")
    b:SetAttribute("type", "action")
    b:SetAttribute("action", slot)
    b.action = slot
    return b
end

test("Dominos: a key bound to a button of bar 2 (CLICK BonusActionButton7)", function()
    local s = newAddon()
    DominosButton(s, "BonusActionButton7", 19)
    DominosButton(s, "DominosActionButton1", 73)
    s:PlaceSpell(19, 48158) -- Shadow Word: Death
    s:PlaceSpell(73, 48127) -- Mind Blast
    s.bindings["CLICK BonusActionButton7:LeftButton"] = "G"
    s.bindings["CLICK DominosActionButton1:LeftButton"] = "SHIFT-T"
    s:FireEvent("UPDATE_BINDINGS")
    eq(keybinds(s):Get("Shadow Word: Death"), "G", "bar 2, button 7")
    eq(keybinds(s):Get("Mind Blast"), "ST", "one of Dominos' own buttons")
end)

test("the binding list has no click bindings (as in the game)", function()
    local s = newAddon()
    s.bindings["CLICK BonusActionButton7:LeftButton"] = "G"
    s.bindings.ACTIONBUTTON3 = "3"
    eq(s.env.GetNumBindings(), 1, "only the command")
    eq((s.env.GetBinding(1)), "ACTIONBUTTON3", "the command")
    eq(s.env.GetBindingKey("CLICK BonusActionButton7:LeftButton"), "G", "asked by name, it's there")
end)

test("click bindings: only action buttons, and only with a key", function()
    local s = newAddon()
    -- A unit frame bound to a key: it targets, it doesn't cast.
    local unit = s.env.CreateFrame("Button", "SomeUnitFrame")
    unit:SetAttribute("type", "target")
    s.bindings["CLICK SomeUnitFrame:LeftButton"] = "F1"
    -- A plain frame can't be clicked at all.
    local frame = s.env.CreateFrame("Frame", "SomeFrame")
    frame.action = 19
    s.bindings["CLICK SomeFrame:LeftButton"] = "F2"
    DominosButton(s, "BonusActionButton7", 19) -- no key
    s:PlaceSpell(19, 48158)
    -- A bar that's hidden: its key doesn't count.
    DominosButton(s, "BonusActionButton1", 13):Hide()
    s:PlaceSpell(13, 48127)
    s.bindings["CLICK BonusActionButton1:LeftButton"] = "F"
    s:FireEvent("UPDATE_BINDINGS")
    eq(keybinds(s):Get("Shadow Word: Death"), nil, "no key for it")
    eq(keybinds(s):Get("Mind Blast"), nil, "hidden button")
    s:Slash("ACECONSOLE_RH", "keys")
    T.truthy(s:ChatContains("BonusActionButton1: F, Mind Blast %(hidden%)"), "/rh keys says why")
    falsy(s:ChatContains("SomeUnitFrame"), "the unit frame isn't taken for an action button")
end)

test("click bindings: a key bound later is found; the frames aren't searched on every bar change", function()
    local s = newAddon()
    DominosButton(s, "BonusActionButton7", 19)
    s:PlaceSpell(19, 48158)
    local K = keybinds(s)
    eq(K:Get("Shadow Word: Death"), nil, "not bound yet")
    s.bindings["CLICK BonusActionButton7:LeftButton"] = "G"
    s:FireEvent("UPDATE_BINDINGS")
    eq(K:Get("Shadow Word: Death"), "G", "after binding it")

    -- A search asks every frame its name: count the times this one is asked.
    local searches = 0
    local probe = s.env.CreateFrame("Frame", "SearchProbe")
    probe.GetName = function()
        searches = searches + 1
        return "SearchProbe"
    end
    s:PlaceSpell(19, 48127) -- another spell dragged onto the button
    eq(K:Get("Mind Blast"), "G", "the button's new spell")
    eq(K:Get("Shadow Word: Death"), nil, "the old one is gone")
    s:FireEvent("ACTIONBAR_PAGE_CHANGED")
    K:Get("Mind Blast")
    eq(searches, 0, "bar changes reuse the buttons found")
    s:FireEvent("UPDATE_BINDINGS")
    K:Get("Mind Blast")
    eq(searches, 1, "a binding change searches once")
end)

test("click bindings: no search for buttons during a fight, it waits for the end", function()
    local s = newAddon()
    DominosButton(s, "BonusActionButton7", 19)
    DominosButton(s, "BonusActionButton1", 13)
    s:PlaceSpell(19, 48158)
    s:PlaceSpell(13, 48127)
    s.bindings["CLICK BonusActionButton7:LeftButton"] = "G"
    s:FireEvent("UPDATE_BINDINGS")
    local K = keybinds(s)
    eq(K:Get("Shadow Word: Death"), "G", "found before the fight")
    s.inCombat = true
    s.bindings["CLICK BonusActionButton1:LeftButton"] = "F"
    s:FireEvent("UPDATE_BINDINGS")
    eq(K:Get("Shadow Word: Death"), "G", "known buttons keep their key")
    eq(K:Get("Mind Blast"), nil, "a newly bound button waits")
    s.inCombat = false
    s:FireEvent("PLAYER_REGEN_ENABLED")
    eq(K:Get("Mind Blast"), "F", "found after the fight")
end)

test("/rh keys lists the click-bound buttons", function()
    local s = newAddon()
    DominosButton(s, "BonusActionButton7", 19)
    DominosButton(s, "BonusActionButton2", 14) -- bound, nothing on it
    s:PlaceSpell(19, 48158)
    s.bindings["CLICK BonusActionButton7:LeftButton"] = "G"
    s.bindings["CLICK BonusActionButton2:LeftButton"] = "SHIFT-2"
    s:Slash("ACECONSOLE_RH", "keys")
    T.truthy(s:ChatContains("Shadow Word: Death: G"), "the key")
    T.truthy(s:ChatContains("Buttons with a click binding %(bar addons%):"), "section")
    T.truthy(s:ChatContains("BonusActionButton7: G, Shadow Word: Death"), "the button")
    T.truthy(s:ChatContains("BonusActionButton2: S2, no spell"), "an empty button")
end)

---------------------------------------------------------------------------
-- Items on the bars: the gloves (Hyperspeed Accelerators), trinkets.
---------------------------------------------------------------------------
test("an item on a bar, or in a macro that uses it (/use 10)", function()
    local s = newAddon()
    s.items[51000] = { "Gloves of Speed", "i" }
    s.items[50000] = { "Some Trinket", "i", "Some Use" }
    s.actions[5] = { "item", 51000 }
    s.bindings.ACTIONBUTTON5 = "5"
    s.actions[6] = { "macro", 9 } -- "/use 13", no spell
    s.macroItems[9] = "Some Trinket"
    s.bindings.ACTIONBUTTON6 = "SHIFT-R"
    s.actions[7] = { "macro", 10 } -- a spell and an item: the spell
    s.macros[10], s.macroItems[10] = "Obliterate", "Gloves of Speed"
    s.bindings.ACTIONBUTTON7 = "7"
    s:FireEvent("ACTIONBAR_SLOT_CHANGED", 5)
    local K = keybinds(s)
    eq(K:Get("Gloves of Speed"), "5", "the gloves on a button")
    eq(K:Get("Some Trinket"), "SR", "the item a macro uses")
    eq(K:Get("Obliterate"), "7", "a macro's spell comes first")
end)
