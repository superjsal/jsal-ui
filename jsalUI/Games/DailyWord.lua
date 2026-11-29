-- Daily Word: one five-letter word a day, the same for everyone, six tries.
-- A letter in the right spot turns green; a letter that's in the word but in
-- another spot turns yellow; a letter not in the word turns grey. The same
-- board plays the Guild Word, which can be five to eight letters long.
local _, ns = ...
-- Every script set here goes through jsal.ui's guard, once, where it's set (ns.Guard, Core.lua).
local Guard = ns.Guard or function(fn) return fn end
local Style, Compat, Games = ns.Style, ns.Compat, ns.Games

local DailyWord = ns.NewModule("dailyword", {
    title = "Daily Word",
    note = "One word a day, the same for everyone. /jsal word",
})
ns.DailyWord = DailyWord

local Data = ns.DailyWordData
local LENGTH, TRIES = 5, 6
local MAX_LENGTH = 8   -- the longest Guild Word

-- The answers are stored scrambled: each letter shifted by its place in the
-- list, undone here one word at a time.
local function Answer(day)
    local count = #Data.answers / LENGTH
    local i = (day - 1) % count + 1
    local letters = {}
    for pos = 1, LENGTH do
        local code = Data.answers:byte((i - 1) * LENGTH + pos) - 97
        local shift = (i * 7 + pos * 3) % 26
        letters[pos] = string.char((code - shift) % 26 + 97)
    end
    return table.concat(letters)
end

-- The five-letter words a guess may be, as a set: the guesses' list and every answer, a few
-- thousand words. Nothing reads the lists as the game loads. The set is made as the window opens
-- (WordsSoon), not in the first guess: WORDS_MS of a frame at most, a frame after the window is
-- drawn, and on over the next frames if the lists are long. A word asked about before it's made (the
-- window never opened, as when an officer sets a Guild Word) has the rest made in the asking. (The
-- longer Guild Word lists are never made into a set: IsLongWord.)
local words, making
local WORDS_MS = 6
-- Goes on making the set for `ms` milliseconds at most (to its end with none), and says whether
-- it's made. The time is looked at every 256 words.
local function MakeWords(ms)
    if words then return true end
    making = making or { set = {}, next = (Data.guesses or ""):gmatch("%a%a%a%a%a"), at = 0 }
    local m = making
    local count = #(Data.answers or "") / LENGTH
    local started, n = ms and debugprofilestop(), 0
    while m.next or m.at < count do
        local word = m.next and m.next()
        if word then
            m.set[word] = true
        elseif m.next then
            m.next = nil
        else
            m.at = m.at + 1
            m.set[Answer(m.at)] = true
        end
        n = n + 1
        if ms and n % 256 == 0 and debugprofilestop() - started >= ms then return false end
    end
    words, making = m.set, nil
    return true
end
local function IsWord(word)
    if not words then MakeWords() end
    return words[word] == true
end
-- Set as the window opens: the set made over the frames after, one timer at a time.
local wordsDue = false
local WordsStep
WordsStep = Guard(function()
    wordsDue = false
    if words then return end
    local started = debugprofilestop()
    local made = MakeWords(WORDS_MS)
    if ns.Timed then ns.Timed("Daily Word, its word list made ready", started) end
    if not made and Compat.After then
        wordsDue = true
        Compat.After(0, WordsStep)
    end
end)
local function WordsSoon()
    if words or wordsDue or not Compat.After then return end
    wordsDue = true
    Compat.After(0, WordsStep)
end

-- A longer Guild Word's guesses: each length's words are sorted and run
-- together, so a word is found by halving the list.
local function IsLongWord(word)
    local n = #word
    local list = Data.long and Data.long[n]
    if not list then return false end
    local lo, hi = 1, #list / n
    while lo <= hi do
        local mid = math.floor((lo + hi) / 2)
        local here = list:sub((mid - 1) * n + 1, mid * n)
        if here == word then return true end
        if here < word then lo = mid + 1 else hi = mid - 1 end
    end
    return false
