-- A panel beside the profession window: where you stand in the rank, the
-- one thing to make now with what it takes, and the steps after it as a
-- road down the panel: a stop each, with a round sign at the skill it
-- reaches, a gold stop where the next rank is trained, and the rank's cap at
-- its end. Under it, a line of how much the road still needs (the list is in
-- its tooltip) and the way to put it all on the shopping list. The road is the
-- one the Professions page shows: the cheapest, or Most profit where the page's
-- switch is on it, and its heading says which. Where it forks, the ways are a
-- short list at the fork, a click the pick, the same pick as the page's; under
-- the road one line, what its materials come to.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Professions, Road = ns.Style, ns.Compat, ns.Professions, ns.Road

local Panel = ns.NewModule("professionpanel", {
    title = "Profession road",
    note = "Beside the profession window: what to craft to reach the next rank.",
})

local WIDTH, PAD, ROW_H = 440, 14, 30
-- The row for training the next rank when it can be trained now, a stop on
-- the road, and the road's band behind the stops' signs.
local RANK_H, STOP_H, SIGN, BAND_W = Road.RANK_H, Road.STOP_H, Road.SIGN, 22
local TAB_H = 26
-- How many steps the road shows after the one in hand, and how many
-- materials the line under it lists when pointed at.
local MAX_STEPS, MAX_ITEMS = 6, 12
-- A fork's way, a row in the list at the fork; the line over the list and the one under it.
local WAY_H, WAY_GAP, WAYS_LINE = 40, 6, 22
-- The profession window, newer and older.
local TARGETS = {
    function() return ProfessionsFrame end,
    function() return TradeSkillFrame end,
}

local panel, anchor, dismissed
local Paint
-- What a switch between professions in their window would work out again each time, kept by
-- profession, so the panel keeps up with the window: which recipes you know, asked of the game
-- one by one, until it says you learned one; and the road, while nothing it comes from has changed.
-- `bags` moves when the game says your bags changed (the road itself is the one answer Professions.OneRoad keeps
-- for the panel and the Professions page alike). `painted` is the profession last drawn.
local knownBy, plans, bags, painted = {}, {}, 0, nil
-- The tab showing: the road with what it needs, or the recipes to learn.
local tab = "road"
local hooked = {}
local steps, unlearned = {}, {}
local showAllUnlearned = false
local DETAIL_H = 42
local SOURCE = { [1] = "Trainer", [2] = "Vendor pattern", [3] = "Drop", [4] = "Quest" }
-- The plain word for where a recipe comes from. A pattern the recipe data calls a vendor's only because nothing else
-- is known of it reads "Pattern" unless a vendor is known for it; one that comes out of a container, "Container".
local function SourceWord(recipe)
    local data = ns.RecipeSources
    local entry = data and data.recipes and data.recipes[recipe.spell]
    if recipe.how == 2 and not (entry and entry.v) then return "Pattern" end
    if recipe.how ~= 1 and entry and entry.b and not entry.v then return "Container" end
    return SOURCE[recipe.how] or "Other"
end

-- The open profession's skill line: by the line the game gives, which is the same in every
-- client language, then by its name, which is in the client's own language and matches the
-- data's English names only on an English client.
local function Line(name, id)
    if id and ns.ProfessionData[id] and ns.ProfessionData[id].recipes then return id end
    if not name then return nil end
    local line = Professions.LineByName(name)
    if line then return line end
    for id, source in pairs(ns.ProfessionData) do
        if type(source) == "table" and source.name and name:find(source.name, 1, true) then return id end
    end
end

