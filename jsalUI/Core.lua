-- jsal.ui's core: saved settings, the module switchboard, the /jsal command
-- and the helpers every other part uses.
local addonName, ns = ...
local Compat = ns.Compat

ns.title = "jsal.ui"

-- A version's numbers and, for a beta ("0.3.14-beta.2"), its beta number.
local function Parts(v)
    v = tostring(v or "")
    local main, beta = v:match("^([%d%.]+)%-beta%.?(%d*)$")
    if not main then main = v:match("^([%d%.]+)") or "" end
    local nums = {}
    for n in main:gmatch("%d+") do nums[#nums + 1] = tonumber(n) end
    return nums, beta and (tonumber(beta) or 0) or nil
end

-- Whether a version is a beta.
function ns.IsBeta(v)
    local _, beta = Parts(v)
    return beta ~= nil
end

-- Whether version a ("0.3.1", "0.3.14-beta.2") is newer than version b, part
-- by part; a version's betas come before it ("0.3.14-beta.2" before "0.3.14").
function ns.Newer(a, b)
    local na, ba = Parts(a)
    local nb, bb = Parts(b)
    for i = 1, math.max(#na, #nb) do
        local x, y = na[i] or 0, nb[i] or 0
        if x ~= y then return x > y end
    end
    if ba == bb then return false end
    if not ba then return true end
    if not bb then return false end
    return ba > bb
end

-- The game reads an addon's list of files, and its version, only when it
-- starts; a /reload reloads the code but not the list. So each release
-- sets the version its code is, and the last version that added files.
-- After an update and a /reload, code newer than the version the game
-- started with means an update came in: a /reload was enough unless it
-- added files since, which load only after a restart.
ns.codeVersion = "0.3.64-beta.5"
ns.restartSince = "0.3.64-beta.5"
ns.startedVersion = Compat.Metadata(addonName, "Version") or ns.codeVersion
ns.needsRestart = ns.Newer(ns.restartSince, ns.startedVersion)
ns.version = (not ns.needsRestart and ns.Newer(ns.codeVersion, ns.startedVersion)) and ns.codeVersion or ns.startedVersion

-- Text in the game is UTF-8: a letter of another alphabet is two bytes, of Korean or Chinese three, and Lua
-- counts and cuts bytes. These count and cut letters, so a name is never left with half a letter.
-- How many letters: each starts with a byte that doesn't carry on the one before.
function ns.Letters(text)
    return select(2, tostring(text or ""):gsub("[^\128-\191]", ""))
end
-- At most `max` bytes, cut between letters (for what's sent, where bytes are the limit).
function ns.Cut(text, max)
    text = tostring(text or "")
    if #text <= max then return text end
    local stop = max
    while stop > 0 do
        local nextByte = text:byte(stop + 1)
        if nextByte < 0x80 or nextByte >= 0xC0 then break end
        stop = stop - 1
    end
    return text:sub(1, stop)
end
-- At most `max` letters (for a name a box lets you type that many letters of).
function ns.CutLetters(text, max)
    text = tostring(text or "")
    local seen = 0
    for i = 1, #text do
        local b = text:byte(i)
        if b < 0x80 or b >= 0xC0 then
            seen = seen + 1
            if seen > max then return text:sub(1, i - 1) end
        end
    end
    return text
end

function ns.Print(...)
    print("|cffe3b04bjsal.ui|r", ...)
end

-- Passes an error to the game's error handler (BugSack, when it's installed)
-- with its stack intact, and hands it back. It's kept for problem reports
-- first (Errors.lua), and not counted again as the game's handler sees it.
local function Report(err)
    ns.lastError = tostring(err):match("^[^\n]*")
    local errors = ns.Errors
    if errors then pcall(errors.Record, err, true) end
    if errors then errors.passing = true end
    pcall(geterrorhandler(), err)
    if errors then errors.passing = false end
    return err
end
ns.Report = Report

-- Saved settings: account-wide in jsalUIDB, per character in jsalUICharDB.
-- Missing keys are filled from these defaults on every load, so a new
-- setting appears without wiping the old ones.
local DEFAULTS = {
    modules = {},  -- module key = false when the player turned it off
    window = {},   -- where the dashboard was last dragged to
    nudged = {},   -- look versions already announced in chat
}
local CHAR_DEFAULTS = {}

-- Every part is switched on once, whatever was saved, for a player who hasn't
-- seen the welcome: the welcome that follows is where they turn off what they
-- don't want, with every part in front of them. It's marked, so a part
-- switched off after that stays off; and a player who has been through the
-- welcome keeps the switches they left it with.
local function AllOnOnce(db)
    if db.allOn then return end
    if not (type(db.setup) == "table" and db.setup.welcome) then
        for key, on in pairs(db.modules) do
            if on == false then db.modules[key] = nil end
        end
    end
    db.allOn = true
end

local function Fill(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then target[key] = {} end
            Fill(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
    return target
end

-- The game keeps a deleted character's own saved file and hands it to the
-- next character made with the same name on the same realm. So the file
-- keeps the ID of the character it belongs to (`guid`). Emptying a file
-- can't be undone, so an ID alone never decides it: the level must agree.
-- Levels never go down, so a file whose Journal saw a higher level than
-- this character's is another character's, and starts again from the
-- defaults before any part starts. A file that names another character also
-- starts again when it has seen no level above 1, as it holds nothing worth
-- keeping. Any other file is this character's, and gets its ID: a file
-- saved before the ID was kept, or one whose character came back with a new
-- ID. Nothing is decided without the ID and the level. The account's settings
-- and the welcome stay (it's the same player); the account's lines kept by
-- this character's name go, so the Characters tab and the crafters' list
-- don't show the old one.
local function TopLevel(char)
    local j = char.journal
    if type(j) ~= "table" then return nil end
    local top = type(j.startLevel) == "number" and j.startLevel or nil
    for level in pairs(type(j.levels) == "table" and j.levels or {}) do
        if type(level) == "number" and level > (top or 0) then top = level end
    end
    return top
end

-- A character forgotten by the account: its line (its card on the Journal's Characters tab, its raids
-- and cooldowns on the Endgame page) and its recipes in Crafting profit. The one way a character is
-- dropped: a remade one starting fresh, and the x on a card. Its recipes go from its realm's list,
-- from one kept under the realm's name written another way ("Some Realm") and from the one kept while
-- no realm was known (""), so they aren't moved back from there. Crafting profit's kept rows are let
-- go, so the recipes leave its page too.
function ns.ForgetCharacter(db, name)
    if type(db) ~= "table" or type(name) ~= "string" or name == "" then return end
    if type(db.characters) == "table" then db.characters[name] = nil end
    local all = type(db.craftKnown) == "table" and db.craftKnown or {}
    local realm = Compat.Realm()
    for key, list in pairs(all) do
        if type(list) == "table" and (key == "" or key == realm or (Compat.RealmKey and Compat.RealmKey(key) == realm)) then
            list[name] = nil
        end
    end
    if ns.CraftProfit then ns.CraftProfit.changes = (ns.CraftProfit.changes or 0) + 1 end
end

function ns.StartFreshIfRemade(char, db)
    if ns.Pretend and ns.Pretend.on then return false end
    local guid = Compat.GUID("player")
    if type(guid) ~= "string" or guid == "" then return false end
    if char.guid == guid then return false end
    local level, top = UnitLevel("player"), TopLevel(char)
    if type(level) ~= "number" or level < 1 then return false end
    local fresh = top ~= nil and level < top
    if char.guid ~= nil and (top == nil or top <= 1) then fresh = true end
    if not fresh then
        char.guid = guid
        return false
    end
    -- Emptied in place, so the table every part reads as ns.char is the fresh one.
    local keys = {}
    for key in pairs(char) do keys[#keys + 1] = key end
    for _, key in ipairs(keys) do char[key] = nil end
    Fill(char, CHAR_DEFAULTS)
    char.guid = guid
    local name = Compat.MyName()
    if name then ns.ForgetCharacter(db, name) end
    return true
end

-- Work that has to wait until the player leaves combat.
local waiting = {}
function ns.AfterCombat(fn)
    if not Compat.InCombat() then return fn() end
    waiting[#waiting + 1] = fn
end

-- Core parts hook in here: OnLoad runs once the settings exist, OnLogin once
-- the player is in the world.
local onLoad, onLogin = {}, {}
function ns.OnLoad(fn) onLoad[#onLoad + 1] = fn end
function ns.OnLogin(fn) onLogin[#onLogin + 1] = fn end

local function RunAll(list)
    for _, fn in ipairs(list) do
        xpcall(fn, Report)
    end
end

-- Work that needs this realm's name runs once the game gives one: at login if it has,
-- else as the player enters the world, when it's asked again. Asked for after login
-- with the name known, it runs at once.
local realmWaits, loggedIn = {}, false
local function RealmReady()
    if #realmWaits == 0 or not Compat.Realm() then return end
    local now = realmWaits
    realmWaits = {}
    RunAll(now)
end
function ns.OnRealm(fn)
    realmWaits[#realmWaits + 1] = fn
    if loggedIn then RealmReady() end
end

-- Modules: every part beyond the core (the games, the Guild tab, the
-- planners) registers here and starts at login inside a guard. An error
-- turns that one module off for the session and goes to BugSack, so one
-- broken module never takes the rest down.
ns.modules = {}
ns.moduleOrder = {}

-- Parts put away for now. A shelved part's files stop at their first line,
-- so it's as if it weren't there: no switch in Settings, no entry in the
-- menu, no command, and a line that would name it leaves it out. Its code
-- and what it saved are untouched: take its name off this list and it's
-- back whole.
ns.SHELVED = { chess = true }
function ns.Shelved(key) return ns.SHELVED[key] == true end

-- On a beta, what jsal.ui's memory goes on, for /jsal mem: how much the
-- game's Lua held as each part's file was read, and how much each part's
-- start added. Nothing else of the game's runs between two of jsal.ui's own
-- files or inside a part's start, so the growth there is jsal.ui's.
local mem = ns.IsBeta(ns.version) and { marks = {}, starts = {} } or nil

function ns.NewModule(key, module)
    module.key = key
    module.title = module.title or key
    ns.modules[key] = module
    ns.moduleOrder[#ns.moduleOrder + 1] = module
    if mem then mem.marks[#mem.marks + 1] = { module.title, collectgarbage("count") } end
    return module
end

function ns.ModuleWanted(module)
    local choice = ns.db.modules[module.key]
    if choice == nil then return module.defaultOn ~= false end
    return choice
end

-- A module's own on/off options (module.options: { key, title, note,
-- default }), shown under its switch in Settings. They apply at once.
local function OptionDefault(moduleKey, key)
    local module = ns.modules[moduleKey]
    for _, option in ipairs(module and module.options or {}) do
        if option.key == key then return option.default and true or false end
    end
    return false
end

function ns.OptionOn(moduleKey, key)
    -- Nil while nothing is saved for it. Read with `and`, a player who had never changed an
    -- option got false here, not nil, and every option that starts on read as off: the quick
    -- bar's buttons, the level-up screenshot, the recap, the profession window's extras.
    local saved
    if type(ns.db.options) == "table" then saved = ns.db.options[moduleKey .. "." .. key] end
    if saved == nil then return OptionDefault(moduleKey, key) end
    return saved
end

function ns.SetOption(moduleKey, key, on)
    ns.db.options = type(ns.db.options) == "table" and ns.db.options or {}
    ns.db.options[moduleKey .. "." .. key] = on and true or false
end

local function Stop(module, err)
    if module.failed then return end
    module.failed = err
    module.running = false
    if type(module.OnDisable) == "function" then
        pcall(module.OnDisable, module)
    end
    ns.Print(module.title .. " hit an error and turned itself off until the next reload.")
end

-- jsal.ui's slow moments since the last reload: anything that took 10 ms or
-- more, by what it was, for /jsal perf: without it there's no way to tell
-- which part a slow frame came from.
local SLOW_MS = 10
local slow = {}
local function NoteSlow(label, took)
    local s = slow[label]
    if not s then
        s = { count = 0, worst = 0, total = 0 }
        slow[label] = s
    end
    s.count, s.total = s.count + 1, s.total + took
    if took > s.worst then s.worst = took end
end

-- Notes what started at `started` (a debugprofilestop() reading) if it was slow.
function ns.Timed(label, started)
    local took = debugprofilestop() - started
    if took >= SLOW_MS then NoteSlow(label, took) end
end

-- Notes a time however short: the parts of something ns.Timed found slow.
ns.NoteTime = NoteSlow

-- The guards made (ns.Guard's and ns.Safe's), so a handler already guarded isn't wrapped again.
local guarded = setmetatable({}, { __mode = "k" })
-- An OnUpdate is called every frame whatever it did the frame before. After it has errored this
-- many frames in a row its errors stop going to BugSack and the error list, until it runs clean
-- once: the error is the same each frame, and handing it on sixty times a second costs time every
-- frame for nothing. A click, an event or a timer hands on every error (the error list keeps a
-- repeat as one entry and counts it).
local MISSES = 20
-- Each OnUpdate guard's errors in a row, by guard, so two frames given one function count apart.
local missed = setmetatable({}, { __mode = "k" })

local function Back(ok, ...)
    if ok then return ... end
end
-- The error handler for an OnUpdate past MISSES: the error is dropped, not handed on.
local function Quiet() end
local function Ticked(guard, ok, ...)
    if ok then
        if missed[guard] then missed[guard] = nil end
        return ...
    end
    local n = missed[guard] or 0
    if n < MISSES then missed[guard] = n + 1 end
end

-- Wraps a script or timer jsal.ui hands the game, once, where it's set: an error in it is caught
-- and goes to BugSack and the error list (which keeps a repeat as one entry and counts it), and
-- the handler runs again next time as before, so one bad moment can't break the rest of its
-- window or stop the handlers hooked after it. `script` is "OnUpdate" for one the game calls
-- every frame: it is always called, and only its reporting rests (MISSES). Every argument goes
-- on (xpcall takes them in the game, as for ns.Safe) and every value comes back; a call makes no
-- table, function or string.
function ns.Guard(fn, script)
    if type(fn) ~= "function" or guarded[fn] then return fn end
    local guard
    if script == "OnUpdate" then
        guard = function(...)
            return Ticked(guard, xpcall(fn, (missed[guard] or 0) < MISSES and Report or Quiet, ...))
        end
    else
        guard = function(...) return Back(xpcall(fn, Report, ...)) end
    end
    guarded[guard] = true
    return guard
end

-- Wraps a module's event handler or callback in the same guard, and notes a
-- slow call by the module and, for an event, the event's name. The arguments
-- go straight to xpcall, which takes them in the game (Blizzard's own code
-- calls it so): a table and a function made on every call came to about 230
-- bytes, and the throttled OnUpdates come through here every frame.
function ns.Safe(module, fn)
    local safe = function(...)
        if module.failed then return end
        local started = debugprofilestop()
        local ok, err = xpcall(fn, Report, ...)
        if not ok then Stop(module, err) end
        local took = debugprofilestop() - started
        if took >= SLOW_MS then
            local name, event = module.title or module.key or "jsal.ui", select(2, ...)
            NoteSlow(type(event) == "string" and event:find("^[%u_]+$") and (name .. ", " .. event) or name, took)
        end
    end
    guarded[safe] = true
    return safe
end

-- What /jsal mem's own measuring cost, in ms: the measured start (`start`) and the weighing
-- (`weigh`). It's saved, as the measured start is itself a reload, and the game's longest frame
-- for an addon is kept from when the game started, through every reload, so /jsal perf can say
-- where a longest of seconds came from. No clock an addon has tells a reload from a restart,
-- but that longest only ever grows while the game runs: one now shorter than a cost kept (less
-- MEASURED_SLACK, as the game's timer and jsal.ui's can differ a little) means the game has
-- restarted since, and the cost goes.
local MEASURED_SLACK = 0.9
local function Peak()
    local profiler, metric = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    if not (profiler and profiler.GetAddOnMetric and metric and metric.PeakTime) then return nil end
    local ok, peak = pcall(profiler.GetAddOnMetric, addonName, metric.PeakTime)
    if ok then return tonumber(peak) end
end
local function Measured(peak)
    local kept = ns.db and ns.db.measured
    if type(kept) ~= "table" then return nil end
    for _, key in ipairs({ "start", "weigh" }) do
        local took = kept[key]
        if type(took) ~= "number" or (peak and peak < took * MEASURED_SLACK) then kept[key] = nil end
    end
    if not (kept.start or kept.weigh) then
        ns.db.measured = nil
        return nil
    end
    return kept
end
local function NoteMeasured(key, took)
    local kept = Measured(Peak()) or {}
    if took > (kept[key] or 0) then kept[key] = took end
    ns.db.measured = kept
end

local function StartModules()
    for _, module in ipairs(ns.moduleOrder) do
        -- Whether it was switched on as the game loaded: Settings compares
        -- its switch with this, to say which changes wait for a reload.
        module.wantedAtStart = ns.ModuleWanted(module)
        if ns.ModuleWanted(module) and type(module.OnEnable) == "function" then
            -- A measured start (/jsal mem asked for it before this reload)
            -- clears the leftovers either side of each part, so what's left
            -- is what the part holds. It makes the start slow, once.
            local before
            if mem then
                if mem.exact then collectgarbage("collect") end
                before = collectgarbage("count")
            end
            local ok, err = xpcall(function() module:OnEnable() end, Report)
            if mem then
                if mem.exact then collectgarbage("collect") end
                mem.starts[#mem.starts + 1] = { module.title or module.key, collectgarbage("count") - before }
            end
            if ok then
                module.running = true
            else
                Stop(module, err)
            end
        end
    end
end

-- How long jsal.ui's own loading took, in milliseconds, for /jsal perf:
-- reading its files, its setup once settings exist, and its start at login.
ns.timings = {}

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == addonName then
        local started = debugprofilestop()
        ns.timings.files = started - (ns.loadStarted or started)
        jsalUIDB = Fill(type(jsalUIDB) == "table" and jsalUIDB or {}, DEFAULTS)
        AllOnOnce(jsalUIDB)
        jsalUICharDB = Fill(type(jsalUICharDB) == "table" and jsalUICharDB or {}, CHAR_DEFAULTS)
        ns.db, ns.char = jsalUIDB, jsalUICharDB
        -- The daily games used to be saved per character. A character's
        -- saved games move to the account once, and only where the
        -- account has none yet.
        for _, key in ipairs({ "word", "wordStats", "icons", "iconBest", "guildGame" }) do
            if ns.char[key] ~= nil then
                if ns.db[key] == nil then ns.db[key] = ns.char[key] end
                ns.char[key] = nil
            end
        end
        -- Daily Word and the Guild Word start fresh once, with the first
        -- version past 0.2.0 (the first the guild plays), so games played to
        -- try it out, and a Guild Word set to test it, don't carry over:
        -- today's game, the Daily Word record, and the saved and played Guild
        -- Word.
        if not ns.db.wordsFresh and ns.version ~= "0.2.0" then
            for _, key in ipairs({ "word", "wordStats", "guildGame", "guildWords" }) do ns.db[key] = nil end
            ns.db.wordsFresh = true
        end
        -- The daily puzzles count from one day later than they first did,
        -- with the same word and round each day; today's Daily Word and Icon
        -- Guess, if saved under the old (one higher) number, move down too,
        -- so neither can be played twice.
        if not ns.db.renumbered then
            for _, key in ipairs({ "word", "icons" }) do
                local game = ns.db[key]
                if type(game) == "table" and type(game.day) == "number" then game.day = game.day - 1 end
            end
            ns.db.renumbered = true
        end
        -- Saved data of parts that are gone, let go: nothing reads it, so it would only sit in
        -- the saved file. Clearing what's already clear changes nothing, so this runs every load.
        for _, key in ipairs({ "petShelf" }) do ns.db[key] = nil end
        if mem then mem.files = collectgarbage("count") end
        RunAll(onLoad)
        ns.timings.setup = debugprofilestop() - started
        if mem then
            mem.setup = collectgarbage("count")
            mem.exact, ns.db.memNext = ns.db.memNext == true, nil
        end
        self:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_LOGIN" then
        local started = debugprofilestop()
        -- A measured start clears the leftovers before its first reading and its last, as it
        -- does round each part: the first part's clean-up frees what the whole game left while
        -- loading, so without one here the start read as less than nothing.
        if mem then
            if mem.exact then collectgarbage("collect") end
            mem.login = collectgarbage("count")
        end
        -- The character's ID is surely known by now; no part has started yet.
        xpcall(function() ns.StartFreshIfRemade(ns.char, ns.db) end, Report)
        StartModules()
        RunAll(onLogin)
        loggedIn = true
        RealmReady()
        if mem then
            if mem.exact then collectgarbage("collect") end
            mem.started = collectgarbage("count")
        end
        ns.timings.login = debugprofilestop() - started
        if mem and mem.exact then NoteMeasured("start", ns.timings.login) end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if loggedIn then RealmReady() end
    elseif event == "PLAYER_REGEN_ENABLED" and #waiting > 0 then
        local now = waiting
        waiting = {}
        RunAll(now)
    end
end)

-- A window asked for in a fight opens once the fight is over, as the line in chat says. One ask
-- waits at a time, the latest; asking to close it, or opening something else, forgets it. The
-- fight's end is listened for only while an ask waits, and nothing opens while still in combat.
-- `asked` is { key = what was asked for, what = its name in chat, open = what opens it }.
local afterFight = { key = "afterfight", title = "Opening after a fight", frame = CreateFrame("Frame") }
function afterFight.Forget()
    afterFight.asked = nil
    afterFight.frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
end
afterFight.frame:SetScript("OnEvent", ns.Safe(afterFight, function()
    if Compat.InCombat() then return end
    local open = afterFight.asked and afterFight.asked.open
    afterFight.Forget()
    -- An error in the window it opens is that window's, and the next ask still keeps its word.
    if open then xpcall(open, Report) end
end))

-- In a fight: says "<what> opens once combat ends." and opens it with open() when the fight is
-- over, in place of anything asked for before. `quiet`: no line in chat (the dashboard a fight
-- closed comes back without being asked for).
function ns.OpenAfterCombat(key, what, open, quiet)
    if afterFight.failed then
        if quiet then return end
        return ns.Print(what .. " can't open in combat. Try again once combat ends.")
    end
    afterFight.asked = { key = key, what = what, open = open }
    afterFight.frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    if not quiet then ns.Print(what .. " opens once combat ends.") end
end

-- Forgets what's waiting to open after the fight: anything, or only `key`. `say` tells the
-- player it won't open, for a second press on what asked for it. True when something was waiting.
function ns.ForgetOpen(key, say)
    local asked = afterFight.asked
    if not asked or (key and asked.key ~= key) then return false end
    afterFight.Forget()
    if say then ns.Print(asked.what .. " won't open after combat.") end
    return true
end

-- What's waiting to open once the fight is over, by its key, if anything.
function ns.WaitingOpen() return afterFight.asked and afterFight.asked.key end

-- /jsal opens the dashboard; a word after it goes to a page or a game.
local commands = {}
function ns.Command(word, fn) commands[word] = fn end
-- A command with the player's own words after it ("pretend skill cooking 190"): fn is given the rest.
local withWords = {}
function ns.CommandWithWords(word, fn) withWords[word] = fn end
local function WithWords(command)
    for word, fn in pairs(withWords) do
        if command == word or command:sub(1, #word + 1) == word .. " " then
            fn(strtrim(command:sub(#word + 1)))
            return true
        end
    end
    return false
end

SLASH_JSALUI1 = "/jsal"
SLASH_JSALUI2 = "/jsalui"
SlashCmdList.JSALUI = function(message)
    local command = strtrim(message or ""):lower()
    if command == "" then
        ns.Window.Toggle()
    elseif commands[command] then
        commands[command]()
    elseif WithWords(command) then
        return
    elseif command == "version" then
        ns.Print("version " .. ns.version)
    else
        -- A command is named only while it has somewhere to go: chess while it isn't
        -- put away, install in a version with a look to install.
        local look = ns.Installer and ns.Installer.HasProfile and ns.Installer.HasProfile()
        ns.Print(("/jsal opens the dashboard. Also: /jsal word, /jsal icons, %s/jsal shop, /jsal games, /jsal versions, /jsal settings, %s/jsal bug, /jsal discord.")
            :format(commands.chess and "/jsal chess, " or "", look and "/jsal install, " or ""))
    end
end

-- /jsal mem, on a beta: what jsal.ui's memory goes on. The first time it
-- asks for a reload, since a measured start is slow and isn't every start;
-- after that reload it says what jsal.ui holds now, and where it went.
if mem then
    local function MB(kb) return ("%.1f MB"):format((kb or 0) / 1024) end
    local function Most(rows, limit)
        table.sort(rows, function(a, b) return a[2] > b[2] end)
        for i = 1, math.min(limit, #rows) do
            if rows[i][2] < 100 then break end
            print(("  %s: %s"):format(rows[i][1], MB(rows[i][2])))
        end
    end
    -- What one table keeps, in KB: the game's Lua is cleaned up, the table is
    -- copied, it's cleaned up again, and what it grew by is the table's size
    -- (with its words added, which a copy shares and so doesn't count).
    -- Functions and the game's own frames aren't followed, nor the tables in
    -- `stop`: what another part keeps, weighed with that part.
    local function Walk(root, stop, copying)
        local seen, words, count = {}, 0, 0
        local function Word(s)
            if not seen[s] then seen[s] = true; words = words + #s + 25 end
        end
        local function Copy(t)
            if seen[t] then return seen[t] end
            local out = copying and {} or true
            seen[t] = out
            count = count + 1
            for k, v in pairs(t) do
                count = count + 1
                if type(k) == "string" then Word(k) end
                local kind = type(v)
                if kind == "string" then
                    Word(v)
                    if copying then out[k] = v end
                elseif kind == "table" then
                    if not stop[v] and type(rawget(v, 0)) ~= "userdata" then
                        local inner = Copy(v)
                        if copying then out[k] = inner end
                    end
                elseif copying and (kind == "number" or kind == "boolean") then
                    out[k] = v
                end
            end
            return out
        end
        local copy = Copy(root)
        seen = nil
        return copy, words, count
    end
    local function Weigh(root, stop)
        collectgarbage("collect")
        local before = collectgarbage("count")
        local copy, words = Walk(root, stop, true)
        collectgarbage("collect")
        local kb = collectgarbage("count") - before + words / 1024
        copy = nil
        return kb
    end
    -- A list of tables weighed together: the list's own room taken off.
    local function WeighList(list, stop)
        local blank = {}
        for i = 1, #list do blank[i] = i end
        return Weigh(list, stop) - Weigh(blank, stop)
    end
    -- Which of a table's own tables reach each table under them, each walk
    -- stopping at the others' own tables as the weighing does. A table only one
    -- reaches is weighed with it. One that two or more reach, a recipe the
    -- professions keep that a page's row names, is weighed once, as theirs
    -- together: weighed with each, it would count two or three times over.
    local function Reach(owner)
        local own = { [ns] = true, [_G] = true }
        for _, v in pairs(ns) do if type(v) == "table" then own[v] = true end end
        for _, v in pairs(owner) do if type(v) == "table" then own[v] = true end end
        local first, shared = {}, {}
        for key, root in pairs(owner) do
            if type(root) == "table" and type(rawget(root, 0)) ~= "userdata" then
                local name, seen = tostring(key), {}
                local function Go(t)
                    seen[t] = true
                    if first[t] == nil then first[t] = name
                    else shared[t] = (shared[t] or first[t]) .. " and " .. name end
                    for _, v in pairs(t) do
                        if type(v) == "table" and not seen[v] and not own[v] and type(rawget(v, 0)) ~= "userdata" then Go(v) end
                    end
                end
                pcall(Go, root)
            end
        end
        return own, shared
    end
    -- The largest of a table's own tables, and of what two or more of them
    -- share, weighed: first counted, which is quick, so that only the few
    -- largest are copied.
    local function Largest(owner, skip, limit)
        local own, shared = Reach(owner)
        -- Weighing `root` (or the shared `group`): not another's own tables, nor
        -- what's shared but not this group.
        local function Elsewhere(root, group)
            return setmetatable({}, { __index = function(_, t)
                if t == root then return false end
                if shared[t] then return shared[t] ~= group end
                return own[t] == true
            end })
        end
        local found, groups = {}, {}
        for key, v in pairs(owner) do
            if type(v) == "table" and not skip[key] and type(rawget(v, 0)) ~= "userdata" then
                found[#found + 1] = { tostring(key), v }
            end
        end
        for t, group in pairs(shared) do
            local list = groups[group]
            if not list then
                list = {}
                groups[group] = list
                found[#found + 1] = { group .. ", shared", list, group }
            end
            list[#list + 1] = t
        end
        for _, f in ipairs(found) do
            local ok, _, words, count = pcall(Walk, f[2], Elsewhere(f[2], f[3]), false)
            f[4] = ok and count * 40 + words or 0
        end
        table.sort(found, function(a, b) return a[4] > b[4] end)
        local rows = {}
        for i = 1, math.min(limit, #found) do
            local f = found[i]
            local ok, kb = pcall(f[3] and WeighList or Weigh, f[2], Elsewhere(f[2], f[3]))
            if ok then rows[#rows + 1] = { f[1], kb } end
        end
        return rows
    end
    local function Tables()
        ns.Print("The largest things jsal.ui keeps, each copied and weighed (this takes a few seconds):")
        Most(Largest(ns, { db = true, char = true }, 14), 14)
        ns.Print("And of what's saved for your account:")
        Most(Largest(ns.db or {}, {}, 8), 8)
    end

    -- A growth in KB as a figure, or, below nothing, words: a clean-up inside the stretch freed
    -- more of the game's leftovers than jsal.ui added, so what it added can't be read from it.
    local function Grew(kb)
        if kb >= 0 then return MB(kb) end
        return "can't be told apart from the game's own clean-up this time"
    end
    -- The weighing runs in one frame: one of a tenth of a second or more is kept for /jsal perf.
    local function NoteWeighing(started)
        local took = debugprofilestop() - started
        if took >= 100 then NoteMeasured("weigh", took) end
    end

    ns.Command("mem", function()
        local started = debugprofilestop()
        if not mem.exact then
            ns.db.memNext = true
            Tables()
            NoteWeighing(started)
            ns.Print("For where the rest goes, type /reload, then /jsal mem again: the next start is measured part by part. It starts slower, that once, and /jsal perf shows it as jsal.ui's longest frame until you restart the game.")
            return
        end
        collectgarbage("collect")
        local now
        if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
            UpdateAddOnMemoryUsage()
            now = GetAddOnMemoryUsage(addonName)
        end
        ns.Print(("jsal.ui holds %s now, after a clean-up."):format(now and MB(now) or "an unknown amount"))
        -- Between one part's file and the next, with every file in between
        -- (its data, its helpers) counted to the later one. Clean-ups run
        -- while files are read, so these are rough.
        local files, last = {}, ns.memStarted or 0
        for _, mark in ipairs(mem.marks) do
            files[#files + 1] = { "up to " .. mark[1], mark[2] - last }
            last = mark[2]
        end
        files[#files + 1] = { "after the last part", (mem.files or last) - last }
        -- The files are read before the saved settings, so before a start knows it's measured:
        -- nothing clears the leftovers round this stretch, and the game's clean-ups run in it.
        local read = (mem.files or 0) - (ns.memStarted or 0)
        ns.Print(("Reading the files: %s. The most, by the part whose file ends each stretch:")
            :format(read >= 0 and ("about " .. MB(read) .. " (rough)") or Grew(read)))
        Most(files, 10)
        ns.Print(("Setting up once the settings exist: %s."):format(Grew((mem.setup or 0) - (mem.files or 0))))
        -- Cleared either side, so this goes below nothing only if the start let go of more than it kept.
        local kept = (mem.started or 0) - (mem.login or 0)
        ns.Print(("Starting at login: %s. The parts that kept the most:")
            :format(kept >= 0 and MB(kept) or "nothing kept overall, it let go of more than it made"))
        Most(mem.starts, 12)
        Tables()
        NoteWeighing(started)
    end)
end

-- What /jsal perf says, as numbers: the loading times, the slow moments (the 14 slowest by longest),
-- the addons' timings where the client keeps them (the 10 with the highest average; nil where it
-- doesn't), and what /jsal mem's own measuring cost when that's most of jsal.ui's longest (`which` is
-- "start" or "weigh"). /jsal perf prints from it and /jsal snap keeps it.
function ns.PerfReadings()
    local t = ns.timings or {}
    local out = { load = { files = t.files or 0, setup = t.setup or 0, login = t.login or 0 }, slow = {} }
    local rows = {}
    for label, s in pairs(slow) do rows[#rows + 1] = { label = label, count = s.count, worst = s.worst, average = s.total / s.count } end
    table.sort(rows, function(a, b) return a.worst > b.worst end)
    for i = 1, math.min(14, #rows) do out.slow[i] = rows[i] end
    local profiler = C_AddOnProfiler
    local metric = Enum and Enum.AddOnProfilerMetric
    if not (profiler and profiler.GetAddOnMetric and metric and metric.SessionAverageTime) then return out end
    local count = (C_AddOns and C_AddOns.GetNumAddOns or GetNumAddOns)()
    local addons = {}
    for i = 1, count do
        local name = (C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo)(i)
        if name and Compat.IsAddOnLoaded(name) then
            local ok, average = pcall(profiler.GetAddOnMetric, name, metric.SessionAverageTime)
            local _, peak = pcall(profiler.GetAddOnMetric, name, metric.PeakTime)
            local over = 0
            if metric.CountTimeOver1000Ms then
                local _, count = pcall(profiler.GetAddOnMetric, name, metric.CountTimeOver1000Ms)
                over = math.floor(tonumber(count) or 0)
            end
            if ok and average then addons[#addons + 1] = { name = name, average = average, peak = tonumber(peak) or 0, over = over } end
        end
    end
    table.sort(addons, function(a, b) return a.average > b.average end)
    out.addons = {}
    for i = 1, math.min(10, #addons) do out.addons[i] = addons[i] end
    -- The measuring, not play: only when it's most of the longest.
    local peak = Peak()
    local kept = peak and Measured(peak)
    if kept then
        local start, weigh = kept.start or 0, kept.weigh or 0
        if start >= weigh and start >= peak / 2 then
            out.mem = { which = "start", start = start, weigh = weigh, peak = peak }
        elseif weigh > start and weigh >= peak / 2 then
            out.mem = { which = "weigh", start = start, weigh = weigh, peak = peak }
        end
    end
    return out
end

-- /jsal perf: how long jsal.ui took to load, and, where the game keeps
-- addon timings, the addons that have cost the most.
ns.Command("perf", function()
    local r = ns.PerfReadings()
    ns.Print(("Loading took %.0f ms to read the files, %.0f ms to set up and %.0f ms to start at login.")
        :format(r.load.files, r.load.setup, r.load.login))
    if #r.slow == 0 then
        ns.Print("Nothing in jsal.ui has taken 10 ms or more since the last reload.")
    else
        ns.Print("jsal.ui's slow moments since the last reload, 10 ms or more, the slowest first:")
        for _, row in ipairs(r.slow) do
            print(("  %s: %d time%s, average %.0f ms, longest %.0f ms")
                :format(row.label, row.count, row.count == 1 and "" or "s", row.average, row.worst))
        end
    end
    if not r.addons then
        ns.Print("This client doesn't keep timings for each addon.")
        return
    end
    -- The longest is the game's own, kept from when the game started: a reload doesn't clear it.
    ns.Print("Average time each frame, and the longest single frame since the game was started (a reload doesn't clear it):")
    for _, row in ipairs(r.addons) do
        local over = row.over >= 1 and (", %d frame%s over a second"):format(row.over, row.over == 1 and "" or "s") or ""
        print(("  %s: %.3f ms average, %.1f ms longest%s"):format(row.name, row.average, row.peak, over))
    end
    local mem = r.mem
    if mem then
        local function Seconds(ms) return ms >= 1000 and ("%.1f s"):format(ms / 1000) or ("%.0f ms"):format(ms) end
        if mem.which == "start" then
            ns.Print(("jsal.ui's longest includes the measured start after /jsal mem (about %s, that once). Restart the game to clear it.")
                :format(Seconds(mem.start)))
        else
            ns.Print(("jsal.ui's longest includes /jsal mem weighing what jsal.ui keeps (about %s). Restart the game to clear it.")
                :format(Seconds(mem.weigh)))
        end
    end
end)

for _, page in ipairs({ "home", "games", "settings" }) do
    ns.Command(page, function() ns.Window.Open(page) end)
end
-- /jsal install opens the Install page in a version with a look to install;
-- in one without, it says so in a line instead of opening anything.
ns.Command("install", function()
    if ns.Installer and ns.Installer.HasProfile and ns.Installer.HasProfile() then
        ns.Window.Open("install")
    else
        ns.Print("jsal.ui has no look of its own to install. It works with whatever UI you use.")
    end
end)
-- /jsal guild opens the Games page, where the guild's day is.
ns.Command("guild", function() ns.Window.Open("games") end)

-- The game's addon menu by the minimap.
function jsalUI_OnCompartmentClick()
    ns.Window.Toggle()
end

function jsalUI_OnCompartmentEnter(_, button)
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    GameTooltip:SetText(ns.title)
    GameTooltip:AddLine("Click to open the dashboard.", 1, 1, 1)
    GameTooltip:Show()
end

function jsalUI_OnCompartmentLeave()
    GameTooltip:Hide()
end

-- An update that added files came in while the game was running: after the
-- /reload, say a restart is needed, in chat and across the screen.
ns.OnLogin(function()
    if not ns.needsRestart then return end
    Compat.After(4, function()
        ns.Print(("jsal.ui was updated to %s. Restart the game (exit and start it again, not just /reload) to finish: this update adds new files."):format(ns.codeVersion))
        if UIErrorsFrame then UIErrorsFrame:AddMessage("jsal.ui: restart the game to finish updating", 1, 0.82, 0) end
    end)
end)
