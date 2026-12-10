-- "Your runs": every run saved on the character (Core/Runs.lua). The All runs pill on a run's
-- report (UI/RunPage.lua) opens it across the tab's body, like the Settings page, with Back in
-- its strip; a right-click anywhere on it goes back too.
--   Left   the runs, newest first, under Today / Yesterday / Earlier: each its place, start,
--          length and bosses down, its drops, what the player won and what the run was worth.
--          Two dropdowns above them pick which: All / Dungeons / Raids, then every place of that
--          kind or one of them (those with a run saved, in the tabs' order, each with its count).
--          A dungeon's or raid's Overview opens it on that place (its Runs box, UI/Overview.lua).
--   Right  the picked run: its times, group and raid lockout, whether it was one copy all
--          along, what it was worth and the reputation it gained or lost (This run's value and
--          reputation lines), words picking which drops show
--          (All drops / Boss drops / BoEs), a track of the place's bosses in NeedRoll's order
--          (filled with the time each died, hollow when it didn't; a click on a killed one shows
--          only its drops, a second click or a right-click shows them all again), and its drops
--          in the order they fell, each opening into its rolls as bars, Need first.
-- It redraws when Core/Runs.lua says a run changed. Plain frames only, so it works in combat.
-- Its words are phrases (L) in TEXT, as UI/RunPage.lua's.
local _, ns = ...
local Theme = ns.Theme
local Size = Theme.size
local Runs = ns.Runs
local RunPage = ns.RunPage
local L = ns.L

local TEXT = {
    title = L["Your runs"],
    saved = L["%d saved"],
    all = L["All"],
    dungeons = L["Dungeons"],
    raids = L["Raids"],
    allPlaces = L["All places"],
    allDungeons = L["All dungeons"],
    allRaids = L["All raids"],
    today = RunPage.TEXT.today,
    yesterday = RunPage.TEXT.yesterday,
    earlier = L["Earlier"],
    youWon = L["you won %s"],
    youWonCount = L["you won %d"],
    resetByLeader = L["reset by the leader"],
    backTo = L["Back to %s"],
    back = L["Back"],
    fromTo = L["%s to %s"],
    lockout = L["Lockout %s"],
    notKilled = L["not killed"],
    othersPassed = L["%d others passed"],
    onePassed = L["1 other passed"],
    notOffered = L["%d not offered a roll"],
    noRuns = L["No runs saved yet. One starts when you enter a dungeon or raid."],
    noneHere = L["No runs of this kind saved."],
    noDrops = L["No drops recorded in this run."],
    givenNoRolls = L["given by the master looter, no rolls"],
    lootedNoRolls = L["looted with no roll"],
    allDrops = L["All drops"],
    bossDrops = L["Boss drops"],
    boes = L["BoEs"], -- items that bind on equip
    noMatch = L["No drops match."],
    noDropsFrom = L["No drops from %s."],
    showOnlyBoss = L["Click to show only its loot"],
    showEveryDrop = L["Click to show every drop"],
}
-- The kind dropdown's choices: `kind` is the tab whose places a choice keeps (nil: every run),
-- `every` the place dropdown's first entry under it.
local KINDS = {
    { label = TEXT.all, every = TEXT.allPlaces },
    { kind = "DUNGEON", label = TEXT.dungeons, every = TEXT.allDungeons },
    { kind = "RAID", label = TEXT.raids, every = TEXT.allRaids },
}
-- The words over a run's drops picking which show: every drop, those a boss dropped (not Other
-- drops), those that bind on equip.
local DROP_FILTERS = { TEXT.allDrops, TEXT.bossDrops, TEXT.boes }
-- A place NeedRoll doesn't list goes by what the game called it (GetInstanceInfo's type).
local KIND_OF_TYPE = { party = "DUNGEON", raid = "RAID" }

local STAR = RunPage.STAR

local LAYOUT = {
    LIST_WIDTH = Size.middlePane, -- 315: the run list, as wide as every tab's middle column
    PAD = Size.pad,               -- 14
    TITLE_Y = 14,
    FILTER_Y = 44,                -- the two dropdowns: the kind of place, then the place
    LIST_Y = 70,                  -- the run list's top
    DETAIL_TITLE_Y = 14,
    DETAIL_FACTS_Y = 40,
    DETAIL_STATUS_Y = 58,
    DETAIL_VALUE_Y = 76,          -- what the run was worth (RunPage.NewValueLine)
    DETAIL_REP_Y = 94,            -- the reputation it gained or lost (RunPage.NewReputationLine)
    DETAIL_FILTER_Y = 114,        -- the drop filter's words (DROP_FILTERS)
    DETAIL_BODY_Y = 140,
    STATUS_DOT = 7,
    SCROLL_ROOM = 8,
}
local ROW = {
    GROUP = 24,   -- Today, Yesterday, Earlier
    RUN = 56,     -- a run: its place, then two lines of facts
    TRACK = 52,   -- a line of the boss track
    DROP = 42,    -- a drop: its time, item and boss, winner, rolls counted
    ROLL = 18,    -- a roll's bar under an open drop
    NOTE = 20,
}
-- The dropdowns (Theme:MenuPill, 20 high) and their menus (Theme:Menu).
local DROPDOWN = {
    GAP = 6,            -- between the kind and the place dropdowns
    TEXT_RIGHT = 26,    -- the place dropdown's words stop this far in: the pill's 12 and its chevron's 14
    MENU_GAP = 4,       -- between a dropdown and its menu
    KIND_MENU = 180,    -- the menus' widths
    PLACE_MENU = 240,
}
local TRACK = {
    NODE = 12,
    MIN_SLOT = 72,
    LINE = 2,
    PICK_RING = 20,     -- the ring round the dot of the boss picked on the track
}
-- A filter word's button reaches this far left of its word (Theme:LabelToggle): the words are
-- placed that far right of it, in line with the header's text.
local WORD_PAD = 6
local DROP = {
    TIME = 46,           -- the time column
    ICON = 22,
    WINNER_AT = 0.55,    -- the winner's column, as a share of the row's width
    SUMMARY_AT = 0.74,   -- the rolls counted
    ROLL_NAME = 130,     -- a roll's name column, then its choice, then the bar
    ROLL_CHOICE = 70,
    ROLL_NUMBER = 44,    -- right of the bar: the number and the winner's star
}