---------------------------------------------------------------------------
-- The frame.
---------------------------------------------------------------------------
local function Build()
    panel = CreateFrame("Frame", "jsalUIProfessionPanel", UIParent)
    panel:SetWidth(WIDTH)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()
    Style.Box(panel, 6, "window", "lineStrong")
    Style.Shadow(panel)

    local bar = CreateFrame("Frame", nil, panel)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(36)
    Style.Cap(bar, 6, "titleBar")
    Style.Rule(bar, "BOTTOM", "line")
    local mark = bar:CreateTexture(nil, "ARTWORK")
    mark:SetTexture("Interface\\AddOns\\jsalUI\\Media\\Logo")
    mark:SetSize(18, 18)
    mark:SetPoint("LEFT", 12, 0)
    local divider = bar:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(Style.Color("lineStrong"))
    divider:SetSize(Compat.OnePixel(bar), 16)
    divider:SetPoint("LEFT", mark, "RIGHT", 10, 0)
    panel.title = Style.Text(bar, 13, "text", nil, true)
    panel.title:SetPoint("LEFT", divider, "RIGHT", 10, 0)
    Style.CloseButton(bar, 36, function()
        dismissed = anchor
        panel:Hide()
    end):SetPoint("TOPRIGHT")

    -- Where you stand: the rank's name, your skill, and one bar from the
    -- rank's first point to its cap with the next rank's training marked.
    panel.skill = Style.Text(panel, 12, "muted")
    panel.skill:SetPoint("TOPLEFT", PAD, -(36 + 14))
    panel.points = Style.Text(panel, 17, "text", nil, true)
    panel.points:SetPoint("TOPRIGHT", -PAD, -(36 + 9))
    panel.points:SetJustifyH("RIGHT")
    panel.track = CreateFrame("Frame", nil, panel)
    panel.track:SetSize(WIDTH - PAD * 2, 6)
    panel.track:SetPoint("TOPLEFT", PAD, -(36 + 36))
    Style.Fill(panel.track, "line")
    panel.fill = panel.track:CreateTexture(nil, "ARTWORK")
    panel.fill:SetPoint("TOPLEFT")
    panel.fill:SetPoint("BOTTOMLEFT")
    panel.fill:SetColorTexture(Style.Color("gold"))
    panel.marker = panel.track:CreateTexture(nil, "OVERLAY")
    panel.marker:SetColorTexture(Style.Color("muted"))
    panel.marker:SetSize(Compat.OnePixel(panel), 12)
    panel.from = Style.Text(panel, 11, "muted")
    panel.from:SetPoint("TOPLEFT", panel.track, "BOTTOMLEFT", 0, -5)
    panel.cap = Style.Text(panel, 11, "muted")
    panel.cap:SetPoint("TOPRIGHT", panel.track, "BOTTOMRIGHT", 0, -5)
    panel.cap:SetJustifyH("RIGHT")
    panel.markText = Style.Text(panel, 11, "muted")

    -- Two tabs, when there are recipes to learn: the panel shows one list
    -- at a time, so it stays shorter than the screen.
    panel.tabs = Style.Tabs(panel, { { "road", "Your road" }, { "recipes", "Recipes to learn" } }, function(key)
        tab = key
        xpcall(Paint, ns.Report)
    end, WIDTH - PAD * 2, true)
    panel.tabs:SetPoint("TOPLEFT", PAD, -(36 + 68))

    panel.roadHead = Style.Text(panel, 12, "gold", nil, true)
    panel.roadNote = Style.Text(panel, 12, "muted")
    panel.roadNote:SetJustifyH("RIGHT")
    panel.thenHead = Style.Text(panel, 12, "gold", nil, true)
    -- How many crafts the road takes, at the right of its heading, as on the Professions page.
    panel.thenNote = Style.Text(panel, 12, "muted")
    panel.thenNote:SetJustifyH("RIGHT")
    panel.note = Style.Text(panel, 12, "muted")
    panel.note:SetWidth(WIDTH - PAD * 2)
    panel.note:SetJustifyH("LEFT")
    -- A fork's list: the line over its ways and, while none is taken, the one under them.
    panel.waysHead = Style.Text(panel, 12, "muted")
    panel.waysHead:SetText("Choose your way:")
    panel.waysFoot = Style.Text(panel, 12, "muted")
    panel.waysFoot:SetText("The road goes on once you choose your way.")
    -- What the road's materials come to, to the cap or to the fork it waits at, in one line under it.
    panel.mats = Style.Text(panel, 12, "muted")
    panel.mats:SetWidth(WIDTH - PAD * 2)
    panel.mats:SetJustifyH("LEFT")
    panel.mats:SetWordWrap(false)
    -- The road itself: a band down the left, behind the stops' signs, with
    -- nothing down its middle, as on the other roads; how many steps aren't
    -- shown; and the rank's cap, ringed in gold, at its end.
    panel.band = CreateFrame("Frame", nil, panel)
    panel.band:SetWidth(BAND_W)
    panel.band:SetFrameLevel((panel:GetFrameLevel() or 0) + 1)
    Style.Box(panel.band, 11, "titleBar", "lineStrong")
    panel.moreSteps = Style.Text(panel, 12, "muted")
    panel.endSign = CreateFrame("Frame", nil, panel)
    panel.endSign:SetSize(SIGN, SIGN)
    panel.endSign:SetFrameLevel((panel:GetFrameLevel() or 0) + 3)
    Style.Circle(panel.endSign, "well", "gold")
    panel.endSign.level = Style.Text(panel.endSign, 12, "gold", nil, true)
    panel.endSign.level:SetPoint("CENTER")
    panel.endSign.level:SetJustifyH("CENTER")
    panel.endText = Style.Text(panel, 12, "muted")
    panel.rule = panel:CreateTexture(nil, "BORDER")
    panel.rule:SetColorTexture(Style.Color("line"))
    panel.rule:SetSize(WIDTH - PAD * 2, Compat.OnePixel(panel))
    -- How much the road still needs, in a line; pointed at, the list of it.
    panel.needLine = CreateFrame("Frame", nil, panel)
    panel.needLine:SetSize(170, 20)
    panel.needLine.text = Style.Text(panel.needLine, 12, "muted")
    panel.needLine.text:SetPoint("LEFT")
    panel.needLine:EnableMouse(true)
    panel.needLine:SetScript("OnEnter", Guard(function(self)
        if not (self.list and #self.list > 0) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.title or "")
        for i, entry in ipairs(self.list) do
            if i > MAX_ITEMS then
                GameTooltip:AddLine(("and %d more, in the shopping list"):format(#self.list - MAX_ITEMS), 0.6, 0.59, 0.53)
                break
            end
            local enough = entry.have >= entry.need
            GameTooltip:AddDoubleLine(Compat.ItemName(entry.item) or "...", ("%d / %d"):format(entry.have, entry.need),
                1, 1, 1, enough and 0.38 or 0.94, enough and 0.7 or 0.48, enough and 0.35 or 0.4)
        end
        GameTooltip:Show()
    end))
    panel.needLine:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    -- The nearest trainer, and a quiet way to show them on the map.
    panel.where = Style.Text(panel, 12, "muted")
    panel.where:SetWidth(WIDTH - PAD * 2 - 90)
    panel.where:SetJustifyH("LEFT")
    panel.where:SetWordWrap(false)
    panel.pin = CreateFrame("Button", nil, panel)
    panel.pin.text = Style.Text(panel.pin, 11, "muted")
    panel.pin.text:SetPoint("RIGHT")
    panel.pin.text:SetText("show on map")
    panel.pin:SetSize(Style.Wide(panel.pin.text, 76), 18)
    panel.pin:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    panel.pin:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("muted")) end))

    -- Recipes not learned yet: a rule, a heading with the count, and a
    -- "Show all" line under the first few.
    panel.rule2 = panel:CreateTexture(nil, "BORDER")
    panel.rule2:SetColorTexture(Style.Color("line"))
    panel.rule2:SetSize(WIDTH - PAD * 2, Compat.OnePixel(panel))
    panel.unlearnedHead = Style.Text(panel, 12, "gold", nil, true)
    panel.unlearnedHead:SetText("NOT LEARNED YET")
    panel.unlearnedCount = Style.Text(panel, 12, "muted")
    panel.unlearnedCount:SetJustifyH("RIGHT")
    panel.laterHead = Style.Text(panel, 12, "gold", nil, true)
    panel.laterHead:SetText("LATER")
    panel.laterCount = Style.Text(panel, 12, "muted")
    panel.laterCount:SetJustifyH("RIGHT")
    panel.showAll = CreateFrame("Button", nil, panel)
    panel.showAll:SetSize(WIDTH - PAD * 2, 18)
    panel.showAll.text = Style.Text(panel.showAll, 12, "muted")
    panel.showAll.text:SetPoint("LEFT")
end

-- The star beside a recipe: the game's favourite star, gold when on; a
-- plain dot where this client doesn't have that art.
local function SetStar(tex, on)
    local ok = tex.SetAtlas and pcall(tex.SetAtlas, tex, on and "auctionhouse-icon-favorite" or "auctionhouse-icon-favorite-off")
    if ok and tex.GetAtlas and tex:GetAtlas() then
        tex:SetVertexColor(1, 1, 1)
    else
        tex:SetTexture("Interface\\AddOns\\jsalUI\\Media\\Chess\\dot")
        tex:SetVertexColor(Style.Color(on and "gold" or "lineStrong"))
    end
end

local function UnlearnedRow(i)
    local r = unlearned[i]
    if r then return r end
    r = CreateFrame("Frame", nil, panel)
    r:SetSize(WIDTH - PAD * 2, ROW_H)
    r.star = CreateFrame("Button", nil, r)
    r.star:SetSize(16, 16)
    r.star:SetPoint("LEFT")
    r.star.tex = r.star:CreateTexture(nil, "ARTWORK")
    r.star.tex:SetAllPoints()
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 24, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.source = Style.Text(r, 12, "muted")
    r.source:SetPoint("RIGHT")
    r.source:SetJustifyH("RIGHT")
    r.name = Style.Text(r, 13, "text")
    r.name:SetWordWrap(false)
    r.where = Style.Text(r, 12, "muted")
    r.where:SetWordWrap(false)
    r:EnableMouse(true)
    r:SetScript("OnEnter", Guard(function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.item then GameTooltip:SetItemByID(self.item) elseif self.spell then GameTooltip:SetSpellByID(self.spell) end
        local sources = self.detailed and ns.RecipeSourceText
        if sources and self.spell then
            GameTooltip:AddLine(" ")
            sources.Tooltip(GameTooltip, self.spell, self.faction)
            if self.canPin then GameTooltip:AddLine("Click for a map pin on the vendor.", 0.6, 0.59, 0.53) end
        end
        GameTooltip:AddLine("Click the star to keep it in your favourites.", 0.6, 0.59, 0.53)
        GameTooltip:Show()
    end))
    r:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    r:SetScript("OnMouseUp", Guard(function(self)
        if self.detailed and self.canPin and self.spell then
            ns.RecipeSourceText.Pin(self.spell, self.faction)
        end
    end))
    Style.Hover(r, 6)
    unlearned[i] = r
    return r
end

-- A row on one line, or on two with where the recipe comes from under its
-- name and the skill it needs on the right.
local function LayoutRow(r, detailed)
    r:SetHeight(detailed and DETAIL_H or ROW_H)
    r.name:ClearAllPoints()
    r.source:ClearAllPoints()
    r.where:ClearAllPoints()
    if detailed then
        r.source:SetPoint("TOPRIGHT", 0, -5)
        r.name:SetPoint("TOPLEFT", 52, -5)
        r.name:SetPoint("TOPRIGHT", -34, -5)
        r.where:SetPoint("TOPLEFT", 52, -23)
        r.where:SetPoint("TOPRIGHT", 0, -23)
        r.where:Show()
    else
        r.source:SetPoint("RIGHT")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.name:SetPoint("RIGHT", r.source, "LEFT", -8, 0)
        r.where:Hide()
    end
end

