-- Game recipes: what WoW: Forever's own profession window says each recipe
-- takes and makes. NeedRoll's profession pages (Data/Professions/*.lua) and
-- the rogue's poisons (Data/Poisons.lua) start from Classic 1.12's data,
-- with WoW: Forever's changes laid over it by the scraper, and the game can
-- still differ. Whatever the game says wins (Mike, 2026-12-07).
--
-- When the player opens a profession window (their own, or a list another
-- player linked: both are the game's own recipe data), every recipe it
-- lists is read a moment later: its materials (the "Basic" reagent slots,
-- the ones every craft takes; optional and finishing reagents aren't
-- NeedRoll's), the item it makes and how many, and the skill where it turns
-- gray. The game doesn't say at what skill a recipe is learned, or where it
-- turns yellow or green, so those stay NeedRoll's (see SkillWithGray).
-- Recipes are matched to NeedRoll's by spell ID, never by name, so it works
-- the same on every client's language.
--
-- What differs from NeedRoll's data is saved and shown at once, at login
-- and right after each read, everywhere a recipe's materials, product,
-- product count or skill colours are read (the recipe pages, the Shopping
-- List, the materials filter, "Have materials", the skill-up filters, the
-- Overview): this file puts the game's values on the data's recipe tables
-- themselves (see Showing the game's values) and keeps the shipped ones
-- aside, so anything comparing with NeedRoll's data (Core/TrainerShare.lua)
-- still compares with what it shipped. A recipe the game lists that NeedRoll
-- doesn't isn't added to any page: the game doesn't say at what skill it is
-- learned, which the pages sort by. It is saved for the data update, as are
-- the NeedRoll recipes the game's whole list doesn't have. The scraper's
-- `ingest` folds all of it into scraper/professions/game_recipes.json; the
-- professions build lays the game's values over every other source, and the
-- recipes only one side lists go in the Watcher data pull request's report
-- for Mike to check. Once NeedRoll's data says the same as a saved entry,
-- the entry is forgotten at the next read or login.
--
-- Nothing here is sent to other players, and none of the game calls below
-- is blocked in combat (the API docs mark none HasRestrictions), so a read
-- in combat is as fine as any other. No game window is opened or closed.
--
-- Saved in NeedRollDB.gameRecipes, with no player names:
--     recipes = { [spellID] = { list = "TAILORING" (the NeedRoll list it is on, or for one NeedRoll doesn't
--             list, the list of the profession whose window showed it),
--         build = <the game build>, at = <time()>,
--         Only what differs from NeedRoll's data, each left out when it says the same:
--         gray = <the skill where it turns gray>, item = <the item it makes>,
--         count = <how many one craft makes, at least>,
--         reagents = { { itemID = 2589, count = 2 }, ... } (the game's order),
--         For a recipe NeedRoll doesn't list, everything the game gave, and:
--         unlisted = true, name = "Bolt of Linen Cloth" (English clients only: the scraper files recipes
--             by their English names) } },
--     missing = { [list] = { build, at, spells = { <spell ID>, ... } (the NeedRoll recipes of that list the
--         game's whole list didn't have, in spell ID order) } }
local _, ns = ...

local GameRecipes = {}
ns.GameRecipes = GameRecipes

local Plain = ns.Plain

local READ_DELAY = 0.5    -- seconds after the window opens or its list changes: the events in a row read once
local READS_PER_OPEN = 3  -- reads tried while the list comes back empty (still arriving)
local RECIPES_MAX = 1500  -- saved recipes in all (NeedRoll lists about 2,300; a player reads a few professions)
local REAGENTS_MAX = 12   -- materials saved per recipe (Classic's recipes take at most 8)
local MISSING_MAX = 500   -- missing recipes saved per list (the longest, Blacksmithing, has about 300)

local clientBuild = tonumber((select(2, GetBuildInfo()))) -- the game build, saved with each read

-- NeedRoll's recipes -----------------------------------------------------------

local recipeBySpell -- spell ID -> { instance, encounter }: every profession's and class's recipe, built at first use
local listBySkillLine -- the game's skill line ID -> NeedRoll's list ID ("TAILORING", "POISONS")

local function BuildIndex()
    if recipeBySpell then return end
    recipeBySpell, listBySkillLine = {}, {}
    for _, category in ipairs({ "PROFESSION", "CLASS" }) do
        for _, instance in ipairs(ns.Data:List(category)) do
            local skillLineID = ns.Data:SkillLineID(instance)
            if skillLineID then listBySkillLine[skillLineID] = instance.id end
            for _, encounter in ipairs(instance.encounters) do
                if encounter.spellID then recipeBySpell[encounter.spellID] = { instance, encounter } end
            end
        end
    end
end

-- The NeedRoll list (an instance) and recipe (an encounter) of spell `spellID`, or nil when it lists none.
local function RecipeOf(spellID)
    BuildIndex()
    local found = recipeBySpell[spellID]
    if found then return found[1], found[2] end
end

-- What a recipe's page shows it making: its first loot entry, unless that is
-- the recipe item teaching it (an enchant makes no item).
local function MadeEntry(encounter)
    local made = encounter.loot and encounter.loot[1]
    if made and not made.recipe then return made end
end

-- What NeedRoll shipped for each recipe the game's values were put on:
-- { skill, reagents, item, count } (item and count nil for an enchant).
local shippedOf = setmetatable({}, { __mode = "k" })

local function ShippedValues(encounter)
    if shippedOf[encounter] then return shippedOf[encounter] end
    local made = MadeEntry(encounter)
    return { skill = encounter.skill, reagents = encounter.reagents, item = made and made.itemID,
        count = made and (made.count or 1) }
end

-- The skill colours NeedRoll shipped for `encounter` ({ orange, yellow,
-- green, gray }), whatever the game says: Core/TrainerShare.lua compares
-- trainers with the data as shipped.
function GameRecipes.ShippedSkill(encounter)
    return ShippedValues(encounter).skill
end

-- Comparing ----------------------------------------------------------------------

-- Each material's count by item ID, the same however the list is ordered.
local function CountsByItem(reagents)
    local counts = {}
    for _, reagent in ipairs(reagents or {}) do
        counts[reagent.itemID] = (counts[reagent.itemID] or 0) + reagent.count
    end
    return counts
end

local function IsSameReagents(reagents, otherReagents)
    local counts, otherCounts = CountsByItem(reagents), CountsByItem(otherReagents)
    for itemID, count in pairs(counts) do
        if otherCounts[itemID] ~= count then return false end
    end
    return ns.CountKeys(counts) == ns.CountKeys(otherCounts)
end

-- What the game's values `game` ({ gray, item, count, reagents }, any nil
-- when the game didn't give it) say that `shipped` (ShippedValues) doesn't,
-- as saved; nil when nothing differs. A count is compared only with an item:
-- NeedRoll has nowhere to put a count on an enchant.
local function Differences(game, shipped)
    local found = {}
    local shippedGray = shipped.skill and shipped.skill[4]
    if game.gray and shippedGray and game.gray ~= shippedGray then found.gray = game.gray end
    if game.reagents and not IsSameReagents(game.reagents, shipped.reagents) then found.reagents = game.reagents end
    if game.item and game.item ~= shipped.item then found.item = game.item end
    if game.item and game.count and game.count ~= shipped.count then found.count = game.count end
    if next(found) then return found end
end

-- A saved entry's values with the shipped ones filling in what it left out.
local function GameView(saved, shipped)
    return { gray = saved.gray or (shipped.skill and shipped.skill[4]), item = saved.item or shipped.item,
        count = saved.count or shipped.count, reagents = saved.reagents or shipped.reagents }
end

-- Showing the game's values --------------------------------------------------
-- The pages read a recipe's encounter table every time they draw, so the
-- game's values go on it: its reagents and skill tables are swapped for the
-- game's, and its product entry's item and count changed in place. The
-- shipped values are kept in shippedOf first, so a forgotten entry puts
-- them back.

-- NeedRoll's four skill colours with the game's gray. The others stay
-- NeedRoll's, but no colour may come after gray, so any above it moves down
-- to it. Without a gray or four colours to lay it over, the skill as it is.
local function SkillWithGray(skill, gray)
    if not (gray and skill and #skill >= 4) then return skill end
    return { math.min(skill[1], gray), math.min(skill[2], gray), math.min(skill[3], gray), gray }
end

-- Puts saved entry `saved` (nil: none) on `encounter`, or its shipped values
-- back. True when the item it makes changed, which lists built from what
-- recipes make need building again (ForgetMadeItems).
local function ShowGameValues(encounter, saved)
    local shipped = ShippedValues(encounter)
    shippedOf[encounter] = shipped
    local game = saved and GameView(saved, shipped) or shipped
    encounter.reagents = game.reagents
    encounter.skill = saved and SkillWithGray(shipped.skill, saved.gray) or shipped.skill
    -- The recipe page keeps the rows it built (UI/MainFrame.lua's ShowRecipePage).
    encounter.recipePage = nil
    local made = MadeEntry(encounter)
    if not (made and game.item) then return false end
    local itemChanged = made.itemID ~= game.item
    made.itemID = game.item
    made.count = (game.count or 1) > 1 and game.count or nil
    return itemChanged
end

-- What NeedRoll built once from the items recipes make: which recipe makes
-- an item, every profession item, the Wishlist's and Search's sources, and
-- the slot groups of the lists in `instances` ([instance] = true).
local function ForgetMadeItems(instances)
    ns.Data.crafted, ns.Data.professionItems = nil, nil
    ns.Wishlist:ForgetSources()
    ns.Search:Forget()
    for instance in pairs(instances) do ns.RecipeBand:Forget(instance) end
end

-- Puts the saved values of every recipe in `spellIDs` ([spellID] = true)
-- that NeedRoll lists on its page, or the shipped ones back.
local function ShowSaved(spellIDs)
    local saved, itemChangedIn = ns.db.gameRecipes.recipes, {}
    for spellID in pairs(spellIDs) do
        local instance, encounter = RecipeOf(spellID)
        if encounter and (saved[spellID] or shippedOf[encounter]) and ShowGameValues(encounter, saved[spellID]) then
            itemChangedIn[instance] = true
        end
    end
    if next(itemChangedIn) then ForgetMadeItems(itemChangedIn) end
end

-- Draws an open NeedRoll window again, with the values a read just put on
-- its recipes. In combat too: it is the same redraw a click on the window
-- makes, which NeedRoll allows in a fight.
local function RedrawNeedRoll()
    local ui = ns.UI
    if ui.frame and ui.frame:IsShown() then ui:Refresh() end
end

-- Saving -----------------------------------------------------------------------

-- A whole positive number the game gave, or nil.
local function PositiveNumber(value)
    value = Plain(value)
    if type(value) == "number" and value > 0 and value == math.floor(value) then return value end
end

-- Saves what the game said of recipe `read` ({ spellID, name, gray, item,
-- count, reagents }) that NeedRoll's data doesn't, or forgets what was saved
-- when the data says the same. `list` is the open window's NeedRoll list.
-- What the read didn't give (materials still arriving) keeps what was saved.
local function SaveRead(saved, read, list)
    local instance, encounter = RecipeOf(read.spellID)
    local entry
    if encounter then
        local kept = saved[read.spellID] or {}
        local game = { gray = read.gray or kept.gray, item = read.item or kept.item, count = read.count or kept.count,
            reagents = read.reagents or kept.reagents }
        entry = Differences(game, ShippedValues(encounter))
        if entry then entry.list = instance.id end
    else
        entry = { list = list, unlisted = true, name = ns.Trainers.SavedName(read.name), gray = read.gray,
            item = read.item, count = read.item and read.count, reagents = read.reagents }
    end
    if entry and not saved[read.spellID] and ns.CountKeys(saved) >= RECIPES_MAX then return end
    if entry then entry.build, entry.at = clientBuild, time() end
    saved[read.spellID] = entry
end

-- The NeedRoll recipes of list `list` that `listed` ([spellID] = true, the
-- game's whole list) doesn't have, in spell ID order.
local function MissingRecipes(list, listed)
    local missing = {}
    local instance = ns.Data:Get(list)
    for _, encounter in ipairs(instance and instance.encounters or {}) do
        if encounter.spellID and not listed[encounter.spellID] then missing[#missing + 1] = encounter.spellID end
    end
    table.sort(missing)
    while #missing > MISSING_MAX do table.remove(missing) end
    return missing
end

local function SaveMissing(list, listed)
    local missing = MissingRecipes(list, listed)
    ns.db.gameRecipes.missing[list] = #missing > 0 and { build = clientBuild, at = time(), spells = missing } or nil
end

-- Forgets what NeedRoll's data now says the same as (a data update brought
-- the game's values in), turns a saved unlisted recipe the data now lists
-- into what still differs, and drops missing recipes the data no longer
-- lists.
local function ForgetWhatTheDataSays()
    local saved = ns.db.gameRecipes.recipes
    for spellID, entry in pairs(saved) do
        local instance, encounter = RecipeOf(spellID)
        if encounter then
            local shipped = ShippedValues(encounter)
            local still = Differences(GameView(entry, shipped), shipped)
            if still then still.list, still.build, still.at = instance.id, entry.build, entry.at end
            saved[spellID] = still
        end
    end
    for list, report in pairs(ns.db.gameRecipes.missing) do
        local kept = {}
        for _, spellID in ipairs(report.spells or {}) do
            if RecipeOf(spellID) then kept[#kept + 1] = spellID end
        end
        report.spells = kept
        if #kept == 0 then ns.db.gameRecipes.missing[list] = nil end
    end
end

-- Reading ----------------------------------------------------------------------

-- The recipe's materials from its Basic reagent slots, each slot's first
-- item (a slot may take any of several; NeedRoll lists one), in the game's
-- order; nil when it gave none (still arriving: never saved as "none").
-- A currency the game takes has no place on NeedRoll's pages, so it's left out.
local function ReadReagents(schematic)
    local reagents = {}
    for _, slot in ipairs(Plain(schematic.reagentSlotSchematics) or {}) do
        local first = (Plain(slot.reagents) or {})[1]
        local itemID = first and PositiveNumber(first.itemID)
        local count = PositiveNumber(slot.quantityRequired)
        if Plain(slot.reagentType) == Enum.CraftingReagentType.Basic and itemID and count
            and #reagents < REAGENTS_MAX then
            reagents[#reagents + 1] = { itemID = itemID, count = count }
        end
    end
    if #reagents > 0 then return reagents end
end

-- Whether the game's recipe info is a craft NeedRoll could list: not a
-- placeholder, gathering, recrafting or salvaging entry.
local function IsCraft(info)
    return not (Plain(info.isDummyRecipe) or Plain(info.isGatheringRecipe) or Plain(info.isRecraft)
        or Plain(info.isSalvageRecipe))
end

-- One recipe as the game gives it: { spellID, name, gray, item, count,
-- reagents }, each nil when the game didn't give it; nil when it isn't a
-- craft. The fewest one craft makes is its count: what the Shopping List
-- can count on.
local function ReadRecipe(recipeID)
    local info = Plain(C_TradeSkillUI.GetRecipeInfo(recipeID))
    if type(info) ~= "table" or not IsCraft(info) then return nil end
    local schematic = Plain(C_TradeSkillUI.GetRecipeSchematic(recipeID, false))
    if type(schematic) ~= "table" then return nil end
    local name = Plain(info.name)
    return { spellID = recipeID, name = type(name) == "string" and name or nil,
        gray = PositiveNumber(info.maxTrivialLevel), item = PositiveNumber(schematic.outputItemID),
        count = PositiveNumber(schematic.quantityMin), reagents = ReadReagents(schematic) }
end

-- Whether the open window is the player's own profession: a list another
-- player linked, a guild's or an NPC's may leave out recipes the player's
-- would have, so only the player's own tells what the game doesn't list.
local function IsOwnList()
    return not (Plain(C_TradeSkillUI.IsTradeSkillLinked()) or Plain(C_TradeSkillUI.IsTradeSkillGuild())
        or Plain(C_TradeSkillUI.IsTradeSkillGuildMember()) or Plain(C_TradeSkillUI.IsNPCCrafting()))
end

-- The NeedRoll list of the open window's profession, or nil for one
-- NeedRoll has none of (or none known yet).
local function OpenList()
    local info = Plain(C_TradeSkillUI.GetBaseProfessionInfo())
    local skillLineID = type(info) == "table" and PositiveNumber(info.professionID)
    BuildIndex()
    return skillLineID and listBySkillLine[skillLineID]
end

-- Every recipe of the open window, learned or not (GetAllRecipeIDs, unlike
-- the window's own list, ignores its filters), as ReadRecipe reads them, and
-- [spellID] = true for every recipe ID the game listed.
local function ReadEveryRecipe()
    local reads, listed = {}, {}
    for _, recipeID in ipairs(Plain(C_TradeSkillUI.GetAllRecipeIDs()) or {}) do
        recipeID = PositiveNumber(recipeID)
        if recipeID then
            listed[recipeID] = true
            reads[#reads + 1] = ReadRecipe(recipeID)
        end
    end
    return reads, listed
end

local open -- while a profession window is open: { reads = <tries>, isDone, isWaiting }

-- Reads the open profession window, saves what differs and shows it.
local function ReadOpenProfession(state)
    state.isWaiting = false
    if state ~= open or state.isDone or not ns.db then return end
    -- The window's list is being swapped or isn't there yet: its next event comes when it is.
    if Plain(C_TradeSkillUI.IsDataSourceChanging()) or not Plain(C_TradeSkillUI.IsTradeSkillReady()) then return end
    local list = OpenList()
    if not list then return end
    state.reads = state.reads + 1
    state.isDone = state.reads >= READS_PER_OPEN
    local reads, listed = ReadEveryRecipe()
    if #reads == 0 then return end
    state.isDone = true
    local saved, readSpells = ns.db.gameRecipes.recipes, {}
    for _, read in ipairs(reads) do
        SaveRead(saved, read, list)
        readSpells[read.spellID] = true
    end
    if IsOwnList() then SaveMissing(list, listed) end
    ShowSaved(readSpells)
    RedrawNeedRoll()
end

-- A read a moment after the window's list events stop coming: opening a
-- window fires several in a row, and it is read once.
local function ScheduleRead()
    local state = open
    if not state or state.isDone or state.isWaiting then return end
    state.isWaiting = true
    C_Timer.After(READ_DELAY, function() ReadOpenProfession(state) end)
end

-- A window opening, or switching to another profession, starts a new read.
local function StartRead()
    open = { reads = 0 }
    ScheduleRead()
end

ns:On("TRADE_SKILL_SHOW", StartRead)
ns:On("TRADE_SKILL_DATA_SOURCE_CHANGED", StartRead)
ns:On("TRADE_SKILL_LIST_UPDATE", ScheduleRead)
ns:On("TRADE_SKILL_CLOSE", function() open = nil end)

-- NeedRoll's window isn't open yet at login, so nothing is drawn again.
ns:On("PLAYER_LOGIN", function()
    ForgetWhatTheDataSays()
    local spellIDs = {}
    for spellID in pairs(ns.db.gameRecipes.recipes) do spellIDs[spellID] = true end
    ShowSaved(spellIDs)
end)

--[==[@debug@
-- For the smoke tests: the login's work again, after a scenario changed what is saved.
GameRecipes.ForgetWhatTheDataSays = ForgetWhatTheDataSays
GameRecipes.ShowSaved = ShowSaved
--@end-debug@]==]
