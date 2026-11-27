-- The Training page. At the top, what's ready and what it costs, with the gold you have and your
-- level under it, and the gold button that shows the trainer (or both) on your map. Under that at
-- the left, a card for each trainer you'd see now (your class trainer, a hunter's pet trainer, a
-- pet's Beast Training...): who and where, what it comes to, and a line a spell with its picture
-- (the rank on it) and its price; and under the cards, once, what you'd have left after the visit.
-- With nothing to train yet, the next visit's card stands there instead. At the right, a hunter's
-- pet, the weapon skills and the spells you've skipped. Across the page under them, the road to
-- 60: the level you're at, a round sign a visit with what it costs and teaches, the far visits
-- folded into one sign; then a one-line card on what the marks mean. Every skipped spell is
-- listed in the side sheet (Style.Sheet), a click from the Skipped card. Words are for what you
-- act on now; what's ahead is pictures, named when pointed at.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window, Training = ns.Style, ns.Compat, ns.Window, ns.Training

local LEFT_W, GAP, TOP = 520, 16, 66     -- the trainers' cards; the right column has the rest; where both start
local CARD_GAP = 10                      -- between two cards: the page's gap
local CARD_PAD, HEAD_H, KICK_H, ROW_H, COL_GAP = 16, 42, 20, 32, 20
local ICON = 24                          -- a spell's picture on its line
local MANY = 4                           -- more spells than this in a card: two columns
local AFTER_H = 26                       -- "Left after this visit", under the cards
local FOOT_H = 34                        -- the one-line card at the page's foot
local TILE, TILE_GAP = 28, 3             -- a picture in the pet's and weapon skills' cards
local GLYPH, GLYPH_GAP = 20, 2           -- a spell's picture under a sign on the road
local ACROSS = 6                         -- at most this many across under a sign
local SIGN, BAND_H = 34, 20              -- a sign on the road, and the road it stands on
local ROAD_HEAD = 46                     -- the road card's heading, down to its signs
local MOST_AHEAD = 8                     -- more visits ahead than this: the far ones fold into one sign
local SLOT_MOST = 150                    -- the most room a sign and its spells take across
local SHEET_W = 460                      -- the side sheet of skipped spells
local SKIPPED_SHOWN = 2                  -- skipped spells listed on their card; the rest are in the sheet
local SUB_H = 20                         -- a heading inside the pet's card
local DIMMED = 0.35                      -- a skipped spell's picture
local SIDE_PAD = 16                      -- inside the right column's cards and the road's

-- A hunter's pet abilities, grouped by how each is got, in this order. One
-- that's ready to teach isn't here: it's among what to train now.
local PET_GROUPS = {
    { "points", "Not enough training points" },
    { "trainer", "From a pet trainer" },
    { "level" },   -- headed by the level each waits on: "Waiting on pet level 30"
    { "tame", "From taming a beast that has it" },
    { "unchecked", "Open Beast Training to check these" },
    { "known", "Known" },
}

-- Spells at an odd level are trained on the next even one, so each stop is
-- level 1 or an even level.
local function Stop(level)
    if level <= 1 then return 1 end
    return level + level % 2
end

-- Where a spell no class trainer sells comes from: its words on a line, and
-- its tooltip line.
local VIA = {
    quest = { card = "Class quest", tag = "Quest", hint = "Learned from a class quest, not a trainer" },
    book = { card = "Book", tag = "Book", hint = "Learned from a book that drops, not a trainer" },
    portal = { card = "Portal trainer", tag = "Portal", hint = "Taught by a mage portal trainer, in a capital city" },
}

