-- Food reminder: a small glowing tile that shows while you aren't Well Fed,
-- out of a fight. Pointing at it opens a row of the food in your bags right
-- under it, centred, buff food first; point at one for the game's own
-- tooltip, click one to eat it.
--
-- Eating is an item use, which the game only allows from its own secure
-- buttons, and those can't be shown, hidden or changed in a fight. So the
-- tile and its row hide as a fight starts and come back once it ends (you
-- can't eat in a fight anyway).
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat = ns.Style, ns.Compat

local FoodTile = ns.NewModule("foodtile", {
    title = "Food reminder",
    note = "A glowing tile while you aren't Well Fed. Point at it for the food in your bags, buff food first, and click one to eat it. Drag it anywhere.",
})
ns.FoodTile = FoodTile

local SIZE, ITEM, GAP, MAX = 36, 32, 4, 10
-- The Well Fed buff wears this icon whatever food gave it; a few buff foods
-- name their buff differently.
local WELL_FED_ICON = 136000
local OTHER_BUFFS = { [18192] = true, [18194] = true, [22730] = true, [25661] = true, [18125] = true, [18141] = true }
local FOOD_CLASS, FOOD_SUBCLASS = 0, 5

---------------------------------------------------------------------------
-- What you're wearing and what you carry.
---------------------------------------------------------------------------

-- Your buffs: whether one is Well Fed, and whether you're eating right now
-- (the buff comes after ten seconds of it, so the tile waits).
function FoodTile.Buffs()
    local fed, eating = false, false
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    for i = 1, 40 do
        local name, icon, spell
        if get then
            local ok, aura = pcall(get, "player", i, "HELPFUL")
            if not ok or not aura then break end
            -- The game can hide a buff's details (it marks them so for
            -- restricted fights); a hidden one is skipped, never read.
            name, icon, spell = Compat.Plains(aura.name, aura.icon, aura.spellId)
        elseif UnitBuff then
            local n, ic, _, _, _, _, _, _, _, id = UnitBuff("player", i)
            if not n then break end
            name, icon, spell = n, ic, id
        else
            break
        end
        if icon == WELL_FED_ICON or name == "Well Fed" or (name and name == Compat.WellFedName()) or (spell and OTHER_BUFFS[spell]) then fed = true end
        if Compat.EatingBuff(name) and name ~= "Drink" and name ~= Compat.DrinkName() then eating = true end
    end
    return fed, eating
end

-- Whether an item gives Well Fed, read once from its tooltip and kept.
local buffFood = {}
local function GivesBuff(itemID)
    if buffFood[itemID] ~= nil then return buffFood[itemID] end
    local get = C_TooltipInfo and C_TooltipInfo.GetItemByID
    if not get then return false end
    local ok, data = pcall(get, itemID)
    if not ok or not data or not data.lines or #data.lines < 2 then return false end
    -- "... you will become well fed": the English words, or the game's own name for Well Fed.
    local found, wellFed = false, Compat.WellFedName():lower()
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if type(text) == "string" and (text:lower():find("well fed", 1, true) or text:lower():find(wellFed, 1, true)) then
            found = true
            break
        end
    end
    buffFood[itemID] = found
    return found
end
FoodTile.GivesBuff = GivesBuff

-- Food, not drink: a Food & Drink item whose use is eating. Drinks only
-- restore mana, so they aren't offered unless they also feed you.
-- Food above your level gives a game error when eaten, so it isn't offered; an item the game hasn't
-- loaded yet is left out until it loads (the item events below repaint the tile).
local waiting = {}
local function IsFood(itemID)
    local info = C_Item and C_Item.GetItemInfoInstant
    if not info then return false end
    local _, _, _, _, _, class, subclass = info(itemID)
    if class ~= FOOD_CLASS or subclass ~= FOOD_SUBCLASS then return false end
    if Compat.ItemMinLevel and UnitLevel then
        local need = Compat.ItemMinLevel(itemID)
        if need == nil then
            waiting[itemID] = true
            return false
        end
        if need > (UnitLevel("player") or 0) then return false end
    end
    local spell = C_Item.GetItemSpell and C_Item.GetItemSpell(itemID)
    if spell == "Drink" or (spell and spell == Compat.DrinkName()) then return GivesBuff(itemID) end
    return true
end