-- The run list --------------------------------------------------------------------------
-- A run's place as NeedRoll lists it (Stratholme's halves as one), nil for a place it doesn't.
local function PlaceOf(run)
    return run.instance and ns.Data:Get(run.instance)
end

-- The tab a run's place is on, "DUNGEON" or "RAID": the category NeedRoll lists the place
-- under, else, for a place NeedRoll doesn't list, what the game called it (KIND_OF_TYPE).
local function KindOf(run)
    local place = PlaceOf(run)
    return place and place.category or KIND_OF_TYPE[run.type]
end

-- Whether the dropdowns keep `run`: `kind` nil for every kind, `placeID` nil for every place.
-- A place counts its runs as its Overview's Runs box does (Runs:IsIn).
local function IsKept(run, kind, placeID)
    if kind and KindOf(run) ~= kind then return false end
    return placeID == nil or Runs:IsIn(run, placeID)
end

-- The runs the dropdowns keep, newest first, under their day's heading, as list entries.
local function ListEntries(kind, placeID)
    local entries, runs, lastGroup = {}, Runs:List(), nil
    for i = #runs, 1, -1 do
        local run = runs[i]
        if IsKept(run, kind, placeID) then
            local day = RunPage.DayLabel(run.startedAt)
            local group = (day == TEXT.today or day == TEXT.yesterday) and day or TEXT.earlier
            if group ~= lastGroup then
                table.insert(entries, { kind = "group", text = group, height = ROW.GROUP })
                lastGroup = group
            end
            table.insert(entries, { kind = "run", run = run, height = ROW.RUN })
        end
    end
    return entries
end