end

-- Green first, then yellow, so a doubled letter is only marked as often as
-- the answer has it.
local function Score(guess, answer)
    local result, left = {}, {}
    for i = 1, #answer do
        local g, a = guess:sub(i, i), answer:sub(i, i)
        if g == a then
            result[i] = "right"
        else
            left[a] = (left[a] or 0) + 1
        end
    end
    for i = 1, #answer do
        if not result[i] then
            local g = guess:sub(i, i)
            if (left[g] or 0) > 0 then
                result[i] = "near"
                left[g] = left[g] - 1
            else
                result[i] = "miss"
            end
        end
    end
    return result
end

-- Today's game and the running record, saved for the whole account: a word
-- played on one character counts as played on all of them, so an alt can't
-- be used to see the word first.
local function Game()
    local today = Games.Today()
    local game = ns.db.word
    if type(game) ~= "table" or game.day ~= today then
        game = { day = today, guesses = {} }
        ns.db.word = game
    end
    return game
end

local function Stats()
    local stats = ns.db.wordStats
    if type(stats) ~= "table" then
        stats = { played = 0, won = 0, streak = 0, best = 0, dist = { 0, 0, 0, 0, 0, 0 } }
        ns.db.wordStats = stats
    end
    return stats
end

function DailyWord.DailyDone()
    local game = ns.db.word
    return type(game) == "table" and game.day == Games.Today() and game.finished or false
end

