-- Guild Crafts' Your orders tab: the asking card (what to ask the guild for, how many or what
-- an enchant goes on, who makes it and what it takes) and the list of your own orders. It draws
-- with the parts in CraftsParts.lua; the window that holds it is Crafts.lua.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat = ns.Style, ns.Compat

local C = ns.GuildCrafts
-- The parts shared by Guild Crafts' files (CraftsParts.lua), by the names they have there.
local P = C.Parts
local ROW, MORE_W, MAKERS_W, ASK_H, ENCHANTING, DOT = P.ROW, P.MORE_W, P.MAKERS_W, P.ASK_H, P.ENCHANTING, P.DOT
local OrdersOn, Plural, Ago, Roster, Who, Whisper = P.OrdersOn, P.Plural, P.Ago, P.Roster, P.Who, P.Whisper
local ItemTint, CostNote, TextWidth, Quiet, Chip = P.ItemTint, P.CostNote, P.TextWidth, P.Quiet, P.Chip
local Reset, Take, Close, Head, Hot, MakeOrder, Do = P.Reset, P.Take, P.Close, P.Head, P.Hot, P.MakeOrder, P.Do
local SentWhen, FillOrder, Done, Note = P.SentWhen, P.FillOrder, P.Done, P.Note

---------------------------------------------------------------------------
-- Your orders: the asking card.
---------------------------------------------------------------------------
-- Every recipe by its name, for the card's search. A recipe's spell is named
-- for what it makes, and the game always has a spell's name, where an item's
-- may need asking for. One that binds to whoever makes it is kept (`bound`),
-- to be shown greyed: it can't be asked for (Orders.Binds).
local SKIP = { [129] = true }   -- First Aid is everyone's
local function Names()
    if C.names then return C.names end
    local list = {}
    for line, source in pairs(ns.ProfessionData) do
        if type(line) == "number" and type(source) == "table" and type(source.recipes) == "table" and not SKIP[line] then
            for _, recipe in ipairs(ns.Professions.Recipes(line) or {}) do
                local name = Compat.SpellInfo(recipe.spell)
                if name then
                    list[#list + 1] = { spell = recipe.spell, name = name, lower = name:lower(), line = line, learn = recipe.learn,
                                        reagents = recipe.reagents, bound = ns.Orders.Binds(recipe.spell) }
                end
            end
        end
    end
    -- Two recipes can share a name (Forever's own Enchant Bracer - Agility, taking Vision Dust,
    -- beside the old one taking Nexus Crystals): those come lowest skill first, and each says what
    -- it takes (`twin`, see Takes), or the list showed one name twice with nothing to tell them apart.
    local seen = {}
    for _, entry in ipairs(list) do seen[entry.lower] = (seen[entry.lower] or 0) + 1 end
    for _, entry in ipairs(list) do entry.twin = seen[entry.lower] > 1 end
    table.sort(list, function(a, b)
        if a.lower ~= b.lower then return a.lower < b.lower end
        if (a.learn or 0) ~= (b.learn or 0) then return (a.learn or 0) < (b.learn or 0) end
        return a.spell < b.spell
    end)
    if #list > 0 then C.names = list end
    return list
end