-- The food in your bags, once per kind: buff food first, then the most you
-- carry.
function FoodTile.Foods()
    local seen, list = {}, {}
    for bag = 0, Compat.LAST_BAG do
        for slot = 1, Compat.BagSize(bag) do
            local info = Compat.BagItem(bag, slot)
            local id = info and info.itemID
            if id and not seen[id] and IsFood(id) then
                seen[id] = true
                list[#list + 1] = { id = id, icon = info.iconFileID, count = Compat.ItemCount(id), buff = GivesBuff(id) }
            end
        end
    end
    table.sort(list, function(a, b)
        if a.buff ~= b.buff then return a.buff end
        if a.count ~= b.count then return a.count > b.count end
        return a.id < b.id
    end)
    for i = #list, MAX + 1, -1 do list[i] = nil end
    return list
end

-- Shown while you're alive and out of a fight, until Well Fed lands: it stays
-- while you eat (the buff comes after ten seconds), and stays for plain food
-- that gives none.
function FoodTile.Wanted()
    if Compat.InCombat() then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
    if Compat.OnTaxi and Compat.OnTaxi() then return false end
    -- Where the game keeps buffs from addons (some instances), stay hidden.
    local ok, fed = pcall(FoodTile.Buffs)
    if not ok then return false end
    return not fed
end

---------------------------------------------------------------------------
-- The tile and its row.
---------------------------------------------------------------------------
local holder, tile, row, glow
-- Switched off in Settings: Unlock Mode's Done still asks it to look again, and it mustn't show.
local stopped

-- One food button: the game's secure button, so a click eats it.
local function FoodButton(i)
    local b = row.items[i]
    if b then return b end
    b = CreateFrame("Button", "jsalUIFood" .. i, row, "SecureActionButtonTemplate")
    b:SetSize(ITEM, ITEM)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "item")
    Style.Fill(b, "well")
    b.edges = Style.Border(b, "lineStrong")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.count = Style.Text(b, 12, "text", "OVERLAY", true)
    b.count:SetPoint("BOTTOMRIGHT", -3, 3)
    b.count:SetJustifyH("RIGHT")
    b:SetScript("OnEnter", Guard(function(self)
        Style.SetBorder(self.edges, "gold")
        if self.food and GameTooltip.SetItemByID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.food)
            GameTooltip:AddLine("Click to eat.", 0.6, 0.59, 0.53)
            GameTooltip:Show()
        end
    end))
    b:SetScript("OnLeave", Guard(function(self)
        Style.SetBorder(self.edges, "lineStrong")
        GameTooltip:Hide()
    end))
    row.items[i] = b
    return b
end

