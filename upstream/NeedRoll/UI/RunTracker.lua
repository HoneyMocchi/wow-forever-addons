-- The run tracker on the game's screen (Core/Runs.lua records the runs), so players learn it
-- exists. The run's progress shows in one of two places, never both, and looks the same in either
-- (Mike, 2026-12-04): as the game's Objectives pane draws its own sections (their header bar, fonts
-- and check mark). A header bar with the place's name and a minus/plus button that folds the faces
-- away and back (one choice for both, remembered: NeedRollDB.runDockCollapsed), then "3/8 Bosses
-- Killed" and the buttons; under it each boss of the run's boss track as its face, in full colour
-- with a check mark once down; and at the bottom, while Run value or Run reputation has something
-- to show, the run's summary on a bar drawn as the header's: "Worth 21g 4s" (Core/RunValue.lua),
-- then a line per faction whose standing the run changed, "+350 Argent Dawn", biggest gain first
-- (Core/RunReputation.lua), three at most, the third ending "+2 more" when more did. Folding leaves
-- the summary showing. Hovering the place's name, the count or a summary line shows the run in a
-- tooltip (every faction's change too); a click opens its This run.
--   The dock   on the game's Objectives pane (ObjectiveTrackerFrame), or an addon's tracker in its
--              place (FlareUI's), while it shows and there is room (in local checkouts /nr runs dock
--              says which and why): NeedRoll's own frame on the pane's top edge, as wide as the pane.
--              Its pop-out button takes the run off the pane to the line (NeedRollDB.runDockOff); its
--              move button puts it above the pane or at its left (NeedRollDB.runDockSide), at the
--              left anyway when there's no room above. It follows the pane wherever Edit Mode puts
--              it, and never moves on its own: whether it fits is judged with its faces and, while
--              Run value or Run reputation is on, the summary at its largest, so neither folding nor
--              a summary line arriving mid-run moves the run between the dock and the line.
--   The line   in the dock's place otherwise, while the player is inside a dungeon or raid with a
--              run (or while /nr runs demo is on, in local checkouts): the same frame, LINE.WIDTH
--              wide, hanging under the game's minimap and growing downward, or, with the minimap in
--              the screen's lower half (moved there by Edit Mode or a UI addon), standing on it and
--              growing upward, so the screen's edge doesn't push it back over the minimap. Its dock
--              button, in the pop-out button's place, shows while a pane does and puts the run back
--              on it (NeedRollDB.runDockOff). A left-drag from anywhere on it moves it, and where it
--              is left is saved (NeedRollDB.runLinePoint); Settings' Run progress position Reset
--              puts it back. The name "line" is from when it was a row of faces over one line of
--              text.
--   Reset      left of the pop-out button on the dock and of the dock button on the line: the run
--              page's New run (Runs:StartNew), asked once more first (Mike, 2026-12-05). The first
--              click turns it red and its tooltip to "Click again to start" for
--              Theme.CONFIRM_SECONDS; a second click in that time ends the run and starts a new one.
--   Map button in local checkouts only, where NeedRoll has a layout map of the run's place: on the
--              header's second line, left of the other buttons, on the dock and the line. A click
--              opens or closes the small map window (UI/RunMap.lua).
--   Kill card  fades in under the zone's name, centred, as each boss dies, with no frame, on a
--              see-through black cloud that fades out softly all round it (Mike, 2026-12-03): the
--              place's name and the count over a fading gold rule, as the Classes tab's section
--              headings, the same faces under it, then "<boss> down" and View run, then the winner
--              of that boss's latest settled roll. It fades out 6 s after it has fully faded in;
--              the mouse over it holds it and shows its close cross. A click anywhere on it, either
--              button, closes it (View run's and a face's left-click open their page too), and it
--              stays away for that kill (Mike, 2026-12-02).
--              Settings' Kill card position moves it: Move shows one to drag, and it shows there
--              from then on (NeedRollDB.runKillCardSpot); Reset puts it back under the zone's name.
--   Intro card the first time the player enters a dungeon or raid with the tracker present (once
--              per account, NeedRollDB.runIntroShown): what NeedRoll tracks and where to find it.
--              It stays until Got it, View run or a right-click.
-- Neither ever names a "next" boss: many dungeons can be done in more than one order (Mike).
-- The cards take the style of NeedRoll's window: the intro card its frame (DevKit.StyledCard),
-- the kill card only its fonts and colors (DevKit.PlainCard, as the level-up window); one card
-- shows at a time. Settings turns the line and the cards off (runProgressLine, runKillCards; the
-- intro card goes with the cards), and Run tracking off (Runs:IsOn) turns all of it off, whatever
-- those two say. Everything redraws when Core/Runs.lua says a run changed and on loading screens,
-- never each frame. Plain frames only, no protected call, so it all works in combat. Its words
-- are phrases (L) in TEXT, as UI/RunPage.lua's; the reputation lines' are RunPage's
-- (RunPage.ReputationText), so This run's reputation line reads the same.
local _, ns = ...
local Theme = ns.Theme
local DevKit = ns.DevKit
local Runs = ns.Runs
local RunPage = ns.RunPage
local RunValue = ns.RunValue
local RunReputation = ns.RunReputation
local L = ns.L

local RunTracker = {}
ns.RunTracker = RunTracker

local TEXT = {
    bossesKilled = L["%d/%d Bosses Killed"], -- the line's and dock's count
    killedOnly = L["%d Bosses Killed"],      -- where NeedRoll doesn't list the place
    oneKilledOnly = L["1 Boss Killed"],
    countOf = L["%d of %d"],           -- the kill card's count, at the right of the place's name
    countDown = L["%d down"],
    killTitle = L["%s down"],
    youWon = L["you won %d"],
    winner = L["%s won %s"],
    winnerHow = L["%s won %s, %s"],    -- "Brannoc Vale won [Lavishly Jeweled Ring], Need 87"
    last = L["Last: %s"],
    clickHint = L["Click: This run"],
    dragHint = L["Drag to move"],
    placeHint = L["Drag to move it. Right-click when done."], -- under the kill card while it's placed
    viewRun = L["View run"],
    gotIt = L["Got it"],
    introTitle = L["NeedRoll is tracking this run"],
    introText = L["Bosses, drops and everyone's rolls, saved on this character. Open it from the run's progress on your screen or the dungeon's page."],
    faceKilled = L["Killed %s"],       -- a face's tooltip
    faceUp = L["Not killed yet"],
    faceClick = L["Click for loot"],
    newRun = L["New run"],             -- the reset button's tooltip, as the run page's New run pill
    confirmNewRun = L["Click again to start"],
    newRunHint = L["Ends this run and starts a new one here now."],
    popOut = L["Pop out"],
    popOutHint = L["Show it on its own, where you drag it"],
    dockBack = L["Dock to objectives"],
    dockBackHint = L["Show it on top of your objectives again"],
    toLeft = L["Dock to the left of the objectives"],
    toLeftHint = L["Beside your objectives, level with their top"],
    toTop = L["Dock above the objectives"],
    toTopHint = L["On top of your objectives"],
    --[==[@debug@
    map = L["Map"],
    mapHint = L["A small map of this place to find your way, its levels a click apart"],
    --@end-debug@]==]
    -- In chat when the move or dock button can't put the run's progress where the player clicked.
    dockNoRoomHere = L["No room for the run's progress there, so it shows on its own."],
    dockStaysLeft = L["No room above your objectives, so the run's progress stays at their left."],
    -- Where the run's progress shows and why, in detail (DockStatusText), for /nr runs dock and the
    -- demo (local checkouts only): plain English, not phrases, as no player sees them. Kept in
    -- releases for the smoke tests, which read where the dock went through it in packaged runs too.
    -- The %s after a pane is its frame's name.
    dockOff = "Dock: popped out, by choice (%s): the line instead. Its dock button puts it back.",
    dockAbove = "Dock: %s, docked above it.",
    dockLeft = "Dock: %s, docked at its left.",
    dockLeftNoRoomAbove = "Dock: %s, docked at its left: no room above (needs %d px, has %d under %s).",
    dockNoRoom = "Dock: %s, no room above (needs %d px, has %d under %s) or at its left (needs %d px, "
        .. "has %d): the line instead.",
    dockNoRoomLeft = "Dock: %s, no room at its left (needs %d px, has %d): the line instead.",
    dockNoPane = "Dock: no pane showing (%s): the line instead.",
    dockNoRun = "Dock: nothing to show, no run here.",
    screenTop = "the screen's top",
    minimap = "the minimap",
    paneMissing = "missing",
    paneHidden = "hidden",
    paneParked = "parked off screen",
}
RunTracker.TEXT = TEXT

local PAD = DevKit.PAD                   -- 16: a card's text and pills, in from its edges
local ALIVE_MARK = "|A:" .. RunPage.RING_ATLAS .. ":11:11|a" -- a boss not killed, in the tooltip
-- The dock and the line sit on the game world, which can be as bright as snow: their text casts a
-- black shadow 1 px down and right (DevKit.AddTextShadow), and each face a soft one, as far down
-- and right (FACE.SHADOW_ATLAS); nothing behind the faces.
local SHADOW_OFFSET = DevKit.TEXT_SHADOW_OFFSET

-- Each boss shows as its face: the round portrait in the ring NeedRoll's map pins use
-- (ns.UI.MiniPin; a council's first boss), in full colour with the game's check mark at its
-- bottom right once killed, greyed and dimmed while still up. Never crossed out. A boss NeedRoll
-- has no face for (a place it doesn't list) shows the game's dungeon skull the same way. A click
-- on a face opens that boss's loot (Mike, 2026-11-23).
local FACE = {
    FALLBACK = "DungeonSkull",
    CHECK_SHARE = 0.55,   -- the check mark, against the face's size
    UP_SHADE = 0.75,      -- a boss still up: its face greyed, then darkened to this
    UP_ALPHA = 0.6,       -- and this see-through
    -- A soft round shadow under each face, 1 px down and right: the game's own (made for the
    -- gamepad action bar's round slots), feathered to nothing at its edge, tinted black. Its
    -- edge reaches SHADOW_REACH past the face's visible ring, which is RING_SHARE of the face's
    -- frame (the map pin ring art keeps a margin), so it hugs the face: a larger shadow, or one
    -- sized from the frame, showed as a wide grey disc round every face (Mike, 2026-11-23).
    SHADOW_ATLAS = "gamepad-actionbar-circleslot-dropshadow",
    SHADOW_ALPHA = 0.4,
    RING_SHARE = 0.9,
    SHADOW_REACH = 3,
    -- A rare spawn's face (shown once it has died) wears its ring in silver, the game's color
    -- for a rare, where every other boss's is gold: the ring greyed, then tinted this cool
    -- silver (Mike, 2026-11-24).
    RARE_RING_TINT = { 0.9, 0.95, 1 },
}
-- Each row of faces: their size, the room between them, and how a big raid's bosses (Molten
-- Core's ten, Naxxramas's fifteen) fit (FacesPerRow): they keep their size and go on to more
-- rows, PER_ROW at most to a row (Mike: five on the dock and the line, the Deadmines 5 + 3; ten
-- smaller ones on the kill card, so Molten Core's take one row and other places two at most, three
-- only in Blackrock Depths with three of its rare spawns down, Mike, 2026-12-02).
local CARD_FACES = { SIZE = 28, GAP = 3, PER_ROW = 10 }
local DOCK_FACES = { SIZE = 40, GAP = 3, PER_ROW = 5 }  -- the dock's and the line's
local LINE = {
    GAP = 4,               -- between the minimap and the line, under it or above it
    WIDTH = 260,           -- the game's Objectives pane's own width, which the dock takes on it
}
-- The dock's header bar where the game's art is missing: NeedRoll's rounded panel texture in
-- black, whatever the window's style.
local BACKDROP = { RADIUS = 6, ALPHA = 0.5 }
-- The kill card, top to bottom, kept thin (Mike, 2026-12-02): the place's name with the count and
-- the close cross's spot at its right, the divider, the faces, "<boss> down" with View run at its
-- right, then the winner's line across the card. Its height follows the rows of faces; the winner
-- has room for one line of `body` from the start, so a roll that settles only makes the card
-- taller, downward, when its winner's line takes WINNER_LINES lines. Nothing above it ever moves.
local KILL = {
    SHOW_SECONDS = 6,  -- fully shown, the mouse away from it, before it fades out
    DIVIDER_GAP = 3,   -- between the place's name and the divider
    FACES_GAP = 5,     -- between the divider and the faces
    BOSS_GAP = 5,      -- between the faces, whose check marks reach 5 below them, and View run's line
    WINNER_GAP = 2,    -- between that line and the winner's
    WINNER_LINES = 2,  -- the most the winner's line takes, in `small`
    COUNT_GAP = 8,     -- least room between the place's name and the count at its right
    CLOSE_SIZE = 16,   -- the close cross; its spot is kept while it's hidden, so nothing moves
    CLOSE_GAP = 4,     -- between the count and the close cross
    CLOSE_DISC_ALPHA = 0.5, -- the black disc behind the cross: the cloud is thin at the card's corners
    PILL_HEIGHT = 16,  -- View run: 4 less than other pills, its word in `small` to match
    PILL_GAP = 8,      -- least room between "<boss> down" and View run
}
-- As wide as a row of faces: ten 28s, 3 apart, are 307.
KILL.WIDTH = CARD_FACES.PER_ROW * (CARD_FACES.SIZE + CARD_FACES.GAP) - CARD_FACES.GAP
-- The black cloud behind the kill card, so it reads on any ground, its edges feathered out wide
-- (Mike, 2026-12-03). It reaches past the card, and starts fading inside it. Only a drawing: the
-- card's own size, and so where the mouse is over it, stays as it is.
local KILL_CLOUD = {
    ALPHA = 0.65,   -- in its middle, where it doesn't fade
    REACH_X = 72,   -- past the card at its left and right
    REACH_Y = 48,   -- and at its top and bottom
    FADE_X = 150,   -- from its left or right edge in to its full strength
    FADE_Y = 78,    -- and from its top or bottom edge
}

-- The dock, and the line drawn as it, take the measures of the game's own tracker sections
-- (Blizzard_ObjectiveTracker: ObjectiveTrackerModuleHeaderTemplate, ObjectiveTrackerLineTemplate).
local DOCK = {
    GAP = 8,               -- between the dock and the pane: its bottom over the pane's top
    SIDE_GAP = 8,          -- or its right left of the pane's left; nothing of the dock reaches past it
    -- The header bar holds two lines: the place's name across it, then "3/8 bosses" and the
    -- buttons (Mike: no text cut off). Its art, the game's section header, is stretched to the
    -- bar exactly, so none of it reaches past the dock.
    TITLE_LINE = 22,       -- the name's line; taller when a long name wraps
    CONTROL_LINE = 37,     -- the count and buttons' line, as tall as the move button
    CONTROL_PAD = 7,       -- under it, above the bar's bottom edge
    TITLE_WRAP_PAD = 8,    -- above and below a wrapped name
    HEADER_INSET = 16,     -- the header's text and buttons, in from either side, within the visible span
                           -- of the art's bottom rule, whose ends taper off inside its frame (Mike)
    FOLD_BUTTON = 16,      -- the fold button, at the right of the name's line
    ICON_BUTTON = 16,      -- the dock's pop-out button and the line's dock button, at line two's right (Mike)
    RESET_BUTTON = 20,     -- the reset button left of either: its arrows sit small in their art (Mike)
    MOVE_BUTTON = 37,      -- the move button: the d-pad art sits small in its frame, so the button is 37 to
                           -- show it at the size of the others; line two is as tall as it
    --[==[@debug@
    MAP_BUTTON = 25,       -- the map button, here and on the line: larger than the other icons (Mike)
    --@end-debug@]==]
    ICON_GAP = 4,
    RESET_GAP = 8,         -- between the reset button and the pop-out or dock button at its right (Mike)
    LINE_LEFT = 20,        -- the lines under the header, in from the left (the game's blockOffsetX)
    LINE_SPACING = 4,      -- above each line (the game's lineSpacing)
    FACES_TOP = 6,         -- between the header bar's bottom edge and the faces
    COUNT_GAP = 6,         -- "3/8 bosses" in the header: between it, the place and the fold button
    BOTTOM_PAD = 4,        -- under the faces when no summary follows
    -- The summary bar at the bottom: the header's art again, a line of text per row of it.
    SUMMARY_GAP = 8,       -- above it, under the faces (their check marks reach 7 below them) or the header
    SUMMARY_PAD = 7,       -- its lines, in from its top and bottom edges
    SUMMARY_LINE = 16,     -- each of its lines
    SUMMARY_FACTIONS = 3,  -- the most reputation lines; the last of them ends "+2 more" when more changed
}
-- The summary's most lines: the value, then the factions.
DOCK.SUMMARY_LINES = 1 + DOCK.SUMMARY_FACTIONS
-- The place's name on the header's first line, in the first of these that fits it whole: the
-- tracker's header font (14), then the game's gold 12 and 10; a name too long even for 10 wraps
-- onto a second line. Never cut off with "...".
local TITLE_FONTS = { "ObjectiveTrackerHeaderFont", "GameFontNormal", "GameFontNormalSmall" }
-- The dock's height is its header, its rows of faces and its summary. Its header's button folds
-- the faces away (NeedRollDB.runDockCollapsed), but whether it fits over the pane is always judged
-- by its height with the faces, and with the summary at its largest while Run value or Run
-- reputation is on, so folding or a summary line never moves the run between the dock and the line.
-- The game's tracker art; each is looked up before use (HasAtlas), and a client without it gets
-- NeedRoll's own instead.
local DOCK_ART = {
    header = "UI-QuestTracker-Secondary-Objective-Header",
    fold = "UI-QuestTrackerButton-Secondary-Collapse",       -- the bosses showing: fold them away
    foldPressed = "UI-QuestTrackerButton-Secondary-Collapse-Pressed",
    unfold = "UI-QuestTrackerButton-Secondary-Expand",
    unfoldPressed = "UI-QuestTrackerButton-Secondary-Expand-Pressed",
    foldHighlight = "UI-QuestTrackerButton-Yellow-Highlight",
    check = "UI-QuestTracker-Tracker-Check",
    popOut = "uitools-icon-external-window",   -- the dock's pop-out button
    reset = "uitools-icon-refresh",            -- the reset button, of the pop-out button's set (RESET_TINT)
    dockBack = "uitools-icon-collapse-window", -- the line's button back onto the pane
    toLeft = "Gamepad-Xbox1-DOnlyLeft-Normal",   -- the move button above the pane: go to its left
    toTop = "Gamepad-Xbox1-DOnlyUp-Flat-Normal", -- and at its left: go back above it
    --[==[@debug@
    map = "FullMap-up-c60",  -- the map button: the game's map icon, as the window's own Map button
    mapPressed = "FullMap-down-c60",
    --@end-debug@]==]
    checkFallback = "common-icon-checkmark", -- NeedRoll's own tick (RunPage.TICK)
}
-- The game's tracker fonts (gold 14 for headers, 12 for lines, each with its own shadow), and the
-- game's general ones where this client has no tracker.
local DOCK_FONTS = {
    header = { "ObjectiveTrackerHeaderFont", "GameFontNormal" },
    line = { "ObjectiveTrackerLineFont", "GameFontHighlight" },
}
-- The tracker's line colors (OBJECTIVE_TRACKER_COLOR): Normal for a boss left, Complete for one
-- killed.
local DOCK_COLOR = { left = { 0.8, 0.8, 0.8 }, killed = { 0.6, 0.6, 0.6 } }
-- The reset button's art, white as drawn, or tinted the game's red (RED_FONT_COLOR) while a
-- click has armed it.
local RESET_TINT = { idle = { 1, 1, 1 }, armed = { 1, 0.125, 0.125 } }

local INTRO = { WIDTH = 300, HEIGHT = 140 }
-- The kill card while Settings' Move places it: a dark rounded panel PAD past its edges, and the
-- hint HINT_GAP under that. The cover that takes the drag sits COVER_LEVELS frame levels above the
-- card, over its faces and View run (a few levels up), so they never get the click.
local PLACING = { PAD = 8, HINT_GAP = 6, COVER_LEVELS = 20 }
local PILL_GAP = 6

-- Words ----------------------------------------------------------------------------
-- "3/17 Bosses Killed" where NeedRoll lists the place (bosses a clear needs, rare spawns aside),
-- else "3 Bosses Killed" (Mike, 2026-11-23): the line's, the dock's and the tooltip's count.
local function KilledText(run)
    local down, total = Runs:BossesDown(run)
    if total > 0 then return TEXT.bossesKilled:format(down, total) end
    return Theme:Plural(#run.kills, TEXT.oneKilledOnly, TEXT.killedOnly)
end

-- "4 of 8", or "3 down" where NeedRoll doesn't list the place.
local function CountText(run)
    local down, total = Runs:BossesDown(run)
    if total > 0 then return TEXT.countOf:format(down, total) end
    return TEXT.countDown:format(#run.kills)
end

-- The latest drop of `run` someone won; of the kill at `killIndex` only, when given.
local function LastWonDrop(run, killIndex)
    for i = #run.drops, 1, -1 do
        local drop = run.drops[i]
        if drop.winner and (killIndex == nil or drop.kill == killIndex) then return drop end
    end
end

-- "Brannoc Vale won [Lavishly Jeweled Ring], Need 87": the name in its class's color, the item in
-- its quality's, then how it was settled.
local function WinnerText(run, drop)
    local name, item, how = RunPage.NameText(run, drop.winner), RunPage.ItemText(drop), RunPage.HowText(drop)
    if how then return TEXT.winnerHow:format(name, item, how) end
    return TEXT.winner:format(name, item)
end

-- Opens NeedRoll's window on `run`'s place: its This run where NeedRoll lists the place, else
-- the run picked in the run history over the Dungeons or Raids tab; with that tab off, or no
-- run, just the window.
local function OpenRun(run)
    GameTooltip:Hide()
    local instance = run and run.instance and ns.Data:Get(run.instance)
    if instance and RunPage.OpenThisRun(instance) then return end
    local UI = ns.UI
    if not (UI.frame and UI.frame:IsShown()) then UI:Show() end
    local category = run and (run.type == "raid" and "RAID" or "DUNGEON")
    if not (category and ns.Modules:IsOn(category)) then return end
    if UI.settingsOpen then UI:CloseSettings() end
    UI:SwitchTab(category)
    RunPage.OpenHistory(run)
end

-- Opens NeedRoll's window on `boss`'s loot (its instance's page, on that boss), as NeedRoll's own
-- boss links do (NeedRoll_ShowLoot); a boss NeedRoll has no page for opens `run`'s This run.
-- NeedRoll's own window only, so it works in combat.
local function OpenBossLoot(run, boss)
    GameTooltip:Hide()
    local UI = ns.UI
    -- The page's instance, not the run's: a Stratholme run's side has no page of its own.
    local instance = run.instance and ns.Data:Get(run.instance)
    if not (instance and boss.encounter) then return OpenRun(run) end
    UI.runsOpen = false
    if UI.settingsOpen then UI:CloseSettings() end
    if not NeedRoll_ShowLoot(instance.id, boss.encounter) then OpenRun(run) end
end

-- The faces -------------------------------------------------------------------------
local function HasAtlas(atlas)
    return C_Texture.GetAtlasInfo(atlas) ~= nil
end

-- The game's tracker check mark, or NeedRoll's own tick on a client without it.
local function CheckAtlas()
    return HasAtlas(DOCK_ART.check) and DOCK_ART.check or DOCK_ART.checkFallback
end

-- A row of faces, one per boss of a boss track (RunPage.TrackBosses), sized as `look` says
-- (CARD_FACES, DOCK_FACES). A click on a face, either button, runs `onClick` first when given
-- (closing the kill card, as a click elsewhere on it does). A drag from a face moves `parent` when
-- that moves (row.mover, which the dock and the line set to what a drag moves on them).
local function NewFaceRow(parent, look, onClick)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(look.SIZE)
    row.look, row.faces, row.onClick, row.mover = look, {}, onClick, parent
    return row
end

-- A face's soft shadow (FACE.SHADOW_ATLAS); a client without that art gets a plain round one,
-- fainter so it doesn't read as a ring. ShowFace sizes it.
local function AddFaceShadow(face)
    local shadow = face:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetPoint("CENTER", SHADOW_OFFSET, -SHADOW_OFFSET)
    if HasAtlas(FACE.SHADOW_ATLAS) then
        shadow:SetAtlas(FACE.SHADOW_ATLAS)
        shadow:SetVertexColor(0, 0, 0, FACE.SHADOW_ALPHA)
    else
        shadow:SetColorTexture(0, 0, 0, FACE.SHADOW_ALPHA / 2)
        Theme:MaskRound(face, shadow)
    end
    return shadow
end

-- How wide a face's shadow is, for a face `size` across: its visible ring and SHADOW_REACH past
-- it on each side.
local function ShadowSize(size)
    return size * FACE.RING_SHARE + FACE.SHADOW_REACH * 2
end
RunTracker.ShadowSize = ShadowSize

-- The boss's name, when it died or that it hasn't, and what a click does.
local function ShowFaceTooltip(face)
    local boss, tip = face.boss, Theme.tip
    GameTooltip:SetOwner(face, "ANCHOR_TOP")
    GameTooltip:AddLine(boss.name)
    local state = boss.at and TEXT.faceKilled:format(RunPage.Clock(boss.at)) or TEXT.faceUp
    GameTooltip:AddLine(state, unpack(boss.at and tip.text or tip.quiet))
    GameTooltip:AddLine(boss.encounter and TEXT.faceClick or TEXT.clickHint, unpack(tip.hint))
    GameTooltip:Show()
end

-- A drag that starts on a face, or on one of the line's texts, moves what it sits on when that
-- moves (the line): that frame's own drag scripts run, and the release that ends the drag is no
-- click. `target.mover` names the frame (nil: none); a face's is its row's mover.
local function MoverOf(target)
    return target.mover or target:GetParent().mover
end

local function StartFaceDrag(target)
    local mover = MoverOf(target)
    local startDrag = mover and mover:IsMovable() and mover:GetScript("OnDragStart")
    if not startDrag then return end
    target.wasDragged = true
    startDrag(mover)
end

local function StopFaceDrag(target)
    local mover = MoverOf(target)
    local stopDrag = mover and mover:GetScript("OnDragStop")
    if stopDrag then stopDrag(mover) end
end

local function IsLeftOrRight(button)
    return button == "LeftButton" or button == "RightButton"
end

-- A click of either button runs its row's `onClick`; a left-click then opens the boss's loot.
local function ClickFace(face, button)
    if face.wasDragged then
        face.wasDragged = nil
        return
    end
    if not face:IsMouseOver() or not IsLeftOrRight(button) then return end
    local onClick = face:GetParent().onClick
    if onClick then onClick() end
    if button == "LeftButton" then OpenBossLoot(face.run, face.boss) end
end

local function NewFace(parent, size)
    local face = ns.UI.MiniPin(parent, size)
    face.shadow = AddFaceShadow(face)
    face.check = face:CreateTexture(nil, "OVERLAY", nil, 2)
    face.check:SetPoint("CENTER", face, "BOTTOMRIGHT", -size * 0.1, size * 0.1)
    face:EnableMouse(true)
    face:RegisterForDrag("LeftButton")
    face:SetScript("OnEnter", ShowFaceTooltip)
    face:SetScript("OnLeave", GameTooltip_Hide)
    face:SetScript("OnMouseDown", function(self) self.wasDragged = nil end)
    face:SetScript("OnMouseUp", ClickFace)
    face:SetScript("OnDragStart", StartFaceDrag)
    face:SetScript("OnDragStop", StopFaceDrag)
    return face
end

-- A rare spawn's face's ring in silver (FACE.RARE_RING_TINT); any other's in its own gold.
local function ShowRareRing(face, isRare)
    face.ring:SetDesaturated(isRare)
    if isRare then
        face.ring:SetVertexColor(unpack(FACE.RARE_RING_TINT))
    else
        face.ring:SetVertexColor(1, 1, 1)
    end
end

-- Shows `boss` of `run` (a boss track's { name, at, display, encounter, isRare }) on `face`,
-- `size` across; its check mark and shadow keep their share of it.
local function ShowFace(face, run, boss, size)
    face:SetSize(size, size)
    face.shadow:SetSize(ShadowSize(size), ShadowSize(size))
    face.run, face.boss, face.isDown = run, boss, boss.at ~= nil
    ns.UI.SetMiniPin(face, { nil, nil, nil, boss.display or FACE.FALLBACK })
    face.portrait:SetDesaturated(not face.isDown)
    local shade = face.isDown and 1 or FACE.UP_SHADE
    face.portrait:SetVertexColor(shade, shade, shade)
    face:SetAlpha(face.isDown and 1 or FACE.UP_ALPHA)
    face.check:SetShown(face.isDown)
    if face.isDown then Theme:FitAtlas(face.check, CheckAtlas(), math.floor(size * FACE.CHECK_SHARE + 0.5)) end
    ShowRareRing(face, boss.isRare == true)
    face:Show()
end

-- How many of `count` faces of `look` go on a row: all of them when they fit, else PER_ROW, and
-- no more than fit `fitWidth` when given. Never less than one.
local function FacesPerRow(look, count, fitWidth)
    local perRow = look.PER_ROW
    if fitWidth then
        perRow = math.min(perRow, math.floor((fitWidth + look.GAP) / (look.SIZE + look.GAP)))
    end
    return math.max(1, math.min(count, perRow))
end

-- A face for each boss of `run`'s track, left to right and row under row, laid out to fit
-- `maxWidth` (none: no limit but the look's PER_ROW). Returns the faces' width and height.
local function ShowFaces(row, run, maxWidth)
    local look, bosses = row.look, RunPage.TrackBosses(run)
    local count = #bosses
    local size, perRow = look.SIZE, FacesPerRow(look, count, maxWidth)
    local step = size + look.GAP
    for i, boss in ipairs(bosses) do
        local face = row.faces[i] or NewFace(row, size)
        row.faces[i] = face
        face:ClearAllPoints()
        face:SetPoint("TOPLEFT", ((i - 1) % perRow) * step, -math.floor((i - 1) / perRow) * step)
        ShowFace(face, run, boss, size)
    end
    for i = count + 1, #row.faces do row.faces[i]:Hide() end
    local rows = math.max(1, math.ceil(count / perRow))
    local width = math.max(0, math.min(count, perRow) * step - look.GAP)
    local height = rows * step - look.GAP
    row:SetSize(math.max(1, width), height)
    return width, height
end

-- The run's summary ----------------------------------------------------------------------
-- Whether a summary can show: Run value or Run reputation is on.
local function IsSummaryOn()
    return RunValue:IsOn() or RunReputation:IsOn()
end

-- The summary's lines for `run`: what it was worth ("Worth 21g 4s"), then a line per faction whose
-- standing it changed, biggest gain first, DOCK.SUMMARY_FACTIONS at most, the last ending "+2 more"
-- when more did. Empty when there's nothing to show, or both settings are off.
local function SummaryTexts(run)
    local texts = {}
    local worth = RunPage.WorthText(run)
    if worth then table.insert(texts, worth) end
    local changes = RunReputation:Changes(run) or {}
    local shown = math.min(#changes, DOCK.SUMMARY_FACTIONS)
    for i = 1, shown do table.insert(texts, RunPage.ReputationText(changes[i])) end
    if #changes > shown then
        texts[#texts] = Theme:JoinDots(texts[#texts], RunPage.TEXT.moreFactions:format(#changes - shown))
    end
    return texts
end

-- The tooltip, the line's and the dock's ----------------------------------------------
local function AddTipLine(text, color, wrap)
    GameTooltip:AddLine(text, color[1], color[2], color[3], wrap)
end

-- Where `owner`'s run is: its bosses (a tick and the time for each down, a hollow ring for each
-- alive), its drops and what it was worth, every faction's reputation change, the last winner, and
-- what a click does; on the line, that a drag moves it. `owner` is the text it shows over (the
-- place's name, the count or a summary line: NewRunText), and the tooltip opens at its left.
local function ShowRunTooltip(owner)
    local run, tip = owner.run, Theme.tip
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:AddLine(RunPage.PlaceName(run))
    AddTipLine(Theme:JoinDots(KilledText(run), RunPage.Duration(run), RunPage.PlayersText(run)), tip.text)
    for _, boss in ipairs(RunPage.TrackBosses(run)) do
        if boss.at then
            local nameColor, timeColor = tip.text, tip.quiet
            GameTooltip:AddDoubleLine(RunPage.TICK .. " " .. boss.name, RunPage.Clock(boss.at),
                nameColor[1], nameColor[2], nameColor[3], timeColor[1], timeColor[2], timeColor[3])
        else
            AddTipLine(ALIVE_MARK .. " " .. boss.name, tip.quiet)
        end
    end
    local wins = RunPage.WinsOf(run, Runs:PlayerName())
    local dropsText = Theme:JoinDots(RunPage.DropsText(#run.drops), TEXT.youWon:format(wins), RunPage.WorthText(run))
    AddTipLine(dropsText, tip.text)
    for _, entry in ipairs(RunReputation:Changes(run) or {}) do AddTipLine(RunPage.ReputationText(entry), tip.text) end
    local drop = LastWonDrop(run)
    if drop then AddTipLine(TEXT.last:format(WinnerText(run, drop)), tip.quiet, true) end
    AddTipLine(TEXT.clickHint, tip.hint)
    if owner.mover and owner.mover:IsMovable() then AddTipLine(TEXT.dragHint, tip.hint) end
    GameTooltip:Show()
end

-- A hover and click target over `fontString` (sized to its text by FitRunText): hovering it
-- shows the run's tooltip, a click opens its This run. `mover`, when given, is what a drag from it
-- moves (the line). Only these show the run's tooltip (Mike, 2026-11-23).
local function NewRunText(fontString, mover)
    local target = CreateFrame("Button", nil, fontString:GetParent())
    target:SetPoint("LEFT", fontString, "LEFT")
    target.fontString, target.mover = fontString, mover
    target:RegisterForClicks("LeftButtonUp")
    target:SetScript("OnClick", function(self)
        if self.wasDragged then
            self.wasDragged = nil
            return
        end
        OpenRun(self.run)
    end)
    target:SetScript("OnEnter", ShowRunTooltip)
    target:SetScript("OnLeave", GameTooltip_Hide)
    if mover then
        target:RegisterForDrag("LeftButton")
        target:SetScript("OnMouseDown", function(self) self.wasDragged = nil end)
        target:SetScript("OnDragStart", StartFaceDrag)
        target:SetScript("OnDragStop", StopFaceDrag)
    end
    return target
end

-- Sizes a NewRunText target to its text, for `run`.
local function FitRunText(target, run)
    local fontString = target.fontString
    target.run = run
    target:SetSize(math.max(1, fontString:GetUnboundedStringWidth()), math.max(1, fontString:GetStringHeight()))
    if GameTooltip:IsOwned(target) then ShowRunTooltip(target) end
end

-- Settings shows Done in place of Move while a kill card is placed, and greys each Reset until the
-- line or the card has been moved; it changes as those happen outside it too (a right-click on the
-- card, a drag of the line).
local RefreshSettingsPage = ns.Settings.RefreshOpenPage

-- The line beside the minimap --------------------------------------------------------
-- Whether the minimap's middle is in the screen's lower half, measured on the screen
-- (GetEffectiveScale), as a UI addon can scale the minimap apart from the rest of the interface.
-- False while it is hidden or not laid out yet. IsShown, not IsVisible: with the interface hidden
-- (Alt+Z) the minimap still has its place, and the line must keep its side for when it comes back.
local function IsMinimapLow()
    if not Minimap:IsShown() then return false end
    local _, middle = Minimap:GetCenter()
    local screenTop = UIParent:GetTop()
    if not (middle and screenTop) then return false end
    return middle * Minimap:GetEffectiveScale() < screenTop * UIParent:GetEffectiveScale() / 2
end

-- Where the line hangs: where the player last dragged it (NeedRollDB.runLinePoint, on UIParent),
-- else beside the minimap: its top LINE.GAP under the minimap's bottom, or, with the minimap low on
-- the screen (IsMinimapLow), its bottom LINE.GAP over the minimap's top, so it grows away from it
-- and the screen's edge doesn't push it back over the minimap (it's kept on the screen). Its
-- texts and faces hang from its top either way, so with its bottom on the minimap folding it
-- brings its header down toward the minimap. A saved point the game won't take is dropped.
local function PlaceLine(line)
    local saved = ns.db.runLinePoint
    line:ClearAllPoints()
    local placed = saved and ns.UI.IsUsablePoint(saved)
        and pcall(line.SetPoint, line, saved[1], UIParent, saved[2], saved[3], saved[4])
    if placed then return end
    ns.db.runLinePoint = nil
    line:ClearAllPoints()
    if IsMinimapLow() then
        line:SetPoint("BOTTOM", Minimap, "TOP", 0, LINE.GAP)
    else
        line:SetPoint("TOP", Minimap, "BOTTOM", 0, -LINE.GAP)
    end
end

-- The game's drag starts once the button is held and the cursor has gone a few pixels, and a
-- drag never ends in a click, so a plain click still opens This run. The line is a plain frame,
-- which addon code may move in combat too.
local function StartLineDrag(line)
    GameTooltip:Hide()
    line.isDragging = true
    line:StartMoving()
end

-- At the drag's end, or when the line hides mid-drag (the player left the dungeon), where it
-- stands is saved.
local function StopLineDrag(line)
    if not line.isDragging then return end
    line.isDragging = nil
    line:StopMovingOrSizing()
    local point, _, relativePoint, x, y = line:GetPoint()
    local saved = { point, relativePoint, x, y }
    ns.db.runLinePoint = ns.UI.IsUsablePoint(saved) and saved or nil
    if not ns.db.runLinePoint then PlaceLine(line) end
    RefreshSettingsPage()
end

-- Settings' Reset under Run progress position, and /nr runs line reset in local checkouts: forgets
-- where the line was dragged and hangs it beside the minimap again, the one on show too. A line not
-- made yet needs nothing more, as it hangs from the saved place when it is.
function RunTracker.ResetLine()
    ns.db.runLinePoint = nil
    if RunTracker.line then PlaceLine(RunTracker.line) end
end

-- A dark rounded backdrop across `frame` (BACKDROP).
local function AddDarkBackdrop(frame)
    local backdrop = Theme:RoundedBarTexture(frame, "BACKGROUND", BACKDROP.RADIUS)
    backdrop:SetVertexColor(0, 0, 0, BACKDROP.ALPHA)
    backdrop:SetAllPoints()
    return backdrop
end

-- A small header-style button with the game's `atlas` (NeedRoll's section arrow on a client
-- without it), its tooltip `label` over `hint` (button.label, button.hint), running `onClick`.
local function NewIconButton(parent, atlas, label, hint, onClick)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(DOCK.ICON_BUTTON, DOCK.ICON_BUTTON)
    if HasAtlas(atlas) then
        button:SetNormalAtlas(atlas)
        button:SetHighlightAtlas(DOCK_ART.foldHighlight, "ADD")
    else
        button.arrow = Theme:Arrow(button, true, DOCK.ICON_BUTTON)
        button.arrow:SetPoint("CENTER")
    end
    button.label, button.hint = label, hint
    button:SetScript("OnClick", onClick)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(self.label)
        GameTooltip:AddLine(self.hint, unpack(Theme.tip.hint))
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)
    return button
end

-- The reset button (see the top of this file), on the dock and the line alike. While armed
-- (button.isArmed, Theme:ArmOnClick) its art is red; its tooltip, when showing, follows.
local function ShowResetArmed(button, isArmed)
    button.label = isArmed and TEXT.confirmNewRun or TEXT.newRun
    local art = button:GetNormalTexture()
    if art then art:SetVertexColor(unpack(isArmed and RESET_TINT.armed or RESET_TINT.idle)) end
    if GameTooltip:IsOwned(button) then button:GetScript("OnEnter")(button) end
end

local function NewResetButton(parent)
    local button = NewIconButton(parent, DOCK_ART.reset, TEXT.newRun, TEXT.newRunHint)
    Theme:ArmOnClick(button, ShowResetArmed, function()
        GameTooltip:Hide()
        Runs:StartNew()
    end)
    button:SetSize(DOCK.RESET_BUTTON, DOCK.RESET_BUTTON)
    button.gapRight = DOCK.RESET_GAP
    if button.arrow then button.arrow:Resize(DOCK.RESET_BUTTON) end
    return button
end

--[==[@debug@
-- The map button (local checkouts only): shown where NeedRoll has a layout map of the run's place
-- (RunMap.HasMap); a click opens the small map window on it, or closes it (UI/RunMap.lua). `owner`
-- is the dock or the line, whose run (owner.run) it shows.
local function HasRunMap(run)
    return ns.RunMap ~= nil and ns.RunMap.HasMap(run)
end

-- Draws `texture`, the map button's normal or pressed art, at its own shape (it is a little wider
-- than high) in the middle of the square button, rather than stretched over it.
local function FitMapArt(texture, atlas)
    texture:ClearAllPoints()
    texture:SetPoint("CENTER")
    Theme:FitAtlas(texture, atlas, DOCK.MAP_BUTTON)
end

local function NewMapButton(parent, owner)
    local button = NewIconButton(parent, DOCK_ART.map, TEXT.map, TEXT.mapHint, function()
        GameTooltip:Hide()
        ns.RunMap.Toggle(owner.run)
    end)
    button:SetSize(DOCK.MAP_BUTTON, DOCK.MAP_BUTTON)
    if button.arrow then return button end
    FitMapArt(button:GetNormalTexture(), DOCK_ART.map)
    if HasAtlas(DOCK_ART.mapPressed) then
        button:SetPushedAtlas(DOCK_ART.mapPressed)
        FitMapArt(button:GetPushedTexture(), DOCK_ART.mapPressed)
    end
    return button
end
--@end-debug@]==]

-- The dock on the Objectives pane ------------------------------------------------------
-- The pane is the game's (Blizzard_ObjectiveTracker), or another addon's quest tracker that
-- takes its place. NeedRoll only reads it (shown, collapsed, where its top is) and anchors its
-- own frame to it; it never adds to it, moves it or calls what changes it: addon code running in
-- the game pane's layout taints it, and then its quest item buttons are blocked in combat. The
-- game's pane hides itself whenever it has nothing to track.
-- The panes, by their frame's global name, in the order they're tried: the game's, then each
-- addon's own quest tracker that stands in for it (FlareUI's, Modules/ObjectiveTracker.lua). One
-- more replacement is one more name here. Each is looked up when needed, as those addons may
-- load, and build their frames, after NeedRoll.
local PANE_NAMES = { "ObjectiveTrackerFrame", "FlareUI_ObjectiveTracker" }
-- A replacement may park the game's pane rather than hide it (hiding it would taint it):
-- moved far off the screen, shrunk or see-through, while still "shown".
local PARKED_SCALE = 0.01   -- a pane this much smaller than the interface is parked
local PARKED_DISTANCE = 2   -- a pane whose top is this many screen heights away is parked

local function IsParked(pane)
    local top = pane:GetTop()
    if not top then return true end -- not on the screen at all
    local screenScale = UIParent:GetEffectiveScale()
    local screenHeight = UIParent:GetTop() * screenScale
    local isOffScreen = math.abs(top * pane:GetEffectiveScale()) > screenHeight * PARKED_DISTANCE
    local isTiny = pane:GetEffectiveScale() < PARKED_SCALE * screenScale
    return isOffScreen or isTiny or pane:GetEffectiveAlpha() == 0
end

local function IsPaneShowing(pane)
    return pane ~= nil and pane:IsVisible() and not IsParked(pane)
end

-- The pane the player sees, the first of PANE_NAMES showing; nil when none does.
local function ObjectivePane()
    for _, name in ipairs(PANE_NAMES) do
        local pane = _G[name]
        if IsPaneShowing(pane) then return pane end
    end
end

-- The first of `names` (DOCK_FONTS) this client has in a size that can be read
-- (DevKit.IsReadableFont: another addon can shrink the game's tracker fonts); the last when none
-- is, so a font string always gets a template.
local function GameFont(names)
    for _, name in ipairs(names) do
        if DevKit.IsReadableFont(_G[name]) then return name end
    end
    return names[#names]
end

-- The header bar (and the summary bar, drawn as it): the game's section header art, or where this
-- client lacks it a dark rounded backdrop across the bar.
local function AddHeaderArt(header)
    if not HasAtlas(DOCK_ART.header) then return AddDarkBackdrop(header) end
    local art = header:CreateTexture(nil, "BACKGROUND")
    art:SetAtlas(DOCK_ART.header)
    art:SetAllPoints()
    return art
end

-- The header's button, as the Objectives pane's own sections have: the game's collapse art (a
-- minus) while the faces show, its expand art (a plus) while they're folded away; without that
-- art, NeedRoll's section arrow.
local function SetFoldArt(button, isOpen)
    if button.arrow then return button.arrow:SetOpen(isOpen) end
    button:SetNormalAtlas(isOpen and DOCK_ART.fold or DOCK_ART.unfold)
    button:SetPushedAtlas(isOpen and DOCK_ART.foldPressed or DOCK_ART.unfoldPressed)
end

-- The fold button folds the faces of the dock and the line alike: one choice for both.
local function CreateFoldButton(tracker)
    local button = CreateFrame("Button", nil, tracker.titleLine)
    button:SetSize(DOCK.FOLD_BUTTON, DOCK.FOLD_BUTTON)
    button:SetPoint("RIGHT", -DOCK.HEADER_INSET, 0)
    if HasAtlas(DOCK_ART.fold) and HasAtlas(DOCK_ART.unfold) then
        button:SetHighlightAtlas(DOCK_ART.foldHighlight, "ADD")
    else
        button.arrow = Theme:Arrow(button, true, DOCK.FOLD_BUTTON)
        button.arrow:SetPoint("CENTER")
    end
    button:SetScript("OnClick", function()
        ns.db.runDockCollapsed = not ns.db.runDockCollapsed
        RunTracker.Refresh()
    end)
    return button
end

-- The dock on `pane`, as wide as it, so it moves with the pane: on its `side` "top", its bottom
-- DOCK.GAP over the pane's top; "left", its top right DOCK.SIDE_GAP left of the pane's top left.
local function AnchorDock(dock, pane, side)
    if dock.pane == pane and dock.side == side then return end
    dock.pane, dock.side = pane, side
    dock:ClearAllPoints()
    if side == "left" then
        dock:SetPoint("TOPRIGHT", pane, "TOPLEFT", -DOCK.SIDE_GAP, 0)
        dock:SetWidth(pane:GetWidth() * pane:GetEffectiveScale() / dock:GetEffectiveScale())
        return
    end
    dock:SetPoint("BOTTOMLEFT", pane, "TOPLEFT", 0, DOCK.GAP)
    dock:SetPoint("BOTTOMRIGHT", pane, "TOPRIGHT", 0, DOCK.GAP)
end

-- The move button, by where the dock is: above the pane it offers the left, at the left the top.
local function SetMoveArt(button, side)
    local toLeft = side ~= "left"
    if not button.arrow then button:SetNormalAtlas(toLeft and DOCK_ART.toLeft or DOCK_ART.toTop) end
    button.label = toLeft and TEXT.toLeft or TEXT.toTop
    button.hint = toLeft and TEXT.toLeftHint or TEXT.toTopHint
end

-- The dock and the line, built alike ----------------------------------------------------
-- The summary bar under the faces, drawn as the header's bar, with a line of text in the tracker's
-- line font and grey for each of DOCK.SUMMARY_LINES; ShowSummary fills and places it. Each line
-- shows the run's tooltip and opens This run as the count does; a drag from it moves `mover`.
local function CreateSummary(tracker, mover)
    local summary = CreateFrame("Frame", nil, tracker)
    summary.art = AddHeaderArt(summary)
    summary.lines = {}
    for i = 1, DOCK.SUMMARY_LINES do
        local text = summary:CreateFontString(nil, "ARTWORK", tracker.lineFont)
        text:SetPoint("TOPLEFT", DOCK.HEADER_INSET, -(DOCK.SUMMARY_PAD + (i - 1) * DOCK.SUMMARY_LINE))
        text:SetHeight(DOCK.SUMMARY_LINE)
        text:SetJustifyH("LEFT")
        text:SetWordWrap(false)
        DevKit.AddTextShadow(text)
        text.target = NewRunText(text, mover)
        summary.lines[i] = text
    end
    summary:Hide()
    return summary
end

-- Builds what the dock and the line share on `tracker`, a frame on UIParent: the header bar (the
-- place's name and the fold button on its first line, the count on its second, where the caller
-- puts its buttons: tracker.controlButtons, right to left), the faces under it and the summary bar.
-- `mover` is what a drag from its texts and faces moves (the line itself), nil for nothing.
local function BuildTracker(tracker, mover)
    tracker.lineFont = GameFont(DOCK_FONTS.line)
    tracker.header = CreateFrame("Frame", nil, tracker)
    tracker.header:SetPoint("TOPLEFT")
    tracker.header:SetPoint("TOPRIGHT")
    tracker.header.art = AddHeaderArt(tracker.header)
    tracker.titleLine = CreateFrame("Frame", nil, tracker.header)
    tracker.titleLine:SetPoint("TOPLEFT")
    tracker.titleLine:SetPoint("TOPRIGHT")
    tracker.title = tracker.titleLine:CreateFontString(nil, "ARTWORK", GameFont(DOCK_FONTS.header))
    tracker.title:SetPoint("LEFT", DOCK.HEADER_INSET, 0)
    tracker.title:SetJustifyH("LEFT")
    tracker.controls = CreateFrame("Frame", nil, tracker.header)
    tracker.controls:SetPoint("BOTTOMLEFT", 0, DOCK.CONTROL_PAD)
    tracker.controls:SetPoint("BOTTOMRIGHT", 0, DOCK.CONTROL_PAD)
    tracker.controls:SetHeight(DOCK.CONTROL_LINE)
    tracker.foldButton = CreateFoldButton(tracker)
    tracker.count = tracker.controls:CreateFontString(nil, "ARTWORK", tracker.lineFont)
    tracker.count:SetPoint("LEFT", DOCK.HEADER_INSET, 0)
    tracker.count:SetJustifyH("LEFT")
    tracker.count:SetTextColor(unpack(DOCK_COLOR.left))
    DevKit.AddTextShadow(tracker.count)
    tracker.progress = CreateFrame("Frame", nil, tracker)
    tracker.progress:SetPoint("TOPLEFT", tracker.header, "BOTTOMLEFT", DOCK.LINE_LEFT, -DOCK.FACES_TOP)
    tracker.progress:SetPoint("RIGHT")
    tracker.faces = NewFaceRow(tracker.progress, DOCK_FACES)
    tracker.faces:SetPoint("TOPLEFT")
    tracker.faces.mover = mover
    tracker.titleTarget = NewRunText(tracker.title, mover)
    tracker.countTarget = NewRunText(tracker.count, mover)
    tracker.summary = CreateSummary(tracker, mover)
end

-- The dock: NeedRoll's own frame on UIParent, anchored to the pane when it shows. Not movable
-- itself, and its empty room takes no mouse. Its buttons: pop out, reset, move and, in local
-- checkouts, map.
local function CreateDock()
    local dock = CreateFrame("Button", nil, UIParent)
    BuildTracker(dock, nil)
    dock.popOutButton = NewIconButton(dock.controls, DOCK_ART.popOut, TEXT.popOut, TEXT.popOutHint, function()
        RunTracker.SetDockOff(true)
    end)
    dock.moveButton = NewIconButton(dock.controls, DOCK_ART.toLeft, TEXT.toLeft, TEXT.toLeftHint, function()
        RunTracker.SetDockSide(dock.side == "left" and "top" or "left")
    end)
    dock.moveButton:SetSize(DOCK.MOVE_BUTTON, DOCK.MOVE_BUTTON)
    dock.resetButton = NewResetButton(dock.controls)
    dock.controlButtons = { dock.popOutButton, dock.resetButton, dock.moveButton }
    --[==[@debug@
    dock.mapButton = NewMapButton(dock.controls, dock)
    table.insert(dock.controlButtons, dock.mapButton)
    --@end-debug@]==]
    dock:EnableMouse(false)
    dock:Hide()
    return dock
end

-- The line: the same frame, LINE.WIDTH wide, on UIParent, so it hides with the rest of the
-- interface (Alt+Z) and keeps the interface's scale; kept on the screen however far it is dragged.
-- Its buttons: dock (in the pop-out button's place), reset and, in local checkouts, map.
local function CreateLine()
    local line = CreateFrame("Button", nil, UIParent)
    line:SetWidth(LINE.WIDTH)
    line:SetClampedToScreen(true)
    line:SetMovable(true)
    line:RegisterForDrag("LeftButton")
    line:SetScript("OnDragStart", StartLineDrag)
    line:SetScript("OnDragStop", StopLineDrag)
    line:SetScript("OnHide", StopLineDrag)
    PlaceLine(line)
    BuildTracker(line, line)
    line.dockButton = NewIconButton(line.controls, DOCK_ART.dockBack, TEXT.dockBack, TEXT.dockBackHint, function()
        RunTracker.SetDockOff(false)
    end)
    line.resetButton = NewResetButton(line.controls)
    line.controlButtons = { line.dockButton, line.resetButton }
    --[==[@debug@
    line.mapButton = NewMapButton(line.controls, line)
    table.insert(line.controlButtons, line.mapButton)
    --@end-debug@]==]
    line:Hide()
    return line
end

-- Writes `placeName` on the header's first line whole (TITLE_FONTS), in the room the fold button
-- leaves it, and sizes the header to fit both lines. Returns the header's height. `tracker` is the
-- dock or the line.
function RunTracker.LayOutHeader(tracker, placeName)
    local width = tracker:GetWidth() - DOCK.HEADER_INSET * 2 - DOCK.FOLD_BUTTON - DOCK.ICON_GAP
    local title = tracker.title
    title:SetWidth(width)
    title:SetWordWrap(false)
    local fits = DevKit.FitOneLine(title, placeName, width, TITLE_FONTS)
    local titleHeight = DOCK.TITLE_LINE
    if not fits then
        title:SetWordWrap(true)
        title:SetMaxLines(0)
        titleHeight = math.ceil(title:GetStringHeight()) + DOCK.TITLE_WRAP_PAD
    end
    tracker.titleLine:SetHeight(titleHeight)
    local headerHeight = titleHeight + DOCK.CONTROL_LINE + DOCK.CONTROL_PAD
    tracker.header:SetHeight(headerHeight)
    return headerHeight
end

-- The count's fonts, and the summary's: the tracker's line font, then the game's small white, so
-- it's never cut off beside the header's buttons or in the summary's bar.
local COUNT_FONTS = { "ObjectiveTrackerLineFont", "GameFontHighlight", "GameFontHighlightSmall" }

-- Lines up the shown buttons of the header's second line (tracker.controlButtons) from its right,
-- DOCK.ICON_GAP apart, or a button's own button.gapRight from the one at its right. Returns the
-- leftmost, nil when none shows.
local function LayOutControls(tracker)
    local leftmost
    for _, button in ipairs(tracker.controlButtons) do
        if button:IsShown() then
            button:ClearAllPoints()
            if leftmost then
                button:SetPoint("RIGHT", leftmost, "LEFT", -(button.gapRight or DOCK.ICON_GAP), 0)
            else
                button:SetPoint("RIGHT", -DOCK.HEADER_INSET, 0)
            end
            leftmost = button
        end
    end
    return leftmost
end

-- Where the count's room ends on the screen: DOCK.COUNT_GAP short of `leftmost`, the leftmost button
-- shown on its line, or with none the header's right inset. Nil while the tracker isn't laid out yet.
local function CountRoomEnd(tracker, leftmost)
    if leftmost then
        local left = leftmost:GetLeft()
        return left and left - DOCK.COUNT_GAP
    end
    local right = tracker.controls:GetRight()
    return right and right - DOCK.HEADER_INSET
end

-- Writes the count on the header's second line whole, in the room left of its buttons, in the
-- tracker's grey.
local function ShowCount(tracker, run)
    local count, leftmost = tracker.count, LayOutControls(tracker)
    count:ClearAllPoints()
    count:SetPoint("LEFT", DOCK.HEADER_INSET, 0)
    if leftmost then
        count:SetPoint("RIGHT", leftmost, "LEFT", -DOCK.COUNT_GAP, 0)
    else
        count:SetPoint("RIGHT", -DOCK.HEADER_INSET, 0)
    end
    local roomEnd, countLeft = CountRoomEnd(tracker, leftmost), count:GetLeft()
    local room = roomEnd and countLeft and roomEnd - countLeft or math.huge
    DevKit.FitOneLine(count, KilledText(run), room, COUNT_FONTS)
    count:SetTextColor(unpack(DOCK_COLOR.left))
    FitRunText(tracker.countTarget, run)
end

-- The summary bar's height for `lineCount` lines.
local function SummaryHeight(lineCount)
    return DOCK.SUMMARY_PAD * 2 + lineCount * DOCK.SUMMARY_LINE
end

-- Writes `run`'s summary (SummaryTexts) on the tracker's summary bar, its top `top` under the
-- tracker's, each line whole in the room across the bar (COUNT_FONTS). Returns the bar's height;
-- with nothing to show it hides, and returns 0.
local function ShowSummary(tracker, run, top)
    local summary, texts = tracker.summary, SummaryTexts(run)
    summary:SetShown(#texts > 0)
    if #texts == 0 then return 0 end
    summary:ClearAllPoints()
    summary:SetPoint("TOPLEFT", 0, -top)
    summary:SetPoint("TOPRIGHT", 0, -top)
    summary:SetHeight(SummaryHeight(#texts))
    local room = tracker:GetWidth() - DOCK.HEADER_INSET * 2
    for i, line in ipairs(summary.lines) do
        local text = texts[i]
        line:SetShown(text ~= nil)
        line.target:SetShown(text ~= nil)
        if text then
            line:SetWidth(room)
            DevKit.FitOneLine(line, text, room, COUNT_FONTS)
            line:SetTextColor(unpack(DOCK_COLOR.left))
            FitRunText(line.target, run)
        end
    end
    return summary:GetHeight()
end

-- Fills `tracker` (the dock or the line) for `run` and sizes it: the place and its count in the
-- header, the bosses' faces under it, fitted to its width (FacesPerRow), and the summary bar at
-- the bottom. Folded by its own button the faces go and the summary moves up under the header;
-- with the game's pane collapsed by the pane's, it is its header alone. Returns the height that
-- must fit over the pane: with the faces, folded or not, and with the summary at its largest while
-- Run value or Run reputation is on, so neither folding nor a summary line arriving switches the
-- dock and the line; the header's alone with the game's pane collapsed, as the pane is then.
local function FillTracker(tracker, run, isPaneCollapsed)
    tracker.run = run
    local headerHeight = RunTracker.LayOutHeader(tracker, RunPage.PlaceName(run))
    FitRunText(tracker.titleTarget, run)
    --[==[@debug@
    tracker.hasMap = HasRunMap(run)
    tracker.mapButton:SetShown(tracker.hasMap)
    --@end-debug@]==]
    ShowCount(tracker, run)
    local hasFaces = not isPaneCollapsed and #RunPage.TrackBosses(run) > 0
    local isFolded = ns.db.runDockCollapsed == true
    tracker.foldButton:SetShown(hasFaces)
    SetFoldArt(tracker.foldButton, not isFolded)
    tracker.progress:SetShown(hasFaces and not isFolded)
    local facesHeight = 0
    if hasFaces then
        local rowWidth = tracker:GetWidth() - DOCK.LINE_LEFT - DOCK.HEADER_INSET
        local _, height = ShowFaces(tracker.faces, run, rowWidth > 0 and rowWidth or nil)
        tracker.progress:SetHeight(height)
        facesHeight = DOCK.FACES_TOP + height
    end
    if isPaneCollapsed then
        tracker.summary:Hide()
        tracker:SetHeight(headerHeight)
        return headerHeight
    end
    local shownAbove = headerHeight + (isFolded and 0 or facesHeight)
    local summaryHeight = ShowSummary(tracker, run, shownAbove + DOCK.SUMMARY_GAP)
    local shownBelow = summaryHeight > 0 and DOCK.SUMMARY_GAP + summaryHeight
        or (hasFaces and not isFolded and DOCK.BOTTOM_PAD or 0)
    tracker:SetHeight(shownAbove + shownBelow)
    local roomBelow = IsSummaryOn() and DOCK.SUMMARY_GAP + SummaryHeight(DOCK.SUMMARY_LINES)
        or (hasFaces and DOCK.BOTTOM_PAD or 0)
    return headerHeight + facesHeight + roomBelow
end

-- Draws the line for `run`, where it hangs. Its dock button shows while a pane does (`canDock`),
-- whatever the reason the run isn't docked: with no room there, its click says so. Not dragged
-- anywhere, it is hung beside the minimap again each time (PlaceLine), as a UI addon may place the
-- minimap after login and Edit Mode can move it; never while the player is dragging it.
local function ShowLine(run, canDock)
    local line = RunTracker.line or CreateLine()
    RunTracker.line = line
    if not ns.db.runLinePoint and not line.isDragging then PlaceLine(line) end
    line.dockButton:SetShown(canDock)
    line:Show()
    FillTracker(line, run, false)
end

-- How much room is over the pane for the dock, in the interface's units (the dock's own), after
-- DOCK.GAP; and what limits it: "the screen's top" or "the minimap" when the minimap sits over
-- the pane. Measured on the screen (GetEffectiveScale), as Edit Mode can size the pane apart
-- from the rest of the interface. Nil while the pane isn't laid out yet.
local function RoomAbove(pane)
    local paneTop, paneLeft, paneRight = pane:GetTop(), pane:GetLeft(), pane:GetRight()
    if not (paneTop and paneLeft and paneRight) then return nil end
    local paneScale, screenScale = pane:GetEffectiveScale(), UIParent:GetEffectiveScale()
    paneTop, paneLeft, paneRight = paneTop * paneScale, paneLeft * paneScale, paneRight * paneScale
    local ceiling, limit = UIParent:GetTop() * screenScale, TEXT.screenTop
    if Minimap:IsVisible() then
        local mapScale = Minimap:GetEffectiveScale()
        local isOverPane = Minimap:GetLeft() * mapScale < paneRight and Minimap:GetRight() * mapScale > paneLeft
            and Minimap:GetTop() * mapScale > paneTop
        local mapBottom = math.max(Minimap:GetBottom() * mapScale, paneTop)
        if isOverPane and mapBottom < ceiling then ceiling, limit = mapBottom, TEXT.minimap end
    end
    return (ceiling - paneTop) / screenScale - DOCK.GAP, limit
end

-- Whether a dock `width` by `height` fits at the pane's left: on the screen and clear of the
-- minimap; and the room left of the pane, in the interface's units, after DOCK.SIDE_GAP. Measured on
-- the screen as RoomAbove is.
local function FitsLeft(pane, width, height)
    local paneTop, paneLeft = pane:GetTop(), pane:GetLeft()
    if not (paneTop and paneLeft) then return false, 0 end
    local paneScale, screenScale = pane:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local right = paneLeft * paneScale - DOCK.SIDE_GAP * screenScale
    local left, top = right - width * screenScale, paneTop * paneScale
    local bottom = top - height * screenScale
    local room = right / screenScale
    if left < 0 or bottom < 0 then return false, room end
    if not Minimap:IsVisible() then return true, room end
    local mapScale = Minimap:GetEffectiveScale()
    local isClearOfMap = Minimap:GetRight() * mapScale <= left or Minimap:GetLeft() * mapScale >= right
        or Minimap:GetTop() * mapScale <= bottom or Minimap:GetBottom() * mapScale >= top
    return isClearOfMap, room
end

-- Fills the dock at `side` of `pane` and measures whether it fits there (its height with the
-- faces, folded or not): above, the room over the pane; at the left, beside it. Notes what it
-- found in `status`.
local function TrySide(dock, run, pane, side, status)
    AnchorDock(dock, pane, side)
    local isPaneCollapsed = pane.IsCollapsed ~= nil and pane:IsCollapsed() == true
    local needed = FillTracker(dock, run, isPaneCollapsed)
    if side == "top" then
        local room, limit = RoomAbove(pane)
        status.needs, status.has, status.limit = needed, room, limit
        return room ~= nil and room >= needed
    end
    local fits, room = FitsLeft(pane, dock:GetWidth(), needed)
    status.leftNeeds, status.leftHas = dock:GetWidth(), room
    return fits
end

-- Draws the dock for `run` when a pane shows and there's room on it; returns whether it did. It
-- goes where the player put it (NeedRollDB.runDockSide: above the pane, or "left"); above with no
-- room there, at the left instead, the choice kept for when room comes back. Notes what it found
-- for /nr runs dock (RunTracker.dockStatus).
local function ShowDock(run)
    local pane = ObjectivePane()
    local chosen = ns.db.runDockSide == "left" and "left" or "top"
    RunTracker.dockStatus = { pane = pane, isOff = ns.db.runDockOff == true, chosen = chosen }
    if not pane or ns.db.runDockOff then return false end
    local dock = RunTracker.dock or CreateDock()
    RunTracker.dock = dock
    local status = RunTracker.dockStatus
    local sides = chosen == "left" and { "left" } or { "top", "left" }
    for _, side in ipairs(sides) do
        if TrySide(dock, run, pane, side, status) then
            status.isDocked, status.side = true, side
            SetMoveArt(dock.moveButton, side)
            dock:Show()
            return true
        end
    end
    return false
end

-- One line on where the run's progress shows and why, for /nr runs dock: the pane the dock
-- found, and whether it docked or how much room it lacked; or each pane's state when none shows.
-- It reads what the last RunTracker.Refresh() found, so callers refresh first. A test seam in a
-- release: nothing there prints it, but the smoke tests' packaged run checks the dock with it.
function RunTracker.DockStatusText()
    local status = RunTracker.dockStatus
    if not status then return TEXT.dockNoRun end
    local paneName = status.pane and status.pane:GetName()
    local aboveHas = status.has and math.floor(status.has) or 0
    local leftHas = status.leftHas and math.floor(status.leftHas) or 0
    if status.isDocked and status.side == "top" then return TEXT.dockAbove:format(paneName) end
    if status.isDocked and status.chosen == "left" then return TEXT.dockLeft:format(paneName) end
    if status.isDocked then
        return TEXT.dockLeftNoRoomAbove:format(paneName, math.ceil(status.needs), aboveHas, status.limit or "")
    end
    if status.isOff and status.pane then return TEXT.dockOff:format(paneName) end
    if status.pane and status.chosen == "left" then
        return TEXT.dockNoRoomLeft:format(paneName, math.ceil(status.leftNeeds), leftHas)
    end
    if status.pane then
        return TEXT.dockNoRoom:format(paneName, math.ceil(status.needs), aboveHas, status.limit or "",
            math.ceil(status.leftNeeds), leftHas)
    end
    local states = {}
    for _, name in ipairs(PANE_NAMES) do
        local pane = _G[name]
        local state = (not pane and TEXT.paneMissing) or (not pane:IsVisible() and TEXT.paneHidden) or TEXT.paneParked
        table.insert(states, name .. " " .. state)
    end
    return TEXT.dockNoPane:format(table.concat(states, ", "))
end

-- Settings: the run's progress (the dock or the line) and the cards, each its own switch, and
-- neither while Run tracking is off. Settings' Run progress position and Kill card position ask
-- these too.
local function IsProgressOn()
    return Runs:IsOn() and ns.db.runProgressLine ~= false
end
RunTracker.IsProgressOn = IsProgressOn

local function AreCardsOn()
    return Runs:IsOn() and ns.db.runKillCards ~= false
end
RunTracker.AreCardsOn = AreCardsOn

-- The dock or the line -------------------------------------------------------------
-- The run the tracker shows: the run the player is in, or the demo's current one; nil while
-- Settings hides the run's progress.
local function ShownRun()
    if not IsProgressOn() then return nil end
    local run = Runs:Current()
    if run and (Runs:IsInside(run) or Runs:IsDemo()) then return run end
end

-- Draws the run it shows now on the dock when it can, else on the line; never both. With no run
-- to show, hides both.
function RunTracker.Refresh()
    RunTracker.dockStatus = nil
    local run = ns.db and ShownRun()
    local isDocked = run ~= nil and ShowDock(run)
    if not isDocked and RunTracker.dock then RunTracker.dock:Hide() end
    if run and not isDocked then
        ShowLine(run, ObjectivePane() ~= nil)
    elseif RunTracker.line then
        RunTracker.line:Hide()
    end
    --[==[@debug@
    if ns.RunMap then ns.RunMap.FollowTracker(run) end
    --@end-debug@]==]
end

-- Tells the player in chat that the run's progress couldn't go where they clicked, after
-- RunTracker.Refresh(). Both buttons show only while an Objectives pane does, and a pane showing
-- or hiding refreshes them, so it's room that was missing: docked at the pane's left instead of
-- above it, or not docked at all and on the line.
local function PrintDockMiss()
    local status = RunTracker.dockStatus
    ns:Print(status and status.isDocked and TEXT.dockStaysLeft or TEXT.dockNoRoomHere)
end

-- The move button: the dock above the pane ("top") or at its left ("left"), remembered
-- (NeedRollDB.runDockSide). When it can't go there, says so in chat.
function RunTracker.SetDockSide(side)
    GameTooltip:Hide()
    ns.db.runDockSide = side == "left" and "left" or nil
    RunTracker.Refresh()
    local status = RunTracker.dockStatus
    if not (status and status.isDocked and status.side == side) then PrintDockMiss() end
end

-- The pop-out button (`isOff` true) and the line's dock button (false): the run's progress off
-- the Objectives pane by choice, remembered (NeedRollDB.runDockOff), or back onto it. Back on with
-- no room there, says so in chat.
function RunTracker.SetDockOff(isOff)
    GameTooltip:Hide()
    ns.db.runDockOff = isOff or nil
    RunTracker.Refresh()
    if not isOff and not (RunTracker.dock and RunTracker.dock:IsShown()) then PrintDockMiss() end
end

-- Watches each pane, the game's and the replacements, once it exists (Blizzard_ObjectiveTracker
-- and those addons may load after NeedRoll), for what moves the run between the dock and the
-- line: a pane showing or hiding, the game pane's fold button, and Edit Mode closing (where the
-- player may have moved it). Post-hooks only, which run after the game's own code without
-- touching it.
local function WatchPane(pane)
    RunTracker.watchedPanes = RunTracker.watchedPanes or {}
    if not pane or RunTracker.watchedPanes[pane] then return end
    RunTracker.watchedPanes[pane] = true
    pane:HookScript("OnShow", RunTracker.Refresh)
    pane:HookScript("OnHide", RunTracker.Refresh)
    if pane.SetCollapsed then hooksecurefunc(pane, "SetCollapsed", RunTracker.Refresh) end
end

local function WatchObjectivePanes()
    for _, name in ipairs(PANE_NAMES) do WatchPane(_G[name]) end
    if EditModeManagerFrame and not RunTracker.isWatchingEditMode then
        RunTracker.isWatchingEditMode = true
        EditModeManagerFrame:HookScript("OnHide", RunTracker.Refresh)
    end
end

-- The cards ----------------------------------------------------------------------------
-- A pill on a card: a click closes the card and runs `onClick`; a right-click only closes it,
-- as anywhere on the card.
local function NewCardPill(card, label, onClick)
    local pill = Theme:Pill(card)
    pill:SetLabel(label)
    pill:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    pill:SetScript("OnClick", function(_, button)
        card:Hide()
        if button ~= "RightButton" and onClick then onClick() end
    end)
    return pill
end

-- The cloud's three columns (`firstEdge` "LEFT", `lastEdge` "RIGHT") or rows ("TOP", "BOTTOM"): the
-- fade at one edge of the card, the middle, and the fade at the other. Each says which of the card's
-- edges it starts and ends at, how far right of (or down from) them, and the part of the soft dot it
-- shows. A fade shows half of the dot; the middle stretches the dot's very middle, its full strength.
local function CloudSpans(firstEdge, lastEdge, reach, fade)
    local inset = fade - reach
    return {
        { from = firstEdge, fromOffset = -reach, to = firstEdge, toOffset = inset, dotFrom = 0, dotTo = 0.5 },
        { from = firstEdge, fromOffset = inset, to = lastEdge, toOffset = -inset, dotFrom = 0.5, dotTo = 0.5 },
        { from = lastEdge, fromOffset = -inset, to = lastEdge, toOffset = reach, dotFrom = 0.5, dotTo = 1 },
    }
end

-- The kill card's cloud (KILL_CLOUD): nine pieces of one soft dot, so its corners are round. Each
-- hangs from the card's edges, so the cloud follows the card's height by itself. Under everything
-- else on the card, the panel behind it while it's placed too.
local function AddCloud(card)
    local columns = CloudSpans("LEFT", "RIGHT", KILL_CLOUD.REACH_X, KILL_CLOUD.FADE_X)
    local rows = CloudSpans("TOP", "BOTTOM", KILL_CLOUD.REACH_Y, KILL_CLOUD.FADE_Y)
    card.cloud = {}
    for _, row in ipairs(rows) do
        for _, column in ipairs(columns) do
            local piece = card:CreateTexture(nil, "BACKGROUND", nil, -8)
            piece:SetTexture(Theme.media.softDot)
            piece:SetTexCoord(column.dotFrom, column.dotTo, row.dotFrom, row.dotTo)
            piece:SetVertexColor(0, 0, 0, KILL_CLOUD.ALPHA)
            -- Left where they fall between screen pixels: rounded each by itself, two pieces could
            -- part or overlap by a pixel, which shows as a line.
            piece:SetSnapToPixelGrid(false)
            piece:SetTexelSnappingBias(0)
            piece:SetPoint("TOPLEFT", card, row.from .. column.from, column.fromOffset, -row.fromOffset)
            piece:SetPoint("BOTTOMRIGHT", card, row.to .. column.to, column.toOffset, -row.toOffset)
            table.insert(card.cloud, piece)
        end
    end
end

-- The kill card's close cross, at the right end of its title's line on a dark round disc.
local function AddCloseCross(card)
    local cross = Theme:CloseButton(card, KILL.CLOSE_SIZE, card.colors)
    cross:SetPoint("LEFT", card.title, "LEFT", KILL.WIDTH - KILL.CLOSE_SIZE, 0)
    cross.disc = cross:CreateTexture(nil, "BACKGROUND")
    cross.disc:SetTexture(Theme.roundMask)
    cross.disc:SetVertexColor(0, 0, 0, KILL.CLOSE_DISC_ALPHA)
    cross.disc:SetAllPoints()
    cross:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    cross:SetScript("OnClick", function() card:Hide() end)
    cross:Hide()
    card.closeCross = cross
end

-- Each frame while the kill card shows: its close cross shows only while the mouse is over the card,
-- and never while the card is being placed. Asked each frame, as its countdown does, since the faces
-- and View run take the mouse from the card.
local function ShowCrossOnHover(card)
    card.closeCross:SetShown(not card.isPlacing and card:IsMouseOver())
end

-- The kill card's parts; ShowKill fills and places them, as the run's rows of faces decide. Its
-- title (DevKit.PlainCard's) is the place's name.
local function CreateKillCard()
    local card = DevKit.PlainCard(KILL.WIDTH, KILL.SHOW_SECONDS)
    local fonts, colors = card.fonts, card.colors
    AddCloud(card)
    card.count = DevKit.CardText(card, fonts.small, colors.muted)
    card.count:SetPoint("BOTTOMRIGHT", card.title, "BOTTOMLEFT", KILL.WIDTH - KILL.CLOSE_SIZE - KILL.CLOSE_GAP, 0)
    AddCloseCross(card)
    card.faces = NewFaceRow(card, CARD_FACES, function() card:Hide() end)
    card.viewRun = NewCardPill(card, TEXT.viewRun, function() OpenRun(card.run) end)
    card.viewRun:SetHeight(KILL.PILL_HEIGHT)
    card.viewRun.text:SetFontObject(fonts.small)
    card.viewRun:SetLabel(TEXT.viewRun) -- as wide as its word is in that font
    card.viewRun:Paint()                -- the font brought its own color
    DevKit.AddTextShadow(card.viewRun.text)
    -- "<boss> down" and the winner's line: long ones step down from `body` to `small`.
    card.lineFonts = { fonts.body, fonts.small }
    card.bossDown = DevKit.CardText(card, fonts.body, colors.text)
    card.bossDown:SetPoint("RIGHT", card.viewRun, "LEFT", -KILL.PILL_GAP, 0)
    card.winner = DevKit.CardText(card, fonts.body, colors.text)
    card.winner:SetWidth(KILL.WIDTH)
    card.winner:SetWordWrap(true)
    card.winner:SetMaxLines(KILL.WINNER_LINES)
    card:HookScript("OnUpdate", ShowCrossOnHover)
    -- In place of the plain card's right-click only: a click of either button closes it.
    card:SetScript("OnMouseUp", function(self, button)
        if IsLeftOrRight(button) then self:Hide() end
    end)
    return card
end

-- The intro's words under its title; Got it and View run at its bottom right.
local function CreateIntroCard()
    local card = DevKit.StyledCard(INTRO.WIDTH, nil)
    card.title:SetText(TEXT.introTitle)
    card.text = Theme:Text(card, card.fonts.body)
    card.text:SetPoint("TOPLEFT", card.subtitle, "TOPLEFT")
    card.text:SetPoint("RIGHT", -PAD, 0)
    card.text:SetJustifyH("LEFT")
    card.text:SetWordWrap(true)
    card.text:SetText(TEXT.introText)
    Theme:SetTextColor(card.text, card.colors.text)
    card.viewRun = NewCardPill(card, TEXT.viewRun, function() OpenRun(Runs:Current()) end)
    card.viewRun:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    card.gotIt = NewCardPill(card, TEXT.gotIt)
    card.gotIt:SetPoint("RIGHT", card.viewRun, "LEFT", -PILL_GAP, 0)
    card:SetHeight(INTRO.HEIGHT)
    return card
end

-- Each card in the style NeedRoll's window uses (DevKit.CardsBySkin).
local KillCardInStyle = DevKit.CardsBySkin(CreateKillCard)
local IntroCardInStyle = DevKit.CardsBySkin(CreateIntroCard)

-- The kill's index in its run's kills, which its drops name; nil if a split moved it away.
local function KillIndex(run, kill)
    for i, each in ipairs(run.kills) do
        if each == kill then return i end
    end
end

-- Hangs `region` from the card's left edge, its top `top` down; returns how far down its bottom
-- is, `height` under that.
local function PlaceDown(card, region, top, height)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", card, "TOPLEFT", 0, -top)
    return top + height
end

-- The place's name at the card's top left, as wide as the count and the close cross's spot at its
-- right leave it, and the divider under it. Returns how far down the divider's bottom is.
local function ShowPlace(card)
    card.count:SetText(CountText(card.run))
    local width = KILL.WIDTH - KILL.CLOSE_SIZE - KILL.CLOSE_GAP - card.count:GetUnboundedStringWidth()
        - KILL.COUNT_GAP
    return DevKit.ShowPlainTitle(card, RunPage.PlaceName(card.run), width, KILL.DIVIDER_GAP)
end

-- View run `top` down the card at its right, and "<boss> down" at its left, its middle on the
-- pill's. Returns how far down the pill's bottom is.
local function ShowBossDown(card, top)
    card.viewRun:ClearAllPoints()
    card.viewRun:SetPoint("TOPRIGHT", card, "TOPRIGHT", 0, -top)
    card.bossDown:SetPoint("LEFT", card, "TOPLEFT", 0, -top - KILL.PILL_HEIGHT / 2)
    local width = KILL.WIDTH - card.viewRun:GetWidth() - KILL.PILL_GAP
    DevKit.FitCardText(card.bossDown, TEXT.killTitle:format(RunPage.BossName(card.run, card.kill)), width,
        card.lineFonts, card.colors.text)
    return top + KILL.PILL_HEIGHT
end

-- The winner's line `top` down the card, and the card's height under it: room for one line of `body`
-- whether or not a roll has settled, more only for a winner too long for one line of `small`.
local function ShowWinner(card, top)
    local run, winner = card.run, card.winner
    local killIndex = KillIndex(run, card.kill)
    local drop = killIndex and LastWonDrop(run, killIndex)
    winner:SetFontObject(card.fonts.body)
    local height = Theme:LineHeight(winner)
    local fitsOneLine = DevKit.FitCardText(winner, drop and WinnerText(run, drop) or "", KILL.WIDTH,
        card.lineFonts, card.colors.text)
    if not fitsOneLine then height = Theme:LineHeight(winner) * KILL.WINNER_LINES end
    card:SetHeight(PlaceDown(card, winner, top, height))
end

-- Fills the kill card for its run and kill, laid out top to bottom (KILL), its height following
-- the rows of faces. Its winner's line stays empty until a drop of the kill has a winner.
local function ShowKill(card)
    local bottom = ShowPlace(card)
    local _, facesHeight = ShowFaces(card.faces, card.run, KILL.WIDTH)
    bottom = PlaceDown(card, card.faces, bottom + KILL.FACES_GAP, facesHeight)
    bottom = ShowBossDown(card, bottom + KILL.BOSS_GAP)
    ShowWinner(card, bottom + KILL.WINNER_GAP)
end

-- Fades in the kill card for `kill` of `run` where the player put it (NeedRollDB.runKillCardSpot;
-- unset: under the zone's name), in place of any card on show; one being placed is done with.
function RunTracker.ShowKillCard(run, kill)
    if RunTracker.introCard then RunTracker.introCard:Hide() end
    RunTracker.StopPlacingKillCard()
    local card = KillCardInStyle()
    RunTracker.killCard = card
    card.run, card.kill = run, kill
    ShowKill(card)
    DevKit.FadeInCard(card, ns.db.runKillCardSpot)
end

-- Fades in the intro card, in place of any card on show.
function RunTracker.ShowIntro()
    if RunTracker.killCard then RunTracker.killCard:Hide() end
    local card = IntroCardInStyle()
    RunTracker.introCard = card
    DevKit.FadeInCard(card)
end

function RunTracker.HideCards()
    if RunTracker.killCard then RunTracker.killCard:Hide() end
    if RunTracker.introCard then RunTracker.introCard:Hide() end
end

-- Placing the kill card -------------------------------------------------------------------
-- Settings' Kill card position: Move shows a kill card that stays until done, a dark rounded panel
-- behind it so its edges show and the hint under it. A cover over it all takes the mouse, so its
-- faces and View run don't: a left-drag moves the card, and a right-click, Settings' Done, leaving
-- Settings or a real kill coming in ends placing. Where it stands then is saved, as shares of the
-- screen (DevKit.CardSpot), and every kill card shows there after. A plain frame, so all of it
-- works in combat.

-- With no kill of the player's own to show, the card being placed shows a made-up run of this
-- dungeon with its first SAMPLE_KILLS bosses down, so it is as tall as a real one. Never saved.
local SAMPLE_PLACE = "BRD"   -- Blackrock Depths: two rows of faces, as the places with the most bosses
local SAMPLE_KILLS = 2

local function SampleRun()
    local instance = ns.Data:Get(SAMPLE_PLACE)
    local now = time()
    local run = { instance = SAMPLE_PLACE, name = instance.name, type = "party", startedAt = now,
        lastSeenAt = now, visits = {}, roster = {}, kills = {}, drops = {} }
    for _, encounter in ipairs(instance.encounters) do
        if #run.kills == SAMPLE_KILLS then break end
        if ns.Data:CountsForClear(instance, encounter) then
            table.insert(run.kills, { at = now, npcs = { encounter.npc }, boss = encounter.id, from = "encounter" })
        end
    end
    return run
end

-- The run with a kill whose card shows while placed: the run the player is in when it has one,
-- else the latest saved run with a kill, else the made-up one (SampleRun).
local function RunWithKill()
    local current = Runs:Current()
    if current and Runs:IsInside(current) and #current.kills > 0 then return current end
    local runs = Runs:List()
    for i = #runs, 1, -1 do
        if #runs[i].kills > 0 then return runs[i] end
    end
    return SampleRun()
end

-- The kill the card shows while placed: the latest of RunWithKill's run.
local function SampleKill()
    local run = RunWithKill()
    return run, run.kills[#run.kills]
end

-- At the drag's end, where the card stands is saved, and it hangs from there.
local function StopCardDrag(card)
    if not card.isDragging then return end
    card.isDragging = nil
    card:StopMovingOrSizing()
    ns.db.runKillCardSpot = DevKit.CardSpot(card)
    DevKit.PlaceCard(card, ns.db.runKillCardSpot)
end

-- The panel behind a kill card and the cover over it, both hidden until placing starts. Hiding the
-- card (a right-click, Done, a fade) ends placing.
local function AddPlacing(card)
    card:SetMovable(true)
    card.placingBackdrop = AddDarkBackdrop(card)
    card.placingBackdrop:ClearAllPoints()
    card.placingBackdrop:SetPoint("TOPLEFT", -PLACING.PAD, PLACING.PAD)
    card.placingBackdrop:SetPoint("BOTTOMRIGHT", PLACING.PAD, -PLACING.PAD)
    local cover = CreateFrame("Frame", nil, card)
    cover:SetAllPoints(card.placingBackdrop)
    cover:SetFrameLevel(card:GetFrameLevel() + PLACING.COVER_LEVELS)
    cover:EnableMouse(true)
    cover:RegisterForDrag("LeftButton")
    cover:SetScript("OnDragStart", function()
        card.isDragging = true
        card:StartMoving()
    end)
    cover:SetScript("OnDragStop", function() StopCardDrag(card) end)
    cover:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then card:Hide() end
    end)
    cover.hint = DevKit.CardText(cover, card.fonts.small, card.colors.text)
    cover.hint:SetPoint("TOP", cover, "BOTTOM", 0, -PLACING.HINT_GAP)
    cover.hint:SetText(TEXT.placeHint)
    card.placingCover = cover
    card:HookScript("OnHide", function()
        if not card.isPlacing then return end
        StopCardDrag(card)
        card.isPlacing = nil
        card.placingBackdrop:Hide()
        cover:Hide()
        card.showSeconds = KILL.SHOW_SECONDS
        RefreshSettingsPage()
    end)
end

function RunTracker.IsPlacingKillCard()
    local card = RunTracker.killCard
    return card ~= nil and card.isPlacing == true and card:IsShown()
end

-- Settings' Move: a kill card where cards show now, held there (no fade-out) to drag.
function RunTracker.PlaceKillCard()
    RunTracker.ShowKillCard(SampleKill())
    local card = RunTracker.killCard
    if not card.placingCover then AddPlacing(card) end
    card.isPlacing = true
    card.showSeconds = nil
    card.placingBackdrop:Show()
    card.placingCover:Show()
end

-- Settings' Done, and leaving Settings: the card being placed goes, where it stands saved.
function RunTracker.StopPlacingKillCard()
    if RunTracker.IsPlacingKillCard() then RunTracker.killCard:Hide() end
end

-- Settings' Reset: kill cards show under the zone's name again, the one on show too.
function RunTracker.ResetKillCardSpot()
    ns.db.runKillCardSpot = nil
    local card = RunTracker.killCard
    if card and card:IsShown() then DevKit.PlaceCard(card, nil) end
end

-- A Settings switch changed: Run tracking starts or ends the stay inside
-- (Runs:FollowTrackingSwitch), the line follows at once, and cards turned off go away.
function RunTracker.ApplySettings()
    Runs:FollowTrackingSwitch()
    RunTracker.Refresh()
    if not AreCardsOn() then RunTracker.HideCards() end
end

-- When it shows ----------------------------------------------------------------------
-- The first loading screen into a dungeon or raid with the tracker present shows the intro
-- card, once per account. Core/Runs.lua's own PLAYER_ENTERING_WORLD handler, registered
-- before this one, has already started or continued the run by then.
local function ShowIntroOnce()
    if ns.db.runIntroShown or not AreCardsOn() then return end
    local run = Runs:Current()
    if not (run and Runs:IsInside(run)) then return end
    ns.db.runIntroShown = true
    RunTracker.ShowIntro()
end

ns:On("PLAYER_ENTERING_WORLD", function()
    if not ns.db then return end
    WatchObjectivePanes()
    RunTracker.Refresh()
    ShowIntroOnce()
end)

-- The addons that bring a pane, should they load after NeedRoll (their frames may come later
-- still: the loading screen's PLAYER_ENTERING_WORLD looks again).
local PANE_ADDONS = { Blizzard_ObjectiveTracker = true, FlareUI = true }

ns:On("ADDON_LOADED", function(loadedAddon)
    if not (PANE_ADDONS[loadedAddon] and ns.db) then return end
    WatchObjectivePanes()
    RunTracker.Refresh()
end)

-- A new interface scale moves the pane's top on the screen, so the room over it changes.
ns:On("UI_SCALE_CHANGED", function()
    if ns.db then RunTracker.Refresh() end
end)

Runs:OnChange(function()
    RunTracker.Refresh()
    local card = RunTracker.killCard
    if card and card:IsShown() then ShowKill(card) end
end)

Runs:OnKill(function(run, kill)
    if not AreCardsOn() or not Runs:IsInside(run) then return end
    RunTracker.ShowKillCard(run, kill)
end)
