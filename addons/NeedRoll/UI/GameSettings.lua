-- NeedRoll in the game's own Options > AddOns list (Blizzard's Settings panel): every setting
-- NeedRoll's Settings page offers (UI/Settings.lua), in the order it shows them. General holds
-- Language, each of the page's settings (ns.Settings.OPTIONS) and the key that opens NeedRoll;
-- Modules a checkbox per tab (ns.Modules, Core/Init.lua). A setting added to OPTIONS or a module
-- added to ns.Modules shows up here with no work of its own.
--
-- Each row reads and saves through the page's own code (an option's `current` and `pick`,
-- Modules:Chosen and Modules:Set), so both always hold the same NeedRollDB values and a change
-- here does what the page's would (the window restyles, the minimap button hides, the run
-- tracker follows). Blizzard calls a "proxy setting" for its value every time it draws the row,
-- so a change made on NeedRoll's page shows here the next time the panel draws NeedRoll's
-- category. NeedRoll never asks the panel to redraw (setting:NotifyUpdate, Settings.NotifyUpdate
-- or SettingsPanel's methods): that would run Blizzard's settings list from addon code, and the
-- game marks what addon code touches as tainted, which can stop the game's own options working
-- later. The other way, a change made here redraws NeedRoll's page if it shows
-- (Settings.RefreshOpenPage).
--
-- A client without Blizzard's Settings API gets no category; one missing an optional piece
-- (a row kind, indenting, hiding a row) only goes without that piece.
local _, ns = ...
local L = ns.L

local GameSettings = {}
ns.GameSettings = GameSettings

local CATEGORY_NAME = "NeedRoll"
-- Each setting's name in the game's list of settings: unique across every addon, and stable.
local VARIABLE_PREFIX = "NEEDROLL_"
-- The Language setting's value for "Game language" (ns.db.language nil): a setting's value can't be nil.
local GAME_LANGUAGE = "game"

-- Whether this client has the Settings API calls the category can't do without.
local function HasSettingsAPI()
    return Settings ~= nil and Settings.RegisterVerticalLayoutCategory ~= nil
        and Settings.RegisterAddOnCategory ~= nil and Settings.RegisterProxySetting ~= nil
        and Settings.CreateCheckbox ~= nil and Settings.CreateDropdown ~= nil
        and Settings.CreateControlTextContainer ~= nil
end

-- initializer:method(...) where this client's rows have that method; without it the row just
-- goes without (not indented, always shown, nothing refused).
local function CallIfPresent(initializer, method, ...)
    if initializer and initializer[method] then initializer[method](initializer, ...) end
end

-- A row's tooltip: `about`, then `extra` after a blank line; either may be missing.
local function JoinTooltip(about, extra)
    if about and extra then return about .. "\n\n" .. extra end
    return about or extra
end

-- A setting Blizzard's panel reads with `getValue` and saves with `setValue`. After a save,
-- NeedRoll's own Settings page is drawn again if it shows.
local function RegisterProxy(category, key, variableType, name, defaultValue, getValue, setValue)
    local function SaveAndRefreshPage(value)
        setValue(value)
        ns.Settings.RefreshOpenPage()
    end
    return Settings.RegisterProxySetting(category, VARIABLE_PREFIX .. key, variableType, name, defaultValue,
        getValue, SaveAndRefreshPage)
end

-- A section's heading in the list: General, Modules.
local function AddHeader(layout, title)
    if not CreateSettingsListSectionHeaderInitializer then return end
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(title))
end

-- NeedRoll's page settings -----------------------------------------------------------------

-- The choice the panel's Defaults button picks: the option's `default`, else its first choice.
local function DefaultChoice(option)
    return option.default or ns.Settings.Choices(option)[1]
end

-- A setting whose two choices are On/Off or Shown/Hidden is a checkbox; any other is a dropdown.
local function IsCheckboxOption(option)
    local names = ns.Settings.Choices(option)
    return #names == 2 and (names[1] == L["On"] or names[1] == L["Shown"])
end

