-- The road to a profession's next rank, as it's drawn: the step in hand as a
-- card with what it takes and a strip along its foot, a stop with a round
-- sign for each later step, and a gold stop where the next rank is learned.
-- The panel beside the profession window draws its road down itself with
-- these; the Professions page draws its across the page. Also here: the row
-- for a rank you can train now, and the label under the skill bar's mark.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Professions = ns.Style, ns.Compat, ns.Professions

local Road = {}
ns.Road = Road
Road.RANK_H = 38
local RANK_H = Road.RANK_H

-- A recipe's name: the item it makes, or the spell for an enchant.
function Road.RecipeName(recipe)
    return recipe.label or (recipe.item and Compat.ItemName(recipe.item)) or (recipe.spell and (Compat.SpellInfo(recipe.spell))) or "..."
end

function Road.RecipeIcon(recipe)
    return (recipe.item and Compat.ItemIcon(recipe.item)) or (recipe.spell and select(2, Compat.SpellInfo(recipe.spell)))
end

-- What a craft of a step costs and sells for, and what a point of skill
-- comes to over the step after the sale's cut (below nothing when it
-- earns). The first result is false for a vein, or while Crafting profit is
-- off; with a material unpriced there's no cost, and `missing` is which.
local function Costs(recipe, crafts, points)
    if recipe.vein or not (Professions.Priced and Professions.Priced()) then return false end
    local cost, sells, missing = ns.CraftProfit.CraftPrice(recipe)
    if not cost then return true, nil, nil, nil, missing end
    -- A point costs what its crafts' materials do: what they'd sell for isn't taken off.
    return true, cost, sells, math.floor(cost * crafts / math.max(1, points) + 0.5)
end

-- What a road's part adds to the game's tooltip for what it makes. Its
-- facts, a line each: what it is on the left, the number on the right
-- ({ left, right, tone =, rtone = }; one with no right is words on a line of
-- their own). Then what its crafts need, as have / need, with what's in your
-- bags and bank counted. Last, what a click on it does. A part with a
-- `note` (a material) says that in gold.
function Road.Needs(self)
    if self.facts and #self.facts > 0 then
        GameTooltip:AddLine(" ")
        for _, fact in ipairs(self.facts) do
            local lr, lg, lb = Style.Color(fact.tone or "text")
            if fact[2] then
                local rr, rg, rb = Style.Color(fact.rtone or "text")
                GameTooltip:AddDoubleLine(fact[1], fact[2], lr, lg, lb, rr, rg, rb)
            else
                GameTooltip:AddLine(fact[1], lr, lg, lb, true)
            end
        end
    end
    if self.note then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(self.note, 0.89, 0.69, 0.29, true)
    end
    if self.needs and #self.needs > 0 then
        local gr, gg, gb = Style.Color("gold")
        local mr, mg, mb = Style.Color("muted")
        local tr, tg, tb = Style.Color("text")
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine(("For %d"):format(self.crafts or 1), "have / need", gr, gg, gb, mr, mg, mb)
        for _, reagent in ipairs(self.needs) do
            local need = reagent.count * (self.crafts or 1)
            local have = Compat.ItemCount(reagent.item, true)
            GameTooltip:AddDoubleLine(Compat.ItemName(reagent.item) or "...",
                ("|cff%s%d|r / %d"):format(have >= need and Style.hex.green or Style.hex.red, have, need), tr, tg, tb, mr, mg, mb)
        end
    end
    if self.hint then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(self.hint, Style.Color("muted"))
    end
end

-- The label under the bar's mark for the next rank: centred on the mark,
-- unless that would run it off the bar or into the number at either end;
-- then it stops short of that number. With the mark at the cap itself the
-- label starts with the cap's number, so it takes that number's place.
-- `x` is how far along the bar the mark is, `width` the bar's length.
function Road.PlaceMark(mark, track, x, width, from, cap, atCap)
    local half = Style.Wide(mark, 120) / 2
    local left = Style.Wide(from, 20) + 10
    local right = width - (atCap and 0 or (Style.Wide(cap, 20) + 10))
    cap:SetShown(not atCap)
    mark:ClearAllPoints()
    if x + half > right then
        mark:SetPoint("TOPRIGHT", track, "BOTTOMLEFT", right, -5)
    elseif x - half < left then
        mark:SetPoint("TOPLEFT", track, "BOTTOMLEFT", left, -5)
    else
        mark:SetPoint("TOP", track, "BOTTOMLEFT", x, -5)
    end
end

---------------------------------------------------------------------------
-- Learning the next rank, as a row of its own where the road reaches its
-- skill. A click pins the nearest trainer who teaches it, and its tooltip says so, not the
-- row's own words, which would run off the end of a long one. (`inline` is no longer read.)
---------------------------------------------------------------------------
function Road.RankRow(parent, width, inline)
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(width, RANK_H - 4)
    r.inline = inline and true or false
    Style.Fill(r, "well")
    r.edge = r:CreateTexture(nil, "ARTWORK")
    r.edge:SetColorTexture(Style.Color("gold"))
    r.edge:SetPoint("TOPLEFT")
    r.edge:SetPoint("BOTTOMLEFT")
    r.edge:SetWidth(3)
    r.title = Style.Text(r, 12, "gold", nil, true)
    r.title:SetPoint("TOPLEFT", 14, -4)
    r.sub = Style.Text(r, 11, "muted")
    r.sub:SetPoint("TOPLEFT", 14, -19)
    r.sub:SetWidth(width - 28)
    r.sub:SetJustifyH("LEFT")
    r.sub:SetWordWrap(false)
    r:SetScript("OnClick", Guard(function(self)
        if self.trainer and ns.Trainers then ns.Trainers.Pin(self.trainer) end
    end))
    r:SetScript("OnEnter", Guard(function(self)
        if not self.trainer then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Click to show them on your map.", 0.6, 0.59, 0.53)
        GameTooltip:Show()
    end))
    r:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    return r
end

