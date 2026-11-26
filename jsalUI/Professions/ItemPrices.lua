-- What an item costs, one way for every part of jsal.ui that prices one (the
-- shopping list, Crafting profit): a vendor's price from the data; else an
-- auction price, Auctionator's when it's installed and Crafting profit is on,
-- else the lowest seen in your own auction house searches, kept per realm
-- with when it was seen. Each price comes with its age, so an old one can say
-- so. The searches are remembered here too, whichever part is listening.
local _, ns = ...
local Compat, Professions = ns.Compat, ns.Professions

local ItemPrices = {}
ns.ItemPrices = ItemPrices

local DAY = 86400

-- The auction house's cut of a sale at a faction's own auction house, as a
-- sale's "Auction successful" mail shows it on Forever.
ItemPrices.CUT = 0.05
-- A price older than this is shown as old, and one older than FORGET is let
-- go. Both are short: on a young realm prices move from one day to the
-- next, and a price from last week says little about today's auction house.
-- Letting go also keeps the saved file from holding every item ever seen in
-- a search. These two numbers are the ones to turn as the economy settles.
ItemPrices.OLD = 3 * DAY
ItemPrices.FORGET = 7 * DAY
-- At most this many prices are kept for a realm, the longest since seen let
-- go first. A week of searching kept 6,921 on a busy realm; this is room
-- for every item the auction house lists, and stops a runaway at about
-- half a megabyte. In a session it may run SLACK over, so a scan of
-- thousands doesn't sort the lot at every new price.
ItemPrices.LIMIT = 10000
ItemPrices.SLACK = 1000

-- How a price is kept: for each realm, a flat table by item ID whose value
-- is one number, the price and when it was seen packed together: price *
-- 2^32 + the server time in seconds. A table for each item held 190 bytes
-- of memory; one number holds 47. A price of 2^21 copper (about 209 gold)
-- or more, or a time that isn't a whole number of seconds, won't pack
-- exactly into the 53 bits a number has, and keeps the older form, a small
-- table { price = , seen = }. Only Pack, Read and Slim know these forms.
local SPAN = 4294967296   -- 2^32: room for the server time until 2106
local TOP = 2097152       -- 2^21: TOP * SPAN is 2^53

local function Whole(n, below)
    return n >= 0 and n < below and n == math.floor(n)
end

-- One price as one number, or nil when it won't pack exactly.
local function Pack(price, seen)
    if Whole(price, TOP) and Whole(seen, SPAN) then return price * SPAN + seen end
end

-- A kept price, either form: its copper and when it was seen; nil when it
-- isn't a price. An old row without a time reads as seen at 0, as it always
-- did.
local function Read(kept)
    if type(kept) == "number" then
        local price = math.floor(kept / SPAN)
        return price, kept - price * SPAN
    elseif type(kept) == "table" and type(kept.price) == "number" then
        return kept.price, tonumber(kept.seen) or 0
    end
end

-- Lets go of the longest since seen in one realm's prices until no more
-- than `keep` are left: oldest first, then by item ID, so it's the same
-- whatever order the table is walked in. Gives how many went.
local function Trim(prices, keep)
    local items, when = {}, {}
    for item, kept in pairs(prices) do
        items[#items + 1] = item
        local _, seen = Read(kept)
        when[item] = seen or -1
    end
    local over = #items - keep
    if over <= 0 then return 0 end
    table.sort(items, function(a, b)
        if when[a] ~= when[b] then return when[a] < when[b] end
        if type(a) ~= type(b) then return type(a) < type(b) end
        return a < b
    end)
    for i = 1, over do prices[items[i]] = nil end
    return over
end

-- How many prices each realm's table holds, once counted, so a new price
-- can tell when it's past LIMIT without counting again.
local counts = setmetatable({}, { __mode = "k" })

-- Rewrites the remembered prices saved in the older form, a table for each
-- item, as one number each, on every realm. Loses nothing: every price and
-- when it was seen read the same after; a row that won't pack, or isn't a
-- price at all, is left as it was. Run again, it changes nothing. Gives how
-- many it rewrote.
function ItemPrices.Slim()
    local all = type(ns.db.ahPrices) == "table" and ns.db.ahPrices or {}
    local changed = 0
    for _, prices in pairs(all) do
        if type(prices) == "table" then
            for item, kept in pairs(prices) do
                if type(kept) == "table" then
                    local price, seen = Read(kept)
                    local packed = price and Pack(price, seen)
                    if packed then
                        prices[item] = packed
                        changed = changed + 1
                    end
                end
            end
        end
    end
    return changed
end

-- Lets go of the remembered prices past FORGET, on every realm, and of
-- anything there that isn't a price, then of the longest since seen past
-- LIMIT. Gives how many went.
function ItemPrices.Sweep()
    local all = type(ns.db.ahPrices) == "table" and ns.db.ahPrices or {}
    local now, gone = Compat.ServerTime(), 0
    for realm, prices in pairs(all) do
        if type(prices) ~= "table" then
            all[realm] = nil
        else
            local left = 0
            for item, kept in pairs(prices) do
                local price, seen = Read(kept)
                if not price or now - seen > ItemPrices.FORGET then
                    prices[item] = nil
                    gone = gone + 1
                else
                    left = left + 1
                end
            end
            if left > ItemPrices.LIMIT then
                local over = Trim(prices, ItemPrices.LIMIT)
                gone, left = gone + over, left - over
            end
            counts[prices] = left
            if next(prices) == nil then all[realm] = nil end
        end
    end
    return gone
end

-- At login the saved prices are rewritten in the packed form, and the ones
-- too old to keep let go, so a session that never prices an item doesn't
-- carry them.
if ns.OnLogin then
    ns.OnLogin(function()
        ItemPrices.MergeRealms(ns.db, Compat.Realm())
        ItemPrices.Slim()
        ItemPrices.Sweep()
    end)
end

-- What's seen before the game gives any realm's name is kept under this key, and joins the
-- realm's prices once the name comes.
local NO_REALM = ""

-- One list of prices a realm. Prices kept under the realm's name written another way ("Some Realm",
-- from GetRealmName) join the ones under its key ("SomeRealm"), and with this realm's key (`realm`)
-- given, the ones kept while no realm was known ("") join it too. Where both have an item, the price
-- seen last stays. Gives how many prices moved; run again, it changes nothing.
local function Newer(a, b)
    local price, seen = Read(a)
    if not price then return false end
    local was, wasSeen = Read(b)
    return not was or seen > wasSeen