-- A page setting's row shows while the page would show it: not `isHidden` (Share drops while drop
-- sharing is switched off for everyone) and, for a part of another setting, while its `needs` is
-- met (Run progress on screen while Run tracking is on). The panel asks every row's shown
-- predicates again after any change, so a row comes and goes as the one above it is switched;
-- it asks a row's modify predicates (greyed out or not) only when its own parent row changes,
-- which would leave Value counts (needing Run tracking and Run value) stale.
local function IsOptionShown(option)
    if option.isHidden and option.isHidden() then return false end
    return option.needs == nil or option.needs()
end

-- Checked is the first choice (On, Shown); unchecked the second.
local function AddCheckbox(category, option)
    local names = ns.Settings.Choices(option)
    local onName, offName = names[1], names[2]
    local setting = RegisterProxy(category, option.key, "boolean", option.label, DefaultChoice(option) == onName,
        function() return option.current() == onName end,
        function(isChecked) option.pick(isChecked and onName or offName) end)
    return Settings.CreateCheckbox(category, setting, JoinTooltip(option.about, option.tip))
end

-- The dropdown's choices as things are now (Window style lists ElvUI's only while ElvUI is
-- loaded), each saved by its name as shown.
local function ChoiceList(option)
    local container = Settings.CreateControlTextContainer()
    for _, name in ipairs(ns.Settings.Choices(option)) do container:Add(name, name) end
    return container:GetData()
end

local function AddDropdown(category, option)
    local setting = RegisterProxy(category, option.key, "string", option.label, DefaultChoice(option),
        option.current, option.pick)
    local function Choices() return ChoiceList(option) end
    return Settings.CreateDropdown(category, setting, Choices, JoinTooltip(option.about, option.tip))
end

-- The panel sets a button's text only as it draws the row. A click on a button whose text is out
-- of date (Done, though the kill card was put away with a right-click) only brings the text up
-- to date, so a click always does what the button said; any other click runs the action, then
-- shows what the button does now (Move turns to Done).
local function ActionClickHandler(action)
    return function(button)
        local label = ns.Settings.ActionLabel(action)
        if button:GetText() == label then
            action.click()
            label = ns.Settings.ActionLabel(action)
        end
        button:SetText(label)
        ns.Settings.RefreshOpenPage()
    end
end

-- A page setting with `actions` (Run progress position: Reset; Kill card position: Move and
-- Reset) is a row per action, each named for the setting, with the action's button. The page
-- greys a Reset out while there is nothing to reset; here it stays clickable (a click then does
-- nothing), because the panel would not light it up again when the line or card is moved while
-- the panel is open.
local function AddActionRows(layout, option)
    if not CreateSettingsButtonInitializer then return {} end
    local rows = {}
    for _, action in ipairs(option.actions) do
        local isSearchable = true
        local row = CreateSettingsButtonInitializer(option.label, ns.Settings.ActionLabel(action),
            ActionClickHandler(action), option.about, isSearchable)
        layout:AddInitializer(row)
        table.insert(rows, row)
    end
    return rows
end

-- What the page does as it closes (the kill card being placed is put away) happens as the
-- game's panel closes too.
local function RunOnPanelHide(option)
    if not option.onPageHide then return end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("SettingsPanel.OnHide", function() option.onPageHide() end, option)
    elseif SettingsPanel then
        SettingsPanel:HookScript("OnHide", option.onPageHide)
    end
end

-- A page setting's rows: indented when it is part of the one above, shown as the page shows it.
local function AddOptionRows(category, layout, option)
    local rows
    if option.actions then
        rows = AddActionRows(layout, option)
    elseif IsCheckboxOption(option) then
        rows = { AddCheckbox(category, option) }
    else
        rows = { AddDropdown(category, option) }
    end
    for _, row in ipairs(rows) do
        if option.sub then CallIfPresent(row, "Indent") end
        CallIfPresent(row, "AddShownPredicate", function() return IsOptionShown(option) end)
    end
    RunOnPanelHide(option)
end

-- Language ---------------------------------------------------------------------------------
-- NeedRoll's own text switches after a reload, so picking a language says so in chat, as
-- /nr language does (ns.SaveLanguagePick). No reload dialog here: a popup an addon adds to
-- the game's StaticPopupDialogs spreads taint to the game's other popups.