local function ViaHint(lines, spell)
    local trainer = spell.pin
    if not trainer then
        lines[#lines + 1] = { VIA[spell.via].hint }
        return
    end
    local zone = ns.Trainers and ns.Trainers.Zone(trainer)
    lines[#lines + 1] = { "Taught by " .. trainer.name }
    lines[#lines + 1] = { VIA[spell.via].card .. (zone and (", " .. zone) or "") }
end

-- A spell's tooltip ends on what a click and a right-click do to it, under one blank line that
-- keeps them apart from its facts; with no facts above, they stand alone. `click`: a click
-- shows its trainer on the map (a picture with a `pin`), and the tooltip says so.
local function SkipLine(lines, spell, click)
    if #lines > 0 then lines[#lines + 1] = { " " } end
    if click then lines[#lines + 1] = { "Click to show them on your map" } end
    lines[#lines + 1] = { spell.skipped and "Skipped: right-click to put it back" or "Right-click to skip it" }
    return lines
end

-- What a hunter's pet ability's tooltip says under the number that decides it: how it's got.
local PET_WORDS = {
    ready = { "Teach it from your Beast Training" },
    points = { "In your Beast Training" },
    level = { "In your Beast Training" },
    trainer = { "Buy it, then teach it from your Beast Training" },
    tame = { "Not in your Beast Training yet", "Tame a beast that has it to learn it" },
    unchecked = { "Open Beast Training once so jsal.ui can see what's in it" },
}

-- A hunter's pet ability's tooltip, a line a fact, the same on its picture under YOUR PET and on
-- its row among what to train now. First the number that decides it, at the right as have / need,
-- the have green when it's enough and red when it's short: the pet's free training points against
-- what the ability takes, the pet's level against the rank's. With the pet away and its free
-- points never seen, what it takes stands alone. A pet trainer's ability shows its price there.
-- Then how it's got, and what a right-click does. `cost`: a pet trainer's price, if one's known.
local function PetLines(row, pet, cost)
    if row.state == "known" then return { { "Your pet knows it" } } end
    local lines, need, level, points = {}, row.spell.level, pet.level or 0, tonumber(row.points)
    local function Pair(label, have, want)
        lines[#lines + 1] = { label, Style.Tint(have >= want and "green" or "red") .. have .. "|r / " .. want, "text" }
    end
    if points and (row.state == "ready" or row.state == "points") then
        if pet.free then Pair("Training points", pet.free, points) else lines[#lines + 1] = { "Training points", tostring(points), "text" } end
    end
    if row.state == "trainer" then lines[#lines + 1] = { "Pet trainer", cost and Compat.Money(cost) or "|cff9a9688?|r", "text" } end
    if row.state == "level" or (level < need and (row.state == "trainer" or row.state == "tame")) then Pair("Pet level", level, need) end
    for _, words in ipairs(PET_WORDS[row.state] or PET_WORDS.unchecked) do lines[#lines + 1] = { words } end
    return SkipLine(lines, row)
end

-- Quest and book spells cost no gold, so they stay out of the totals.
local function Free(spell)
    return spell.via == "quest" or spell.via == "book"
end

-- The rank number of a spell ("Rank 3" -> 3); none for one-rank spells.
local function RankNumber(rank)
    return rank and tonumber(rank:match("(%d+)")) or nil
end

-- Money as the page says it. `guess`: no class trainer's list has been seen yet, so a price is
-- the full one that ships and what you pay may differ: "~" before it, as jsal.ui writes a guessed
-- amount; `partial`: a price isn't known yet, so the sum is the least it comes to (`least` says
-- how: "from ", "at least ").
local function Sum(copper, guess, partial, least)
    local words = Compat.Money(copper)
    if guess then return "~" .. words end
    if partial then return (least or "from ") .. words end
    return words
end

-- A visit's cost under its sign: the sum of what isn't skipped or free, to the silver (copper is
-- three more things to read there), "~" before it until a trainer's prices are seen, "from"
-- where a price hasn't been, "?" where none has, nothing where there's nothing to pay.
local function RoadCost(spells, guess)
    local sum, missing = 0, false
    for _, spell in ipairs(spells) do
        if not spell.skipped and not Free(spell) and spell.source ~= "beast" then
            if spell.cost then sum = sum + spell.cost else missing = true end
        end
    end
    local exact = sum
    if sum >= 100 then sum = sum - sum % 100 end
    if sum > 0 then return (guess and "~" or (missing and "from " or "")) .. Compat.Money(sum), exact, missing end
    return missing and "|cff9a9688?|r" or "", exact, missing
end

-- What a spell's tooltip says, over the game's own lines.
local function ShowTip(self)
    if not self.spellID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetSpellByID(self.spellID)
    -- A hint is a line of words, or lines of facts: { left, right, colour } each.
    if type(self.hint) == "table" then
        GameTooltip:AddLine(" ")
        for _, line in ipairs(self.hint) do
            local r, g, b = Style.Color(line[3] or "muted")
            if line[2] then
                GameTooltip:AddDoubleLine(line[1], line[2], r, g, b, 1, 1, 1)
            else
                GameTooltip:AddLine(line[1], r, g, b, true)
            end
        end
    elseif self.hint then
        GameTooltip:AddLine(self.hint, 0.6, 0.59, 0.53, true)
    end
    GameTooltip:Show()
end

local function Tooltip(frame)
    frame:SetScript("OnEnter", Guard(ShowTip))
    frame:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
end

-- What a road spell's tooltip adds, a line a fact: whose it is, where it comes
-- from, and that a right-click skips it.
local function Hint(spell)
    local lines = {}
    if spell.group then lines[1] = { spell.source == "demon" and spell.group .. "'s Grimoire" or spell.group } end
    if spell.via then ViaHint(lines, spell) end
    return SkipLine(lines, spell, spell.via and spell.pin)
end

-- Things made once and reused: Take hands out the next one (making it the first time), Done
-- hides the ones not handed out since the last Done.
local function Pool(make) return { list = {}, n = 0, make = make } end
local function Take(pool)
    pool.n = pool.n + 1
    local item = pool.list[pool.n]
    if not item then
        item = pool.make()
        pool.list[pool.n] = item
    end
    item:Show()
    return item
end
local function Done(pool)
    for i = pool.n + 1, #pool.list do pool.list[i]:Hide() end
    pool.n = 0
end

-- A spell's picture: the game's icon in a thin frame, gold for an ability new to you, with a
-- higher rank's number in its corner. `inset` is the frame's width.
local function Dress(g, inset)
    g.frame = g:CreateTexture(nil, "BACKGROUND")
    g.frame:SetAllPoints()
    g.icon = g:CreateTexture(nil, "ARTWORK")
    g.icon:SetPoint("TOPLEFT", inset, -inset)
    g.icon:SetPoint("BOTTOMRIGHT", -inset, inset)
    g.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    g.back = g:CreateTexture(nil, "OVERLAY")
    g.back:SetColorTexture(0, 0, 0, 0.8)
    g.back:SetPoint("BOTTOMRIGHT", -inset, inset)
    g.rank = Style.Text(g, 11, "text", "OVERLAY", true, true)
    g.rank:SetPoint("CENTER", g.back, "CENTER", 0, 0)
    -- A spell's rank is its `number`, or read from its rank's words; it's new to you at rank 1,
    -- unless its `fresh` says otherwise.
    function g:Picture(spell)
        local rank = spell.number or RankNumber(spell.rank) or 1
        local fresh = rank <= 1
        if spell.fresh ~= nil then fresh = spell.fresh end
        self.icon:SetTexture(spell.icon)
        self.frame:SetColorTexture(Style.Color(fresh and "gold" or "lineStrong"))
        local numbered = not fresh and rank > 1
        self.back:SetShown(numbered)
        -- Shown only with a number in it: an empty label was still a piece to lay out.
        self.rank:SetShown(numbered)
        self.rank:SetText(numbered and rank or "")
        if numbered then self.back:SetSize(rank > 9 and 16 or 11, 12) end
        return fresh
    end
    return g
end

-- A small plain pill of words (Skip, Unskip), gold under the pointer: an action offered on every
-- line, quiet until it's the one you're on.
local function Pill(parent, words)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(22)
    b.box = Style.PillBox(b, "well", "lineStrong")
    b.label = Style.Text(b, 12, "text", nil, true)
    b.label:SetPoint("CENTER")
    b.label:SetJustifyH("CENTER")
    function b:Say(text)
        self.label:SetText(text)
        self:SetWidth(math.floor(Style.Wide(self.label, #text * 7) + 24))
    end
    local function Lit(self, on)
        self.box:Paint(on and "gold" or "well", on and "gold" or "lineStrong")
        self.label:SetTextColor(Style.Color(on and "onGold" or "text"))
    end
    b:SetScript("OnEnter", Guard(function(self) Lit(self, true) end))
    b:SetScript("OnLeave", Guard(function(self)
        Lit(self, false)
        if self.Gone then self:Gone() end
    end))
    b:Say(words)
    return b
end

-- What the page is made of, and what it last read: one table, as Paint uses so much.
local ui = {}

-- Something the page shows changed (a spell skipped or put back): the dashboard repaints the
-- menu's counts and the page, and the page the side sheet when it's open.
local function Changed()
    if Window.Refresh then Window.Refresh() end
end

local function Flip(spell)
    Training.Skip(spell.id, not spell.skipped)
    Changed()
end

-- A right-click on a picture skips its spell, or puts it back. A click
-- on one with a trainer to show (a weapon skill) pins that trainer on
-- the map.
local function SkipClick(self, button)
    if button == "LeftButton" then
        if self.pin and ns.Trainers then ns.Trainers.Pin(self.pin) end
    elseif self.spell then
        Flip(self.spell)
    end
end

-- A spell as its picture, to take in at a glance. Pointing at it names it; a right-click skips it.
local function MakeGlyph(parent, size)
    local g = CreateFrame("Button", nil, parent)
    g:SetSize(size, size)
    g:SetFrameLevel(parent:GetFrameLevel() + 5)
    g:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    Dress(g, size >= 28 and 2 or 1)
    Tooltip(g)
    g:SetScript("OnClick", Guard(SkipClick))
    return g
end

-- Lays spells out from a pool of pictures from (x0, y0), wrapping at maxW: the ones not skipped
-- first (so what a "+N" folds away is never one you'll train), the abilities new to you first
-- among them; returns how tall they came to. One with a `hint` of its own shows that in its
-- tooltip; a `fixed` one can't be skipped; a `dim` one is something you can't get yet; a skipped
-- one is dimmed more; one with a `pin` shows that trainer on the map when clicked. `most`: at most
-- this many rows; what doesn't fit is counted on the last ("+3"), from `mores`.
local function Glyphs(spells, x0, y0, maxW, pool, size, gap, most, mores)
    local list = {}
    for k, spell in ipairs(spells) do
        local rank = spell.number or RankNumber(spell.rank) or 1
        local fresh = rank <= 1
        if spell.fresh ~= nil then fresh = spell.fresh end
        list[k] = { spell = spell, fresh = fresh, at = k }
    end
    table.sort(list, function(a, b)
        local sa, sb = a.spell.skipped and true or false, b.spell.skipped and true or false
        if sa ~= sb then return sb end
        if a.fresh ~= b.fresh then return a.fresh end
        return a.at < b.at
    end)
    local per = math.max(1, math.floor((maxW + gap) / (size + gap)))
    local room = most and most * per or #list
    local over = #list > room and (#list - room + 1) or 0
    local x, y, rows = 0, 0, 0
    for i, e in ipairs(list) do
        if x > 0 and x + size > maxW then
            x, y = 0, y + size + gap
        end
        rows = math.floor(y / (size + gap)) + 1
        if over > 0 and i == room then
            local more = Take(mores)
            more:SetText("+" .. over)
            more:ClearAllPoints()
            more:SetPoint("CENTER", more:GetParent(), "TOPLEFT", x0 + x + size / 2, -(y0 + y + size / 2))
            break
        end
        local g, spell = Take(pool), e.spell
        g.spell, g.spellID, g.hint = not spell.fixed and spell or nil, spell.id, spell.hint or Hint(spell)
        g.pin = spell.pin
        g:Picture(spell)
        g.icon:SetDesaturated(spell.skipped and true or false)
        g:ClearAllPoints()
        g:SetPoint("TOPLEFT", x0 + x, -(y0 + y))
        g:SetAlpha(spell.skipped and DIMMED or (spell.dim and 0.45 or 1))
        x = x + size + gap
    end
    return rows > 0 and (y + size) or 0, rows
end

-- A card's heading inside it: a title in gold capitals at its top left, a muted note at its
-- right that is cut short before it would reach the title.
local function Heading(card)
    card.title = Style.Text(card, 12, "gold", nil, true)
    card.title:SetPoint("TOPLEFT", SIDE_PAD, -14)
    card.note = Style.Text(card, 12, "muted")
    card.note:SetPoint("TOPRIGHT", -SIDE_PAD, -14)
    card.note:SetPoint("LEFT", card.title, "RIGHT", 10, 0)
    card.note:SetJustifyH("RIGHT")
    card.note:SetWordWrap(false)
end

-- The faint light over a line under the pointer (Style.Hover's), a little past its sides, drawn by
-- the line's own scripts so the pill over its price can keep it lit.
local function Light(r)
    local t = r:CreateTexture(nil, "BACKGROUND", nil, 7)
    t:SetPoint("TOPLEFT", -6, 0)
    t:SetPoint("BOTTOMRIGHT", 6, 0)
    local cr, cg, cb = Style.Color("text")
    t:SetColorTexture(cr, cg, cb, 0.06)
    t:Hide()
    return t
end

---------------------------------------------------------------------------
-- A spell on its line, in a trainer's card: its picture, its name and its price. Pointing at it
-- lights it and puts a plain Skip pill over the price, so nothing moves; the pill goes gold
-- under the pointer, and a right-click anywhere on the line does the same as it.
---------------------------------------------------------------------------
local function MakeRow(card)
    local r = CreateFrame("Button", nil, card)
    r:RegisterForClicks("RightButtonUp")
    r:SetHeight(ROW_H)
    Style.Rule(r, "TOP", "line")
    r.pic = Dress(CreateFrame("Frame", nil, r), 1)
    r.pic:SetSize(ICON, ICON)
    r.pic:SetPoint("LEFT", 0, 0)
    r.name = Style.Text(r, 14, "text")
    r.name:SetPoint("LEFT", ICON + 10, 0)
    r.name:SetWordWrap(false)
    r.cost = Style.Text(r, 14, "text", nil, true)
    r.cost:SetPoint("RIGHT", 0, 0)
    r.cost:SetJustifyH("RIGHT")
    r.pill = Pill(r, "Skip")
    r.pill:SetPoint("RIGHT", 0, 0)
    r.pill:Hide()
    local function Over(self) return self.IsMouseOver and self:IsMouseOver() end
    local function Quiet()
        if Over(r) or Over(r.pill) then return end
        r.pill:Hide()
        r.cost:Show()
    end
    function r.pill:Gone()
        if not Over(r) then r.light:Hide() end
        Quiet()
    end
    r.light = Light(r)
    r:SetScript("OnEnter", Guard(function(self)
        self.light:Show()
        if self.spell and not self.spell.fixed then
            self.pill:Show()
            self.cost:Hide()
        end
        ShowTip(self)
    end))
    r:SetScript("OnLeave", Guard(function()
        GameTooltip:Hide()
        if not (Over(r) or Over(r.pill)) then r.light:Hide() end
        Quiet()
    end))
    r:SetScript("OnClick", Guard(function(self) if self.spell then Flip(self.spell) end end))
    r.pill:SetScript("OnClick", Guard(function() if r.spell then Flip(r.spell) end end))
    -- One spell on it, in a column `width` wide. `price`: what goes in the price's place.
    function r:Fill(spell, width, price, after)
        self.spell, self.spellID = spell, spell.id
        self:SetWidth(width)
        self.pic:Picture(spell)
        self.cost:SetText(price)
        self.cost:Show()
        self.pill:Hide()
        local name = spell.name .. (after and ("  " .. Style.Tint("muted") .. after .. "|r") or "")
        self.name:SetWidth(0)
        self.name:SetText(name)
        local room = width - ICON - 10 - Style.Wide(self.cost, #tostring(price) * 7) - 10
        if Style.Wide(self.name, #name * 7) > room then self.name:SetWidth(math.max(20, room)) end
        local hint = {}
        if spell.via then ViaHint(hint, spell) end
        if spell.group and spell.source == "demon" then hint[#hint + 1] = { spell.group .. "'s Grimoire" } end
        self.hint = spell.lines or SkipLine(hint, spell)
        self:SetAlpha(1)
    end
    return r
end

-- A card of a trainer's spells: who and where on its first line with the sum at its right, a line
-- a spell (two columns when there are many), and a note under them. `kicker`: a small heading
-- over the first line ("NEXT VISIT · LEVEL 14").
local function MakeCard(parent)
    local c = CreateFrame("Frame", nil, parent)
    c.box = Style.Box(c, 6, "well", "cardLine")
    c.edge = Style.Edge(c, 6, "gold")
    c.kicker = Style.Text(c, 12, "gold", nil, true)
    c.kicker:SetPoint("TOPLEFT", CARD_PAD, -14)
    c.name = Style.Text(c, 15, "text", nil, true)
    c.name:SetWordWrap(false)
    c.place = Style.Text(c, 13, "muted")
    c.place:SetPoint("BOTTOMLEFT", c.name, "BOTTOMRIGHT", 6, 1)
    c.place:SetWordWrap(false)
    c.total = Style.Text(c, 14, "text", nil, true)
    c.total:SetJustifyH("RIGHT")
    c.foot = Style.Text(c, 12, "muted")
    c.foot:SetJustifyH("LEFT")
    c.rows = Pool(function() return MakeRow(c) end)
    -- Lays out `spec` (kicker, name, place, total, note, rows with a price each) `width` wide;
    -- returns its height.
    function c:Fill(spec, width)
        self:SetWidth(width)
        self.edge:SetShown(spec.edge == true)
        self.kicker:SetShown(spec.kicker ~= nil)
        self.kicker:SetText(spec.kicker or "")
        local top = spec.kicker and (14 + KICK_H) or 14
        self.name:ClearAllPoints()
        self.name:SetPoint("TOPLEFT", CARD_PAD, -top)
        self.name:SetText(spec.name)
        self.place:SetText(spec.place and ("·  " .. spec.place) or "")
        self.total:ClearAllPoints()
        self.total:SetPoint("TOPRIGHT", -CARD_PAD, -top)
        self.total:SetText(spec.total or "")
        -- The place gives way whole where it doesn't fit, then the name is cut: never over the sum.
        local room = width - CARD_PAD * 2 - Style.Wide(self.total, 60) - 16
        self.name:SetWidth(0)
        local nameW = Style.Wide(self.name, #spec.name * 8)
        if nameW > room then self.name:SetWidth(room); nameW = room end
        self.place:SetWidth(0)
        self.place:SetShown(spec.place ~= nil and Style.Wide(self.place, (#(spec.place or "") + 3) * 7) <= room - nameW - 6)
        local rows = spec.rows or {}
        local across = (#rows > MANY or (spec.tight and #rows > 1)) and 2 or 1
        local inner = width - CARD_PAD * 2
        local colW = across == 2 and (inner - COL_GAP) / 2 or inner
        local y = top + HEAD_H - 14
        for i, row in ipairs(rows) do
            local r = Take(self.rows)
            local col, line = (i - 1) % across, math.floor((i - 1) / across)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", CARD_PAD + col * (colW + COL_GAP), -(y + line * ROW_H))
            r:Fill(row.spell, colW, row.price, row.after)
        end
        Done(self.rows)
        y = y + math.ceil(#rows / across) * ROW_H
        self.foot:SetShown(spec.note ~= nil)
        if spec.note then
            self.foot:ClearAllPoints()
            self.foot:SetPoint("TOPLEFT", CARD_PAD, -(y + 8))
            self.foot:SetWidth(inner)
            self.foot:SetText(spec.note)
            local tall = self.foot.GetStringHeight and self.foot:GetStringHeight()
            y = y + 8 + ((type(tall) == "number" and tall > 0) and tall or 16)
        end
        self:SetHeight(y + 12)
        return y + 12
    end
    return c
end

---------------------------------------------------------------------------
-- A skipped spell on a line, on the Skipped card and in the side sheet: its picture dimmed, its
-- name, its price, and a plain Unskip pill at its right. A right-click on it puts it back too.
---------------------------------------------------------------------------
local function MakeSkipRow(parent)
    local r = CreateFrame("Button", nil, parent)
    r:RegisterForClicks("RightButtonUp")
    r:SetHeight(ROW_H)
    Style.Rule(r, "TOP", "line")
    r.pic = Dress(CreateFrame("Frame", nil, r), 1)
    r.pic:SetSize(ICON, ICON)
    r.pic:SetPoint("LEFT", 0, 0)
    r.pic:SetAlpha(DIMMED)
    r.name = Style.Text(r, 14, "secondary")
    r.name:SetPoint("LEFT", ICON + 10, 0)
    r.name:SetWordWrap(false)
    r.pill = Pill(r, "Unskip")
    r.pill:SetPoint("RIGHT", 0, 0)
    r.cost = Style.Text(r, 14, "secondary", nil, true)
    r.cost:SetPoint("RIGHT", r.pill, "LEFT", -12, 0)
    r.cost:SetJustifyH("RIGHT")
    local function Back(self) if self.spell then Training.Skip(self.spell.id, false); Changed() end end
    r:SetScript("OnClick", Guard(Back))
    r.pill:SetScript("OnClick", Guard(function() Back(r) end))
    r.light = Light(r)
    r:SetScript("OnEnter", Guard(function(self)
        self.light:Show()
        ShowTip(self)
    end))
    r:SetScript("OnLeave", Guard(function(self)
        self.light:Hide()
        GameTooltip:Hide()
    end))
    function r:Fill(spell, width, price)
        self.spell, self.spellID = spell, spell.id
        self.hint = Hint(spell)
        self:SetWidth(width)
        self.pic:Picture(spell)
        self.cost:SetText(price)
        local room = width - ICON - 10 - self.pill:GetWidth() - 12 - Style.Wide(self.cost, #tostring(price) * 7) - 10
        self.name:SetWidth(0)
        self.name:SetText(spell.name)
        if Style.Wide(self.name, #spell.name * 7) > room then self.name:SetWidth(math.max(20, room)) end
    end
    return r
end

-- A spell's price on its line, as the card it's on says it.
local function PriceOf(spell, guess)
    if spell.source == "beast" then return spell.points and (spell.points .. " TP") or "|cff9a9688? TP|r" end
    if Free(spell) then return "|cff9a9688" .. VIA[spell.via].tag .. "|r" end
    if not spell.cost then return "|cff9a9688?|r" end
    return Sum(spell.cost, guess)
end

-- Which card a spell to train now is on: the trainer who sells it, or where else it's got.
local KINDS = { "class", "pet", "beast", "demon", "portal", "free" }
local function KindOf(spell)
    if spell.source == "pet" or spell.source == "beast" or spell.source == "demon" then return spell.source end
    if spell.via == "portal" then return "portal" end
    if Free(spell) then return "free" end
    return "class"
end

-- A card's lines, each spell with its price; a rank whose lower rank is on the same card says it
-- needs it, in the note under the card (a trainer sells a rank only once you know the one before).
local function Lines(list, guess)
    local rows, have, needs = {}, {}, {}
    for _, spell in ipairs(list) do
        local rank = RankNumber(spell.rank)
        if rank then have[spell.name .. "|" .. rank] = true end
    end
    for _, spell in ipairs(list) do
        local rank = RankNumber(spell.rank)
        if rank and rank > 1 and have[spell.name .. "|" .. (rank - 1)] then
            needs[#needs + 1] = ("%s rank %d needs rank %d."):format(spell.name, rank, rank - 1)
        end
        rows[#rows + 1] = { spell = spell, price = PriceOf(spell, guess), after = spell.source == "demon" and spell.group or nil }
    end
    return rows, needs
end

-- The sum of a card's prices: what's known, and whether one isn't.
local function Total(list)
    local sum, missing, points = 0, false, 0
    for _, spell in ipairs(list) do
        if spell.source == "beast" then
            points = points + (tonumber(spell.points) or 0)
        elseif not Free(spell) then
            if spell.cost then sum = sum + spell.cost else missing = true end
        end
    end
    return sum, missing, points
end

-- Your class trainer's card's first line: the nearest's name and where, or, before any of this
-- class's trainers has been seen, "Your class trainer" alone.
local function ClassHead(m)
    if m.guess then return "Your class trainer", nil end
    local t = m.classTrainer
    if t then return t.name, ns.Trainers.Zone(t) end
    return "Class trainer", nil
end

-- What a card says, for the spells of one kind ready now.
local function CardFor(kind, list, m)
    local spec = {}
    local rows, needs = Lines(list, m.guess)
    spec.rows = rows
    local sum, missing, points = Total(list)
    if kind == "beast" then
        spec.name, spec.place = "Beast Training", m.pet and m.pet.name and ("for " .. m.pet.name) or nil
        spec.total = points > 0 and (points .. " TP") or ""
    else
        spec.total = (sum > 0 and Sum(sum, m.guess, missing)) or (missing and "|cff9a9688?|r" or "")
    end
    if kind == "class" then
        spec.name, spec.place = ClassHead(m)
        spec.pin = m.classTrainer
        if m.guess then
            needs[#needs + 1] = ("Costs are about until you've visited a %s trainer."):format((m.className or "class"):lower())
        end
        local unknown = 0
        for _, spell in ipairs(list) do if not spell.cost then unknown = unknown + 1 end end
        if unknown > 0 and not m.guess then
            needs[#needs + 1] = ("%d price%s not seen at a trainer yet."):format(unknown, unknown == 1 and "" or "s")
        end
    elseif kind == "pet" then
        local t = m.petTrainer
        local zone = t and ns.Trainers.Zone(t)
        spec.name = t and t.name or "Pet trainer"
        spec.place = t and ("pet trainer" .. (zone and (", " .. zone) or "")) or nil
        spec.pin = t
    elseif kind == "demon" then
        spec.name = "Demon trainer"
    elseif kind == "portal" then
        -- Each city's portal trainer teaches its own city's pair: a card each, where it's known.
        local pin = list[1].pin
        local zone = pin and ns.Trainers and ns.Trainers.Zone(pin)
        spec.name = pin and pin.name or "Portal trainer"
        spec.place = pin and ("portal trainer" .. (zone and (", " .. zone) or "")) or nil
        spec.pin = pin
    elseif kind == "free" then
        spec.name = "Not from a trainer"
    end
    spec.note = #needs > 0 and table.concat(needs, "  ") or nil
    return spec
end

---------------------------------------------------------------------------
-- What the page reads: the spells to train now, by the card they're on; the skipped ones; the
-- visits ahead; and the sums.
---------------------------------------------------------------------------
local function Gather(data, pet)
    local className = UnitClass("player")
    local m = { level = UnitLevel("player") or 1, money = GetMoney(), guess = data.visited == false, pet = pet,
                className = className, groups = {}, now = {}, skipped = {}, ahead = {}, levels = {},
                cost = 0, unknown = 0, spells = 0, abilities = 0, rest = 0, restUnknown = 0 }
    local level = m.level
    for _, spell in ipairs(data.spells) do
        if not spell.known then
            if spell.level <= level then
                m.now[#m.now + 1] = spell
            else
                local stop = Stop(spell.level)
                m.ahead[stop] = m.ahead[stop] or {}
                table.insert(m.ahead[stop], spell)
            end
            -- A rank held back by a lower one you skipped is skipped with it, and comes back with it:
            -- the list is of the ones you skipped.
            if spell.skipped then
                if not spell.heldBy then m.skipped[#m.skipped + 1] = spell end
            elseif not Free(spell) then
                if spell.cost then m.rest = m.rest + spell.cost else m.restUnknown = m.restUnknown + 1 end
            end
        end
    end
    -- A hunter's pet abilities ready to teach: they cost training points, not gold, so they stay
    -- out of the sums, on a card of their own.
    for _, row in ipairs(pet and pet.rows or {}) do
        if row.state == "ready" then
            m.now[#m.now + 1] = {
                id = row.spell.pet, name = row.name, icon = row.icon, level = row.spell.level,
                rank = row.spell.rank > 0 and ("Rank " .. row.spell.rank) or nil,
                skipped = row.skipped, source = "beast", group = "Your pet", points = row.points,
                lines = PetLines(row, pet),
            }
        end
    end
    for _, spell in ipairs(m.now) do
        if not spell.skipped then
            local kind = KindOf(spell)
            m.groups[kind] = m.groups[kind] or {}
            table.insert(m.groups[kind], spell)
            if spell.source == "beast" then
                m.abilities = m.abilities + 1
            elseif not Free(spell) then
                m.spells = m.spells + 1
                if spell.cost then m.cost = m.cost + spell.cost else m.unknown = m.unknown + 1 end
            end
        end
    end
    for stop in pairs(m.ahead) do m.levels[#m.levels + 1] = stop end
    table.sort(m.levels)
    -- The next visit: the first level ahead with something a trainer sells you that you haven't
    -- skipped. A level of only skipped, quest or book spells is no reason to go.
    for _, stop in ipairs(m.levels) do
        for _, spell in ipairs(m.ahead[stop]) do
            if not spell.skipped and not Free(spell) then m.nextVisit = m.nextVisit or stop end
        end
        if m.nextVisit then break end
    end
    -- The skipped ones by level, the newest first.
    table.sort(m.skipped, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return a.name < b.name
    end)
    local _, _, classID = UnitClass("player")
    local T = ns.Trainers
    m.classTrainer = classID and T and T.Nearest and T.Nearest("class" .. classID) or nil
    m.petTrainer = m.groups.pet and T and T.Nearest and T.Nearest("pet") or nil
    return m
end

---------------------------------------------------------------------------
-- The left column: a card for each trainer you'd see now, or the next visit's.
---------------------------------------------------------------------------
-- `tight`: the cards' lines two across wherever there are two or more, for a day too full for the
-- page as they'd otherwise be.
local function PaintLeft(m, tight)
    local y, pins, first = 0, {}, true
    local function Put(spec)
        local c = Take(ui.cards)
        spec.edge, spec.tight = first, tight
        first = false
        local h = c:Fill(spec, LEFT_W)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", 0, -y)
        y = y + h + CARD_GAP
        if spec.pin then pins[#pins + 1] = spec.pin end
    end
    for _, kind in ipairs(KINDS) do
        local list = m.groups[kind]
        if list and kind == "portal" then
            -- A card for each portal trainer, in the order their spells come.
            local by, order = {}, {}
            for _, spell in ipairs(list) do
                local key = spell.pin or "?"
                if not by[key] then by[key] = {}; order[#order + 1] = key end
                table.insert(by[key], spell)
            end
            for _, key in ipairs(order) do Put(CardFor(kind, by[key], m)) end
        elseif list then
            Put(CardFor(kind, list, m))
        end
    end
    m.ready = m.spells + m.abilities
    if m.ready == 0 then
        local stop = m.nextVisit
        if stop then
            -- The next visit: who, what it teaches, what it costs, and whether today's gold covers it.
            local list = {}
            for _, spell in ipairs(m.ahead[stop]) do if not spell.skipped then list[#list + 1] = spell end end
            local rows = Lines(list, m.guess)
            local sum, missing = Total(list)
            local spec = { kicker = ("NEXT VISIT  ·  LEVEL %d"):format(stop), rows = rows }
            spec.name, spec.place = ClassHead(m)
            spec.total = sum > 0 and Sum(sum, m.guess, missing) or ""
            if sum > 0 then
                spec.note = m.money >= sum and "You'll have enough at today's gold."
                    or ("You'd be short by %s at today's gold."):format(Compat.Money(sum - m.money))
            end
            Put(spec)
        else
            Put({ name = "Nothing left to train", note = "Every spell on the way to 60 is learned or skipped." })
        end
    end
    Done(ui.cards)
    m.pins = pins
    return math.max(0, y - CARD_GAP)
end

-- Under the cards, once: what's left after the visit, or how much short.
local function PaintAfter(m)
    local shown = m.ready > 0 and (m.cost > 0 or m.unknown > 0)
    ui.after:SetShown(shown)
    if not shown then return 0 end
    local partial = m.unknown > 0
    local amount = Compat.Money(math.abs(m.money - m.cost))
    if m.money < m.cost then
        ui.after:SetText("Short by " .. Style.Tint("red") .. (m.guess and "~" or (partial and "at least " or "")) .. amount
            .. "|r for this visit")
    else
        ui.after:SetText("Left after this visit " .. Style.Tint("green") .. (m.guess and "~" or (partial and "at most " or ""))
            .. amount .. "|r")
    end
    return AFTER_H
end

-- The top: what's ready and what it costs, your gold and level, and the map button.
local function PaintTop(m)
    local ready = {}
    if m.spells > 0 then ready[#ready + 1] = ("%d spell%s"):format(m.spells, m.spells == 1 and "" or "s") end
    if m.abilities > 0 then ready[#ready + 1] = ("%d pet abilit%s"):format(m.abilities, m.abilities == 1 and "y" or "ies") end
    if #ready > 0 then
        local title = table.concat(ready, " and ") .. " ready"
        if m.cost > 0 then title = title .. " for " .. Style.Tint("gold") .. Sum(m.cost, m.guess, m.unknown > 0, "at least ") .. "|r" end
        ui.title:SetText(title)
    elseif m.nextVisit then
        ui.title:SetText("Nothing to train until level " .. m.nextVisit)
    else
        ui.title:SetText("Nothing left to train")
    end
    ui.sub:SetText(("You have %s  ·  level %d"):format(Compat.Money(m.money), m.level))
    -- The map button is the page's gold action only when there's a trainer to see now; with nothing
    -- to train it's plain, and shows your class trainer for the next visit.
    local pins = m.pins
    local visit = m.ready > 0 and #pins > 0
    if not visit then pins = m.classTrainer and { m.classTrainer } or {} end
    ui.pins, ui.pinAt = pins, 0
    ui.pin:SetKind(visit and "primary" or "plain")
    ui.pin:SetLabel(#pins >= 3 and "Show trainers on map" or (#pins == 2 and "Show both trainers on map" or "Show trainer on map"))
    if #pins > 0 then ui.pin:Enable() else ui.pin:Disable() end
end

---------------------------------------------------------------------------
-- The right column: a hunter's pet, the weapon skills, the skipped spells.
---------------------------------------------------------------------------
-- A heading inside the pet's card: how the abilities under it are got, and how many there are.
local function MakeSub()
    local s = CreateFrame("Frame", nil, ui.petCard)
    s:SetSize(10, SUB_H)
    s.text = Style.Text(s, 10, "muted", nil, true)
    s.text:SetPoint("LEFT")
    s.count = Style.Text(s, 10, "secondary", nil, true)
    s.count:SetPoint("LEFT", s.text, "RIGHT", 6, 0)
    return s
end

-- A pet ability's picture: its tooltip's lines (PetLines), dimmed when it waits on the
-- pet's level or is known. `costs`: a pet trainer's prices, by the Beast Training spell.
local function PetEntry(row, pet, costs)
    local known = row.state == "known"
    local low = (pet.level or 0) < row.spell.level
    return { id = row.spell.pet, icon = row.icon, number = math.max(1, row.spell.rank or 1), fresh = not known and (row.spell.rank or 0) <= 1,
             skipped = row.skipped, hint = PetLines(row, pet, costs[row.spell.beast]), fixed = known, dim = known or (row.state ~= "ready" and low) }
end

-- A hunter's pet, a card with each ability's next rank as a picture under a heading for how it's
-- got; the ones waiting on your pet's level are headed by that level. Returns its height: 0 with
-- no pet.
local function PaintPet(pet, data, width)
    local card = ui.petCard
    card:SetShown(pet ~= nil)
    if not pet then return 0 end
    card:SetWidth(width)
    ui.petNone:SetShown(pet.none == true)
    local y = 40
    if pet.none then
        card.note:SetText("")
        y = 40 + 26
    else
        local note = ("%s, a level %d %s"):format(pet.name or "Your pet", pet.level or 0, (pet.family or "pet"):lower())
        if pet.free then note = note .. ("  ·  %d TP free"):format(pet.free) end
        card.note:SetText(note)
        -- A pet trainer's prices, by the Beast Training spell each teaches.
        local costs = {}
        for _, spell in ipairs(data.spells or {}) do
            if spell.source == "pet" then costs[spell.id] = spell.cost end
        end
        local groups = {}
        for _, group in ipairs(PET_GROUPS) do
            if group[1] == "level" then
                local by, order = {}, {}
                for _, row in ipairs(pet.rows) do
                    if row.state == "level" then
                        local need = row.spell.level
                        if not by[need] then
                            by[need] = {}
                            order[#order + 1] = need
                        end
                        table.insert(by[need], row)
                    end
                end
                table.sort(order)
                for _, need in ipairs(order) do groups[#groups + 1] = { "Waiting on pet level " .. need, by[need] } end
            else
                local rows = {}
                for _, row in ipairs(pet.rows) do
                    if row.state == group[1] then rows[#rows + 1] = row end
                end
                if #rows > 0 then groups[#groups + 1] = { group[2], rows } end
            end
        end
        for _, group in ipairs(groups) do
            local s = Take(ui.subs)
            s:ClearAllPoints()
            s:SetPoint("TOPLEFT", SIDE_PAD, -y)
            s.text:SetText(group[1]:upper())
            s.count:SetText(#group[2])
            y = y + SUB_H
            local list = {}
            for k, row in ipairs(group[2]) do list[k] = PetEntry(row, pet, costs) end
            y = y + Glyphs(list, SIDE_PAD, y, width - SIDE_PAD * 2, ui.petTiles, TILE, TILE_GAP) + 8
        end
        y = y + 4
    end
    card:SetHeight(y)
    return y
end

-- The nearest weapon master of your side who teaches a weapon skill.
local function Master(id)
    local T, best, near = ns.Trainers, nil, nil
    if not (T and T.Friendly and T.Distance) then return nil end
    for _, master in ipairs(ns.TrainerData and ns.TrainerData.weapons or {}) do
        if T.Friendly(master) then
            for _, taught in ipairs(master.teaches or {}) do
                if taught == id then
                    local far = T.Distance(master)
                    if not best or far < near then best, near = master, far end
                end
            end
        end
    end
    return best
end

-- The weapon skills: a picture for each still to learn (a skipped one dimmed), and how many there
-- are and what they cost. Pointing at one names the masters who teach it; a click pins the
-- nearest. The ones you know are counted in the heading. Returns the card's height.
local function PaintWeapons(data, width)
    local card = ui.weaponCard
    card:SetWidth(width)
    local list, known, n, sum, same, missing = {}, 0, 0, 0, nil, false
    local weapons = {}
    for _, w in ipairs(data.weapons) do
        if w.known then known = known + 1 else weapons[#weapons + 1] = w end
    end
    table.sort(weapons, function(a, b)
        if (a.skipped and true or false) ~= (b.skipped and true or false) then return not a.skipped end
        return a.name < b.name
    end)
    for k, w in ipairs(weapons) do
        local master = Master(w.id)
        -- Its tooltip a line a fact, as a road step's is: who teaches it, with its cost at the
        -- right; each master and where under it; then what a click and a right-click do.
        local hint = { { "Taught by", w.cost and Compat.Money(w.cost) or nil, "text" } }
        if w.at then
            for who in (w.at .. " or "):gmatch("(.-) or ") do hint[#hint + 1] = { (who:gsub(" in ", ", ", 1)) } end
        else
            hint[#hint + 1] = { "No weapon master seen with it yet. Visit one and jsal.ui will remember." }
        end
        SkipLine(hint, w, master)
        list[k] = { id = w.id, icon = w.icon, skipped = w.skipped, fresh = false, pin = master, hint = hint }
        if not w.skipped then
            n = n + 1
            if w.cost then
                sum = sum + w.cost
                if same == nil then same = w.cost elseif same ~= w.cost then same = false end
            else
                missing = true
            end
        end
    end
    card.note:SetText(known > 0 and (known .. " known") or "")
    local tall = Glyphs(list, SIDE_PAD, 40, width - SIDE_PAD * 2, ui.weaponTiles, TILE, TILE_GAP)
    local words
    if #list == 0 then
        words = "Nothing left to learn from a weapon master."
    elseif n == 0 then
        words = "All skipped."
    else
        words = n .. " to learn"
        if same and not missing then
            words = words .. ",  |cffece6d6" .. Compat.Money(same) .. "|r each"
        elseif sum > 0 then
            words = words .. " for " .. (missing and "at least " or "") .. "|cffece6d6" .. Compat.Money(sum) .. "|r"
        end
    end
    ui.weaponSum:SetText(words)
    -- The words stand right of the pictures where one row of them leaves the room, and under
    -- them where it doesn't.
    local beside = tall == TILE and #list * (TILE + TILE_GAP) + 190 <= width - SIDE_PAD * 2
    ui.weaponSum:ClearAllPoints()
    if tall == 0 then
        ui.weaponSum:SetPoint("TOPLEFT", SIDE_PAD, -40)
    elseif beside then
        ui.weaponSum:SetPoint("RIGHT", card, "TOPRIGHT", -SIDE_PAD, -(40 + TILE / 2))
    else
        ui.weaponSum:SetPoint("TOPLEFT", SIDE_PAD, -(40 + tall + 8))
    end
    local high = tall == 0 and (40 + 30) or (40 + tall + (beside and 14 or 36))
    card:SetHeight(high)
    return high
end

-- The skipped spells: how many and that they're out of the totals, the newest few with Unskip,
-- and "Show all N", which opens them all in the side sheet. Returns the card's height: 0 with
-- none skipped.
local function PaintSkipped(m, width)
    local card = ui.skipCard
    local list = m.skipped
    card:SetShown(#list > 0)
    if #list == 0 then
        Done(ui.skipRows)
        return 0
    end
    card:SetWidth(width)
    card.note:SetText(("%d  ·  not in your totals"):format(#list))
    local y = 40
    for i = 1, math.min(SKIPPED_SHOWN, #list) do
        local r = Take(ui.skipRows)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", SIDE_PAD, -y)
        r:Fill(list[i], width - SIDE_PAD * 2, PriceOf(list[i], m.guess))
        y = y + ROW_H
    end
    Done(ui.skipRows)
    local more = #list > SKIPPED_SHOWN
    ui.showAll:SetShown(more)
    if more then
        ui.showAll.text:SetText(("Show all %d"):format(#list))
        ui.showAll:SetWidth(Style.Wide(ui.showAll.text, 80) + 8)
        ui.showAll:ClearAllPoints()
        ui.showAll:SetPoint("TOPLEFT", SIDE_PAD, -(y + 6))
        y = y + 6 + 24
    end
    card:SetHeight(y + 12)
    return y + 12
end

---------------------------------------------------------------------------
-- The side sheet of every skipped spell: by level, the newest first, each level with its count;
-- a line each with Unskip, and Unskip all at the top. It follows as spells are put back, and
-- closes once the last one is.
---------------------------------------------------------------------------
local function FillSheet(sheet)
    local m = ui.model
    local list = m and m.skipped or {}
    if #list == 0 then return nil end
    sheet:Title("Skipped spells", #list)
    sheet:Note("Not in your totals. Unskip to add one back.")
    if not ui.unskipAll then
        ui.unskipAll = Pill(sheet.line, "Unskip all")
        ui.unskipAll:SetPoint("RIGHT", 0, 0)
        ui.unskipAll:SetScript("OnClick", Guard(function()
            for _, spell in ipairs(ui.model and ui.model.skipped or {}) do Training.Skip(spell.id, false) end
            Changed()
        end))
        ui.sheetHeads = Pool(function()
            local h = CreateFrame("Frame", nil, sheet.body)
            h:SetHeight(28)
            h.text = Style.Text(h, 13, "gold", nil, true)
            h.text:SetPoint("BOTTOMLEFT", 0, 6)
            h.count = Style.Text(h, 12, "muted")
            h.count:SetPoint("BOTTOMRIGHT", 0, 6)
            h.count:SetJustifyH("RIGHT")
            return h
        end)
        ui.sheetRows = Pool(function() return MakeSkipRow(sheet.body) end)
    end
    local sum, missing = Total(list)
    ui.unskipAll:Say(sum > 0 and ("Unskip all  ·  " .. Sum(sum, m.guess, missing)) or "Unskip all")
    sheet.note:SetWidth(math.max(40, sheet.bodyWidth - ui.unskipAll:GetWidth() - 12))
    local width, y = sheet.bodyWidth, 0
    local count = {}
    for _, spell in ipairs(list) do count[spell.level] = (count[spell.level] or 0) + 1 end
    local last
    for _, spell in ipairs(list) do
        if spell.level ~= last then
            last = spell.level
            local h = Take(ui.sheetHeads)
            h:SetWidth(width)
            h:ClearAllPoints()
            h:SetPoint("TOPLEFT", 0, -y)
            h.text:SetText("Level " .. spell.level)
            h.count:SetText(count[spell.level])
            y = y + 28
        end
        local r = Take(ui.sheetRows)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        r:Fill(spell, width, PriceOf(spell, m.guess))
        y = y + ROW_H
    end
    Done(ui.sheetHeads)
    Done(ui.sheetRows)
    return y
end

local function OpenSheet()
    Style.Sheet.Open(ui.page, SHEET_W, FillSheet, "training")
end

---------------------------------------------------------------------------
-- The road to 60: the level you're at in gold, a round sign a visit ahead with what it costs and
-- teaches under it, the next one ringed in gold; more visits than fit fold into one dashed sign
-- before the last. You move along toward the next as your XP fills, the gold behind you.
---------------------------------------------------------------------------
-- A sign: its level in a disc, what the visit costs (and "you're here" or "next visit"), and the
-- spells under it, laid out by Glyphs. Pointing at the sign says how many spells and what they
-- cost to the copper.
local function MakeStop()
    local s = CreateFrame("Frame", nil, ui.roadCard)
    -- Above the road's band: both are the card's children, and at one level the game may draw
    -- the band over the sign.
    s:SetFrameLevel(ui.roadCard:GetFrameLevel() + 4)
    s.sign = CreateFrame("Frame", nil, s)
    s.sign:SetSize(SIGN, SIGN)
    s.sign:SetPoint("TOP")
    s.disc = Style.Circle(s.sign, "well", "lineStrong")
    s.level = Style.Text(s.sign, 14, "text", nil, true)
    s.level:SetPoint("CENTER")
    s.level:SetJustifyH("CENTER")
    s.cost = Style.Text(s, 12, "text", nil, true)
    s.cost:SetPoint("TOP", 0, -(SIGN + 6))
    s.cost:SetJustifyH("CENTER")
    s.sign:EnableMouse(true)
    s.sign:SetScript("OnEnter", Guard(function(self)
        if not self.title then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.title)
        if self.line then GameTooltip:AddLine(self.line, 1, 1, 1) end
        GameTooltip:Show()
    end))
    s.sign:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    -- The folded sign's dashed ring, made the first time a road folds.
    function s:Dashes(on)
        if on and not self.dashes then
            self.dashes = {}
            local r = SIGN / 2 - 1
            for i = 1, 12 do
                local t = self.sign:CreateTexture(nil, "ARTWORK")
                t:SetColorTexture(Style.Color("muted"))
                t:SetSize(1.5, 4)
                local a = math.rad((i - 1) * 30)
                t:SetPoint("CENTER", self.sign, "CENTER", r * math.sin(a), r * math.cos(a))
                t:SetRotation(-a)
                self.dashes[i] = t
            end
        end
        for _, t in ipairs(self.dashes or {}) do t:SetShown(on) end
    end
    return s
end

-- The spells under a sign: words for a count and a sum.
local function Counted(list, exact, missing)
    local count, free = 0, 0
    for _, spell in ipairs(list) do
        if not spell.skipped and spell.source ~= "beast" then
            if Free(spell) then free = free + 1 else count = count + 1 end
        end
    end
    if count == 0 and free > 0 then return nil end
    local words = ("%d spell%s"):format(count, count == 1 and "" or "s")
    if exact > 0 then words = words .. (missing and " from " or " for ") .. Compat.Money(exact) end
    return words
end

-- The road's signs, from the level you're at: each { level, list, own, fold, from, to, count }.
local function Signs(m)
    local own = {}
    for _, spell in ipairs(m.now) do if spell.source ~= "beast" then own[#own + 1] = spell end end
    local signs = { { level = m.level, list = own, own = true } }
    local ahead = m.levels
    local n = #ahead
    local folded = n > MOST_AHEAD
    for i = 1, folded and (MOST_AHEAD - 2) or n do signs[#signs + 1] = { level = ahead[i], list = m.ahead[ahead[i]] } end
    if folded then
        local fold = { fold = true, from = ahead[MOST_AHEAD - 1], to = ahead[n - 1], count = n - MOST_AHEAD + 1, list = {} }
        for i = MOST_AHEAD - 1, n - 1 do
            for _, spell in ipairs(m.ahead[ahead[i]]) do fold.list[#fold.list + 1] = spell end
        end
        signs[#signs + 1] = fold
        signs[#signs + 1] = { level = ahead[n], list = m.ahead[ahead[n]] }
    end
    return signs
end

-- Paints the road from `top`, in at most `room` of height; returns the card's height.
local function PaintRoad(m, top, room)
    local card = ui.roadCard
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", 0, -top)
    local signs = Signs(m)
    local nothing = #signs == 1 and #signs[1].list == 0
    ui.roadNote:SetText(m.rest > 0 and ("·  " .. Sum(m.rest, m.guess, m.restUnknown > 0) .. " in all") or "")
    ui.roadEmpty:SetShown(nothing)
    ui.band:SetShown(not nothing and #signs > 1)
    -- Each sign has a slot as wide as the road shares out, at most SLOT_MOST; a short road still
    -- runs the card, its signs spread from the first slot to the last.
    local inner = ui.width - SIDE_PAD * 2
    local pitch = math.min(SLOT_MOST, inner / #signs)
    local step = #signs > 1 and (inner - pitch) / (#signs - 1) or 0
    local per = math.min(ACROSS, math.max(1, math.floor((pitch - 8 + GLYPH_GAP) / (GLYPH + GLYPH_GAP))))
    local rowsMost = math.max(1, math.floor((room - (ROAD_HEAD + SIGN + 6 + 30 + 8 + 14) + GLYPH_GAP) / (GLYPH + GLYPH_GAP)))
    local deepest = ROAD_HEAD + SIGN + 6
    for i, sign in ipairs(nothing and {} or signs) do
        local s = Take(ui.stops)
        local left = SIDE_PAD + (i - 1) * step
        s:SetSize(pitch, SIGN)
        s:ClearAllPoints()
        s:SetPoint("TOPLEFT", left, -ROAD_HEAD)
        local ring = not sign.own and not sign.fold and sign.level == m.nextVisit and sign.level < 60
        local cost, exact, missing = RoadCost(sign.list, m.guess)
        local tag
        if sign.own then
            tag = Style.Tint("gold") .. "you're here|r"
            s.disc:Paint("gold", "gold")
            s.level:SetTextColor(Style.Color("onGold"))
            s.sign.title = "You're here: level " .. m.level
        elseif sign.fold then
            tag = Style.Tint("muted") .. ("levels %d\226\128\147%d"):format(sign.from, sign.to) .. "|r"
            s.disc:Paint("titleBar", "titleBar")
            s.level:SetTextColor(Style.Color("muted"))
            s.sign.title = ("Levels %d to %d: %d visits"):format(sign.from, sign.to, sign.count)
        else
            tag = ring and (Style.Tint("gold") .. "next visit|r") or nil
            s.disc:Paint("well", ring and "gold" or "lineStrong")
            s.level:SetTextColor(Style.Color(ring and "gold" or "text"))
            s.sign.title = (ring and "Your next visit: level " or "Level ") .. sign.level
        end
        -- The next visit's ring is two wide: the fill sits a pixel further in.
        local inset = ring and 2 or 1
        s.disc.fill:ClearAllPoints()
        s.disc.fill:SetPoint("TOPLEFT", inset, -inset)
        s.disc.fill:SetPoint("BOTTOMRIGHT", -inset, inset)
        s:Dashes(sign.fold == true)
        s.level:SetText(sign.fold and ("+" .. sign.count) or sign.level)
        s.sign.line = Counted(sign.list, exact, missing)
        -- What it costs, and its tag on the same line where they fit; the tag under it where not.
        local words = cost .. ((cost ~= "" and tag) and "  " or "") .. (tag or "")
        s.cost:SetWidth(0)
        s.cost:SetText(words)
        local lines = 1
        if tag and cost ~= "" and Style.Wide(s.cost, #words * 6) > pitch - 4 then
            s.cost:SetText(cost .. "\n" .. tag)
            lines = 2
        end
        s.cost:SetWidth(pitch - 2)
        local y = ROAD_HEAD + SIGN + 6 + lines * 15 + 6
        if not sign.fold and #sign.list > 0 then
            local wide = math.min(per, #sign.list) * (GLYPH + GLYPH_GAP) - GLYPH_GAP
            local tall = Glyphs(sign.list, left + (pitch - wide) / 2, y, wide, ui.glyphs, GLYPH, GLYPH_GAP, rowsMost, ui.mores)
            y = y + tall
        end
        deepest = math.max(deepest, y)
        sign.x = left + pitch / 2
    end
    Done(ui.stops)
    Done(ui.glyphs)
    Done(ui.mores)
    -- The band runs from the first sign to the last.
    if #signs > 1 and not nothing then
        ui.bandFrom, ui.bandTo = signs[1].x - SIGN / 2 - 6, signs[#signs].x + SIGN / 2 + 6
        ui.band:ClearAllPoints()
        ui.band:SetPoint("TOPLEFT", ui.bandFrom, -(ROAD_HEAD + (SIGN - BAND_H) / 2))
        ui.band:SetWidth(ui.bandTo - ui.bandFrom)
        ui.youFrom, ui.youTo = signs[1].x + SIGN / 2 + 6, signs[2].x - SIGN / 2 - 6
        ui.roadNext = signs[2].level or signs[2].from
    else
        ui.roadNext = nil
    end
    ui.PaintYou()
    local high = nothing and (ROAD_HEAD + 30) or (deepest + 12)
    card:SetHeight(high)
    return high
end

-- How far along from your level to the next visit's, by level and XP.
function ui.Along(level, xp, most, nextStop)
    if not nextStop then return 0 end
    local at = level + ((most or 0) > 0 and math.min(1, (xp or 0) / most) or 0)
    return math.max(0, math.min(1, (at - level) / math.max(1, nextStop - level)))
end

-- The gold from the road's start to where you are, with a gold mark riding at its end.
function ui.PaintYou()
    local nextStop = ui.roadNext
    ui.done:SetShown(nextStop ~= nil)
    ui.you:SetShown(nextStop ~= nil)
    if not nextStop then return end
    local along = ui.Along(UnitLevel("player") or 1, UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0, nextStop)
    local reach = ui.youFrom + along * math.max(0, ui.youTo - ui.youFrom)
    ui.done:SetWidth(math.max(12, reach - ui.bandFrom))
    ui.you:ClearAllPoints()
    ui.you:SetPoint("CENTER", ui.band, "LEFT", reach - ui.bandFrom, 0)
end

---------------------------------------------------------------------------
-- Everything, in order.
---------------------------------------------------------------------------
local function Paint()
    local data = Training.Read()
    ui.model = nil
    local shown = data ~= nil
    ui.leftScroll:SetShown(shown)
    ui.rightScroll:SetShown(shown)
    ui.roadCard:SetShown(shown)
    ui.foot:SetShown(shown)
    if not data then
        ui.title:SetText("No spell list for this class yet")
        ui.sub:SetText("")
        ui.after:Hide()
        ui.pin:SetKind("plain")
        ui.pin:Disable()
        Style.Sheet.Close()
        return
    end
    local pet = Training.Pet()
    local m = Gather(data, pet)
    ui.model = m
    -- The columns have what's left over the road at its least and the foot; the trainers' cards
    -- go two across when they'd need more, and a column longer still (a visit of very many
    -- spells) scrolls inside itself, so nothing else does.
    local roadLeast = ROAD_HEAD + SIGN + 6 + 30 + 8 + GLYPH + 14
    local room = ui.height - TOP - CARD_GAP - roadLeast - CARD_GAP - FOOT_H
    local leftH = PaintLeft(m)
    local afterH = PaintAfter(m)
    if leftH + afterH > room then leftH = PaintLeft(m, true) end
    PaintTop(m)
    local rightW = ui.width - LEFT_W - GAP - 8
    local rightH = PaintPet(pet, data, rightW)
    local y = rightH > 0 and (rightH + CARD_GAP) or 0
    ui.weaponCard:ClearAllPoints()
    ui.weaponCard:SetPoint("TOPLEFT", 0, -y)
    y = y + PaintWeapons(data, rightW)
    local skipH = PaintSkipped(m, rightW)
    if skipH > 0 then
        ui.skipCard:ClearAllPoints()
        ui.skipCard:SetPoint("TOPLEFT", 0, -(y + CARD_GAP))
        y = y + CARD_GAP + skipH
    end
    Done(ui.subs)
    Done(ui.petTiles)
    Done(ui.weaponTiles)
    -- A pixel to spare where it all fits, so rounding never makes a column scroll for nothing.
    local leftShown = math.max(40, math.min(leftH + 1, room - afterH))
    ui.leftScroll:SetHeight(leftShown)
    ui.leftList:SetHeight(math.max(1, leftH))
    ui.leftScroll:UpdateScrollChildRect()
    ui.leftScroll:Place()
    local rightShown = math.max(40, math.min(y + 1, room))
    ui.rightScroll:SetHeight(rightShown)
    ui.rightList:SetHeight(math.max(1, y))
    ui.rightScroll:UpdateScrollChildRect()
    ui.rightScroll:Place()
    -- The road right under the taller column, the page's gap between; the foot under the road.
    local bottom = TOP + math.max(leftShown + afterH, rightShown)
    local roadTop = bottom + CARD_GAP
    local roadH = PaintRoad(m, roadTop, ui.height - roadTop - CARD_GAP - FOOT_H)
    ui.foot:ClearAllPoints()
    ui.foot:SetPoint("TOPLEFT", 0, -(roadTop + roadH + CARD_GAP))
    if Style.Sheet.IsOpen("training") then Style.Sheet.Refresh() end
end

Window.Page("training", function(page)
    ui.page, ui.width, ui.height = page, Window.fullWidth, Window.contentHeight
    local width = ui.width
    -- The top: what's ready and what it costs; your gold and level; the map button.
    ui.title = Style.Text(page, 23, "text", nil, true)
    ui.title:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -8)
    ui.title:SetWidth(width - 260)
    ui.title:SetWordWrap(false)
    ui.sub = Style.Text(page, 13, "muted")
    ui.sub:SetPoint("TOPLEFT", ui.title, "BOTTOMLEFT", 0, -6)
    ui.sub:SetWidth(width - 260)
    ui.sub:SetWordWrap(false)
    ui.pin = Style.Button(page, "Show trainer on map", "primary", 230)
    ui.pin:SetHeight(32)
    ui.pin:SetPoint("TOPRIGHT", page.heading, "BOTTOMLEFT", width, -6)
    -- One pin at a time is all the map holds: with two trainers to see, each click shows the next.
    ui.pin:SetScript("OnClick", Guard(function()
        local pins = ui.pins or {}
        if #pins == 0 or not ns.Trainers then return end
        ui.pinAt = (ui.pinAt or 0) % #pins + 1
        ns.Trainers.Pin(pins[ui.pinAt])
    end))
    ui.pin:HookScript("OnEnter", Guard(function(self)
        local pins = ui.pins or {}
        if #pins < 2 then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("One trainer at a time")
        for _, t in ipairs(pins) do GameTooltip:AddLine(t.name, 1, 1, 1) end
        GameTooltip:AddLine("Click again for the next", 0.6, 0.59, 0.53)
        GameTooltip:Show()
    end))
    ui.pin:HookScript("OnLeave", Guard(function() GameTooltip:Hide() end))

    -- At the left, the trainers' cards, in a list that scrolls only on a day too full for the page.
    ui.leftScroll, ui.leftList = Style.Scroller(page, LEFT_W, 300, nil, 6)
    ui.leftScroll:SetPoint("TOPLEFT", 0, -TOP)
    ui.cards = Pool(function() return MakeCard(ui.leftList) end)
    ui.after = Style.Text(page, 13, "text")
    ui.after:SetPoint("TOPRIGHT", ui.leftScroll, "BOTTOMRIGHT", -2, -8)
    ui.after:SetJustifyH("RIGHT")
    ui.after:SetWordWrap(false)

    -- At the right, the pet, the weapon skills and the skipped spells.
    local rightW = width - LEFT_W - GAP - 8
    ui.rightScroll, ui.rightList = Style.Scroller(page, rightW, 300, nil, 6)
    ui.rightScroll:SetPoint("TOPLEFT", LEFT_W + GAP, -TOP)
    local function SideCard(title)
        local c = CreateFrame("Frame", nil, ui.rightList)
        c:SetWidth(rightW)
        Style.Box(c, 6, "well", "cardLine")
        Heading(c)
        c.title:SetText(title)
        return c
    end
    ui.petCard = SideCard("YOUR PET")
    ui.petCard:SetPoint("TOPLEFT", 0, 0)
    ui.petNone = Style.Text(ui.petCard, 13, "muted")
    ui.petNone:SetPoint("TOPLEFT", SIDE_PAD, -40)
    ui.petNone:SetText("Call your pet to see what it can learn.")
    ui.subs = Pool(MakeSub)
    ui.petTiles = Pool(function() return MakeGlyph(ui.petCard, TILE) end)
    ui.weaponCard = SideCard("WEAPON SKILLS")
    ui.weaponSum = Style.Text(ui.weaponCard, 12, "muted")
    ui.weaponTiles = Pool(function() return MakeGlyph(ui.weaponCard, TILE) end)
    ui.skipCard = SideCard("SKIPPED")
    ui.skipRows = Pool(function() return MakeSkipRow(ui.skipCard) end)
    ui.showAll = CreateFrame("Button", nil, ui.skipCard)
    ui.showAll:SetHeight(22)
    ui.showAll.text = Style.Text(ui.showAll, 13, "gold", nil, true)
    ui.showAll.text:SetPoint("LEFT")
    ui.showAll:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("goldHover")) end))
    ui.showAll:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    ui.showAll:SetScript("OnClick", Guard(OpenSheet))

    -- Across the page, the road to 60, in a card.
    ui.roadCard = CreateFrame("Frame", nil, page)
    ui.roadCard:SetWidth(width)
    Style.Box(ui.roadCard, 6, "well", "cardLine")
    ui.roadTitle = Style.Text(ui.roadCard, 12, "gold", nil, true)
    ui.roadTitle:SetPoint("TOPLEFT", SIDE_PAD, -14)
    ui.roadTitle:SetText("YOUR ROAD TO 60")
    ui.roadNote = Style.Text(ui.roadCard, 12, "muted")
    ui.roadNote:SetPoint("LEFT", ui.roadTitle, "RIGHT", 8, 0)
    ui.roadNote:SetWordWrap(false)
    ui.roadEmpty = Style.Text(ui.roadCard, 13, "muted")
    ui.roadEmpty:SetPoint("TOPLEFT", SIDE_PAD, -ROAD_HEAD)
    ui.roadEmpty:SetText("Nothing left to learn on the way to 60.")
    ui.band = CreateFrame("Frame", nil, ui.roadCard)
    ui.band:SetHeight(BAND_H)
    Style.PillBox(ui.band, "titleBar", "lineStrong")
    ui.done = CreateFrame("Frame", nil, ui.band)
    ui.done:SetPoint("TOPLEFT", 1, -1)
    ui.done:SetHeight(BAND_H - 2)
    Style.Cap(ui.done, 9, "needFill", "LEFT")
    -- The mark has a layer of its own over the gold, so it shows when there's no gold yet.
    local markLayer = CreateFrame("Frame", nil, ui.band)
    markLayer:SetAllPoints()
    markLayer:SetFrameLevel((ui.done:GetFrameLevel() or 0) + 1)
    ui.you = markLayer:CreateTexture(nil, "ARTWORK")
    ui.you:SetColorTexture(Style.Color("gold"))
    ui.you:SetSize(12, 12)
    ui.you:SetRotation(math.rad(45))
    ui.stops = Pool(MakeStop)
    ui.glyphs = Pool(function() return MakeGlyph(ui.roadCard, GLYPH) end)
    ui.mores = Pool(function()
        local t = Style.Text(ui.roadCard, 11, "muted", nil, true)
        t:SetJustifyH("CENTER")
        return t
    end)

    -- At the foot, what the marks mean, in one line.
    ui.foot = CreateFrame("Frame", nil, page)
    ui.foot:SetSize(width, FOOT_H)
    Style.Box(ui.foot, 6, "window", "cardLine")
    ui.legend = Style.Text(ui.foot, 12, "muted")
    ui.legend:SetPoint("LEFT", 14, 0)
    ui.legend:SetWidth(width - 28)
    ui.legend:SetWordWrap(false)
    ui.legend:SetText("A gold frame is a spell new to you; the number is its rank. Point at a spell to see what it does or to skip it."
        .. " Skipped spells stay on the road, dimmed, and out of every total.")

    page.Refresh = function() Paint() end
    local events = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_MONEY", "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "TRAINER_CLOSED", "MERCHANT_CLOSED",
                             "UNIT_PET", "UNIT_LEVEL", "CRAFT_CLOSE", "UNIT_PET_TRAINING_POINTS" }) do
        -- pcall: not every client has the Beast Training window's events.
        pcall(events.RegisterEvent, events, event)
    end
    -- A burst of news is one repaint: each spell bought at a trainer brings several of these,
    -- and each asked for a repaint of its own. And a pet's news counts only when it's yours.
    local queued = false
    events:RegisterEvent("PLAYER_XP_UPDATE")
    events:SetScript("OnEvent", Guard(function(_, event, unit)
        unit = Compat.Plain(unit)
        -- XP moves the road's gold, and nothing else on the page.
        if event == "PLAYER_XP_UPDATE" then
            if page:IsVisible() then xpcall(ui.PaintYou, ns.Report) end
            return
        end
        if event == "UNIT_LEVEL" and unit ~= "pet" then return end
        if event == "UNIT_PET" and unit and unit ~= "player" then return end
        if queued or not page:IsVisible() then return end
        queued = true
        Compat.After(0.3, function()
            queued = false
            if page:IsVisible() then xpcall(Paint, ns.Report) end
        end)
    end))
end, nil, true)
