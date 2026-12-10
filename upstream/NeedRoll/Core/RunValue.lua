-- Run value: what a dungeon or raid run was worth to the player, a part of the run tracker
-- (Core/Runs.lua). Mike asked for it (2026-12-02): the coin looted inside, the vendor price of
-- every item the player looted there and, with the Auctionator addon installed, those items'
-- auction house prices. This run (UI/RunPage.lua) and the run history (UI/RunHistory.lua) show
-- it, the run tracker's tooltip its total (UI/RunTracker.lua).
--
-- Saved on each run as run.value (the data shape is in Core/Runs.lua's header):
--   Items come from Core/Runs.lua's own reading of the loot lines (Runs:OnOwnLoot): only the
--   player's own "You receive loot" lines. The game writes one after a won roll ("You won"), so
--   a won item counts once, and the items it pushes into the bags (quest rewards, crafting) use
--   other lines and don't count. Every quality counts, grays included: vendor trash is most of
--   a run's vendor value. Each item keeps its sell price, quality and whether it binds on
--   pickup, read when it was looted, so the totals can be worked out again under either Value
--   counts choice.
--   Coin is read from the player's money, never from the chat line about it (whose words and
--   coin icons differ from client to client): each PLAYER_MONEY gain is compared with the money
--   before it. A gain counts as looted while the loot window is open (or just closed: the money
--   can come a moment after an autoloot window shuts), or when the game's money line
--   (CHAT_MSG_MONEY) comes within PAIR_WINDOW of it, in either order: a group's share of a
--   corpse's coin comes with that line and no loot window of the player's own. A quest reward
--   or a sale has neither, and losses never count. Only inside a run (Runs:RunHere).
-- Auctionator (a separate addon, all rights reserved) is read only through its public API
-- (Auctionator.API.v1) while a value is shown, so its prices are its current ones and are never
-- saved. It isn't a dependency: without it the auction figures don't show.
-- Settings: Run value (NeedRollDB.runValue, on unless false) records and shows all this; Value
-- counts (NeedRollDB.runValueScope) picks what counts: "all" (unset too), or "vendorOnly": coin,
-- Poor (gray) items and items that bind on pickup, leaving out what the player could still trade.
-- The choice applies as the totals are worked out, so switching it re-totals every saved run.
-- Nothing here is a protected call, so it all works in combat.
local _, ns = ...

local L = ns.L
local Runs = ns.Runs
local Plain = ns.Plain

local RunValue = {}
ns.RunValue = RunValue

local PAIR_WINDOW = 2 -- seconds between a money gain and the game's money line (or the loot window) that make it loot
local AUCTIONATOR_CALLER = "NeedRoll" -- the name Auctionator's API asks callers to give

-- Settings' Value counts choices as shown, by the saved value.
RunValue.SCOPE_NAMES = { all = L["Everything"], vendorOnly = L["Coin, junk and BoP"] }

-- Whether Settings' Run value is on (NeedRollDB.runValue, on unless the player turned it off).
-- Off, nothing new is recorded and the value lines hide. Recording needs Run tracking too: with it
-- off no run is going on (Runs:RunHere is nil) and no loot line is read.
function RunValue.IsOn()  -- called as RunValue:IsOn()
    return ns.db ~= nil and ns.db.runValue ~= false
end

-- Settings' Value counts: "all" or "vendorOnly".
function RunValue.Scope()  -- called as RunValue:Scope()
    return ns.db and ns.db.runValueScope == "vendorOnly" and "vendorOnly" or "all"
end

local function ValueOf(run)
    run.value = run.value or { coin = 0, items = {} }
    return run.value
end

-- Adds `count` of the item `entry` describes to `value`: to its entry with the same link, else as
-- a new entry.
local function AddItem(value, entry, count)
    for _, kept in ipairs(value.items) do
        if kept.link == entry.link then
            kept.count = kept.count + count
            return
        end
    end
    table.insert(value.items, { item = entry.item, link = entry.link, count = count, sell = entry.sell,
        quality = entry.quality, bop = entry.bop })
end