local function PickedLanguage()
    return ns.KnownLanguage(ns.db.language) or GAME_LANGUAGE
end

local function PickLanguage(value)
    ns.SaveLanguagePick(value ~= GAME_LANGUAGE and value or nil)
end

-- Game language, then each language by its own name (ns.LANGUAGES, never translated).
local function LanguageChoices()
    local container = Settings.CreateControlTextContainer()
    container:Add(GAME_LANGUAGE, L["Game language"])
    for _, language in ipairs(ns.LANGUAGES) do container:Add(language.code, language.name) end
    return container:GetData()
end

local function AddLanguage(category)
    local setting = RegisterProxy(category, "language", "string", L["Language"], GAME_LANGUAGE,
        PickedLanguage, PickLanguage)
    Settings.CreateDropdown(category, setting, LanguageChoices, ns.Settings.LANGUAGE_TIP)
end

-- Key binding ------------------------------------------------------------------------------
-- The game's own key binding row for the key that opens NeedRoll (Bindings.xml): Blizzard's
-- code sets and saves it, refusing in combat as it does in its Key Bindings.

-- The binding's place in the game's list of bindings, nil if it isn't there.
local function BindingIndex()
    for index = 1, GetNumBindings() do
        if GetBinding(index) == ns.Settings.BINDING then return index end
    end
end

local function AddKeyBinding(layout)
    if not CreateKeybindingEntryInitializer then return end
    local index = BindingIndex()
    if not index then return end
    local isSearchable = true
    layout:AddInitializer(CreateKeybindingEntryInitializer(index, isSearchable))
end

-- Modules ----------------------------------------------------------------------------------

-- One tab always stays on (Modules:CanTurnOff): unchecking the last is refused, saying why.
-- Returns whether it was.
local function RefuseLastTab(info, isChecked)
    if isChecked or ns.Modules:CanTurnOff(info.key) then return false end
    ns:Print(L["One module always stays on"])
    return true
end

-- Checked while the player has the module on. A module whose `requires` is off has no row (as
-- the page greys it out); a part of a tab sits indented under it.
local function AddModule(category, info)
    local function SetModule(isChecked)
        if RefuseLastTab(info, isChecked) then return end
        ns.Modules:Set(info.key, isChecked)
    end
    local setting = RegisterProxy(category, "MODULE_" .. info.key, "boolean", info.label, not info.off,
        function() return ns.Modules:Chosen(info.key) end, SetModule)
    local row = Settings.CreateCheckbox(category, setting, JoinTooltip(info.about, info.detail))
    if info.sub and not info.own then CallIfPresent(row, "Indent") end
    if info.requires then
        CallIfPresent(row, "AddShownPredicate", function() return ns.Modules:IsOn(info.requires) end)
    end
    -- The intercept stops the panel ticking the box off; without it, SetModule still refuses.
    CallIfPresent(row, "SetSettingIntercept", function(isChecked) return RefuseLastTab(info, isChecked) end)
end

-- The category -----------------------------------------------------------------------------

local function AddGeneral(category, layout)
    AddHeader(layout, L["General"])
    AddLanguage(category)
    for _, option in ipairs(ns.Settings.OPTIONS) do AddOptionRows(category, layout, option) end
    AddKeyBinding(layout)
end

local function AddModules(category, layout)
    AddHeader(layout, L["Modules"])
    for _, info in ipairs(ns.Modules.list) do AddModule(category, info) end
end

-- Once, at login: NeedRollDB has loaded by then (ADDON_LOADED), and the game has read
-- Bindings.xml.
local function RegisterCategory()
    if GameSettings.category or not HasSettingsAPI() then return end
    local category, layout = Settings.RegisterVerticalLayoutCategory(CATEGORY_NAME)
    AddGeneral(category, layout)
    AddModules(category, layout)
    Settings.RegisterAddOnCategory(category)
    GameSettings.category = category
end

ns:On("PLAYER_LOGIN", RegisterCategory)