end
local function Join(all, from, to)
    local source = all[from]
    all[from] = nil
    if type(source) ~= "table" then return 0 end
    local prices = type(all[to]) == "table" and all[to] or {}
    all[to] = prices
    counts[prices] = nil
    local moved = 0
    for item, kept in pairs(source) do
        if Newer(kept, prices[item]) then prices[item] = kept end
        moved = moved + 1
    end
    return moved
end
function ItemPrices.MergeRealms(db, realm)
    local all = type(db) == "table" and db.ahPrices
    if type(all) ~= "table" or not Compat.RealmKey then return 0 end
    local moved, keys = 0, {}
    for key in pairs(all) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do
        local to = key ~= NO_REALM and (Compat.RealmKey(key) or NO_REALM)
        if to and to ~= key then moved = moved + Join(all, key, to) end
    end
    realm = Compat.RealmKey(realm)
    if realm and all[NO_REALM] ~= nil then moved = moved + Join(all, NO_REALM, realm) end
    return moved
end
if ns.OnRealm then ns.OnRealm(function() ItemPrices.MergeRealms(ns.db, Compat.Realm()) end) end

-- Prices remembered from your own searches, for this realm. The first ask
-- since the game loaded sweeps out the ones too old to keep. Prices seen
-- before the game gives the realm's name are kept under no realm, and join
-- the realm's once it does.
local swept = false
local function Remembered()
    if not swept then
        swept = true
        ItemPrices.Sweep()
    end
    local realm = Compat.Realm() or NO_REALM
    local all = type(ns.db.ahPrices) == "table" and ns.db.ahPrices or {}
    ns.db.ahPrices = all
    if realm ~= NO_REALM and all[NO_REALM] ~= nil then ItemPrices.MergeRealms(ns.db, realm) end
    all[realm] = type(all[realm]) == "table" and all[realm] or {}
    return all[realm]
end

-- An item's price from your own searches on this realm: its copper and
-- when it was seen (server time), or nil. The one way to read one.
function ItemPrices.Searched(item)
    return Read(Remembered()[item])
end

-- How many prices have been seen since the game loaded: a window that keeps
-- what it worked out from prices works it out again once this has moved.
ItemPrices.seen = 0
function ItemPrices.See(item, unit)
    if not (item and unit and unit > 0) then return end
    local prices = Remembered()
    local count = counts[prices]
    if not count then
        count = 0
        for _ in pairs(prices) do count = count + 1 end
    end
    if prices[item] == nil then count = count + 1 end
    local price, now = math.floor(unit), Compat.ServerTime()
    prices[item] = Pack(price, now) or { price = price, seen = now }
    if count > ItemPrices.LIMIT + ItemPrices.SLACK then count = count - Trim(prices, ItemPrices.LIMIT) end
    counts[prices] = count
    ItemPrices.seen = ItemPrices.seen + 1
end

---------------------------------------------------------------------------
-- Auctionator, another addon, read only through its public API and only
-- when Crafting profit asks for it. As its API's own notes say:
-- GetAuctionPriceByItemID(callerID, itemID) is the last price it saw, in
-- copper, or nil; GetAuctionAgeByItemID(callerID, itemID) is how many days
-- ago, or nil past 21 days. A price with no age is counted old.
---------------------------------------------------------------------------
ItemPrices.useAuctionator = false
local CALLER = "jsal.ui"