-- Items ----------------------------------------------------------------------------------
-- The player received `count` of an item in `run`: kept with its sell price, quality and binding,
-- read once the client has the item (its sell price is C_Item.GetItemInfo's 11th value).
local function NoteOwnLoot(run, itemID, link, count)
    if not RunValue:IsOn() then return end
    ns.Items:Load(itemID, function()
        local sellPrice = select(11, C_Item.GetItemInfo(itemID))
        local entry = { item = itemID, link = link, sell = tonumber(sellPrice) or 0,
            quality = ns.Items:Quality(itemID), bop = ns.Items.BindType(itemID) == Enum.ItemBind.OnAcquire or nil }
        AddItem(ValueOf(run), entry, count)
        Runs:NoteChange()
    end)
end

Runs:OnOwnLoot(NoteOwnLoot)

-- Coin ----------------------------------------------------------------------------------
local lastMoney              -- the player's money at the last look, in copper
local isLootWindowOpen = false
local lootWindowClosedAt     -- GetTime() as the loot window last closed
local unpairedGains = {}     -- { at, amount, isCounted }: money gains no money line has come for yet
local unpairedLines = {}     -- { at }: money lines no money gain has come for yet

local function DropStale(list, now)
    for i = #list, 1, -1 do
        if now - list[i].at > PAIR_WINDOW then table.remove(list, i) end
    end
end

local function IsLootWindowNear(now)
    return isLootWindowOpen or (lootWindowClosedAt ~= nil and now - lootWindowClosedAt <= PAIR_WINDOW)
end

local function IsRecording()
    return RunValue:IsOn() and Runs:RunHere() ~= nil
end

local function AddCoin(copper)
    local value = ValueOf(Runs:RunHere())
    value.coin = value.coin + copper
    Runs:NoteChange()
end

-- The money the player has now (nil when the game keeps it secret).
local function ReadMoney()
    return tonumber(Plain(GetMoney()))
end

local function OnMoneyChanged()
    local money = ReadMoney()
    if not money then return end
    local gain = lastMoney and money - lastMoney or 0
    lastMoney = money
    if gain <= 0 or not IsRecording() then return end
    local now = GetTime()
    DropStale(unpairedLines, now)
    if table.remove(unpairedLines, 1) then
        AddCoin(gain)
        return
    end
    local isLooted = IsLootWindowNear(now)
    table.insert(unpairedGains, { at = now, amount = gain, isCounted = isLooted })
    if isLooted then AddCoin(gain) end
end

-- The game's line about money the player got (looting it, or a share of a group member's loot).
-- Its text isn't read: only that it came, and when.
local function OnMoneyLine()
    if not IsRecording() then return end
    local now = GetTime()
    DropStale(unpairedGains, now)
    local gain = table.remove(unpairedGains, 1)
    if not gain then
        table.insert(unpairedLines, { at = now })
        return
    end
    if not gain.isCounted then AddCoin(gain.amount) end
end

ns:On("PLAYER_MONEY", OnMoneyChanged)
ns:On("CHAT_MSG_MONEY", OnMoneyLine)
ns:On("LOOT_READY", function() isLootWindowOpen = true end)
ns:On("LOOT_OPENED", function() isLootWindowOpen = true end)
ns:On("LOOT_CLOSED", function()
    isLootWindowOpen, lootWindowClosedAt = false, GetTime()
end)
-- A loading screen (into a run too): the money is read afresh, and nothing half-paired carries over.
ns:On("PLAYER_ENTERING_WORLD", function()
    lastMoney = ReadMoney()
    wipe(unpairedGains)
    wipe(unpairedLines)
end)

-- Splits and joins (Core/Runs.lua) --------------------------------------------------------
-- What `run`'s value holds now, so a later split can tell what came after: { coin, counts =
-- { [link] = count } }. Core/Runs.lua keeps one with each stay's marks (its stayStart).
function RunValue.Mark(_, run)  -- called as RunValue:Mark(run)
    local mark = { coin = 0, counts = {} }
    if not run.value then return mark end
    mark.coin = run.value.coin
    for _, entry in ipairs(run.value.items) do mark.counts[entry.link] = entry.count end
    return mark
end

