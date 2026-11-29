-- The Crafting profit page: every recipe your characters know, one row each,
-- with what it costs to make, what it sells for and the profit. A click on a
-- column's heading sorts by it, a second click the other way. Sorted by
-- profit, the list is in three groups under headings of their own: what makes
-- money, what loses it (its heading hides those rows or shows them again) and
-- what has no price yet. Over the list: how many make a profit and how old the
-- prices are, the search box at its right, then a button per profession and
-- the two tabs on one line. "+" on a row adds the craft to the shopping list.
-- At the page's foot, one quiet line opens the Professions page, where this
-- character's road to each profession's cap is, the cheapest or the one
-- counting what its crafts sell for. It opens in a window of its own.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window = ns.Style, ns.Compat, ns.Window

-- Rows and text a size up from the first build.
local ROW_H, LIST_TOP, FOOT_H = 32, 132, 34
-- The professions' buttons: where their first line starts under the title, and each line's height.
local CHIPS_TOP, CHIP_ROW = 66, 32
-- The search box, at the title's right.
local SEARCH_W = 200
local DAY = 86400

-- The page's parts, filled in as it's built.
local P = { rows = {}, groups = {}, chips = {}, heads = {} }

-- The columns: what each sorts by and its heading (the name starts at 32,
-- after the icon). The three numbers share the room from the names to the "+".
local COLUMNS = { { key = "name", label = "RECIPE", left = true },
                  { key = "cost", label = "TO MAKE", right = 360 }, { key = "sells", label = "SELLS FOR", right = 220 },
                  { key = "profit", label = "PROFIT", right = 80 } }
local SORTS = {}
for _, col in ipairs(COLUMNS) do SORTS[col.key] = true end
-- How wide a number column is. Gold, silver and copper with their coins run to
-- about 110: at 86, 90 apart, "+1g 80s 58c" ran into SELLS FOR.
local CELL_W = 135
-- Where a number column's text ends: measured from the list's right edge,
-- so a wider window gives the room to the names.
local function ColumnX(c) return P.width - COLUMNS[c].right end
-- Columns read lowest first when first clicked: names and costs. The list
-- opens with the highest profit first.
local LOW_FIRST = { name = true, cost = true }

-- How the page is set: sort, direction, profession, hiding what loses
-- money (the Loses money heading's own words). Kept for the account, so it
-- opens as you left it.
local function View()
    local v = type(ns.db.craftView) == "table" and ns.db.craftView or {}
    ns.db.craftView = v
    return v
end

-- A sort kept from a column the page no longer has (SEEN, until it went) opens on profit again.
local function Sort(v)
    local s = v.sort
    if type(s) ~= "table" or not SORTS[s.key] then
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

-- An item not in yet is asked for here only where there's no door for many at once: with it
-- (Compat.ItemsReady), a list's names are asked for in one go as it's sorted (P.Names).
local function ItemInfo(item)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name, _, quality = get(item)
    if not name and not Compat.ItemsReady and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(item) end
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
-- a vendor asks, with whom), a drop, a container, a quest.
local HOW = { [3] = "drop", [4] = "quest" }
local function LearnNote(recipe)
    if recipe.how == 1 then return "trainer, " .. recipe.learn end
    local sources = ns.RecipeSourceText
    if recipe.how == 3 and sources and sources.Box and sources.Box(recipe.spell) then return "container" end
    if recipe.how == 2 then
        local vendor = sources and sources.Vendors and sources.Vendors(recipe.spell, Compat.Faction() or nil)[1]
        local paid = vendor and sources.Price and sources.Price(vendor)
        local note = vendor and vendor.copper and vendor.copper > 0 and ("pattern, " .. Money(vendor.copper))
            or (paid and ("pattern, " .. paid)) or "pattern"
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
    return row[key]
end