-- Says what the next rank takes and who teaches it. Some ranks aren't a
-- trainer's to teach: a book, or a quest.
function Road.PaintRank(r, line, rank, rankIndex, rankAt, skill)
    local what, about, who
    if Professions.RankFrom then what, about, who = Professions.RankFrom(line, rank.next) end
    local trainer = who or (not what and ns.Trainers and ns.Trainers.Nearest("skill" .. line, rankIndex + 1, rankAt)) or nil
    local place = trainer and ns.Trainers.Zone(trainer)
    r.trainer = trainer
    local doing = what or (rank.next and ("train " .. rank.next)) or ""
    r.title:SetText(skill >= rankAt and (doing:sub(1, 1):upper() .. doing:sub(2) .. " now") or ("At %d, %s"):format(rankAt, doing))
    local parts = {}
    if about and not who then parts[#parts + 1] = about end
    if trainer then
        parts[#parts + 1] = (who and (about .. " ") or "") .. trainer.name .. (place and (", " .. place) or "")
    end
    if not what and (UnitLevel("player") or 0) < rank.level then parts[#parts + 1] = ("needs level %d"):format(rank.level) end
    if #parts == 0 then parts[1] = "jsal.ui doesn't know a trainer for it" end
    r.sub:SetText(table.concat(parts, " · "))
end

---------------------------------------------------------------------------
-- The road drawn as a road: down the panel beside the profession window,
-- across the Professions page. The
-- step in hand is a card: what to make, how many, a line for each thing it
-- takes, and a strip along its foot. A later step is a stop: a round sign at
-- the skill it reaches, then what to make and how many. Where the next rank
-- is learned is a gold stop among them. Each says only what's needed to act
-- on it; the rest (what it costs, how surely it gives a point, where a
-- pattern is sold) is in its tooltip.
---------------------------------------------------------------------------
Road.STOP_H, Road.SIGN = 50, 38
-- The + at the end of a stop down a road.
local ADD_W = 24
-- A stop on a road that runs across the page has what it teaches under its
-- sign: this tall in all.
Road.ACROSS_H = 150
-- And this much more for the quiet line under one whose pattern is got past a trainer and a coin vendor.
Road.WHERE_H = 16
local NOW_TOP, NOW_MAT, NOW_STRIP = 64, 30, 34

-- The nearest trainer who'll teach a step's recipe when you come to it, and
-- takes a student at the skill the step starts from: one players were seen to
-- be taught it by, or one never opened whose title reaches it. How far a title
-- reaches is the least any trainer of that title was seen to teach, in every
-- profession: a Journeyman trainer to recipes learned at 50, an Expert one to
-- 150, an Artisan one to 190, a Master all of them; so a title alone never
-- names one too low. Nil for a step that isn't learned, or when no trainer
-- known teaches it: nobody is named rather than the wrong one.
local REACH = { 50, 150, 190, 300 }
function Road.TrainerFor(line, step)
    if not (step and step.learn and ns.Trainers) then return nil end
    local need = #REACH
    for i, reach in ipairs(REACH) do
        if step.recipe.learn <= reach then need = i break end
    end
    return ns.Trainers.Nearest("skill" .. line, need, step.from, step.recipe.spell)
end

-- Who sells a tool the road buys (a Blacksmith Hammer): the nearest vendor of your side the data knows, shaped
-- like a trainer for the map pin, or nil.
local function ToolVendor(step)
    if not (step.bought and step.recipe.item and ns.Shopping and ns.Shopping.Vendor) then return nil end
    return (ns.Shopping.Vendor({ step.recipe.item }))
end

-- What a step asks of you before you can make it, and that in a word for a
-- pill: buy its pattern, or learn it from the trainer who teaches it, by
-- name where one is known; for a tool the road buys, buy one, from the nearest
-- vendor known to sell it. The place is last, so it's what a narrow line cuts.
local function Todo(step, trainer)
    local recipe = step.recipe
    if step.bought then
        local shop = ToolVendor(step)
        local place = shop and ns.Trainers and ns.Trainers.Zone(shop)
        if shop then
            return ("Buy one for %s from %s%s"):format(Compat.Money(step.bought), shop.name, place and (", " .. place) or ""), "buy"
        end
        return ("Buy one from a vendor, for %s"):format(Compat.Money(step.bought)), "buy"
    elseif step.buy then
        local note = ns.RecipeSourceText and ns.RecipeSourceText.BuyNote(recipe.spell)
        return note or ("Buy the pattern from a vendor, from %d"):format(recipe.learn), "pattern"
    elseif step.learn then
        if trainer and ns.Trainers then
            local place = ns.Trainers.Zone(trainer)
            return ("Learn it from %s%s"):format(trainer.name, place and (", " .. place) or ""), "learn"
        end
        return ("Learn it at the trainer, from %d"):format(recipe.learn), "learn"
    end
end

-- Where a click on a step puts the map pin, when the step asks something of
-- you first: on the vendor who sells its pattern (with where recipes come
-- from switched on, and their spot known), or on `trainer` for one that's
-- learned. Returns the click, and the words for it in the tooltip.
local function Way(step, trainer)
    local spell = step.recipe.spell
    if step.bought then
        local shop = ToolVendor(step)
        if shop and ns.Trainers then return function() ns.Trainers.Pin(shop) end, "Click to pin the vendor on your map" end
    elseif step.buy then
        local sources = ns.RecipeSourceText
        local who, faction
        if sources and sources.Seller then who, faction = sources.Seller(spell) end
        if who then return function() sources.Pin(spell, faction) end, "Click to pin the vendor on your map" end
    elseif step.learn and trainer and ns.Trainers then
        return function() ns.Trainers.Pin(trainer) end, "Click to pin the trainer on your map"
    end
end

-- Where a step is on the road: "125 to 126", or "at 50" for one that gives no point (a rod past
-- orange, made for the enchants after it).
function Road.Span(step, joiner)
    if step.to > step.from then return ("%d" .. joiner .. "%d"):format(step.from, step.to) end
    return ("at %d"):format(step.from)
end

-- Where a step's pattern is got and what it asks, for a quiet line under its stop, where that's past a
-- trainer and a vendor who sells it for coin alone (the ways of a fork in the road): the vendor and the
-- standing they ask, "Meilosh · needs Honored", or "pattern ~9g 80s at auction" for a dropped pattern bought
-- there ("pattern at auction · price not seen yet" while none has been seen). It names the pattern, so the price
-- isn't read as the craft's own. Nil for any other step. The second result is what the line keeps where the whole
-- doesn't fit: the standing alone, "Needs Honored", the price alone, "pattern ~9g 80s", or "pattern at auction".
-- A vein whose ore still smelts for points says so instead (SmeltWords).
function Road.Where(step)
    if not step.buy then return Road.SmeltWords(step) end
    local recipe = step.recipe
    local sources = ns.RecipeSourceText
    local least, who
    if sources and sources.Asks and sources.StandingWord then
        local asks = { sources.Asks(recipe.spell, Compat.Faction() or nil) }
        least, who = asks[1], asks[3]
    end
    if least and who then
        local standing = sources.StandingWord(least) or ""
        return who.name .. " · needs " .. standing, "Needs " .. standing
    end
    if recipe.how == 3 then
        local cost = Professions.PatternCost and Professions.PatternCost(recipe)
        -- Where the whole doesn't fit, the price stays and "at auction" goes (it's in the stop's tooltip).
        if cost then return "pattern ~" .. Compat.Money(cost) .. " at auction", "pattern ~" .. Compat.Money(cost) end
        return "pattern at auction · price not seen yet", "pattern at auction"
    end
    return nil
end

-- How wide a line's words are, unwrapped and uncut.
function Road.TextWide(t)
    local w = t.GetUnboundedStringWidth and t:GetUnboundedStringWidth()
    if type(w) == "number" and w > 0 then return w end
    return Style.Wide(t, #(t:GetText() or "") * 6)
end

-- A step that counts no point: a tool the road makes where it's past orange.
local function NoPoint(step)
    return step.tool ~= nil and step.to <= step.from
end

-- A step's first facts for its tooltip: the skill it covers, then what it
-- asks of you first, with who sells or teaches it on a line of their own.
local function Facts(step, trainer)
    local recipe = step.recipe
    local facts = { { "On your road", Road.Span(step, " to "), tone = "gold" } }
    if step.bought then
        facts[#facts + 1] = { "Buy one from a vendor", Compat.Money(step.bought) }
        local shop = ToolVendor(step)
        if shop then
            local place = ns.Trainers and ns.Trainers.Zone(shop)
            facts[#facts + 1] = { shop.name .. (place and (", " .. place) or ""), tone = "muted" }
        end
    elseif step.buy then
        local sources = ns.RecipeSourceText
        local who, copper, limited, paid
        if sources and sources.BuyFrom then who, copper, limited, paid = sources.BuyFrom(recipe.spell) end
        local other = not who and sources and sources.BuyNote and sources.BuyNote(recipe.spell)
        if who then
            facts[#facts + 1] = { "Buy the pattern", copper and Compat.Money(copper) or paid }
            facts[#facts + 1] = { who .. (limited and " · limited stock" or ""), tone = "muted" }
        elseif other then
            -- No vendor sells it to you: a drop, a quest, the other side's.
            facts[#facts + 1] = { "Get the pattern" }
            facts[#facts + 1] = { other, tone = "muted" }
        else
            facts[#facts + 1] = { "Buy the pattern", "from a vendor" }
        end
    elseif step.learn then
        facts[#facts + 1] = { "Learn at the trainer", ("from %d"):format(recipe.learn) }
        if trainer and ns.Trainers then
            local place = ns.Trainers.Zone(trainer)
            facts[#facts + 1] = { trainer.name .. (place and (", " .. place) or ""), tone = "muted" }
        end
    end
    return facts
end
-- A step's facts a line each, as its tooltip says them.
Road.Facts = Facts

-- What a point of skill comes to, as a fact.
local function PointFact(per)
    return { "A point", Compat.Money(per) }
end

-- A click on a part pins what its step set for it, if anything.
local function Pin(self)
    if self.pin then self.pin() end
end

-- A stop's item tooltip and its light are over its sign and name alone, so the pill, the "+" and the line under
-- them (each with a small tooltip of its own, or none) never open the long one, which covers the page. `left`,
-- `right`, `top` and `bottom` are taken off the stop's sides for the pointer, and the light (`s.glow`, 6 past its
-- sides as Style.ItemTip draws it) is moved to the same place.
function Road.Aim(s, left, right, top, bottom)
    s:SetHitRectInsets(left, right, top, bottom)
    local glow = s.glow
    if not glow then return end
    glow:ClearAllPoints()
    glow:SetPoint("TOPLEFT", left - 6, -top)
    glow:SetPoint("BOTTOMRIGHT", 6 - right, bottom)
end

-- A stop's pill has a small tooltip of its own, what to do first (`s.todo`) and what a click does, and the
-- stop's click: it pins where that's done.
function Road.PillTip(s)
    local tag = s.tag
    tag:EnableMouse(true)
    tag:SetScript("OnEnter", Guard(function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local r, g, b = Style.Color("text")
        GameTooltip:AddLine(s.todo or "", r, g, b, true)
        if s.hint then GameTooltip:AddLine(s.hint, Style.Color("muted")) end
        GameTooltip:Show()
    end))
    tag:SetScript("OnLeave", Guard(function() GameTooltip:Hide() end))
    tag:SetScript("OnMouseUp", Guard(function() Pin(s) end))
    Style.Hover(tag, nil, "pill")
end

-- On a vein step whose ore still smelts for points, the one quiet line that says so, "Smelt the ore at a forge for
-- more points until 70", and what it keeps where that doesn't fit, "Smelt it until 70". Nil for any other step. No
-- count: how much ore a vein gives isn't steady.
function Road.SmeltWords(step)
    local til = Professions.SmeltUntil and Professions.SmeltUntil(step)
    if not til then return nil end
    return ("Smelt the ore at a forge for more points until %d"):format(til), ("Smelt it until %d"):format(til)
end

-- How surely a craft of it gives a point at your skill, in words: a vein's, as a vein ("a point from about 9 veins
-- in 10"), sure only until its yellow.
local function Sure(recipe, skill)
    if recipe.vein and skill < recipe.yellow then return ("Mine them: a sure point each until %d"):format(recipe.yellow) end
    if not recipe.yellow then return nil end
    if skill < recipe.yellow then return ("a point every craft until %d"):format(recipe.yellow) end
    local odds = Professions.Chance and math.max(1, math.floor(Professions.Chance(recipe, skill) * 10 + 0.5)) or 10
    local each = recipe.vein and "vein" or "craft"
    return odds >= 10 and ("a point from nearly every " .. each) or ("a point from about %d %ss in 10"):format(odds, each)
end

-- What the steps a tool is for are, in a word: crafts for a spanner or a hammer (a tool whose type, as the
-- game's tables have it, isn't a rod's, 3), else enchants, as a rod's are.
local function ToolUse(step)
    local kinds = ns.ProfessionData and ns.ProfessionData.toolKinds
    local kind = kinds and step.tool and kinds[step.tool]
    return (kind and kind[1] ~= 3) and "crafts" or "enchants"
end

-- Under the name of a tool that's grey where the road makes it.
local function NoPointWords(step)
    return ("Gives no point, but the next %s need it"):format(ToolUse(step))
end

-- Whether a craft of it at this skill gives no point at all.
local function Grey(recipe, skill)
    return not Professions.Chance or Professions.Chance(recipe, skill) <= 0
end

-- A tool's facts where it counts no point: how surely a craft of it gives one there (grey: none;
-- one bought gives none), and how far the road's enchants or crafts need it.
local function ToolFacts(step, facts)
    local sure = not step.bought and not Grey(step.recipe, step.from) and Sure(step.recipe, step.from)
    facts[#facts + 1] = { "Gives a point", sure and sure:match("^a point (.+)$") or (step.bought and "no" or "no, it's grey") }
    if step.toolFor then facts[#facts + 1] = { "Needed for", ("your %s to %d"):format(ToolUse(step), step.toolFor) } end
end

-- A name as wide as its words, cut short at `room`.
local function Fit(text, words, room)
    text:SetWidth(0)
    text:SetText(words)
    if Style.Wide(text, #words * 7) > room then text:SetWidth(room) end
end

-- Words along a card's foot that put something on the shopping list: gold,
-- lit under the pointer. Once the list has all of it, they say so in muted
-- words and aren't lit; a click then only opens the list.
function Road.ShopLink(parent, action, done, wide)
    local b = CreateFrame("Button", nil, parent)
    b.text = Style.Text(b, 12, "gold", nil, true)
    b.text:SetPoint("RIGHT")
    function b:SetListed(on)
        self.listed = on and true or false
        self.text:SetText(on and done or action)
        self.text:SetTextColor(Style.Color(on and "muted" or "gold"))
        self:SetSize(Style.Wide(self.text, wide), 22)
    end
    b:SetScript("OnEnter", Guard(function(self)
        if not self.listed then self.text:SetTextColor(Style.Color("goldHover")) end
    end))
    b:SetScript("OnLeave", Guard(function(self) self.text:SetTextColor(Style.Color(self.listed and "muted" or "gold")) end))
    b:SetListed(false)
    return b
end

function Road.NowCard(parent, width)
    local card = CreateFrame("Button", nil, parent)
    card:SetScript("OnClick", Guard(Pin))
    card:SetWidth(width)
    card.width = width
    Style.Box(card, 6, "well", "cardLine")
    card.edge = Style.Edge(card, 6)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(36, 36)
    card.icon:SetPoint("TOPLEFT", 14, -14)
    card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.count = Style.Text(card, 17, "gold", nil, true)
    card.count:SetPoint("RIGHT", card, "TOPRIGHT", -14, -NOW_TOP / 2)
    card.count:SetJustifyH("RIGHT")
    card.name = Style.Text(card, 15, "text", nil, true)
    card.name:SetPoint("TOPLEFT", 62, -14)
    card.name:SetPoint("RIGHT", card.count, "LEFT", -8, 0)
    card.name:SetJustifyH("LEFT")
    card.name:SetWordWrap(false)
    card.detail = Style.Text(card, 12, "muted")
    card.detail:SetPoint("TOPLEFT", 62, -35)
    card.detail:SetPoint("RIGHT", card.count, "LEFT", -8, 0)
    card.detail:SetJustifyH("LEFT")
    card.detail:SetWordWrap(false)
    card.mats = {}
    -- Along its foot, round with the card: how its materials stand, and the
    -- way to put them on the shopping list.
    card.strip = CreateFrame("Frame", nil, card)
    card.strip:SetPoint("BOTTOMLEFT", 1, 1)
    card.strip:SetPoint("BOTTOMRIGHT", -1, 1)
    card.strip:SetHeight(NOW_STRIP)
    Style.Cap(card.strip, 5, "titleBar", "BOTTOM")
    Style.Rule(card.strip, "TOP", "cardLine")
    card.sum = Style.Text(card.strip, 12, "muted")
    card.sum:SetPoint("LEFT", 13, 0)
    card.sum:SetWordWrap(false)
    card.add = Road.ShopLink(card.strip, "Add to shopping list", "On your shopping list", 130)
    card.add:SetPoint("RIGHT", -13, 0)
    -- What's along the foot gives way to the link and the button at its right.
    card.sum:SetPoint("RIGHT", card.add, "LEFT", -10, 0)
    Style.ItemTip(card, Road.Needs, 6, nil, true)
    return card
end

-- One thing the card's step takes, on a line: its picture and name, a pill
-- for where the rest of it is (your bank, a vendor, your own craft), and
-- have / need. Pointing at it says the rest.
local function NowMat(card, i)
    local m = card.mats[i]
    if m then return m end
    m = CreateFrame("Frame", nil, card)
    m:SetSize(card.width - 2, NOW_MAT)
    Style.Rule(m, "TOP", "line")
    m.icon = m:CreateTexture(nil, "ARTWORK")
    m.icon:SetSize(18, 18)
    m.icon:SetPoint("LEFT", 14, 0)
    m.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    m.count = Style.Text(m, 13, "muted")
    m.count:SetPoint("RIGHT", -14, 0)
    m.count:SetJustifyH("RIGHT")
    m.name = Style.Text(m, 13, "text")
    m.name:SetPoint("LEFT", 42, 0)
    m.name:SetJustifyH("LEFT")
    m.name:SetWordWrap(false)
    -- How many of a short material's count are in the bank, right after the
    -- name; the pill for where the rest is comes after it.
    m.bank = Style.Tag(m, "", nil, true)
    m.bank:SetPoint("LEFT", m.name, "RIGHT", 8, 0)
    m.tag = Style.Tag(m, "", nil, true)
    m.tag:SetPoint("LEFT", m.name, "RIGHT", 8, 0)
    Style.ItemTip(m, Road.Needs, nil, 0, true)
    card.mats[i] = m
    return m
end

-- What the step in hand says, for its card here and on the Professions page: `said`, the one thing to know under
-- its name (what to do before you can make it, in gold where it's that; else what a point of skill costs; else how
-- surely a craft gives one), `todo` true where it's what to do first, the tooltip's `facts` a line each, and the
-- click that pins where it's got (`pin`) with its words (`hint`).
function Road.NowWords(first, skill, trainer)
    local recipe = first.recipe
    local pin, hint = Way(first, trainer)
    local todo = Todo(first, trainer)
    local idle = NoPoint(first)
    local priced, cost, sells, per, missing = Costs(recipe, first.crafts, first.to - first.from)
    local pointLine = per and not idle and (Compat.Money(per) .. " a point") or nil
    local sure = Sure(recipe, skill)
    if idle and Grey(recipe, skill) then sure = NoPointWords(first) end
    local said = todo or pointLine or sure or ""
    -- All of it in the tooltip, a line a fact.
    local facts = Facts(first, trainer)
    if cost then
        facts[#facts + 1] = { "To make", Compat.Money(cost) }
        facts[#facts + 1] = { "Sells for", sells and Compat.Money(sells) or "no price yet" }
        if not idle then facts[#facts + 1] = PointFact(per) end
    elseif priced then
        facts[#facts + 1] = { "No price yet for " .. (Compat.ItemName(missing) or "a material"), tone = "muted" }
    end
    local gives = sure and sure:match("^a point (.+)$")
    if idle then
        ToolFacts(first, facts)
    elseif gives then
        facts[#facts + 1] = { "Gives a point", gives }
    elseif sure then
        facts[#facts + 1] = { sure, tone = "muted" }
    end
    if (first.safe or 0) > first.crafts then facts[#facts + 1] = { "To be safe", ("make %d"):format(first.safe) } end
    local smelt = Road.SmeltWords(first)
    if smelt then facts[#facts + 1] = { smelt, tone = "muted" } end
    return { said = said, todo = todo ~= nil, facts = facts, pin = pin, hint = hint, smelt = smelt }
end

-- Fills the card for the road's first step and sets its height. Returns how
-- many materials it shows. `trainer` is who a click pins when the step is
-- learned at one.
function Road.PaintNow(card, line, first, skill, trainer)
    local recipe = first.recipe
    card.item, card.spell = recipe.item, recipe.spell
    card.needs, card.crafts = not recipe.vein and recipe.reagents or nil, first.crafts
    card.icon:SetTexture(Road.RecipeIcon(recipe))
    card.name:SetText(Road.RecipeName(recipe))
    card.count:SetText(("×%d"):format(first.crafts))
    local words = Road.NowWords(first, skill, trainer)
    card.pin, card.hint = words.pin, words.hint
    card.detail:SetText(words.said)
    card.detail:SetTextColor(Style.Color(words.todo and "gold" or "muted"))
    card.facts = words.facts
    local y, shown, short, fetch, crafts = NOW_TOP, 0, 0, 0, nil
    for i, reagent in ipairs(recipe.reagents) do
        shown = i
        local m = NowMat(card, i)
        m:ClearAllPoints()
        m:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -y)
        m:Show()
        m.item, m.spell = reagent.item, nil
        local need = reagent.count * first.crafts
        local have = Compat.ItemCount(reagent.item, true)
        m.icon:SetTexture(Compat.ItemIcon(reagent.item))
        m.count:SetText(("|cff%s%d|r / %d"):format(have >= need and Style.hex.green or Style.hex.red, have, need))
        local price = Professions.IsVendor(reagent.item)
        -- Made with a tool you don't hold, it can't be made yet: a Mote of Magic needs the rod it goes into.
        local maker = not price and Professions.MadeBy and Professions.MadeBy(line, reagent.item)
        if maker and Professions.HasTools and not Professions.HasTools(maker) then maker = nil end
        -- What's in your bank counts as yours, and is said to be there:
        -- enough of four hides that are all in the bank reads as four in
        -- your bags.
        local carried = Compat.ItemCount(reagent.item, false) or 0
        local banked = math.max(0, have - carried)
        local words, kept
        if have >= need and carried < need then
            words, m.note = "bank", ("%d to fetch from your bank."):format(need - carried)
            fetch = fetch + 1
        elseif have >= need then
            m.note = "You have enough."
        elseif price then
            words, m.note = "vendor", ("%d more from a vendor, for %s."):format(need - have, Compat.Money((need - have) * price))
        elseif maker then
            words, m.note = "make", ("%d short: you can make it."):format(need - have)
        else
            m.note = ("%d short."):format(need - have)
        end
        -- Short with some of it in the bank: the count already has those in
        -- it, and the line says how many, so "142 / 196" doesn't read as 142
        -- in your bags. None in the bank, no pill.
        if have < need and banked > 0 then
            kept = ("%d in bank"):format(banked)
            m.note = ("The %d you have includes the %d in your bank. "):format(have, banked) .. m.note
        end
        if have < need then short = short + 1 end
        m.bank:SetShown(kept ~= nil)
        if kept then m.bank:Say(kept) end
        m.tag:ClearAllPoints()
        m.tag:SetPoint("LEFT", kept and m.bank or m.name, "RIGHT", kept and 6 or 8, 0)
        m.tag:SetShown(words ~= nil)
        if words then m.tag:Say(words) end
        local room = card.width - 2 - 42 - 14 - 78 - (kept and m.bank.wide + 8 or 0) - (words and m.tag.wide + (kept and 6 or 8) or 0)
        Fit(m.name, Compat.ItemName(reagent.item) or "...", room)
        -- How many crafts bags and bank hold together, from the counts just
        -- read, for the Craft button's tooltip.
        local can = math.floor(have / math.max(1, reagent.count))
        crafts = crafts and math.min(crafts, can) or can
        y = y + NOW_MAT
    end
    card.withBank = crafts
    for i = shown + 1, #card.mats do card.mats[i]:Hide() end
    -- "All in hand" reads as in your bags: what the bank covers says so. A vein takes nothing; where its ore still
    -- smelts for points, its foot says that instead.
    local foot = shown > 0 or words.smelt ~= nil
    card.strip:SetShown(foot)
    local stand = (short > 0 and (short .. " short")) or (fetch > 0 and (fetch .. " in your bank")) or "all in hand"
    -- The line's short words ("Smelt it until 70"): the whole is wider than the foot left of its link, and is in the
    -- card's tooltip.
    local smeltShort = select(2, Road.SmeltWords(first))
    card.sum:SetText(shown > 0 and ("%d material%s, %s"):format(shown, shown == 1 and "" or "s", stand) or smeltShort or "")
    card.tall = foot and (y + NOW_STRIP) or NOW_TOP
    card:SetHeight(card.tall)
    if Style.Retip then Style.Retip(card) end
    return shown
end

-- A later step, a stop on the road: a round sign with the skill it reaches,
-- then what to make, a pill when there's something to do first, and how
-- many. Down a road they're on a line beside the sign; `across` one, under
-- it: the picture, the name on up to two lines, then how many and the pill.
-- A click on one with a pill puts the map pin where that's got.
function Road.Stop(parent, width, across)
    local s = CreateFrame("Button", nil, parent)
    s:SetScript("OnClick", Guard(Pin))
    s:SetSize(width, across and Road.ACROSS_H or Road.STOP_H)
    s.width, s.across = width, across and true or false
    s.sign = CreateFrame("Frame", nil, s)
    s.sign:SetSize(Road.SIGN, Road.SIGN)
    s.sign:SetPoint(across and "TOP" or "LEFT")
    s.disc = Style.Circle(s.sign, "well", "lineStrong")
    s.level = Style.Text(s.sign, 12, "text", nil, true)
    s.level:SetPoint("CENTER")
    s.level:SetJustifyH("CENTER")
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    s.count = Style.Text(s, 13, "text", nil, true)
    s.name = Style.Text(s, 13, "text")
    s.tag = Style.Tag(s, "", nil, true)
    if across then
        s.icon:SetSize(36, 36)
        s.icon:SetPoint("TOP", 0, -(Road.SIGN + 12))
        s.name:SetPoint("TOP", 0, -(Road.SIGN + 12 + 36 + 6))
        s.name:SetSize(width - 12, 32)
        s.name:SetJustifyH("CENTER")
        s.name:SetJustifyV("TOP")
        s.tag:SetPoint("LEFT", s.count, "RIGHT", 6, 0)
        s.where = Style.Text(s, 11, "muted")
        s.where:SetPoint("TOP", 0, -(Road.SIGN + 12 + 36 + 6 + 34 + 20))
        s.where:SetWidth(width + 8)
        s.where:SetJustifyH("CENTER")
        s.where:SetWordWrap(false)
    else
        s.icon:SetSize(26, 26)
        s.icon:SetPoint("LEFT", Road.SIGN + 12, 0)
        s.add = Road.StepAdd(s)
        s.count:SetPoint("RIGHT", -ADD_W, 0)
        s.count:SetJustifyH("RIGHT")
        s.name:SetPoint("LEFT", Road.SIGN + 12 + 26 + 10, 0)
        s.name:SetJustifyH("LEFT")
        s.name:SetWordWrap(false)
        s.tag:SetPoint("LEFT", s.name, "RIGHT", 8, 0)
    end
    s.glow = Style.ItemTip(s, Road.Needs, nil, nil, true)
    Road.PillTip(s)
    return s
end

-- A step onto the shopping list, at the end of its row down a road: a muted
-- +, gold under the pointer and lit, as tall as the row; once the list has
-- the step, the game's check mark in green, drawn near the room's width so
-- it reads as a tick, and a click only opens the list.
function Road.StepAdd(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ADD_W, Road.STOP_H)
    b:SetPoint("RIGHT")
    b.plus = Style.Text(b, 16, "muted", nil, true)
    b.plus:SetPoint("CENTER")
    b.plus:SetText("+")
    b.tick = b:CreateTexture(nil, "OVERLAY")
    b.tick:SetSize(20, 20)
    b.tick:SetPoint("CENTER")
    b.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    b.tick:SetDesaturated(true)
    b.tick:SetVertexColor(Style.Color("green"))
    function b:SetListed(on)
        self.listed = on and true or false
        self.plus:SetShown(not self.listed)
        self.tick:SetShown(self.listed)
    end
    b:SetScript("OnEnter", Guard(function(self)
        if not self.listed then self.plus:SetTextColor(Style.Color("gold")) end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.listed and "On your shopping list" or "Add to shopping list", Style.Color("text"))
        GameTooltip:Show()
    end))
    b:SetScript("OnLeave", Guard(function(self)
        self.plus:SetTextColor(Style.Color("muted"))
        GameTooltip:Hide()
    end))
    Style.Hover(b)
    b:SetListed(false)
    b:Hide()
    return b
end

-- `skill` is yours: a tool that gives no point, made where you stand, has "now" in its sign, as its
-- number would only say again the skill your mark shows. Further down the road it keeps its number.
function Road.PaintStop(s, step, trainer, skill)
    local recipe = step.recipe
    s.pin, s.hint = Way(step, trainer)
    s.item, s.spell = recipe.item, recipe.spell
    s.needs, s.crafts = not recipe.vein and recipe.reagents or nil, step.crafts
    s.level:SetText((NoPoint(step) and skill and step.from <= skill) and "now" or step.to)
    s.icon:SetTexture(Road.RecipeIcon(recipe))
    s.count:SetText(("×%d"):format(step.crafts))
    local todo, word = Todo(step, trainer)
    s.todo = todo
    s.tag:SetShown(word ~= nil)
    if word then s.tag:Say(word) end
    if s.across then
        -- How many, and the pill after it, in the middle under the name.
        s.name:SetText(Road.RecipeName(recipe))
        s.count:ClearAllPoints()
        s.count:SetPoint("TOP", s, "TOP", word and -(s.tag.wide + 6) / 2 or 0, -(Road.SIGN + 12 + 36 + 6 + 34))
        -- Under them, quietly, where a pattern past a trainer and a coin vendor is got. Where the whole line
        -- doesn't fit, the standing alone (never cut, never a name cut short), and the line in the tooltip.
        local where, short = Road.Where(step)
        s.where:SetShown(where ~= nil)
        s.where:SetText(where or "")
        s.whereCut = nil
        if where and short and Road.TextWide(s.where) > s.width + 8 then
            s.where:SetText(short)
            s.whereCut = where
        end
        s:SetHeight(Road.ACROSS_H + (where and Road.WHERE_H or 0))
        -- The pointer's area ends under the name, over how many and the pill.
        Road.Aim(s, 0, 0, 0, Road.ACROSS_H + (where and Road.WHERE_H or 0) - (Road.SIGN + 12 + 36 + 6 + 34))
    else
        local room = s.width - (Road.SIGN + 48) - 44 - ADD_W - (word and s.tag.wide + 8 or 0)
        local words = Road.RecipeName(recipe)
        Fit(s.name, words, room)
        -- The pointer's area ends just past the name, short of its pill, how many and the +.
        local nameEnd = Road.SIGN + 12 + 26 + 10 + math.min(Style.Wide(s.name, #words * 7), room)
        Road.Aim(s, 0, math.max(0, s.width - nameEnd - 6), 0, 0)
    end
    -- In its tooltip: the skill it covers, what to do first, and what a
    -- point costs.
    local facts = Facts(step, trainer)
    if s.whereCut then facts[#facts + 1] = { s.whereCut, tone = "muted" } end
    local smelt = not s.across and Road.SmeltWords(step)
    if smelt then facts[#facts + 1] = { smelt, tone = "muted" } end
    if NoPoint(step) then
        ToolFacts(step, facts)
    else
        local per = select(4, Costs(recipe, step.crafts, step.to - step.from))
        if per then facts[#facts + 1] = PointFact(per) end
    end
    s.facts = facts
    if Style.Retip then Style.Retip(s) end
end

-- A rank's stop or line: a click pins the trainer, and "show on map" is gold under the pointer.
local function RankClicks(r)
    r:SetScript("OnClick", Guard(function(self)
        if self.trainer and ns.Trainers then ns.Trainers.Pin(self.trainer) end
    end))
    r:SetScript("OnEnter", Guard(function(self) self.link:SetTextColor(Style.Color("gold")) end))
    r:SetScript("OnLeave", Guard(function(self) self.link:SetTextColor(Style.Color("muted")) end))
end

-- Learning the next rank, a gold stop where the road reaches its skill:
-- what to do, who teaches it, and "show on map". A click pins the trainer.
-- `across` a road, those are under the sign, a line each.
function Road.RankStop(parent, width, across)
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(width, across and Road.ACROSS_H or Road.STOP_H)
    r.width, r.across = width, across and true or false
    r.sign = CreateFrame("Frame", nil, r)
    r.sign:SetSize(Road.SIGN, Road.SIGN)
    r.sign:SetPoint(across and "TOP" or "LEFT")
    Style.Circle(r.sign, "gold", "gold")
    r.level = Style.Text(r.sign, 12, "onGold", nil, true)
    r.level:SetPoint("CENTER")
    r.level:SetJustifyH("CENTER")
    r.link = Style.Text(r, 11, "muted")
    r.link:SetText("show on map")
    r.title = Style.Text(r, 13, "text", nil, true)
    r.sub = Style.Text(r, 12, "muted")
    r.sub:SetWordWrap(false)
    if across then
        -- Under the sign, each as wide as the stop and on two lines at most:
        -- a long one ("Learn Artisan from the quest Triage") ran past the
        -- stop's sides and over what stood beside it.
        r.title:SetPoint("TOP", 0, -(Road.SIGN + 14))
        r.title:SetWidth(width - 8)
        r.title:SetJustifyH("CENTER")
        r.sub:SetPoint("TOP", r.title, "BOTTOM", 0, -4)
        r.sub:SetWidth(width - 8)
        r.sub:SetWordWrap(true)
        r.sub:SetJustifyH("CENTER")
        for _, text in ipairs({ r.title, r.sub }) do
            if text.SetMaxLines then text:SetMaxLines(2) end
        end
        r.link:SetPoint("TOP", r.sub, "BOTTOM", 0, -6)
        r.link:SetJustifyH("CENTER")
    else
        r.link:SetPoint("RIGHT")
        r.link:SetJustifyH("RIGHT")
        r.title:SetPoint("LEFT", Road.SIGN + 12, 0)
        r.sub:SetPoint("LEFT", r.title, "RIGHT", 8, 0)
        r.sub:SetJustifyH("LEFT")
    end
    RankClicks(r)
    return r
end

-- Numbers in words, for how many ways a fork has and how many standings a way asks.
Road.COUNT = { "one", "two", "three", "four", "five", "six" }

-- About what a sum comes to: whole gold from 10g, gold and silver from 1g, silver and copper under that.
function Road.About(c)
    c = math.floor(math.abs(c) + 0.5)
    if c >= 100000 then c = math.floor(c / 10000 + 0.5) * 10000 elseif c >= 10000 then c = math.floor(c / 100 + 0.5) * 100 end
    return "~" .. Compat.Money(c)
end

-- About what a fork's way comes to, shorter, as its segment is narrow: whole gold from a gold, else to the silver.
local function WayAbout(c)
    c = math.floor(c + 0.5)
    if c >= 10000 then c = math.floor(c / 10000 + 0.5) * 10000 elseif c >= 100 then c = math.floor(c / 100 + 0.5) * 100 end
    return "~" .. Compat.Money(c)
end

-- A standing's name by the data's number (3 Neutral, 4 Friendly to 7 Exalted): the game's own word for it, in the
-- player's language, else the English one.
local function StandingLabel(n, sources)
    local own = _G["FACTION_STANDING_LABEL" .. tostring((n or 0) + 1)]
    if type(own) == "string" and own ~= "" then return own end
    return sources and sources.StandingName and sources.StandingName(n) or ""
end

-- What a way that asks standings with more than one faction needs, a line for each: "Honored with Argent Dawn
-- (you're Friendly)", the most its patterns ask of that faction against yours, by the faction's ID, and who sells
-- the pattern where the data names a vendor. A faction the data doesn't name is a vendor's.
local function StandingLines(way, sources)
    local order, at = {}, {}
    for _, each in ipairs(way.needs or {}) do
        local key = each.faction or ("vendor " .. tostring(each.vendor and each.vendor.id))
        local line = at[key]
        if not line then
            line = { faction = each.faction, standing = each.standing, vendor = each.vendor }
            at[key] = line
            order[#order + 1] = line
        elseif each.standing > line.standing then
            line.standing, line.vendor = each.standing, each.vendor
        end
    end
    local lines = {}
    for _, line in ipairs(order) do
        local text = StandingLabel(line.standing, sources)
        local name = line.faction and sources and sources.FactionName(line.faction) or nil
        if name then text = text .. " with " .. name end
        local mine = line.faction and sources and sources.YourStanding and sources.YourStanding(line.faction)
        if mine and mine >= line.standing then
            text = text .. " (you have it)"
        elseif mine then
            text = text .. (" (you're %s)"):format(StandingLabel(mine, sources))
        end
        local who = line.vendor and line.vendor.name
        lines[#lines + 1] = { text = text, vendor = (who and who ~= "") and who or nil }
    end
    return lines
end

-- A way's tooltip lines after its name, to put in the game's tooltip with `Road.AddWayLines`: { text, tone }, a
-- blank line between one faction's group and the next so they read apart.
function Road.AddWayLines(lines)
    for _, each in ipairs(lines or {}) do
        GameTooltip:AddLine(each[1], Style.Color(each[2]))
    end
end

-- A fork's way in words, as the Professions page's pill and the profession panel's list both say it: { name, price,
-- need, short, tip }. Its name by what its steps really use: the auction house where it takes a pattern from there;
-- a trainer and a vendor where it asks no standing and takes none from there, whatever its ID (the auction house's
-- way, with nothing there it would buy, can be the trainer's and vendor's steps); else its faction's as the game
-- names it, by ID, "A vendor" where neither the game nor the data names one. Its price: about what it comes to, or
-- that a price wasn't seen. The standing it asks (the most asked, where a way has more than one pattern) against
-- yours, by the faction's ID: "No standing needed", "Needs Honored, you have it", or "Needs Honored, you're
-- Neutral" with `short` true, to be read in red. Who sells its patterns, and a price not seen, in its tooltip.
function Road.WayWords(way)
    local sources = ns.RecipeSourceText
    local name = "Auction house"
    if way.id == "plain" or (way.id == "auction" and not way.auction) then
        name = "Trainer and vendor"
    elseif way.id ~= "auction" then
        local each = {}
        for _, id in ipairs(way.factions or {}) do each[#each + 1] = sources and sources.FactionName(id) or nil end
        name = #each > 0 and table.concat(each, " + ") or "A vendor"
    end
    local price = way.unseen and "price not seen yet" or WayAbout(way.cost)
    local need, who, short = "No standing needed", nil, false
    if (way.standings or 0) > 1 then
        need = ("Needs %s standings"):format(Road.COUNT[way.standings] or tostring(way.standings))
    elseif way.standing then
        for _, each in ipairs(way.needs or {}) do
            if each.standing == way.standing and not who then who = each.vendor and each.vendor.name end
        end
        need = "Needs " .. (sources and sources.StandingWord(way.standing) or "")
        local mine = sources and sources.YourStanding and sources.YourStanding(way.factions[1])
        if mine and mine >= way.standing then
            need = need .. ", you have it"
        elseif mine then
            need = need .. (", you're %s"):format(sources.StandingName(mine) or "")
            short = true
        end
    end
    local tip = (who and who ~= "") and (need .. " \194\183 " .. who) or need
    -- The same words a line each, for the tooltip: a faction's standing in the text's colour and its seller muted
    -- under it, a blank line between factions.
    local lines = { { tip, "muted" } }
    if (way.standings or 0) > 1 then
        for i, line in ipairs(StandingLines(way, sources)) do
            tip = tip .. "\n" .. line.text .. (line.vendor and (" \194\183 " .. line.vendor) or "")
            if i > 1 then lines[#lines + 1] = { " ", "muted" } end
            lines[#lines + 1] = { line.text, "text" }
            if line.vendor then lines[#lines + 1] = { line.vendor, "muted" } end
        end
    end
    if way.auction and way.id ~= "auction" then
        tip = tip .. "\nand a pattern from the auction house"
        lines[#lines + 1] = { "and a pattern from the auction house", "muted" }
    end
    -- What's known of its price, where some of it hasn't been seen: never a guess at the rest.
    if way.unseen then
        local seen = ((way.cost or 0) > 0 and (WayAbout(way.cost) .. " for what has a price; ") or "")
            .. "a price on it not seen at the auction house yet"
        tip = tip .. "\n" .. seen
        lines[#lines + 1] = { seen, "muted" }
    end
    return { name = name, price = price, need = need, short = short, tip = tip, lines = lines }
end

-- Says what the next rank takes and who teaches it. Some ranks aren't a
-- trainer's to teach: a book, or a quest.
-- The next rank in words, for a rank's stop here and the Professions page's road: what to do ("train Journeyman", or
-- the book or quest that teaches it), who teaches it (a trainer, to pin), and the line under it ("Clarise
-- Gnarltree", "needs level 10").
function Road.RankWords(line, rank, rankIndex, rankAt)
    local what, about, who
    if Professions.RankFrom then what, about, who = Professions.RankFrom(line, rank.next) end
    local trainer = who or (not what and ns.Trainers and ns.Trainers.Nearest("skill" .. line, rankIndex + 1, rankAt)) or nil
    local doing = what or (rank.next and ("train " .. rank.next)) or ""
    local parts = {}
    if about and not who then parts[#parts + 1] = about end
    if trainer then parts[#parts + 1] = (who and (about .. " ") or "") .. trainer.name end
    if not what and (UnitLevel("player") or 0) < rank.level then parts[#parts + 1] = ("needs level %d"):format(rank.level) end
    if #parts == 0 then parts[1] = "jsal.ui doesn't know a trainer for it" end
    return doing, trainer, table.concat(parts, " · ")
end

function Road.PaintRankStop(r, line, rank, rankIndex, rankAt, skill)
    local doing, trainer, words = Road.RankWords(line, rank, rankIndex, rankAt)
    r.trainer = trainer
    r.level:SetText(rankAt)
    r.title:SetText(doing:sub(1, 1):upper() .. doing:sub(2) .. (skill >= rankAt and " now" or ""))
    r.link:SetShown(trainer ~= nil)
    if r.across then
        r.sub:SetText(words)
    else
        Fit(r.sub, words, r.width - (Road.SIGN + 12) - Style.Wide(r.title, 110) - 8 - (trainer and 84 or 0))
    end
end
