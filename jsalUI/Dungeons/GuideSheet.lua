-- The Dungeon guide's boss sheet, on the Map tab: a click on a boss's sign or its row in the list opens the
-- shared side sheet (Style.Sheet) over the boss list, exactly as wide as it, so the map stays whole and every
-- sign on it stays live (another sign swaps the sheet). The open boss's sign is ringed in gold. At its top the
-- boss; under it its floor and whether you've killed it ("Floor 2 · not killed yet"), and ‹ 3 of 7 › to step
-- through the bosses without closing. LOOT is the boss card's own lines (Bosses and loot's model, B.Model), in
-- its order and look, at the sheet's width: a name wraps, never cut; then its ALSO DROPS strip. QUESTS IN YOUR
-- LOG: each quest in your log that needs the boss (the one door, Dungeons.Held), its objective as the game words
-- it, and the other bosses it needs. At its foot, "See it on Bosses and loot ›", the card itself. It closes with
-- the window, on another tab and on another dungeon.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat = ns.Style, ns.Compat

-- Exactly over the map's boss list: the window's width less the map's and the gap before the list.
local SHEET_W, KEY = 344, "dungeonboss"
-- A loot line at least, its picture, the bar under its drop chance, a small picture on the strip.
local LINE_H, ICON, METER_W, SMALL = 46, 32, 52, 24
local HEAD_H, GAP, FOOT_H = 22, 18, 48
local KILLED_TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12|t"
local ARROW = "\226\128\186"

ns.DungeonGuide = ns.DungeonGuide or {}

