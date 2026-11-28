-- The Gear plan, in a wide window of its own, laid out as its At 60 view is: a card with how
-- many slots can be better; a line a slot down the left, with its best upgrade near your level
-- for your spec, what it adds and where it's from, and what you wear under it; and at the right
-- where to go for those upgrades (Run next), or a picked slot's upgrades: where each comes from,
-- its level, what it adds, and a star to keep it on top. Over them, a row of chips shows only
-- the kinds of source you choose; under them, a box adds an item the plan doesn't list,
-- starred, in the slot it goes in. Weights, beside the spec buttons, opens the spec's stat
-- weights to change, or to fill from a Pawn scale.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window = ns.Style, ns.Compat, ns.Window

local WINDOW_W, WINDOW_H = 1240, 960
local OPT_H = 48               -- an upgrade's line in the picked slot's card
local GAIN_W = 156             -- room for what an upgrade adds ("+14 AP, +3 Sta")
local LEVEL_W = 36             -- an upgrade's level column
local FILTER_H = 34            -- the row of chips over the upgrades, and the room under it
local EMPTY_ALPHA = 0.6         -- the game's picture of an empty place, dimmed to read as empty
local RED = Style.Tint("red")
local GREEN = Style.Tint("green")
-- The game's check, before a standing or a rank a piece asks that you have (tinted green).
local CHECK = "Interface\\Buttons\\UI-CheckBox-Check"

