-- The Crafting profit page: every recipe your characters know, one row each,
-- with what it costs to make, what it sells for, the profit and when its
-- prices were seen. A click on a column's heading sorts by it, a second
-- click the other way. Above the list: a button per profession, a switch to
-- hide what loses money, and a search box. "+" on a row adds the craft to
-- the shopping list. A third tab, Leveling (an option, on to start), is
-- this character's road to each profession's cap counting what its crafts
-- sell for, beside the cheapest road to buy for. It opens in a window of its
-- own.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window = ns.Style, ns.Compat, ns.Window

-- Rows and text a size up from the first build.
local ROW_H, LIST_TOP, FOOT_H = 32, 150, 34
-- A line of the professions' buttons.
local CHIP_ROW = 32
local DAY = 86400

-- The page's parts, filled in as it's built.
local P = { rows = {}, chips = {}, heads = {} }

-- The columns: what each sorts by and its heading (the name starts at 32,
-- after the icon).
local COLUMNS = { { key = "name", label = "RECIPE", left = true },
                  { key = "cost", label = "TO MAKE", right = 480 }, { key = "sells", label = "SELLS FOR", right = 335 },
                  { key = "profit", label = "PROFIT", right = 185 }, { key = "age", label = "SEEN", right = 50 } }
-- How wide a number column is. Gold, silver and copper with their coins run to
-- about 110: at 86, 90 apart, "+1g 80s 58c" ran into SELLS FOR.
local CELL_W = 135
-- Where a number column's text ends: measured from the list's right edge,
-- so a wider window gives the room to the names.
local function ColumnX(c) return P.width - COLUMNS[c].right end
-- Columns read lowest first when first clicked: names, costs, and the most
-- recently seen prices. The list opens with the highest profit first.
local LOW_FIRST = { name = true, cost = true, age = true }

-- How the page is set: sort, direction, profession, hiding what loses
-- money. Kept for the account, so it opens as you left it.
local function View()
    local v = type(ns.db.craftView) == "table" and ns.db.craftView or {}
    ns.db.craftView = v
    return v
end

local function Sort(v)
    local s = v.sort
    if type(s) ~= "table" or not s.key then
        s = { key = "profit", desc = true }
        v.sort = s
    end
    return s
end

---------------------------------------------------------------------------
-- Words and numbers.
---------------------------------------------------------------------------
local function Money(c)
    if not c then return "" end
    if c < 0 then return "-" .. Compat.Money(-c) end
    return Compat.Money(c)
end

local function ItemInfo(item)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name, _, quality = get(item)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(item) end
    return name, quality
end