-- What the player won in the run: the item's name when it is one, else how many.
local function WonText(run)
    local me = Runs:PlayerName()
    local won = {}
    for _, drop in ipairs(run.drops) do
        if me and drop.winner == me then table.insert(won, drop) end
    end
    if #won == 0 then return nil end
    if #won == 1 then return TEXT.youWon:format(RunPage.ItemName(won[1])) end
    return TEXT.youWonCount:format(#won)
end

local function StartText(run)
    local clock = RunPage.Clock(run.startedAt)
    local day = RunPage.DayLabel(run.startedAt)
    if day == TEXT.today or day == TEXT.yesterday then return clock end
    return day .. " " .. clock
end

local function NewListRow(view)
    local row = Theme:Row(view, ROW.RUN)
    row.name = Theme:Text(row, Theme.font.body)
    row.name:SetPoint("TOPLEFT", LAYOUT.PAD, -6)
    row.name:SetPoint("RIGHT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.facts = Theme:Text(row, Theme.font.small)
    row.facts:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
    row.facts:SetPoint("RIGHT", -6, 0)
    row.facts:SetJustifyH("LEFT")
    row.more = Theme:Text(row, Theme.font.small)
    row.more:SetPoint("TOPLEFT", row.facts, "BOTTOMLEFT", 0, -3)
    row.more:SetPoint("RIGHT", -6, 0)
    row.more:SetJustifyH("LEFT")
    row:SetScript("OnClick", function(self)
        if self.data.run then self.page:Pick(self.data.run) end
    end)
    return row
end

local function SetupListRow(row, entry)
    local isRun = entry.kind == "run"
    row:EnableMouse(isRun)
    row.facts:SetShown(isRun)
    row.more:SetShown(isRun)
    if not isRun then
        row:SetSelected(false)
        row.hover:Hide()
        row.name:SetFontObject(Theme.font.label)
        row.name:SetText(Theme:Label(entry.text))
        Theme:SetTextColor(row.name, Theme.color.heading)
        return
    end
    local run = entry.run
    row:SetSelected(row.page.picked == run)
    row.name:SetFontObject(Theme.font.body)
    row.name:SetText(RunPage.PlaceName(run))
    Theme:SetTextColor(row.name, row.page.picked == run and Theme.color.selectedText or Theme.color.text)
    row.facts:SetText(Theme:JoinDots(StartText(run), RunPage.Duration(run), RunPage.BossesText(run)))
    Theme:SetTextColor(row.facts, Theme.color.muted)
    local reset = run.closed == "reset" and TEXT.resetByLeader or nil
    row.more:SetText(Theme:JoinDots(RunPage.DropsText(#run.drops), WonText(run), RunPage.WorthText(run), reset))
    Theme:SetTextColor(row.more, Theme.color.muted)
end

-- The dropdowns --------------------------------------------------------------------------
-- How many runs each choice keeps: every run (all), by kind (kinds) and by place (places).
local function CountRuns()
    local counts = { all = 0, kinds = {}, places = {} }
    for _, run in ipairs(Runs:List()) do
        counts.all = counts.all + 1
        local kind, place = KindOf(run), PlaceOf(run)
        if kind then counts.kinds[kind] = (counts.kinds[kind] or 0) + 1 end
        if place then counts.places[place] = (counts.places[place] or 0) + 1 end
    end
    return counts
end

local function KindCount(counts, kind)
    return kind and (counts.kinds[kind] or 0) or counts.all
end

local function KindChoice(kind)
    for _, choice in ipairs(KINDS) do
        if choice.kind == kind then return choice end
    end
end

-- The place dropdown's places: those of `kind` (every kind for nil) with a run saved, and the
-- one picked (`pickedID`) even with none, in the order the Dungeons and Raids tabs list them.
local function PlaceChoices(counts, kind, pickedID)
    local places = {}
    for place in pairs(counts.places) do
        if not kind or place.category == kind then table.insert(places, place) end
    end
    local picked = pickedID and ns.Data:Get(pickedID)
    if picked and not counts.places[picked] then table.insert(places, picked) end
    ns.UI.SortPlaces(places)
    return places
end

-- A menu row: the choice picked in `heading`, its run count at the right; a click picks it.
local function AddChoice(menu, label, count, isPicked, onPick)
    local row = menu:AddRow(label, isPicked and Theme.color.heading or Theme.color.text, function()
        menu:Hide()
        onPick()
    end)
    row.count:SetText(count)
    Theme:SetTextColor(row.count, Theme.color.muted)
end

local function FillKindMenu(menu, page)
    menu:Begin()
    local counts = CountRuns()
    for _, choice in ipairs(KINDS) do
        AddChoice(menu, choice.label, KindCount(counts, choice.kind), choice.kind == page.kindFilter,
            function() page:SetKind(choice.kind) end)
    end
    menu:Finish()
end

-- "All dungeons" (or All raids, All places), a rule, then each place.
local function FillPlaceMenu(menu, page)
    menu:Begin()
    local counts, kind = CountRuns(), page.kindFilter
    AddChoice(menu, KindChoice(kind).every, KindCount(counts, kind), page.placeFilter == nil,
        function() page:SetPlace(nil) end)
    local places = PlaceChoices(counts, kind, page.placeFilter)
    if #places > 0 then menu:AddRule() end
    for _, place in ipairs(places) do
        AddChoice(menu, place.name, counts.places[place] or 0, place.id == page.placeFilter,
            function() page:SetPlace(place.id) end)
    end
    menu:Finish()
end

-- A dropdown on the list: a menu pill whose click opens or shuts its menu (pill.menu) under it,
-- `menuWidth` wide, filled by fill(menu, page) as it opens.
local function NewDropdown(page, list, menuWidth, fill)
    local pill = Theme:MenuPill(list)
    local menu = Theme:Menu(page, menuWidth)
    menu:SetPoint("TOPLEFT", pill, "BOTTOMLEFT", 0, -DROPDOWN.MENU_GAP)
    menu:SetClampedToScreen(true)
    menu.anchor = pill
    function menu:Fill() fill(self, page) end
    pill:SetScript("OnClick", function() menu:SetShown(not menu:IsShown()) end)
    pill.menu = menu
    return pill
end

-- The two dropdowns side by side: the kind's as wide as its widest choice, the place's taking the
-- rest of the row, its words cut short, so picking another choice moves nothing.
local function CreateDropdowns(page, list)
    page.kindPill = NewDropdown(page, list, DROPDOWN.KIND_MENU, FillKindMenu)
    page.kindPill:SetPoint("TOPLEFT", LAYOUT.PAD, -LAYOUT.FILTER_Y)
    page.placePill = NewDropdown(page, list, DROPDOWN.PLACE_MENU, FillPlaceMenu)
    page.placePill:SetPoint("TOPLEFT", page.kindPill, "TOPRIGHT", DROPDOWN.GAP, 0)
    page.placePill:SetPoint("TOPRIGHT", -LAYOUT.PAD, -LAYOUT.FILTER_Y)
    local words = page.placePill.text
    words:SetPoint("RIGHT", -DROPDOWN.TEXT_RIGHT, 0)
    words:SetJustifyH("LEFT")
    words:SetWordWrap(false)
    -- A menu left open would show again with the page.
    page:HookScript("OnHide", function()
        page.kindPill.menu:Hide()
        page.placePill.menu:Hide()
    end)
end

-- The dropdowns show the filters: the kind, then the place or the kind's All entry.
local function ShowFilters(page)
    local kindPill, choice = page.kindPill, KindChoice(page.kindFilter)
    local widest = 0
    for _, other in ipairs(KINDS) do
        kindPill:SetLabel(other.label)
        widest = math.max(widest, kindPill:GetWidth())
    end
    kindPill:SetLabel(choice.label)
    kindPill:SetWidth(widest)
    local place = page.placeFilter and ns.Data:Get(page.placeFilter)
    page.placePill.text:SetText(place and place.name or choice.every)
end

-- The boss track ------------------------------------------------------------------------
-- The track's entries (RunPage.TrackBosses): as many lines as its bosses need, each slot at
-- least TRACK.MIN_SLOT wide.
local function TrackEntries(run, width)
    local bosses = RunPage.TrackBosses(run)
    if #bosses == 0 then return {} end
    local perLine = math.max(1, math.floor(width / TRACK.MIN_SLOT))
    local slot = width / math.min(#bosses, perLine)
    local entries = {}
    for first = 1, #bosses, perLine do
        local line = {}
        for i = first, math.min(#bosses, first + perLine - 1) do table.insert(line, bosses[i]) end
        table.insert(entries, { kind = "track", bosses = line, slot = slot, height = ROW.TRACK })
    end
    return entries
end

-- The tooltip over a killed boss on the track: its name, then what a click does.
local function ShowNodeTip(hit)
    local isPicked = hit.row.page.pickedKill == hit.boss.kill
    GameTooltip:SetOwner(hit, "ANCHOR_RIGHT")
    GameTooltip:AddLine(hit.boss.name)
    local hint = Theme.tip.hint
    GameTooltip:AddLine(isPicked and TEXT.showEveryDrop or TEXT.showOnlyBoss, hint[1], hint[2], hint[3], true)
    GameTooltip:Show()
end

-- A killed boss's slot on the track (its dot, name and time) as one button: a click shows only
-- its drops, or every drop again when it is the one picked. A right-click is the page's
-- (RunPage.TakeBackClick). The hover wash lies on the row, under the dot and words.
local function NewNodeButton(row, node)
    local hit = CreateFrame("Button", nil, row)
    hit.row = row
    node.hover = Theme:Fill(row, Theme.color.hover)
    node.hover:ClearAllPoints()
    node.hover:SetAllPoints(hit)
    node.hover:Hide()
    hit:SetScript("OnClick", function(self) row.page:PickBoss(self.boss.kill) end)
    hit:SetScript("OnEnter", function(self)
        node.hover:Show()
        ShowNodeTip(self)
    end)
    hit:SetScript("OnLeave", function()
        node.hover:Hide()
        GameTooltip:Hide()
    end)
    return hit
end

local function NewNode(row)
    local node = {}
    node.dot = row:CreateTexture(nil, "ARTWORK", nil, 2)
    node.dot:SetColorTexture(1, 1, 1, 1)
    node.dot:SetSize(TRACK.NODE, TRACK.NODE)
    Theme:MaskRound(row, node.dot)
    node.ring = row:CreateTexture(nil, "ARTWORK", nil, 2)
    Theme:FitAtlas(node.ring, RunPage.RING_ATLAS, TRACK.NODE + 4)
    node.ring:SetDesaturated(true)
    node.ring:SetPoint("CENTER", node.dot)
    node.pickRing = row:CreateTexture(nil, "ARTWORK", nil, 2)
    Theme:FitAtlas(node.pickRing, RunPage.RING_ATLAS, TRACK.PICK_RING)
    node.pickRing:SetDesaturated(true)
    node.pickRing:SetPoint("CENTER", node.dot)
    node.line = row:CreateTexture(nil, "ARTWORK", nil, 1)
    node.line:SetColorTexture(1, 1, 1, 1)
    node.line:SetHeight(TRACK.LINE)
    node.name = Theme:Text(row, Theme.font.small)
    node.name:SetPoint("TOP", node.dot, "BOTTOM", 0, -4)
    node.time = Theme:Text(row, Theme.font.small)
    node.time:SetPoint("TOP", node.name, "BOTTOM", 0, -2)
    node.hit = NewNodeButton(row, node)
    node.parts = { node.dot, node.ring, node.pickRing, node.line, node.name, node.time, node.hit, node.hover }
    return node
end

local function HideNode(node)
    for _, part in ipairs(node.parts) do part:Hide() end
end

-- `isPicked`: the boss whose drops alone show, its name in `heading` and a ring round its dot.
local function ShowNode(node, boss, previous, slot, isPicked)
    local colors = Theme.color
    local isKilled = boss.at ~= nil
    node.dot:SetShown(isKilled)
    node.dot:SetVertexColor(unpack(colors.discRing))
    node.ring:SetShown(not isKilled)
    node.ring:SetVertexColor(colors.faint[1], colors.faint[2], colors.faint[3], 1)
    node.pickRing:SetShown(isPicked)
    node.pickRing:SetVertexColor(colors.heading[1], colors.heading[2], colors.heading[3], 1)
    node.name:SetWidth(slot - 4)
    node.name:SetText(boss.name)
    local nameColor = isPicked and colors.heading or isKilled and colors.text or colors.muted
    Theme:SetTextColor(node.name, nameColor)
    node.time:SetText(isKilled and RunPage.Clock(boss.at) or TEXT.notKilled)
    Theme:SetTextColor(node.time, isKilled and colors.complete or colors.faint)
    for _, part in ipairs({ node.name, node.time }) do part:Show() end
    node.line:SetShown(previous ~= nil)
    if not previous then return end
    node.line:ClearAllPoints()
    node.line:SetPoint("LEFT", previous.dot, "CENTER")
    node.line:SetPoint("RIGHT", node.dot, "CENTER")
    local lineColor = isKilled and previous.isKilled and colors.discRing or colors.line
    node.line:SetVertexColor(lineColor[1], lineColor[2], lineColor[3], lineColor[4] or 1)
end

-- A killed boss's button covers its whole slot, the line's height; a boss not killed has none.
-- Under the mouse as the track redraws (just clicked), it keeps its wash and its tooltip says
-- what the next click does.
local function ShowNodeButton(node, boss, row, left, slot)
    local hit = node.hit
    hit.boss = boss
    hit:SetShown(boss.kill ~= nil)
    hit:ClearAllPoints()
    hit:SetPoint("TOPLEFT", row, "TOPLEFT", left, 0)
    hit:SetSize(slot, ROW.TRACK)
    local isHovered = hit:IsShown() and hit:IsMouseOver()
    node.hover:SetShown(isHovered)
    if isHovered then ShowNodeTip(hit) end
end

local function SetupTrackRow(row, entry)
    row.nodes = row.nodes or {}
    local pickedKill, previous = row.page.pickedKill, nil
    for i, boss in ipairs(entry.bosses) do
        local node = row.nodes[i] or NewNode(row)
        row.nodes[i] = node
        node.dot:ClearAllPoints()
        node.dot:SetPoint("TOP", row, "TOPLEFT", (i - 0.5) * entry.slot, -4)
        ShowNode(node, boss, previous, entry.slot, pickedKill ~= nil and boss.kill == pickedKill)
        ShowNodeButton(node, boss, row, (i - 1) * entry.slot, entry.slot)
        node.isKilled = boss.at ~= nil
        previous = node
    end
    for i = #entry.bosses + 1, #row.nodes do HideNode(row.nodes[i]) end
end

local function HideTrack(row)
    for _, node in ipairs(row.nodes or {}) do HideNode(node) end
end

-- Drops and their rolls --------------------------------------------------------------
-- The winner's column: who got it and how; the master looter's and a loot with no roll say so.
-- An older run's drop has its counts (drop.choices) but no rolls but the winner's (Runs' ThinRun).
local function SummaryText(drop)
    local isUnrolled = drop.choices == nil and next(drop.rolls) == nil
    if isUnrolled and drop.how == "master" then return TEXT.givenNoRolls end
    if isUnrolled and drop.how == "noRoll" then return TEXT.lootedNoRolls end
    return RunPage.ChoiceSummary(Runs:ChoiceCounts(drop))
end

-- The open drop's roll lines: Need, Greed and Disenchant as bars by number, then how many
-- passed and how many weren't offered a roll.
local function RollEntries(drop)
    local entries, passed, notOffered = {}, 0, 0
    for _, roll in ipairs(RunPage.SortedRolls(drop)) do
        if roll.choice == "pass" then
            passed = passed + 1
        elseif roll.choice == "notOffered" then
            notOffered = notOffered + 1
        else
            table.insert(entries, { kind = "roll", roll = roll, drop = drop, height = ROW.ROLL })
        end
    end
    if passed > 0 then
        table.insert(entries, { kind = "note", height = ROW.ROLL,
            text = Theme:Plural(passed, TEXT.onePassed, TEXT.othersPassed) })
    end
    if notOffered > 0 then
        table.insert(entries, { kind = "note", height = ROW.ROLL, text = TEXT.notOffered:format(notOffered) })
    end
    return entries
end

-- Whether an item binds on equip. One the client hasn't loaded yet counts as not, and is asked
-- for once; the page redraws when it comes (page:RedrawSoon).
local function IsBindOnEquip(page, itemID)
    local bindType = ns.Items.BindType(itemID)
    if bindType then return bindType == Enum.ItemBind.OnEquip end
    if not page.askedBinds[itemID] then
        page.askedBinds[itemID] = true
        ns.Items:Load(itemID, function() page:RedrawSoon() end)
    end
    return false
end

-- Whether a drop shows under the filter words (page.dropFilter) and the boss picked on the
-- track (page.pickedKill). `kill` is the drop's boss's kill, nil for Other drops.
local function IsDropShown(page, drop, kill)
    if page.pickedKill and kill ~= page.pickedKill then return false end
    if page.dropFilter == TEXT.bossDrops then return kill ~= nil end
    if page.dropFilter == TEXT.boes then return IsBindOnEquip(page, drop.item) end
    return true
end

-- The note where no drop shows: the run has none, the picked boss dropped none, or the filter
-- words leave none.
local function NoDropsText(page, run)
    if #run.drops == 0 then return TEXT.noDrops end
    if page.pickedKill and page.dropFilter == TEXT.allDrops then
        return TEXT.noDropsFrom:format(RunPage.BossName(run, page.pickedKill))
    end
    return TEXT.noMatch
end

-- The boss track first, always, then the drops that show, each open one's rolls under it.
local function DetailEntries(page, run, width)
    local entries = TrackEntries(run, width)
    local byKill = {}
    for _, kill in ipairs(run.kills) do byKill[kill] = RunPage.BossName(run, kill) end
    local shown = 0
    for _, drop in ipairs(run.drops) do
        local kill = drop.kill and run.kills[drop.kill]
        if IsDropShown(page, drop, kill) then
            shown = shown + 1
            table.insert(entries, { kind = "drop", drop = drop, run = run, height = ROW.DROP,
                bossName = kill and byKill[kill] or RunPage.TEXT.otherDrops })
            if page.expanded[drop] then
                for _, rollEntry in ipairs(RollEntries(drop)) do
                    rollEntry.run = run
                    table.insert(entries, rollEntry)
                end
            end
        end
    end
    if shown == 0 then table.insert(entries, { kind = "note", text = NoDropsText(page, run), height = ROW.NOTE }) end
    return entries
end

local function NewDetailRow(view)
    local row = CreateFrame("Button", nil, view)
    row.time = Theme:Text(row, Theme.font.small)
    row.time:SetPoint("TOPLEFT", 0, -6)
    row.item = RunPage.NewItemButton(row, Theme.font.body, DROP.ICON)
    row.item:SetPoint("TOPLEFT", DROP.TIME, -2)
    row.boss = Theme:Text(row, Theme.font.small)
    row.boss:SetPoint("TOPLEFT", DROP.TIME + DROP.ICON + 6, -24)
    row.boss:SetJustifyH("LEFT")
    row.winner = Theme:Text(row, Theme.font.body)
    row.winner:SetJustifyH("LEFT")
    row.how = Theme:Text(row, Theme.font.small)
    row.how:SetJustifyH("LEFT")
    row.summary = Theme:Text(row, Theme.font.small)
    row.summary:SetJustifyH("LEFT")
    row.arrow = Theme:Arrow(row, true)
    row.arrow:SetPoint("RIGHT", -4, 0)
    row.line = Theme:Edge(row, "BOTTOM")
    -- A roll's bar: its name, its choice, the bar over its track, the number and the winner's star.
    row.barTrack = row:CreateTexture(nil, "ARTWORK", nil, 1)
    row.barTrack:SetHeight(6)
    row.barFill = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row.barFill:SetHeight(6)
    row.barFill:SetPoint("LEFT", row.barTrack, "LEFT")
    row.note = Theme:Text(row, Theme.font.small)
    row.note:SetJustifyH("LEFT")
    -- An older run keeps no one's rolls but the winner's (Runs' ThinRun): its drops don't open.
    row:SetScript("OnClick", function(self)
        if self.data.kind == "drop" and not self.data.run.thinned then self.page:Toggle(self.data.drop) end
    end)
    return row
end

local function ResetDetailRow(row)
    for _, part in ipairs({ row.time, row.item, row.boss, row.winner, row.how, row.summary, row.arrow, row.line,
        row.barTrack, row.barFill, row.note }) do
        part:Hide()
    end
    row.note:ClearAllPoints()
    row.winner:ClearAllPoints()
    row.how:ClearAllPoints()
    row.summary:ClearAllPoints()
    HideTrack(row)
    row:EnableMouse(false)
end

local function SetupDropRow(row, entry)
    local drop, run, width = entry.drop, entry.run, row:GetWidth()
    row:EnableMouse(true)
    row.time:SetText(RunPage.Clock(drop.at))
    Theme:SetTextColor(row.time, Theme.color.muted)
    local winnerX, summaryX = math.floor(width * DROP.WINNER_AT), math.floor(width * DROP.SUMMARY_AT)
    row.item:SetWidth(winnerX - DROP.TIME - 8)
    RunPage.ShowItem(row.item, drop)
    row.boss:SetWidth(winnerX - DROP.TIME - DROP.ICON - 14)
    row.boss:SetText(entry.bossName)
    Theme:SetTextColor(row.boss, Theme.color.muted)
    row.winner:SetPoint("TOPLEFT", winnerX, -6)
    row.winner:SetWidth(summaryX - winnerX - 8)
    row.winner:SetText(drop.winner and RunPage.NameText(run, drop.winner) or RunPage.HowText(drop) or
        RunPage.TEXT.notSettled)
    Theme:SetTextColor(row.winner, Theme.color.text)
    row.how:SetPoint("TOPLEFT", winnerX, -24)
    row.how:SetWidth(summaryX - winnerX - 8)
    row.how:SetText(drop.winner and RunPage.HowText(drop) or "")
    Theme:SetTextColor(row.how, Theme.color.muted)
    row.summary:SetPoint("LEFT", summaryX, 0)
    row.summary:SetPoint("RIGHT", row.arrow, "LEFT", -6, 0)
    row.summary:SetText(SummaryText(drop))
    Theme:SetTextColor(row.summary, Theme.color.muted)
    row.arrow:SetOpen(row.page.expanded[drop] == true)
    for _, part in ipairs({ row.time, row.item, row.boss, row.winner, row.how, row.summary, row.line }) do
        part:Show()
    end
    row.arrow:SetShown(not run.thinned)
end

local function SetupRollRow(row, entry)
    local roll, width = entry.roll, row:GetWidth()
    local left = DROP.TIME + DROP.ICON + 6
    row.winner:SetPoint("LEFT", left, 0)
    row.winner:SetWidth(DROP.ROLL_NAME - 6)
    row.winner:SetText(RunPage.NameText(entry.run, roll.name))
    row.winner:Show()
    row.how:SetPoint("LEFT", left + DROP.ROLL_NAME, 0)
    row.how:SetText(RunPage.CHOICE_WORDS[roll.choice])
    Theme:SetTextColor(row.how, RunPage.ChoiceColor(roll.choice))
    row.how:Show()
    local barLeft = left + DROP.ROLL_NAME + DROP.ROLL_CHOICE
    local barWidth = math.max(10, width - barLeft - DROP.ROLL_NUMBER)
    row.barTrack:ClearAllPoints()
    row.barTrack:SetPoint("LEFT", barLeft, 0)
    row.barTrack:SetWidth(barWidth)
    row.barTrack:SetColorTexture(unpack(Theme.color.line))
    local color = RunPage.ChoiceColor(roll.choice)
    row.barFill:SetColorTexture(color[1], color[2], color[3], 1)
    row.barFill:SetWidth(math.max(2, barWidth * math.min(100, roll.roll or 0) / 100))
    row.barTrack:Show()
    row.barFill:SetShown((roll.roll or 0) > 0)
    local isWinner = entry.drop.winner == roll.name
    row.summary:SetPoint("LEFT", row.barTrack, "RIGHT", 8, 0)
    row.summary:SetText((roll.roll and tostring(roll.roll) or "") .. (isWinner and (" " .. STAR) or ""))
    Theme:SetTextColor(row.summary, Theme.color.text)
    row.summary:Show()
end

local function SetupNoteRow(row, entry)
    row.note:SetPoint("LEFT", DROP.TIME + DROP.ICON + 6, 0)
    row.note:SetPoint("RIGHT")
    row.note:SetText(entry.text)
    Theme:SetTextColor(row.note, Theme.color.muted)
    row.note:Show()
end

local SETUP_DETAIL = { track = SetupTrackRow, drop = SetupDropRow, roll = SetupRollRow, note = SetupNoteRow }

local function SetupDetailRow(row, entry)
    ResetDetailRow(row)
    SETUP_DETAIL[entry.kind](row, entry)
end

-- The page --------------------------------------------------------------------------------
local function TextAt(parent, font, x, y)
    local text = Theme:Text(parent, font)
    text:SetPoint("TOPLEFT", x, -y)
    text:SetJustifyH("LEFT")
    return text
end

local function CreateList(page)
    local list = CreateFrame("Frame", nil, page)
    list:SetPoint("TOPLEFT")
    list:SetPoint("BOTTOMLEFT")
    list:SetWidth(LAYOUT.LIST_WIDTH)
    Theme:Edge(list, "RIGHT")
    page.title = TextAt(list, Theme.font.heading, LAYOUT.PAD, LAYOUT.TITLE_Y)
    page.title:SetText(TEXT.title)
    page.count = Theme:Text(list, Theme.font.small)
    page.count:SetPoint("TOPRIGHT", -LAYOUT.PAD, -LAYOUT.TITLE_Y - 4)
    Theme:SetTextColor(page.count, Theme.color.muted)
    CreateDropdowns(page, list)
    page.runList = Theme:ScrollColumn(list, function(view)
        local row = NewListRow(view)
        row.page = page
        return row
    end, SetupListRow)
    page.runList:SetPoint("TOPLEFT", 0, -LAYOUT.LIST_Y)
    page.runList:SetPoint("BOTTOMRIGHT", -2, 0)
    page.listEmpty = TextAt(list, Theme.font.body, LAYOUT.PAD, LAYOUT.LIST_Y)
    page.listEmpty:SetPoint("RIGHT", -LAYOUT.PAD, 0)
    page.listEmpty:SetWordWrap(true)
    Theme:SetTextColor(page.listEmpty, Theme.color.muted)
    page.list = list
end

local function CreateDetail(page)
    local detail = CreateFrame("Frame", nil, page)
    detail:SetPoint("TOPLEFT", page.list, "TOPRIGHT", LAYOUT.PAD, 0)
    detail:SetPoint("BOTTOMRIGHT", -LAYOUT.PAD, 0)
    page.runTitle = TextAt(detail, Theme.font.heading, 0, LAYOUT.DETAIL_TITLE_Y)
    page.runTitle:SetPoint("RIGHT")
    page.facts = TextAt(detail, Theme.font.small, 0, LAYOUT.DETAIL_FACTS_Y)
    page.facts:SetPoint("RIGHT")
    page.status = TextAt(detail, Theme.font.small, LAYOUT.STATUS_DOT + 6, LAYOUT.DETAIL_STATUS_Y)
    page.status:SetPoint("RIGHT")
    page.statusDot = detail:CreateTexture(nil, "ARTWORK")
    page.statusDot:SetColorTexture(1, 1, 1, 1)
    page.statusDot:SetSize(LAYOUT.STATUS_DOT, LAYOUT.STATUS_DOT)
    page.statusDot:SetPoint("RIGHT", page.status, "LEFT", -6, 0)
    Theme:MaskRound(detail, page.statusDot)
    page.value = RunPage.NewValueLine(detail)
    page.value:SetPoint("TOPLEFT", 0, -LAYOUT.DETAIL_VALUE_Y)
    page.value:SetPoint("RIGHT")
    page.reputation = RunPage.NewReputationLine(detail)
    page.reputation:SetPoint("TOPLEFT", 0, -LAYOUT.DETAIL_REP_Y)
    page.reputation:SetPoint("RIGHT")
    page.dropFilterBar = Theme:LabelToggle(detail, DROP_FILTERS, function(name) page:SetDropFilter(name) end)
    -- The bar is only an anchor at the last word's right edge; its words run left from there.
    page.dropFilterBar:SetPoint("TOPRIGHT", detail, "TOPLEFT", page.dropFilterBar:ContentWidth() - WORD_PAD,
        -LAYOUT.DETAIL_FILTER_Y)
    page.detailList = Theme:ScrollColumn(detail, function(view)
        local row = NewDetailRow(view)
        row.page = page
        return row
    end, SetupDetailRow)
    page.detailList:SetPoint("TOPLEFT", 0, -LAYOUT.DETAIL_BODY_Y)
    page.detailList:SetPoint("BOTTOMRIGHT", LAYOUT.SCROLL_ROOM, 0)
    page.detail = detail
end

-- The picked run's header: where and when, its group and lockout, whether it was one copy, what
-- it was worth, the reputation it gained or lost.
local function ShowRunHeader(page, run)
    page.runTitle:SetText(Theme:JoinDots(RunPage.PlaceName(run), RunPage.DayLabel(run.startedAt)))
    local times = TEXT.fromTo:format(RunPage.Clock(run.startedAt), RunPage.Clock(RunPage.EndOf(run)))
    local lockout = run.lockoutID and TEXT.lockout:format(tostring(run.lockoutID)) or nil
    page.facts:SetText(Theme:JoinDots(times, RunPage.Duration(run), RunPage.PlayersText(run), RunPage.BossesText(run),
        lockout))
    Theme:SetTextColor(page.facts, Theme.color.muted)
    local status, dotColor = RunPage.CopyStatus(run)
    page.status:SetText(status)
    Theme:SetTextColor(page.status, Theme.color.text)
    page.statusDot:SetVertexColor(dotColor[1], dotColor[2], dotColor[3], 1)
    RunPage.ShowValueLine(page.value, run)
    RunPage.ShowReputationLine(page.reputation, run)
end

-- The run the page shows: the one picked while the dropdowns keep it, else the newest kept.
local function PickedRun(page, entries)
    local first
    for _, entry in ipairs(entries) do
        if entry.run and entry.run == page.picked then return page.picked end
        first = first or entry.run
    end
    return first
end

local function CreatePage(parent)
    local page = CreateFrame("Frame", nil, parent)
    page.kindFilter, page.placeFilter = nil, nil  -- the dropdowns' picks: every kind, every place
    page.dropFilter = TEXT.allDrops  -- the drops' filter words' pick, kept from run to run
    page.pickedKill = nil            -- the boss picked on the track (its kill): only its drops show
    page.askedBinds = {}             -- item IDs asked of the game for the BoEs filter
    page.expanded = setmetatable({}, { __mode = "k" })
    CreateList(page)
    CreateDetail(page)

    -- Draws the list and the picked run; `keep` holds both where they were scrolled to.
    function page:Refresh(keep)
        local entries = ListEntries(self.kindFilter, self.placeFilter)
        local saved = #Runs:List()
        self.count:SetText(TEXT.saved:format(saved))
        ShowFilters(self)
        self.picked = PickedRun(self, entries)
        self.runList:SetShown(#entries > 0)
        self.runList:SetData(entries, keep)
        self.listEmpty:SetShown(#entries == 0)
        self.listEmpty:SetText(saved == 0 and TEXT.noRuns or TEXT.noneHere)
        local run = self.picked
        self.detail:SetShown(run ~= nil)
        if not run then return end
        -- A boss picked on another run's track isn't one of this run's kills.
        if self.pickedKill and not tContains(run.kills, self.pickedKill) then self.pickedKill = nil end
        ShowRunHeader(self, run)
        self.dropFilterBar:SetActive(self.dropFilter)
        local width = self.detail:GetWidth() - LAYOUT.SCROLL_ROOM
        self.detailList:SetData(DetailEntries(self, run, width), keep and self.shownRun == run)
        self.shownRun = run
    end

    function page:Pick(run)
        self.picked = run
        self:Refresh(true)
    end

    -- Picks the kind of place the list keeps (nil: every run); the place goes back to All.
    function page:SetKind(kind)
        self.kindFilter, self.placeFilter = kind, nil
        self:Refresh()
    end

    -- Picks the place the list keeps (NeedRoll's instance ID; nil: every place of the kind).
    function page:SetPlace(placeID)
        self.placeFilter = placeID
        self:Refresh()
    end

    -- Picks which drops show by the filter words (one of DROP_FILTERS).
    function page:SetDropFilter(name)
        self.dropFilter = name
        self:Refresh(true)
    end

    -- Shows only the drops of the boss of `kill` (a kill in the shown run), or all of them again
    -- when it is the one picked.
    function page:PickBoss(kill)
        self.pickedKill = self.pickedKill ~= kill and kill or nil
        self:Refresh(true)
    end

    -- Lets go of the boss picked on the track; returns whether one was.
    function page:ClearBossPick()
        if not self.pickedKill then return false end
        self.pickedKill = nil
        self:Refresh(true)
        return true
    end

    -- Redraws once items asked of the game have come, one redraw for all that come together.
    function page:RedrawSoon()
        if self.isRedrawDue then return end
        self.isRedrawDue = true
        C_Timer.After(0, function()
            self.isRedrawDue = nil
            if self:IsVisible() then self:Refresh(true) end
        end)
    end

    -- Opens or shuts a drop's rolls.
    function page:Toggle(drop)
        self.expanded[drop] = not self.expanded[drop] or nil
        self:Refresh(true)
    end

    page:SetScript("OnSizeChanged", function(self)
        if self:IsVisible() then self:Refresh(true) end
    end)
    -- A boss picked holds while the page shows: opened again, it shows every drop.
    page:HookScript("OnHide", function(self) self.pickedKill = nil end)
    return page
end

-- Over the tab ------------------------------------------------------------------------------
local function CloseHistory()
    ns.UI.runsOpen = false
    ns.UI:Refresh()
end

local function BuildHistory(UI)
    if UI.runsPage then return end
    UI.runsPage = CreatePage(UI.body)
    UI.runsHost = UI.CreateBackedHost(CloseHistory, UI.runsPage)
end

-- The words on Back: the page the history lies over.
local function BackLabel(UI)
    local state = UI.state
    local encounter, instance = state.encounter, state.instance
    local under = encounter and encounter.runPage and RunPage.TEXT.thisRun or instance and instance.name
    return under and TEXT.backTo:format(under) or TEXT.back
end

-- What the history was opened on (RunPage.OpenHistory, RunPage.OpenPlaceHistory), once: a place
-- sets the dropdowns to it with its newest run picked; a run is picked, and the dropdowns go back
-- to All where those picked last would leave it out.
local function TakeOpenRequest(UI, page)
    local run, place = UI.runsPick, UI.runsPlace
    UI.runsPick, UI.runsPlace = nil, nil
    if place then page.kindFilter, page.placeFilter, page.picked = place.category, place.id, nil end
    if not run then return end
    page.picked = run
    if not IsKept(run, page.kindFilter, page.placeFilter) then page.kindFilter, page.placeFilter = nil, nil end
end

-- Called first thing as the main window redraws (UI:Refresh): shows the history over the
-- tab's panes while it is open, and returns whether it does. A search, another tab or the
-- Settings page closes it or covers it.
function RunPage.ShowHistory()
    local UI = ns.UI
    local state = UI.state
    if UI.runsOpen and (state.search or state.category ~= UI.runsCategory) then UI.runsOpen = false end
    local isOpen = UI.runsOpen and not UI.settingsOpen
    if not isOpen then
        if UI.runsPage then UI.runsPage:Hide() end
        return false
    end
    BuildHistory(UI)
    local isOpening = not UI.runsPage:IsShown()
    UI:HideListTabPanes()
    if UI.link then UI.link:Hide() end
    UI.runsHost.back:SetLabel(BackLabel(UI))
    UI.runsPage:Show()
    TakeOpenRequest(UI, UI.runsPage)
    UI.runsPage:Refresh(not isOpening)
    UI.status:SetText("")
    return true
end

-- Opens the history over the tab, on `run` or `place` (see TakeOpenRequest).
local function OpenOverTab(run, place)
    local UI = ns.UI
    UI.runsOpen, UI.runsCategory, UI.runsPick, UI.runsPlace = true, UI.state.category, run, place
    GameTooltip:Hide()
    UI:Refresh()
end

-- Opens every saved run over the tab, `run` picked (the newest when nil).
function RunPage.OpenHistory(run)
    OpenOverTab(run, nil)
end

-- Opens the history on NeedRoll's dungeon or raid `instance` (its Overview's Runs box): the
-- dropdowns set to its tab and to it, its newest run picked; none saved, the list says so.
function RunPage.OpenPlaceHistory(instance)
    OpenOverTab(nil, instance)
end

-- A right-click while the history shows (UI/MainFrame.lua's BACK_CLICKS): on the page it lets
-- go of a boss picked on the track, else it goes back; anywhere else it does nothing. Returns
-- whether the history took the click.
function RunPage.TakeBackClick(focus)
    local UI = ns.UI
    if not (UI.runsHost and UI.runsHost:IsShown()) then return false end
    -- The page lies over its host rather than in it, as the Settings page does.
    if UI.IsWithin(focus, UI.runsHost, UI.runsPage) and not focus.keepsRightClick then
        GameTooltip:Hide()
        if not UI.runsPage:ClearBossPick() then CloseHistory() end
    end
    return true
end
