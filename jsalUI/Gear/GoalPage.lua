-- The Gear plan's "At 60" view (Gear\Goal.lua works it out): a pair of tabs at the page's top
-- left, "Near your level" and "At 60", while the goal's part is on. Under "At 60": a card with
-- how many slots are at your goal, a pip a slot, and the two stages; your goal for each slot
-- down the left, ticked where you wear it; and at the right where to go next, a card for each
-- dungeon with the pieces left for you there, most first, then what isn't from a run. It's
-- built the first time it's opened, and painted only while it shows.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Window = ns.Style, ns.Compat, ns.Window
local Gear, Goal = ns.Gear, ns.GearGoal

local TOP = 44                          -- under the tabs
local HERO_H, HERO_GAP = 84, 16
local LEFT_W, COL_GAP, HEAD_H = 600, 28, 26
local SLOT_X, ICON_X, NAME_X = 0, 78, 112
local RUN_HEAD, PIECE_H, CARD_GAP = 40, 32, 10
local FOOT = 24                         -- room for the link to the small print
local PLACES = 17                       -- the most slots there are: fifteen, with two rings and two trinkets
local FULL_BAR = 100                    -- the chance that fills a piece's bar: a bar reads as the share it is
-- A finished slot's mark: the game's check, tinted gold (as the road tints it green).
local CHECK = "Interface\\Buttons\\UI-CheckBox-Check"

-- Before a finished slot's "at goal" and a worn pick's "worn": the check as a picture of its own,
-- 16 across. Drawn inline in the words at their size it read as a thin "v"; the check fills about
-- two thirds of its picture, so at 16 the tick stands a little taller than the words' capitals.
local function GoldTick(owner, words)
    if owner.goldTick then return owner.goldTick end
    local t = owner:CreateTexture(nil, "OVERLAY")
    t:SetTexture(CHECK)
    t:SetSize(16, 16)
    t:SetDesaturated(true)
    t:SetVertexColor(Style.Color("gold"))
    t:SetPoint("RIGHT", words, "LEFT", 0, 0)
    owner.goldTick = t
    return t
end
local MUTED, DIM = "|cff9a9688", "|cff5d5b55"