-- Lays the food out in one row under the tile, centred on it.
local function FillRow()
    if Compat.InCombat() then return end
    local list = FoodTile.Foods()
    for i, food in ipairs(list) do
        local b = FoodButton(i)
        b.food = food.id
        b:SetAttribute("item", "item:" .. food.id)
        b.icon:SetTexture(food.icon)
        b.count:SetText(food.count > 1 and food.count or "")
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", (i - 1) * (ITEM + GAP), 0)
        b:Show()
    end
    for i = #list + 1, #row.items do
        local b = row.items[i]
        b.food = nil
        b:SetAttribute("item", nil)
        b:Hide()
    end
    row:SetSize(math.max(1, #list) * (ITEM + GAP) - GAP, ITEM)
    row.count = #list
end
FoodTile.FillRow = FillRow

local function OpenRow()
    if Compat.InCombat() then return end
    -- One row at a time: the pet feeding tile's sits beside it.
    if ns.PetFeed and ns.PetFeed.CloseRow then ns.PetFeed.CloseRow() end
    FillRow()
    if row.count == 0 then
        GameTooltip:SetOwner(tile, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Not well fed")
        GameTooltip:AddLine("No food in your bags.", 0.6, 0.59, 0.53)
        GameTooltip:Show()
        return
    end
    row.away = 0
    row:Show()
end

local function CloseRow()
    if row and row:IsShown() and not Compat.InCombat() then row:Hide() end
end
FoodTile.CloseRow = CloseRow

local function Place()
    holder:ClearAllPoints()
    local at = ns.db and ns.db.foodTileAt
    if type(at) == "table" and at[1] then
        holder:SetPoint(at[1], UIParent, at[2], at[3], at[4])
        return
    end
    -- Not placed by the player: above the quick buttons, the first of the
    -- row there; with no quick buttons, under the middle of the screen.
    local edge, x, y
    if ns.Launcher and ns.Launcher.Beside then edge, x, y = ns.Launcher.Beside(-43) end
    if edge then
        holder:SetPoint(edge, UIParent, "BOTTOMLEFT", x, y)
    else
        holder:SetPoint("CENTER", UIParent, "CENTER", 0, -170)
    end
end

local function Build()
    holder = CreateFrame("Frame", "jsalUIFoodTile", UIParent)
    holder:SetSize(SIZE, SIZE)
    holder:SetFrameStrata("MEDIUM")
    holder:SetClampedToScreen(true)
    holder:SetMovable(true)
    tile = CreateFrame("Button", nil, holder)
    tile:SetAllPoints()
    tile:RegisterForDrag("LeftButton")
    tile:SetScript("OnDragStart", Guard(function() holder:StartMoving() end))
    tile:SetScript("OnDragStop", Guard(function()
        holder:StopMovingOrSizing()
        local point, _, relative, x, y = holder:GetPoint(1)
        if ns.db then ns.db.foodTileAt = { point, relative, x, y } end
    end))
    -- Round, as the quick buttons' tiles are: the icon sits far enough in
    -- for its square corners to clear the round line.
    local box = Style.Box(tile, 5, "well", "gold")
    tile.fill, tile.edges = box.fill, { box.line }
    tile.icon = tile:CreateTexture(nil, "ARTWORK")
    tile.icon:SetTexture(WELL_FED_ICON)
    tile.icon:SetPoint("TOPLEFT", 3, -3)
    tile.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    tile.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tile:SetScript("OnEnter", Guard(function(self)
        self.fill:Paint("wellHover")
        OpenRow()
    end))
    tile:SetScript("OnLeave", Guard(function(self)
        self.fill:Paint("well")
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end))
    glow = Style.Glow(tile)

    row = CreateFrame("Frame", "jsalUIFoodRow", UIParent)
    row:SetFrameStrata("DIALOG")
    row:SetClampedToScreen(true)
    row:SetPoint("TOP", holder, "BOTTOM", 0, -6)
    row.items = {}
    row.count = 0
    row:Hide()
    -- It stays while the pointer is on the tile or the row.
    row:SetScript("OnUpdate", Guard(function(self, elapsed)
        self.away = (holder:IsMouseOver() or self:IsMouseOver()) and 0 or (self.away or 0) + elapsed
        if self.away > 0.3 then CloseRow() end
    end, "OnUpdate"))
    holder:Hide()
end

-- Shows or hides the tile for how you are now. Never in a fight: secure
-- buttons can't change then.
function FoodTile.Update()
    if stopped or not holder or Compat.InCombat() then return end
    -- Unlock Mode shows the tile whether or not it's wanted, to be placed.
    if ns.Unlock and ns.Unlock.IsOpen and ns.Unlock.IsOpen() then return end
    if FoodTile.Wanted() then
        if not holder:IsShown() then
            holder:Show()
            glow.pulse:Play()
        end
        if row:IsShown() then FillRow() end
    else
        CloseRow()
        glow.pulse:Stop()
        holder:Hide()
    end
end

function FoodTile:OnEnable()
    stopped = nil
    if not holder then Build() end
    Place()
    -- The quick buttons may not have their place yet as the game loads: look again a moment later.
    Compat.After(1, ns.Safe(FoodTile, function()
        if not Compat.InCombat() then Place() end
    end))
    -- One of the pieces Unlock Mode moves (/jsal unlock), on its grid.
    if ns.Unlock then
        ns.Unlock.Add({
            key = "FoodTile", label = "jsal.ui food reminder",
            frame = function() return holder end,
            refresh = FoodTile.Update,
            load = function() return ns.db and ns.db.foodTileAt end,
            save = function(point, relative, x, y)
                if not ns.db then return end
                ns.db.foodTileAt = point and { point, relative, x, y } or nil
                if not point then Place() end
            end,
        })
    end
    local events = self.events or CreateFrame("Frame")
    self.events = events
    for _, e in ipairs({ "UNIT_AURA", "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
                         "PLAYER_REGEN_DISABLED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
                         "PLAYER_CONTROL_GAINED", "PLAYER_CONTROL_LOST", "PLAYER_LEVEL_UP" }) do
        events:RegisterEvent(e)
    end
    for _, e in ipairs({ "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
        pcall(events.RegisterEvent, events, e)
    end
    events:SetScript("OnEvent", ns.Safe(self, function(_, event, unit)
        unit = Compat.Plain(unit)
        if event == "UNIT_AURA" and unit ~= "player" then return end
        -- An item that was left out for not being loaded: only its own arrival repaints.
        if event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
            if not waiting[unit] then return end
            waiting[unit] = nil
        end
        -- The fight's lockdown starts after this event, so hide now.
        if event == "PLAYER_REGEN_DISABLED" then
            CloseRow()
            glow.pulse:Stop()
            holder:Hide()
            return
        end
        FoodTile.Update()
        -- Brought back, the game can still call you dead (or a ghost) as it says you're alive, and
        -- nothing comes after to look again (the buff was already gone): look again a moment later.
        if event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" or event == "PLAYER_DEAD" or event == "PLAYER_CONTROL_GAINED" then
            Compat.After(1, ns.Safe(FoodTile, FoodTile.Update))
        end
    end))
    FoodTile.Update()
end

function FoodTile:OnDisable()
    stopped = true
    if ns.Unlock and ns.Unlock.Remove then ns.Unlock.Remove("FoodTile") end
    if self.events then self.events:UnregisterAllEvents() end
    ns.AfterCombat(function()
        if row then row:Hide() end
        if holder then holder:Hide() end
    end)
end