-- How many times Auctionator's prices have changed since the game loaded: a
-- full scan, or a search it priced. Its own RegisterForDBUpdate calls back
-- once for each, so a road worked out from its prices is worked out again
-- once, the next time it's shown, and never for a price at a time.
ItemPrices.scans = 0
local listening = false

local function AuctionatorAPI()
    if not ItemPrices.useAuctionator then return nil end
    local a = Auctionator
    local api = type(a) == "table" and type(a.API) == "table" and a.API.v1
    if type(api) == "table" and type(api.GetAuctionPriceByItemID) == "function" then
        if not listening and type(api.RegisterForDBUpdate) == "function" then
            listening = true
            local function Heard() ItemPrices.scans = ItemPrices.scans + 1 end
            pcall(api.RegisterForDBUpdate, CALLER, (ns.Safe and ns.CraftProfit) and ns.Safe(ns.CraftProfit, Heard) or Heard)
        end
        return api
    end
end

function ItemPrices.HasAuctionator()
    return AuctionatorAPI() ~= nil
end

local function FromAuctionator(item)
    local api = AuctionatorAPI()
    if not api then return nil end
    local ok, price = pcall(api.GetAuctionPriceByItemID, CALLER, item)
    if not ok or type(price) ~= "number" or price <= 0 then return nil end
    local age = 22 * DAY
    if type(api.GetAuctionAgeByItemID) == "function" then
        local fine, days = pcall(api.GetAuctionAgeByItemID, CALLER, item)
        if fine and type(days) == "number" then age = days * DAY end
    end
    return math.floor(price), age
end

-- How many auction prices came from each place since Counting() was last
-- called, so a window can say where its prices really came from: Auctionator
-- installed but not yet scanned has none, and the shopping list said "from
-- Auctionator" all the same.
local counted = {}
function ItemPrices.Counting()
    counted = {}
    return counted
end

-- Where a window's prices came from, in a few words, from what was counted.
function ItemPrices.From(count)
    if count.auctionator and count.searched then return "Auctionator and your own searches" end
    if count.auctionator then return "Auctionator" end
    return "your own searches"
end

-- An item's auction price: copper, how long ago it was seen in seconds, and
-- where it came from ("auctionator" or "searched"); nil when none is known.
function ItemPrices.Auction(item)
    local price, age = FromAuctionator(item)
    if price then
        counted.auctionator = (counted.auctionator or 0) + 1
        return price, age, "auctionator"
    end
    local searched, seen = ItemPrices.Searched(item)
    if searched then
        counted.searched = (counted.searched or 0) + 1
        return searched, math.max(0, Compat.ServerTime() - seen), "searched"
    end
end

-- What one of an item costs to buy: a vendor's price if a vendor sells it,
-- else its auction price. Returns copper, "vendor" or "auction", and its age.
function ItemPrices.Of(item)
    local vendor = Professions.IsVendor(item)
    if vendor then return vendor, "vendor", 0 end
    local price, age = ItemPrices.Auction(item)
    if price then return price, "auction", age end
end

---------------------------------------------------------------------------
-- Your own auction house searches: whichever kind of auction house this
-- client has, the lowest prices it shows are remembered.
---------------------------------------------------------------------------
ItemPrices.EVENTS = { "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "AUCTION_ITEM_LIST_UPDATE" }

local function SeeBrowse()
    local ah = C_AuctionHouse
    if ah and ah.GetBrowseResults then
        for _, r in ipairs(ah.GetBrowseResults() or {}) do
            ItemPrices.See(r.itemKey and r.itemKey.itemID, r.minPrice)
        end
    end
end

local function SeeCommodity(item)
    local ah = C_AuctionHouse
    local first = ah and ah.GetCommoditySearchResultInfo and ah.GetCommoditySearchResultInfo(item, 1)
    if first then ItemPrices.See(item, first.unitPrice) end
end

-- The older auction house's list: each row's buyout per item.
local function SeeOldList()
    if not (GetNumAuctionItems and GetAuctionItemInfo) then return end
    local lowest = {}
    for i = 1, (GetNumAuctionItems("list")) do
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, item = GetAuctionItemInfo("list", i)
        if item and buyout and buyout > 0 and count and count > 0 then
            local unit = buyout / count
            if not lowest[item] or unit < lowest[item] then lowest[item] = unit end
        end
    end
    for item, unit in pairs(lowest) do ItemPrices.See(item, unit) end
end

-- One of EVENTS happened: remember what it shows.
function ItemPrices.OnAuctionEvent(event, arg1)
    if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
        SeeBrowse()
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
        SeeCommodity(arg1)
    elseif event == "AUCTION_ITEM_LIST_UPDATE" then
        SeeOldList()
    end
end