-- The game's own, asking for an item it hasn't sent: where the gear plan's own isn't there.
local function GameItemInfo(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name, link, quality, _, _, _, _, _, _, texture = get(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return name, link, quality, texture
end
-- Through the gear plan's own (Gear.ItemInfo), which keeps a name once the game has given it: a name
-- the game let go read "..." till it was sent again.
local function ItemInfo(id)
    local name, _, quality, texture = (Gear.ItemInfo or GameItemInfo)(id)
    return name, quality, texture or Compat.ItemIcon(id)
end

local function Colored(name, quality)
    return ("|cff%s%s|r"):format(Style.Quality(quality), name or "...")
end

-- An icon in a framed box, so an empty slot still shows where it is. The Gear page's Near your
-- level draws its upgrades' pictures with it too, through Gear.GoalParts.
local function IconBox(parent, size)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(size, size)
    -- Its line and fill in two pictures, not five (Style.Lined): the same box.
    Style.Lined(box, "lineStrong", "window")
    box.icon = box:CreateTexture(nil, "ARTWORK")
    box.icon:SetPoint("TOPLEFT", 1, -1)
    box.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    box.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return box
end

-- The game's tooltip for a row's piece (what you wear there, or the goal), with what the
-- goal adds and where it's from under it.
local function Tip(hot)
    local self = hot.row
    if not (self.item or self.equip) then return end
    GameTooltip:SetOwner(hot, "ANCHOR_RIGHT")
    if self.equip then GameTooltip:SetInventoryItem("player", self.equip) else GameTooltip:SetItemByID(self.item) end
    if self.adds and self.adds ~= "" then GameTooltip:AddLine("Adds " .. self.adds, Style.Color("green")) end
    for _, line in ipairs(self.lines or {}) do GameTooltip:AddLine(line, 0.6, 0.59, 0.53, true) end
    GameTooltip:Show()
end
-- The tooltip belongs to a row's picture and name, as wide as the name is written (`from`
-- is where the name starts): over the rest of the row it covered the rows under the pointer
-- on its way down the list (Style.HotArea, which passes a click to the row, so a line is picked
-- by a click anywhere on it). `Fit` sets its width once the name is written.
local function Tipped(row, from)
    local hot = Style.HotArea(row, Tip)
    hot.row = row
    hot:SetPoint("LEFT")
    hot:SetSize(from, row:GetHeight())
    row.hot = hot
    function row:Fit()
        local room = self.name:GetWidth() or 0
        local wide = self.name:GetStringWidth() or 0
        self.hot:SetWidth(from + math.max(0, room > 0 and math.min(wide, room) or wide))
    end
end

-- A quiet action: gold words that light up.
local function Words(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b.text = Style.Text(b, 13, "gold", nil, true)
    b.text:SetPoint("RIGHT")
    b.text:SetText(text)
    b:SetSize(Style.Wide(b.text, #text * 7), 20)
    b:SetScript("OnEnter", Guard(function(self) self.text:SetTextColor(Style.Color("text")) end))
    b:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color("gold")) end))
    b:SetScript("OnClick", Guard(onClick))
    return b
end

---------------------------------------------------------------------------
-- How a goal's source reads.
---------------------------------------------------------------------------
-- The runs of a piece that count in a stage: before raids, a raid isn't one.
local function RunsOf(from, stage)
    local runs = {}
    for _, r in ipairs(from.runs) do
        if stage == Goal.RAIDS or not r.raid then runs[#runs + 1] = r end
    end
    return runs
end

-- In a word or two, for the end of a slot's line: the dungeon, or how it's got.
local SHORT = { crafted = "Crafted", quest = "Quest", vendor = "Vendor", world = "World drop", unknown = "not known yet" }
function Gear.GoalPlace(from, stage)
    if from.kind == "run" then
        local runs = RunsOf(from, stage)
        local first, others = runs[1] and runs[1].name or "", {}
        for _, r in ipairs(runs) do
            if r.name ~= first and not others[r.name] then
                others[r.name] = true
                others[#others + 1] = r.name
            end
        end
        return first .. (#others > 0 and (" +" .. #others) or "")
    end
    if from.kind == "zone" then return from.text:match(" · (.*)$") or from.text end
    return SHORT[from.kind] or ""
end

-- Where a piece is from in a word or two, at the right of a slot's line (both views): the place
-- for a drop (the dungeon, or the zone), else the kind. `text` takes the first that fits `room`
-- whole: the place, then the kind, else nothing; never cut short. `e` is the piece's entry. With
-- `cut` (a tag beside it takes some of the room), a place that doesn't fit is cut short with "..."
-- instead, as long as that leaves it a few words.
local KIND_WORD = { crafted = "Crafted", quest = "Quest", vendor = "Vendor", world = "World drop", pvp = "PvP" }
function Gear.ShortSource(text, e, room, cut)
    local from = Goal.From(e)
    local place, kind
    local run = from.kind == "run" and from.runs[1]
    if run then
        place, kind = run.name, run.raid and "Raid" or "Dungeon"
    elseif from.kind == "zone" then
        kind = "Zone drop"
        place = from.text ~= "Drop" and (from.text:match(" \194\183 (.*)$") or from.text) or kind
    elseif from.kind == "raid" then
        -- A piece of a raid not open yet (a set may keep one): its raid, as a raid's drop says its raid.
        place, kind = from.raid, "Raid"
    else
        place = KIND_WORD[from.kind]
        kind = place
    end
    for _, words in ipairs({ place or "", kind or "", "" }) do
        text:SetText(words)
        if words == "" or Style.Wide(text, #words * 6.5) <= room then return end
        if cut and words == place and room >= 40 then
            local short = words
            while #short > 1 do
                short = short:sub(1, -2)
                while #short > 0 and short:byte(-1) >= 128 do short = short:sub(1, -2) end
                text:SetText(short .. "...")
                if Style.Wide(text, (#short + 3) * 6.5) <= room then return end
            end
        end
    end
end

-- In full, a line a source, for a tooltip.
function Gear.GoalSources(from, stage)
    local lines = {}
    for _, r in ipairs(RunsOf(from, stage)) do
        lines[#lines + 1] = (r.boss and (r.boss .. ", ") or "") .. r.name .. (r.chance and r.chance > 0 and (" · " .. r.chance .. "%") or "")
    end
    if from.kind ~= "run" then lines[1] = from.text ~= "" and from.text or "Wowhead lists no source for it yet" end
    return lines
end

---------------------------------------------------------------------------
-- The sets menu under its pill: WoWSims' builds for your spec, its own
-- marked "default", then a rule and your sets: each set, then a new one, an
-- import from a Wowhead link, and for the one you're on Rename and Delete.
-- `act(what, key, words)` does them; Delete asks once ("Sure?") for three
-- seconds; Rename edits the name in place; the import turns the menu into a
-- box to paste the link in.
---------------------------------------------------------------------------
local MENU_W, MENU_ROW, MENU_GAP = 220, 24, 8
-- The paste box is wider: a link is one long line, and the line under it has to fit.
local IMPORT_W = 340
local LIT = { gold = "goldHover", red = "red" }
-- The menu's lines, from what it's opened with and your sets. `current` is the set you're on when it's
-- one of yours. `builds` are WoWSims' builds for your spec (Goal.SpecBuilds), `on` the one you're on
-- (nil on a set of yours) and `start` your spec's own, marked "default".
local function MenuList(current, from, builds, on, start)
    local list = {}
    if builds and #builds > 0 then
        list[1] = { words = "WOWSIMS' BUILDS", tone = "muted" }
        for _, b in ipairs(builds) do
            list[#list + 1] = { words = b.name, what = "build", key = b.key, tone = b.key == on and "gold" or nil,
                                note = b.key == start and "default" or nil }
        end
    end
    list[#list + 1] = { words = "YOUR SETS", tone = "muted", rule = #list > 0 }
    for _, set in ipairs(Goal.OwnSets and Goal.OwnSets() or {}) do
        list[#list + 1] = { words = set.name, what = "choose", key = set.key, tone = set.key == current and "gold" or nil }
    end
    list[#list + 1] = { words = "+ New empty set", what = "empty" }
    list[#list + 1] = { words = "+ New set from \226\128\156" .. (from or "your goal") .. "\226\128\157", what = "new" }
    list[#list + 1] = { words = "+ Import a Wowhead link", what = "import" }
    local mine = current and Goal.OwnSet and Goal.OwnSet(current)
    if mine then
        list[#list + 1] = { words = "Rename \226\128\156" .. mine.name .. "\226\128\157", what = "rename", key = current }
        list[#list + 1] = { words = "Delete \226\128\156" .. mine.name .. "\226\128\157", what = "delete", key = current, tone = "red" }
    end
    return list
end
-- What the menu shows, in a line: each line's words, its "default", its colour and what it does. A
-- paint that would show anything else (another set's name, another default, another "+ New set from")
-- closes an open menu.
local function MenuHolds(current, from, builds, on, start)
    local words = {}
    for _, item in ipairs(MenuList(current, from, builds, on, start)) do
        words[#words + 1] = table.concat({ item.words, item.note or "", item.tone or "", tostring(item.what), tostring(item.key), item.rule and "rule" or "" }, ";")
    end
    return table.concat(words, "|")
end
local function SetsMenu(parent, act)
    local menu = CreateFrame("Frame", nil, parent)
    menu:SetWidth(MENU_W)
    menu:SetFrameStrata("DIALOG")
    menu:EnableMouse(true)
    Style.Box(menu, 6, "titleBar", "lineStrong")
    menu:Hide()
    -- Put away with the page under it (Near your level picked, the window closed): it doesn't come back
    -- with the page, holding what it held then.
    menu:SetScript("OnHide", Guard(function(self) if self:IsShown() then self:Hide() end end))
    local lines = {}
    local function Line(i)
        if lines[i] then return lines[i] end
        local b = CreateFrame("Button", nil, menu)
        b:SetSize(MENU_W - 16, MENU_ROW)
        b.text = Style.Text(b, 13, "secondary")
        b.text:SetPoint("LEFT", 6, 0)
        -- "default" at the right of your spec's own build.
        b.note = Style.Text(b, 12, "muted")
        b.note:SetPoint("RIGHT", -6, 0)
        -- The rule between two groups, in the gap above the line that starts the second.
        b.rule = Style.Rule(b, "TOP", "line")
        b.rule:ClearAllPoints()
        b.rule:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 6, MENU_GAP / 2)
        b.rule:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", -6, MENU_GAP / 2)
        -- Under the pointer a line lights; the set you're on stays gold, a shade lighter, and Delete
        -- stays red. (The menu opens under the pill, where the pointer already is.)
        b:SetScript("OnEnter", Guard(function(self)
            if self.what then self.text:SetTextColor(Style.Color(LIT[self.tone] or "text")) end
        end))
        b:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color(self.tone or "secondary")) end))
        b:SetScript("OnClick", Guard(function(self)
            if not self.what then return end
            if self.what == "delete" and not self.sure then
                self.sure = true
                self.text:SetText("Sure?")
                Compat.After(3, function() if self.sure then self.sure = nil; self.text:SetText(self.words) end end)
                return
            end
            self.sure = nil
            if self.what == "rename" then return menu:Rename(self.key) end
            if self.what == "import" then return menu:Import() end
            menu:Hide()
            act(self.what, self.key)
        end))
        lines[i] = b
        return b
    end
    local field = Style.Field(menu, MENU_W - 28)
    field.well:Hide()
    -- A Wowhead link runs to about 300 letters: no limit here (a set's name is cut to 24 as it's kept).
    field:SetMaxLetters(0)
    -- The paste box's own: a heading, the field's hint while it's empty, a line under it, and in that
    -- line's place what was wrong with a link (gold) and what that means (muted).
    local heading = Style.Text(menu, 13, "muted")
    heading:SetPoint("TOPLEFT", 14, -12)
    heading:SetText("IMPORT A WOWHEAD SET")
    local hint = Style.Text(field.well, 12, "muted")
    hint:SetPoint("LEFT", 8, 0)
    hint:SetText("Link from Wowhead's gear planner")
    local help = Style.Text(menu, 12, "muted")
    help:SetText("Paste it and hit Enter. Enchants and gems aren't kept.")
    local wrong = Style.Text(menu, 12, "gold")
    local meant = Style.Text(menu, 12, "muted")
    for _, t in ipairs({ help, wrong, meant }) do t:SetWidth(IMPORT_W - 28) end
    help:SetPoint("TOPLEFT", field.well, "BOTTOMLEFT", 0, -8)
    wrong:SetPoint("TOPLEFT", field.well, "BOTTOMLEFT", 0, -8)
    meant:SetPoint("TOPLEFT", wrong, "BOTTOMLEFT", 0, -2)
    local pasteParts = { heading, hint, help, wrong, meant }
    for _, t in ipairs(pasteParts) do t:Hide() end
    field:SetScript("OnTextChanged", Guard(function(self)
        hint:SetShown((menu.importing and self:GetText() == "") and true or false)
    end))
    -- The menu as long as the paste box's words are, with their lines (a guess where the game hasn't said).
    local function Tall(t)
        local h = t.GetStringHeight and t:GetStringHeight()
        return (type(h) == "number" and h > 0) and h or 16
    end
    local function FitPaste()
        local h = 34 + 26 + 8 + (wrong:IsShown() and (Tall(wrong) + 2 + Tall(meant)) or Tall(help))
        menu:SetHeight(h + 12)
    end
    -- Back to the menu's own width, with none of the paste box showing.
    local function Plain()
        menu.importing = nil
        for _, t in ipairs(pasteParts) do t:Hide() end
        menu:SetWidth(MENU_W)
        field.well:SetWidth(MENU_W - 28)
    end
    field:SetScript("OnEnterPressed", Guard(function(self)
        if menu.importing then
            -- A link that can't be made a set says why, and the menu stays with the paste in it.
            local said, means = act("import", nil, self:GetText())
            if said then
                help:Hide()
                wrong:SetText(said)
                meant:SetText(means or "")
                wrong:Show()
                meant:Show()
                return FitPaste()
            end
        else
            act("rename", menu.renaming, self:GetText())
        end
        menu:Hide()
    end))
    field:SetScript("OnEscapePressed", Guard(function() menu:Hide() end))
    -- Whether a set's new name, or a link, is being typed in it.
    function menu:Typing() return field.well:IsShown() and true or false end
    -- The paste box: the menu's lines give way to the heading, the field and the line under it.
    function menu:Import()
        self.renaming = nil
        for _, b in ipairs(lines) do b:Hide() end
        Plain()
        self.importing = true
        self:SetWidth(IMPORT_W)
        field.well:SetWidth(IMPORT_W - 28)
        field.well:ClearAllPoints()
        field.well:SetPoint("TOPLEFT", 14, -34)
        field.well:Show()
        field:SetText("")
        heading:Show()
        hint:Show()
        help:Show()
        field:SetFocus()
        FitPaste()
    end
    function menu:Rename(key)
        Plain()
        self.renaming = key
        for _, b in ipairs(lines) do b:Hide() end
        field.well:ClearAllPoints()
        field.well:SetPoint("TOPLEFT", 14, -10)
        field.well:Show()
        local set = Goal.OwnSet(key)
        field:SetText(set and set.name or "")
        field:SetFocus()
        field:HighlightText()
        self:SetHeight(48)
    end
    -- Opened with what MenuList lists. A build picked here is kept; the spec on the Gear plan's top stays.
    function menu:Open(anchor, current, from, builds, on, start)
        if self:IsShown() then return self:Hide() end
        Plain()
        field.well:Hide()
        local list = MenuList(current, from, builds, on, start)
        local y = 6
        for i, item in ipairs(list) do
            local b = Line(i)
            b.what, b.key, b.words, b.tone, b.sure = item.what, item.key, item.words, item.tone, nil
            b.text:SetText(item.words)
            b.text:SetFontObject(b.text:GetFontObject())
            b.text:SetTextColor(Style.Color(item.tone or "secondary"))
            b.note:SetText(item.note or "")
            if item.rule then y = y + MENU_GAP end
            b.rule:SetShown(item.rule and true or false)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 8, -y)
            b:Show()
            y = y + MENU_ROW
        end
        for i = #list + 1, #lines do lines[i]:Hide() end
        self.holds = MenuHolds(current, from, builds, on, start)
        self:SetHeight(y + 6)
        self:ClearAllPoints()
        self:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
        self:Show()
    end
    return menu
end

---------------------------------------------------------------------------
-- The card at the top: how many slots are at your goal, and the stage.
---------------------------------------------------------------------------
local function Hero(view, width, onStage, onCost, onSets, onDraft)
    local card = CreateFrame("Frame", nil, view)
    card:SetSize(width, HERO_H)
    card:SetPoint("TOPLEFT")
    Style.Box(card, 6, "well", "cardLine")
    Style.Edge(card, 6)
    card.count = Style.Text(card, 26, "text", nil, true)
    card.count:SetPoint("TOPLEFT", 22, -15)
    card.label = Style.Text(card, 15, "secondary")
    card.label:SetPoint("BOTTOMLEFT", card.count, "BOTTOMRIGHT", 10, 3)
    card.pips = {}
    for i = 1, PLACES do
        local t = card:CreateTexture(nil, "ARTWORK")
        t:SetSize(12, 12)
        t:SetPoint("TOPLEFT", 22 + (i - 1) * 16, -54)
        card.pips[i] = t
    end
    card.stages = Style.Tabs(card, { { Goal.BEFORE, "Before raids" }, { Goal.RAIDS, "Raids" } }, onStage)
    card.stages:SetPoint("TOPRIGHT", -20, -15)
    card.note = Style.Text(card, 12, "muted")
    card.note:SetPoint("TOPRIGHT", card.stages, "BOTTOMRIGHT", 0, -8)
    card.note:SetJustifyH("RIGHT")
    -- Before the line that says how a Wowhead link's import went: the game's check, in green.
    card.tick = card:CreateTexture(nil, "OVERLAY")
    card.tick:SetTexture(CHECK)
    card.tick:SetSize(16, 16)
    card.tick:SetDesaturated(true)
    card.tick:SetVertexColor(Style.Color("green"))
    card.tick:SetPoint("RIGHT", card.note, "LEFT", -2, 0)
    card.tick:Hide()
    -- A change to the set waiting to be kept, under the stages: what changed, then Save (over a set
    -- of yours), Save as new set and Undo. On WoWSims' set there's nothing of yours to save over,
    -- so Save as new set stands first, gold.
    local function Act(words, kind, w, what)
        local b = Style.Button(card, words, kind, w)
        b:SetHeight(24)
        b:SetScript("OnClick", Guard(function() onDraft(what) end))
        b:Hide()
        return b
    end
    card.undo = Act("Undo", "plain", 64, "undo")
    card.undo:SetPoint("TOPRIGHT", card.stages, "BOTTOMRIGHT", 0, -6)
    card.saveNew = Act("Save as new set", "plain", 124, "new")
    card.saveNew:SetPoint("RIGHT", card.undo, "LEFT", -6, 0)
    card.saveFirst = Act("Save as new set", "primary", 124, "new")
    card.saveFirst:SetPoint("RIGHT", card.undo, "LEFT", -6, 0)
    card.save = Act("Save", "primary", 64, "save")
    card.save:SetPoint("RIGHT", card.saveNew, "LEFT", -6, 0)
    -- WoWSims' set, where your class has one: the full set or the cheap one, left of the stages.
    -- Made the first time a set is shown. Which build is the spec's on the Gear plan's top; the
    -- others are in the sets menu.
    -- The sets pill, before raids: named for the one of yours you're on, "Default set" on your
    -- spec's own WoWSims build, another of WoWSims' builds by its name ("Weave"), "My sets" where
    -- WoWSims has none for the spec.
    -- Its words leave room at the end for a gold "v" drawn from two strokes, as the dungeon guide's
    -- picker has: the font has no arrow of its own.
    card.mine = Style.Tabs(card, { { "own", "My sets    " } }, function() onSets(card.mine) end)
    card.mine:Hide()
    for _, way in ipairs({ -1, 1 }) do
        local stroke = card.mine.byKey.own:CreateTexture(nil, "OVERLAY")
        stroke:SetSize(6, 2)
        stroke:SetColorTexture(Style.Color("gold"))
        stroke:SetPoint("RIGHT", -12 - (way == -1 and 4 or 0), 0)
        stroke:SetRotation(math.rad(45 * way))
    end
    function card:Choosers(set, before)
        self.mine:SetShown(before)
        if before then
            local words = "My sets"
            if set then words = (set.own or (set.start ~= nil and set.key ~= set.start)) and set.name or "Default set" end
            self.mine:Set("own", words .. "    ")
            self.mine:Pick(set and set.own and "own" or nil)
        end
        if set and before and not self.costs then
            self.costs = Style.Tabs(self, { { "full", "Full" }, { "cheap", "Cheap" } }, function(key) onCost(key == "cheap") end)
        end
        -- From the right: the stages, Full or Cheap (a WoWSims set's with a cheap one), your sets.
        local right = self.stages
        if self.costs then
            local cheapToo = (set and before and set.hasCheap and not set.own) and true or false
            self.costs:SetShown(cheapToo)
            if cheapToo then
                self.costs:Pick(set.cheap and "cheap" or "full")
                self.costs:ClearAllPoints()
                self.costs:SetPoint("RIGHT", right, "LEFT", -8, 0)
                right = self.costs
            end
        end
        if before then
            self.mine:ClearAllPoints()
            self.mine:SetPoint("RIGHT", right, "LEFT", -8, 0)
        end
    end
    function card:Paint(read, stage)
        local s = read[stage]
        local set = stage == Goal.BEFORE and read.set
        self.count:SetText(("|cffe3b04b%d|r of %d"):format(s.done, s.slots))
        self.label:SetText(set and "pre-BiS pieces worn" or ("pieces for " .. Goal.LEVEL .. " worn"))
        self:Choosers(set or nil, stage == Goal.BEFORE)
        for i, t in ipairs(self.pips) do
            t:SetShown(i <= s.slots)
            t:SetColorTexture(Style.Color(i <= s.done and "gold" or "lineStrong"))
        end
        -- A stage not worked out has no count: the raids' stage is worked out once Raids is shown, as
        -- it asks the game for every piece a 60 of your class could wear.
        for _, key in ipairs({ Goal.BEFORE, Goal.RAIDS }) do
            self.stages:Set(key, nil, read[key] and ("%d of %d"):format(read[key].done, read[key].slots) or nil)
        end
        self.stages:Pick(stage)
        -- What the stage shown is owed by the game: before raids, the set's own pieces (or each slot's,
        -- with no set), not the raids' stage's.
        local owed = read.waiting or 0
        if stage == Goal.BEFORE and read.waitingBefore then owed = read.waitingBefore end
        -- A set just made from a Wowhead link: how many of its pieces came, and why any didn't, while the
        -- page stays open on it. (Ahead of the pieces the game hasn't sent yet: a new set's are rarely in.)
        local result = set and set.own and set.imported
        if result then
            local missing = result.of - result.got
            local got = result.of == 1 and "Got its one piece from Wowhead."
                or missing == 0 and ("Got all %d pieces from Wowhead."):format(result.of)
                or ("Got %d of %d pieces from Wowhead."):format(result.got, result.of)
            local lost = missing == 1 and "1 isn't in Forever, so its slot is empty."
                or missing > 1 and ("%d aren't in Forever, so their slots are empty."):format(missing) or nil
            self.note:SetText(Style.Tint("text") .. got .. "|r" .. (lost and (" " .. Style.Tint("muted") .. lost .. "|r") or ""))
        elseif owed > 0 then
            self.note:SetText(("Checking %d piece%s the game hasn't sent yet..."):format(owed, owed == 1 and "" or "s"))
        elseif set and set.own then
            self.note:SetText("Your set \226\128\156" .. set.name .. "\226\128\157" .. (set.from and (", started from WoWSims' " .. set.from) or ""))
        elseif set then
            local guessed = set.estimated or 0
            self.note:SetText("WoWSims' pre-raid set for " .. set.name .. (set.cheap and ", the cheap one" or "")
                .. (guessed > 0 and (", " .. guessed .. (guessed == 1 and " piece" or " pieces") .. " estimated") or ""))
        elseif stage == Goal.BEFORE then
            self.note:SetText("WoWSims has no pre-raid set for this spec yet, so these are picked by your stat weights.")
        else
            self.note:SetText("The best raid gear for each slot.")
        end
        local changed = stage == Goal.BEFORE and set and set.changed
        local own = changed and set.own and true or false
        self.tick:SetShown((result and not changed) and true or false)
        self.undo:SetShown(changed and true or false)
        self.save:SetShown(own)
        self.saveNew:SetShown(own)
        self.saveFirst:SetShown(changed and not own and true or false)
        self.note:ClearAllPoints()
        if changed then
            local said = {}
            for i = 1, math.min(#changed, 3) do said[i] = changed[i] end
            local more = #changed > 3 and (" +" .. (#changed - 3)) or ""
            self.note:SetPoint("RIGHT", own and self.save or self.saveFirst, "LEFT", -10, 0)
            self.note:SetText((own and "Changed: " or ("Changed from WoWSims' " .. set.name .. ": ")) .. table.concat(said, ", ") .. more)
        else
            self.note:SetPoint("TOPRIGHT", self.stages, "BOTTOMRIGHT", 0, -8)
        end
    end
    return card
end

---------------------------------------------------------------------------
-- Your goal, slot by slot: a line each.
---------------------------------------------------------------------------
-- The groups the lines are in, by slot, in the order they're shown.
local GROUPS = {
    { "ARMOR", { head = 1, shoulder = 2, back = 3, chest = 4, wrist = 5, hands = 6, waist = 7, legs = 8, feet = 9 } },
    { "JEWELRY", { neck = 1, finger = 2, trinket = 3 } },
    { "WEAPONS", { main = 1, off = 2, ranged = 3 } },
}
-- A slot's line's columns at its right, from the right edge: what it adds ends here, wide enough
-- for "sims' pick" and a finished slot's "at goal", and the source ends left of it.
local LINE_GAIN_R, LINE_GAIN_W = 30, 60
local LINE_WHERE_R = LINE_GAIN_R + LINE_GAIN_W + 8

-- The goal's main-hand piece where it's a two-hander: the set's pick, the goal, or what you wear
-- there when that's already the goal. nil where it isn't known.
local function TwoHander(rows)
    for _, row in ipairs(rows) do
        if row.equip == 16 then
            return (row.pick and row.pick.id) or (row.goal and row.goal.id) or (row.done and row.worn and row.worn.id) or nil
        end
    end
end

-- A finished slot's badge: a gold disc with the check on the corner of its picture. Made the first
-- time a line is finished.
local function Badge(r)
    if r.badge then return r.badge end
    local dot = Style.Dot(r.box, 13, "OVERLAY")
    dot:SetPoint("CENTER", r.box, "BOTTOMRIGHT", -1.5, 1.5)
    dot:Paint("gold")
    dot.tick = r.box:CreateTexture(nil, "OVERLAY", nil, 7)
    dot.tick:SetTexture(CHECK)
    dot.tick:SetSize(9, 9)
    dot.tick:SetPoint("CENTER", dot, "CENTER", 0, 0)
    dot.tick:SetDesaturated(true)
    dot.tick:SetVertexColor(Style.Color("onGold"))
    function dot:SetShown(on)
        if on then self:Show() self.tick:Show() else self:Hide() self.tick:Hide() end
    end
    r.badge = dot
    return dot
end
-- A slot's picks by the weights, after the set's piece and WoWSims' own.
local PICKS = 5
-- Raids, until there's raid loot in the game: over the lines and runs, which show greyed under
-- it, a box that says so; nothing under it takes a click.
local function Waiting(view, width, height)
    local cover = CreateFrame("Frame", nil, view)
    cover:SetPoint("TOPLEFT", 0, -(HERO_H + HERO_GAP))
    cover:SetSize(width, height)
    cover:SetFrameLevel((view:GetFrameLevel() or 0) + 30)
    cover:EnableMouse(true)
    local box = CreateFrame("Frame", nil, cover)
    box:SetSize(400, 104)
    box:SetPoint("CENTER")
    Style.Box(box, 8, "well", "cardLine")
    Style.Edge(box, 8)
    local title = Style.Text(box, 17, "gold", nil, true)
    title:SetPoint("TOPLEFT", 22, -28)
    title:SetText("Waiting for raid loot")
    local line = Style.Text(box, 13, "muted")
    line:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    line:SetText("Raid gear shows here once raid loot is known.")
    cover:Hide()
    return cover
end

local function SlotList(view, rowH, onPick, bare)
    local list = CreateFrame("Frame", nil, view)
    list:SetSize(LEFT_W, #GROUPS * HEAD_H + PLACES * rowH)
    list:SetPoint("TOPLEFT", 0, -(HERO_H + HERO_GAP))
    list.heads = {}
    for g in ipairs(GROUPS) do
        list.heads[g] = Style.Section(list, LEFT_W)
        list.heads[g].title:SetText(GROUPS[g][1])
    end
    list.rows = {}
    for i = 1, PLACES do
        local r = CreateFrame("Frame", nil, list)
        r:SetSize(LEFT_W, rowH)
        Style.Rule(r, "BOTTOM", "line")
        r.slot = Style.Text(r, 11, "muted", nil, true)
        r.slot:SetPoint("LEFT", SLOT_X, 0)
        r.box = IconBox(r, 24)
        r.box:SetPoint("LEFT", ICON_X, 0)
        r.name = Style.Text(r, 14, "text")
        r.name:SetPoint("LEFT", NAME_X, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        -- At the right, in columns: where it's from in a word or two, then what it adds (or "sims'
        -- pick", or a finished slot's gold tick), then the quiet ›. A `bare` list (Near your
        -- level's) places its own source.
        r.gain = Style.Text(r, 12, "green", nil, true)
        r.gain:SetPoint("RIGHT", -LINE_GAIN_R, 0)
        r.gain:SetJustifyH("RIGHT")
        if not bare then
            r.where = Style.Text(r, 12, "muted")
            r.where:SetPoint("RIGHT", -LINE_WHERE_R, 0)
            r.where:SetJustifyH("RIGHT")
            r.where:SetWordWrap(false)
        end
        r.picks = Style.Text(r, 12, "secondary", nil, true)
        r.picks:SetPoint("RIGHT", -6, 0)
        r.picks:SetJustifyH("RIGHT")
        Tipped(r, NAME_X)
        -- A slot with other choices is a click to them, lit while they show: filled, a gold bar
        -- in the gutter at its left (clear of the slot's name), and its slot and picks in gold.
        r.lit = r:CreateTexture(nil, "BACKGROUND")
        r.lit:SetAllPoints()
        r.lit:SetColorTexture(Style.Color("wellHover"))
        r.lit:Hide()
        r.bar = r:CreateTexture(nil, "BORDER")
        r.bar:SetPoint("TOPLEFT", -8, 0)
        r.bar:SetPoint("BOTTOMLEFT", -8, 0)
        r.bar:SetWidth(2)
        r.bar:SetColorTexture(Style.Color("gold"))
        r.bar:Hide()
        r:SetScript("OnMouseUp", Guard(function(self) if self.pickable then onPick(self.index) end end))
        r.index = i
        list.rows[i] = r
    end
    -- Where each row stands: its group's place, then its own in the group (rings and trinkets
    -- in their pairs' order).
    local function Place(rows)
        local order = {}
        for i, row in ipairs(rows) do
            for g, group in ipairs(GROUPS) do
                local at = group[2][row.slot.key]
                if at then order[#order + 1] = { i = i, g = g, at = at, n = row.equip } end
            end
        end
        table.sort(order, function(a, b)
            if a.g ~= b.g then return a.g < b.g end
            if a.at ~= b.at then return a.at < b.at end
            return a.n < b.n
        end)
        return order
    end
    -- The lines in their places under their groups' headings; `Note(g)` is what a heading says
    -- at its right. Near your level lays its lines out the same way.
    function list:Arrange(rows, Note)
        local y, group = 0, nil
        for _, h in ipairs(self.heads) do h:Hide() end
        for _, at in ipairs(Place(rows)) do
            if at.g ~= group then
                group = at.g
                local h = self.heads[group]
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", 0, -y)
                h.note:SetText(Note(group))
                h:Show()
                y = y + HEAD_H
            end
            local r = self.rows[at.i]
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            y = y + rowH
        end
    end
    -- Which group a slot's line is in.
    function list.GroupOf(row)
        for g, gr in ipairs(GROUPS) do
            if gr[2][row.slot.key] then return g end
        end
    end
    function list:Paint(rows, stage, chosen, read)
        local counts = {}
        for _, row in ipairs(rows) do
            for g, gr in ipairs(GROUPS) do
                if gr[2][row.slot.key] and not (row.taken or row.none) then
                    counts[g] = counts[g] or { 0, 0 }
                    counts[g][2] = counts[g][2] + 1
                    if row.done then counts[g][1] = counts[g][1] + 1 end
                end
            end
        end
        self:Arrange(rows, function(g)
            local c = counts[g] or { 0, 0 }
            return ("%d of %d at your goal"):format(c[1], c[2])
        end)
        for i, r in ipairs(self.rows) do
            local row = rows[i]
            r:SetShown(row ~= nil)
            -- Whether the line has other choices, asked without scoring the slot's pieces (Goal.HasOthers);
            -- a goal with no such answer is asked for the choices themselves.
            local pickable = false
            if row and stage == Goal.BEFORE and (row.pick or row.goal or row.open) then
                if Goal.HasOthers then pickable = Goal.HasOthers(read, row) else pickable = #Goal.Others(read, row, PICKS) > 0 end
            end
            r.pickable = pickable
            r:EnableMouse(r.pickable)
            local on = r.pickable and chosen == i
            r.lit:SetShown(on)
            r.bar:SetShown(on)
            r.slot:SetTextColor(Style.Color(on and "gold" or "muted"))
            r.picks:SetTextColor(Style.Color(on and "gold" or "secondary"))
            r.picks:SetText(r.pickable and "\226\128\186" or "")
            r.gain:SetText("")
            r.gain:SetTextColor(Style.Color("green"))
            if r.badge then r.badge:SetShown(false) end
            if r.goldTick then r.goldTick:Hide() end
            r.box.icon:SetDesaturated(false)
            r.box:SetAlpha(1)
            if row then
                r.slot:SetText(row.label:upper())
                r.item, r.equip, r.adds, r.lines = nil, nil, nil, nil
                local emptyTexture = Gear.EmptyPicture(row.slot, row.equip)
                if row.taken then
                    -- The goal's two-hander, greyed, as Near your level shows the one you wear.
                    local hand = TwoHander(rows)
                    local texture = hand and select(3, ItemInfo(hand))
                    r.box.icon:SetTexture(texture or emptyTexture)
                    r.box.icon:SetDesaturated(hand ~= nil)
                    r.box:SetAlpha(hand and 0.4 or 1)
                    r.name:SetText(MUTED .. "Taken by your two-hander|r")
                    r.where:SetText("")
                elseif row.open then
                    r.box.icon:SetTexture(emptyTexture)
                    r.name:SetText(MUTED .. "Empty: choose a piece|r")
                    r.where:SetText("")
                elseif row.goal then
                    local name, quality, texture = ItemInfo(row.goal.id)
                    local from = Goal.From(row.goal.e)
                    r.box.icon:SetTexture(texture)
                    r.name:SetText(Colored(name, quality or row.goal.e.quality))
                    r.gain:SetText(row.share and row.share > 0 and ("+%d%%"):format(math.max(1, math.floor(row.share * 100 + 0.5))) or "")
                    r.item, r.adds, r.lines = row.goal.id, row.gains, Gear.GoalSources(from, stage)
                    -- WoWSims' own pick that the weights put at or below what you wear: its worth
                    -- is an effect they can't see (a proc, a weapon's swing), so it says whose
                    -- pick it is instead of a gain. A piece of your own set doesn't: it's yours.
                    if row.estimate then
                        -- WoWSims' piece here is the other faction's only: the weights' best your
                        -- side can get stands in, said as a spec with no set says it.
                        if not (row.share and row.share > 0) then
                            r.gain:SetText("estimate")
                            r.gain:SetTextColor(Style.Color("muted"))
                        end
                        r.lines[#r.lines + 1] = "WoWSims' piece here is for the other faction, so this one is picked by your stat weights."
                    -- Only where the set is WoWSims' or was started from it: a set of yours started empty
                    -- or from a Wowhead link isn't WoWSims' pick, whatever piece it shares with theirs.
                    elseif row.share and row.share <= 0 and row.base and row.base.id == row.goal.id
                        and not (read and read.set and read.set.own and not read.set.from) then
                        r.gain:SetText("WoWSims' pick")
                        r.gain:SetTextColor(Style.Color("muted"))
                        r.lines[#r.lines + 1] = "WoWSims tested this piece in full. Stat weights can't measure what it does."
                    end
                elseif row.done then
                    -- Finished: you wear it. Marked in gold, as something earned, never dimmed.
                    local name, quality, texture = ItemInfo(row.worn.id)
                    r.box.icon:SetTexture(texture)
                    r.name:SetText(Colored(name, quality))
                    r.where:SetText("")
                    r.gain:SetText("at goal")
                    r.gain:SetTextColor(Style.Color("gold"))
                    GoldTick(r, r.gain):Show()
                    Badge(r):SetShown(true)
                    r.equip = row.equip
                else
                    r.box.icon:SetTexture(emptyTexture)
                    r.name:SetText(DIM .. "nothing found for it yet|r")
                    r.where:SetText("")
                end
                -- The name as wide as it's written, up to the column of what it adds; the source
                -- has what's left between them, and gives way whole.
                r.name:SetWidth(0)
                local room = LEFT_W - LINE_GAIN_R - LINE_GAIN_W - 10 - NAME_X
                r.name:SetWidth(math.min(Style.Wide(r.name, 200), room))
                if row.goal then
                    -- A tag wider than its column ("WoWSims' pick") takes room from the place, which ends
                    -- left of it and is cut with "..." where it doesn't fit.
                    local tag = r.gain:GetText() or ""
                    local tagW = tag ~= "" and Style.Wide(r.gain, #tag * 6.5) or 0
                    local wide = tagW > LINE_GAIN_W
                    local whereR = wide and (LINE_GAIN_R + tagW + 8) or LINE_WHERE_R
                    r.where:ClearAllPoints()
                    r.where:SetPoint("RIGHT", -whereR, 0)
                    Gear.ShortSource(r.where, row.goal.e, LEFT_W - whereR - (NAME_X + (r.name:GetWidth() or 0) + 12), wide)
                    -- A piece of the set that takes what you don't have yet (Goal.Takes: a profession's skill,
                    -- a standing, a PvP rank, or the profession of a craft that binds when made) stays in the set,
                    -- and its line says so plainly where its source was, where that fits: "needs Enchanting 300".
                    -- Measured as drawn: the words are set, then measured; where they don't fit, the shorter
                    -- "needs Honored" (the standing's word, the profession's name, "a PvP rank"), else the source.
                    local takes = Goal.Takes and Goal.Takes(row.goal.id)
                    if takes then
                        local room = LEFT_W - whereR - (NAME_X + (r.name:GetWidth() or 0) + 12)
                        local was = r.where:GetText() or ""
                        local short = takes:find("^PvP rank") and "a PvP rank" or (takes:match("^(%S+)") or takes)
                        local fits = false
                        for _, words in ipairs({ "needs " .. takes, "needs " .. short }) do
                            r.where:SetText("|cff" .. ((Style.hex and Style.hex.red) or "ef7a66") .. words .. "|r")
                            if Style.Wide(r.where, #words * 6.5) <= room then fits = true break end
                        end
                        if not fits then r.where:SetText(was) end
                        local bound = Goal.From(row.goal.e).bound
                        if r.lines then
                            r.lines[#r.lines + 1] = bound
                                and ("Binds when made: only whoever makes it, with %s, can wear it."):format(takes)
                                or ("Needs %s, which you don't have yet."):format(takes)
                        end
                    end
                end
                r:Fit()
            end
        end
    end
    return list
end

---------------------------------------------------------------------------
-- Where to go next: a card a dungeon, then what isn't from a run.
---------------------------------------------------------------------------
-- Between the words beside a piece's line's name and what's at its right.
local RIGHT_GAP = 10
-- A piece's line in a card: its picture and name, its slot and who drops it (or how it's
-- got), and at the right its chance over a small gold bar, or what to do about it.
local function PieceRow(parent, width)
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(width, PIECE_H)
    r:SetFrameLevel(parent:GetFrameLevel() + 3)
    r.rule = Style.Rule(r, "TOP", "line")
    r.box = IconBox(r, 22)
    r.box:SetPoint("LEFT", 14, 0)
    r.name = Style.Text(r, 14, "text")
    r.name:SetPoint("LEFT", 46, 0)
    r.name:SetWordWrap(false)
    r.sub = Style.Text(r, 12, "muted")
    r.sub:SetPoint("LEFT", r.name, "RIGHT", 10, 0)
    r.sub:SetJustifyH("LEFT")
    r.sub:SetWordWrap(false)
    r.track = r:CreateTexture(nil, "ARTWORK")
    r.track:SetSize(44, 4)
    r.track:SetPoint("RIGHT", -14, 0)
    r.track:SetColorTexture(Style.Color("window"))
    r.fill = r:CreateTexture(nil, "OVERLAY")
    r.fill:SetHeight(4)
    r.fill:SetPoint("LEFT", r.track, "LEFT")
    r.fill:SetColorTexture(Style.Color("gold"))
    r.chance = Style.Text(r, 13, "text", nil, true)
    r.chance:SetPoint("RIGHT", r.track, "LEFT", -8, 0)
    r.act = Words(r, "Order from your guild", function() Window.Open("guildcrafts") end)
    r.act:SetPoint("RIGHT", -14, 0)
    Tipped(r, 46)
    -- `chance` is a number, false for a boss's piece nobody has counted, nil for a piece
    -- that isn't from a run; `act` shows the action in its place; `needs`, what the piece takes that you don't
    -- have yet (Goal.Takes), in red in the chance's place ("needs Exalted with Stormpike Guard"), no action.
    function r:Set(row, stage, sub, chance, act, needs)
        if needs then chance, act = nil, nil end
        local name, quality, texture = ItemInfo(row.goal.id)
        self.box.icon:SetTexture(texture)
        self.name:SetText(Colored(name, quality or row.goal.e.quality))
        self.full = sub
        self.item, self.adds, self.lines = row.goal.id, row.gains, Gear.GoalSources(Goal.From(row.goal.e), stage)
        self.track:SetShown(chance and true or false)
        self.fill:SetShown(chance and true or false)
        self.act:SetShown(act and true or false)
        if chance then
            self.chance:SetText(("%d%%"):format(math.floor(chance + 0.5)))
            self.fill:SetWidth(math.max(1, 44 * math.min(1, chance / FULL_BAR)))
        elseif needs then
            self.chance:SetText("|cff" .. ((Style.hex and Style.hex.red) or "ef7a66") .. "needs " .. needs .. "|r")
        else
            self.chance:SetText(chance == false and (MUTED .. "no count yet|r") or "")
        end
        -- What's at the right, as wide as it's written: the action, or the chance (a count, or "no count
        -- yet") left of the bar's place; nothing, and the words may run to the edge's margin.
        local right = 14
        if act then
            right = 14 + Style.Wide(self.act.text, 130) + RIGHT_GAP
        elseif chance ~= nil then
            right = 14 + 44 + 8 + Style.Wide(self.chance, chance and 30 or 80) + RIGHT_GAP
        elseif needs then
            right = 14 + 44 + 8 + Style.Wide(self.chance, (#needs + 6) * 6.5) + RIGHT_GAP
        end
        self:Room(right)
    end
    -- The line beside the name stops `right` short of the row's right edge, clear of what's
    -- there. Where it doesn't fit, it gives way whole from its end, a part at a time ("Hands ·
    -- Crafted, Leatherworking", then "Hands · Crafted", then "Hands"), never cut mid-word.
    -- The name is as wide as it's written; only one too long to leave `right` clear is held short of
    -- it, cut by the game ("..."). The line beside it is held to its room the same way.
    function r:Room(right)
        local avail = math.max(1, width - 46 - right)
        self.name:SetWidth(0)
        local named = Style.Wide(self.name, 150)
        if named > avail then
            self.name:SetWidth(avail)
            named = avail
        end
        local room = math.max(0, avail - named - 10)
        local text = self.full or ""
        self.sub:SetWidth(0)
        while true do
            self.sub:SetText(text)
            if text == "" or Style.Wide(self.sub, #text * 6.5) <= room then break end
            local comma, dot = text:match("^(.*), .-$"), text:match("^(.*) \194\183 .-$")
            text = (comma and dot and (#comma > #dot and comma or dot)) or comma or dot or ""
        end
        self.sub:SetWidth(math.max(1, room))
        self:Fit()
    end
    return r
end

-- A dungeon's "Open guide" (`self` is its button, with the dungeon and its pieces): the dungeon's page in the
-- guide. The first piece of the card, in the order shown, that drops from a creature of the dungeon that isn't a
-- boss: the guide says so above its cards, as from Endgame's goal card. A boss's piece has no such line.
local function OpenGuide(self)
    if not (ns.Dungeons and self.dungeon) then return end
    ns.Dungeons.want = self.dungeon
    for _, piece in ipairs(ns.EndgameGoalWhy and self.pieces or {}) do
        local e = piece.row.goal.e
        local at
        for _, r in ipairs(Goal.From(e).runs or {}) do
            if r.dungeon == self.dungeon and (not at or (r.boss == piece.boss and at.boss ~= piece.boss)) then at = r end
        end
        local why = at and ns.EndgameGoalWhy({ id = piece.row.goal.id, e = e }, self.dungeon, at.boss, at.encounter)
        if why then
            ns.Dungeons.wantTab = "bosses"
            ns.Dungeons.wantFrom = why
            break
        end
    end
    Window.Open("dungeons")
end

-- A dungeon's card: its name, where it is, how many pieces and the share of runs that bring
-- one, and a way to its page in the dungeon guide.
local function RunCard(parent, width)
    local card = CreateFrame("Frame", nil, parent)
    card:SetWidth(width)
    Style.Box(card, 6, "well", "cardLine")
    card.edge = Style.Edge(card, 6)
    card.name = Style.Text(card, 15, "text", nil, true)
    card.name:SetPoint("TOPLEFT", 14, -11)
    card.tag = Style.Tag(card, "best run now", "gold", true)
    card.tag:SetPoint("LEFT", card.name, "RIGHT", 10, 0)
    card.zone = Style.Text(card, 12, "muted")
    card.open = Words(card, "Open guide", OpenGuide)
    card.open:SetPoint("TOPRIGHT", -14, -10)
    card.share = Style.Text(card, 12, "muted")
    card.count = Style.Text(card, 14, "text", nil, true)
    card.count:SetPoint("RIGHT", card.share, "LEFT", -8, 0)
    function card:Set(run, first)
        self.name:SetText(run.name)
        self.edge:SetShown(first)
        self.tag:SetShown(first)
        self.zone:ClearAllPoints()
        self.zone:SetPoint("LEFT", first and self.tag or self.name, "RIGHT", 10, 0)
        self.zone:SetText(run.raid and "Raid" or (run.dungeon and run.dungeon.zone or ""))
        local guide = run.dungeon and ns.Dungeons and ns.Dungeons.running and true or false
        self.open.dungeon, self.open.pieces = run.dungeon, run.pieces
        self.open:SetShown(guide)
        self.share:ClearAllPoints()
        if guide then self.share:SetPoint("RIGHT", self.open, "LEFT", -18, 0) else self.share:SetPoint("TOPRIGHT", -14, -13) end
        self.count:SetText(("%d piece%s"):format(#run.pieces, #run.pieces == 1 and "" or "s"))
        -- The heading's line gives way whole, from the least needed: the zone, then the share
        -- of runs in its short form, then the share.
        local pct = run.any and math.max(1, math.floor(run.any * 100 + 0.5))
        local left = 14 + Style.Wide(self.name, 150) + (first and (10 + (self.tag:GetWidth() or 90)) or 0) + 10
        local right = 14 + (guide and (Style.Wide(self.open.text, 70) + 18) or 0) + Style.Wide(self.count, 60) + 8
        local room = width - left - right
        local long, short = pct and ("%d%% chance a run"):format(pct) or "", pct and ("%d%% a run"):format(pct) or ""
        self.share:SetText(long)
        if Style.Wide(self.share, 120) > room then self.share:SetText(short) end
        if Style.Wide(self.share, 80) > room then self.share:SetText("") end
        room = room - Style.Wide(self.share, 0) - 10
        self.zone:SetWidth(math.max(1, room))
        self.zone:SetWordWrap(false)
        self.zone:SetShown(room >= Style.Wide(self.zone, 80))
        self:SetHeight(RUN_HEAD + #run.pieces * PIECE_H + 4)
    end
    return card
end

-- The column: a heading, then a list that scrolls when a class has many places to go. `note`
-- is what the heading says at its right.
local function Runs(view, width, height, onUse, onAdd, onBack, note)
    note = note or "most pieces for you first"
    local col = CreateFrame("Frame", nil, view)
    col:SetSize(width, height)
    col:SetPoint("TOPLEFT", LEFT_W + COL_GAP, -(HERO_H + HERO_GAP))
    local head = Style.Section(col, width)
    head:SetPoint("TOPLEFT")
    head.title:SetText("WHERE TO GO")
    head.note:SetText(note)
    -- With a slot's picks showing, the way back to what to run, at the heading's right.
    local back = Words(col, "\226\128\185 BACK", onBack)
    back:SetPoint("RIGHT", head, "RIGHT", 0, 0)
    back:Hide()
    local inner = width - 10
    local scroll, child = Style.Scroller(col, width, height - HEAD_H - 4, inner, 0)
    scroll:SetPoint("TOPLEFT", 0, -(HEAD_H + 4))
    local cards, pieces = {}, {}
    local otherHead = Style.Section(child, inner)
    otherHead.title:SetText("FROM ELSEWHERE")
    local otherCard = CreateFrame("Frame", nil, child)
    otherCard:SetWidth(inner)
    Style.Box(otherCard, 6, "well", "cardLine")
    local more = Style.Text(child, 13, "muted")
    local empty = Style.Text(col, 14, "muted")
    empty:SetPoint("TOPLEFT", 0, -(HEAD_H + 16))
    empty:SetWidth(width)
    empty:SetJustifyH("LEFT")
    local function Piece(i)
        if not pieces[i] then pieces[i] = PieceRow(child, inner) end
        return pieces[i]
    end
    -- A chosen slot's other choices, at the column's top: the set's piece, then the weights'
    -- best, each with how it stands against it. Made the first time a slot is chosen: Near
    -- your level shows its own list instead, and has no use for them.
    local choiceHead, choiceCard, weighed, runsHead, addBox, addSaid, Choice
    local choices = {}
    local function MakeChoices()
        if choiceHead then return end
        choiceHead = Style.Section(child, inner)
        choiceCard = CreateFrame("Frame", nil, child)
        choiceCard:SetWidth(inner)
        Style.Box(choiceCard, 6, "well", "cardLine")
        -- Under the picks of WoWSims' set: their % are the weights', the set is the sims'.
        weighed = Style.Text(child, 12, "muted")
        weighed:SetWidth(inner)
        weighed:SetJustifyH("LEFT")
        weighed:SetText("The % numbers come from your stat weights, a rough guide. WoWSims' set is fully tested: when they disagree, trust the set.")
        runsHead = Style.Section(child, inner)
        runsHead.title:SetText("WHERE TO GO")
        runsHead.note:SetText(note)
        Choice = function(i)
            if choices[i] then return choices[i] end
            local r = PieceRow(choiceCard, inner)
            -- The piece into the set (a change that waits to be saved): "Switch" for the piece in
            -- the place, "Choose" where the place is empty.
            -- A piece that can't go here says why on the add box's line, as the box does.
            r.use = Words(r, "Switch", function(self) addSaid:SetText(onUse(self.id) or "") end)
            r.use:SetPoint("RIGHT", -14, 0)
            r.against = Style.Text(r, 13, "muted")
            choices[i] = r
            return r
        end
        -- Any item for the slot: its ID, a link or a Wowhead address, as on Near your level.
        addBox = Style.Field(choiceCard, inner - 28 - 70 - 8)
        addBox.hint = Style.Text(addBox.well, 12, "muted")
        addBox.hint:SetPoint("LEFT", 8, 0)
        addBox.hint:SetText("Add an item: its ID, a link or a Wowhead URL")
        addBox:SetScript("OnTextChanged", Guard(function(self) addBox.hint:SetShown(self:GetText() == "" and not self:HasFocus()) end))
        addBox:SetScript("OnEditFocusGained", Guard(function() addBox.hint:Hide() end))
        addBox:SetScript("OnEditFocusLost", Guard(function(self) addBox.hint:SetShown(self:GetText() == "") end))
        addSaid = Style.Text(choiceCard, 12, "gold")
        local function Add()
            local said = onAdd(addBox:GetText())
            addSaid:SetText(said or "")
            if not said then addBox:SetText("") addBox:ClearFocus() end
        end
        local addButton = Style.Button(choiceCard, "Add", "plain", 70)
        addButton:SetHeight(26)
        addButton:SetPoint("LEFT", addBox.well, "RIGHT", 8, 0)
        addButton:SetScript("OnClick", Guard(Add))
        addBox:SetScript("OnEnterPressed", Guard(Add))
        -- Shift-clicking an item while the box has the cursor puts its link there.
        Style.TakesLinks(addBox, Gear)
        col.addBox = addBox
    end
    local function Choices(choice)
        local shown = choice ~= nil
        if shown then MakeChoices() end
        if not choiceHead then
            head.title:SetText("WHERE TO GO")
            head.note:SetText(note)
            back:Hide()
            return 0
        end
        choiceHead:SetShown(shown)
        choiceCard:SetShown(shown)
        weighed:SetShown(shown and choice.set ~= nil and not choice.own)
        runsHead:SetShown(shown)
        local pick = shown and (choice.row.pick or choice.row.goal)
        local n = shown and (#choice.others + (pick and 1 or 0)) or 0
        head.title:SetText(shown and (choice.row.label:upper() .. " · " .. n .. (n == 1 and " PICK" or " PICKS")) or "WHERE TO GO")
        head.note:SetText(shown and "" or note)
        back:SetShown(shown)
        if not shown then
            for _, r in ipairs(choices) do r:Hide() end
            return 0
        end
        local list = pick and { { pick = true, piece = pick } } or {}
        for _, o in ipairs(choice.others) do list[#list + 1] = o end
        for k, o in ipairs(list) do
            local r = Choice(k)
            local from = Goal.From(o.piece.e)
            local where = Gear.GoalSources(from, Goal.BEFORE)[1] or ""
            r:Set({ goal = o.piece, gains = nil }, Goal.BEFORE, (o.pick and ((choice.own or choice.draft) and "your pick · " or choice.set and (choice.row.estimate and "by your stat weights · " or "pre-BiS · ") or "your goal · ") or o.base and (o.estimate and "by your stat weights · " or "WoWSims' pick · ") or "") .. where, nil)
            local worn = o.pick and choice.row.done
            if worn then GoldTick(r, r.against):Show() elseif r.goldTick then r.goldTick:Hide() end
            r.against:SetText(o.pick and (worn and "|cffe3b04bworn|r" or "|cffe3b04bpick|r") or (o.against and ("%+d%%"):format(math.floor(o.against * 100 + 0.5)) or ""))
            r.use.id = o.piece.id
            r.use.text:SetText(pick and "Switch" or "Choose")
            r.use:SetWidth(Style.Wide(r.use.text, 48))
            r.use:SetShown(not o.pick)
            r.against:ClearAllPoints()
            r.against:SetPoint("RIGHT", o.pick and r or r.use, o.pick and "RIGHT" or "LEFT", o.pick and -14 or -12, 0)
            -- Its source stops short of how it stands and Use this.
            r:Room(14 + (o.pick and 0 or (Style.Wide(r.use.text, 60) + 12)) + (r.against:GetText() ~= "" and (Style.Wide(r.against, 40) + 10) or 0))
            r.rule:SetShown(k > 1)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -((k - 1) * PIECE_H))
            r:Show()
        end
        for k = #list + 1, #choices do choices[k]:Hide() end
        local foot = #list * PIECE_H
        addBox.well:ClearAllPoints()
        addBox.well:SetPoint("TOPLEFT", choiceCard, "TOPLEFT", 14, -(foot + 8))
        addSaid:ClearAllPoints()
        addSaid:SetPoint("TOPLEFT", addBox.well, "BOTTOMLEFT", 0, -4)
        foot = foot + 44 + (addSaid:GetText() ~= "" and 16 or 0)
        choiceCard:ClearAllPoints()
        choiceCard:SetPoint("TOPLEFT", 0, 0)
        choiceCard:SetHeight(foot)
        if weighed:IsShown() then
            weighed:ClearAllPoints()
            weighed:SetPoint("TOPLEFT", choiceCard, "BOTTOMLEFT", 0, -8)
            foot = foot + 8 + math.max(weighed:GetStringHeight() or 0, 30)
        end
        runsHead:ClearAllPoints()
        runsHead:SetPoint("TOPLEFT", 0, -(foot + CARD_GAP + 6))
        return foot + CARD_GAP + 6 + HEAD_H + 2
    end
    function col:Paint(s, stage, choice)
        local y, used = Choices(choice), 0
        local start = y
        for i, run in ipairs(s.runs) do
            if not cards[i] then cards[i] = RunCard(child, inner) end
            local card = cards[i]
            card:Set(run, i == 1)
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", 0, -y)
            card:Show()
            for k, piece in ipairs(run.pieces) do
                used = used + 1
                local r = Piece(used)
                local who = piece.boss and (piece.boss .. (piece.more > 0 and (" +" .. piece.more) or "")) or nil
                r:Set(piece.row, stage, piece.row.label .. (who and (" · " .. who) or ""), piece.chance or false)
                r.rule:Show()
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -(y + RUN_HEAD + (k - 1) * PIECE_H))
                r:Show()
            end
            y = y + RUN_HEAD + #run.pieces * PIECE_H + 4 + CARD_GAP
        end
        for i = #s.runs + 1, #cards do cards[i]:Hide() end
        local others = #s.other > 0
        otherHead:SetShown(others)
        otherCard:SetShown(others)
        if others then
            y = y + (y > 0 and 6 or 0)
            otherHead:ClearAllPoints()
            otherHead:SetPoint("TOPLEFT", 0, -y)
            y = y + HEAD_H + 2
            otherCard:ClearAllPoints()
            otherCard:SetPoint("TOPLEFT", 0, -y)
            otherCard:SetHeight(#s.other * PIECE_H)
            local orders = ns.Orders and ns.Orders.running
            for k, row in ipairs(s.other) do
                used = used + 1
                local r = Piece(used)
                local from = Goal.From(row.goal.e)
                -- A craft that binds when made can't be ordered: it would bind to the guildmate who makes it.
                r:Set(row, stage, row.label .. " · " .. from.text, nil, from.kind == "crafted" and not from.bound and orders,
                    Goal.Takes and Goal.Takes(row.goal.id))
                r.rule:SetShown(k > 1)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -(y + (k - 1) * PIECE_H))
                r:Show()
            end
            y = y + #s.other * PIECE_H + CARD_GAP
        end
        for i = used + 1, #pieces do pieces[i]:Hide() end
        -- What has no known source is its count: the pieces are in the slots' list.
        more:SetShown(s.unknown > 0)
        if s.unknown > 0 then
            more:ClearAllPoints()
            more:SetPoint("TOPLEFT", 14, -y)
            more:SetText(("+ %d more"):format(s.unknown))
            y = y + 24
        end
        -- Nothing to go for: said under the heading, wherever it stands (under a slot's picks too).
        local none = y == start
        empty:SetShown(none)
        if none then
            local open = false
            for _, row in ipairs(s.rows or {}) do
                if row.open then open = true end
            end
            empty:SetText(s.slots > 0 and s.done == s.slots and "Every slot is at your goal."
                or open and "Choose pieces for your empty slots to see where to go."
                or "Nothing to go and get that we know of yet.")
            empty:ClearAllPoints()
            if start > 0 then
                empty:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -(start + 4))
                y = y + 24
            else
                empty:SetPoint("TOPLEFT", 0, -(HEAD_H + 16))
            end
        end
        child:SetHeight(math.max(1, y))
        scroll:UpdateScrollChildRect()
        scroll:Place()
    end
    return col
end

---------------------------------------------------------------------------
-- Near your level's right column with no slot picked: where to get each
-- slot's best upgrade, by kind. The dungeons first, most upgrades first: the
-- first as At 60's card, the rest two across, smaller. Then QUESTS, then
-- CRAFTED, WORLD DROPS and VENDORS two across, each only where it has a piece,
-- then how many have no known source. At 60 keeps its own column (Runs).
---------------------------------------------------------------------------
local TWICE = "\195\1512"               -- "x2", for a piece that is the upgrade of two places
local SMALL_HEAD = 36                   -- a small dungeon card's name line
local FOOT_LINE = 18                    -- a muted line at a card's foot

-- A piece's line in one of Near's cards: its picture and name (its tooltip on them), "x2" where it is the upgrade
-- of two places, muted words beside the name (`beside`: who drops it) and at the right (`right`: the quest). The
-- name keeps its room first, then the words at the right, cut by the game ("...") past what's left; the words
-- beside the name give way whole, never cut. `where` (the vendor, the zone) is said in its tooltip, not on the
-- line: once, in the tooltip's own words where they already name it.
local function NearLine(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(PIECE_H)
    r:SetFrameLevel(parent:GetFrameLevel() + 3)
    r.rule = Style.Rule(r, "TOP", "line")
    r.box = IconBox(r, 22)
    r.box:SetPoint("LEFT", 14, 0)
    r.name = Style.Text(r, 14, "text")
    r.name:SetPoint("LEFT", 46, 0)
    r.name:SetWordWrap(false)
    r.twice = Style.Tag(r, TWICE, "plain", true)
    r.twice:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
    r.beside = Style.Text(r, 12, "muted")
    r.beside:SetJustifyH("LEFT")
    r.beside:SetWordWrap(false)
    r.right = Style.Text(r, 12, "muted")
    r.right:SetPoint("RIGHT", -14, 0)
    r.right:SetJustifyH("RIGHT")
    r.right:SetWordWrap(false)
    Tipped(r, 46)
    -- `piece` is { row, n }: the slot's row whose upgrade it is, and how many places it fills.
    function r:Set(piece, width, beside, right, where)
        local row = piece.row
        self:SetWidth(width)
        local name, quality, texture = ItemInfo(row.goal.id)
        self.box.icon:SetTexture(texture)
        self.name:SetText(Colored(name, quality or row.goal.e.quality))
        self.item, self.adds, self.lines = row.goal.id, row.gains, Gear.GoalSources(Goal.From(row.goal.e), Goal.BEFORE)
        -- A piece got this way has one line there, how it's got ("Vendor, Creeg Bothunk · The Barrens"); where
        -- that doesn't name the place (a vendor Wowhead doesn't name, "A vendor in Orgrimmar"), `where` is the line.
        if where and where ~= "" then
            local said = false
            for _, line in ipairs(self.lines) do
                if line:find(where, 1, true) then said = true end
            end
            if not said then self.lines = { where } end
        end
        local avail = width - 46 - 14
        local twice = piece.n > 1
        self.twice:SetShown(twice)
        local tagW = twice and ((self.twice.wide or 30) + 8) or 0
        right = right or ""
        self.right:SetWidth(0)
        self.right:SetText(right)
        self.name:SetWidth(0)
        local named = Style.Wide(self.name, 150)
        local rightW = right ~= "" and Style.Wide(self.right, #right * 6) or 0
        if rightW > 0 then
            rightW = math.min(rightW, math.max(avail - tagW - named - 16, math.floor(avail * 0.4)))
            self.right:SetWidth(rightW)
        end
        local room = avail - tagW - (rightW > 0 and (rightW + 16) or 0)
        if named > room then
            self.name:SetWidth(math.max(1, room))
            named = room
        end
        beside = beside or ""
        self.beside:ClearAllPoints()
        self.beside:SetPoint("LEFT", twice and self.twice or self.name, "RIGHT", twice and 8 or 10, 0)
        self.beside:SetText(beside)
        local besideRoom = room - named - 10
        if beside ~= "" and Style.Wide(self.beside, #beside * 6) > besideRoom then self.beside:SetText("") end
        self:Fit()
    end
    return r
end

-- A dungeon after the first, half the column wide: its name, the share of runs that bring a piece at the right
-- ("chance not known yet" where none is counted), a line a piece with who drops it, and Open guide at its foot.
local function SmallRunCard(parent, width)
    local card = CreateFrame("Frame", nil, parent)
    card:SetWidth(width)
    Style.Box(card, 6, "well", "cardLine")
    card.name = Style.Text(card, 14, "text", nil, true)
    card.name:SetPoint("TOPLEFT", 14, -12)
    card.name:SetWordWrap(false)
    card.share = Style.Text(card, 12, "muted")
    card.share:SetPoint("TOPRIGHT", -14, -13)
    card.share:SetJustifyH("RIGHT")
    card.open = Words(card, "Open guide", OpenGuide)
    card.open:SetPoint("BOTTOMLEFT", 14, 8)
    card.lines = {}
    -- `pieces` are the run's, a line each: { row, n, who }. Gives the card's height.
    function card:Set(run, pieces)
        self.name:SetText(run.name)
        local pct = run.any and math.max(1, math.floor(run.any * 100 + 0.5))
        self.share:SetText(pct and ("%d%% a run"):format(pct) or "chance not known yet")
        self.name:SetWidth(0)
        local room = width - 28 - Style.Wide(self.share, 110) - 10
        if Style.Wide(self.name, 120) > room then self.name:SetWidth(math.max(1, room)) end
        for k, piece in ipairs(pieces) do
            local r = self.lines[k] or NearLine(self)
            self.lines[k] = r
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(SMALL_HEAD + (k - 1) * PIECE_H))
            r.rule:SetShown(k > 1)
            r:Set(piece, width, piece.who, nil)
            r:Show()
        end
        for k = #pieces + 1, #self.lines do self.lines[k]:Hide() end
        local guide = run.dungeon and ns.Dungeons and ns.Dungeons.running and true or false
        self.open.dungeon, self.open.pieces = run.dungeon, run.pieces
        self.open:SetShown(guide)
        local h = SMALL_HEAD + #pieces * PIECE_H + (guide and 32 or 8)
        self:SetHeight(h)
        return h
    end
    return card
end

-- One kind's group: its heading (a note, or "Order from your guild", at its right), a card with a line a piece,
-- and muted lines at the card's foot. A line's `right` words are at its right; its `where`, in its tooltip.
local function KindGroup(parent)
    local g = {}
    g.head = Style.Section(parent, 100)
    g.card = CreateFrame("Frame", nil, parent)
    Style.Box(g.card, 6, "well", "cardLine")
    g.act = Words(parent, "Order from your guild", function() Window.Open("guildcrafts") end)
    g.act:SetPoint("RIGHT", g.head, "RIGHT", 0, 0)
    g.lines, g.feet = {}, {}
    -- At `x`, `y` in the column, `width` across: `entries` a line each ({ piece, right }), `feet` the muted lines
    -- under them. Gives its height.
    function g:Set(x, y, width, title, note, entries, feet, act)
        self.head:ClearAllPoints()
        self.head:SetPoint("TOPLEFT", x, -y)
        self.head:SetWidth(width)
        self.head.title:SetText(title)
        self.head.note:SetText(act and "" or note or "")
        self.act:SetShown(act and true or false)
        self.card:ClearAllPoints()
        self.card:SetPoint("TOPLEFT", x, -(y + HEAD_H + 2))
        self.card:SetWidth(width)
        for k, entry in ipairs(entries) do
            local r = self.lines[k] or NearLine(self.card)
            self.lines[k] = r
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(4 + (k - 1) * PIECE_H))
            r.rule:SetShown(k > 1)
            r:Set(entry.piece, width, nil, entry.right, entry.where)
            r:Show()
        end
        for k = #entries + 1, #self.lines do self.lines[k]:Hide() end
        local h = 4 + #entries * PIECE_H
        for k, words in ipairs(feet) do
            local t = self.feet[k]
            if not t then
                t = Style.Text(self.card, 12, "muted")
                t:SetJustifyH("LEFT")
                t:SetWordWrap(false)
                self.feet[k] = t
            end
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", 14, -(h + 2 + (k - 1) * FOOT_LINE))
            t:SetWidth(width - 28)
            t:SetText(words)
            t:Show()
        end
        for k = #feet + 1, #self.feet do self.feet[k]:Hide() end
        h = h + (#feet > 0 and (#feet * FOOT_LINE + 6) or 4)
        self.card:SetHeight(h)
        self.head:Show()
        self.card:Show()
        return HEAD_H + 2 + h
    end
    function g:Hide()
        self.head:Hide()
        self.card:Hide()
        self.act:Hide()
    end
    return g
end

-- The profession and skill a crafted piece's recipe is learned at, from the recipes' own data (a recipe's
-- item made and its skill): { line, name, skill }, the lowest skill where several make it. Kept a piece.
local craftOf = {}
local function CraftOf(id)
    local had = craftOf[id]
    if had ~= nil then return had or nil end
    local found = false
    for line, source in pairs(ns.ProfessionData or {}) do
        if type(line) == "number" and type(source) == "table" and type(source.recipes) == "table" then
            for _, r in ipairs(source.recipes) do
                if r[6] == id and r[2] then
                    if not found or r[2] < found.skill or (r[2] == found.skill and line < found.line) then
                        found = { line = line, name = source.name, skill = r[2] }
                    end
                end
            end
        end
    end
    craftOf[id] = found
    return found or nil
end

-- The crafted pieces' foot: a line a profession, "Blacksmithing 95 · you're at 25", the most skill its pieces
-- ask; the first part alone where you don't have it.
local function CraftFeet(entries)
    local by, order = {}, {}
    for _, entry in ipairs(entries) do
        local craft = CraftOf(entry.piece.row.goal.id)
        if craft then
            local had = by[craft.line]
            if not had then
                had = { line = craft.line, name = craft.name, skill = craft.skill }
                by[craft.line] = had
                order[#order + 1] = had
            end
            had.skill = math.max(had.skill, craft.skill)
        end
    end
    if #order == 0 then return {} end
    local mine = {}
    local P = ns.Professions
    local ok, list = false, nil
    if P and P.Mine then ok, list = pcall(P.Mine) end
    for _, p in ipairs(ok and type(list) == "table" and list or {}) do
        if p.line then mine[p.line] = p.skill end
    end
    local feet = {}
    for _, p in ipairs(order) do
        feet[#feet + 1] = ("%s %d"):format(p.name, p.skill) .. (mine[p.line] and (" \194\183 you're at %d"):format(mine[p.line]) or "")
    end
    return feet
end

-- A vendor's piece's words at the right of its line: the vendor and where ("Creeg Bothunk · The Barrens"), the
-- city it's sold in where Wowhead names no vendor, as Endgame's goal card says it; a PvP piece, "PvP".
local function VendorWords(e, from)
    if from.kind == "pvp" then return from.text end
    local place = e.place or ""
    if place ~= "" then return place end
    local F = ns.EndgameGoalFacts
    local city = F and F.SoldCity and F.SoldCity(e)
    return city and ("A vendor in " .. city) or (F and F.NO_VENDOR) or "A vendor, place not known"
end

local function NearWhere(view, width, height, top)
    local col = CreateFrame("Frame", nil, view)
    col:SetSize(width, height)
    col:SetPoint("TOPLEFT", LEFT_W + COL_GAP, -top)
    local head = Style.Section(col, width)
    head:SetPoint("TOPLEFT")
    local inner = width - 10
    local half = math.floor((inner - CARD_GAP) / 2)
    local scroll, child = Style.Scroller(col, width, height - HEAD_H - 4, inner, 0)
    scroll:SetPoint("TOPLEFT", 0, -(HEAD_H + 4))
    local first = RunCard(child, inner)
    local pieces, smalls = {}, {}
    local groups = { quest = KindGroup(child), crafted = KindGroup(child), world = KindGroup(child), vendor = KindGroup(child) }
    local more = Style.Text(child, 13, "muted")
    local empty = Style.Text(col, 14, "muted")
    empty:SetPoint("TOPLEFT", 0, -(HEAD_H + 16))
    empty:SetWidth(width)
    empty:SetJustifyH("LEFT")
    empty:SetText("Nothing to go and get that we know of yet.")
    -- Each piece once, in the order given, with how many places it fills (a run's piece says, Goal.Runs).
    local function Once(list, Row)
        local out, at = {}, {}
        for _, item in ipairs(list) do
            local row = Row(item)
            local id = row.goal.id
            local places = type(item.places) == "number" and item.places or 1
            if at[id] then
                at[id].n = at[id].n + places
            else
                at[id] = { row = row, n = places, item = item }
                out[#out + 1] = at[id]
            end
        end
        return out
    end
    -- `s` is Near's rows, their runs, the rows got another way and how many have no known source (NearRuns).
    function col:Paint(s)
        local runs = s.runs
        head.title:SetText(#runs > 0 and "WHERE TO GET THEM \194\183 DUNGEONS" or "WHERE TO GET THEM")
        head.note:SetText(#runs > 0 and "most upgrades first" or "")
        local y, used = 0, 0
        first:SetShown(runs[1] ~= nil)
        if runs[1] then
            first:Set(runs[1], true)
            first:ClearAllPoints()
            first:SetPoint("TOPLEFT", 0, 0)
            for k, piece in ipairs(runs[1].pieces) do
                used = used + 1
                local r = pieces[used] or PieceRow(child, inner)
                pieces[used] = r
                local who = piece.boss and (piece.boss .. (piece.more > 0 and (" +" .. piece.more) or "")) or nil
                r:Set(piece.row, Goal.BEFORE, piece.row.label .. (who and (" \194\183 " .. who) or ""), piece.chance or false)
                r.rule:Show()
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -(RUN_HEAD + (k - 1) * PIECE_H))
                r:Show()
            end
            y = RUN_HEAD + #runs[1].pieces * PIECE_H + 4 + CARD_GAP
        end
        for i = used + 1, #pieces do pieces[i]:Hide() end
        -- The rest two across, a row as tall as its taller card.
        local rowH = 0
        for i = 2, #runs do
            local k = i - 1
            local card = smalls[k] or SmallRunCard(child, half)
            smalls[k] = card
            local list = Once(runs[i].pieces, function(piece) return piece.row end)
            for _, piece in ipairs(list) do
                local p = piece.item
                piece.who = p.boss and (p.boss .. (p.more > 0 and (" +" .. p.more) or "")) or ""
            end
            rowH = math.max(rowH, card:Set(runs[i], list))
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", (k % 2 == 1) and 0 or (half + CARD_GAP), -y)
            card:Show()
            if k % 2 == 0 or i == #runs then
                y = y + rowH + CARD_GAP
                rowH = 0
            end
        end
        for k = math.max(1, #runs), #smalls do smalls[k]:Hide() end
        -- The rest by how they're got.
        local by = { quest = {}, crafted = {}, world = {}, vendor = {} }
        for _, row in ipairs(s.other) do
            local kind = Goal.From(row.goal.e).kind
            kind = (kind == "zone" and "world") or (kind == "pvp" and "vendor") or kind
            if by[kind] then by[kind][#by[kind] + 1] = row end
        end
        local function Same(row) return row end
        local quests, crafted = Once(by.quest, Same), Once(by.crafted, Same)
        local world, vendors = Once(by.world, Same), Once(by.vendor, Same)
        local entries = { quest = {}, crafted = {}, world = {}, vendor = {} }
        local anywhere, order = false, false
        local orders = ns.Orders and ns.Orders.running
        -- A quest's name is at its line's right. In the cards two across (crafted, world drops, vendors) the
        -- name has the whole line, and the vendor or the zone is in the line's tooltip, so the cards read alike.
        for kind, list in pairs({ quest = quests, crafted = crafted, world = world, vendor = vendors }) do
            for _, piece in ipairs(list) do
                local e = piece.row.goal.e
                local from = Goal.From(e)
                local right, where
                if kind == "quest" then
                    right = e.place
                elseif kind == "vendor" then
                    where = VendorWords(e, from)
                elseif kind == "world" then
                    if from.kind == "zone" then where = from.text:match(" \194\183 (.*)$") or from.text else anywhere = true end
                elseif kind == "crafted" then
                    -- A craft that binds when made can't be ordered: it would bind to the guildmate who makes it.
                    if orders and not from.bound then order = true end
                end
                -- One that takes what you don't have yet says so at its right, in red, the quest's name to its tooltip.
                local takes = Goal.Takes and Goal.Takes(piece.row.goal.id)
                if takes then
                    where = where or right
                    right = "|cff" .. ((Style.hex and Style.hex.red) or "ef7a66") .. "needs " .. takes .. "|r"
                end
                entries[kind][#entries[kind] + 1] = { piece = piece, right = right, where = where }
            end
        end
        if #quests > 0 then
            y = y + (y > 0 and 6 or 0)
            -- How many quests: the pieces' places, each once (a piece with none counts as one).
            local named, count = {}, 0
            for _, piece in ipairs(quests) do
                local place = piece.row.goal.e.place or ""
                if place == "" or not named[place] then count = count + 1 end
                named[place] = true
            end
            y = y + groups.quest:Set(0, y, inner, "QUESTS", count == 1 and "1 quest" or (count .. " quests"), entries.quest, {}) + CARD_GAP
        else
            groups.quest:Hide()
        end
        -- Crafted, world drops and vendors, two across; one alone in its row has the width.
        local across = {}
        if #crafted > 0 then across[#across + 1] = { groups.crafted, "CRAFTED", entries.crafted, CraftFeet(entries.crafted), order } else groups.crafted:Hide() end
        if #world > 0 then across[#across + 1] = { groups.world, "WORLD DROPS", entries.world, anywhere and { "Anywhere around your level" } or {} } else groups.world:Hide() end
        if #vendors > 0 then across[#across + 1] = { groups.vendor, "VENDORS", entries.vendor, {} } else groups.vendor:Hide() end
        if #across > 0 then y = y + (y > 0 and 6 or 0) end
        local i = 1
        while i <= #across do
            local a, b = across[i], across[i + 1]
            local w = b and half or inner
            local h = a[1]:Set(0, y, w, a[2], nil, a[3], a[4], a[5])
            if b then h = math.max(h, b[1]:Set(half + CARD_GAP, y, w, b[2], nil, b[3], b[4], b[5])) end
            y = y + h + CARD_GAP
            i = i + 2
        end
        -- What has no known source is its count: the pieces are in the slots' list.
        more:SetShown(s.unknown > 0)
        if s.unknown > 0 then
            more:ClearAllPoints()
            more:SetPoint("TOPLEFT", 14, -y)
            more:SetText(("+ %d more"):format(s.unknown))
            y = y + 24
        end
        empty:SetShown(y == 0)
        child:SetHeight(math.max(1, y))
        scroll:UpdateScrollChildRect()
        scroll:Place()
    end
    return col
end

-- At 60's pieces and sizes, for Near your level, laid out the same way: its slots' lines down
-- the left, and Run next at the right.
Gear.GoalParts = {
    SlotList = SlotList, Runs = Runs, Words = Words, IconBox = IconBox, NearWhere = NearWhere,
    TOP = TOP, HERO_H = HERO_H, HERO_GAP = HERO_GAP, LEFT_W = LEFT_W, COL_GAP = COL_GAP, HEAD_H = HEAD_H,
    FOOT = FOOT, NAME_X = NAME_X, ICON_X = ICON_X, PLACES = PLACES,
}

---------------------------------------------------------------------------
-- The view, and the tabs that choose it. The Gear page calls this as it's
-- built; page.Goal(spec) then says how much room the tabs take and whether
-- this view is the one showing, painting it when it is.
---------------------------------------------------------------------------
function Gear.GoalView(page, width, height)
    local showing, stage, retrying, chosen = false, Goal.BEFORE, false, nil
    -- `shownFor`: the spec the page was last drawn for, which a change is made on.
    local last, menu, draft, shownFor
    -- The set last made from a Wowhead link and how it went ({ key, got, of }), said on the top card
    -- while the page stays open on that set.
    local imported
    local function Keep()
        ns.char.prebis = type(ns.char.prebis) == "table" and ns.char.prebis or {}
        return ns.char.prebis
    end
    local function Refresh() if page.Refresh then page.Refresh() end end
    -- The set you're on changed: this page, and the dashboard's page if it's open (Endgame's goal, build and
    -- raid night, Home's gear and top cards), are drawn again, once; a page that isn't open is drawn when it opens.
    local function SetChanged()
        if Window.Refresh then Window.Refresh() else Refresh() end
    end
    -- The goal's items as they stand before raids, for a new set: the set's, the weights', what you wear.
    local function Current()
        local ids = {}
        for i, row in ipairs(last and last[Goal.BEFORE].rows or {}) do
            ids[i] = (row.pick and row.pick.id) or (row.goal and row.goal.id) or (row.done and row.worn and row.worn.id) or 0
        end
        return ids
    end
    -- An item for the chosen slot. Into a set (WoWSims' or yours) it's a change that waits to be
    -- saved over your set, saved as a new one, or undone; with no set, a new set of yours.
    -- A ring or trinket worn only once can't be in both places of the pair, nor two that can't be
    -- worn together (Gear.Clash): what Use says instead.
    local PAIR = { [11] = 12, [12] = 11, [13] = 14, [14] = 13 }
    local function Refused(id)
        local other = PAIR[chosen]
        local there = other and Current()[other]
        local kind = chosen and (chosen <= 12 and "ring" or "trinket")
        if there and there == id and Gear.Unique and Gear.Unique(id) then
            return ("That can be worn only once, and it's in your set's other %s slot already."):format(kind)
        end
        if there and there ~= id and Gear.Clash and Gear.Clash(id, there) then
            return ("Only one of those can be worn, and your set's other %s slot has one already."):format(kind)
        end
    end
    -- Puts a piece in the chosen place; returns why not, where it can't go.
    local function Use(id)
        local set = last and last.set
        if not (chosen and id) then return end
        local no = Refused(id)
        if no then return no end
        if not set then
            local key = Goal.NewSet(Current(), nil)
            Keep().build = key
            Goal.SetSlot(key, chosen, id)
            return SetChanged()
        end
        draft = draft or { ids = Current(), labels = {}, spec = shownFor, build = Keep().build or "", cheap = Keep().cheap or false }
        draft.ids[chosen] = id
        local row = last[Goal.BEFORE].rows[chosen]
        local label, said = row and row.label, false
        for _, l in ipairs(draft.labels) do
            if l == label then said = true end
        end
        if label and not said then draft.labels[#draft.labels + 1] = label end
        Refresh()
    end
    -- What the top card's buttons do with a change.
    local function Draft(what)
        local set = last and last.set
        local changed = false
        if draft and set and what == "save" and set.own then
            Goal.SaveSet(set.key, draft.ids)
            changed = true
        elseif draft and set and what == "new" then
            local mine = set.own and Goal.OwnSet(set.key)
            Keep().build = Goal.NewSet(draft.ids, mine and mine.from or (not set.own and set.key) or nil)
            changed = true
        end
        draft = nil
        if changed then SetChanged() else Refresh() end
    end
    local function AddItem(text)
        local id = Gear.ParseItem and Gear.ParseItem(text)
        if not id then return "Paste an item ID or a Wowhead item link, or shift-click an item." end
        local fits = Goal.Fits(id, chosen)
        if fits == nil then
            if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            return "Looking that item up... press Add again in a moment."
        end
        if not fits then return "That doesn't go in this slot." end
        return Use(id)
    end
    -- Why a Wowhead link wasn't made a set, as Goal.ImportLink says, in the paste box's two lines.
    local NOT_IMPORTED = {
        link = { "That isn't a Wowhead gear planner link.", "Nothing changed. Copy it from the planner page." },
        empty = { "That link has no gear in it.", "Nothing changed. Add some gear in the planner first." },
        newer = { "That's a kind of link jsal.ui can't read yet.", "Nothing changed. An update to jsal.ui will read it." },
        none = { "None of that set's pieces are in Forever.", "Nothing changed. Try a link from Wowhead's Forever planner." },
    }
    -- A class as the game names it in the player's language, from its file name ("MAGE"), else as `fallback`
    -- has it; lower case as the line is in an English game, as the game writes it in any other.
    local function ClassWord(file, fallback)
        local names = type(LOCALIZED_CLASS_NAMES_MALE) == "table" and LOCALIZED_CLASS_NAMES_MALE or {}
        local word = names[file] or fallback or ""
        local locale = GetLocale and GetLocale() or "enUS"
        return locale:sub(1, 2) == "en" and word:lower() or word
    end
    local function NotImported(why, class)
        if why == "class" then
            -- The link's class by its file name ("high elf" is HIGHELF), both in the game's own words.
            local theirs = ClassWord(class:gsub("[%s%-]", ""):upper(), class)
            local name, file = UnitClass("player")
            return ("That's a %s set, and you're a %s."):format(theirs, ClassWord(file, name or file)),
                ("Nothing changed. Import it on your %s."):format(theirs)
        end
        local said = NOT_IMPORTED[why] or NOT_IMPORTED.link
        return said[1], said[2]
    end
    local function Sets(what, key, words)
        if what ~= "rename" and what ~= "import" then imported = nil end
        if what == "import" then
            -- A link made a set of yours and chosen; one that can't be says why, and nothing changes.
            local made, got, of = Goal.ImportLink(words)
            if not made then return NotImported(got, of) end
            Keep().build = made
            imported = { key = made, got = got, of = of }
        elseif what == "choose" then
            Keep().build = key
        elseif what == "build" then
            -- One of WoWSims' builds for your spec, kept for the character; deleting a set of yours
            -- comes back to it.
            Keep().build, Keep().base = key, key
        elseif what == "empty" then
            Keep().build = Goal.NewSet(nil, nil)
        elseif what == "new" then
            local set = last and last.set
            Keep().build = Goal.NewSet(Current(), set and (set.own and set.from or (not set.own and set.key)) or nil)
        elseif what == "rename" then
            Goal.RenameSet(key, words)
        elseif what == "delete" then
            -- Only the set you're on can be deleted; you're back on your default.
            Goal.DeleteSet(key)
            Keep().build = Keep().base
        end
        if what ~= "rename" then draft = nil end
        SetChanged()
    end
    -- What the sets menu is opened with, from the set the card is on.
    local function MenuArgs()
        local set = last and last.set
        return set and set.own and set.key or nil, set and set.name or nil, set and set.builds or nil,
            set and not set.own and set.key or nil, set and set.start or nil
    end
    -- The sets menu shut: a click on a spec, on Raids or Before raids, or on Near your level or At 60
    -- closes it there and then, whatever the sets are (a hunter's three specs list the same three).
    local function CloseSets()
        if menu and menu:IsShown() then menu:Hide() end
    end
    page.CloseSets = CloseSets
    -- And as the page is drawn, for what didn't come from a click: another spec, stage or tab than the one
    -- it opened on closes it, and so does a paint that would show anything else in it (another set's name,
    -- another default, another "+ New set from"), except while a set's new name is being typed in it.
    -- Opened again it lists them as they are. A paint with nothing changed leaves it open.
    local function MenuStale(spec, painted)
        if not (menu and menu:IsShown()) then return end
        if not showing or spec ~= menu.spec or stage ~= Goal.BEFORE or not Goal.running
            or (painted and (last.noWeights or (not menu:Typing() and menu.holds ~= MenuHolds(MenuArgs())))) then
            menu:Hide()
        end
    end
    local hero, list, runs, none, waiting
    local tabs = Style.Tabs(page, { { "near", "Near your level" }, { "goal", "At " .. Goal.LEVEL } }, function(key)
        CloseSets()
        showing = key == "goal"
        if page.Refresh then page.Refresh() end
    end)
    tabs:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -6)
    tabs:Hide()
    local view = CreateFrame("Frame", nil, page)
    view:SetPoint("TOPLEFT", page.heading, "BOTTOMLEFT", 0, -TOP)
    view:SetSize(width, height - TOP)
    view:Hide()
    -- An import's line is said while the page is open: put away with it.
    view:SetScript("OnHide", Guard(function() imported = nil end))
    local function Build()
        local body = height - TOP - HERO_H - HERO_GAP - FOOT
        hero = Hero(view, width, function(key)
            CloseSets()
            stage = key
            if page.Refresh then page.Refresh() end
        end, function(cheap)
            -- WoWSims' full set or its cheap one, kept for the character.
            Keep().cheap = cheap
            SetChanged()
        end, function(bar)
            menu = menu or SetsMenu(view, Sets)
            menu.spec = shownFor
            menu:Open(bar, MenuArgs())
        end, Draft)
        list = SlotList(view, math.max(24, math.min(38, math.floor((body - #GROUPS * HEAD_H) / PLACES))), function(i)
            chosen = chosen ~= i and i or nil
            if page.Refresh then page.Refresh() end
        end)
        runs = Runs(view, width - LEFT_W - COL_GAP, body, Use, AddItem, function()
            chosen = nil
            Refresh()
        end)
        waiting = Waiting(view, width, body)
        none = Style.Text(view, 14, "muted")
        none:SetPoint("TOPLEFT", 0, -(HERO_H + HERO_GAP))
        none:SetWidth(width)
        none:SetJustifyH("LEFT")
        none:SetText("This spec has no stat weights yet, so there's no goal to work out. Add some under Weights.")
        local about = Style.About(view, "Before raids, your goal is WoWSims' pre-raid set for your spec. WoWSims tests whole sets, so it counts things like the hit cap. Click a slot for other choices. With no WoWSims set, your goal is the best piece for each slot at level 60 by your stat weights. You can open it at any level.\n"
            .. "Before raids: dungeon drops, and crafts, quests and vendors as good as dungeon gear. Raids: raid boss drops.\n"
            .. "Items, bosses and chances are from Wowhead Forever, and are still filling in at level 60.")
        about:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", 0, 0)
    end
    -- The goal is worked out a few steps a frame when it isn't kept (Goal.Read's `later`): until it's
    -- in, what the page showed stays (below), and a slot asked for (`waitPlace`) is chosen once it is.
    -- Near your level can be what stays, with this view hidden: the page is drawn again once the goal
    -- is in while At 60 is still the tab picked.
    local waitPlace
    -- What the last paint drew: whether it drew a goal kept while a newer one is worked out (or none yet),
    -- the items it shows (their names and pictures), and what it asked the goal for.
    local behind, shownIds, asked = false, {}, nil
    -- What a goal still owes the game for the stage shown: before raids, that stage's own pieces.
    local function Owed(read)
        if not read then return 0 end
        if stage == Goal.BEFORE and read.waitingBefore then return read.waitingBefore end
        return read.waiting or 0
    end
    -- Told the goal is in: drawn again where the last paint was waiting for it, once.
    local function Ready()
        if behind and showing and page:IsVisible() and page.Refresh then page.Refresh() end
    end
    local function Quietly() end
    -- Whether items the game has just sent change what At 60 shows: everything the stage shown waits on
    -- has come (it's then worked out again and drawn once, with every piece), or a piece it shows that it
    -- doesn't wait on (its name and picture). While the rest are still coming nothing is drawn: Raids waits
    -- on about 2,000. Shown before raids with only the raids' stage waiting, the goal is worked out again
    -- quietly once that has come, so Raids is right when it's picked.
    page.GoalWants = function(came)
        if not (showing and last) then return false end
        local before = stage == Goal.BEFORE
        if not Goal.Settled then
            if not before then return false end
            if (last.waitingBefore or last.waiting or 0) > 0 then return true end
            for _, id in ipairs(came or {}) do
                if shownIds[id] then return true end
            end
            return false
        end
        if Owed(last) > 0 and Goal.Settled(last, before) then return true end
        if before and asked and last[Goal.RAIDS] and (last.waiting or 0) > 0 and Goal.Settled(last, false) then
            Goal.Read(asked.spec, asked.build, asked.cheap, asked.draft, Quietly, true, true)
        end
        -- A piece it gave up on that the game has sent after all: worked out again, with it.
        if Goal.Revived and Goal.Revived(last, before) then return true end
        -- A piece shown whose name is drawn already has nothing new to show: the game sends an item
        -- again for a tooltip, and a page drawn for each read "..." for the names it had let go.
        local coming = (before and last.comingBefore or last.coming) or {}
        for _, id in ipairs(came or {}) do
            if shownIds[id] and not coming[id] and not (Gear.Named and Gear.Named(id)) then return true end
        end
        return false
    end
    -- While the stage shown waits on the game: every few seconds what hasn't come is asked for again, and
    -- once everything has come (or been given up on) the page is drawn, once. What it gave up on is asked
    -- for again too, a few at a time (Goal.AskGivenUp), till each has had its few asks: one that comes
    -- has the goal worked out again (page.GoalWants).
    local LookAgain
    LookAgain = function()
        if retrying then return end
        retrying = true
        local owing = stage
        Compat.After(2.5, ns.Safe(Goal, function()
            retrying = false
            if not view:IsVisible() then return end
            if not (Goal.Settled and last) then
                if (stage == owing or Owed(last) > 0) and page.Refresh then page.Refresh() end
                return
            end
            local before = stage == Goal.BEFORE
            local again = Goal.AskGivenUp and Goal.AskGivenUp(last, before)
            if Owed(last) == 0 then
                if again then LookAgain() end
                return
            end
            Goal.AskAgain(last, before)
            if Goal.Settled(last, before) then
                if page.Refresh then page.Refresh() end
            else
                LookAgain()
            end
        end))
    end
    -- The spec, set and cheap or full whose set was last asked of the game ahead (Goal.AskOwn).
    local aheadFor
    page.Goal = function(spec)
        if not Goal.running then
            MenuStale(spec)
            tabs:Hide()
            view:Hide()
            return 0, false
        end
        tabs:Show()
        -- Opened from Home's card at 60: on At 60, before raids; from a piece on Endgame's goal card (its slot's
        -- place, a number), with that slot chosen.
        local wantPlace = waitPlace
        local wasShown, fromCard = view:IsShown(), false
        if Gear.openAt60 then
            wantPlace = type(Gear.openAt60) == "number" and Gear.openAt60 or nil
            Gear.openAt60, showing, stage, fromCard = nil, true, Goal.BEFORE, true
        end
        -- Opened from Home's Run next: on Near your level, whatever was shown last.
        if Gear.openNear then Gear.openNear, showing = nil, false end
        tabs:Pick(showing and "goal" or "near")
        view:SetShown(showing)
        MenuStale(spec)
        local kept = type(ns.char.prebis) == "table" and ns.char.prebis or {}
        if not showing then
            -- While Near your level shows, the set At 60 shows first (the spec on the top's, before
            -- raids) is asked of the game ahead, so At 60 is drawn with its pieces' names when it's
            -- picked. Once for each spec and set; nothing is worked out for it here.
            local want = table.concat({ spec or 0, tostring(kept.build or kept.base), tostring(kept.cheap or false) }, ":")
            if want ~= aheadFor and Goal.AskOwn then
                aheadFor = want
                Goal.AskOwn(spec, kept.build or kept.base, kept.cheap)
            end
            return tabs:GetWidth() + 18, false
        end
        if not hero then Build() end
        local started = debugprofilestop()
        -- A change waits only on the set, spec and cheap or full it was made on.
        if draft and (draft.spec ~= spec or draft.build ~= (kept.build or "") or draft.cheap ~= (kept.cheap or false)) then draft = nil end
        -- No set chosen (an older save, or one whose set was deleted), or WoWSims' build kept under another
        -- spec that doesn't go with this one: the spec's own build (Goal.Read).
        -- The raids' stage only while Raids is shown: Before raids asks the game for its own pieces alone.
        -- A goal kept for it is drawn as it is while the game still sends what it waits on, and worked out
        -- again once that has all come (Goal.Read's `asKept`).
        asked = { spec = spec, build = kept.build or kept.base, cheap = kept.cheap, draft = draft and draft.ids }
        local read, coming = Goal.Read(asked.spec, asked.build, asked.cheap, asked.draft, Ready, stage == Goal.RAIDS, true)
        ns.Timed("Gear goal, working out", started)
        if read and stage == Goal.RAIDS and not read.noWeights and not read[Goal.RAIDS] then read = nil end
        if not read then
            behind = true
            waitPlace = wantPlace
            -- At 60 picked from Near your level: Near your level stays on screen until the goal is in
            -- (Ready), rather than an empty view in its place.
            if not wasShown and not fromCard then
                view:Hide()
                return tabs:GetWidth() + 18, false
            end
            -- Already showing (another spec or stage picked, or something the goal is worked out from
            -- changed): what it shows stays until the new goal is in.
            if wasShown and (hero:IsShown() or none:IsShown()) then return tabs:GetWidth() + 18, true end
            hero:Hide()
            list:Hide()
            runs:Hide()
            none:Hide()
            waiting:Hide()
            return tabs:GetWidth() + 18, true
        end
        waitPlace = nil
        shownFor = spec
        behind = coming and true or false
        if read.set then
            read.set.draft, read.set.changed = draft and true or nil, draft and draft.labels or nil
            read.set.imported = imported and imported.key == read.set.key and imported or nil
        end
        last = read
        MenuStale(spec, true)
        for i, row in ipairs(wantPlace and read[Goal.BEFORE] and read[Goal.BEFORE].rows or {}) do
            if row.equip == wantPlace then chosen = i end
        end
        local has = not read.noWeights
        hero:SetShown(has)
        list:SetShown(has)
        runs:SetShown(has)
        none:SetShown(not has)
        local raids = has and stage == Goal.RAIDS
        waiting:SetShown(raids)
        list:SetAlpha(raids and 0.3 or 1)
        runs:SetAlpha(raids and 0.3 or 1)
        if has then
            hero:Paint(read, stage)
            local row = stage == Goal.BEFORE and chosen and read[stage].rows[chosen]
            -- A slot with picks stays chosen: a piece's, or an empty place of a set of yours.
            if not (row and (row.pick or row.goal or row.open)) then chosen, row = nil, nil end
            list:Paint(read[stage].rows, stage, chosen, read)
            -- Nothing owed before raids: the other specs' sets are asked of the game ahead, so another
            -- spec picked on the Gear plan's top shows its pieces' names at once (each set once).
            if stage == Goal.BEFORE and (read.waitingBefore or read.waiting or 0) == 0 and Goal.AskAhead then
                Goal.AskAhead(spec, kept.cheap)
            end
            local choice = row and { row = row, others = Goal.Others(read, row, PICKS), own = read.set and read.set.own, set = read.set ~= nil, draft = read.set and read.set.draft } or nil
            runs:Paint(read[stage], stage, choice)
            shownIds = {}
            for _, r in ipairs(read[stage].rows or {}) do
                for _, piece in ipairs({ r.goal or false, r.pick or false, r.base or false, r.worn or false }) do
                    if piece and piece.id then shownIds[piece.id] = true end
                end
            end
            for _, o in ipairs(choice and choice.others or {}) do shownIds[o.piece.id] = true end
            -- Still waiting on items for the stage shown, or some given up on: look again by itself, once at
            -- a time.
            local gaveUp = stage == Goal.BEFORE and read.gaveUpBefore or read.gaveUp
            if Owed(read) > 0 or (gaveUp and gaveUp[1]) then LookAgain() end
        end
        return tabs:GetWidth() + 18, true
    end
end