-- Recipes whose name has the text in it: those starting with it first. Also how many there
-- were before the list was cut to `limit`.
function C.Find(text, limit)
    text = strtrim(text or ""):lower()
    local first, rest = {}, {}
    -- Under two letters nothing is looked for: none found, of none.
    if ns.Letters(text) < 2 then return first, 0 end
    for _, entry in ipairs(Names()) do
        local at = entry.lower:find(text, 1, true)
        if at == 1 then first[#first + 1] = entry elseif at then rest[#rest + 1] = entry end
    end
    for _, entry in ipairs(rest) do first[#first + 1] = entry end
    local total = #first
    for i = (limit or 8) + 1, #first do first[i] = nil end
    return first, total
end

-- What an enchant goes on, from its name: the slot, and a word for it.
-- Each: the words in the enchant's name, the slot it's worn in, a word for what you wear
-- there, the kinds of item it can go on (as the game names where an item is worn), and how
-- to ask for one.
local SLOTS = {
    { "2H Weapon", 16, "weapon", { INVTYPE_2HWEAPON = true }, "a two-handed weapon" },
    { "Weapon", 16, "weapon", { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_2HWEAPON = true },
      "a weapon" },
    { "Shield", 17, "shield", { INVTYPE_SHIELD = true }, "a shield" },
    { "Bracer", 9, "bracers", { INVTYPE_WRIST = true }, "bracers" },
    { "Chest", 5, "chest", { INVTYPE_CHEST = true, INVTYPE_ROBE = true }, "a chest piece" },
    { "Cloak", 15, "cloak", { INVTYPE_CLOAK = true }, "a cloak" },
    { "Boots", 8, "boots", { INVTYPE_FEET = true }, "boots" },
    { "Gloves", 10, "gloves", { INVTYPE_HAND = true }, "gloves" },
}
-- The slot by the enchant's spell, shipped from its English name, then by the name the game
-- gives, which says "Enchant Bracer" only on an English client.
local function SlotFor(spell)
    local shipped = ns.ProfessionData.enchantSlot
    local word = type(shipped) == "table" and spell and shipped[spell]
    local name = Compat.SpellInfo(spell) or ""
    for _, slot in ipairs(SLOTS) do
        if slot[1] == word or (not word and name:find("Enchant " .. slot[1], 1, true)) then
            return slot[2], slot[3], slot[4], slot[5]
        end
    end
end

-- Whether an enchant can go on an item: the item is worn where the enchant's name says.
-- An enchant whose name names no slot takes anything that can be worn. Without the game's
-- word for where an item is worn, anything is taken. Also gives what to ask for instead.
local function Fits(spell, item)
    local _, _, fits, say = SlotFor(spell)
    local info = C_Item and C_Item.GetItemInfoInstant
    if not info then return true, say end
    local _, _, _, worn = info(item)
    if fits then return worn ~= nil and fits[worn] == true, say end
    return worn ~= nil and worn ~= "" and worn ~= "INVTYPE_NON_EQUIP_IGNORE", "something you can wear"
end

local function IsEnchant(spell)
    local recipe, line = ns.Orders.Recipe(spell)
    return recipe ~= nil and recipe.item == nil and line == ENCHANTING
end

-- Picks what to ask for. An enchant starts on what you wear in its slot. A craft that binds to
-- whoever makes it isn't picked (the Crafters tab's Order can bring one here): the card says why.
function C.Pick(spell)
    local a = C.ask
    local why
    if spell and ns.Orders.Binds(spell) then why, spell = ns.Orders.BindsWhy(spell), nil end
    a.spell, a.on, a.worn = spell, nil, nil
    if spell and IsEnchant(spell) then
        local slot, word = SlotFor(spell)
        local worn = slot and GetInventoryItemID and GetInventoryItemID("player", slot)
        -- Only what the enchant can go on: a one-handed weapon isn't offered for a two-hander's enchant.
        if worn and not Fits(spell, worn) then worn = nil end
        a.on, a.worn = worn or nil, worn and word or nil
    end
    if C.card then
        C.card.what:SetText(spell and (Compat.SpellInfo(spell) or "") or "")
        C.card.what:ClearFocus()
        C.card.drop:Hide()
        C.card.message:SetText(why or "")
    end
end

-- The line for what you're asking for: an item's picture and its name in its colour; an
-- enchant's picture, its name, and what it does in the game's own words. A description the
-- game hasn't loaded yet is asked for, and looked at again a second later, once a spell.
local askedAgain = {}
local function PaintItem(card, a, enchant)
    local line = card.item
    line:Show()
    line.icon:SetShown(a.spell ~= nil)
    -- With nothing picked the line says what it's for, rather than leaving a gap in the card.
    if not a.spell then
        line.name:SetText("")
        line.text:SetText("Pick what you need: its picture, who makes it and what it takes show here.")
        line.hot:SetWidth(1)
        line.text:ClearAllPoints()
        line.text:SetPoint("LEFT", 0, 0)
        line.text:SetPoint("RIGHT", 0, 0)
        return
    end
    line.text:ClearAllPoints()
    line.text:SetPoint("LEFT", line.name, "RIGHT", 14, 0)
    line.text:SetPoint("RIGHT", 0, 0)
    local recipe = ns.Orders.Recipe(a.spell)
    if recipe and recipe.item and not enchant then
        line.icon:SetTexture(Compat.ItemIcon(recipe.item))
        if not Compat.ItemName(recipe.item) then C.Listen() end
        line.name:SetText(ItemTint(recipe.item) .. (Compat.ItemName(recipe.item) or "...") .. "|r")
        line.text:SetText("")
    else
        local name, icon = Compat.SpellInfo(a.spell)
        line.icon:SetTexture(icon)
        line.name:SetText(Style.Tint("gold") .. (name or "...") .. "|r")
        local describe = (C_Spell and C_Spell.GetSpellDescription) or GetSpellDescription
        local says = describe and Compat.Plain(describe(a.spell)) or ""
        if (says or "") == "" and not askedAgain[a.spell] then
            askedAgain[a.spell] = true
            if C_Spell and C_Spell.RequestLoadSpellData then C_Spell.RequestLoadSpellData(a.spell) end
            Compat.After(1, function() if card:IsVisible() then C.Repaint() end end)
        end
        line.text:SetText(says or "")
    end
    line.hot:SetWidth(34 + (line.name:GetStringWidth() or 0))
    line:Show()
end

local function PaintAsk()
    local card, a = C.card, C.ask
    local enchant = a.spell ~= nil and IsEnchant(a.spell)
    PaintItem(card, a, enchant)
    card.countLabel:SetText(enchant and "ON" or "HOW MANY")
    card.count.well:SetShown(not enchant)
    card.on:SetShown(enchant)
    if enchant then
        if a.on then
            card.on.text:SetText(ItemTint(a.on) .. (Compat.ItemName(a.on) or "an item") .. "|r")
            card.on.hint:SetText(a.worn and ("your " .. a.worn) or "")
        else
            card.on.text:SetText(Style.Tint("muted") .. "Drop an item here|r")
            card.on.hint:SetText("")
        end
    end
    card.have:SetSelected(a.have)
    card.need:SetSelected(not a.have)
    card.hint:SetShown(card.what:GetText() == "" and not card.what:HasFocus())
    card.noteHint:SetShown(card.note:GetText() == "" and not card.note:HasFocus())
    card.post:SetEnabled(a.spell ~= nil)
    card.post:SetKind(a.spell and "primary" or "plain")
    -- The card's foot: who makes it, and what it takes.
    local makers, materials = "", {}
    if a.spell then
        local recipe = ns.Orders.Recipe(a.spell)
        local people = ns.Crafters and ns.Crafters.ForItem and ns.Crafters.ForItem(recipe.item or -a.spell) or {}
        local roster, on, names = Roster(), 0, {}
        for _, p in ipairs(people) do
            if #names < 3 then names[#names + 1] = Who(p.name, roster) end
            if p.online then on = on + 1 end
        end
        if #names > 0 then
            makers = table.concat(names, ", ") .. (#people > 3 and (" and %d more"):format(#people - 3) or "")
                .. Plural(#people, " makes this", " make this") .. DOT .. (on > 0 and (on == #people and "online" or (on .. " online")) or "none online now")
        else
            makers = "Nobody sharing recipes makes this yet"
        end
        materials = ns.Orders.Materials({ spell = a.spell, n = enchant and 1 or math.max(1, tonumber(card.count:GetText()) or 1) })
    end
    -- With nothing picked the foot isn't drawn: the line above already says what fills it, and
    -- an empty strip read as a dark bar with nothing in it.
    card.strip:SetShown(a.spell ~= nil)
    card.makers:SetText(makers)
    card.list:SetShown(a.spell ~= nil and ns.Shopping ~= nil and ns.Shopping.running == true)
    -- From the right: the shopping list's words, then the materials after "Takes". Who makes
    -- it keeps MAKERS_W at the left; the materials have the rest, as many as fit, and the
    -- others are counted ("+2 more").
    local unnamed = false
    for i, m in ipairs(materials) do
        local chip = card.chips[i]
        if not chip then
            chip = Chip(card.strip)
            card.chips[i] = chip
        end
        local name = Compat.ItemName(m.item)
        if not name then unnamed = true end
        chip:Set(m.count .. " " .. (name or "..."), m.item)
    end
    -- A name the game hasn't loaded yet reads "..." (and its chip is cut to that): look again a
    -- second later, five times at most for one pick. It stayed "..." until something else
    -- repainted the card, so a second thing looked up showed its materials cut off.
    if a.spell ~= C.askTriesFor then C.askTriesFor, C.askTries = a.spell, 0 end
    if unnamed then C.Listen() end
    if unnamed and (C.askTries or 0) < 5 then
        C.askTries = (C.askTries or 0) + 1
        Compat.After(1, function() if C.ask.spell == a.spell and card:IsVisible() then PaintAsk() end end)
    end
    local strip = C.width - 2
    local room = strip - 16 - MAKERS_W - 16 - (TextWidth(card.takes, 30) + 8) - (card.list:GetWidth() + 14) - 16
    local shown, used = 0, 0
    for i = 1, #materials do
        local w = card.chips[i]:GetWidth() + 5
        -- Any but the last also needs room for the count of the rest after it.
        if used + w + (i < #materials and MORE_W or 0) > room then break end
        shown, used = i, used + w
    end
    card.more:SetText(shown < #materials and ("+%d more"):format(#materials - shown) or "")
    local before = card.list
    if shown < #materials and #materials > 0 then
        card.more:ClearAllPoints()
        card.more:SetPoint("RIGHT", card.list, "LEFT", -14, 0)
        before = card.more
    end
    for i = #materials, 1, -1 do
        local chip = card.chips[i]
        chip:SetShown(i <= shown)
        if i <= shown then
            chip:ClearAllPoints()
            chip:SetPoint("RIGHT", before, "LEFT", (before == card.list and -14) or (before == card.more and -8) or -5, 0)
            before = chip
        end
    end
    for i = #materials + 1, #card.chips do card.chips[i]:Hide() end
    card.takes:SetShown(#materials > 0)
    card.takes:ClearAllPoints()
    card.takes:SetPoint("RIGHT", before, "LEFT", -8, 0)
    -- Who makes it has the strip up to "Takes", and is cut short there, not drawn over it.
    local taken = #materials > 0 and (used + (shown < #materials and MORE_W or 0) + TextWidth(card.takes, 30) + 8) or 0
    card.makers:SetWidth(math.max(MAKERS_W, strip - 16 - 16 - taken - (card.list:GetWidth() + 14) - 16))
end

-- What a recipe that shares its name takes, its first two materials ("takes 1 Vision Dust"), to
-- tell it from the other: both Enchant Bracer - Agility recipes are learned at 190, so the skill
-- alone didn't. Nothing while a material's name isn't loaded yet.
local function Takes(entry)
    local parts = {}
    for i = 1, math.min(2, #(entry.reagents or {})) do
        local r = entry.reagents[i]
        local name = Compat.ItemName(r.item)
        if not name then return nil end
        parts[#parts + 1] = r.count .. " " .. name
    end
    return #parts > 0 and ("takes " .. table.concat(parts, ", ")) or nil
end

-- The names under the search box as you type.
local function PaintDrop()
    local card = C.card
    local found, total = {}, 0
    if card.what:HasFocus() then found, total = C.Find(card.what:GetText(), 8) end
    -- More than fit: the last line says how many, and how to get to them.
    local more = total - #found
    card.drop:SetShown(#found > 0)
    card.drop:SetHeight(#found * 26 + 2 + (more > 0 and 24 or 0))
    card.drop.more:SetText(more > 0 and ("and %d more: type more of its name"):format(more) or "")
    for i, row in ipairs(card.drop.rows) do
        local entry = found[i]
        row:SetShown(entry ~= nil)
        if entry then
            row.spell, row.bound = entry.spell, entry.bound
            -- One that binds to whoever makes it is greyed, why in place of its profession, and
            -- takes no pointer: it can't be picked.
            row:EnableMouse(not entry.bound)
            if entry.bound then
                row.text:SetText(Style.Tint("muted") .. entry.name .. "   Binds to whoever makes it|r")
            else
                row.text:SetText(entry.name .. "   " .. Style.Tint("muted") .. (ns.Professions.Name(entry.line) or "")
                    .. (entry.twin and (" · " .. (Takes(entry) or ("skill " .. (entry.learn or "?")))) or "") .. "|r")
            end
        end
    end
end

local function Post()
    local card, a = C.card, C.ask
    if not a.spell then return end
    local ok, why = ns.Orders.Post(a.spell, IsEnchant(a.spell) and 1 or tonumber(card.count:GetText()), a.have, a.on, card.note:GetText())
    if not ok then
        card.message:SetText(why or "")
        return
    end
    card.note:SetText("")
    card.count:SetText("1")
    C.Pick(nil)
    C.Paint()
end

local function Label(parent, text, x, y)
    local t = Style.Text(parent, 10, "muted", nil, true)
    t:SetPoint("TOPLEFT", x, y)
    t:SetText(text)
    return t
end

local function BuildCard(view, width)
    local card = CreateFrame("Frame", nil, view.body)
    card:SetSize(width, ASK_H)
    card:SetPoint("TOPLEFT")
    Style.Box(card, 6, "well", "cardLine")
    C.card = card
    card.strip = CreateFrame("Frame", nil, card)
    card.strip:SetPoint("BOTTOMLEFT", 1, 1)
    card.strip:SetPoint("BOTTOMRIGHT", -1, 1)
    card.strip:SetHeight(38)
    -- Round at the bottom, with the card; square at the top, where it meets
    -- the card's own fill.
    Style.Cap(card.strip, 5, "titleBar", "BOTTOM")
    Style.Rule(card.strip, "TOP", "cardLine")

    Label(card, "ASK THE GUILD FOR", 16, -12)
    card.what = Style.Field(card, 340)
    card.what.well:SetHeight(30)
    card.what.well:SetPoint("TOPLEFT", 16, -28)
    card.what:SetFont(Style.font, 13, "")
    card.what:SetMaxLetters(60)
    card.hint = Style.Text(card.what.well, 12, "muted")
    card.hint:SetPoint("LEFT", 10, 0)
    card.hint:SetText("Type its name: a bag, a potion, an enchant")

    card.countLabel = Label(card, "HOW MANY", 370, -12)
    card.count = Style.Field(card, 70, true)
    card.count.well:SetHeight(30)
    card.count.well:SetPoint("TOPLEFT", 370, -28)
    card.count:SetText("1")
    -- An enchant has no count: it has something it goes on.
    card.on = CreateFrame("Button", nil, card)
    card.on:SetSize(230, 30)
    card.on:SetPoint("TOPLEFT", 370, -28)
    Style.Box(card.on, 5, "well", "lineStrong")
    card.on.text = Style.Text(card.on, 13, "text", nil, true)
    card.on.text:SetPoint("LEFT", 10, 0)
    card.on.hint = Style.Text(card.on, 11, "muted")
    card.on.hint:SetPoint("RIGHT", -10, 0)
    local function Dropped()
        local kind, item = GetCursorInfo()
        if kind ~= "item" or not item then return end
        ClearCursor()
        local fits, say = Fits(C.ask.spell, item)
        if not fits then
            C.card.message:SetText(("%s can't take this enchant. Drop %s on the box."):format(Compat.ItemName(item) or "That", say or "an item it goes on"))
            return
        end
        C.card.message:SetText("")
        C.ask.on, C.ask.worn = item, nil
        PaintAsk()
    end
    card.on:SetScript("OnReceiveDrag", Guard(Dropped))
    card.on:SetScript("OnClick", Guard(Dropped))
    card.on:SetScript("OnEnter", Guard(function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("What the enchant goes on")
        GameTooltip:AddLine("It starts as what you're wearing there. Drop another item the enchant can go on to change it.", 1, 1, 1, true)
        GameTooltip:Show()
    end))
    card.on:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))

    Label(card, "MATERIALS", 614, -12)
    local half = math.floor((width - 16 - 614) / 2)
    card.have = Style.Button(card, "I have them", "tab", half)
    card.have:SetHeight(30)
    card.have:SetPoint("TOPLEFT", 614, -28)
    card.need = Style.Button(card, "I need them too", "tab", half)
    card.need:SetHeight(30)
    card.need:SetPoint("LEFT", card.have, "RIGHT", 0, 0)
    card.have:SetScript("OnClick", Guard(function() C.ask.have = true; PaintAsk() end))
    card.need:SetScript("OnClick", Guard(function() C.ask.have = false; PaintAsk() end))

    card.post = Style.Button(card, "Post to the guild", "primary", 170)
    card.post:SetHeight(30)
    card.post:SetPoint("TOPRIGHT", -16, -72)
    card.post:SetScript("OnClick", Guard(Post))
    card.note = Style.Field(card, width - 32 - 170 - 14)
    card.note.well:SetHeight(30)
    card.note.well:SetPoint("TOPLEFT", 16, -72)
    card.note:SetFont(Style.font, 13, "")
    card.note:SetMaxLetters(ns.Orders and ns.Orders.NOTE or 60)
    card.noteHint = Style.Text(card.note.well, 12, "muted")
    card.noteHint:SetPoint("LEFT", 10, 0)
    card.noteHint:SetText("A note, if you like: where to meet, how soon")
    card.note:SetScript("OnEnterPressed", Guard(function(self) self:ClearFocus() end))
    card.note:SetScript("OnTextChanged", Guard(function() PaintAsk() end))
    card.note:SetScript("OnEditFocusGained", Guard(function() PaintAsk() end))
    card.note:SetScript("OnEditFocusLost", Guard(function() PaintAsk() end))
    card.count:SetScript("OnTextChanged", Guard(function() PaintAsk() end))

    -- What you're asking for: its picture, its name in its colour, and for an enchant what it
    -- does in the game's own words, so the wrong one isn't asked for. Pointing at it shows the
    -- game's tooltip.
    card.item = CreateFrame("Button", nil, card)
    card.item:SetPoint("TOPLEFT", 16, -112)
    card.item:SetPoint("TOPRIGHT", -16, -112)
    card.item:SetHeight(26)
    card.item.icon = card.item:CreateTexture(nil, "ARTWORK")
    card.item.icon:SetSize(24, 24)
    card.item.icon:SetPoint("LEFT", 0, 0)
    card.item.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.item.name = Style.Text(card.item, 14, "text", nil, true)
    card.item.name:SetPoint("LEFT", card.item.icon, "RIGHT", 10, 0)
    card.item.name:SetWordWrap(false)
    card.item.text = Style.Text(card.item, 12, "muted")
    card.item.text:SetPoint("LEFT", card.item.name, "RIGHT", 14, 0)
    card.item.text:SetPoint("RIGHT", 0, 0)
    card.item.text:SetJustifyH("LEFT")
    card.item.text:SetWordWrap(false)
    Hot(card.item, function(self)
        local a = C.ask
        if not a.spell then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        local recipe = ns.Orders.Recipe(a.spell)
        if recipe and recipe.item and not IsEnchant(a.spell) then
            GameTooltip:SetItemByID(recipe.item)
        else
            GameTooltip:SetSpellByID(a.spell)
        end
        GameTooltip:Show()
    end):SetPoint("LEFT")
    card.item.hot:SetHeight(26)
    card.item:Hide()

    card.makers = Style.Text(card.strip, 12, "muted")
    card.makers:SetPoint("LEFT", 16, 0)
    card.makers:SetJustifyV("MIDDLE")
    card.makers:SetWordWrap(false)
    card.list = Quiet(card.strip, "+ Shopping list")
    card.list:SetPoint("RIGHT", -16, 0)
    card.list:SetScript("OnClick", Guard(function()
        local a = C.ask
        if a.spell and ns.Shopping and ns.Shopping.running then
            ns.Shopping.AddCraft(a.spell, IsEnchant(a.spell) and 1 or math.max(1, tonumber(card.count:GetText()) or 1))
        end
    end))
    card.takes = Style.Text(card.strip, 11, "muted")
    card.takes:SetText("Takes")
    card.more = Style.Text(card.strip, 11, "muted")
    card.chips = {}
    card.message = Style.Text(card, 12, "red")
    card.message:SetPoint("BOTTOMLEFT", card, "TOPLEFT", 0, 7)

    -- The names under the search box.
    card.drop = CreateFrame("Frame", nil, card)
    card.drop:SetWidth(340)
    card.drop:SetPoint("TOPLEFT", card.what.well, "BOTTOMLEFT", 0, -2)
    card.drop:SetFrameLevel((card:GetFrameLevel() or 1) + 20)
    Style.Box(card.drop, 5, "titleBar", "lineStrong")
    card.drop.rows = {}
    for i = 1, 8 do
        local row = CreateFrame("Button", nil, card.drop)
        row:SetSize(338, 26)
        row:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 26)
        row.text = Style.Text(row, 12, "text")
        row.text:SetPoint("LEFT", 9, 0)
        row.text:SetWidth(320)
        row.text:SetWordWrap(false)
        row:SetScript("OnClick", Guard(function(self)
            if self.bound then return end
            C.Pick(self.spell)
            PaintAsk()
        end))
        Style.Hover(row)
        card.drop.rows[i] = row
    end
    card.drop.more = Style.Text(card.drop, 11, "muted")
    card.drop.more:SetPoint("BOTTOMLEFT", 10, 7)
    card.drop:Hide()
    card.what:SetScript("OnTextChanged", Guard(function(self, userInput)
        -- Typing over a picked name lets go of the pick.
        if userInput then
            C.ask.spell, C.ask.on, C.ask.worn = nil, nil, nil
            C.card.message:SetText("")
        end
        PaintDrop()
        PaintAsk()
    end))
    card.what:SetScript("OnEditFocusGained", Guard(function() PaintDrop(); PaintAsk() end))
    card.what:SetScript("OnEditFocusLost", Guard(function()
        PaintAsk()
        -- A moment later, so a click on one of the names lands first.
        Compat.After(0.3, function()
            if not card.what:HasFocus() then card.drop:Hide() end
        end)
    end))
    card.what:SetScript("OnEnterPressed", Guard(function(self)
        -- The first name found that can be asked for.
        local first
        for _, entry in ipairs((C.Find(self:GetText(), #Names()))) do
            if not entry.bound then first = entry; break end
        end
        if first and not C.ask.spell then C.Pick(first.spell) end
        self:ClearFocus()
        PaintAsk()
    end))
end

-- An order already out for a craft that binds to whoever makes it (posted before that was
-- refused, or by an older jsal.ui) stays, and its line says so.
local function Binds(order)
    return ns.Orders.Binds(order.spell) and (DOT .. "binds to whoever makes it") or ""
end

local function PaintYours()
    local view = C.views.yours
    local on = OrdersOn()
    view.off:SetShown(not on)
    view.body:SetShown(on)
    if not on then
        C.title:SetText("Guild orders are off")
        C.sub:SetText("")   -- the page under it says what they are and where to turn them on
        C.right:SetText("")
        C.foot:SetText("")
        return
    end
    local O = ns.Orders
    local mine, roster, list = O.Mine(), Roster(), view.list
    local open = #mine.waiting + #mine.making + #mine.sent
    C.title:SetText(open > 0 and ("%d %s of yours %s open"):format(open, Plural(open, "order", "orders"), Plural(open, "is", "are")) or "Ask the guild for something")
    C.sub:SetText("A craft or an enchant a guildmate can make for you.")
    C.right:SetText("")
    PaintAsk()
    Reset(list)
    local waiting = false
    -- Each heading is a step's name, with a grey line for whose move it is.
    if #mine.waiting > 0 then
        Head(list, "waiting", "ASKED", #mine.waiting, "waiting for a crafter")
        for _, o in ipairs(mine.waiting) do
            local recipe = O.Recipe(o.spell)
            local people = ns.Crafters and ns.Crafters.ForItem and ns.Crafters.ForItem(recipe.item or -o.spell) or {}
            local maker = people[1] and people[1].online and people[1].name or nil
            -- Who could make it: someone online to whisper, else who makes it and when they
            -- were last seen, else that nobody sharing their recipes does.
            local who
            if maker then
                who = Who(maker, roster) .. " makes this and is online"
            elseif people[1] then
                who = Who(people[1].name, roster) .. " makes this, " .. ns.Crafters.Ago(people[1].seen)
            else
                who = "nobody sharing recipes makes this yet"
            end
            -- The cost before who makes it: if the line runs out of room, the number isn't what's cut.
            local second = "Ordered " .. Ago(o.t) .. CostNote(o) .. Binds(o) .. DOT .. who .. (o.note and ("   “" .. o.note .. "”") or "")
            local id = o.id
            waiting = FillOrder(Take(list, "order", MakeOrder, ROW), o, "waiting", second, true, {
                plain = maker and { "Whisper " .. (maker:match("^%S+") or maker), function() Whisper(maker, Roster()) end } or nil,
                lesser = { "Cancel", function() Do(O.Cancel, id) end },
            }) or waiting
        end
    end
    if #mine.making > 0 then
        Head(list, "making", "BEING MADE", #mine.making, "a guildmate is making it")
        for _, o in ipairs(mine.making) do
            local second = Who(o.c, roster) .. " is making it" .. Binds(o) .. DOT .. "accepted " .. Ago(o.e) .. (o.note and ("   “" .. o.note .. "”") or "")
            local id, crafter = o.id, o.c
            waiting = FillOrder(Take(list, "order", MakeOrder, ROW), o, "making", second, true, {
                main = { "Mark received", function() Do(O.GotIt, id) end },
                plain = { "Whisper", function() Whisper(crafter, Roster()) end },
                lesser = { "Cancel", function() Do(O.Cancel, id) end },
            }) or waiting
        end
    end
    -- One sent over a week ago and never marked received stays under SENT, as a grey line that
    -- says so, with Mark received still on it.
    if #mine.sent + #mine.unconfirmed > 0 then
        Head(list, "got", "SENT", #mine.sent + #mine.unconfirmed, "mark it received once you have it")
        for _, o in ipairs(mine.sent) do
            local second = "made by " .. Who(o.c, roster) .. DOT .. SentWhen(o) .. (o.s == "m" and ": check your mailbox" or "")
            local id, crafter = o.id, o.c
            waiting = FillOrder(Take(list, "order", MakeOrder, ROW), o, "got", second, true, {
                main = { "Mark received", function() Do(O.GotIt, id) end },
                plain = { "Whisper", function() Whisper(crafter, Roster()) end },
            }) or waiting
        end
        for _, o in ipairs(mine.unconfirmed) do
            local id = o.id
            Done(list, o, "sent by", (o.c or "a guildmate") .. DOT .. "over a week, never marked received", "unconfirmed",
                { "Mark received", function() Do(O.GotIt, id) end })
        end
    end
    if #mine.done > 0 then
        Head(list, "done", "RECEIVED", #mine.done, "shown for 3 days")
        for _, o in ipairs(mine.done) do Done(list, o, "made by", o.c) end
    end
    if open + #mine.unconfirmed + #mine.done == 0 then
        Note(list, "You haven't ordered anything yet. Type what you need above, say whether you have the materials, and post it: guildmates who can make it are told.")
    end
    Close(list)
    C.foot:SetText("Mark an order received once you have it. An order nobody accepts closes by itself after 7 days.")
    C.Later(waiting)
end

-- What the window (Crafts.lua) reads from here.
P.PaintAsk, P.BuildCard, P.PaintYours = PaintAsk, BuildCard, PaintYours