-- "A", "A and B", "A, B and C".
local function Listed(names)
    if #names <= 1 then return names[1] or "" end
    return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- Made once, as the guide is built: puts guide.Sheet(k) (open the sheet on a boss; false when it can't be) and
-- guide.SheetKeep(d, tab) (after each paint: closed off this dungeon's map, else drawn again) on `guide`.
function ns.DungeonGuide.Sheet(guide, Kit)
    local ItemInfo, B, D = Kit.ItemInfo, guide.B, ns.Dungeons
    if not (Style.Sheet and B and B.Model) then return end
    -- The sheet's own parts, made the first time it opens and reused: `S.d` and `S.k` are the dungeon and boss
    -- shown.
    local S = { lines = {}, smalls = {}, quests = {} }

    local function Head(parent, words)
        local h = Style.Text(parent, 11, "gold", nil, true)
        h:SetText(words)
        return h
    end

    -- A loot line: the card's own look, a picture in its quality's colour, the name (wrapping), its tag, what
    -- it is under it, and at the right the drop chance over its small gold bar.
    local function Line(i)
        if S.lines[i] then return S.lines[i] end
        local it = CreateFrame("Frame", nil, S.body)
        it.rule = Style.Rule(it, "TOP", "line")
        it.line = it:CreateTexture(nil, "BORDER")
        it.line:SetSize(ICON, ICON)
        it.line:SetPoint("TOPLEFT", 0, -7)
        it.icon = it:CreateTexture(nil, "ARTWORK")
        it.icon:SetPoint("TOPLEFT", it.line, "TOPLEFT", 1, -1)
        it.icon:SetPoint("BOTTOMRIGHT", it.line, "BOTTOMRIGHT", -1, 1)
        it.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        it.name = Style.Text(it, 14, "text")
        it.name:SetPoint("TOPLEFT", ICON + 12, -7)
        it.name:SetWordWrap(true)
        it.tag = Style.Tag(it, "", "green", true)
        it.slot = Style.Text(it, 12, "muted")
        it.slot:SetWordWrap(false)
        it.chance = Style.Text(it, 13, "text", nil, true)
        it.chance:SetPoint("TOPRIGHT", 0, -9)
        it.chance:SetJustifyH("RIGHT")
        it.track = it:CreateTexture(nil, "BORDER")
        it.track:SetColorTexture(Style.Color("line"))
        it.track:SetSize(METER_W, 4)
        it.track:SetPoint("TOPRIGHT", 0, -31)
        it.fill = it:CreateTexture(nil, "ARTWORK")
        it.fill:SetColorTexture(Style.Color("gold"))
        it.fill:SetHeight(4)
        it.fill:SetPoint("LEFT", it.track, "LEFT", 0, 0)
        it:EnableMouse(true)
        it:SetScript("OnEnter", Guard(function(self)
            if not self.item then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetItemByID(self.item)
            for _, line in ipairs(self.more or {}) do GameTooltip:AddLine(line, 0.6, 0.59, 0.53, true) end
            GameTooltip:Show()
        end))
        it:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        Style.Hover(it)
        S.lines[i] = it
        return it
    end

    -- A small picture on the ALSO DROPS strip, grey, its tooltip the game's with how often it drops.
    local function Small(i)
        if S.smalls[i] then return S.smalls[i] end
        local s = CreateFrame("Frame", nil, S.body)
        s:SetSize(SMALL, SMALL)
        Style.Fill(s, "lineStrong")
        s.icon = s:CreateTexture(nil, "ARTWORK")
        s.icon:SetPoint("TOPLEFT", 1, -1)
        s.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        s.icon:SetDesaturated(true)
        s:SetAlpha(0.55)
        s:EnableMouse(true)
        s:SetScript("OnEnter", Guard(function(self)
            if not self.item then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetItemByID(self.item)
            if self.chance then GameTooltip:AddLine(("Drops %d%% of the time."):format(self.chance), 0.6, 0.59, 0.53) end
            GameTooltip:Show()
        end))
        s:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
        S.smalls[i] = s
        return s
    end

    -- A quest in your log that needs the boss: the game's quest mark and its name, the objective as the game
    -- words it, and the other bosses it needs.
    local function Quest(i)
        if S.quests[i] then return S.quests[i] end
        local q = CreateFrame("Frame", nil, S.body)
        q.mark = q:CreateTexture(nil, "ARTWORK")
        q.mark:SetSize(14, 14)
        q.mark:SetPoint("TOPLEFT", 0, -1)
        q.mark:SetTexture(Kit.ACTIVE_MARK)
        q.name = Style.Text(q, 13, "gold", nil, true)
        q.name:SetPoint("TOPLEFT", 24, 0)
        q.name:SetWordWrap(true)
        q.what = Style.Text(q, 13, "text")
        q.what:SetWordWrap(true)
        q.also = Style.Text(q, 12, "muted")
        q.also:SetWordWrap(true)
        S.quests[i] = q
        return q
    end

    -- A text's height once set at its width; a line's worth where the game can't say yet.
    local function High(text, least)
        local h = text.GetStringHeight and text:GetStringHeight()
        return math.max(least or 0, (type(h) == "number" and h > 0) and math.ceil(h) or 16)
    end

    -- The line under the title: the floor and kill words at the left, ‹ n of N › at the right.
    local function Stepper(sheet)
        if S.step then return S.step end
        local step = CreateFrame("Frame", nil, sheet.line)
        step:SetSize(110, 26)
        step:SetPoint("RIGHT", 0, 0)
        local function Arrow(words, by, point)
            local b = Style.Button(step, words, "plain", 26)
            b:SetHeight(26)
            b:SetPoint(point, 0, 0)
            b:SetScript("OnClick", Guard(function()
                local d = S.d
                if not (d and S.k) then return end
                local n = #d.bosses
                guide.Sheet((S.k - 1 + by) % n + 1)
            end))
            return b
        end
        step.back = Arrow("\226\128\185", -1, "LEFT")
        step.on = Arrow(ARROW, 1, "RIGHT")
        step.count = Style.Text(step, 13, "secondary")
        step.count:SetPoint("CENTER")
        step.count:SetJustifyH("CENTER")
        S.step = step
        return step
    end

    local function Foot(sheet)
        if S.foot then return S.foot end
        local link = CreateFrame("Button", nil, sheet.foot)
        link:SetPoint("TOPLEFT", 24, 0)
        link:SetPoint("BOTTOMRIGHT", -24, 0)
        link.text = Style.Text(link, 13, "gold", nil, true)
        link.text:SetPoint("LEFT")
        link.text:SetText("See it on Bosses and loot " .. ARROW)
        link:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("goldHover")) end))
        link:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
        link:SetScript("OnClick", Guard(function()
            local k = S.k
            Style.Sheet.Close()
            if k then guide.ToBoss(k) end
        end))
        S.foot = link
        return link
    end

    -- The loot, from the top of the body: returns the height it takes.
    local function Loot(m, width, y)
        S.lootHead = S.lootHead or Head(S.body, "LOOT")
        S.lootNote = S.lootNote or Style.Text(S.body, 12, "muted")
        S.lootHead:ClearAllPoints()
        S.lootHead:SetPoint("TOPLEFT", 0, -y)
        S.lootNote:ClearAllPoints()
        S.lootNote:SetPoint("TOPRIGHT", 0, -y)
        S.lootNote:SetJustifyH("RIGHT")
        local better = 0
        for _, entry in ipairs(m.lines) do if entry.better then better = better + 1 end end
        S.lootNote:SetText(better > 0 and ("%d better for you"):format(better) or "")
        y = y + HEAD_H
        S.none = S.none or Style.Text(S.body, 13, "muted")
        S.none:SetShown(m.none == true)
        if m.none then
            S.none:SetWidth(width)
            S.none:ClearAllPoints()
            S.none:SetPoint("TOPLEFT", 0, -y)
            S.none:SetText("No loot known yet. Fills in when you or a guildmate with jsal.ui loots this boss.")
            y = y + High(S.none) + 6
        end
        local nameW = width - ICON - 12 - METER_W - 12
        for i, entry in ipairs(m.lines) do
            local it = Line(i)
            it:SetWidth(width)
            it.item = entry.id
            local name, _, quality, _, req, _, subclass, _, equipLoc, texture, classID, subclassID = ItemInfo(entry.id)
            local q = quality or entry.item.q or 1
            local hex = Style.Quality(q)
            local star = entry.starred and ns.Gear and ns.Gear.STAR
            it.name:SetWidth(nameW)
            it.name:SetText(("|cff%s%s|r"):format(hex, name or entry.item.n or "...") .. (star and ("  " .. star) or ""))
            it.line:SetColorTexture(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
            it.icon:SetTexture(texture or Compat.ItemIcon(entry.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
            -- The card's tag: how much better than what you wear, or worse for a starred piece you've passed.
            local words
            if entry.better then
                local pct = math.floor((entry.gain or 0) * 100 + 0.5)
                words = pct < 1 and "under 1%" or ("+" .. pct .. "%")
                it.tag:Tone("green")
            elseif entry.loss then
                local pct = math.floor(-entry.loss * 100 + 0.5)
                words = pct < 1 and "a little worse" or ("-" .. pct .. "%")
                it.tag:Tone("red")
            end
            it.tag:SetShown(words ~= nil)
            local nameH = High(it.name, 17)
            it.tag:ClearAllPoints()
            local slotX = ICON + 12
            if words then
                it.tag:Say(words)
                local wide = it.name.GetStringWidth and it.name:GetStringWidth()
                if nameH <= 18 and type(wide) == "number" and wide + 8 + it.tag.wide <= nameW then
                    it.tag:SetPoint("LEFT", it.name, "TOPLEFT", wide + 8, -9)
                else
                    -- No room after a long name: it leads the line under it.
                    it.tag:SetPoint("TOPLEFT", ICON + 12, -(7 + nameH + 2))
                    slotX = slotX + it.tag.wide + 6
                end
            end
            it.slot:ClearAllPoints()
            it.slot:SetPoint("TOPLEFT", slotX, -(7 + nameH + 3))
            it.slot:SetWidth(math.max(20, width - slotX - METER_W - 12))
            it.slot:SetText(B.Second(entry, req, subclass, equipLoc, classID, subclassID))
            local chance = entry.chance or entry.guessed
            it.chance:SetText(chance and ("%d%%"):format(chance) or "")
            it.track:SetShown(chance ~= nil)
            it.fill:SetShown(chance ~= nil)
            if chance then it.fill:SetWidth(math.max(1, METER_W * math.min(100, chance) / 100)) end
            it.more = entry.starred and { "Starred in your Gear plan." } or nil
            local h = math.max(LINE_H, 7 + nameH + 3 + 16 + 8)
            it:SetHeight(h)
            it.rule:SetShown(i > 1)
            it:ClearAllPoints()
            it:SetPoint("TOPLEFT", 0, -y)
            it:Show()
            y = y + h
        end
        for i = #m.lines + 1, #S.lines do S.lines[i]:Hide() end
        -- The rest, small: the strip's label, then its pictures, a row more when they don't fit.
        S.strip = S.strip or Style.Text(S.body, 10, "muted", nil, true)
        S.strip:SetShown(#m.strip > 0)
        if #m.strip > 0 then
            y = y + 10
            S.strip:SetText(("ALSO DROPS %d"):format(#m.strip))
            S.strip:ClearAllPoints()
            S.strip:SetPoint("TOPLEFT", 0, -(y + 7))
            local x0 = (B.Wide and B.Wide(("ALSO DROPS %d"):format(#m.strip)) or 70) + 12
            local x, row = x0, 0
            for i, entry in ipairs(m.strip) do
                if x + SMALL > width then x, row = x0, row + SMALL + 4 end
                local s = Small(i)
                s.item, s.chance = entry.id, entry.chance or entry.guessed
                local _, _, _, _, _, _, _, _, _, texture = ItemInfo(entry.id)
                s.icon:SetTexture(texture or Compat.ItemIcon(entry.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
                s:ClearAllPoints()
                s:SetPoint("TOPLEFT", x, -(y + row))
                s:Show()
                x = x + SMALL + 4
            end
            y = y + row + SMALL
        end
        for i = #m.strip + 1, #S.smalls do S.smalls[i]:Hide() end
        return y
    end

    -- The quests in your log that need the boss, under the loot: returns where the body ends.
    local function Quests(d, k, width, y)
        local shown = 0
        for _, q in ipairs(D.Held(d)) do
            local mine, others, named = {}, {}, {}
            for _, o in ipairs(q.objectives) do
                if o.boss == k then
                    mine[#mine + 1] = o.text
                elseif o.boss and not named[o.boss] then
                    named[o.boss] = true
                    local b = d.bosses[o.boss]
                    others[#others + 1] = b and (b[3] or b[2]) or nil
                end
            end
            if #mine > 0 then
                shown = shown + 1
                if shown == 1 then
                    S.questHead = S.questHead or Head(S.body, "QUESTS IN YOUR LOG")
                    y = y + GAP
                    S.questHead:ClearAllPoints()
                    S.questHead:SetPoint("TOPLEFT", 0, -y)
                    S.questHead:Show()
                    y = y + HEAD_H + 4
                end
                local row = Quest(shown)
                row:SetWidth(width)
                row.name:SetWidth(width - 24)
                row.name:SetText(q.name)
                local h = High(row.name)
                row.what:SetWidth(width - 24)
                row.what:ClearAllPoints()
                row.what:SetPoint("TOPLEFT", 24, -(h + 3))
                row.what:SetText(table.concat(mine, "\n"))
                h = h + 3 + High(row.what)
                row.also:SetShown(#others > 0)
                if #others > 0 then
                    row.also:SetWidth(width - 24)
                    row.also:ClearAllPoints()
                    row.also:SetPoint("TOPLEFT", 24, -(h + 3))
                    row.also:SetText("Also needs " .. Listed(others))
                    h = h + 3 + High(row.also)
                end
                row:SetHeight(h)
                row:ClearAllPoints()
                row:SetPoint("TOPLEFT", 0, -y)
                row:Show()
                y = y + h + 12
            end
        end
        if shown == 0 and S.questHead then S.questHead:Hide() end
        for i = shown + 1, #S.quests do S.quests[i]:Hide() end
        return y
    end

    -- What the sheet stands over, hidden while it's open and shown again as it closes: the page's tabs and the
    -- quests' line under them (the map's own list is hidden by the map, while a boss is open on it). Covered,
    -- they show nothing, and aren't drawn for nothing.
    local function Cover(on)
        if guide.tabs then guide.tabs:SetShown(not on) end
        local line = guide.Q and guide.Q.line
        if on then
            S.lineHidden = (line and line:IsShown()) and true or false
            if line then line:Hide() end
        else
            if line and S.lineHidden then line:Show() end
            S.lineHidden = nil
        end
    end

    -- What the sheet shows of the open boss: its title, its line and foot, and its body; its height.
    local function Fill(sheet)
        local d, k = S.d, S.k
        local b = d and k and d.bosses[k]
        if not b then return nil end
        S.body = sheet.body
        if not S.hooked then
            -- However it closes (its cross, Escape, another sheet, the page hidden), the ring goes from the map.
            S.hooked = true
            sheet:HookScript("OnHide", Guard(function()
                if Style.Sheet.IsOpen(KEY) or S.lineHidden == nil then return end
                Cover(false)
                if guide.mapPane then guide.mapPane:Open(nil) end
            end))
        end
        sheet:Title(b[3] or b[2])
        local Map, maps = ns.DungeonMap, ns.DungeonMaps and ns.DungeonMaps[d.id]
        local place = Map and Map.Place and Map.Place(d, k)
        local bits = {}
        local floors = 0
        for _, on in ipairs(maps and maps.floors or {}) do if on == true then floors = floors + 1 end end
        if place and floors > 1 then bits[1] = Map.Floor(maps, place[1]) end
        local killed = D.KillCount(b[2], guide.Kills and guide.Kills() or nil, b[3]) > 0
        bits[#bits + 1] = killed and ("killed " .. KILLED_TICK) or "not killed yet"
        local words = table.concat(bits, " \194\183 ")
        sheet:Note(words:sub(1, 1):upper() .. words:sub(2))
        local step = Stepper(sheet)
        step.count:SetText(("%d of %d"):format(k, #d.bosses))
        step:SetShown(#d.bosses > 1)
        sheet.note:SetWidth(math.max(40, sheet.bodyWidth - 120))
        sheet:Foot(FOOT_H)
        Foot(sheet):Show()
        local width = sheet.bodyWidth
        local m = B.Model(b[2], b[1])
        local y = Loot(m, width, 0)
        y = Quests(d, k, width, y)
        return math.max(1, y)
    end

    -- Opens the sheet on boss k of the dungeon shown, or swaps it to that boss; false where it can't open.
    function guide.Sheet(k)
        local d = guide.chosen
        if not (d and d.bosses[k] and guide.page) then return false end
        S.d, S.k = d, k
        if Style.Sheet.IsOpen(KEY) then
            Style.Sheet.Refresh()
        else
            Style.Sheet.Open(guide.page, SHEET_W, Fill, KEY)
        end
        if not Style.Sheet.IsOpen(KEY) then return false end
        Cover(true)
        if guide.mapPane then guide.mapPane:Open(k) end
        return true
    end

    -- After a paint: off this dungeon's map the sheet closes; on it, it's drawn again with what's changed.
    function guide.SheetKeep(d, tab)
        if not Style.Sheet.IsOpen(KEY) then return end
        if tab ~= "map" or d ~= S.d then
            Style.Sheet.Close()
        else
            Style.Sheet.Refresh()
            Cover(true)
        end
    end
end
