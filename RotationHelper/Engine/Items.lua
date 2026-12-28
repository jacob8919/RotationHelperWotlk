local ADDON_NAME, ns = ...
local RH = ns.RH

-- Item abilities (Classes/Shared.lua): trinkets with a use effect in their
-- slot, gloves with an engineering tinker that helps damage (Hyperspeed
-- Accelerators), and the best potion in your bags. Updates their name, icon and
-- item ID, and whether they're available (Spec.known), when your gear or
-- bags change.
local Items = RH:NewModule("Items", "AceEvent-3.0")
ns.Items = Items

local GetInventoryItemID, GetInventoryItemTexture = GetInventoryItemID, GetInventoryItemTexture
local GetInventoryItemLink = GetInventoryItemLink
local GetItemSpell, GetItemInfo, GetItemCount, GetItemIcon = GetItemSpell, GetItemInfo, GetItemCount, GetItemIcon

function Items.IsItemAbility(ability)
    return ability.itemSlot ~= nil or ability.potionItems ~= nil
end

---------------------------------------------------------------------------
-- Which trinkets to suggest. Only offensive use effects are suggested by
-- default: a tank trinket's armor or health on-use doesn't belong in a
-- damage rotation. The effect is read from the "Use:" line of the item's
-- tooltip (enUS wording, as on Whitemane).
---------------------------------------------------------------------------
local OFFENSIVE_WORDS = {
    "attack power", "haste rating", "critical strike rating", "armor penetration rating", "hit rating",
    "expertise rating", "spell power", "strength", "agility", "damage done", "melee haste", "attack speed",
}

-- "offensive", "other", or nil when the tooltip had no "Use:" line.
function Items.Classify(useText)
    if not useText then return nil end
    local text = useText:lower()
    for _, word in ipairs(OFFENSIVE_WORDS) do
        if text:find(word, 1, true) then return "offensive" end
    end
    return "other"
end

local SCANNER_NAME = "RotationHelperScanTooltip"
local scanner

-- The "Use: ..." line of the item in an inventory slot, or nil.
function Items.UseText(slot)
    if not scanner then
        scanner = CreateFrame("GameTooltip", SCANNER_NAME, nil, "GameTooltipTemplate")
    end
    scanner:SetOwner(UIParent, "ANCHOR_NONE")
    scanner:ClearLines()
    scanner:SetInventoryItem("player", slot)
    for i = 2, scanner:NumLines() do
        local line = _G[SCANNER_NAME .. "TextLeft" .. i]
        local text = line and line:GetText()
        if text and text:find("^Use:") then return text end
    end
    return nil
end

-- Engineering tinkers with a use effect worth a place in a rotation, by the
-- enchant ID in the item's link: known whatever the tooltip says.
local TINKERS = {
    [3604] = "offensive", -- Hyperspeed Accelerators
}

-- The enchant ID of the item in an inventory slot, or nil.
function Items.EnchantID(slot)
    local link = GetInventoryItemLink and GetInventoryItemLink("player", slot)
    local enchant = link and tonumber(link:match("item:%d+:(%d+)"))
    return enchant and enchant > 0 and enchant or nil
end

-- Whether an item with this kind of use effect should be suggested.
local function Wanted(ability, kind)
    -- Gloves: only a tinker that helps damage (not Reticulated Armor Webbing).
    if ability.enchantUse then return RH.db.profile.items.gloves and kind == "offensive" end
    local mode = RH.db.profile.items.trinkets
    if mode == "all" then return true end
    if mode == "none" then return false end
    return kind == "offensive"
end

---------------------------------------------------------------------------
-- Item sets (classData.itemSets): how many pieces of each are equipped, for
-- set_bonus.NAME in a rotation. A set is a list of item IDs, or of
-- { first, last } ranges of them:
--   itemSets = { tier9_balance = { { 48158, 48187 } } }
---------------------------------------------------------------------------
Items.setPieces = {}
local LAST_EQUIPMENT_SLOT = 19

local function InSet(set, itemID)
    for _, entry in ipairs(set) do
        if type(entry) == "table" then
            if itemID >= entry[1] and itemID <= entry[2] then return true end
        elseif entry == itemID then
            return true
        end
    end
    return false
end

function Items:UpdateSets(classData)
    local pieces = self.setPieces
    wipe(pieces)
    if not classData.itemSets then return end
    for slot = 1, LAST_EQUIPMENT_SLOT do
        local itemID = GetInventoryItemID("player", slot)
        if itemID then
            for name, set in pairs(classData.itemSets) do
                if InSet(set, itemID) then pieces[name] = (pieces[name] or 0) + 1 end
            end
        end
    end
end

function Items:Update()
    local classData = RH.classData
    if not classData then return end
    self:UpdateSets(classData)
    local known = ns.Spec.known
    for key, ability in pairs(classData.abilities) do
        if ability.itemSlot then
            local itemID = GetInventoryItemID("player", ability.itemSlot)
            local usable, useText, tinker
            if ability.enchantUse then
                -- A tinker's use effect isn't the item's (GetItemSpell
                -- doesn't know it): it's known by its enchant ID, or by
                -- the "Use:" line it adds to the tooltip.
                useText = itemID and Items.UseText(ability.itemSlot) or nil
                tinker = itemID and TINKERS[Items.EnchantID(ability.itemSlot) or 0]
                usable = useText ~= nil or tinker ~= nil
            else
                usable = itemID ~= nil and GetItemSpell(itemID) ~= nil
                useText = usable and Items.UseText(ability.itemSlot) or nil
            end
            ability.itemID = usable and itemID or nil
            ability.name = usable and (GetItemInfo(itemID)) or nil
            ability.icon = usable and GetInventoryItemTexture("player", ability.itemSlot) or nil
            ability.useText = useText
            ability.useKind = tinker or Items.Classify(useText)
            known[key] = usable and Wanted(ability, ability.useKind) or false
        elseif ability.potionItems then
            local found
            for _, id in ipairs(ability.potionItems) do
                if GetItemCount(id) > 0 then
                    found = id
                    break
                end
            end
            ability.itemID = found
            ability.name = found and (GetItemInfo(found)) or nil
            ability.icon = found and GetItemIcon(found) or nil
            known[key] = found ~= nil
        end
    end
    RH:Invalidate()
end

function Items:OnEnable()
    if not RH.classSupported then return end
    self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED", "Update")
    self:RegisterEvent("BAG_UPDATE", "Update")
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "Update")
    -- Tooltips can be incomplete right after login; look again when a fight
    -- starts, and when the trinket setting changes.
    self:RegisterMessage("ROTATIONHELPER_COMBAT_CHANGED", "Update")
    self:RegisterMessage("ROTATIONHELPER_CONFIG_CHANGED", "Update")
    self:Update()
end