-- Each row's name is looked up once a sort, not at each comparison: a few thousand rows whose
-- items are still loading would otherwise ask the game for them some forty thousand times.
local function SortRows(rows, s)
    local names, missing = {}, nil
    for _, row in ipairs(rows) do
        names[row] = (Name(row)):lower()
        if row.item and not row.name and Compat.ItemsReady then
            missing = missing or {}
            missing[#missing + 1] = row.item
        end
    end
    if missing then P.Names(missing) end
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
    -- How old its oldest price is, red once it's old (its profit is then muted on the row).
    if row.cost and row.sells then
        local when = "Prices seen " .. Compat.DaysAgo(math.floor((row.age or 0) / DAY))
        if row.old then GameTooltip:AddLine(when, 0.94, 0.48, 0.4) else GameTooltip:AddLine(when, 0.6, 0.59, 0.53) end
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
    for c = 1, #COLUMNS do
        local t = Style.Text(r, 13, "secondary")
        t:SetWordWrap(false)
        -- A number column holds its own width, so nothing runs into the next.
        if c > 1 then t:SetWidth(CELL_W) end
        r.cells[c] = t
    end
    r.cells[1]:SetPoint("LEFT", 36, 0)
    r.cells[1]:SetWidth(P.width - 36 - COLUMNS[2].right - 110)
    r.cells[1]:SetJustifyH("LEFT")
    r.rule = Style.Rule(r, "BOTTOM", "line")
    -- On every row, so plain at rest and gold under the pointer.
    r.add = Style.Button(r, "+", "gilt", 24)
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

-- The list's groups, sorted by profit: each heading's words, their colour and the muted note after its count.
-- A profit of nothing goes with what loses money, as hiding those always took it.
local GROUPS = {
    makes = { words = "Makes money", colour = "green" },
    loses = { words = "Loses money", colour = "red", note = "fine while leveling" },
    none = { words = "Not priced yet", colour = "secondary", note = "search these at the auction house and they count" },
}
local function GroupOf(row)
    if row.profit == nil then return "none" end
    return row.profit > 0 and "makes" or "loses"
end

-- A group's heading, one in each place on the list that needs one: a frame of its own, so the quiet words
-- at the Loses money heading's right ("Hide these", "Show these") take a click, lighter under the pointer.
-- The Makes money heading at the list's top has the same switch ("Hide losses", "Show losses"), so what
-- loses money can be hidden without scrolling down to it; either flips both.
local function Group(i)
    local g = P.groups[i]
    if g then return g end
    g = CreateFrame("Frame", nil, P.list)
    g:SetSize(P.width - 8, ROW_H)
    g:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    g.title = Style.Text(g, 13, "text", nil, true)
    g.title:SetPoint("BOTTOMLEFT", 0, 6)
    g.note = Style.Text(g, 12, "muted")
    g.note:SetPoint("BOTTOMLEFT", g.title, "BOTTOMRIGHT", 10, 0)
    g.toggle = CreateFrame("Button", nil, g)
    g.toggle:SetHeight(20)
    g.toggle:SetPoint("BOTTOMRIGHT", -14, 2)
    g.toggle.text = Style.Text(g.toggle, 12, "muted")
    g.toggle.text:SetPoint("RIGHT")
    g.toggle:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    g.toggle:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("muted")) end))
    g.toggle:SetScript("OnClick", Guard(function()
        local v = View()
        v.hide = not v.hide
        P.Paint(true, true)
    end))
    g:EnableMouseWheel(true)
    g:SetScript("OnMouseWheel", Guard(function(_, delta) P.Wheel(delta) end))
    P.groups[i] = g
    return g
end

local function PaintGroup(g, entry)
    local look = GROUPS[entry.group]
    g.key = entry.group
    g.title:SetText(look.words)
    g.title:SetTextColor(Style.Color(look.colour))
    g.note:SetText(look.note and (entry.count .. " · " .. look.note) or tostring(entry.count))
    local top = entry.group == "makes" and (entry.losses or 0) > 0
    local hides = entry.group == "loses" or top
    g.toggle:SetShown(hides)
    if hides then
        if top then
            g.toggle.text:SetText(entry.hidden and "Show losses" or "Hide losses")
        else
            g.toggle.text:SetText(entry.hidden and "Show these" or "Hide these")
        end
        g.toggle:SetWidth(Style.Wide(g.toggle.text, 70) + 4)
    end
end