-- The road's parts, each made the first time it's needed (Road.lua): a later
-- step's stop, the card for the step in hand, the row for a rank that can be
-- trained now, and the stop where a later one is.
local RecipeName, RecipeIcon = Road.RecipeName, Road.RecipeIcon
local function Step(i)
    if not steps[i] then
        steps[i] = Road.Stop(panel, WIDTH - PAD * 2)
        -- Over the road's band, which is the panel's child as they are.
        steps[i]:SetFrameLevel((panel:GetFrameLevel() or 0) + 3)
    end
    return steps[i]
end

---------------------------------------------------------------------------
-- Making the step in hand from the card's foot: a gold "Craft N", N the
-- step's crafts or as many as there are materials for, the fewer, counted
-- as the game's own Create All counts them. Only for a recipe you know that's
-- a craft; it makes the step itself and nothing it's made from. While a craft
-- is under way, or in a fight, it's greyed and says why, and a click does
-- nothing: the game has no call to stop a run, and one run mustn't start
-- over another.
---------------------------------------------------------------------------
local function CanMake(recipe)
    local ui = C_TradeSkillUI
    local info = ui and ui.GetRecipeInfo and ui.GetRecipeInfo(recipe.spell)
    if type(info) == "table" and type(info.numAvailable) == "number" then return info.numAvailable end
    local n
    for _, reagent in ipairs(recipe.reagents or {}) do
        local can = math.floor((Compat.ItemCount(reagent.item, false) or 0) / math.max(1, reagent.count))
        n = n and math.min(n, can) or can
    end
    return n or 0
end

local function Crafting()
    if ns.ProfWindow and ns.ProfWindow.Running and ns.ProfWindow.Running() then return true end
    if not UnitCastingInfo then return false end
    -- Its sixth answer says whether the cast is a craft; the game can hide it.
    local trade = Compat.Plain((select(6, UnitCastingInfo("player"))))
    return trade == true
end