-- A list of stats ("+24 Block Value, +13 Defense") set in its room: one that runs past it gives up its last
-- stats whole, so it never ends in a word cut short. The item's own tooltip has them all.
local function Fitted(text, stats, room)
    text:SetText(stats)
    while Style.Wide(text, #stats * 6) > room do
        local shorter = stats:match("^(.*), [^,]*$")
        if not shorter then return end
        stats = shorter
        text:SetText(stats)
    end
end

-- Through the plan's own (Gear.ItemInfo), which keeps a name once the game has given it: a name the
-- game let go read "..." till it was sent again. The game's own where the plan's isn't there.
local function ItemInfo(id)
    local G = ns.Gear
    if G and G.ItemInfo then return G.ItemInfo(id) end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name, link, quality, _, _, _, _, _, _, texture = get(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return name, link, quality, texture
end

local function Colored(name, quality)
    return ("|cff%s%s|r"):format(Style.Quality(quality), name or "...")
end

-- A piece's own tooltip, on its picture and name: the item (with the game's compare against
-- what you wear, and jsal.ui's lines), or what you wear there, alone. Nothing where there's no
-- piece.
local function PieceTip(hot)
    if not (hot.item or hot.equip) then return end
    GameTooltip:SetOwner(hot, "ANCHOR_RIGHT")
    if hot.item then
        GameTooltip:SetItemByID(hot.item)
        GameTooltip:Show()
        return
    end
    GameTooltip:SetInventoryItem("player", hot.equip)
    GameTooltip:Show()
    -- What you wear isn't compared with itself.
    for _, compare in ipairs({ ShoppingTooltip1 or false, ShoppingTooltip2 or false }) do
        if compare then compare:Hide() end
    end
end

-- A hot area's width: from where its line starts to the end of the name as written, no wider
-- than the name's column.
local function Reach(hot, from, text)
    local room = text:GetWidth() or 0
    local wide = text:GetStringWidth() or 0
    hot:SetWidth(from + math.max(0, room > 0 and math.min(wide, room) or wide))
end

-- The kinds of source chosen: none is all of them. Kept for every slot while you play; a reload
-- starts again from everything, so a filter you forgot never hides an upgrade.
local sourceOn = {}

-- Your level as the Gear plan reads it (Gear.Level: 60 while /jsal pretend 60 is on); the game's
-- where the plan's own file isn't loaded.
local function Level()
    local G = ns.Gear
    return G and G.Level and G.Level() or UnitLevel("player") or 1
end

-- The filter over a slot's upgrades: a chip for each kind of source the slot has (a dungeon, a
-- quest, a vendor...), each with how many, and "All". Click one to see only that kind, another to
-- add its kind, "All" for everything again. It paints a count too ("28 upgrades", or "3 of 28 upgrades"),
-- which the page hides where the heading has no room for it. It's a function of its own, apart from the page's,
-- to keep both under the game's limit on what one function may reach outside itself.
local function SourceFilter(list, listW, top, Repaint)
    local G = ns.Gear
    local F = { chips = {} }
    F.count = Style.Text(list, 12, "muted")
    F.count:SetPoint("TOPRIGHT", -14, 0)
    F.count:SetJustifyH("RIGHT")
    F.row = CreateFrame("Frame", nil, list)
    F.row:SetSize(listW - 28, FILTER_H - 8)
    F.row:SetPoint("TOPLEFT", 14, -top)
    local function Chip(key, word)
        local b = Style.Button(F.row, "", "tab", 60)
        b:SetHeight(FILTER_H - 8)
        b.key, b.word = key, word
        b.kindText = Style.Text(b, 12, "secondary", nil, true)
        b.kindText:SetPoint("LEFT", 6, 0)
        b.kindText:SetText(word)
        b.countText = Style.Text(b, 12, "muted")
        b.countText:SetPoint("RIGHT", -6, 0)
        b.countText:SetJustifyH("RIGHT")
        b:SetScript("OnClick", Guard(function(self)
            if self.key == "all" then
                for k in pairs(sourceOn) do sourceOn[k] = nil end
            else
                sourceOn[self.key] = not sourceOn[self.key] or nil
            end
            -- The list starts from its top again.
            F.moved = true
            Repaint()
        end))
        F.chips[#F.chips + 1] = b
    end
    Chip("all", "All")
    for _, kind in ipairs(G.SOURCE_KINDS) do Chip(kind.key, kind.label) end

    -- Paints the chips and the count for a slot's upgrades, and returns the ones that show.
    function F:Show(options)
        local shown, counts = G.BySource(options, sourceOn)
        local any = next(sourceOn) ~= nil
        local s = #options == 1 and "" or "s"
        self.count:SetText(#options == 0 and "" or #shown < #options and ("%d of %d upgrade%s"):format(#shown, #options, s)
            or ("%d upgrade%s"):format(#options, s))
        self.row:SetShown(#options > 0)
        local showing = {}
        for _, b in ipairs(self.chips) do
            local all = b.key == "all"
            local n = all and #options or counts[b.key] or 0
            local on = (all and not any) or (not all and sourceOn[b.key] == true)
            -- A kind the slot has none of gets no chip, unless it's chosen: then its chip is how
            -- you take it off again.
            local show = all or n > 0 or on
            b:SetShown(show)
            if show then
                b.countText:SetText(tostring(n))
                b:SetSelected(on)
                b.kindText:SetTextColor(Style.Color(on and "text" or "secondary"))
                b.countText:SetTextColor(Style.Color(on and "gold" or "muted"))
                showing[#showing + 1] = b
            end
        end
        -- Whole chips within the row. While they fit, as they are. A row a little too long closes
        -- up only by what it's over: off the gaps first (evenly, none under 3), then off the
        -- chips' insides (evenly, none under 4 a side), so it ends at the row's right edge. One
        -- that can't fit even then takes as many rows as it needs, as roomy as ever.
        local room = self.row:GetWidth() or 0
        local n = #showing
        local inner, natural = {}, 0
        for i, b in ipairs(showing) do
            inner[i] = Style.Wide(b.kindText, #b.word * 7) + 3 + Style.Wide(b.countText, 8)
            natural = natural + inner[i] + 12
        end
        natural = natural + 5 * math.max(0, n - 1)
        local gap, pad, wrap = 5, 6, false
        local over = natural - room
        if over > 0 then
            local fromGaps = math.min(over, 2 * math.max(0, n - 1))
            local fromPads = over - fromGaps
            if fromPads > 4 * n then
                wrap = true
            else
                if n > 1 then gap = 5 - fromGaps / (n - 1) end
                pad = 6 - fromPads / (2 * n)
            end
        end
        -- Each chip's edges on whole pixels: where it starts and ends worked out exactly, then each
        -- rounded, so the row still ends within half a pixel of where it should.
        local Round = function(v) return math.floor(v + 0.5) end
        local x, y, lines = 0, 0, 1
        for i, b in ipairs(showing) do
            local w = inner[i] + pad * 2
            if wrap and x > 0 and x + w > room then x, y, lines = 0, y - (FILTER_H - 4), lines + 1 end
            local left = Round(x)
            b:SetWidth(Round(x + w) - left)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", left, y)
            b.kindText:SetPoint("LEFT", Round(pad), 0)
            b.countText:SetPoint("RIGHT", -Round(pad), 0)
            x = x + w + gap
        end
        self.lines = lines
        self.row:SetHeight(FILTER_H - 8 + (lines - 1) * (FILTER_H - 4))
        return shown
    end
    return F
end

local MUTED = "|cff9a9688"
-- A slot's line where every better piece asks what you don't have, by what they lack
-- (Gear.OnlyOutOfReachBetter).
local LACKS = { standing = "Better needs reputation", rank = "Better needs a PvP rank",
                both = "Better needs reputation or a PvP rank", skill = "Better needs more profession skill",
                more = "Better needs more than you have yet" }
-- On a slot's line, from the left: what you wear's picture, a small arrow, the upgrade's picture
-- and its name.
local WORN_X, ARROW_X, UP_X, UP_NAME_X = 78, 110, 130, 164
-- At its right, from the line's right edge: what it adds (+N%) in a column that ends this far in, then a short
-- green bar just left of it, as long as the share is (a pixel a percent) and no longer than its column.
local LINE_GAIN_R, LINE_GAIN_W = 8, 52
local LINE_BAR_W = 44
-- Where the upgrade is from, in a column of its own whose right edge is this far from the line's.
local LINE_SOURCE_R = LINE_GAIN_R + LINE_GAIN_W + 6 + LINE_BAR_W + 10

-- Where an item comes from, in two parts: how it's got (crafted, a quest, who drops it), and
-- where or from whom. Profession gear says who can wear it, in red when you can't (yet). And
-- the level it needs, as its own column's text: red while it's above yours, nothing for
-- profession gear, "any" for an item that needs none, "?" for one whose level no source gives.
-- Last, the place in fewer words, for a row with no room for it whole (nil when there are none):
-- a craft of what only a raid drops names the raid alone ("Leatherworking · Molten Core"), and
-- profession gear keeps only who can wear it.
local function Where(o)
    local G = ns.Gear
    local source = G.Source(o)
    if o.needs then source = (source:gsub("^" .. o.needs.name .. " · ", "")) end
    local how, place = source:match("^(.-) · (.*)$")
    if not how then how, place = source, "" end
    -- No source on Wowhead's list: said, where the column stood empty.
    if how == "" and not o.needs then how, place = "|cff9a9688Not known yet|r", "Wowhead lists no source" end
    -- "Leatherworking · Crafted" reads better the other way up.
    if place:find("^Crafted") then how, place = "Crafted", how .. place:sub(8) end
    local short = place:gsub(" · needs (.-) drops", " · %1")
    if o.needs then
        local only = (G.HasSkill(o.needs) and "" or RED) .. ("%s %d only"):format(o.needs.name, o.needs.skill)
            .. (G.HasSkill(o.needs) and "" or "|r")
        short = place ~= "" and only or nil
        place = place ~= "" and (place .. ", " .. only) or only
    end
    local level = ""
    if not o.needs then
        level = o.noLevel and "?" or (o.req or 0) > 0 and ((o.soon and RED or "") .. o.req .. (o.soon and "|r" or "")) or "any"
    end
    return how, place, level, short ~= place and short or nil
end

-- Near your level's card at the top, taller than At 60's for its BIGGEST WINS. At the left how many slots can be
-- better, big in gold, "of N slots can be better", a pip a slot (lit for one that can be), and under them who it's
-- for and from what levels, in one muted line; at the right the three slots whose best upgrade adds the most.
local NEAR_HERO_H = 136
local WIN_TOP, WIN_H = 38, 28
local function NearHero(view, width, P)
    local card = CreateFrame("Frame", nil, view)
    card:SetSize(width, NEAR_HERO_H)
    card:SetPoint("TOPLEFT")
    Style.Box(card, 6, "well", "cardLine")
    Style.Edge(card, 6)
    -- The two halves, the right a little wider, as the card is drawn.
    local leftW = math.floor((width - 40 - 28) / 2.1)
    local rightX = 20 + leftW + 28
    local rightW = width - rightX - 20
    card.count = Style.Text(card, 26, "gold", nil, true)
    card.count:SetPoint("TOPLEFT", 22, -30)
    card.label = Style.Text(card, 15, "secondary")
    card.pips = {}
    for i = 1, P.PLACES do
        local t = card:CreateTexture(nil, "ARTWORK")
        t:SetSize(12, 12)
        t:SetPoint("TOPLEFT", 22 + (i - 1) * 16, -72)
        card.pips[i] = t
    end
    card.who = Style.Text(card, 12, "muted")
    card.who:SetPoint("TOPLEFT", 22, -96)
    card.who:SetJustifyH("LEFT")
    card.who:SetWordWrap(false)
    card.winsHead = Style.Text(card, 11, "gold", nil, true)
    card.winsHead:SetPoint("TOPLEFT", rightX, -18)
    card.winsHead:SetText("BIGGEST WINS")
    card.wins = {}
    for i = 1, 3 do
        local line = CreateFrame("Frame", nil, card)
        line:SetSize(rightW, WIN_H)
        line:SetPoint("TOPLEFT", rightX, -(WIN_TOP + (i - 1) * WIN_H))
        line.box = P.IconBox(line, 22)
        line.box:SetPoint("LEFT", 0, 0)
        line.name = Style.Text(line, 14, "text")
        line.name:SetPoint("LEFT", 32, 0)
        line.name:SetJustifyH("LEFT")
        line.name:SetWordWrap(false)
        line.sub = Style.Text(line, 12, "muted")
        line.sub:SetPoint("LEFT", line.name, "RIGHT", 10, 0)
        line.sub:SetJustifyH("LEFT")
        line.sub:SetWordWrap(false)
        line.pct = Style.Text(line, 13, "green", nil, true)
        line.pct:SetPoint("RIGHT", 0, 0)
        line.pct:SetJustifyH("RIGHT")
        -- The piece's own tooltip, on its picture and name.
        line.hot = Style.HotArea(line, PieceTip)
        line.hot:SetPoint("LEFT")
        line.hot:SetHeight(WIN_H)
        card.wins[i] = line
    end
    -- `better` of `slots` can be; with none, what the page is waiting on or that there's none.
    function card:Paint(better, slots, checking)
        self.count:SetText(better > 0 and better or "")
        self.label:ClearAllPoints()
        if better > 0 then
            self.label:SetPoint("BOTTOMLEFT", self.count, "BOTTOMRIGHT", 10, 3)
            self.label:SetText(("of %d slot%s can be better"):format(slots, slots == 1 and "" or "s"))
        else
            self.label:SetPoint("TOPLEFT", 22, -36)
            self.label:SetText(checking and "Checking the items near your level..." or "Nothing better near your level yet")
        end
        for i, t in ipairs(self.pips) do
            t:SetShown(i <= slots)
            t:SetColorTexture(Style.Color(i <= better and "gold" or "lineStrong"))
        end
    end
    -- Who it's for and from what levels, one line: it gives way whole from its end where it won't fit (`parts`,
    -- the first always kept); `mark` (your own weights) stays at its end.
    function card:Who(parts, mark)
        local n = #parts
        while true do
            local text = table.concat(parts, "", 1, n) .. (mark or "")
            self.who:SetText(text)
            if n <= 1 or Style.Wide(self.who, #text * 6) <= leftW then return end
            n = n - 1
        end
    end
    -- The biggest wins (`wins`, from Wins below): each upgrade's picture and name in its quality's colour, its slot
    -- and where it's from, and the +N% the slot's line shows. None: the half is empty.
    function card:Wins(wins)
        self.winsHead:SetShown(#wins > 0)
        for i, line in ipairs(self.wins) do
            local win = wins[i]
            line:SetShown(win ~= nil)
            if win then
                local top = win.top
                local name, _, quality, texture = ItemInfo(top.id)
                line.box.icon:SetTexture(texture or Compat.ItemIcon(top.id))
                line.name:SetText(Colored(name, quality or top.quality))
                line.pct:SetText(ns.Gear.ShareText(top.share) or "")
                line.hot.item = top.id
                local pctW = Style.Wide(line.pct, 40)
                line.name:SetWidth(0)
                local room = rightW - 32 - pctW - 16
                local named = Style.Wide(line.name, 150)
                if named > room then
                    line.name:SetWidth(math.max(1, room))
                    named = room
                end
                -- "<Slot> · <where>": the dungeon or zone, else the kind (Gear.ShortSource), else the slot alone;
                -- nothing where even that won't fit.
                local subRoom = room - named - 10
                local lead = win.label .. " \194\183 "
                line.sub:SetText(lead)
                ns.Gear.ShortSource(line.sub, top, subRoom - Style.Wide(line.sub, #lead * 6))
                local words = line.sub:GetText() or ""
                line.sub:SetText(words ~= "" and (lead .. words) or win.label)
                if Style.Wide(line.sub, #(line.sub:GetText() or "") * 6) > subRoom then line.sub:SetText("") end
                line.hot:SetWidth(32 + named)
            end
        end
    end
    return card
end

-- The three slots whose best upgrade adds the most, most first: each slot's upgrade as its line shows it
-- (Gear.Tops), with the same +N%. Only one with a share to say: with nothing worn that counts, no upgrade has
-- one, none is bigger than another, and the card lists none. A piece that is the best of two places (one ring
-- for both fingers) is listed once, by its slot's name without the number.
local function Wins(slotRows, plans, tops)
    local list, at = {}, {}
    for _, row in ipairs(slotRows) do
        local plan, top = plans[row.key], tops[row.key]
        if top and plan and not plan.twoHand and top.share and top.share > 0 then
            if at[top.id] then
                at[top.id].label = row.slot.label
            else
                at[top.id] = { top = top, label = row.label, equip = row.equip }
                list[#list + 1] = at[top.id]
            end
        end
    end
    table.sort(list, function(a, b)
        if a.top.share ~= b.top.share then return a.top.share > b.top.share end
        return a.equip < b.equip
    end)
    for i = #list, 4, -1 do list[i] = nil end
    return list
end

-- A slot's line, led by pictures: what you wear's picture (with its own tooltip), a small arrow,
-- the upgrade's picture and name (with the upgrade's tooltip), where it's from in a word or two,
-- and at the right a short green bar and what it adds. The whole source is on the right: where to
-- go, or the slot's upgrades once picked.
local function NearLineParts(lines)
    for _, r in ipairs(lines.rows) do
        r.worn = Style.HotArea(r, PieceTip)
        r.worn:SetSize(24, 24)
        r.worn:SetPoint("LEFT", WORN_X, 0)
        -- Its line alone: there is always a picture in it, the game's empty place where nothing is worn.
        Style.Lined(r.worn, "lineStrong")
        r.worn.icon = r.worn:CreateTexture(nil, "ARTWORK")
        r.worn.icon:SetPoint("TOPLEFT", 1, -1)
        r.worn.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        r.worn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.arrow = Style.Text(r, 13, "muted")
        r.arrow:SetPoint("LEFT", ARROW_X, 0)
        r.arrow:SetText("\226\134\146")
        r.box:ClearAllPoints()
        r.box:SetPoint("LEFT", UP_X, 0)
        r.gain:ClearAllPoints()
        r.gain:SetPoint("RIGHT", -LINE_GAIN_R, 0)
        r.gain:SetJustifyH("RIGHT")
        r.share = r:CreateTexture(nil, "ARTWORK")
        r.share:SetHeight(4)
        r.share:SetPoint("RIGHT", r.gain, "LEFT", -6, 0)
        r.share:SetColorTexture(Style.Color("green"))
        r.share:SetAlpha(0.7)
        r.share:Hide()
        -- A click anywhere on the line picks its slot; its light says so, with no mark of its own.
        r.picks:Hide()
        r.source = Style.Text(r, 12, "muted")
        r.source:SetPoint("RIGHT", -LINE_SOURCE_R, 0)
        r.source:SetJustifyH("RIGHT")
        r.source:SetWordWrap(false)
        r.hot:ClearAllPoints()
        r.hot:SetPoint("LEFT", UP_X, 0)
        -- The upgrade's tooltip covers its picture and its name as written.
        function r:Fit()
            local room = self.name:GetWidth() or 0
            local wide = self.name:GetStringWidth() or 0
            self.hot:SetWidth(UP_NAME_X - UP_X + math.max(0, room > 0 and math.min(wide, room) or wide))
        end
    end
end

-- Paints the slots' lines: what you wear and each slot's best upgrade (the most it adds), with
-- where it's from and what it adds; the chosen one lit. Gives how many can be better, of how many slots, and whether
-- any is still waiting on the game. `tops` and `taken` are each place's upgrade (Gear.Tops): a ring or trinket worn
-- only once is the upgrade of one place of a pair.
local function PaintNearLines(lines, slotRows, plans, chosen, P, tops, taken)
    local G = ns.Gear
    local better, slots, checking, counts = 0, 0, false, {}
    taken = taken or {}
    for i, r in ipairs(lines.rows) do
        local row = slotRows[i]
        r:SetShown(row ~= nil)
        if row then
            local plan = plans[row.key]
            local top = tops[row.key]
            local g = lines.GroupOf(row)
            counts[g] = counts[g] or { 0, 0 }
            local both = plan.twoHand or taken[row.key]
            if not both then
                slots = slots + 1
                counts[g][2] = counts[g][2] + 1
                if top then better, counts[g][1] = better + 1, counts[g][1] + 1 end
            end
            checking = checking or plan.waiting > 0
            r.pickable = true
            r:EnableMouse(true)
            local on = chosen == row.key
            r.lit:SetShown(on)
            r.bar:SetShown(on)
            r.slot:SetText(row.label:upper())
            r.slot:SetTextColor(Style.Color(on and "gold" or "muted"))
            r.item, r.equip, r.adds, r.lines = nil, nil, nil, nil
            r.gain:SetText("")
            r.share:Hide()
            -- What you wear: its picture, or the game's own picture of the empty place, dimmed,
            -- where nothing is; under a two-hander, the two-hander's, greyed.
            local worn = plan.worn
            local hand = plan.twoHand and GetInventoryItemTexture and GetInventoryItemTexture("player", 16)
            r.worn.item, r.worn.equip = nil, nil
            r.worn.icon:SetDesaturated(plan.twoHand and true or false)
            r.worn:SetAlpha(plan.twoHand and 0.4 or 1)
            r.worn.icon:SetAlpha(1)
            if hand then
                r.worn.icon:SetTexture(hand)
                r.worn.equip = 16
            elseif worn.link and not plan.twoHand then
                local _, _, _, texture = ItemInfo(tonumber(worn.link:match("item:(%d+)")))
                r.worn.icon:SetTexture(texture or (GetInventoryItemTexture and GetInventoryItemTexture("player", worn.equip)))
                r.worn.equip = worn.equip
            else
                local empty = G.EmptyPicture(row.slot, row.equip)
                if empty then
                    r.worn.icon:SetTexture(empty)
                    r.worn.icon:SetAlpha(EMPTY_ALPHA)
                else
                    r.worn.icon:SetColorTexture(Style.Color("window"))
                end
            end
            local up = top and not plan.twoHand
            r.arrow:SetShown(up and true or false)
            r.box:SetShown(up and true or false)
            r.name:ClearAllPoints()
            r.name:SetPoint("LEFT", up and UP_NAME_X or (WORN_X + 36), 0)
            -- The name's room: up to the column of what it adds.
            local room = P.LEFT_W - LINE_GAIN_R - LINE_GAIN_W - 6 - LINE_BAR_W - 10 - (up and UP_NAME_X or (WORN_X + 36))
            if up then
                local name, _, quality, texture = ItemInfo(top.id)
                r.box.icon:SetTexture(texture or Compat.ItemIcon(top.id))
                r.name:SetText(Colored(name, quality or top.quality))
                r.gain:SetText(G.ShareText(top.share) or "")
                -- The bar reads as the share it is: a pixel a percent, held to its column.
                if top.share and top.share > 0 then
                    r.share:SetWidth(math.max(1, math.min(LINE_BAR_W, top.share * 100)))
                    r.share:Show()
                end
                r.item, r.adds = top.id, top.gains
            elseif both then
                r.name:SetText(MUTED .. "Taken by your two-hander|r")
            else
                -- A level 60's every better piece is one only raids drop (Gear.Top leaves those out):
                -- it says so, not that nothing is better.
                -- So does a slot whose every better piece asks a standing or a PvP rank you don't have, at
                -- any level, where its words fit the line whole; else it reads "Nothing better yet".
                local raidsOnly = Level() >= 60 and G.OnlyRaidsBetter(plan)
                local lacks = plan.waiting == 0 and not raidsOnly and G.OnlyOutOfReachBetter
                    and LACKS[G.OnlyOutOfReachBetter(plan) or ""]
                r.name:SetText(MUTED .. (plan.waiting > 0 and "Checking..."
                    or raidsOnly and "Better only in raids" or lacks or "Nothing better yet") .. "|r")
                r.name:SetWidth(0)
                if lacks and Style.Wide(r.name, #lacks * 6.5) > room then r.name:SetText(MUTED .. "Nothing better yet|r") end
            end
            -- The name as wide as it's written, up to the column of what it adds.
            r.name:SetWidth(0)
            r.name:SetWidth(math.min(Style.Wide(r.name, 200), room))
            -- Its source between the name and what it adds; the name keeps its room, and the
            -- source gives way whole: to its kind, else nothing.
            r.source:SetText("")
            if up then G.ShortSource(r.source, top, P.LEFT_W - LINE_SOURCE_R - (UP_NAME_X + (r.name:GetWidth() or 0) + 12)) end
            r:Fit()
        end
    end
    lines:Arrange(slotRows, function(g)
        local c = counts[g] or { 0, 0 }
        return ("%d of %d have an upgrade"):format(c[1], c[2])
    end)
    return better, slots, checking
end

-- Where to get them, for Near your level: each slot's best upgrade (`tops`, Gear.Tops), in the shape At 60's
-- rows are, and their runs. The page passes the tops it has worked out for its paint; Home's card, which has
-- none, gets them worked out here.
local function NearRuns(slotRows, plans, tops)
    local Goal = ns.GearGoal
    tops = tops or ns.Gear.Tops(slotRows, plans)
    local rows = {}
    for _, row in ipairs(slotRows) do
        local plan = plans[row.key]
        local top = plan and not plan.twoHand and tops[row.key]
        if top then
            rows[#rows + 1] = { label = row.label, slot = row.slot, equip = row.equip,
                                goal = { id = top.id, e = top }, gains = top.gains, share = top.share }
        end
    end
    local runs, other, unknown = Goal.Runs(rows, Goal.BEFORE)
    return { rows = rows, runs = runs, other = other, unknown = unknown, slots = #rows, done = 0 }
end
-- Home's Run next card reads the same: Run next for the plans given, by the lines below.
ns.Gear.NearRuns = NearRuns

-- A line for every place an item goes: both rings and both trinkets get their own, numbered, as the
-- character pane shows them. { slot, equip, key, label } each; the page's lines and Home's Run next.
function ns.Gear.PlaceRows()
    local rows = {}
    for _, s in ipairs(ns.Gear.SLOTS) do
        for n, equip in ipairs(s.equip) do
            local pair = #s.equip > 1
            rows[#rows + 1] = { slot = s, equip = equip, key = pair and (s.key .. n) or s.key,
                                label = pair and ("%s %d"):format(s.label, n) or s.label }
        end
    end
    return rows
end

Window.Page("gear", function(page)
    local G = ns.Gear
    local width, height = page.contentWidth or Window.contentWidth, page.contentHeight or Window.contentHeight
    -- The slot picked, by its line's key; none shows Run next.
    local chosen
    local Paint, Settle
    -- What belongs to this view alone hangs on a frame of its own, so the goal for the last
    -- level (Gear\GoalPage.lua) can take its place. The spec and its weights are for both.
    page.near = CreateFrame("Frame", nil, page)
    page.near:SetAllPoints(page)

    -- The spec, which picks the stat weights, at the top right; who it's for is on the card.
    local specButtons = {}
    for i = 3, 1, -1 do
        local b = Style.Button(page, "", "tab", 124)
        b:SetHeight(26)
        b:SetPoint("TOPRIGHT", page.heading, "BOTTOMLEFT", width - (3 - i) * 128, -8)
        b:SetScript("OnClick", Guard(function()
            Settle()
            -- At 60's sets menu, if it's open, shuts at the click: it holds the last spec's sets.
            if page.CloseSets then page.CloseSets() end
            G.SetSpec(i)
            -- The spec picks the set at 60 too: the dashboard's page, if it's open, follows.
            if Window.Refresh then Window.Refresh() else Paint() end
        end))
        specButtons[i] = b
    end

    -----------------------------------------------------------------
    -- The weights: each stat the spec values, as a number to change (a
    -- changed one in gold) or a cross to remove it; a stat to add; a box
    -- to paste a Pawn scale into; and Reset.
    -----------------------------------------------------------------
    local WEIGHTS_W, WROW_H = 340, 28
    local weightsButton = Style.Button(page, "Weights", "tab", 100)
    weightsButton:SetHeight(26)
    weightsButton:SetPoint("RIGHT", specButtons[1], "LEFT", -8, 0)
    local panel = CreateFrame("Frame", nil, page)
    panel:SetWidth(WEIGHTS_W)
    panel:SetPoint("TOPRIGHT", specButtons[3], "BOTTOMRIGHT", 0, -6)
    panel:SetFrameStrata("DIALOG")
    panel:EnableMouse(true)
    Style.Lined(panel, "lineStrong", "window")
    Style.Shadow(panel, 12)
    panel:Hide()
    local panelTitle = Style.Text(panel, 13, "gold", nil, true)
    panelTitle:SetPoint("TOPLEFT", 14, -12)
    local panelHint = Style.Text(panel, 12, "muted")
    panelHint:SetPoint("TOPRIGHT", -14, -13)
    panelHint:SetText("higher counts more")
    local weightRows = {}
    local PaintWeights
    -- A weight box with the cursor in it takes what's typed before its row is given another
    -- stat, or another spec's. Left open, it kept the typed number and saved it later under
    -- whatever the row had become: 2 typed for Agility, another spec clicked, Enter pressed,
    -- and that spec's stat was 2.
    Settle = function()
        for _, r in ipairs(weightRows) do
            if r.field:HasFocus() then r.field:ClearFocus() end
        end
    end
    local function Number(v)
        local text = ("%.2f"):format(v or 0):gsub("0+$", ""):gsub("%.$", "")
        return text
    end
    local function WeightRow(i)
        if weightRows[i] then return weightRows[i] end
        local r = CreateFrame("Frame", nil, panel)
        r:SetSize(WEIGHTS_W - 28, WROW_H)
        Style.Rule(r, "BOTTOM", "line")
        r.label = Style.Text(r, 13, "text")
        r.label:SetPoint("LEFT", 0, 0)
        r.field = Style.Field(r, 70)
        r.field.well:SetPoint("RIGHT", -26, 0)
        r.remove = Style.CloseButton(r, 22, function()
            -- The stat this row has now: settling a box can move the rows.
            local key = r.key
            Settle()
            if key then
                G.RemoveWeight(G.Spec(), key)
                Paint()
                PaintWeights()
            end
        end)
        r.remove:SetPoint("RIGHT", 2, 0)
        r.field.well:SetHeight(22)
        r.field:SetJustifyH("RIGHT")
        local function Save(self)
            local v = tonumber(self:GetText())
            if v and r.key and math.abs(v - (r.value or 0)) > 0.0001 then
                G.SetWeight(G.Spec(), r.key, v)
                Paint()
            end
            PaintWeights()
        end
        r.field:SetScript("OnEnterPressed", Guard(function(self) self:ClearFocus() end))
        r.field:SetScript("OnEditFocusLost", Guard(Save))
        weightRows[i] = r
        return r
    end
    local pawn = Style.Field(panel, WEIGHTS_W - 28 - 76 - 8)
    pawn:SetMaxLetters(0)
    pawn.hint = Style.Text(pawn.well, 12, "muted")
    pawn.hint:SetPoint("LEFT", 8, 0)
    pawn.hint:SetText("Paste a Pawn scale")
    pawn:SetScript("OnTextChanged", Guard(function(self) pawn.hint:SetShown(self:GetText() == "" and not self:HasFocus()) end))
    pawn:SetScript("OnEditFocusGained", Guard(function() pawn.hint:Hide() end))
    pawn:SetScript("OnEditFocusLost", Guard(function(self) pawn.hint:SetShown(self:GetText() == "") end))
    local importButton = Style.Button(panel, "Use it", "plain", 76)
    importButton:SetHeight(26)
    importButton:SetPoint("LEFT", pawn.well, "RIGHT", 8, 0)
    local resetButton = Style.Button(panel, "Reset to WoWSims", "plain", 150)
    resetButton:SetHeight(26)
    local weightsSaid = Style.Text(panel, 12, "gold")
    weightsSaid:SetWidth(WEIGHTS_W - 28)
    weightsSaid:SetJustifyH("LEFT")
    -- Add a stat: a menu of the ones not listed; the new row waits at 0
    -- with the cursor in it.
    local addStat = Style.Button(panel, "Add a stat", "plain", 130)
    addStat:SetHeight(26)
    local focusKey
    addStat:SetScript("OnClick", Guard(function(self)
        local spec, items = G.Spec(), {}
        local function Offer(key, label)
            if not G.WeightShown(spec, key) then
                items[#items + 1] = { label, nil, function()
                    Settle()
                    G.AddWeight(spec, key)
                    focusKey = key
                    Paint()
                    PaintWeights()
                end }
            end
        end
        for _, s in ipairs(G.WEIGHT_STATS) do Offer(s[1], s[2]) end
        for _, d in ipairs(G.WEIGHT_DPS) do Offer(d[1], d[2]) end
        if #items == 0 then
            weightsSaid:SetText("Every stat is listed already.")
        elseif ns.Launcher and ns.Launcher.ShowMenu then
            ns.Launcher.ShowMenu(self, items)
        end
    end))
    local function Import()
        Settle()
        local ok, message = G.ImportPawn(G.Spec(), pawn:GetText())
        weightsSaid:SetText(message or "")
        if ok then
            pawn:SetText("")
            pawn:ClearFocus()
            Paint()
        end
        PaintWeights()
    end
    importButton:SetScript("OnClick", Guard(Import))
    pawn:SetScript("OnEnterPressed", Guard(Import))
    resetButton:SetScript("OnClick", Guard(function()
        Settle()
        G.ResetWeights(G.Spec())
        weightsSaid:SetText("Back to WoWSims' weights.")
        Paint()
        PaintWeights()
    end))
    PaintWeights = function()
        if not panel:IsShown() then return end
        local spec = G.Spec()
        local trees = G.Trees()
        panelTitle:SetText(trees[spec].name .. " weights")
        local base = G.BaseWeights(spec) or { stats = {}, dps = {} }
        local now = G.Weights(spec) or { stats = {}, dps = {} }
        -- Every stat the spec values, by WoWSims or by you.
        local list = {}
        for _, s in ipairs(G.WEIGHT_STATS) do
            if G.WeightShown(spec, s[1]) then
                list[#list + 1] = { key = s[1], label = s[2], value = now.stats[s[1]] or 0, base = base.stats[s[1]] or 0 }
            end
        end
        for _, d in ipairs(G.WEIGHT_DPS) do
            if G.WeightShown(spec, d[1]) then
                list[#list + 1] = { key = d[1], label = d[2], value = now.dps[d[1]] or 0, base = base.dps[d[1]] or 0 }
            end
        end
        for i, e in ipairs(list) do
            local r = WeightRow(i)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 14, -(38 + (i - 1) * WROW_H))
            r.key, r.value = e.key, e.value
            local changed = math.abs(e.value - e.base) > 0.0001
            r.label:SetText(e.label .. (changed and " |cffe3b04b· yours|r" or ""))
            if not r.field:HasFocus() then r.field:SetText(Number(e.value)) end
            r.field:SetTextColor(Style.Color(changed and "gold" or "text"))
            r:Show()
            if focusKey == e.key then
                focusKey = nil
                r.field:SetFocus()
                r.field:HighlightText()
            end
        end
        for i = #list + 1, #weightRows do weightRows[i]:Hide() end
        local y = 38 + #list * WROW_H + 12
        pawn.well:ClearAllPoints()
        pawn.well:SetPoint("TOPLEFT", 14, -y)
        addStat:ClearAllPoints()
        addStat:SetPoint("TOPLEFT", 14, -(y + 34))
        resetButton:ClearAllPoints()
        resetButton:SetPoint("TOPRIGHT", -14, -(y + 34))
        weightsSaid:ClearAllPoints()
        weightsSaid:SetPoint("TOPLEFT", 14, -(y + 70))
        panel:SetHeight(y + 70 + 26)
    end
    weightsButton:SetScript("OnClick", Guard(function()
        panel:SetShown(not panel:IsShown())
        weightsSaid:SetText("")
        PaintWeights()
    end))
    page:HookScript("OnHide", Guard(function() panel:Hide() end))

    -----------------------------------------------------------------
    -- Near your level, laid out as At 60 is, with its pieces (Gear\GoalPage.lua): a card with
    -- how many slots can be better and a pip a slot; a line a slot down the left under ARMOR,
    -- JEWELRY and WEAPONS, its best upgrade with what it adds and where it's from, what you
    -- wear under it, and how many upgrades it has. At the right, with no slot picked, where to
    -- go for those upgrades (Run next); with one picked, all its upgrades.
    -----------------------------------------------------------------
    local P = G.GoalParts
    local view = CreateFrame("Frame", nil, page.near)
    view:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -P.TOP)
    view:SetSize(width, height - P.TOP)
    local hero = NearHero(view, width, P)
    local bodyH = height - P.TOP - NEAR_HERO_H - P.HERO_GAP - P.FOOT
    local rowH = math.max(28, math.min(38, math.floor((bodyH - 3 * P.HEAD_H) / P.PLACES)))
    -- A line for every place an item goes (Gear.PlaceRows).
    local slotRows, byKey, firstRow = G.PlaceRows(), {}, {}
    for _, row in ipairs(slotRows) do
        byKey[row.key] = row
        firstRow[row.slot.key] = firstRow[row.slot.key] or row.key
    end
    -- A click on a line picks its slot; on the picked one, back to Run next.
    local lines = P.SlotList(view, rowH, function(i)
        local key = slotRows[i] and slotRows[i].key
        chosen = chosen ~= key and key or nil
        Paint()
    end, true)
    -- Under Near's own card, taller than At 60's.
    lines:ClearAllPoints()
    lines:SetPoint("TOPLEFT", 0, -(NEAR_HERO_H + P.HERO_GAP))
    NearLineParts(lines)
    local rightW = width - P.LEFT_W - P.COL_GAP
    local runs = P.NearWhere(view, rightW, bodyH, NEAR_HERO_H + P.HERO_GAP)

    -- The picked slot: its heading with the way back, the chips that choose which kinds of
    -- source show, its upgrades in a card that scrolls, and the box to add one.
    local list = CreateFrame("Frame", nil, view)
    list:SetSize(rightW, bodyH)
    list:SetPoint("TOPLEFT", P.LEFT_W + P.COL_GAP, -(NEAR_HERO_H + P.HERO_GAP))
    local listHead = Style.Section(list, rightW)
    listHead:SetPoint("TOPLEFT")
    local back = P.Words(list, "\226\128\185 BACK", function() chosen = nil Paint() end)
    back:SetPoint("RIGHT", listHead, "RIGHT", 0, 0)
    local filter = SourceFilter(list, rightW + 28, P.HEAD_H + 4, function() Paint() end)
    filter.row:ClearAllPoints()
    filter.row:SetPoint("TOPLEFT", 0, -(P.HEAD_H + 4))
    filter.count:Hide()
    local LIST_TOP, NOTE_H, ADD_H = P.HEAD_H + 4 + FILTER_H, 24, 48
    local card = CreateFrame("Frame", nil, list)
    card:SetPoint("TOPLEFT", 0, -LIST_TOP)
    card:SetSize(rightW, bodyH - LIST_TOP - NOTE_H)
    Style.Box(card, 6, "well", "cardLine")
    local viewH = bodyH - LIST_TOP - NOTE_H - ADD_H
    local VIEW_H = viewH
    local scroll, optList = Style.Scroller(card, rightW, viewH, nil, 0, OPT_H)
    scroll:SetPoint("TOPLEFT", 0, 0)
    local empty = Style.Text(card, 13, "muted")
    empty:SetPoint("TOPLEFT", 14, -14)
    empty:SetWidth(rightW - 28)
    empty:SetJustifyH("LEFT")
    local order = Style.Text(list, 12, "muted")
    order:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -6)
    -- One line under the card: the shorter words where the longer would run past it.
    order:SetText("Best for you first, then starred, then in your bags, then the rest by how much better.")
    if Style.Wide(order, 0) > rightW then order:SetText("Best for you first, then starred, then in your bags, then by how much better.") end

    -- The rows that draw the upgrades in view. The list keeps its full height, so it scrolls as far
    -- and its bar stands where it would, but only the upgrades in view have a row: a row stands in
    -- for one upgrade at a time and is filled again for another as the list scrolls (FillInView).
    -- `POOL` is the most the view can show, with a part of a row at each end.
    local rows = {}
    -- A paint was left out while the plan was made again (a star's): the list goes to the top with it.
    local starMoved
    -- A star throws every place's plan away, and they're made again a few a frame (Fill). Till they're
    -- all back (`starring`), each line, the count above and where to go show the place's last plan
    -- (`readings`), not "Checking...": every line read "Checking..." for a frame or two, and the count
    -- ran through other numbers as the plans came back. A place never read still says "Checking...".
    -- Kept for one level (`readingsLevel`): /jsal pretend 60, or off, is another level's plans, and a
    -- line not made for it yet says "Checking...", not the last level's upgrade.
    local starring, readings, readingsLevel = false, {}, nil
    local POOL = math.ceil(VIEW_H / OPT_H) + 1
    -- An upgrade: its picture, its name with its tag beside it (best for you, wear it now), how
    -- it's got and where under it, the level it needs, what it adds, and a star.
    local function Row(i)
        if rows[i] then return rows[i] end
        local w = rightW - 12
        local r = CreateFrame("Frame", nil, optList)
        r:SetSize(w, OPT_H)
        r.rule = Style.Rule(r, "TOP", "line")
        r.box = P.IconBox(r, 30)
        r.box:SetPoint("LEFT", 12, 0)
        r.icon = r.box.icon
        -- A star keeps an upgrade on top: the game's own yellow star (the raid marker), grey
        -- until starred, in a box that reads as a button.
        r.star = CreateFrame("Button", nil, r)
        r.star:SetSize(26, 26)
        r.star:SetPoint("RIGHT", -10, 0)
        r.star.edges = Style.Border(r.star, "lineStrong")
        r.star.tex = r.star:CreateTexture(nil, "ARTWORK")
        r.star.tex:SetSize(16, 16)
        r.star.tex:SetPoint("CENTER")
        r.star.tex:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
        r.star:SetScript("OnClick", Guard(function(self)
            starring = true
            G.ToggleStar(self:GetParent().item)
            Paint()
        end))
        r.star:SetScript("OnEnter", Guard(function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.on and "Starred" or "Star it")
            GameTooltip:AddLine(self.on and "Click to take the star off."
                or "Keeps it on top here, and marks it wherever it turns up.", 1, 1, 1, true)
            GameTooltip:Show()
        end))
        r.star:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        -- What it adds over what you wear, beside the star: how much better it is as a share of
        -- all you wear over the stats it adds; the stats alone where there's no share to say.
        -- Both stop short of the level column (cut with an ellipsis when too long to fit), so a long line
        -- never runs under the level.
        r.gain = Style.Text(r, 13, "green", nil, true)
        r.gain:SetJustifyH("RIGHT")
        r.gain:SetWidth(GAIN_W - 6)
        r.gain:SetWordWrap(false)
        r.adds = Style.Text(r, 11, "muted")
        r.adds:SetWidth(GAIN_W - 6)
        r.adds:SetWordWrap(false)
        r.adds:SetPoint("TOPRIGHT", r.gain, "BOTTOMRIGHT", 0, -3)
        r.adds:SetJustifyH("RIGHT")
        function r:Adds(share, stats)
            local both = share ~= nil and stats ~= ""
            if share then self.gain:SetText(share) else Fitted(self.gain, stats, GAIN_W - 6) end
            Fitted(self.adds, both and stats or "", GAIN_W - 6)
            self.gain:ClearAllPoints()
            self.gain:SetPoint("RIGHT", self.star, "LEFT", -12, both and 8 or 0)
        end
        r:Adds(nil, "")
        -- The level it needs, in a column, red while it's above yours.
        r.level = Style.Text(r, 13, "secondary")
        r.level:SetPoint("RIGHT", -(48 + GAIN_W), 0)
        r.level:SetJustifyH("RIGHT")
        local textW = w - 52 - (48 + GAIN_W) - LEVEL_W - 8
        r.name = Style.Text(r, 14, "text")
        r.name:SetPoint("TOPLEFT", 52, -8)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        -- The best upgrade (the most it adds) is tagged beside its name, in gold.
        r.best = Style.Tag(r, "best for you", "gold", true)
        r.best:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
        r.best:Hide()
        -- A piece in your bags that's better but isn't the best says so, quietly, in the same
        -- place: put it on while you go for the best.
        r.wear = Style.Tag(r, "wear it now", "green", true)
        r.wear:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
        r.wear:Hide()
        -- Where it's from, under its name: how it's got, then where or from whom.
        r.how = Style.Text(r, 12, "secondary")
        r.how:SetPoint("TOPLEFT", 52, -28)
        r.how:SetWordWrap(false)
        r.dot = Style.Text(r, 12, "muted")
        r.dot:SetPoint("LEFT", r.how, "RIGHT", 4, 0)
        r.dot:SetText("·")
        r.where = Style.Text(r, 12, "muted")
        r.where:SetPoint("LEFT", r.dot, "RIGHT", 4, 0)
        r.where:SetJustifyH("LEFT")
        r.where:SetWordWrap(false)
        r.tick = r:CreateTexture(nil, "OVERLAY")
        r.tick:SetTexture(CHECK)
        r.tick:SetSize(14, 14)
        r.tick:SetDesaturated(true)
        r.tick:SetVertexColor(Style.Color("green"))
        r.tick:SetPoint("LEFT", r.dot, "RIGHT", 3, 0)
        r.tick:Hide()
        -- `tagged`: "best", "wear" or nil. The name as wide as it's written, up to its room
        -- beside the tag; the place after how it's got (`place`) has what's left: whole where it
        -- fits, else in fewer words (`short`), cut with an ellipsis where even those run past. It's
        -- never hidden, so a craft always says which profession makes it. What a piece asks (`must`)
        -- is said whatever the room, cut if it has to be; one you have (`ticked`) has the check before it.
        function r:Named(tagged)
            self.best:SetShown(tagged == "best")
            self.wear:SetShown(tagged == "wear")
            local tag = tagged == "best" and self.best or tagged == "wear" and self.wear or nil
            self.name:SetWidth(0)
            self.name:SetWidth(math.min(Style.Wide(self.name, 200), textW - (tag and ((tag.wide or 80) + 8) or 0)))
            self.how:SetWidth(0)
            self.how:SetWidth(math.min(Style.Wide(self.how, 80), textW))
            local room = textW - self.how:GetWidth() - 16 - (self.ticked and 17 or 0)
            local place = self.place or ""
            self.where:SetText(place)
            if self.short and not self.must and Style.Wide(self.where, #place * 6.5) > room then
                self.where:SetText(self.short)
            end
            self.dot:SetShown(place ~= "")
            self.where:SetShown(place ~= "")
            self.where:SetWidth(math.max(1, room))
            self.tick:SetShown(self.ticked and self.dot:IsShown() or false)
            self.where:ClearAllPoints()
            self.where:SetPoint("LEFT", self.dot, "RIGHT", self.tick:IsShown() and 21 or 4, 0)
        end
        -- The piece's tooltip on its picture and name only; the star has its own.
        r.hot = Style.HotArea(r, PieceTip)
        r.hot:SetPoint("LEFT")
        r.hot:SetHeight(OPT_H)
        r.hotFrom = 52
        rows[i] = r
        return r
    end

    -- The upgrades listed, in order, with the slot's best, and which paint listed them: a row that
    -- shows its place's upgrade from this paint is left as it is.
    local listed, listedTop, listing = {}, nil, 0
    -- Row `r` shows upgrade `o`, the `i`th of the list, in its place.
    local function FillRow(r, i, o)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -((i - 1) * OPT_H))
        r.rule:SetShown(i > 1)
        r.item = o.id
        local name, _, quality, texture = ItemInfo(o.id)
        r.icon:SetTexture(texture or Compat.ItemIcon(o.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
        -- One that asks a standing or a PvP rank you don't have is greyed: its picture, its name, its gain.
        r.icon:SetDesaturated(o.unmet and true or false)
        r.box:SetAlpha(o.unmet and 0.5 or 1)
        r.name:SetText(o.unmet and (MUTED .. (name or "...") .. "|r") or Colored(name, quality or o.quality))
        r.gain:SetTextColor(Style.Color(o.unmet and "secondary" or "green"))
        local how, place, needs, short = Where(o)
        -- What it asks, where where it's from would be: green with a check when you have it ("Honored
        -- with Silverwing Sentinels"), red when you don't ("PvP rank Master Sergeant"); a profession's skill
        -- you're short of, plainly ("needs Engineering 300").
        if o.need then
            local words = (o.needKind == "skill" and "needs " or "") .. o.need
            place = o.needMet and (GREEN .. words .. "|r") or (RED .. words .. "|r")
        end
        r.must, r.ticked = o.need ~= nil, (o.need ~= nil and o.needMet) and true or false
        r.how:SetText(how)
        r.place, r.short = place, not r.must and short or nil
        r.level:SetText(needs)
        -- The gold tag is the plan's best upgrade, the most it adds, which the chips may have
        -- hidden; after it, a piece you starred or carry comes first whatever it scores. One you
        -- carry that's better and isn't that one says to wear it now; a star says the rest.
        r:Named((o == listedTop and "best") or ((o.held and o.better and not o.starred) and "wear") or nil)
        r.hot.item, r.hot.equip = o.id, nil
        Reach(r.hot, r.hotFrom, r.name)
        if o.unloaded then
            -- Not in from the game yet, or in with no stats the game lists: nothing to weigh it by. What
            -- it does is said where the game's tables pin it down ("on-use", "proc"); else one with no
            -- stats says nothing, and one given up on (the game never sent it, kept for its star) says
            -- so, rather than "checking..." for good.
            local kind = G.EffectKind and G.EffectKind(o.id)
            local why = (kind == "use" and "on-use") or (kind == "proc" and "proc")
                or (o.noStats and "") or (o.gaveUp and "not sent by the game") or "checking..."
            r:Adds(nil, why ~= "" and (MUTED .. why .. "|r") or "")
        elseif o.better == false or o.outgrown then
            -- Not better (one you added or carry), or a star you've outgrown: said, with what you'd gain and lose.
            local changes = {}
            if o.gains and o.gains ~= "" then changes[#changes + 1] = o.gains end
            if o.losses and o.losses ~= "" then changes[#changes + 1] = o.losses end
            r:Adds((o.outgrown and (RED .. "outgrown") or "|cff9a9688worse than yours") .. "|r", table.concat(changes, ", "))
        else
            r:Adds(G.ShareText(o.share), o.gains or "")
        end
        r.star:Show()
        r.star.tex:SetDesaturated(not o.starred)
        r.star.on = o.starred
        r.star.tex:SetAlpha(o.starred and 1 or 0.6)
        Style.SetBorder(r.star.edges, o.starred and "gold" or "lineStrong")
        r:Show()
        r.at, r.listing = i, listing
    end
    -- The upgrades the view shows where the list stands, each in the row its place comes round to
    -- (places POOL apart share one), so a turn of the wheel fills only the row coming into view;
    -- rows out of view are hidden.
    local function FillInView()
        local at = scroll:GetVerticalScroll() or 0
        local first = math.max(1, math.floor(at / OPT_H) + 1)
        local last = math.min(#listed, math.ceil((at + viewH) / OPT_H))
        for i = first, last do
            local r = Row((i - 1) % POOL + 1)
            if r.at ~= i or r.listing ~= listing then FillRow(r, i, listed[i]) end
        end
        for _, r in ipairs(rows) do
            if r.at and (r.at < first or r.at > last) then
                r:Hide()
                r.at = nil
            end
        end
    end
    -- However the list moves (the wheel, a paint, its range changing), the bar is placed and the
    -- rows in view filled.
    local PlaceBar = scroll.Place
    function scroll:Place()
        PlaceBar(self)
        if list:IsShown() then FillInView() end
    end

    -- Adding an item the plan doesn't list: its ID, a shift-clicked link or its Wowhead
    -- address. One the game hasn't loaded yet is tried again when it arrives.
    local box = Style.Field(card, rightW - 28 - 70 - 8)
    box.well:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 14, 10)
    box.hint = Style.Text(box.well, 12, "muted")
    box.hint:SetPoint("LEFT", 8, 0)
    box.hint:SetText("Add an item: its ID, a link or a Wowhead URL")
    box:SetScript("OnTextChanged", Guard(function(self) box.hint:SetShown(self:GetText() == "" and not self:HasFocus()) end))
    box:SetScript("OnEditFocusGained", Guard(function() box.hint:Hide() end))
    box:SetScript("OnEditFocusLost", Guard(function(self) box.hint:SetShown(self:GetText() == "") end))
    local addButton = Style.Button(card, "Add", "plain", 70)
    addButton:SetHeight(26)
    addButton:SetPoint("LEFT", box.well, "RIGHT", 8, 0)
    -- What adding said, in the note's place under the card.
    local said = Style.Text(list, 12, "gold")
    said:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -6)
    said:SetWidth(rightW)
    said:SetJustifyH("LEFT")
    said:SetWordWrap(false)
    local pending
    local function Add()
        local message, ok, slot = G.Add(box:GetText())
        if message == "waiting" then
            pending = box:GetText()
            said:SetText("Looking that item up...")
            order:Hide()
            return
        end
        pending = nil
        said:SetText(message)
        order:SetShown(message == nil or message == "")
        if ok then
            box:SetText("")
            box:ClearFocus()
            chosen = firstRow[slot.key]
            -- Added and starred: painted again with the lines kept, in the same frame as the add's own paint.
            starring = true
            Paint()
        end
    end
    addButton:SetScript("OnClick", Guard(Add))
    box:SetScript("OnEnterPressed", Guard(Add))
    page.AddBox = box
    -- Shift-clicking an item while the box has the cursor puts its link there.
    Style.TakesLinks(box, ns.Gear)

    -- The page's small print, read on a hover at its foot: where the items come from, and that
    -- the stat weights are estimates.
    local about = Style.About(page.near, "Items and sources are from Wowhead Forever and what you and your guild have seen; they're incomplete past level 30.\n"
        .. "Stat weights are estimates from WoWSims' Forever sims at level 60: a guide, not the last word. Change them under Weights.")
    about:SetPoint("BOTTOMRIGHT", page, "BOTTOMLEFT", width, 0)

    -- The picked slot's upgrades, of the kinds chosen; the chips and the count with them.
    local paintedSlot
    local function PaintList(plans)
        local row, plan = byKey[chosen], plans[chosen]
        -- The pieces it can weigh, then those not in from the game yet (each "..." till it is).
        local every = plan.options
        if plan.unloaded and plan.unloaded[1] then
            every = {}
            for _, o in ipairs(plan.options) do every[#every + 1] = o end
            for _, o in ipairs(plan.unloaded) do every[#every + 1] = o end
        end
        local options = filter:Show(every)
        -- Chips on a second row push the list down by it, and its view is that much shorter.
        local extra = ((filter.lines or 1) - 1) * (FILTER_H - 4)
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", 0, -(LIST_TOP + extra))
        card:SetHeight(bodyH - LIST_TOP - extra - NOTE_H)
        viewH = VIEW_H - extra
        scroll:SetHeight(viewH)
        -- The count of upgrades is the All chip's; the heading is only the slot.
        listHead.title:SetText(row.label:upper())
        -- "best for you" is the slot's own upgrade: a unique ring or trinket that's the pair's
        -- other place's is listed, untagged.
        local top = G.Tops(slotRows, plans)[chosen]
        -- It leads the list, whether or not you can wear it yet; the rest keep the plan's order.
        -- `options` is the filter's own list, so the plan's (which Gear.Best reads) stays as it is.
        if top and options[1] ~= top then
            for i = 2, #options do
                if options[i] == top then
                    table.remove(options, i)
                    table.insert(options, 1, top)
                    break
                end
            end
        end
        -- Every row is filled again for this list, the ones in view as the scroll is placed below.
        listed, listedTop, listing = options, top, listing + 1
        local shown = #options
        -- Back to the top for another slot; kept in range otherwise.
        optList:SetHeight(math.max(1, shown * OPT_H))
        local most = math.max(0, shown * OPT_H - viewH)
        scroll:SetVerticalScroll((chosen ~= paintedSlot or filter.moved or starMoved) and 0 or math.min(scroll:GetVerticalScroll() or 0, most))
        paintedSlot, filter.moved, starMoved = chosen, nil, nil
        scroll:UpdateScrollChildRect()
        scroll:Place()
        if shown == 0 then
            empty:SetText(plan.twoHand and "Your two-hander takes both hands, so nothing goes in the off hand. Wear a one-handed weapon to see what could."
                or #every > 1 and ("Your filter hides all %d upgrades here. Click All to see them."):format(#every)
                or #every > 0 and "Your filter hides the upgrade here. Click All to see it."
                or plan.waiting > 0 and "Checking the items near your level..."
                or "No upgrade known for this slot near your level yet.")
            empty:Show()
        else
            empty:Hide()
        end
    end

    local retrying
    -- The items the page last painted (each place's upgrades and what you wear), and how many items
    -- asked for had come then (Gear.arrived): an item that's neither, arriving, changes nothing here.
    -- None while At 60 is showing (`atGoal`), which says which items it paints for (page.GoalWants).
    local seen, seenArrived, atGoal
    -- A place whose plan isn't made yet (the first open after logging in, or after something it's
    -- worked out from changed) shows what you wear and "Checking..." at once, and the places are
    -- worked out a few a frame after: the picked slot first, then down the lines, at most FILL_MOST
    -- a frame and no more once FILL_MS have gone. A plan that takes longer than is left of them is
    -- put down part made and gone on with next frame (Gear.SlotPlan's `ms`), so no frame gives
    -- the plans more than FILL_MS and the one piece of work that was under way. Each frame paints
    -- what's made; it stops when every place is.
    local FILL_MOST, FILL_MS = 3, 6
    local filling = false
    local function Due(row)
        local plan, due = G.KeptPlan(row.slot, row.equip)
        return plan == nil or due, plan
    end
    local Fill
    local function FillSoon()
        if filling then return end
        filling = true
        Compat.After(0, Fill)
    end
    Fill = ns.Safe(G, function()
        filling = false
        if not page:IsVisible() then return end
        local started = debugprofilestop()
        G.spent = {}
        local made, more = 0, false
        local order = {}
        if chosen and byKey[chosen] then order[1] = byKey[chosen] end
        for _, row in ipairs(slotRows) do
            if row.key ~= chosen then order[#order + 1] = row end
        end
        for _, row in ipairs(order) do
            local left = FILL_MS - (debugprofilestop() - started)
            if made >= FILL_MOST or (made > 0 and left <= 0) then break end
            if Due(row) then
                local _, unmade = G.SlotPlan(row.slot, false, row.equip, math.max(left, 0))
                if unmade then
                    more = true
                    break
                end
                made = made + 1
            end
        end
        ns.Timed("Gear plan, working out upgrades", started)
        if debugprofilestop() - started >= 10 then
            for part, ms in pairs(G.spent) do ns.NoteTime("Gear plan, upgrades: " .. part, ms) end
        end
        -- What's made is painted (and that paint sets the next frame's filling); with nothing
        -- new made, only the filling goes on.
        if made > 0 then Paint() elseif more then FillSoon() end
    end)
    Paint = function()
        local level = Level()
        local spec = G.Spec()
        local trees = G.Trees()
        for i, b in ipairs(specButtons) do
            b:SetLabel(trees[i].name)
            b:SetSelected(i == spec)
        end
        weightsButton:SetSelected(panel:IsShown())
        PaintWeights()
        -- The goal for the last level, when that part is on: with "At 60" chosen its view is
        -- painted in place of this one.
        local goal = false
        if page.Goal then goal = select(2, page.Goal(spec)) end
        atGoal = goal
        page.near:SetShown(not goal)
        if goal then
            seen = nil
            return
        end

        -- The plans kept between paints (Gear.SlotPlan): a click, a chip or a look again with nothing
        -- changed works nothing out. One not made yet, or due to be made again for items that came,
        -- is worked out a few a frame after this paint (Fill), shown meanwhile as it stands.
        local plans, showing, todo = {}, {}, false
        if readingsLevel ~= level then readings, readingsLevel, starring = {}, level, false end
        for _, row in ipairs(slotRows) do
            local due, plan = Due(row)
            todo = todo or due
            plans[row.key] = plan or G.Pending(row.slot, row.equip)
            readings[row.key] = plan or readings[row.key]
            showing[row.key] = starring and readings[row.key] or plans[row.key]
        end
        starring = starring and todo
        if todo then FillSoon() end
        seen, seenArrived = {}, G.arrived
        for _, plan in pairs(plans) do
            for _, o in ipairs(plan.options or {}) do seen[o.id] = true end
            for _, o in ipairs(plan.unloaded or {}) do seen[o.id] = true end
            local worn = plan.worn and plan.worn.link and tonumber(plan.worn.link:match("item:(%d+)"))
            if worn then seen[worn] = true end
        end
        -- Each place's upgrade, worked out once a paint for the lines, the card and where to get them.
        local tops, taken = G.Tops(slotRows, showing)
        local better, slots, checking = PaintNearLines(lines, slotRows, showing, chosen, P, tops, taken)
        hero:Paint(better, slots, checking)
        hero:Wins(Wins(slotRows, showing, tops))
        local className = UnitClass("player") or ""
        hero:Who({ ("%s %s, level %d"):format(trees[spec].name, className:lower(), level),
                   (" · upgrades you can wear at levels %d to %d"):format(math.max(1, level - G.BELOW),
                       math.min(level + G.ABOVE, ns.GearGoal and ns.GearGoal.LEVEL or 60)),
                   ", by your stat weights" },
            G.CustomWeights(spec) and "  ·  |cffe3b04byour weights|r" or nil)
        -- Still checking: look again in a couple of seconds by itself. An item asked for again
        -- after two seconds had nothing to repaint the page, which said "checking..." until a
        -- /reload. Once at a time; stops when nothing is waited on.
        local again = G.ReaskGivenUp and G.ReaskGivenUp(plans)
        if (checking or again) and not retrying then
            retrying = true
            Compat.After(2.5, ns.Safe(G, function()
                retrying = false
                if page:IsVisible() then Paint() end
            end))
        end
        -- At the right: the picked slot's upgrades, or with none picked where to go for them.
        -- A star throws the kept plans away, and the picked slot's is made again a frame later
        -- (Fill): its list on screen meanwhile is left as it is, not blanked; the move to the top
        -- comes with the new plan. A first open, another slot or a list not shown yet paints as it stands.
        local stay = chosen and chosen == paintedSlot and list:IsShown() and not filter.moved
            and plans[chosen].pending and #listed > 0
        list:SetShown(chosen ~= nil)
        runs:SetShown(chosen == nil)
        if chosen then
            if stay then starMoved = true else PaintList(plans) end
        else
            runs:Paint(NearRuns(slotRows, showing, tops))
        end
    end
    page.Refresh = function()
        -- Asked from elsewhere (Home's Run next) to open on a place's upgrades: that place's line is picked;
        -- asked with false, on Run next with no line picked.
        if G.openPlace ~= nil then
            chosen = nil
            for _, row in ipairs(slotRows) do
                if row.equip == G.openPlace then chosen = row.key end
            end
            G.openPlace = nil
        end
        Paint()
    end
    if G.GoalView then G.GoalView(page, width, height) end

    -- Items the game hadn't loaded arrive one by one, and gear changes: the
    -- page repaints once for a batch. The game sends every item anything asks
    -- for (a tooltip, a chat link, another addon), so a batch of items the
    -- page doesn't show, none of them asked for by a plan, is let go. Weighed
    -- when the batch is done, once every frame has heard the items come.
    local waiting, came, other = nil, {}, false
    page:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    pcall(page.RegisterEvent, page, "ITEM_DATA_LOAD_RESULT")
    page:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    page:SetScript("OnEvent", ns.Safe(G, function(_, event, id, ok)
        id = Compat.Plain(id)
        if pending and page:IsVisible() then
            local text = pending
            pending = nil
            box:SetText(text)
            Add()
        end
        if not page:IsVisible() then return end
        if event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
            -- The game saying it has no such item brings nothing to draw: drawn again for it, a name
            -- still "..." was asked for again, refused again, and so on twice a second.
            if Compat.Plain(ok) == false then return end
            came[#came + 1] = id
        else
            other = true
        end
        if waiting then return end
        waiting = true
        Compat.After(0.3, ns.Safe(G, function()
            local due
            if atGoal and page.GoalWants then
                due = other or page.GoalWants(came)
            else
                due = other or not seen or G.arrived ~= seenArrived
                for _, item in ipairs(came) do
                    if seen and seen[item] then due = true end
                end
            end
            waiting, came, other = nil, {}, false
            if due and page:IsVisible() then Paint() end
        end))
    end))
end, { width = WINDOW_W, height = WINDOW_H })