local function IsEmpty(value)
    return value.coin == 0 and #value.items == 0
end

-- Moves what `from` gained since `mark` (RunValue.Mark; nil: everything) to the new run `to`, as
-- Core/Runs.lua moves a stay's kills and drops when the stay turned out to be another run.
function RunValue.MoveSince(_, from, to, mark)  -- called as RunValue:MoveSince(from, to, mark)
    local value = from.value
    if not value then return end
    mark = mark or { coin = 0, counts = {} }
    local moved = ValueOf(to)
    moved.coin = moved.coin + value.coin - mark.coin
    value.coin = mark.coin
    for i = #value.items, 1, -1 do
        local entry = value.items[i]
        local kept = mark.counts[entry.link] or 0
        if entry.count > kept then
            AddItem(moved, entry, entry.count - kept)
            entry.count = kept
        end
        if entry.count == 0 then table.remove(value.items, i) end
    end
    if IsEmpty(value) then from.value = nil end
    if IsEmpty(moved) then to.value = nil end
end

-- Adds `from`'s value to `into`'s, as Core/Runs.lua joins two runs a raid lockout showed are one.
function RunValue.Merge(_, into, from)  -- called as RunValue:Merge(into, from)
    if not from.value then return end
    local value = ValueOf(into)
    value.coin = value.coin + from.value.coin
    for _, entry in ipairs(from.value.items) do AddItem(value, entry, entry.count) end
end

Runs:AddPart(RunValue)

-- Totals ----------------------------------------------------------------------------------
-- Auctionator's public API, or nil while it isn't loaded (or doesn't look as expected).
local function AuctionatorAPI()
    local addon = _G.Auctionator
    local api = type(addon) == "table" and type(addon.API) == "table" and addon.API.v1
    return type(api) == "table" and api or nil
end

-- A price from Auctionator's `GetPrice` (called safely: another addon's error mustn't break the
-- page), or nil when it has none.
local function AskAuctionator(GetPrice, item)
    if type(GetPrice) ~= "function" then return nil end
    local isOk, price = pcall(GetPrice, AUCTIONATOR_CALLER, item)
    if isOk and type(price) == "number" and price > 0 then return price end
end

-- One of `entry`'s item at Auctionator's auction price, by its link, else by its item ID; nil
-- when Auctionator has no price for it.
local function AuctionPrice(api, entry)
    return AskAuctionator(api.GetAuctionPriceByItemLink, entry.link)
        or AskAuctionator(api.GetAuctionPriceByItemID, entry.item)
end

-- Whether `entry` counts under Settings' Value counts: everything, or junk and bind on pickup only.
local function IsCounted(entry, scope)
    if scope == "all" then return true end
    return entry.quality == Enum.ItemQuality.Poor or entry.bop == true
end

-- What `run` was worth, under Settings' Value counts, in copper: { coin, vendor (the items at
-- their sell price), auction (those Auctionator prices, at its price), total (the coin, and each
-- item at its auction price where Auctionator has one, else its sell price: never both), items
-- (how many different items count), priced (how many of them Auctionator prices), hasAuctionator
-- }. Nil while Run value is off or the run has nothing worth anything.
function RunValue.Totals(_, run)  -- called as RunValue:Totals(run)
    local value = run.value
    if not (value and RunValue:IsOn()) then return nil end
    local api, scope = AuctionatorAPI(), RunValue:Scope()
    local totals = { coin = value.coin, vendor = 0, auction = 0, total = value.coin, items = 0, priced = 0,
        hasAuctionator = api ~= nil }
    for _, entry in ipairs(value.items) do
        if IsCounted(entry, scope) then
            local atVendor = (entry.sell or 0) * entry.count
            local auctionEach = api and AuctionPrice(api, entry)
            totals.items, totals.vendor = totals.items + 1, totals.vendor + atVendor
            if auctionEach then
                totals.priced, totals.auction = totals.priced + 1, totals.auction + auctionEach * entry.count
            end
            totals.total = totals.total + (auctionEach and auctionEach * entry.count or atVendor)
        end
    end
    if totals.total <= 0 then return nil end
    return totals
end