-- Today's day and score ("1" to "6", or "X"), once today's game is over.
function DailyWord.Result()
    if not DailyWord.DailyDone() then return nil end
    local game = ns.db.word
    return game.day, game.won and tostring(#game.guesses) or "X"
end

function DailyWord.Status()
    if not DailyWord.running then return "Off in Settings" end
    local game = Game()
    if game.finished then
        return game.won and ("Solved in " .. #game.guesses) or "Missed it"
    end
    if #game.guesses > 0 then
        return ("%d of %d tries used"):format(#game.guesses, TRIES)
    end
    return "Ready to play"
end

-- The average number of tries over every game solved, and how many games
-- that is; nil before the first win. Missed games aren't in the average.
function DailyWord.Average()
    local s = Stats()
    local tries, won = 0, 0
    for i, count in ipairs(s.dist or {}) do
        tries, won = tries + i * count, won + count
    end
    if won == 0 then return nil end
    return tries / won, won
end

-- Your record as numbers, each with a word for what it is: games played,
-- the share won, the average tries (once you've won one), the streak you're
-- on and your best. The window shows them in a row, where it was one
-- sentence of five numbers to pick through. Nil before the first game.
function DailyWord.Numbers()
    local s = Stats()
    if s.played == 0 then return nil end
    local average = DailyWord.Average()
    local list = {
        { tostring(s.played), "played" },
        { math.floor(s.won / s.played * 100 + 0.5) .. "%", "won" },
    }
    if average then list[#list + 1] = { ("%.1f"):format(average), "average" } end
    list[#list + 1] = { tostring(s.streak), "streak" }
    list[#list + 1] = { tostring(s.best), "best" }
    return list
end

-- How many of your games took each number of tries, one to six; and the
-- tries today's took, once it's solved.
function DailyWord.Tries()
    local day, score = DailyWord.Result()
    return Stats().dist or {}, day and tonumber(score) or nil
end

function DailyWord.Record()
    local s = Stats()
    if s.played == 0 then return "Daily Word: no games yet." end
    local average = DailyWord.Average()
    return ("Daily Word: %d played, %d%% won, %sstreak %d, best %d."):format(
        s.played, math.floor(s.won / s.played * 100 + 0.5),
        average and ("average %.1f tries, "):format(average) or "", s.streak, s.best)
end

local function Finish(game, won)
    game.finished, game.won = true, won
    -- A Guild Word game tells the guild its score; only Daily Word games
    -- count toward your record and streak.
    if game.guild then
        if ns.Guild and ns.Guild.WordResult then ns.Guild.WordResult(game.guild, won and #game.guesses or "X") end
        ns.Window.Refresh()
        return
    end
    local s = Stats()
    s.played = s.played + 1
    if won then
        s.won = s.won + 1
        s.dist[#game.guesses] = (s.dist[#game.guesses] or 0) + 1
        s.streak = (s.lastWon == game.day - 1) and s.streak + 1 or 1
        s.lastWon = game.day
        s.best = math.max(s.best, s.streak)
    else
        s.streak = 0
    end
    if ns.Guild then ns.Guild.Announce() end
    if ns.Flight then ns.Flight.Refresh() end
    ns.Window.Refresh()
end

-- What's shared to guild chat: the score alone, one line ("Daily Word 3/6"). The grid of
-- marks is hard to read as one line and a lot of chat as several; a guildmate's grid shows
-- on the Games page instead, from Marks below.
local function ShareLines(game)
    return { ("%s %s/6"):format(game.guild and "Guild Word" or "Daily Word", game.won and #game.guesses or "X") }
end
DailyWord.ShareLines = ShareLines

-- A finished game's grid without its letters, for guildmates: a row a guess, each tile
-- r (right), n (near) or x (miss), the rows joined by dots ("xnxxr.rnxrr.rrrrr").
local MARK = { right = "r", near = "n", miss = "x" }
local function Marks(game, answer)
    if type(game) ~= "table" or not game.finished or not answer then return "" end
    local rows = {}
    for i, guess in ipairs(game.guesses or {}) do
        local scored, row = Score(guess, answer), {}
        for c = 1, #answer do row[c] = MARK[scored[c]] or "x" end
        rows[i] = table.concat(row)
    end
    return table.concat(rows, ".")
end

-- Today's Daily Word grid, once it's finished.
function DailyWord.Marks()
    local game = ns.db.word
    if type(game) ~= "table" or game.day ~= Games.Today() then return "" end
    return Marks(game, Answer(game.day))
end

-- A Guild Word's grid, once this account has finished it. word: { id, answer }.
function DailyWord.GuildMarks(word)
    local game = ns.db.guildGame
    if not (word and type(game) == "table" and game.guild == word.id) then return "" end
    return Marks(game, word.answer)
end

-- The window plays either today's Daily Word or the guild's Guild Word: the
-- game in play, its answer, and its title.
local guildWord   -- { id, answer, setter } while a Guild Word is open

local function Current()
    if guildWord then
        local game = ns.db.guildGame
        if type(game) ~= "table" or game.guild ~= guildWord.id then
            game = { guild = guildWord.id, guesses = {} }
            ns.db.guildGame = game
        end
        return game, guildWord.answer, "Guild Word · set by " .. guildWord.setter
    end
    local game = Game()
    return game, Answer(game.day), "Today's word"
end

DailyWord.IsWord = function(word)
    if #word == LENGTH then return IsWord(word) end
    return IsLongWord(word)
end

-- The window.
local TILE, GAP, KEY_W, KEY_H, WIDE_KEY = 48, 6, 30, 38, 48
local WIDTH, HEIGHT = 360, 556
local KEY_ROWS = { "qwertyuiop", "asdfghjkl", "zxcvbnm" }
local TONES = {
    right = { "wordGreen", "white", "wordGreen" },
    near = { "wordYellow", "white", "wordYellow" },
    miss = { "wordGrey", "white", "wordGrey" },
}
-- On the keyboard, a letter that's out goes dark, so the letters still in
-- play stand out.
local KEY_TONES = {
    right = TONES.right,
    near = TONES.near,
    miss = { "titleBar", "muted", "line" },
}
local RANK = { miss = 1, near = 2, right = 3 }

local frame, input, message, keyboard, result, recordText, recordCells, shareButton
local tiles, keys = {}, {}
local current, notice = "", nil

local function PaintCell(cell, letter, tone, typed, tones)
    cell.letter:SetText(letter and letter:upper() or "")
    local colors = tone and (tones or TONES)[tone]
    if colors then
        cell.bg:SetColorTexture(Style.Color(colors[1]))
        cell.letter:SetTextColor(Style.Color(colors[2]))
        Style.SetBorder(cell.edges, colors[3])
    else
        cell.bg:SetColorTexture(Style.Color("well"))
        cell.letter:SetTextColor(Style.Color("text"))
        Style.SetBorder(cell.edges, typed and "muted" or "lineStrong")
    end
end

-- Lays the board out for a word of n letters: as many columns, the tiles
-- smaller when a long word wouldn't fit, the grid centred in its space.
local laidOut
local function Layout(n)
    if laidOut == n then return end
    laidOut = n
    local size = math.min(TILE, math.floor((WIDTH - 32 - (n - 1) * GAP) / n))
    local full = TRIES * TILE + (TRIES - 1) * GAP
    local top = 32 + 16 + (full - (TRIES * size + (TRIES - 1) * GAP)) / 2
    local left = (WIDTH - (n * size + (n - 1) * GAP)) / 2
    for row = 1, TRIES do
        for col = 1, MAX_LENGTH do
            local tile = tiles[row][col]
            tile:SetShown(col <= n)
            tile:SetSize(size, size)
            tile:ClearAllPoints()
            tile:SetPoint("TOPLEFT", left + (col - 1) * (size + GAP), -(top + (row - 1) * (size + GAP)))
            tile.letter:SetFont(Style.boldFont, size >= TILE and 22 or 18, "")
        end
    end
end

local function Paint()
    local game, answer, title = Current()
    frame.title:SetText(title)
    local n = #answer
    Layout(n)
    local keyTone = {}
    for row = 1, TRIES do
        local guess = game.guesses[row]
        local scored = guess and Score(guess, answer)
        local typing = not guess and not game.finished and row == #game.guesses + 1
        for col = 1, n do
            local letter = guess and guess:sub(col, col) or (typing and current:sub(col, col)) or ""
            if letter == "" then letter = nil end
            local tone = scored and scored[col]
            PaintCell(tiles[row][col], letter, tone, letter ~= nil)
            if tone and (not keyTone[letter] or RANK[tone] > RANK[keyTone[letter]]) then
                keyTone[letter] = tone
            end
        end
    end
    for letter, key in pairs(keys) do
        PaintCell(key, letter, keyTone[letter], false, KEY_TONES)
    end

    keyboard:SetShown(not game.finished)
    result:SetShown(game.finished)
    if game.finished then
        recordText:SetText(game.guild and "Your score is on Games, beside your guildmates'." or "")
        -- Your record: a number over a word each, centred under the board.
        local numbers = not game.guild and DailyWord.Numbers() or {}
        local cellW = (WIDTH - 32) / 5
        for i, cell in ipairs(recordCells) do
            local n = numbers[i]
            cell:SetShown(n ~= nil)
            if n then
                cell.n:SetText(n[1])
                cell.label:SetText(n[2])
                cell:ClearAllPoints()
                cell:SetPoint("TOPLEFT", result, "TOPLEFT", (WIDTH - #numbers * cellW) / 2 + (i - 1) * cellW, 0)
            end
        end
        local after = game.guild and "" or " New word at daily reset."
        if game.won then
            message:SetText(("Solved in %d.%s"):format(#game.guesses, game.guild and "" or after))
        else
            message:SetText(("The word was %s.%s"):format(answer:upper(), after))
        end
    else
        message:SetText(notice or "Type a word and hit Enter.")
    end
end

local function Say(text)
    notice = text
    Paint()
end

local function Submit()
    local game, answer = Current()
    if game.finished then return end
    if #current < #answer then return Say(("%d letters, please."):format(#answer)) end
    -- The answer itself always counts, even when an officer picked a word
    -- the lists don't have.
    local listed = current == answer or (#answer == LENGTH and IsWord(current)) or (#answer > LENGTH and IsLongWord(current))
    if not listed then return Say("That one isn't in the word list.") end
    local guess = current
    game.guesses[#game.guesses + 1] = guess
    current, notice = "", nil
    input:SetText("")
    if guess == answer then
        Finish(game, true)
    elseif #game.guesses >= TRIES then
        Finish(game, false)
    end
    Paint()
end

local function Cell(parent, width, height, size)
    local cell = CreateFrame("Button", nil, parent)
    cell:SetSize(width, height)
    cell.bg = Style.Fill(cell, "well")
    cell.edges = Style.Border(cell, "lineStrong")
    cell.letter = Style.Text(cell, size, "text", nil, true)
    cell.letter:SetPoint("CENTER")
    cell.letter:SetJustifyH("CENTER")
    cell.letter:SetJustifyV("MIDDLE")
    return cell
end

local function TypeKey(letter)
    if (Current()).finished then return end
    input:SetText(input:GetText() .. letter)
    input:SetFocus()
end

local function Build()
    frame = Style.Panel("jsalUIDailyWord", WIDTH, HEIGHT, "Daily Word")

    -- Tiles for the longest word; Layout places the ones a word needs.
    for row = 1, TRIES do
        tiles[row] = {}
        for col = 1, MAX_LENGTH do
            local tile = Cell(frame, TILE, TILE, 22)
            tile:EnableMouse(false)
            tiles[row][col] = tile
        end
    end
    Layout(LENGTH)

    local gridBottom = 32 + 16 + TRIES * TILE + (TRIES - 1) * GAP
    message = Style.Text(frame, 13, "text")
    message:SetPoint("TOP", 0, -(gridBottom + 12))
    message:SetWidth(WIDTH - 32)
    message:SetJustifyH("CENTER")

    keyboard = CreateFrame("Frame", nil, frame)
    keyboard:SetPoint("TOPLEFT", 0, -(gridBottom + 44))
    keyboard:SetPoint("BOTTOMRIGHT")
    for r, letters in ipairs(KEY_ROWS) do
        local count = #letters
        local rowWidth = count * KEY_W + (count - 1) * 4
        if r == 3 then rowWidth = rowWidth + 2 * (WIDE_KEY + 4) end
        local x = (WIDTH - rowWidth) / 2
        local y = -((r - 1) * (KEY_H + 6))
        if r == 3 then
            local enter = Cell(keyboard, WIDE_KEY, KEY_H, 11)
            enter.letter:SetText("ENTER")
            enter:SetPoint("TOPLEFT", x, y)
            enter:SetScript("OnClick", Guard(function() Submit(); input:SetFocus() end))
            x = x + WIDE_KEY + 4
        end
        for i = 1, count do
            local letter = letters:sub(i, i)
            local key = Cell(keyboard, KEY_W, KEY_H, 14)
            key:SetPoint("TOPLEFT", x, y)
            key:SetScript("OnClick", Guard(function() TypeKey(letter) end))
            keys[letter] = key
            x = x + KEY_W + 4
        end
        if r == 3 then
            local back = Cell(keyboard, WIDE_KEY, KEY_H, 11)
            back.letter:SetText("BACK")
            back:SetPoint("TOPLEFT", x, y)
            back:SetScript("OnClick", Guard(function()
                -- The last letter, whole: one typed in another alphabet is more than one byte.
                local typed = input:GetText()
                input:SetText(ns.CutLetters(typed, ns.Letters(typed) - 1))
                input:SetFocus()
            end))
        end
    end

    result = CreateFrame("Frame", nil, frame)
    result:SetPoint("TOPLEFT", 0, -(gridBottom + 44))
    result:SetPoint("BOTTOMRIGHT")
    recordText = Style.Text(result, 13, "muted")
    recordText:SetPoint("TOP")
    recordText:SetWidth(WIDTH - 32)
    recordText:SetJustifyH("CENTER")
    recordCells = {}
    for i = 1, 5 do
        local cell = CreateFrame("Frame", nil, result)
        cell:SetSize((WIDTH - 32) / 5, 38)
        cell.n = Style.Text(cell, 15, "text", nil, true)
        cell.n:SetPoint("TOP")
        cell.label = Style.Text(cell, 11, "muted")
        cell.label:SetPoint("TOP", 0, -21)
        recordCells[i] = cell
    end
    shareButton = Style.Button(result, "Share to guild", "primary", 150)
    shareButton:SetPoint("TOPRIGHT", result, "TOP", -4, -50)
    shareButton:SetScript("OnClick", Guard(function()
        if not IsInGuild() then return Say("Join a guild to share.") end
        for _, line in ipairs(ShareLines((Current()))) do Compat.SendChat(line, "GUILD") end
        shareButton:SetEnabled(false)
    end))
    local icons = Style.Button(result, "Play Icon Guess", "plain", 150)
    icons:SetPoint("TOPLEFT", result, "TOP", 4, -50)
    icons:SetScript("OnClick", Guard(function()
        frame:Hide()
        ns.IconGuess.Open()
    end))

    -- Typing goes to an invisible edit box, so the game keeps the keyboard
    -- only while this window is open and focused.
    input = CreateFrame("EditBox", nil, frame)
    input:SetFontObject(ChatFontNormal)
    input:SetAutoFocus(false)
    input:SetMaxLetters(MAX_LENGTH)
    input:SetSize(1, 1)
    input:SetPoint("TOPLEFT")
    input:SetAlpha(0)
    input:SetScript("OnTextChanged", Guard(function(self)
        local text = self:GetText()
        local _, answer = Current()
        local clean = (text:lower():gsub("[^a-z]", "")):sub(1, #answer)
        if clean ~= text then
            self:SetText(clean)
            return
        end
        if (Current()).finished then return end
        current, notice = clean, nil
        Paint()
    end))
    input:SetScript("OnEnterPressed", Guard(Submit))
    input:SetScript("OnEscapePressed", Guard(function() frame:Hide() end))

    frame:SetScript("OnShow", Guard(function() input:SetFocus() end))
    frame:SetScript("OnHide", Guard(function() input:ClearFocus() end))
    frame:SetScript("OnMouseDown", Guard(function() input:SetFocus() end))
end

local function Show(word)
    if not DailyWord.running then
        return ns.Print("Daily Word is turned off. /jsal settings turns it on.")
    end
    -- Not opened by itself after the fight: its box takes the keyboard as it opens, and would
    -- take the keys a player moves with as the fight ends.
    if Compat.InCombat() then
        return ns.Print("Daily Word can't open in combat. Try again after.")
    end
    if not frame then Build() end
    guildWord = word
    current, notice = "", nil
    input:SetText("")
    shareButton:SetEnabled(true)
    Paint()
    frame:Show()
    WordsSoon()
end

function DailyWord.Open() Show(nil) end

-- word: { id = the word's ID, answer = the word, setter = who set it }.
function DailyWord.OpenGuild(word) Show(word) end

-- Whether this account has finished a given Guild Word, and its score.
function DailyWord.GuildResult(id)
    local game = ns.db.guildGame
    if type(game) == "table" and game.guild == id and game.finished then
        return game.won and tostring(#game.guesses) or "X"
    end
end

function DailyWord:OnEnable()
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    events:SetScript("OnEvent", ns.Safe(self, function()
        -- At once, not faded: the fight's lockdown is about to start, and a fading window still had the
        -- keyboard for a moment of it.
        if frame then (frame.HideNow or frame.Hide)(frame) end
    end))
end

ns.Command("word", function() DailyWord.Open() end)