local function PaintCraft(card)
    local b, step = card.craft, card.craftStep
    local n = (b and step) and math.min(step.crafts, CanMake(step.recipe)) or 0
    card.add:ClearAllPoints()
    if n < 1 then
        if b then b:Hide() end
        card.add:SetPoint("RIGHT", -13, 0)
        return
    end
    local why = (Crafting() and "Already crafting") or (Compat.InCombat() and "Not in a fight") or nil
    b.n, b.why = n, why
    local words = why == "Already crafting" and "Crafting" or ("Craft %d"):format(n)
    b:SetLabel(words)
    b:SetWidth(Style.Wide(b.label, #words * 7) + 24)
    if why then b:Disable() else b:Enable() end
    b:Show()
    card.add:SetPoint("RIGHT", b, "LEFT", -10, 0)
end

local function CraftButton(card)
    if card.craft then return card.craft end
    local b = Style.Button(card.strip, "Craft", "primary", 80)
    b:SetHeight(24)
    b:SetPoint("RIGHT", -13, 0)
    b:HookScript("OnEnter", Guard(function(self)
        PaintCraft(card)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self.why then
            GameTooltip:AddLine(self.why, Style.Color("muted"))
        else
            GameTooltip:AddLine(("Make %d with what's in your bags"):format(self.n or 0), Style.Color("text"))
            -- The game crafts from your bags only; what the bank would add,
            -- from the counts the card was painted with.
            local step = card.craftStep
            local more = step and (math.min(step.crafts, card.withBank or 0) - (self.n or 0)) or 0
            if more > 0 then GameTooltip:AddLine(("%d more with what's in your bank"):format(more), Style.Color("muted")) end
        end
        GameTooltip:Show()
    end))
    b:HookScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    b:SetScript("OnClick", ns.Safe(Panel, function(self)
        local step = card.craftStep
        if not step or Compat.InCombat() or Crafting() then return PaintCraft(card) end
        local n = math.min(step.crafts, CanMake(step.recipe))
        if n < 1 or not (C_TradeSkillUI and C_TradeSkillUI.CraftRecipe) then return PaintCraft(card) end
        C_TradeSkillUI.CraftRecipe(step.recipe.spell, n)
        self:SetLabel("Crafting")
        self:Disable()
    end))
    b:Hide()
    card.craft = b
    return b
end

local function Card()
    if not panel.card then panel.card = Road.NowCard(panel, WIDTH - PAD * 2) end
    return panel.card
end

local function RankRow()
    if not panel.rankRow then panel.rankRow = Road.RankRow(panel, WIDTH - PAD * 2) end
    return panel.rankRow
end

local function RankStop()
    if not panel.rankStop then
        panel.rankStop = Road.RankStop(panel, WIDTH - PAD * 2)
        panel.rankStop:SetFrameLevel((panel:GetFrameLevel() or 0) + 3)
    end
    return panel.rankStop
end

local function Place(region, y, x)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", panel, "TOPLEFT", x or PAD, -y)
    region:Show()
end

-- A fork's way, a row in the list at the fork: its name and about what it comes to, and under them the standing
-- it asks (Road.WayWords, as the page's pill says them), red where yours is short. The way taken is on the dim
-- gold fill with a gold edge, its name gold, as a "tab" button that's chosen; pointed at, who sells its pattern; a
-- click takes it (Professions.PickWay, the same pick as the page's).
local WAY_X = PAD + SIGN + 12
local function WayRow(i)
    panel.ways = panel.ways or {}
    if panel.ways[i] then return panel.ways[i] end
    local r = CreateFrame("Button", nil, panel)
    r:SetSize(WIDTH - PAD - WAY_X, WAY_H)
    r:SetFrameLevel((panel:GetFrameLevel() or 0) + 3)
    r.box = Style.Box(r, 6, "well", "cardLine")
    r.name = Style.Text(r, 12, "text", nil, true)
    r.name:SetPoint("TOPLEFT", 12, -6)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.price = Style.Text(r, 12, "secondary")
    r.price:SetPoint("TOPRIGHT", -12, -6)
    r.price:SetJustifyH("RIGHT")
    r.name:SetPoint("RIGHT", r.price, "LEFT", -8, 0)
    r.need = Style.Text(r, 11, "muted")
    r.need:SetPoint("TOPLEFT", 12, -23)
    r:SetScript("OnEnter", Guard(function(self)
        if not self.taken then self.name:SetTextColor(Style.Color("gold")) end
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.wayName or "", Style.Color("text"))
        Road.AddWayLines(self.lines)
        GameTooltip:Show()
    end))
    r:SetScript("OnLeave", Guard(function(self)
        self.name:SetTextColor(Style.Color(self.taken and "gold" or "text"))
        GameTooltip:Hide()
    end))
    r:SetScript("OnClick", Guard(function(self)
        if self.pick then self.pick() end
    end))
    panel.ways[i] = r
    return r
end

-- The list at a fork, `y` down the panel: "Choose your way:", a row a way, and while none is taken, "The road goes
-- on once you choose your way." Gives how tall it was.
local function PaintWays(line, fork, taken, y)
    local top = y
    Place(panel.waysHead, y + 4, WAY_X)
    y = y + WAYS_LINE
    for i, way in ipairs(fork.ways) do
        local r = WayRow(i)
        local words = Road.WayWords(way)
        r.wayName, r.tip, r.lines, r.taken = words.name, words.tip, words.lines, i == taken
        r.name:SetText(words.name)
        r.name:SetTextColor(Style.Color(r.taken and "gold" or "text"))
        r.price:SetText(words.price)
        r.need:SetText(words.need)
        r.need:SetTextColor(Style.Color(words.short and "red" or "muted"))
        r.box:Paint(r.taken and "needFill" or "well", r.taken and "gold" or "cardLine")
        r.pick = not r.taken and function() Professions.PickWay(line, fork.key, way.id) end or nil
        Place(r, y, WAY_X)
        y = y + WAY_H + WAY_GAP
    end
    for i = #fork.ways + 1, #(panel.ways or {}) do panel.ways[i]:Hide() end
    if not taken then
        Place(panel.waysFoot, y, WAY_X)
        y = y + WAYS_LINE
    else
        panel.waysFoot:Hide()
    end
    return y - top + 4
end

local function PlaceRight(region, y)
    region:ClearAllPoints()
    region:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -y)
    region:Show()
end

---------------------------------------------------------------------------
-- The recipes not learned yet, in groups: what your trainer teaches now,
-- what a vendor sells for coin (under each vendor's name once), what's
-- coming up, and the rest (drops, quests, reputations, other currencies)
-- behind one block to open. One long list of five hundred, with a world
-- drop and another side's quest at its head, was no help.
---------------------------------------------------------------------------
-- How many of a group show before the rest wait behind a line to click,
-- and how many an opened one shows at most (`many`).
local FEW = { trainer = 5, vendor = 3, vendors = 3, coming = 5, harder = 8, many = 12 }
-- What's been opened up: a group by name, a vendor by "v" and its ID. One
-- at a time, and never more than `many` of it, with the line that closes it
-- above its rows: an opened list ran off the bottom of the screen and took
-- its own "Show fewer" with it.
local opened = {}
local function Open(key)
    local was = opened[key]
    opened = { harder = (key == "harderAll") or nil }
    opened[key] = (not was) or nil
end

local function GroupHead(i)
    panel.heads = panel.heads or {}
    local h = panel.heads[i]
    if h then return h end
    h = { title = Style.Text(panel, 12, "gold", nil, true), note = Style.Text(panel, 12, "muted") }
    h.note:SetJustifyH("RIGHT")
    panel.heads[i] = h
    return h
end

-- A vendor's name over what they sell; a click pins them on the map.
local function VendorHead(i)
    panel.vendorHeads = panel.vendorHeads or {}
    local v = panel.vendorHeads[i]
    if v then return v end
    v = CreateFrame("Button", nil, panel)
    v:SetSize(WIDTH - PAD * 2, 24)
    Style.Fill(v, "well")
    v.link = Style.Text(v, 11, "gold")
    v.link:SetPoint("RIGHT", -10, 0)
    v.link:SetText("show on map")
    v.name = Style.Text(v, 12, "text", nil, true)
    v.name:SetPoint("LEFT", 10, 0)
    v.name:SetPoint("RIGHT", v.link, "LEFT", -8, 0)
    v.name:SetJustifyH("LEFT")
    v.name:SetWordWrap(false)
    v:SetScript("OnClick", Guard(function(self)
        if self.spell and ns.RecipeSourceText then ns.RecipeSourceText.Pin(self.spell, self.faction) end
    end))
    panel.vendorHeads[i] = v
    return v
end

-- "and 8 more · Show": opens a group up, or closes it again.
local function MoreLine(i)
    panel.mores = panel.mores or {}
    local m = panel.mores[i]
    if m then return m end
    m = CreateFrame("Button", nil, panel)
    m:SetSize(WIDTH - PAD * 2, 18)
    m.text = Style.Text(m, 11, "muted")
    m.text:SetPoint("LEFT", 52, 0)
    panel.mores[i] = m
    return m
end

local function HarderBlock()
    if panel.harder then return panel.harder end
    local b = CreateFrame("Button", nil, panel)
    b:SetSize(WIDTH - PAD * 2, 44)
    Style.Fill(b, "well")
    b.title = Style.Text(b, 12, "text", nil, true)
    b.title:SetPoint("TOPLEFT", 10, -7)
    b.title:SetText("Harder to get")
    b.link = Style.Text(b, 12, "gold")
    b.link:SetPoint("TOPRIGHT", -10, -7)
    b.sub = Style.Text(b, 11, "muted")
    b.sub:SetPoint("TOPLEFT", 10, -24)
    b.sub:SetWidth(WIDTH - PAD * 2 - 20)
    b.sub:SetJustifyH("LEFT")
    b.sub:SetWordWrap(false)
    b:SetScript("OnClick", Guard(function()
        Open("harder")
        xpcall(Paint, ns.Report)
    end))
    panel.harder = b
    return b
end

local function HideGroups()
    for _, h in ipairs(panel.heads or {}) do h.title:Hide(); h.note:Hide() end
    for _, v in ipairs(panel.vendorHeads or {}) do v:Hide() end
    for _, m in ipairs(panel.mores or {}) do m:Hide() end
    if panel.harder then panel.harder:Hide() end
end

-- Sorts the recipes not learned yet into their groups. Ones only the other
-- side can get are left out altogether.
local function Groups(missing, skill, sources, faction, favourites)
    local groups = { trainer = {}, vendors = {}, coming = {}, harder = {}, bought = 0, count = 0 }
    local byVendor = {}
    for _, recipe in ipairs(missing) do
        local kind, vendor = "trainer", nil
        if recipe.how ~= 1 then kind, vendor = sources.Kind(recipe.spell, faction) end
        if kind ~= "other" then groups.count = groups.count + 1 end
        if kind == "hard" then
            groups.harder[#groups.harder + 1] = recipe
        elseif kind ~= "other" and recipe.learn > skill then
            groups.coming[#groups.coming + 1] = recipe
        elseif kind == "trainer" then
            groups.trainer[#groups.trainer + 1] = recipe
        elseif kind == "vendor" then
            local group = byVendor[vendor.id]
            if not group then
                group = { vendor = vendor, list = {}, price = {} }
                byVendor[vendor.id] = group
                groups.vendors[#groups.vendors + 1] = group
            end
            group.list[#group.list + 1] = recipe
            group.price[recipe.spell] = vendor.copper
            groups.bought = groups.bought + 1
        end
    end
    local function Order(a, b)
        local fa, fb = favourites.Has(a.spell), favourites.Has(b.spell)
        if fa ~= fb then return fa end
        if a.learn ~= b.learn then return a.learn < b.learn end
        return a.spell < b.spell
    end
    table.sort(groups.trainer, Order)
    table.sort(groups.coming, function(a, b)
        if a.learn ~= b.learn then return a.learn < b.learn end
        return a.spell < b.spell
    end)
    table.sort(groups.harder, function(a, b)
        local ra, rb = a.learn <= skill, b.learn <= skill
        if ra ~= rb then return ra end
        return Order(a, b)
    end)
    for _, group in ipairs(groups.vendors) do table.sort(group.list, Order) end
    -- The vendor with the most to sell you first.
    table.sort(groups.vendors, function(a, b)
        if #a.list ~= #b.list then return #a.list > #b.list end
        return a.vendor.name < b.vendor.name
    end)
    return groups
end

local function PaintGroups(groups, y, skill, sources, faction, favourites)
    local heads, vendors, mores, listed = 0, 0, 0, 0
    local function Title(text, note)
        heads = heads + 1
        local h = GroupHead(heads)
        h.title:SetText(text)
        Place(h.title, y + 2)
        h.note:SetText(note or "")
        PlaceRight(h.note, y + 2)
        y = y + 24
    end
    -- One recipe: on one line with something at the right, or on two with
    -- where it comes from under its name.
    local function Row(recipe, right, color, where)
        listed = listed + 1
        local r = UnlearnedRow(listed)
        Place(r, y)
        LayoutRow(r, where ~= nil)
        r.item, r.spell = recipe.item, recipe.spell
        r.detailed, r.faction = true, faction
        r.icon:SetTexture(RecipeIcon(recipe))
        r.name:SetText(RecipeName(recipe))
        r.source:SetText(right or "")
        r.source:SetTextColor(Style.Color(color or "muted"))
        if where then r.where:SetText(where) end
        local vendor = where and sources.Vendors(recipe.spell, faction)[1]
        r.canPin = vendor and vendor.map and vendor.map > 0 or false
        SetStar(r.star.tex, favourites.Has(recipe.spell))
        r.star:SetScript("OnClick", Guard(function()
            favourites.Toggle(recipe.spell)
            xpcall(Paint, ns.Report)
        end))
        y = y + (where and DETAIL_H or ROW_H)
    end
    -- A line to click that opens a group or closes it; with no key, a
    -- line that only says how many more there are.
    local function More(key, text)
        mores = mores + 1
        local m = MoreLine(mores)
        m.text:SetText(key and opened[key] and "Show fewer" or text)
        m:SetScript("OnClick", Guard(key and function()
            Open(key)
            xpcall(Paint, ns.Report)
        end or nil))
        Place(m, y + 1)
        y = y + 22
    end
    -- Closed: the first few, then the line that opens the rest. Opened: the
    -- line that closes it, then up to `many`, then how many are left.
    local function List(list, key, few, right, color, rest)
        local open = opened[key] and #list > few
        if open then More(key, "") end
        local limit = open and math.min(#list, FEW.many) or few
        for i, recipe in ipairs(list) do
            if i > limit then break end
            Row(recipe, right and right(recipe), color)
        end
        if open and #list > limit then
            More(nil, ("and %d more"):format(#list - limit))
        elseif not open and #list > few then
            More(key, rest:format(#list - few))
        end
    end

    if #groups.trainer > 0 then
        Title("AT YOUR TRAINER NOW", #groups.trainer)
        List(groups.trainer, "trainer", FEW.trainer, nil, nil, "and %d more at your trainer · Show")
        y = y + 10
    end
    if #groups.vendors > 0 then
        Title("BUY FROM A VENDOR", groups.bought)
        local all = opened.vendors and #groups.vendors > FEW.vendors
        if all then More("vendors", "") end
        local limit = all and math.min(#groups.vendors, FEW.many) or FEW.vendors
        for i, group in ipairs(groups.vendors) do
            if i > limit then break end
            vendors = vendors + 1
            local v = VendorHead(vendors)
            local zone = sources.Area and sources.Area(group.vendor.area)
            v.name:SetText(group.vendor.name .. (zone and (", " .. zone) or ""))
            v.spell, v.faction = group.list[1].spell, faction
            v.link:SetShown((group.vendor.map or 0) > 0)
            Place(v, y)
            y = y + 28
            List(group.list, "v" .. group.vendor.id, FEW.vendor,
                function(recipe) return Compat.Money(group.price[recipe.spell]) end, "text",
                "and %d more from " .. group.vendor.name .. " · Show")
            y = y + 4
        end
        if all and #groups.vendors > limit then
            More(nil, ("and %d more %s"):format(#groups.vendors - limit, (#groups.vendors - limit == 1 and "vendor" or "vendors")))
        elseif not all and #groups.vendors > FEW.vendors then
            More("vendors", ("and %d more %s · Show"):format(#groups.vendors - FEW.vendors, (#groups.vendors - FEW.vendors == 1 and "vendor" or "vendors")))
        end
        y = y + 6
    end
    if #groups.coming > 0 then
        Title("COMING UP", "at skill")
        List(groups.coming, "coming", FEW.coming, function(recipe) return recipe.learn end, "muted", "and %d more later · Show")
        y = y + 10
    end
    if #groups.harder > 0 then
        local b = HarderBlock()
        b.sub:SetText(("%d from drops, quests, reputations and special currencies"):format(#groups.harder))
        b.link:SetText(opened.harder and "Hide" or "Show")
        Place(b, y)
        y = y + 50
        if opened.harder then
            local all = opened.harderAll and #groups.harder > FEW.harder
            if all then More("harderAll", "") end
            local limit = all and math.min(#groups.harder, FEW.many) or FEW.harder
            for i, recipe in ipairs(groups.harder) do
                if i > limit then break end
                Row(recipe, recipe.learn, recipe.learn <= skill and "green" or "muted",
                    sources.Line(recipe.spell, faction) or SourceWord(recipe))
            end
            if all and #groups.harder > limit then
                More(nil, ("and %d more"):format(#groups.harder - limit))
            elseif not all and #groups.harder > FEW.harder then
                More("harderAll", ("and %d more · Show more"):format(#groups.harder - FEW.harder))
            end
        end
    end
    return y, listed
end

---------------------------------------------------------------------------
-- Painting.
---------------------------------------------------------------------------
function Paint()
    local name, skill, cap, id = Compat.OpenProfession()
    local line = Line(name, id)
    if not (line and skill and cap) then return panel:Hide() end
    panel.title:SetText(Professions.Name(line))

    -- Where the road goes: the skill the next rank is learned at while
    -- you're below it, else this rank's cap.
    local rank = Professions.Rank(cap)
    -- The skill its next rank is learned at: the usual, or the profession's own.
    local rankAt = Professions.At(line, rank)
    local rankIndex = 1
    for i, r in ipairs(Professions.RANKS) do if r == rank then rankIndex = i end end
    local floor = rankIndex > 1 and Professions.RANKS[rankIndex - 1].cap or 0
    panel.skill:SetText(rank.name)
    panel.points:SetText(skill)
    local width = WIDTH - PAD * 2
    local span = math.max(1, cap - floor)
    panel.fill:SetWidth(math.max(1, width * math.max(0, math.min(1, (skill - floor) / span))))
    panel.from:SetText(floor)
    panel.cap:SetText(cap)
    -- The next rank can be trained before this one's cap: marked on the bar
    -- until you're there.
    local ahead = rankAt ~= nil and skill < rankAt
    panel.marker:SetShown(ahead)
    panel.markText:SetShown(ahead)
    panel.cap:Show()
    if ahead then
        local x = width * (rankAt - floor) / span
        panel.marker:ClearAllPoints()
        panel.marker:SetPoint("CENTER", panel.track, "LEFT", x, 0)
        panel.markText:SetText(("%d · train %s"):format(rankAt, rank.next))
        Road.PlaceMark(panel.markText, panel.track, x, width, panel.from, panel.cap, rankAt >= cap)
    end

    -- What you know, asked once for the whole list, and kept for the
    -- Professions page, which can't ask while this window is closed.
    local mind = knownBy[line]
    if not mind or mind.skill ~= skill then
        mind = { skill = skill, known = {}, saved = {} }
        for _, recipe in ipairs(Professions.Recipes(line)) do
            mind.known[recipe.spell] = Compat.KnowsRecipe(recipe.spell)
            if mind.known[recipe.spell] then mind.saved[#mind.saved + 1] = recipe.spell end
        end
        knownBy[line] = mind
        Professions.Remember(line, skill, cap, mind.saved)
    end
    local known = mind.known
    painted = name
    -- The road runs to this rank's cap, and no step runs across the skill
    -- the next rank is trained at, so that has a place of its own on it.
    local prices = ns.ItemPrices
    -- It's the one road (Professions.OneRoad), the Professions page's: the cheapest way, and past a fork the way
    -- you picked there; until you pick one it stops at the fork (`waits`).
    -- The way shown is the Professions page's switch's (Professions.Way): the cheapest, or Most profit; a gathering
    -- profession has no crafts to sell, so no choice.
    local way = not Professions.IsGathering(line) and Professions.Way(line) or nil
    local key = table.concat({ skill, cap, tostring(rankAt), #mind.saved, tostring(Professions.Priced and Professions.Priced()),
        prices and prices.seen or 0, prices and prices.scans or 0, tostring(prices and prices.useAuctionator), bags, tostring(Professions.Plan), tostring(Professions.OneRoad),
            tostring(Compat.Faction()), Professions.RoadKey(line) }, ";")
    local kept = plans[line]
    local one
    if kept and kept.key == key then
        one = kept.one
    else
        one = Professions.OneRoad(line, skill, cap, function(spell) return known[spell] end, rankAt,
            { profit = way == "profit", copies = Professions.Copies() })
        plans[line] = { key = key, one = one }
    end
    local road, totals, stuck = one.steps, one.totals, one.stuck
    local forkAt = one.waits and one.fork.from or nil
    local fork = one.fork
    -- Where the fork's list goes among the steps: before the first step of the way taken (or, while none is, after
    -- the road's last step, the fork); never before the step in hand's, which is the card.
    local listAt = fork and math.max(2, #fork.before + 1) or nil
    -- Where the road ends short of the cap: stuck, or waiting at a fork.
    local endsShort = stuck or forkAt

    -- Recipes not learned yet, with where each comes from: starred ones
    -- first, then by the skill they're learned at.
    local missing = {}
    local favourites = ns.ProfFavorites
    local wanted = ns.ProfWindow and ns.ProfWindow.On("unlearned") and favourites and not Professions.IsGathering(line)
    -- With "Where recipes come from" on: the ones your skill is high enough
    -- for come first, under their own heading, and each row names its source.
    local sources = wanted and ns.ProfWindow.On("sources") and ns.RecipeSourceText or nil
    local faction = sources and Compat.Faction() or nil
    local ready = 0
    local groups
    if wanted then
        for _, recipe in ipairs(Professions.Recipes(line)) do
            if not known[recipe.spell] then
                missing[#missing + 1] = recipe
                if sources and recipe.learn <= skill then ready = ready + 1 end
            end
        end
        -- With where each comes from known, they're sorted into groups.
        if sources and sources.Kind then groups = Groups(missing, skill, sources, faction, favourites) end
        table.sort(missing, function(a, b)
            if sources then
                local ra, rb = a.learn <= skill, b.learn <= skill
                if ra ~= rb then return ra end
            end
            local fa, fb = favourites.Has(a.spell), favourites.Has(b.spell)
            if fa ~= fb then return fa end
            if a.learn ~= b.learn then return a.learn < b.learn end
            return a.spell < b.spell
        end)
    end

    -- With recipes to learn there are two tabs; without, only the road.
    local view = (#missing > 0 and tab == "recipes") and "recipes" or "road"
    local y = 36 + 68
    panel.tabs:SetShown(#missing > 0)
    panel.tabs:Set("recipes", nil, groups and groups.count or #missing)
    panel.tabs:Pick(view)
    if #missing > 0 then y = y + TAB_H + 12 end

    local shown, listed, later, mats, ranked = 0, 0, false, 0, false
    HideGroups()
    if panel.rankRow then panel.rankRow:Hide() end
    if panel.rankStop then panel.rankStop:Hide() end
    -- The nearest trainer who teaches your rank, or the next one once
    -- you're ready for it: a step that's learned at a trainer pins them,
    -- and so does the line at the panel's foot.
    local needed = (rankAt and skill >= rankAt) and rankIndex + 1 or rankIndex
    local trainer = ns.Trainers and ns.Trainers.Nearest("skill" .. line, needed, skill)
    if view == "road" then
        local crafts = 0
        for _, step in ipairs(road) do
            if not step.bought then crafts = crafts + step.crafts end
        end
        local unit = Professions.IsGathering(line) and "vein" or "craft"

        -- Training the next rank: from the skill it opens at, or now.
        local function Rank(y)
            local r = RankRow()
            Road.PaintRank(r, line, rank, rankIndex, rankAt, skill)
            Place(r, y)
            ranked = true
            return RANK_H
        end

        -- The step in hand; with none, at a fork that waits for your pick, the page's words for it.
        local first = road[1]
        panel.roadHead:SetText(first and "DO THIS NOW"
            or (forkAt and "CHOOSE YOUR WAY" or (skill >= cap and "AT THE CAP" or "NOTHING TO MAKE YET")))
        Place(panel.roadHead, y + 2)
        panel.roadNote:SetText(first and Road.Span(first, " → ") or "")
        PlaceRight(panel.roadNote, y + 2)
        y = y + 24
        if rankAt and skill >= rankAt then y = y + Rank(y) + 4 end
        if first then
            local card = Card()
            local recipe = first.recipe
            mats = Road.PaintNow(card, line, first, skill, Road.TrainerFor(line, first))
            Place(card, y)
            y = y + card:GetHeight() + 8
            -- The step's crafts onto the shopping list, from the card's foot.
            local shop = ns.Shopping and ns.Shopping.running and not recipe.vein
            card.add:SetShown(shop and true or false)
            card.add:SetScript("OnClick", Guard(function() ns.Shopping.TopUp({ first }) end))
            if shop then ns.Shopping.Track(card.add, { first }) end
            -- Made from the card's foot: a known recipe that's a craft.
            local makes = not (first.learn or first.buy or recipe.vein) and recipe.reagents and #recipe.reagents > 0
            if makes then CraftButton(card) end
            card.craftStep = makes and first or nil
            PaintCraft(card)
        elseif panel.card then
            panel.card:Hide()
        end

        -- The steps after it, a stop each down the road, with the next
        -- rank's training where it falls among them.
        local more = #road > 1 or (rankAt ~= nil and skill < rankAt) or fork ~= nil
        local from
        local listed
        if more then
            y = y + 8
            -- The heading says which way is shown, where there's a choice: "YOUR CHEAPEST ROAD TO 75".
            local wayWords = (way == "profit" and "MOST PROFITABLE ") or (way == "cheapest" and "CHEAPEST ") or ""
            panel.thenHead:SetText(("YOUR %sROAD TO %d"):format(wayWords, cap))
            Place(panel.thenHead, y + 2)
            panel.thenHead.y = y + 2
            y = y + 26
            from = y
        else
            panel.thenHead:Hide()
        end
        local function RankAt(y)
            local r = RankStop()
            Road.PaintRankStop(r, line, rank, rankIndex, rankAt, skill)
            Place(r, y)
            ranked = true
            return STOP_H
        end
        -- A last step that reaches the cap is the road's end and the cap's sign: ringed in gold,
        -- with no second sign after it saying the same number, as on the Professions page. A road with no step
        -- (a fork's way with nothing on it) has no last step to ring.
        local last = road[#road]
        local reached = more and not endsShort and skill < cap and #road - 1 <= MAX_STEPS and last ~= nil and (last.to or 0) >= cap
        for i = 2, #road do
            if i - 1 > MAX_STEPS then break end
            local step = road[i]
            if not ranked and rankAt and step.from >= rankAt then y = y + RankAt(y) end
            if i == listAt then
                y = y + PaintWays(line, fork, one.taken, y)
                listed = true
            end
            shown = i - 1
            local s = Step(shown)
            Road.PaintStop(s, step, Road.TrainerFor(line, step), skill)
            -- Its + puts this step alone on the shopping list.
            local shop = ns.Shopping and ns.Shopping.running and not step.recipe.vein
            s.add:SetShown(shop and true or false)
            if shop then
                s.add:SetScript("OnClick", Guard(function() ns.Shopping.TopUp({ step }) end))
                ns.Shopping.Track(s.add, { step })
            end
            local capSign = reached and i == #road
            s.disc:Paint("well", capSign and "gold" or "lineStrong")
            s.level:SetTextColor(Style.Color(capSign and "gold" or "text"))
            Place(s, y)
            y = y + STOP_H
        end
        -- A road that ends before the next rank opens still says when it does.
        if not ranked and rankAt and skill < rankAt and #road - 1 <= MAX_STEPS then y = y + RankAt(y) end
        -- A road that waits at its fork ends with the list of its ways.
        if fork and not listed and forkAt and #road - 1 <= MAX_STEPS then
            y = y + PaintWays(line, fork, one.taken, y)
            listed = true
        end

        -- More steps than fit are counted; then the rank's cap, where the
        -- road reaches it, with how many crafts that is.
        local hidden = #road - 1 - MAX_STEPS
        if hidden > 0 then
            panel.moreSteps:SetText(("%d more step%s"):format(hidden, hidden == 1 and "" or "s"))
            Place(panel.moreSteps, y + 10, PAD + SIGN + 12)
            y = y + 34
        else
            panel.moreSteps:Hide()
        end
        -- Past the steps shown, a road that waits at its fork still shows its ways.
        if fork and not listed and forkAt then
            y = y + PaintWays(line, fork, one.taken, y)
            listed = true
        end
        if not listed then
            panel.waysHead:Hide()
            panel.waysFoot:Hide()
            for _, r in ipairs(panel.ways or {}) do r:Hide() end
        end
        local craftsLine = crafts > 0 and ("about %d %s%s"):format(crafts, unit, crafts == 1 and "" or "s") or ""
        if reached then
            panel.thenNote:SetText(craftsLine)
            PlaceRight(panel.thenNote, panel.thenHead.y or 0)
        else
            panel.thenNote:Hide()
        end
        if more and not endsShort and skill < cap and not reached then
            panel.endSign.level:SetText(cap)
            Place(panel.endSign, y + (STOP_H - SIGN) / 2)
            panel.endText:SetText(crafts > 0 and ("about %d %s%s from here"):format(crafts, unit, crafts == 1 and "" or "s") or "")
            panel.endText:ClearAllPoints()
            panel.endText:SetPoint("LEFT", panel.endSign, "RIGHT", 12, 0)
            panel.endText:Show()
            y = y + STOP_H
        else
            panel.endSign:Hide()
            panel.endText:Hide()
        end
        -- The road's band, behind the signs, from the first to the last.
        if from and y > from then
            local tall = y - from - 8
            panel.band:ClearAllPoints()
            panel.band:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD + (SIGN - BAND_W) / 2, -(from + 4))
            panel.band:SetHeight(tall)
            panel.band:Show()
        else
            panel.band:Hide()
        end

        -- What the road's materials come to, to the cap or the fork it waits at: "Mats to 75: about 5g 92s".
        local sale = one.sale
        if sale and #road > 0 and not Professions.IsGathering(line) then
            local missing = next(sale.missing or {}) ~= nil or (sale.unseen or 0) > 0
            local words = Road.About(sale.spent)
            panel.mats:SetText(("Mats to %d:  ~|cff%s%s|r%s"):format(stuck or one.at or cap, Style.hex.text, words:sub(2),
                missing and ", and some not priced yet" or ""))
            Place(panel.mats, y + 6)
            y = y + 26
        else
            panel.mats:Hide()
        end

        -- A road that stops short, or one that's done (one that waits at a fork says so under its ways).
        local note
        if stuck then
            note = ("Past %d, only patterns you'd have to find give skill."):format(stuck)
        elseif skill >= cap and not rankAt then
            note = "That's as far as it goes."
        end
        if note then
            panel.note:SetText(note)
            Place(panel.note, y + 4)
            y = y + panel.note:GetStringHeight() + 10
        else
            panel.note:Hide()
        end

        -- What the whole road still needs, in a line (the list is in its
        -- tooltip, the biggest shortfall first), and the way to put the
        -- road on the shopping list.
        local list, short = {}, 0
        for item, need in pairs(totals) do
            local have = Compat.ItemCount(item, true)
            list[#list + 1] = { item = item, need = need, have = have }
            if have < need then short = short + 1 end
        end
        table.sort(list, function(a, b)
            local sa, sb = a.need - a.have, b.need - b.have
            if sa ~= sb then return sa > sb end
            return a.item < b.item
        end)
        local crafting = {}
        for _, step in ipairs(road) do
            if not step.recipe.vein then crafting[#crafting + 1] = step end
        end
        local shop = ns.Shopping and ns.Shopping.running and #crafting > 1
        if #list > 0 or shop then
            y = y + 8
            Place(panel.rule, y)
            y = y + 10
            panel.needLine.list, panel.needLine.title = list, ("Everything to %d"):format(cap)
            panel.needLine.text:SetText(#list == 0 and "" or (short == 0 and "Everything's in hand"
                or ("%d material%s still to get"):format(short, short == 1 and "" or "s")))
            Place(panel.needLine, y + 4)
            if shop then
                if not panel.addRoad then
                    panel.addRoad = Style.Button(panel, "Add the road to my shopping list", "plain", 232)
                    panel.addRoad:SetHeight(26)
                    -- Once the list has the whole road it says so, quiet and unlit.
                    function panel.addRoad:SetListed(on)
                        self:SetLabel(on and "The road is on your shopping list" or "Add the road to my shopping list")
                        self:SetKind(on and "done" or "plain")
                    end
                end
                panel.addRoad:SetScript("OnClick", Guard(function()
                    ns.Shopping.TopUp(crafting)
                end))
                ns.Shopping.Track(panel.addRoad, crafting)
                PlaceRight(panel.addRoad, y + 1)
            elseif panel.addRoad then
                panel.addRoad:Hide()
            end
            y = y + 30
        else
            panel.rule:Hide()
            panel.needLine:Hide()
            if panel.addRoad then panel.addRoad:Hide() end
        end
        panel.unlearnedHead:Hide()
        panel.unlearnedCount:Hide()
        panel.showAll:Hide()
    else
        for _, region in ipairs({ panel.roadHead, panel.roadNote, panel.thenHead, panel.thenNote, panel.note, panel.rule, panel.needLine,
                                  panel.band, panel.moreSteps, panel.endSign, panel.endText, panel.waysHead, panel.waysFoot, panel.mats }) do
            region:Hide()
        end
        for _, r in ipairs(panel.ways or {}) do r:Hide() end
        for _, key in ipairs({ "addRoad", "card" }) do
            if panel[key] then panel[key]:Hide() end
        end

        if groups then
            panel.unlearnedHead:Hide()
            panel.unlearnedCount:Hide()
            panel.showAll:Hide()
            y, listed = PaintGroups(groups, y, skill, sources, faction, favourites)
        else
            Place(panel.unlearnedHead, y + 2)
            panel.unlearnedHead:SetText(ready > 0 and "READY TO LEARN" or "NOT LEARNED YET")
            panel.unlearnedCount:SetText(ready > 0 and ready or #missing)
            PlaceRight(panel.unlearnedCount, y + 2)
            y = y + 24
            -- A tab of their own gives them room: more at first, and more again
            -- with Show all.
            local few = sources and 7 or 12
            local limit = showAllUnlearned and (sources and 14 or 22) or few
            for i, recipe in ipairs(missing) do
                if i > limit then break end
                listed = i
                if ready > 0 and i == ready + 1 then
                    y = y + 6
                    Place(panel.laterHead, y + 2)
                    panel.laterCount:SetText(#missing - ready)
                    PlaceRight(panel.laterCount, y + 2)
                    later = true
                    y = y + 24
                end
                local r = UnlearnedRow(i)
                Place(r, y)
                LayoutRow(r, sources ~= nil)
                r.item, r.spell = recipe.item, recipe.spell
                r.detailed, r.faction = sources ~= nil, faction
                r.icon:SetTexture(RecipeIcon(recipe))
                r.name:SetText(RecipeName(recipe))
                if sources then
                    r.source:SetText(recipe.learn)
                    r.source:SetTextColor(Style.Color(recipe.learn <= skill and "green" or "muted"))
                    r.where:SetText(sources.Line(recipe.spell, faction) or SourceWord(recipe))
                    local vendor = sources.Vendors(recipe.spell, faction)[1]
                    r.canPin = vendor and vendor.map and vendor.map > 0 or false
                else
                    r.source:SetText(("%s · %d"):format(SourceWord(recipe), recipe.learn))
                    r.source:SetTextColor(Style.Color("muted"))
                    r.canPin = false
                end
                SetStar(r.star.tex, favourites.Has(recipe.spell))
                r.star:SetScript("OnClick", Guard(function()
                    favourites.Toggle(recipe.spell)
                    xpcall(Paint, ns.Report)
                end))
                y = y + (sources and DETAIL_H or ROW_H)
            end
            if #missing > few then
                local rest = #missing - listed
                panel.showAll.text:SetText(showAllUnlearned
                    and (rest > 0 and ("%d more · Show fewer"):format(rest) or "Show fewer")
                    or ("%d more · Show all"):format(rest))
                panel.showAll:SetScript("OnClick", Guard(function()
                    showAllUnlearned = not showAllUnlearned
                    xpcall(Paint, ns.Report)
                end))
                Place(panel.showAll, y + 2)
                y = y + 22
            else
                panel.showAll:Hide()
            end
        end
    end
    for i = shown + 1, #steps do steps[i]:Hide() end
    if panel.card then
        for i = mats + 1, #panel.card.mats do panel.card.mats[i]:Hide() end
    end
    for i = listed + 1, #unlearned do unlearned[i]:Hide() end
    panel.rule2:Hide()
    if not later then
        panel.laterHead:Hide()
        panel.laterCount:Hide()
    end

    -- That trainer, with a map pin.
    if trainer then
        y = y + 10
        local place = ns.Trainers.Zone(trainer)
        panel.where:SetText(("Nearest trainer: |cffece6d6%s|r%s"):format(trainer.name, place and (", " .. place) or ""))
        Place(panel.where, y)
        panel.pin:SetScript("OnClick", Guard(function() ns.Trainers.Pin(trainer) end))
        PlaceRight(panel.pin, y - 2)
        y = y + 20
    else
        panel.where:Hide()
        panel.pin:Hide()
    end
    panel:SetHeight(y + PAD)
end

---------------------------------------------------------------------------
-- Opening beside the profession window.
---------------------------------------------------------------------------
-- Whether the panel belongs on screen: its window is open and the panel
-- wasn't closed there.
local function Wanted()
    return Panel.running and anchor ~= nil and anchor:IsShown() and dismissed ~= anchor
end

-- The game's own window can have tabs sticking out of its right edge (one
-- per profession); the panel starts after them, measured on screen and put
-- in its own scale. A reach of more than a tab's width is something else (an
-- open menu), so it's ignored.
-- The shopping list opens beside the window the same way.
function ns.TabsReach(frame, beside)
    local reach, right = 0, frame:GetRight()
    if right then
        local scale = frame:GetEffectiveScale()
        local edges = { frame:GetChildren() }
        edges[#edges + 1] = frame.ProfessionsOverviewTab
        for _, tab in ipairs(frame.rightProfessionTabs or {}) do edges[#edges + 1] = tab end
        for _, child in ipairs(edges) do
            local edge = child ~= beside and child:IsShown() and child:GetRight()
            if edge then
                local past = edge * child:GetEffectiveScale() - right * scale
                if past > reach and past <= 100 * scale then reach = past end
            end
        end
        reach = reach / beside:GetEffectiveScale()
    end
    return reach
end

local function PlaceBeside(frame)
    local reach = ns.TabsReach(frame, panel)
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", frame, "TOPRIGHT", 6 + reach, 0)
end

-- The layer above a window's own, and never lower than jsal.ui's main
-- window's. On the profession window's layer the panel sat among other
-- addons' unit frames and bars, and they drew over it.
local LAYERS = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG" }
local function Above(strata)
    for i, layer in ipairs(LAYERS) do
        if layer == strata then return LAYERS[math.max(4, math.min(i + 1, #LAYERS))] end
    end
    return "DIALOG"
end

local function OpenBeside(frame)
    if not Panel.running or dismissed == frame or not frame:IsShown() then return end
    if not panel then Build() end
    anchor = frame
    panel:SetFrameStrata(Above(frame:GetFrameStrata()))
    panel:SetFrameLevel(10)
    PlaceBeside(frame)
    panel:Show()
    xpcall(Paint, ns.Report)
    -- The panel opens a frame after the window, when the tabs may not have
    -- settled yet, so it measures them again a moment later.
    Compat.After(0.1, function()
        if anchor == frame and frame:IsShown() then PlaceBeside(frame) end
    end)
    -- If the profession's details weren't in yet, look again every tenth of
    -- a second for up to a second.
    local tries = 0
    local function Retry()
        tries = tries + 1
        if anchor ~= frame or not Wanted() or panel:IsShown() or tries > 10 then return end
        panel:Show()
        xpcall(Paint, ns.Report)
        if not panel:IsShown() then Compat.After(0.1, Retry) end
    end
    if not panel:IsShown() then Compat.After(0.1, Retry) end
end

local function Hook()
    if Compat.GamepadUI() then return end
    for _, find in ipairs(TARGETS) do
        local frame = find()
        if frame and not hooked[frame] then
            hooked[frame] = true
            -- Drawn a frame later, outside the game's own showing of it.
            frame:HookScript("OnShow", Guard(function()
                Compat.After(0, function() OpenBeside(frame) end)
            end))
            frame:HookScript("OnHide", Guard(function()
                if dismissed == frame then dismissed = nil end
                if anchor == frame and panel then
                    panel:Hide()
                    anchor = nil
                end
            end))
            if frame:IsShown() then OpenBeside(frame) end
        end
    end
end

-- Paints the panel again, if it is up.
-- Lets go of what it keeps, so the next drawing works everything out again.
function Panel.Forget()
    knownBy, plans = {}, {}
end

function Panel.Refresh()
    if panel and panel:IsShown() then xpcall(Paint, ns.Report) end
end

-- A run of crafts is over: the Craft button shows what can be made again.
function Panel.CraftEnded()
    if panel and panel.card and panel.card:IsShown() and panel.card.craftStep then
        xpcall(PaintCraft, ns.Report, panel.card)
    end
end

function Panel:OnEnable()
    -- The Professions page's switch flipped, a way picked there or here, the number sold at auction typed: one
    -- message, and an open panel draws the road again there and then. A closed one reads the choice when it opens.
    if not self.hearing then
        self.hearing = true
        Professions.OnRoadChange(function()
            if panel and panel:IsShown() then xpcall(Paint, ns.Report) end
        end)
    end
    local events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_LOADED")
    for _, event in ipairs({ "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "SKILL_LINES_CHANGED",
                             "BAG_UPDATE_DELAYED", "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED", "NEW_RECIPE_LEARNED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    -- A burst of updates (crafting, item names arriving) repaints once. On
    -- the first open after a reload the profession's details arrive after
    -- the window shows, so an update also brings back a panel that hid
    -- for lack of them, unless it was closed, and does it on the next frame.
    -- A switch to another profession in the window is drawn on the next frame, not after the
    -- third of a second a burst waits.
    local queued = false
    local function Draw()
        local started = debugprofilestop and debugprofilestop()
        xpcall(Paint, ns.Report)
        if started and ns.Timed then ns.Timed("Profession window panel, drawn", started) end
    end
    events:SetScript("OnEvent", Guard(function(_, event)
        if event == "ADDON_LOADED" then return Hook() end
        if event == "NEW_RECIPE_LEARNED" or event == "SKILL_LINES_CHANGED" then knownBy = {} end
        if event == "BAG_UPDATE_DELAYED" then bags = bags + 1 end
        if not (panel and Wanted()) or queued then return end
        queued = true
        local switched = panel:IsShown() and Compat.OpenProfession() ~= painted
        Compat.After((panel:IsShown() and not switched) and 0.3 or 0, function()
            queued = false
            if Wanted() then
                panel:Show()
                Draw()
            end
        end)
    end))
    self.events = events
    -- The Craft button follows a craft starting and ending, and a fight.
    local casts = CreateFrame("Frame")
    for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED",
                             "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
        pcall(casts.RegisterEvent, casts, event)
    end
    casts:SetScript("OnEvent", ns.Safe(self, function(_, event, unit)
        if event:find("^UNIT_") and Compat.Plain(unit) ~= "player" then return end
        if panel and panel.card and panel.card:IsShown() and panel.card.craftStep then PaintCraft(panel.card) end
    end))
    self.casts = casts
    Hook()
end

function Panel:OnDisable()
    if self.events then self.events:UnregisterAllEvents() end
    if panel then panel:Hide() end
end