-- A row's name.
local function Name(row)
    if row.name then return row.name end
    local name
    if row.item then name = ItemInfo(row.item) end
    -- Kept only once it's the item's own (or there's no item): the spell's name stands in
    -- while the item loads, and kept, it held the item's name and colour back for good.
    local own = name ~= nil or not row.item
    if not name then name = Compat.SpellInfo(row.spell) end
    if name and own then row.name = name end
    return name or "..."
end

-- A row's colour, its item's quality's: looked up as it's drawn, so a row keeps no more than its name.
local function Colour(row)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    return Style.Quality(row.item and select(3, get(row.item)) or nil)
end

local function ItemName(item)
    return Compat.ItemName(item) or "an item"
end

-- Where a recipe you don't know is learned, in a few words: a trainer and the
-- skill, a pattern and what the cheapest vendor wants for it (and the standing
-- a vendor asks, with whom), a drop, a quest.
local HOW = { [3] = "drop", [4] = "quest" }
local function LearnNote(recipe)
    if recipe.how == 1 then return "trainer, " .. recipe.learn end
    if recipe.how == 2 then
        local sources = ns.RecipeSourceText
        local vendor = sources and sources.Vendors and sources.Vendors(recipe.spell, Compat.Faction() or nil)[1]
        local note = vendor and vendor.copper and vendor.copper > 0 and ("pattern, " .. Money(vendor.copper)) or "pattern"
        local standing = sources and sources.Standing and sources.Standing(recipe.spell, Compat.Faction() or nil)
        return standing and (note .. " · " .. standing) or note
    end
    return HOW[recipe.how] or "other"
end

-- How often a craft with a cooldown can be made, for its row's muted note: a wait of an hour or more (a
-- few minutes' is no limit). Its profit is still one craft's; this says how few crafts there can be.
local function WaitNote(recipe)
    local wait = ns.Professions and ns.Professions.Wait and ns.Professions.Wait(recipe)
    if not wait or wait < 3600 then return nil end
    local hours = math.floor(wait / 3600 + 0.5)
    if hours == 1 then return "once an hour" end
    if hours < 36 then return ("once every %d hours"):format(hours) end
    return ("once every %d days"):format(math.floor(wait / DAY + 0.5))
end

-- What a row is sorted by in a column, or nil when it has none.
local function Value(row, key)
    if key == "name" then return (Name(row)):lower() end
    if key == "age" then return row.cost and row.sells and row.age or nil end
    return row[key]
end

-- Each row's name is looked up once a sort, not at each comparison: a few thousand rows whose
-- items are still loading would otherwise ask the game for them some forty thousand times.
local function SortRows(rows, s)
    local names = {}
    for _, row in ipairs(rows) do names[row] = (Name(row)):lower() end
    table.sort(rows, function(a, b)
        local x, y
        if s.key == "name" then x, y = names[a], names[b] else x, y = Value(a, s.key), Value(b, s.key) end
        if x == nil or y == nil then
            if x ~= nil or y ~= nil then return x ~= nil end
        elseif x ~= y then
            if s.desc then return x > y end
            return x < y
        end
        return names[a] < names[b]
    end)
end

---------------------------------------------------------------------------
-- The page's parts.
---------------------------------------------------------------------------
local function Tooltip(self)
    local row = self.data
    if not row then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if row.item then GameTooltip:SetItemByID(row.item) else GameTooltip:SetSpellByID(row.spell) end
    GameTooltip:AddLine(" ")
    if row.known == false then
        GameTooltip:AddLine("None of your characters knows this yet.", 0.89, 0.69, 0.29)
        if ns.RecipeSourceText and ns.RecipeSourceText.Tooltip then
            ns.RecipeSourceText.Tooltip(GameTooltip, row.spell, Compat.Faction() or nil)
        end
        GameTooltip:AddLine(" ")
    end
    if row.missing then
        GameTooltip:AddLine("No price seen yet for " .. ItemName(row.missing) .. ": search for it at the auction house.", 0.94, 0.48, 0.4, true)
    end
    GameTooltip:AddLine("To make one:", 0.89, 0.69, 0.29)
    for _, part in ipairs(ns.CraftProfit.Parts(row.recipe)) do
        local how = part.how == "craft" and "you make it" or part.how
        local right = part.each and (Money(math.floor(part.each * part.count + 0.5)) .. "  " .. how) or "not seen"
        GameTooltip:AddDoubleLine(part.count .. " " .. ItemName(part.item), right, 0.93, 0.9, 0.84, 0.6, 0.59, 0.53)
    end
    local who = ns.CraftProfit.KnownBy(row.spell)
    if #who > 0 then
        GameTooltip:AddLine("Known by " .. table.concat(who, ", "), 0.6, 0.59, 0.53, true)
    end
    if ns.Shopping and ns.Shopping.running then
        GameTooltip:AddLine("+ adds one to your shopping list; Shift-click, five.", 0.6, 0.59, 0.53, true)
    end
    GameTooltip:Show()
end

local function Row(i)
    local r = P.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, P.list)
    r:SetSize(P.width - 8, ROW_H)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(26, 26)
    r.icon:SetPoint("LEFT", 0, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.cells = {}
    for c = 1, 5 do
        local t = Style.Text(r, 13, "secondary")
        t:SetWordWrap(false)
        -- A number column holds its own width, so nothing runs into the next.
        if c > 1 then t:SetWidth(CELL_W) end
        r.cells[c] = t
    end
    r.cells[1]:SetPoint("LEFT", 36, 0)
    r.cells[1]:SetWidth(P.width - 36 - COLUMNS[2].right - 110)
    r.cells[1]:SetJustifyH("LEFT")
    r.heading = Style.Text(r, 11, "gold", nil, true)
    r.heading:SetPoint("LEFT", 0, -2)
    r.note = Style.Text(r, 11, "muted")
    r.note:SetPoint("RIGHT", -8, -2)
    r.rule = Style.Rule(r, "BOTTOM", "line")
    r.add = Style.Button(r, "+", "plain", 24)
    r.add:SetHeight(24)
    r.add:SetPoint("RIGHT", -14, 0)
    r.add:SetScript("OnClick", Guard(function(self)
        local data = self:GetParent().data
        if data and ns.Shopping and ns.Shopping.running then
            ns.Shopping.AddCraft(data.spell, IsShiftKeyDown() and 5 or 1)
        end
    end))
    r:SetScript("OnEnter", Guard(Tooltip))
    r:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", Guard(function(_, delta) P.Wheel(delta) end))
    Style.Hover(r, 0)
    P.rows[i] = r
    return r
end

-- Places a cell's text so it ends at its column's x.
local function Cell(r, c, text, colour)
    local t = r.cells[c]
    t:ClearAllPoints()
    t:SetPoint("RIGHT", r, "LEFT", ColumnX(c), 0)
    t:SetJustifyH("RIGHT")
    t:SetText(text or "")
    t:SetTextColor(Style.Color(colour or "secondary"))
end

-- A heading row between what has a price and what hasn't.
local function PaintHeading(r, count)
    r.data = nil
    r.icon:Hide()
    r.add:Hide()
    for _, t in ipairs(r.cells) do t:SetText("") end
    r.heading:SetText("NOT PRICED YET")
    r.note:SetText(count .. " · search these at the auction house and they count")
    r.heading:Show()
    r.note:Show()
end

local function PaintProfitCells(r, row)
    if row.cost then Cell(r, 2, Money(row.cost)) else Cell(r, 2, "–", "muted") end
    if row.sells then Cell(r, 3, Money(row.sells))
    else Cell(r, 3, row.item and "not seen" or "no item", "muted") end
    if row.profit then
        local colour = row.old and "muted" or (row.profit > 0 and "green" or (row.profit < 0 and "red" or "secondary"))
        Cell(r, 4, (row.profit > 0 and "+" or "") .. Money(row.profit), colour)
    else
        Cell(r, 4, "")
    end
    -- What has no price is named in the tooltip: a material's name here ran
    -- across the other columns.
    if row.missing then Cell(r, 5, "needs a price", "muted")
    elseif row.cost and row.sells then Cell(r, 5, Compat.DaysAgo(math.floor((row.age or 0) / DAY)), row.old and "red" or "muted")
    else Cell(r, 5, "") end
end

local function PaintRow(r, row)
    r.data = row
    r.heading:Hide()
    r.note:Hide()
    r.icon:Show()
    r.icon:SetTexture(row.item and Compat.ItemIcon(row.item) or select(2, Compat.SpellInfo(row.spell)))
    local text = ("|cff%s%s|r"):format(Colour(row), Name(row))
    if row.known == false then text = text .. ("  |cff%s· %s|r"):format(Style.hex.muted, LearnNote(row.recipe)) end
    local wait = WaitNote(row.recipe)
    if wait then text = text .. ("  |cff%s· %s|r"):format(Style.hex.muted, wait) end
    r.cells[1]:SetText(text)
    PaintProfitCells(r, row)
    r.add:SetShown(ns.Shopping ~= nil and ns.Shopping.running == true)
end

---------------------------------------------------------------------------
-- Painting.
---------------------------------------------------------------------------
-- The rows for the switch: the recipes your characters know, or every recipe
-- of their professions. Every recipe is several hundred, and working them out
-- on each open is slow enough to feel, so they're kept: while you type in
-- the search box, and otherwise until a recipe is learned, a price is seen or
-- you're at the auction house (ns.CraftProfit.Holds), or an hour has gone by,
-- as the SEEN column counts in days. Sorting and the list keep each paint.
local KEEP_FOR = 3600
local function Rows(v, keep)
    local key = v.all and "all" or "known"
    local c = P.cache
    local CP, now = ns.CraftProfit, ns.Compat.ServerTime()
    if c and c.key == key and (keep or (CP.Holds(c.stamp) and now - c.at < KEEP_FOR)) then
        return c.rows, c.names, c.count
    end
    local stamp = CP.Stamp()
    local count = ns.ItemPrices.Counting()
    local rows, names
    if v.all then rows, names = CP.AllRows() else rows, names = CP.ProfitRows() end
    P.cache = { key = key, rows = rows, names = names, count = count, stamp = stamp, at = now }
    return rows, names, count
end

-- The rows for the profession chosen and the search.
local function Pick(v, keep)
    local all, names, count = Rows(v, keep)
    local counts = {}
    for _, row in ipairs(all) do counts[row.line] = (counts[row.line] or 0) + 1 end
    if v.line and not counts[v.line] then v.line = nil end
    local find = P.search and strtrim(P.search:GetText() or ""):lower() or ""
    local shown, losing = {}, 0
    for _, row in ipairs(all) do
        local loses = row.profit ~= nil and row.profit <= 0
        if loses then losing = losing + 1 end
        if (not v.line or row.line == v.line) and not (loses and v.hide)
            and (find == "" or (Name(row)):lower():find(find, 1, true)) then
            shown[#shown + 1] = row
        end
    end
    return shown, all, names or {}, counts, losing, count
end

---------------------------------------------------------------------------
-- The professions' buttons: one row for all three tabs, the same buttons in the same order, places
-- and widths on each, so nothing moves between tabs. On the two lists a button reads its profession
-- and how many rows it has; on Leveling, this character's crafting professions read their skill and
-- the rest are switched off with their name alone. A profession of this character's with no rows
-- yet (its window never opened) is switched off on the lists. A switched-off button says why when
-- pointed at, and a click on it does nothing.
---------------------------------------------------------------------------
-- Why a button is switched off, each in one place.
local WHY_ALL = "Leveling is one profession at a time"
local WHY_OTHER = "Not one of %s's professions"
local WHY_GATHER = "%s levels as you gather, not by crafting"
local WHY_UNOPENED = "Open your %s window once and its recipes show here."

local function FirstName()
    local name = Compat.MyName and Compat.MyName()
    return type(name) == "string" and name:match("^(%S+)") or "This character"
end

local function HasRecipes(line)
    local source = line and ns.ProfessionData[line]
    return type(source) == "table" and type(source.recipes) == "table"
end

-- The buttons' professions, by name: every one your characters' recipes are in, and each of this
-- character's own that has recipes; and this character's, by line. Read from what's kept, with no
-- row worked out, so Leveling has the same buttons without the lists' rows.
local function ChipLines()
    local set, mine = ns.CraftProfit.Lines(), {}
    for _, p in ipairs(ns.Professions.Mine()) do
        set[p.line] = true
        mine[p.line] = p
    end
    local lines = {}
    for line in pairs(set) do
        if HasRecipes(line) then lines[#lines + 1] = line end
    end
    table.sort(lines, function(a, b) return (ns.Professions.Name(a) or "") < (ns.Professions.Name(b) or "") end)
    return lines, mine
end

-- The note a button that can't be picked gives when pointed at: jsal.ui's own small box under it, its words in
-- the game's tooltip body font. (The game's tooltip draws a first line as a title and puts that font back
-- itself, so no note can be the body's size there.) One box, made once and moved to whichever button asks;
-- `ChipNote(button, words)` shows it, `ChipNote(button)` hides it if it is that button's.
local NOTE_WIDE = 260
local function ChipNote(owner, words)
    local box = P.chipNote
    if not words then
        if box and box.owner == owner then box.owner = nil; box:Hide() end
        return
    end
    if not box then
        box = CreateFrame("Frame", nil, UIParent)
        box:SetFrameStrata("TOOLTIP")
        box.look = Style.Box(box, 5, "titleBar", "cardLine")
        box.text = Style.Text(box, 12, "muted", nil, nil, true)
        -- The tooltip body's size, in jsal.ui's own SemiBold face.
        if _G.GameTooltipText and box.text.SetFontObject then
            box.text:SetFontObject(_G.GameTooltipText)
            local _, size = box.text:GetFont()
            box.text:SetFont(Style.boldFont, size or 12, "")
        else
            box.text:SetFont(Style.boldFont, 12, "")
        end
        box.text:SetTextColor(Style.Color("muted"))
        box.text:SetPoint("TOPLEFT", 8, -6)
        box.text:SetWordWrap(true)
        P.chipNote = box
    end
    box.owner = owner
    box.text:SetWidth(NOTE_WIDE)
    box.text:SetText(words)
    local wide = math.min(NOTE_WIDE, math.ceil(box.text:GetStringWidth()) + 2)
    box.text:SetWidth(wide)
    box:SetSize(wide + 16, math.ceil(box.text:GetStringHeight()) + 12)
    box:ClearAllPoints()
    box:SetPoint("TOP", owner, "BOTTOM", 0, -4)
    box:Show()
end

local function Chip(i)
    local c = P.chips[i]
    if c then return c end
    c = Style.Button(P.page, "", "tab", 60)
    c:SetHeight(26)
    c:SetScript("OnClick", Guard(function(self)
        if self.why then return end
        if View().tab == "level" then
            P.level.line, P.level.offset = self.line, 0
            P.level.Paint()
        else
            View().line = self.line
            P.Paint(true)
        end
    end))
    c:HookScript("OnEnter", Guard(function(self)
        if self.why then ChipNote(self, self.why) end
    end))
    c:HookScript("OnLeave", Guard(function(self) ChipNote(self, nil) end))
    c:HookScript("OnHide", Guard(function(self) ChipNote(self, nil) end))
    P.chips[i] = c
    return c
end

-- A button's width: the widest it can read on any tab (its profession and the most rows it could
-- have, every recipe of it, or the skill), measured with those words before its own go on.
local function ChipWidth(c, widest)
    c:SetLabel(widest)
    return math.max(60, math.floor(Style.Wide(c.label, #widest * 8) + 24))
end

-- `counts`: each profession's rows on the list tab shown, and `total` all of them; nil on Leveling.
-- As many lines as they need: what's under them moves down to make room.
local function PaintChips(v, counts, total)
    local level = counts == nil
    local lines, mine = ChipLines()
    local who = FirstName()
    local most = 0
    for _, line in ipairs(lines) do most = most + #ns.ProfessionData[line].recipes end
    local tail = "  |cff" .. Style.hex.muted
    local x, row = 0, 0
    P.chipsEnd = 0
    for i = 1, math.max(#lines + 1, #P.chips) do
        local here = i <= #lines + 1
        local c = here and Chip(i) or P.chips[i]
        c:SetShown(here)
        if here then
            local line = lines[i - 1]
            local name = line and (ns.Professions.Name(line) or "?") or "All"
            local p = line and mine[line]
            local n, why
            if level then
                if not line then why = WHY_ALL
                elseif not p then why = WHY_OTHER:format(who)
                elseif ns.Professions.IsGathering(line) then why = WHY_GATHER:format(name)
                else n = p.skill end
            elseif line and not counts[line] then
                why = WHY_UNOPENED:format(name)
            else
                n = line and counts[line] or total
            end
            local widest = line and math.max(#ns.ProfessionData[line].recipes, p and p.skill or 0) or most
            local w = ChipWidth(c, name .. tail .. widest .. "|r")
            c:SetLabel(n and (name .. tail .. n .. "|r") or name)
            c.line, c.why = line, why
            c:SetEnabled(why == nil)
            -- One that can't be picked is dimmed (its words stay muted) so beside a lit one it reads as off.
            c:SetAlpha(why and 0.55 or 1)
            c:SetWidth(w)
            if x > 0 and x + w > P.width then x, row = 0, row + 1 end
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", P.page.heading, "BOTTOMLEFT", x, -58 - row * CHIP_ROW)
            c:SetSelected(why == nil and ((level and line == P.level.line) or (not level and v.line == line)))
            x = x + w + 8
            if row == 0 then P.chipsEnd = x - 8 end
        end
    end
    P.Layout(row * CHIP_ROW)
end

local function PaintHeads(v)
    local s = Sort(v)
    for i, col in ipairs(COLUMNS) do
        local h = P.heads[i]
        h.key = col.key
        h.text:ClearAllPoints()
        if col.left then
            h.text:SetPoint("LEFT", h, "LEFT", 0, 0)
            h.text:SetJustifyH("LEFT")
        else
            h.text:SetPoint("RIGHT", h, "RIGHT", -10, 0)
            h.text:SetJustifyH("RIGHT")
        end
        h:ClearAllPoints()
        if col.left then
            h:SetPoint("TOPLEFT", P.page.heading, "BOTTOMLEFT", 0, -(LIST_TOP + P.extra - 26))
            h:SetWidth(300)
        else
            h:SetPoint("TOPLEFT", P.page.heading, "BOTTOMLEFT", ColumnX(i) - CELL_W + 10, -(LIST_TOP + P.extra - 26))
            h:SetWidth(CELL_W)
        end
        local on = s.key == col.key
        h.text:SetText(col.label)
        h.text:SetTextColor(Style.Color(on and "gold" or "muted"))
        -- A small arrow beside the chosen heading: down for high first.
        h.arrow:SetShown(on)
        if on then
            h.arrow:ClearAllPoints()
            if col.left then h.arrow:SetPoint("LEFT", h.text, "RIGHT", 6, 0) else h.arrow:SetPoint("RIGHT", h, "RIGHT", 0, 0) end
            local turn = math.rad(45) * (s.desc and 1 or -1)
            h.arrow.a:SetRotation(-turn)
            h.arrow.b:SetRotation(turn)
        end
    end
end

-- Where the prices come from, for the page's small print.
local function PricesFrom(count)
    if count.auctionator then return "Prices from " .. ns.ItemPrices.From(count) .. "." end
    if ns.ItemPrices.HasAuctionator() then
        return "Prices from your own auction house searches: Auctionator has none until it scans at an auction house."
    end
    return "Prices from your own auction house searches. With Auctionator installed, its prices are used."
end

local function PaintFoot(v, all, names, losing, count)
    local nameList = #names > 0 and (#names == 1 and names[1] or (table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names])) or nil
    local who = nameList and ("Known by " .. nameList .. ". Each character's recipes count once it logs in with this on.")
        or "Open each of your professions once and its recipes show here."
    -- Read on a hover over the link at the page's foot.
    P.about.note = who .. "\n" .. PricesFrom(count)
    local cut = math.floor(ns.ItemPrices.CUT * 100 + 0.5)
    local making = 0
    for _, row in ipairs(all) do if row.profit and row.profit > 0 then making = making + 1 end end
    P.title:SetText(making == 1 and "1 recipe makes a profit" or (making .. " recipes make a profit"))
    P.sub:SetText((v.all and "Of the %d recipes in your professions, known or not, after the auction house takes %d%%."
        or "Of the %d your characters know, after the auction house takes %d%%."):format(#all, cut))
    P.tabs:Pick(v.all and "all" or "known")
    P.hide.label:SetText(("Hide what loses money (%d)"):format(losing))
    P.hide.switch:SetOn(v.hide and true or false)
end

---------------------------------------------------------------------------
-- The Leveling tab (the option "Leveling tab", on to start): for this
-- character only, the road to the cap of the crafting profession picked that
-- counts what its crafts sell for, against the cheapest road to buy for, as two
-- cards, both with every recipe you can get (Professions.LevelRoads); then the counting road a step a row,
-- each step that differs from the cheapest saying what it takes the place of.
-- Nothing of it is made until it's first shown, and with the option off
-- nothing of it is made at all. Both roads are priced whatever "Price the
-- road" says, and neither moves the Professions page's road.
---------------------------------------------------------------------------
local L = { kept = {}, rows = {}, chips = P.chips, room = 0, top = 0 }
P.level = L

local function LevelOn()
    return ns.OptionOn ~= nil and ns.OptionOn("craftprofit", "level") == true
end

-- Works the rows out ahead, for the list the page will open on, so that open only draws
-- them. Nothing is drawn, and nothing is worked out while the kept rows still hold, nor for a
-- page that opens on Leveling, which draws no list. With the window shut, the list it last drew
-- is let go, or it would hold a second set of rows beside the new ones until the next open.
function P.Warm()
    local v = View()
    if v.tab == "level" and LevelOn() then return end
    if not (ns.Window.IsOpen and ns.Window.IsOpen("craftprofit")) then P.entries = nil end
    Rows(v, false)
end

-- Down from the page's heading: the cards, the lines under them, the column headings, the rows.
local CARDS_Y, CARD_H, CARD_GAP, STRIP_H = 132, 118, 16, 29
local NOTE_Y, NOTE_H, HEADS_Y, STEP_H = 262, 22, 265, 44
-- A step's own line goes down its first STEP_H, centred there; one that needs its pattern first is NEED_H
-- taller, the line saying so at its foot. Two lines in the first STEP_H (the name and what it's instead
-- of, BACK's number and how it sells) sit LINE_OFF above and below its middle.
local STEP_MID, NEED_H, LINE_OFF = -STEP_H / 2, 22, 9
-- Every word in a step's row is the size of ordinary words, the Professions page's road's steps' size:
-- the lines under the name, how BACK sells, "show on map" and the pill too.
local BODY = 13
-- Where each column starts (the skill, the picture, the craft) or ends (the three numbers).
local AT_ICON, AT_CRAFT, END_MATS, END_BACK, END_AFTER = 92, 128, 610, 752, 884
local NUMBER_W = 130
-- The box's most: more copies of one item than any step of a road makes, so "all of them".
local MOST_COPIES = 99

-- Money to the silver, as the tab's rows and cards say it (copper only under a silver), with a
-- "+" before a gain where `signed` asks for one.
local function Silver(c, signed)
    c = math.floor(c + 0.5)
    local sign = c < 0 and "-" or ((signed and c > 0) and "+" or "")
    c = math.abs(c)
    if c >= 100 then c = math.floor(c / 100 + 0.5) * 100 end
    return sign .. Compat.Money(c)
end

-- Money in a line of words: whole gold from 10g, gold and silver from 1g, else all of it.
local function Rough(c)
    c = math.abs(math.floor(c + 0.5))
    if c >= 100000 then return Compat.Money(math.floor(c / 10000 + 0.5) * 10000) end
    if c >= 10000 then return Compat.Money(math.floor(c / 100 + 0.5) * 100) end
    return Compat.Money(c)
end

-- What's typed in the box, as how many of each item sell at auction: a whole number from 0 to 99,
-- else `last` (an empty box, letters, 100).
function P.Copies(text, last)
    local digits = tostring(text or ""):match("^%s*(%d+)%s*$")
    local n = digits and tonumber(digits)
    if n and n <= MOST_COPIES then return n end
    return last
end

-- The account's number, kept with the page's other choices; ten (the engine's own) to start.
local function Copies()
    local n = tonumber(View().copies)
    if n and n >= 0 and n <= MOST_COPIES and n == math.floor(n) then return n end
    return ns.Professions.AUCTION_COPIES
end

-- This character's crafting professions, from the game's own list: no gathering, no alts.
local function Crafting()
    local out = {}
    for _, p in ipairs(ns.Professions.Mine()) do
        if not ns.Professions.IsGathering(p.line) then out[#out + 1] = p end
    end
    return out
end

-- The line under the tab's title: where the road leaves you once what it makes is sold, and,
-- where some of it sells at auction, that the house's cut is already counted.
local function Outcome(net, auction, cut)
    local sold = auction and "after selling what you make" or "after selling what you make to a vendor"
    local n = math.floor(net + 0.5)
    local words
    if n < 0 then words = ("You'd end up about %s ahead %s."):format(Rough(-n), sold)
    elseif n > 0 then words = ("It would cost you about %s, even %s."):format(Rough(n), sold)
    else words = ("You'd come out about even %s."):format(sold) end
    if auction then words = words .. (" The auction house's %d%% cut is already taken off."):format(cut) end
    return words
end

-- A recipe's name and its quality's colour.
local function RecipeLabel(recipe)
    if recipe.item then
        local name, quality = ItemInfo(recipe.item)
        if name then return name, Style.Quality(quality) end
    end
    return ns.Road.RecipeName(recipe), Style.Quality(nil)
end

-- Both roads for a profession, worked out once and kept while nothing they're worked out from has
-- changed: the skill and cap, the recipes known, the prices, the number in the box, and what's in
-- your bags (the road counts what you hold; CraftProfit.bags moves when the game says they changed).
function L.Roads(p)
    local Prof, prices = ns.Professions, ns.ItemPrices
    local skill, cap, line = p.skill, p.cap, p.line
    local rank = Prof.Rank(cap)
    local rankAt = Prof.At(line, rank)
    -- What you know, as last seen in its window; else (and for a skill a beta pretends) the
    -- trainer's recipes up to your skill, as on the Professions page.
    local seen = not p.pretend and Prof.Remembered(line)
    local set = seen and seen.known
    if not set then
        set = {}
        for _, recipe in ipairs(Prof.Recipes(line) or {}) do
            if recipe.how == 1 and recipe.learn <= skill then set[recipe.spell] = true end
        end
    end
    local count = 0
    for _ in pairs(set) do count = count + 1 end
    local copies = Copies()
    local key = table.concat({ skill, cap, tostring(rankAt), seen and "seen" or "trainer", count, prices.seen or 0, prices.scans or 0,
        tostring(prices.useAuctionator), copies, ns.CraftProfit.changes or 0, ns.CraftProfit.bags or 0, tostring(Compat.Faction()),
        tostring(Prof.Plan), tostring(Prof.OneRoad), Prof.PickKey(line) }, ";")
    local kept = L.kept[line]
    if kept and kept.key == key then return kept end
    local function known(spell) return set[spell] end
    -- The cheapest road, its sales only added up: the one road, the Professions page's, to a fork and the way
    -- picked there (`forkAt` while it waits at the fork); and the one counting sales, never dearer in the end:
    -- both with every recipe you can get.
    local cheap, road = Prof.LevelRoads(line, skill, cap, known, rankAt, copies)
    local marks, same = Prof.InPlaceOf(road[1], cheap[1])
    local one = cheap.one
    kept = { key = key, cheap = cheap[1], cheapSale = cheap[5], road = road[1], sale = road[5], stuck = road[3], marks = marks,
             same = same, seen = seen and true or false, rankAt = rankAt, forkAt = one and one.waits and one.fork.from or nil }
    L.kept[line] = kept
    L.worked = (L.worked or 0) + 1
    return kept
end

-- What a road comes to: its materials, what comes back, how many crafts, whether any of it is
-- at an auction price, and whether any craft of it has one at all.
local function Sums(steps, sale)
    local crafts, auction, seen = 0, false, false
    for _, step in ipairs(steps) do
        crafts = crafts + step.crafts
        if step.auction then auction = true end
        if step.net then seen = true end
    end
    return { spent = sale and sale.spent or 0, back = sale and sale.back or 0, crafts = crafts, auction = auction, seen = seen,
             patterns = sale and sale.patterns or 0, unseen = sale and sale.unseen or 0, missing = sale and sale.missing or {},
             priced = sale and sale.seen or false }
end

local function Card(view, x, w, heading, note, gold)
    local c = CreateFrame("Frame", nil, view)
    c:SetSize(w, CARD_H)
    c:SetPoint("TOPLEFT", view, "TOPLEFT", x, -CARDS_Y)
    Style.Box(c, 6, "well", "cardLine")
    if gold then c.edge = Style.Edge(c, 6) end
    c.heading = Style.Text(c, 11, "muted", nil, true)
    c.heading:SetPoint("TOPLEFT", 16, -13)
    c.heading:SetText(heading)
    c.note = Style.Text(c, 11, "muted")
    c.note:SetPoint("TOPRIGHT", -16, -13)
    c.note:SetJustifyH("RIGHT")
    c.note:SetText(note)
    c.big = Style.Text(c, 22, gold and "gold" or "text", nil, true)
    c.big:SetPoint("TOPLEFT", 12, -33)
    c.label = Style.Text(c, 13, "muted")
    c.label:SetPoint("BOTTOMLEFT", c.big, "BOTTOMRIGHT", 12, 2)
    c.line = Style.Text(c, 12, "secondary")
    c.line:SetPoint("TOPLEFT", 16, -64)
    c.line:SetWidth(w - 32)
    c.line:SetWordWrap(false)
    c.strip = CreateFrame("Frame", nil, c)
    c.strip:SetPoint("BOTTOMLEFT", 1, 1)
    c.strip:SetPoint("BOTTOMRIGHT", -1, 1)
    c.strip:SetHeight(STRIP_H)
    Style.Cap(c.strip, 5, "titleBar", "BOTTOM")
    Style.Rule(c.strip, "TOP", "cardLine")
    c.foot = Style.Text(c.strip, 12, "muted")
    c.foot:SetPoint("LEFT", 16, 0)
    c.side = Style.Text(c.strip, 12, "muted")
    c.side:SetPoint("RIGHT", -14, 0)
    c.side:SetJustifyH("RIGHT")
    return c
end

-- A card's numbers: what's left after selling, large, and what it comes from.
local function PaintCard(c, sums)
    local net = sums.spent - sums.back
    c.big:SetText(Silver(net < 0 and -net or net))
    c.label:SetText(net < 0 and "up after selling" or "after selling")
    local line = Rough(sums.spent) .. (sums.patterns > 0 and " of mats and patterns" or " of mats")
    if sums.back > 0 then
        line = line .. ", about " .. Rough(sums.back) .. (sums.auction and " back if they sell" or " back from a vendor")
    end
    c.line:SetText(line)
    -- A material or a pattern with no price seen isn't in the numbers (never a guess): the foot says so, the
    -- material by name where there's one, "plus 30 Copper Bar not priced".
    local items = {}
    for item, count in pairs(sums.missing) do items[#items + 1] = { item = item, count = count } end
    table.sort(items, function(a, b) if a.count ~= b.count then return a.count > b.count end return a.item < b.item end)
    local foot = ("about %d craft%s"):format(sums.crafts, sums.crafts == 1 and "" or "s")
    if #items > 0 then
        local first = items[1]
        foot = foot .. (" · plus %d %s%s not priced"):format(math.ceil(first.count), Compat.ItemName(first.item) or "...",
            #items > 1 and (" and %d more"):format(#items - 1) or "")
    end
    if sums.unseen > 0 then foot = foot .. " · plus patterns not priced yet" end
    c.foot:SetText(foot)
end

-- What a step takes the place of on the cheapest road, each recipe once: their names, and the colours
-- of their qualities.
local function Replaced(list)
    local names, colours, seen = {}, {}, {}
    for _, entry in ipairs(list) do
        local key = entry.recipe.spell or entry.recipe
        if not seen[key] then
            seen[key] = true
            names[#names + 1], colours[#colours + 1] = RecipeLabel(entry.recipe)
        end
    end
    return names, colours
end

-- The line under a step's name, where it differs from the cheapest road: "Instead of" and what it takes
-- the place of, by name alone, each in its quality's colour ("Instead of Brightcloth Cloak and Runecloth
-- Cuffs"); the counts and skills are in the row's tooltip (InPlaceFacts), and the SKILL column already
-- says where the step is. Only the first, and how many more, where all of them don't fit; the first cut
-- short where even that doesn't (a long name, as German's are), so how many more still shows.
local function InPlace(list, room, text)
    if #list == 0 then return "" end
    local names, colours = Replaced(list)
    local function Say(first, rest)
        local words = ("Instead of |cff%s%s|r"):format(colours[1], first) .. rest
        text:SetText(words)
        return words, Style.Wide(text, #words * 7) <= room
    end
    local rest = ""
    for i = 2, #names do rest = rest .. (i == #names and " and " or ", ") .. ("|cff%s%s|r"):format(colours[i], names[i]) end
    local words, fits = Say(names[1], rest)
    if fits then return words end
    rest = #names > 1 and (" and %d more"):format(#names - 1) or ""
    words, fits = Say(names[1], rest)
    local name = names[1]
    while not fits and #name > 1 do
        -- A letter off its end, whole: a letter outside English is more than one byte.
        name = name:gsub("[%z\1-\127\192-\255][\128-\191]*$", "")
        words, fits = Say(name:gsub("%s+$", "") .. "...", rest)
    end
    return words
end

-- The same in the row's tooltip, each a line with its count, or its skills where it's part of a step:
-- "Instead of | Brightcloth Cloak ×12", "and | Runecloth Shoulders, 275 to 291".
local function InPlaceFacts(list, facts)
    for i, entry in ipairs(list) do
        local name, colour = RecipeLabel(entry.recipe)
        local tail = entry.whole and (" ×%d"):format(entry.crafts or 0) or (", " .. ns.Road.Span(entry, " to "))
        facts[#facts + 1] = { i == 1 and "Instead of" or "and", ("|cff%s%s|r"):format(colour, name) .. tail }
    end
end

-- A step's tooltip: the game's for what it makes, then its facts a line each, as the
-- Professions page's road has them, with what it takes the place of (`list`) and what its crafts'
-- materials cost and bring back.
local function StepFacts(r, step, line, list)
    local Road = ns.Road
    local recipe = step.recipe
    r.item, r.spell = recipe.item, recipe.spell
    r.needs, r.crafts = recipe.reagents, step.crafts
    local facts = Road.Facts(step, Road.TrainerFor(line, step))
    InPlaceFacts(list, facts)
    -- A tool bought from a vendor is no craft: its price is in its facts already, and it gives no point.
    if step.bought then
        r.facts = facts
        return
    end
    local cost, sells = ns.CraftProfit.CraftPrice(recipe)
    if cost then
        facts[#facts + 1] = { "To make", Compat.Money(cost) }
        facts[#facts + 1] = { "Sells for", sells and Compat.Money(sells) or "no price yet" }
    end
    if step.spent then facts[#facts + 1] = { ("Mats for %d"):format(step.crafts), Compat.Money(step.spent) } end
    if (step.back or 0) > 0 then
        facts[#facts + 1] = { step.auction and "Back if they sell" or "Back from a vendor", Compat.Money(step.back) }
    end
    local sure = Road.Sure(recipe, step.from)
    local gives = sure and sure:match("^a point (.+)$")
    if gives then
        facts[#facts + 1] = { "Gives a point", gives }
    elseif sure then
        facts[#facts + 1] = { sure, tone = "muted" }
    end
    if (step.safe or 0) > step.crafts then facts[#facts + 1] = { "To be safe", ("make %d"):format(step.safe) } end
    r.facts = facts
end

-- The foot line's tooltip: what the step waits on and for which recipe, where it's got a fact a line,
-- whether its price is in MATS, and what a click does.
local function NeedTip(self)
    if not self.tip then return end
    self.link:SetTextColor(Style.Color("gold"))
    GameTooltip:SetOwner(self, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("TOPLEFT", self, "BOTTOMLEFT", END_MATS - NUMBER_W + 20, -4)
    GameTooltip:SetText("Get the pattern first", Style.Color("gold"))
    local mr, mg, mb = Style.Color("muted")
    local tr, tg, tb = Style.Color("text")
    for _, fact in ipairs(self.tip) do
        if fact[2] then
            GameTooltip:AddDoubleLine(fact[1], fact[2], mr, mg, mb, tr, tg, tb)
        else
            GameTooltip:AddLine(fact[1], mr, mg, mb)
        end
    end
    GameTooltip:Show()
end

-- A step whose pattern is got first: at its row's foot, where it's got, what it asks and its price, gold
-- where it's the next pattern the road needs and quiet for the later ones; "show on map" at the right end
-- where it's a vendor's whose spot is known, and the line's click pins that vendor.
local function PaintNeed(n, step, lit, name)
    local need = ns.Road.PatternNeed(step)
    n.pin, n.faction = need.pin, need.faction
    local tip = { { "For", name }, { " " } }
    for _, fact in ipairs(need.facts) do tip[#tip + 1] = fact end
    tip[#tip + 1] = { " " }
    -- Where its price went: into the step's MATS, into the road's total where the step's own mats have
    -- no price, or nowhere, with no price seen.
    tip[#tip + 1] = { not step.pattern and "Not counted in MATS" or (step.spent and "Counted in MATS")
        or "Counted in the road's total above" }
    if need.pin then tip[#tip + 1] = { "Click to show on the map" } end
    n.tip = tip
    n.link:SetShown(need.pin ~= nil)
    n.link:SetTextColor(Style.Color("muted"))
    n.text:SetTextColor(Style.Color(lit and "gold" or "muted"))
    local room = P.width - AT_CRAFT - 8 - (need.pin and (Style.Wide(n.link, 84) + 12 + 22) or 0)
    n.text:SetWidth(0)
    n.text:SetText(need.words)
    if Style.Wide(n.text, #need.words * 6) > room then n.text:SetWidth(room) end
    if Style.Retip then Style.Retip(n) end
end

-- A step, a row: its skills, the craft (picture, name, how many, a pill, and what it takes the
-- place of), what its materials cost, what comes back and how, what's left, and a + for the list;
-- all of them in its first STEP_H. Under them, where its pattern is got first, the line saying
-- where (PaintNeed), the row NEED_H taller for it.
local function StepRow(i)
    local r = L.rows[i]
    if r then return r end
    local width = P.width
    r = CreateFrame("Frame", nil, L.view)
    r:SetSize(width, STEP_H)
    r.skill = Style.Text(r, 13, "text")
    r.skill:SetPoint("LEFT", r, "TOPLEFT", 0, STEP_MID)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(26, 26)
    r.icon:SetPoint("LEFT", r, "TOPLEFT", AT_ICON, STEP_MID)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = Style.Text(r, 13, "text")
    r.name:SetWordWrap(false)
    r.tag = Style.Tag(r, "", nil, true, BODY)
    r.tag:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
    r.mark = Style.Text(r, BODY, "muted")
    r.mark:SetPoint("LEFT", r, "TOPLEFT", AT_CRAFT, STEP_MID - LINE_OFF)
    r.mark:SetWordWrap(false)
    for _, key in ipairs({ "mats", "back", "after" }) do
        r[key] = Style.Text(r, 13, "secondary")
        r[key]:SetWidth(NUMBER_W)
        r[key]:SetJustifyH("RIGHT")
        r[key]:SetWordWrap(false)
    end
    r.after:SetPoint("RIGHT", r, "TOPLEFT", END_AFTER, STEP_MID)
    -- MATS alone, nothing under it: whether a pattern's price is in it is the foot line's to say, once.
    r.mats:SetPoint("RIGHT", r, "TOPLEFT", END_MATS, STEP_MID)
    r.how = Style.Text(r, BODY, "muted")
    r.how:SetWidth(NUMBER_W)
    r.how:SetJustifyH("RIGHT")
    r.how:SetPoint("RIGHT", r, "TOPLEFT", END_BACK, STEP_MID - LINE_OFF)
    r.add = Style.Button(r, "+", "plain", 24)
    r.add:SetHeight(24)
    r.add:SetPoint("RIGHT", r, "TOPRIGHT", -22, STEP_MID)
    r.add.tick = r.add:CreateTexture(nil, "OVERLAY")
    r.add.tick:SetSize(18, 18)
    r.add.tick:SetPoint("CENTER")
    r.add.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    r.add.tick:SetDesaturated(true)
    r.add.tick:SetVertexColor(Style.Color("green"))
    function r.add:SetListed(on)
        self.listed = on and true or false
        self.label:SetShown(not self.listed)
        self.tick:SetShown(self.listed)
    end
    r.add:HookScript("OnEnter", Guard(function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.listed and "On your shopping list" or "Add to shopping list", Style.Color("text"))
        GameTooltip:Show()
    end))
    r.add:HookScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    r.add:SetListed(false)
    Style.Rule(r, "BOTTOM", "line")
    Style.ItemTip(r, ns.Road.Needs, nil, 0)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", Guard(function(_, delta) L.Wheel(delta) end))
    -- The foot line, 2 short of the row's rule.
    local n = CreateFrame("Button", nil, r)
    n:SetSize(width, NEED_H - 2)
    n:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -STEP_H)
    n.text = Style.Text(n, BODY, "muted")
    n.text:SetPoint("LEFT", AT_CRAFT, 0)
    n.text:SetJustifyH("LEFT")
    n.text:SetWordWrap(false)
    n.link = Style.Text(n, BODY, "muted")
    n.link:SetText("show on map")
    n.link:SetPoint("RIGHT", -22, 0)
    n.link:SetJustifyH("RIGHT")
    n:SetScript("OnClick", Guard(function(self)
        if self.pin and ns.RecipeSourceText then ns.RecipeSourceText.Pin(self.pin, self.faction) end
    end))
    n:SetScript("OnEnter", Guard(NeedTip))
    n:SetScript("OnLeave", Guard(function(self)
        self.link:SetTextColor(Style.Color("muted"))
        GameTooltip:Hide()
    end))
    Style.Hover(n, 6)
    n:EnableMouseWheel(true)
    n:SetScript("OnMouseWheel", Guard(function(_, delta) L.Wheel(delta) end))
    n:Hide()
    r.need = n
    L.rows[i] = r
    return r
end

-- `lit`: the step is the next one the road needs a pattern for, its pill and line gold.
local function PaintStep(r, step, list, line, lit)
    local recipe = step.recipe
    r.skill:SetText(ns.Road.Span(step, " to "))
    r.icon:SetTexture(ns.Road.RecipeIcon(recipe))
    local name, colour = RecipeLabel(recipe)
    -- Its pattern got first (`pattern` set, on the first step of a recipe to get): "needs pattern". A later
    -- step of the same recipe has it by then, and says nothing.
    local need = step.pattern ~= nil
    local word = (need and "needs pattern") or (not step.buy and step.learn and "learn") or nil
    r.tag:SetShown(word ~= nil)
    if word then
        r.tag:Say(word)
        r.tag:Tone((need and lit) and "gold" or nil)
    end
    local room = END_MATS - NUMBER_W - AT_CRAFT - 12
    local mark = InPlace(list, room, r.mark)
    r.mark:SetText(mark)
    r.mark:SetWidth(0)
    if Style.Wide(r.mark, #mark * 6) > room then r.mark:SetWidth(room) end
    r.mark:SetShown(mark ~= "")
    local words = ("|cff%s%s|r  ×%d"):format(colour, name, step.crafts)
    r.name:SetText(words)
    r.name:SetWidth(0)
    local nameRoom = room - (word and (r.tag.wide or 0) + 8 or 0)
    if Style.Wide(r.name, #words * 7) > nameRoom then r.name:SetWidth(nameRoom) end
    r.name:ClearAllPoints()
    r.name:SetPoint("LEFT", r, "TOPLEFT", AT_CRAFT, STEP_MID + (mark ~= "" and LINE_OFF or 0))
    if step.spent then
        r.mats:SetText(Silver(step.spent))
        r.mats:SetTextColor(Style.Color("secondary"))
    else
        r.mats:SetText("needs a price")
        r.mats:SetTextColor(Style.Color("muted"))
    end
    local back = step.back or 0
    r.back:ClearAllPoints()
    r.back:SetPoint("RIGHT", r, "TOPLEFT", END_BACK, STEP_MID + (back > 0 and LINE_OFF or 0))
    r.back:SetText(back > 0 and Silver(back) or "–")
    r.back:SetTextColor(Style.Color(back > 0 and "secondary" or "muted"))
    r.how:SetShown(back > 0)
    r.how:SetText((step.atAuction or 0) > 0 and ("%d at auction"):format(math.floor(step.atAuction + 0.5)) or "from a vendor")
    if step.spent then
        local left = back - step.spent
        r.after:SetText(Silver(left, true))
        r.after:SetTextColor(Style.Color(left > 0 and "green" or (left < 0 and "red" or "secondary")))
    else
        r.after:SetText("")
    end
    local shop = ns.Shopping ~= nil and ns.Shopping.running == true and not recipe.vein
    r.add:SetShown(shop)
    r.add:SetScript("OnClick", Guard(function() ns.Shopping.TopUp({ step }) end))
    if shop then ns.Shopping.Track(r.add, { step }) end
    StepFacts(r, step, line, list)
    if Style.Retip then Style.Retip(r) end
    r:SetHeight(need and STEP_H + NEED_H or STEP_H)
    r.need:SetShown(need)
    if need then PaintNeed(r.need, step, lit, ("|cff%s%s|r"):format(colour, name)) end
end

-- The list's items: the road's steps, and where a rank is ahead, the line where it's trained, before
-- the `L.rankSlot`th step (or after the last). Each { rank = true } or { step, i }.
local function Items()
    local items, road = {}, L.road or {}
    for i = 1, #road + 1 do
        if L.rankSlot == i then items[#items + 1] = { rank = true } end
        if road[i] then items[#items + 1] = { step = road[i], i = i } end
    end
    return items
end

-- The rows on screen, from where the wheel has the list, and the gold button under them. The wheel
-- moves an item a notch, the rank's line one of them; it stops where the last items fill the room. A
-- step is drawn whole or not at all, the line for its pattern with it.
function L.PaintRows()
    local road, marks = L.road or {}, L.marks or {}
    local items = Items()
    local count = #items
    local function Tall(k)
        local step = items[k].step
        if not step then return ns.Road.LINE_H end
        return step.pattern ~= nil and STEP_H + NEED_H or STEP_H
    end
    -- The next pattern to get: the first the road comes to (it holds only what's still to do).
    local upcoming
    for _, step in ipairs(road) do
        if step.pattern ~= nil then upcoming = step break end
    end
    local last, used = count, 0
    while last > 0 and (used == 0 or used + Tall(last) <= L.room) do
        used = used + Tall(last)
        last = last - 1
    end
    L.offset = math.max(0, math.min(L.offset or 0, last))
    local y, n, ranked = 0, 0, false
    for k = L.offset + 1, count do
        local h = Tall(k)
        if y > 0 and y + h > L.room then break end
        local item = items[k]
        if item.rank then
            L.rank:ClearAllPoints()
            L.rank:SetPoint("TOPLEFT", L.view, "TOPLEFT", 0, -(L.top + y))
            L.rank:Show()
            ranked = true
        else
            n = n + 1
            local r = StepRow(n)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", L.view, "TOPLEFT", 0, -(L.top + y))
            PaintStep(r, item.step, marks[item.i] or {}, L.line, item.step == upcoming)
            r:Show()
        end
        y = y + h
    end
    for slot = n + 1, #L.rows do L.rows[slot]:Hide() end
    if L.rank and not ranked then L.rank:Hide() end
    local crafting = {}
    for _, step in ipairs(road) do
        if not step.recipe.vein then crafting[#crafting + 1] = step end
    end
    local shop = ns.Shopping ~= nil and ns.Shopping.running == true and #crafting > 0
    L.addRoad:SetShown(shop)
    L.addRoad:ClearAllPoints()
    L.addRoad:SetPoint("TOPRIGHT", L.view, "TOPLEFT", P.width - 8, -(L.top + y + 17))
    L.addRoad:SetScript("OnClick", Guard(function() ns.Shopping.TopUp(crafting) end))
    if shop then ns.Shopping.Track(L.addRoad, crafting) end
end

function L.Wheel(delta)
    L.offset = (L.offset or 0) - delta
    L.PaintRows()
end

-- What the box says becomes the number, if it's one: the roads are worked out again at once.
function L.Take(text)
    local was = Copies()
    local n = P.Copies(text, was)
    View().copies = n
    L.box:SetText(tostring(n))
    if n ~= was then L.Paint() end
end

function L.Build()
    local page, width = P.page, P.width
    local view = CreateFrame("Frame", nil, page)
    -- Under the professions' buttons, as far down as they reach.
    view:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -(P.extra or 0))
    view:SetSize(width, P.height)
    view:EnableMouseWheel(true)
    view:SetScript("OnMouseWheel", Guard(function(_, delta) L.Wheel(delta) end))
    L.view = view
    -- Whose professions these are, at the right end of the buttons' first line.
    L.who = Style.Text(view, 12, "muted")
    L.who:SetPoint("TOPRIGHT", page.heading, "BOTTOMLEFT", width, -64)
    L.who:SetJustifyH("RIGHT")
    -- In the search box's place: "Sell [10] of each at auction, the rest to a vendor".
    L.after = Style.Text(view, 13, "secondary")
    L.after:SetPoint("RIGHT", view, "TOPLEFT", width, -108)
    L.after:SetText("of each at auction, the rest to a vendor")
    L.box = Style.Field(view, 42, true)
    L.box.well:SetPoint("RIGHT", L.after, "LEFT", -10, 0)
    L.sell = Style.Text(view, 13, "secondary")
    L.sell:SetPoint("RIGHT", L.box.well, "LEFT", -10, 0)
    L.sell:SetText("Sell")
    -- Worked out again on Enter or on leaving the box, not with each key.
    L.box:SetScript("OnEnterPressed", Guard(function(self)
        L.Take(self:GetText())
        self:ClearFocus()
    end))
    L.box:SetScript("OnEditFocusLost", Guard(function(self) L.Take(self:GetText()) end))
    local cardW = (width - CARD_GAP) / 2
    L.cheapCard = Card(view, 0, cardW, "CHEAPEST TO BUY", "every recipe you can get")
    L.sellCard = Card(view, cardW + CARD_GAP, cardW, "COUNTING SALES", "the steps below", true)
    L.notes = {}
    for i = 1, 3 do
        local t = Style.Text(view, 13, "muted")
        t:SetWidth(width)
        t:SetJustifyH("LEFT")
        L.notes[i] = t
    end
    L.heads = {}
    for i, words in ipairs({ "SKILL", "CRAFT", "MATS", "BACK", "AFTER SELLING" }) do
        local h = Style.Text(view, 11, "muted", nil, true)
        h:SetText(words)
        L.heads[i] = h
    end
    L.rule = CreateFrame("Frame", nil, view)
    L.rule:SetSize(width, 1)
    Style.Rule(L.rule, "BOTTOM", "lineStrong")
    L.addRoad = Style.Button(view, "Add the road to my shopping list", "primary", 236)
    function L.addRoad:SetListed(on)
        self:SetLabel(on and "The road is on your shopping list" or "Add the road to my shopping list")
        self:SetKind(on and "done" or "primary")
    end
    L.empty = Style.Text(view, 13, "muted")
    L.empty:SetPoint("TOPLEFT", view, "TOPLEFT", 0, -CARDS_Y)
    L.empty:SetWidth(width)
    -- Where the next rank is trained: a slim line among the steps, in their columns, "show on map"
    -- over the +.
    L.rank = ns.Road.RankLine(view, width, AT_CRAFT, 22)
    L.rank:EnableMouseWheel(true)
    L.rank:SetScript("OnMouseWheel", Guard(function(_, delta) L.Wheel(delta) end))
    L.rank:Hide()
end

-- Paints the line where the next rank is trained with the road's own words, and says where it goes
-- among the steps: before the first from its skill, first once you're at it, last where the road
-- stops short of it. Nil with no rank ahead.
local function RankAhead(picked, rankAt, road)
    local Prof = ns.Professions
    local rank = Prof.Rank(picked.cap)
    if not (rankAt and rank.next) then return nil end
    local index = 1
    for i, r in ipairs(Prof.RANKS) do if r == rank then index = i end end
    ns.Road.PaintRankStop(L.rank, picked.line, rank, index, rankAt, picked.skill)
    if picked.skill >= rankAt then return 1 end
    for i, step in ipairs(road) do
        if step.from >= rankAt then return i end
    end
    return #road + 1
end

-- The heads of the columns, `y` down, and the rule under them.
local function PlaceHeads(y)
    local spots = { { "LEFT", 0 }, { "LEFT", AT_CRAFT }, { "RIGHT", END_MATS }, { "RIGHT", END_BACK }, { "RIGHT", END_AFTER } }
    for i, h in ipairs(L.heads) do
        h:ClearAllPoints()
        h:SetPoint("TOP" .. spots[i][1], L.view, "TOPLEFT", spots[i][2], -y)
        h:Show()
    end
    L.rule:ClearAllPoints()
    L.rule:SetPoint("TOPLEFT", L.view, "TOPLEFT", 0, -(y + 21))
    L.rule:Show()
end

-- Paints the tab, building it the first time.
function L.Paint()
    if not L.view then L.Build() end
    L.view:Show()
    -- Not while it's being typed in: a repaint (a bag, a price) would wipe what's typed.
    if not L.box:HasFocus() then L.box:SetText(tostring(Copies())) end
    local mine = Crafting()
    local picked
    for _, p in ipairs(mine) do if p.line == L.line then picked = p end end
    if not picked then
        -- The one open in the profession window, else the first.
        local name, open
        if Compat.OpenProfession then
            local said, _, _, line = Compat.OpenProfession()
            name, open = said, line
        end
        for _, p in ipairs(mine) do
            if (open and p.line == open) or (name and (p.game == name or p.name == name)) then picked = p end
        end
        picked = picked or mine[1]
        L.line, L.offset = picked and picked.line or nil, 0
    end
    PaintChips(View(), nil)
    local who = FirstName()
    L.who:SetText(#mine > 0 and (who .. "'s own professions") or "")
    -- Where the buttons reach it, it gives way.
    L.who:SetShown(P.chipsEnd + 16 + Style.Wide(L.who, #L.who:GetText() * 7) <= P.width)
    for _, region in ipairs({ L.cheapCard, L.sellCard, L.rule, L.addRoad, L.empty }) do region:Hide() end
    for _, t in ipairs(L.notes) do t:Hide() end
    for _, h in ipairs(L.heads) do h:Hide() end
    L.road, L.marks, L.rankSlot = nil, nil, nil
    local cut = math.floor(ns.ItemPrices.CUT * 100 + 0.5)
    P.about.note = ("Both roads run from your skill to the cap with every recipe you know or can get (a vendor's pattern, "
        .. "or a dropped one at the auction house), none that waits on a long cooldown such as Mooncloth's, "
        .. "at what their materials and patterns cost you. "
        .. "A craft counts at its auction price less the %d%% cut for the first %d of each item, the rest at what a vendor pays; "
        .. "not what the road uses itself, nor what's bound to you.\n%s"):format(cut, Copies(), PricesFrom(ns.ItemPrices.Counting()))
    if not picked then
        P.title:SetText("Nothing to level yet")
        P.sub:SetText("")
        L.empty:SetText(who .. " has no crafting profession yet. Learn one at a trainer and it shows here.")
        L.empty:Show()
        L.PaintRows()
        return
    end
    if picked.skill >= picked.cap then
        local rank = ns.Professions.Rank(picked.cap)
        P.title:SetText(("%s is at %d, its cap"):format(picked.name, picked.skill))
        P.sub:SetText(rank.next and ("Nothing left to level until you learn %s."):format(rank.next)
            or "Nothing left to level: that's as far as it goes.")
        -- The rank to learn, alone where the cards would be.
        L.top = CARDS_Y
        L.room = P.height - FOOT_H - 48 - L.top - P.extra
        L.road = {}
        L.rankSlot = RankAhead(picked, ns.Professions.At(picked.line, rank), L.road)
        L.PaintRows()
        return
    end
    local o = L.Roads(picked)
    local cheap, mineSums = Sums(o.cheap, o.cheapSale), Sums(o.road, o.sale)
    local net = mineSums.spent - mineSums.back
    P.title:SetText(("Level %s %d to %d"):format(picked.name, picked.skill, picked.cap))
    -- A road with no step (nothing known gives skill from here) has nothing to sell: the line under the
    -- cards says why.
    P.sub:SetText(#o.road > 0 and Outcome(net, mineSums.auction, cut) or "")
    PaintCard(L.cheapCard, cheap)
    PaintCard(L.sellCard, mineSums)
    L.cheapCard.side:SetText("")
    if o.same then
        L.sellCard.side:SetText("The same road: counting sales changes nothing here")
    else
        local less = (cheap.spent - cheap.back) - net
        local more = mineSums.spent - cheap.spent
        local words = less >= 0 and ("|cff%s%s less in the end|r"):format(Style.hex.green, Rough(less))
            or ("|cff%s%s more in the end|r"):format(Style.hex.red, Rough(-less))
        if math.abs(more) >= 1 then words = words .. (", %s %s to buy first"):format(Rough(more), more > 0 and "more" or "less") end
        L.sellCard.side:SetText(words)
    end
    L.cheapCard:Show()
    L.sellCard:Show()
    -- The lines under the cards, as they apply.
    local y, n = NOTE_Y, 0
    local function Note(words)
        n = n + 1
        local t = L.notes[n]
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", L.view, "TOPLEFT", 0, -y)
        t:SetText(words)
        t:Show()
        -- A line longer than the page goes on to a second: what's under it moves down.
        local wide = (t.GetUnboundedStringWidth and t:GetUnboundedStringWidth()) or Style.Wide(t, #words * 7)
        y = y + NOTE_H * math.max(1, math.ceil(wide / P.width))
    end
    if not o.seen then Note(("Open your %s window once so this uses the recipes you know."):format(picked.name)) end
    if not (cheap.seen or mineSums.seen) then
        Note("No auction prices yet for what you make, so it's all counted at what a vendor pays. Search for your crafts at the auction house and they count.")
    end
    if not cheap.priced and next(cheap.missing) ~= nil then Note("No auction prices yet: search the auction house to price this road") end
    if o.stuck then Note(("Past %d, only patterns you'd have to find give skill."):format(o.stuck)) end
    if o.forkAt then Note(("Cheapest stops at %d, where the road forks: choose your way on the Professions page."):format(o.forkAt)) end
    local heads = HEADS_Y + (y - NOTE_Y)
    PlaceHeads(heads)
    L.top = heads + 29
    L.room = P.height - FOOT_H - 48 - L.top - P.extra
    L.road, L.marks = o.road, o.marks
    L.rankSlot = RankAhead(picked, o.rankAt, o.road)
    L.PaintRows()
end

-- What's the other two tabs' alone, hidden on the Leveling tab and shown again off it.
function P.Mode(level)
    for _, f in ipairs({ P.hide, P.search.well, P.rule, P.list }) do f:SetShown(not level) end
    for _, h in ipairs(P.heads) do h:SetShown(not level) end
    if level then
        P.bar:Hide()
        P.empty:Hide()
    end
    if L.view then L.view:SetShown(level) end
end

-- `stay`: the list keeps its place, for a repaint nobody asked for (a recipe learned, a bag
-- changed). It went back to the top each time, under whoever was reading it.
function P.Paint(keep, stay)
    local v = View()
    local level = LevelOn()
    P.Tabs(level)
    if v.tab == "level" and not level then v.tab = nil end
    P.Mode(v.tab == "level")
    if v.tab == "level" then
        P.tabs:Pick("level")
        L.Paint()
        return
    end
    local shown, all, names, counts, losing, count = Pick(v, keep)
    local s = Sort(v)
    SortRows(shown, s)
    PaintChips(v, counts, #all)
    PaintHeads(v)
    PaintFoot(v, all, names, losing, count)
    -- With the list sorted by its main number, what has no price waits
    -- under a heading of its own.
    local split = s.key == "profit"
    local entries, at = {}, nil
    for i, row in ipairs(shown) do
        if split and not at and Value(row, s.key) == nil then
            at = i
            entries[#entries + 1] = { heading = #shown - i + 1 }
        end
        entries[#entries + 1] = row
    end
    if not stay then P.offset = 0 end
    P.entries = entries
    P.PaintList()
    P.empty:SetShown(#shown == 0)
    if #shown == 0 then
        P.empty:SetText(#all == 0 and "Open each of your professions once and its recipes show here." or "Nothing matches.")
    end
end

-- The rows on screen: only as many as fit are drawn, filled from where the
-- list is scrolled to (every recipe can be several hundred), with a thin bar
-- at the right showing where that is.
function P.PaintList()
    -- On the Leveling tab, its own rows (a name the game has just loaded comes this way).
    if View().tab == "level" and P.level.view and P.level.view:IsShown() then return P.level.PaintRows() end
    local entries = P.entries or {}
    P.offset = math.max(0, math.min(P.offset or 0, #entries - P.visible))
    for slot = 1, P.visible do
        local entry = entries[P.offset + slot]
        local r = (entry or P.rows[slot]) and Row(slot)
        if entry and entry.heading then
            PaintHeading(r, entry.heading)
            r:Show()
        elseif entry then
            PaintRow(r, entry)
            r:Show()
        elseif r then
            r.data = nil
            r:Hide()
        end
    end
    local more = #entries > P.visible
    P.bar:SetShown(more)
    P.track:SetShown(more)
    if more then
        local h = P.visible * ROW_H
        local size = math.max(24, h * P.visible / #entries)
        P.bar:SetHeight(size)
        P.bar:ClearAllPoints()
        P.bar:SetPoint("TOPRIGHT", P.list, "TOPRIGHT", 0, -(h - size) * P.offset / (#entries - P.visible))
    end
end

-- Everything under the professions' buttons, `extra` lower when they take
-- more than one line; the list is that much shorter.
function P.Layout(extra)
    if P.extra == extra then return end
    P.extra = extra
    local H = P.page.heading
    local function At(f, point, x, y)
        f:ClearAllPoints()
        f:SetPoint(point, H, "BOTTOMLEFT", x, y - extra)
    end
    At(P.tabs, "TOPLEFT", 0, -93)
    At(P.search.well, "TOPRIGHT", P.width, -95)
    At(P.rule, "TOPLEFT", 0, -(LIST_TOP - 4))
    At(P.list, "TOPLEFT", 0, -LIST_TOP)
    At(P.empty, "TOPLEFT", 0, -(LIST_TOP + 16))
    P.list:SetHeight(P.listH - extra)
    P.visible = math.max(1, math.floor((P.listH - extra) / ROW_H))
    for i = P.visible + 1, #P.rows do P.rows[i]:Hide() end
    if L.view then At(L.view, "TOPLEFT", 0, 0) end
end

-- The wheel: three rows a turn.
function P.Wheel(delta)
    P.offset = (P.offset or 0) - delta * 3
    P.PaintList()
end

-- While the left button is held on the strip: the list goes to where the
-- pointer is along it, top to bottom.
function P.Drag()
    local room = #(P.entries or {}) - P.visible
    if room <= 0 then return end
    local top, height, scale = P.track:GetTop(), P.track:GetHeight(), P.track:GetEffectiveScale()
    if not (top and height and height > 0 and scale and scale > 0) then return end
    local _, y = GetCursorPosition()
    local at = math.max(0, math.min(1, (top - y / scale) / height))
    local offset = math.floor(at * room + 0.5)
    if offset ~= P.offset then
        P.offset = offset
        P.PaintList()
    end
end

---------------------------------------------------------------------------
-- Building.
---------------------------------------------------------------------------
local function Heads(page)
    for i = 1, 5 do
        local h = CreateFrame("Button", nil, page)
        h:SetHeight(20)
        h.text = Style.Text(h, 11, "muted", nil, true)
        -- The arrow: a small chevron of two strokes, pointing down for high first.
        h.arrow = CreateFrame("Frame", nil, h)
        h.arrow:SetSize(10, 6)
        h.arrow.a = h.arrow:CreateTexture(nil, "ARTWORK")
        h.arrow.b = h.arrow:CreateTexture(nil, "ARTWORK")
        for _, t in ipairs({ h.arrow.a, h.arrow.b }) do
            t:SetColorTexture(Style.Color("gold"))
            t:SetSize(6, 1.5)
        end
        h.arrow.a:SetPoint("CENTER", -2, 0)
        h.arrow.b:SetPoint("CENTER", 2, 0)
        h:SetScript("OnClick", Guard(function(self)
            local s = Sort(View())
            if s.key == self.key then s.desc = not s.desc
            else s.key, s.desc = self.key, not LOW_FIRST[self.key] end
            P.Paint(true)
        end))
        P.heads[i] = h
    end
end

-- A tab picked: the recipes your characters know, every recipe of their professions, or Leveling.
local function PickTab(key)
    local v = View()
    v.tab = key == "level" and "level" or nil
    if key ~= "level" then v.all = key == "all" end
    P.Paint()
end

-- The page's tabs, with Leveling while its option is on. A bar is made with it only once it's
-- wanted (the option on when the page is first built, or turned on since); turned off, it's left
-- out of the bar.
function P.Tabs(level)
    local bar = P.tabs
    if bar and (bar.byKey.level or not level) then
        if bar.byKey.level then bar:Shown("level", level) end
        return
    end
    if bar then bar:Hide() end
    local items = { { "known", "Recipes you know" }, { "all", "All recipes" } }
    if level then items[3] = { "level", "Leveling" } end
    bar = Style.Tabs(P.page, items, PickTab)
    bar:SetPoint("TOPLEFT", P.page.heading, "BOTTOMLEFT", 0, -93 - (P.extra or 0))
    P.tabs = bar
    P.hide:ClearAllPoints()
    P.hide:SetPoint("LEFT", bar, "RIGHT", 20, 0)
end

local function Controls(page, width)
    -- Hide what loses money: a switch and its words, beside the tabs.
    P.hide = CreateFrame("Frame", nil, page)
    P.hide:SetSize(320, 20)
    P.Tabs(LevelOn())
    P.hide.switch = Style.Switch(P.hide, function(on) View().hide = on; P.Paint(true) end)
    P.hide.switch:SetPoint("LEFT")
    P.hide.label = Style.Text(P.hide, 12, "secondary")
    P.hide.label:SetPoint("LEFT", P.hide.switch, "RIGHT", 10, 0)
    -- The search box, with its hint while it's empty.
    P.search = Style.Field(page, 200)
    P.search.well:SetPoint("TOPRIGHT", page.heading, "BOTTOMLEFT", width, -95)
    P.search.hint = Style.Text(P.search.well, 12, "muted")
    P.search.hint:SetPoint("LEFT", 8, 0)
    P.search.hint:SetText("Search recipes")
    P.search:SetScript("OnTextChanged", Guard(function(self)
        self.hint:SetShown(self:GetText() == "" and not self:HasFocus())
        P.Paint(true)
    end))
    P.search:SetScript("OnEditFocusGained", Guard(function(self) self.hint:Hide() end))
    P.search:SetScript("OnEditFocusLost", Guard(function(self) self.hint:SetShown(self:GetText() == "") end))
end

Window.Page("craftprofit", function(page)
    local width, height = page.contentWidth or Window.contentWidth, page.contentHeight or Window.contentHeight
    P.page, P.width, P.height = page, width, height
    P.title, P.sub = Window.Header(page, width)
    Controls(page, width)
    Heads(page)
    local rule = CreateFrame("Frame", nil, page)
    P.rule, P.extra = rule, 0
    rule:SetSize(width, 1)
    rule:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -(LIST_TOP - 4))
    Style.Rule(rule, "BOTTOM", "lineStrong")
    local listH = height - LIST_TOP - FOOT_H
    P.listH = listH
    P.list = CreateFrame("Frame", nil, page)
    P.list:SetSize(width, listH)
    P.list:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -LIST_TOP)
    P.visible = math.max(1, math.floor(listH / ROW_H))
    P.offset = 0
    P.list:EnableMouseWheel(true)
    P.list:SetScript("OnMouseWheel", Guard(function(_, delta) P.Wheel(delta) end))
    -- The strip at the list's right: hold the left button on it and drag, and
    -- the list follows; a click jumps there. Wider than the thin bar it holds,
    -- so it's easy to catch.
    P.track = CreateFrame("Frame", nil, P.list)
    P.track:SetPoint("TOPRIGHT")
    P.track:SetPoint("BOTTOMRIGHT")
    P.track:SetWidth(12)
    P.track:SetFrameLevel(P.list:GetFrameLevel() + 5)
    P.track:EnableMouse(true)
    P.track:EnableMouseWheel(true)
    P.track:SetScript("OnMouseWheel", Guard(function(_, delta) P.Wheel(delta) end))
    P.track:SetScript("OnMouseDown", Guard(function(self, button)
        if button ~= "LeftButton" then return end
        self.held = true
        P.Drag()
    end))
    P.track:SetScript("OnMouseUp", Guard(function(self) self.held = false end))
    P.track:SetScript("OnHide", Guard(function(self) self.held = false end))
    P.track:SetScript("OnUpdate", ns.Safe(ns.CraftProfit, function(self)
        if self.held then P.Drag() end
    end))
    P.bar = page:CreateTexture(nil, "OVERLAY")
    P.bar:SetColorTexture(Style.Color("thumb"))
    P.bar:SetWidth(3)
    P.bar:Hide()
    P.empty = Style.Text(page, 13, "muted")
    P.empty:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -(LIST_TOP + 16))
    -- The page's small print: whose recipes these are, and where the prices come from.
    P.about = Style.About(page)
    P.about:SetPoint("BOTTOMRIGHT", page, "BOTTOMLEFT", width, 0)
    page.Refresh = function() P.Paint(nil, true) end
-- A window of its own beside the dashboard, as the Gear plan and the dungeon
-- guide have, and as big as the dashboard.
end, { width = 1000, height = 920 })
ns.CraftProfitPage = P