local function PaintProfitCells(r, row)
    -- What it costs and sells for are quieter on a row that loses money, so its red profit is what's read.
    local quiet = row.profit ~= nil and row.profit <= 0 and "muted" or nil
    if row.cost then Cell(r, 2, Money(row.cost), quiet) else Cell(r, 2, "–", "muted") end
    if row.sells then Cell(r, 3, Money(row.sells), quiet)
    else Cell(r, 3, row.item and "not seen" or "no item", "muted") end
    if row.profit then
        local colour = row.old and "muted" or (row.profit > 0 and "green" or (row.profit < 0 and "red" or "secondary"))
        Cell(r, 4, (row.profit > 0 and "+" or "") .. Money(row.profit), colour)
    elseif row.missing then
        -- What has no price is named in the tooltip: a material's name here ran
        -- across the other columns.
        Cell(r, 4, "needs a price", "muted")
    else
        Cell(r, 4, "")
    end
end

local function PaintRow(r, row)
    r.data = row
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
-- as a price's age is told in days. Sorting and the list keep each paint.
local KEEP_FOR = 3600
-- Working them out is spread over frames, this many milliseconds of each at most (the Gear plan's
-- own measure): every recipe costed in the one call was the page's longest frame by far. The
-- first stretch is done in the asking, so a short list is in at once; the rest goes on a frame
-- later (Step). Until they're all in, the list kept before is given as it stands, or, with none
-- kept for this tab, no rows at all (the page then says it's working the prices out): rows are
-- never shown half costed or unsorted, so nothing moves under whoever is reading.
local WORK_MS = 6

-- A job's rows, all in: they're the kept ones from here on.
local function Finish(w)
    P.cache = { key = w.key, rows = w.job.rows, names = w.names, count = w.count, stamp = w.stamp, at = w.at }
    P.work = nil
    return P.cache
end

-- The rows, the names of the characters that know any and where the prices come from. No rows
-- (nil) while they're being worked out with none kept.
local function Rows(v, keep)
    local key = v.all and "all" or "known"
    local c = P.cache
    local CP, now = ns.CraftProfit, ns.Compat.ServerTime()
    if c and c.key == key and (keep or (CP.Holds(c.stamp) and now - c.at < KEEP_FOR)) then
        return c.rows, c.names, c.count
    end
    local stamp = CP.Stamp()
    local w = P.work
    -- One being worked out for this tab and these prices goes on; anything else starts again. At the
    -- auction house the prices can change at any moment, so one asked for there starts again too
    -- (not for `keep`, which takes the rows as they are).
    if not (w and w.key == key and w.stamp == stamp and (keep or not CP.atAuction)) then
        local count = ns.ItemPrices.Counting()
        local _, names, job
        if v.all then _, names, job = CP.AllRows(true) else _, names, job = CP.ProfitRows(true) end
        w = { key = key, job = job, names = names, count = count, stamp = stamp, at = now }
        P.work = w
        if CP.Work(job, WORK_MS) then
            c = Finish(w)
            return c.rows, c.names, c.count
        end
    end
    if c and c.key == key then return c.rows, c.names, c.count end
    return nil, w.names, w.count
end

-- The work left goes on a frame later, and a frame after that, until the rows are all in; then
-- the page, if it's open, is drawn once with them, the list where it was. With the window shut
-- (worked out ahead, or shut meanwhile) it waits out a fight, and stops at the auction house or
-- with the part switched off, as working them out ahead does. One timer at a time, whichever
-- list is being worked out.
local Step
local function Later(after)
    if not P.work or P.stepping then return end
    P.stepping = true
    Compat.After(after or 0, Step)
end
Step = Guard(function()
    P.stepping = false
    local w = P.work
    if not w then return end
    local CP = ns.CraftProfit
    local open = Window.IsOpen and Window.IsOpen("craftprofit") or false
    if not open then
        if not CP.running or CP.atAuction then P.work = nil return end
        if Compat.InCombat() then return Later(2) end
    end
    local started = debugprofilestop()
    local done = CP.Work(w.job, WORK_MS)
    if ns.Timed then ns.Timed(open and "Crafting profit, working out prices" or "Crafting profit, worked out ahead", started) end
    if not done then return Later() end
    Finish(w)
    if open then P.Paint(true, true) end
end)

-- The rows for the profession chosen and the search, what loses money among them too (the list hides
-- those under their own heading). The last value is true while there are no rows to show because
-- they're still being worked out.
local function Pick(v, keep)
    local all, names, count = Rows(v, keep)
    if not all then return {}, {}, names or {}, {}, count, true end
    local counts = {}
    for _, row in ipairs(all) do counts[row.line] = (counts[row.line] or 0) + 1 end
    if v.line and not counts[v.line] then v.line = nil end
    -- (The game gives nil for an empty box's words.)
    local find = P.search and strtrim(P.search:GetText() or ""):lower() or ""
    local shown = {}
    for _, row in ipairs(all) do
        if (not v.line or row.line == v.line) and (find == "" or (Name(row)):lower():find(find, 1, true)) then
            shown[#shown + 1] = row
        end
    end
    return shown, all, names or {}, counts, count
end

---------------------------------------------------------------------------
-- The professions' buttons: one row for both tabs, the same buttons in the same order, places and
-- widths on each, so nothing moves between tabs. A button reads its profession and how many rows it
-- has. A profession of this character's with no rows yet (its window never opened) is switched off.
-- A switched-off button says why when pointed at, and a click on it does nothing.
---------------------------------------------------------------------------
-- Why a button is switched off, each in one place.
local WHY_UNOPENED = "Open your %s window once and its recipes show here."

local function HasRecipes(line)
    local source = line and ns.ProfessionData[line]
    return type(source) == "table" and type(source.recipes) == "table"
end

-- The buttons' professions, by name: every one your characters' recipes are in, and each of this
-- character's own that has recipes; and this character's, by line. Read from what's kept, with no
-- row worked out.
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
        View().line = self.line
        P.Paint(true)
    end))
    c:HookScript("OnEnter", Guard(function(self)
        if self.why then ChipNote(self, self.why) end
    end))
    c:HookScript("OnLeave", Guard(function(self) ChipNote(self, nil) end))
    c:HookScript("OnHide", Guard(function(self) ChipNote(self, nil) end))
    P.chips[i] = c
    return c
end

-- A button's width: the widest it can read on either tab (its profession and the most rows it could
-- have, every recipe of it), measured with those words before its own go on.
local function ChipWidth(c, widest)
    c:SetLabel(widest)
    return math.max(60, math.floor(Style.Wide(c.label, #widest * 8) + 24))
end

-- How wide the tabs at the buttons' right are (a guess until the game has measured them).
local function TabsWide()
    local w = P.tabs and P.tabs:GetWidth()
    if type(w) ~= "number" or w <= 0 or w > P.width / 2 then return 260 end
    return w
end

-- `counts`: each profession's rows on the list tab shown, and `total` all of them.
-- As many lines as they need, each short of the tabs at the first line's right: what's under them
-- moves down to make room.
-- `working`: the rows aren't in yet, so each button reads its profession alone, switched on.
local function PaintChips(v, counts, total, working)
    local lines, mine = ChipLines()
    local most = 0
    for _, line in ipairs(lines) do most = most + #ns.ProfessionData[line].recipes end
    local tail = "  |cff" .. Style.hex.muted
    local room = P.width - TabsWide() - 16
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
            if working then
                why = nil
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
            if x > 0 and x + w > room then x, row = 0, row + 1 end
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", P.page.heading, "BOTTOMLEFT", x, -CHIPS_TOP - row * CHIP_ROW)
            c:SetSelected(why == nil and v.line == line)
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

-- How fresh the prices of the rows listed are, for the header's line: seen today when every priced
-- row's were, else the oldest's age in days (each row's own is in its tooltip). Nil with none priced.
local function Freshness(rows)
    local oldest
    for _, row in ipairs(rows) do
        if row.cost and row.sells then oldest = math.max(oldest or 0, row.age or 0) end
    end
    if not oldest then return nil end
    local days = math.floor(oldest / DAY)
    if days <= 0 then return "prices seen today" end
    return days == 1 and "prices up to 1 day old" or ("prices up to %d days old"):format(days)
end

-- The header, and the small print read at the foot. `shown`: the rows listed (the profession and the
-- search, whatever is hidden), whose prices' age the line under the title says.
-- `working`: the rows aren't in yet, so the title says what the page is, with no counts.
local function PaintFoot(v, all, shown, names, count, working)
    local nameList = #names > 0 and (#names == 1 and names[1] or (table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names])) or nil
    local who = nameList and ("Known by " .. nameList .. ". Each character's recipes count once it logs in with this on.")
        or "Open each of your professions once and its recipes show here."
    -- Read on a hover over the link at the page's foot.
    P.about.note = who .. "\n" .. PricesFrom(count)
    local cut = math.floor(ns.ItemPrices.CUT * 100 + 0.5)
    local making = 0
    for _, row in ipairs(all) do if row.profit and row.profit > 0 then making = making + 1 end end
    local line = { v.all and "Recipes in your professions, known or not" or "Recipes your characters know",
        ("after the auction house's %d%%"):format(cut) }
    if working then
        P.title:SetText("Crafting profit")
    else
        -- The rest in the title's own colour, set as plainly as the number's.
        P.title:SetText(("|cff%s%d|r|cff%s of %d %s|r"):format(Style.hex.green, making, Style.hex.text, #all,
            #all == 1 and "recipe makes a profit" or "recipes make a profit"))
        line[#line + 1] = Freshness(shown)
    end
    P.sub:SetText(table.concat(line, " · "))
    P.tabs:Pick(v.all and "all" or "known")
end

-- The names a list is still waiting for, asked of the game in one go through the one door for
-- items, and the rows on screen drawn again once, when the last has come (or the door's wait is
-- up): not once for every few that come. A newer list's ask takes over from an older one's.
-- Each item is asked for once: the list drawn again sorts again, and one the game never sends would
-- be asked for, waited on and drawn again for as long as the page is open.
local askedName = {}
function P.Names(items)
    local fresh = {}
    for _, id in ipairs(items) do
        if not askedName[id] then
            askedName[id] = true
            fresh[#fresh + 1] = id
        end
    end
    if not fresh[1] then return end
    P.naming = (P.naming or 0) + 1
    local mine = P.naming
    Compat.ItemsReady(fresh, function()
        if mine ~= P.naming then return end
        -- The whole list again, keeping its place: sorted and searched by the names that came.
        if Window.IsOpen and Window.IsOpen("craftprofit") and P.entries then P.Paint(nil, true) end
    end)
end

-- Works the rows out ahead, for the list the page will open on, so that open only draws
-- them. Nothing is drawn, and nothing is worked out while the kept rows still hold. With the
-- window shut, the list it last drew is let go, or it would hold a second set of rows beside the
-- new ones until the next open. The first stretch of the work is done here and the rest a few
-- milliseconds a frame after it.
function P.Warm()
    local v = View()
    if not (ns.Window.IsOpen and ns.Window.IsOpen("craftprofit")) then P.entries = nil end
    Rows(v, false)
    Later()
end

-- `stay`: the list keeps its place, for a repaint nobody asked for (a recipe learned, a bag
-- changed). It went back to the top each time, under whoever was reading it.
function P.Paint(keep, stay)
    local v = View()
    local shown, all, names, counts, count, working = Pick(v, keep)
    local s = Sort(v)
    SortRows(shown, s)
    PaintChips(v, counts, #all, working)
    PaintHeads(v)
    PaintFoot(v, all, shown, names, count, working)
    -- Sorted by profit, the list is in its groups, each under its heading with its count, in the
    -- order the sort puts them (what has no price always last). Hidden, what loses money keeps its
    -- heading and count and its rows go. Sorted any other way, it's one list, everything in it.
    -- Makes money, ahead of what loses money, holds how many those are (`losses`) for its own switch.
    local entries = {}
    if s.key == "profit" then
        local sizes = {}
        for _, row in ipairs(shown) do
            local group = GroupOf(row)
            sizes[group] = (sizes[group] or 0) + 1
        end
        local last, lost
        for _, row in ipairs(shown) do
            local group = GroupOf(row)
            local hidden = group == "loses" and v.hide == true
            if group ~= last then
                last = group
                local entry = { group = group, count = sizes[group], hidden = hidden }
                if group == "makes" and not lost then entry.losses, entry.hidden = sizes.loses, v.hide == true end
                if group == "loses" then lost = true end
                entries[#entries + 1] = entry
            end
            if not hidden then entries[#entries + 1] = row end
        end
    else
        for i, row in ipairs(shown) do entries[i] = row end
    end
    if not stay then P.offset = 0 end
    P.entries = entries
    P.PaintList()
    P.empty:SetShown(#shown == 0)
    if #shown == 0 then
        P.empty:SetText(working and "Working out prices."
            or (#all == 0 and "Open each of your professions once and its recipes show here." or "Nothing matches."))
    end
    -- Last, as the rows coming in draw the page again.
    Later()
end

-- The rows on screen: only as many as fit are drawn, filled from where the
-- list is scrolled to (every recipe can be several hundred), with a thin bar
-- at the right showing where that is.
function P.PaintList()
    local entries = P.entries or {}
    P.offset = math.max(0, math.min(P.offset or 0, #entries - P.visible))
    for slot = 1, P.visible do
        local entry = entries[P.offset + slot]
        -- (A row is made for every place in use, a heading's too, so the rows run on unbroken from the first.)
        local r, g = entry and Row(slot) or P.rows[slot], P.groups[slot]
        if entry and entry.group then
            g = Group(slot)
            PaintGroup(g, entry)
            g:Show()
        elseif entry then
            PaintRow(r, entry)
            r:Show()
        end
        -- Whichever of the two this place isn't showing goes.
        if r and not (entry and not entry.group) then
            r.data = nil
            r:Hide()
        end
        if g and not (entry and entry.group) then g:Hide() end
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
    At(P.rule, "TOPLEFT", 0, -(LIST_TOP - 4))
    At(P.list, "TOPLEFT", 0, -LIST_TOP)
    At(P.empty, "TOPLEFT", 0, -(LIST_TOP + 16))
    P.list:SetHeight(P.listH - extra)
    P.visible = math.max(1, math.floor((P.listH - extra) / ROW_H))
    for i = P.visible + 1, #P.rows do P.rows[i]:Hide() end
    for i, g in pairs(P.groups) do if i > P.visible then g:Hide() end end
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
    for i = 1, #COLUMNS do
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

-- A tab picked: the recipes your characters know, or every recipe of their professions.
local function PickTab(key)
    View().all = key == "all"
    P.Paint()
end

local function Controls(page, width)
    -- The tabs at the right of the professions' buttons' first line, their middles level.
    P.tabs = Style.Tabs(page, { { "known", "Recipes you know" }, { "all", "All recipes" } }, PickTab)
    P.tabs:SetPoint("TOPRIGHT", page.heading, "BOTTOMLEFT", width, -(CHIPS_TOP - 2))
    -- The search box at the title's right, its foot level with the line under the title, and the
    -- title and its line kept short of it.
    P.search = Style.Field(page, SEARCH_W)
    P.search.well:SetPoint("TOPRIGHT", page.heading, "BOTTOMLEFT", width, -24)
    P.title:SetWidth(width - SEARCH_W - 24)
    P.sub:SetWidth(width - SEARCH_W - 24)
    P.sub:SetWordWrap(false)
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
    -- At the foot's left, one quiet line to this character's road to each profession's cap: a click opens the
    -- Professions page, lighter under the pointer, and closes this window, which would stand over it.
    local road = CreateFrame("Button", nil, page)
    road.text = Style.Text(road, 12, "muted")
    road.text:SetPoint("LEFT")
    road.text:SetText("Your leveling road is on the Professions page")
    road:SetSize(Style.Wide(road.text, 300), 20)
    road:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", 0, 0)
    road:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    road:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("muted")) end))
    road:SetScript("OnClick", Guard(function()
        if ns.Window.Close then ns.Window.Close("craftprofit") end
        ns.Window.Open("professions")
    end))
    P.road = road
    page.Refresh = function() P.Paint(nil, true) end
-- A window of its own beside the dashboard, as the Gear plan and the dungeon
-- guide have, and as big as the dashboard.
end, { width = 1000, height = 920 })
ns.CraftProfitPage = P
