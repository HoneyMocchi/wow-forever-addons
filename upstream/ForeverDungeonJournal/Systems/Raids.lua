


























































local FDJ = _G.ForeverDungeonJournal_NS
if not FDJ then return end

local WHITE = "Interface\\Buttons\\WHITE8X8"
local EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"
local ROCK = "Interface\\FrameGeneral\\UI-Background-Rock"
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"








do
    local strings = {
        enUS = "%d players", deDE = "%d Spieler", frFR = "%d joueurs", esES = "%d jugadores",
        itIT = "%d giocatori", ptBR = "%d jogadores", ruRU = "%d игроков", koKR = "%d인",
        zhCN = "%d人", zhTW = "%d人",
    }
    strings.esMX = strings.esES
    for locale, text in pairs(strings) do
        local t = FDJ.Locales and FDJ.Locales[locale]
        if t and t.RAID_SIZE == nil then t.RAID_SIZE = text end
    end
end



local RAIDS = {


    { key = "BARROW", page = "Barrow Deeps", size = 10, art = "Interface\\AddOns\\ForeverDungeonJournal\\Media\\BarrowDeepsHome", bosses = { "Chillhowl", "Khalith the Dreadspinner", "Amethrax", "Ravus and Darlissa", "Elder Tangleclaw",
        "Well of Sorrow", "Del'lynar Songwood", "Sonya Darkhallow" } },
    { key = "HYJAL", page = "Hyjal Summit", size = 20, art = "Interface\\AddOns\\ForeverDungeonJournal\\Media\\HyjalSummitHome", bosses = { "Bandalar", "Time-Lost Battalion", "Old Gloomlurker", "Kathris the Haunted", "Elder Minderel",
        "Council of Thorns", "The Wild King", "Ancient of Decay", "Sylvestris Dusksong", "Gharalis the Abyssal", "Anara Chillwind",
        "Tracker Stillwind", "Nythus the Dreambound" } },
    { key = "ONYXIA", page = "Onyxia's Lair", size = 40, art = "Interface\\AddOns\\ForeverDungeonJournal\\Media\\OnyxiasLairHome", bosses = { "Onyxia" } },
}
FDJ.RAIDS = RAIDS

local NAMES = {
    enUS = { HYJAL = "Hyjal Summit", BARROW = "Barrow Deeps", ONYXIA = "Onyxia's Lair" },
    deDE = { HYJAL = "Hyjalgipfel", BARROW = "Tiefengrabhügel", ONYXIA = "Onyxias Hort" },
    frFR = { HYJAL = "Sommet d'Hyjal", BARROW = "Profondeurs des Saisons", ONYXIA = "Repaire d'Onyxia" },
    esES = { HYJAL = "Cima Hyjal", BARROW = "Cavernas del Túmulo", ONYXIA = "Guarida de Onyxia" },
    itIT = { HYJAL = "Vetta di Hyjal", BARROW = "Barrow Deeps", ONYXIA = "Covo di Onyxia" },
    ptBR = { HYJAL = "Pico Hyjal", BARROW = "Profundezas Tumulares", ONYXIA = "Covil da Onyxia" },
    ruRU = { HYJAL = "Гора Хиджал", BARROW = "Обитель", ONYXIA = "Логово Ониксии" },
    koKR = { HYJAL = "하이잘 정상", BARROW = "지하굴", ONYXIA = "오닉시아의 둥지" },
    zhCN = { HYJAL = "海加尔峰", BARROW = "深穴", ONYXIA = "奥妮克希亚的巢穴" },
    zhTW = { HYJAL = "海加爾峰", BARROW = "深穴", ONYXIA = "奧妮克希亞的巢穴" },
}
local BOSSES = {
    deDE = {
        HYJAL = { "Bandalar", "Zeitverlorenes Bataillon", "Alter Finsterlauerer", "Kathris die Verwunschene", "Ältester Minderel",
            "Rat der Dornen", "Der Wildniskönig", "Urtum des Verfalls", "Sylvestris Dusksong", "Gharalis der Abgründige", "Anara Chillwind",
            "Fährtenleser Stillwind", "Nythus der Traumgebundene" },
        BARROW = { "Frostheuler", "Khalith die Schreckensspinnerin", "Amethrax", "Ravus und Darlissa", "Ältester Tangleclaw",
            "Brunnen des Kummers", "Del'lynar Sangholz", "Sonya Darkhallow" },
        ONYXIA = { "Onyxia" },
    },
    frFR = {
        HYJAL = { "Bandalar", "Bataillon perdu dans le temps", "Vieux Sombrerôdeur", "Kathris la Hantée", "Ancien Minderel",
            "Conseil des Épines", "Le roi sauvage", "Ancien de la putréfaction", "Sylvestris Chandelaube", "Gharalis l’Abyssal", "Anara Noroît",
            "Pisteur Mortebrise", "Nythus le Ligerêve" },
        BARROW = { "Froidhurle", "Khalith la Tisseffroi", "Améthrax", "Ravus et Darlissa", "Ancien Griffe-nouée",
            "Puits du chagrin", "Del’lynar Chantebois", "Sonya Sanctombre" },
        ONYXIA = { "Onyxia" },
    },
    esES = {
        HYJAL = { "Bandalar", "Batallón Tiempo Perdido", "Viejo Acechapenumbras", "Kathris el Embrujado", "Anciano Minderel",
            "Consejo de las Espinas", "El Rey Salvaje", "Anciano de la Descomposición", "Sylvestris Cantocaso", "Gharalis el Abisal", "Anara Viento Gélido",
            "Rastreador Ventoleve", "Nythus el Vinculasueño" },
        BARROW = { "Aullido Gélido", "Khalith la Tejepavor", "Amethrax", "Ravus y Darlissa", "Anciano Garranudo",
            "Pozo de las Penas", "Del'lynar Melomadera", "Sonya Sombrasanto" },
        ONYXIA = { "Onyxia" },
    },
    ptBR = {
        HYJAL = { "Bandalar", "Batalhão Perdido no Tempo", "Velho Espreitreva", "Kathris, a Assombrada", "Minderel Ancião",
            "Concílio dos Espinhos", "O Rei Selvagem", "Anciente da Decomposição", "Sylvestris Melipoente", "Gharalis, o Abissal", "Anara Ventogelante",
            "Rastreador Brisacalma", "Nythus, o Atado aos Sonhos" },
        BARROW = { "Bradofrio", "Khalitha, a Girateia", "Amethrax", "Ravus e Darlissa", "Ancião Garrosca",
            "Poço dos Lamentos", "Del'lynar Cantadeira", "Sonya Santumbra" },
        ONYXIA = { "Onyxia" },
    },
    ruRU = {
        HYJAL = { "Бандалар", "Затерянный во времени батальон", "Старый мглистый скрытень", "Катрис Одержимая", "Старейшина Миндерел",
            "Совет Шипов", "Дикий Король", "Древо Гниения", "Сильвестра Сумрачная Песня", "Гаралис Пучинный", "Анара Холодный Ветер",
            "Следопыт Штиль", "Нифий Грань Сна" },
        BARROW = { "Хладовой", "Кхалит Ткачиха Ужаса", "Аметракс", "Равий и Дарлисса", "Старейшина Чащекоготь",
            "Купель скорби", "Дел'линар Лесная Песнь", "Соня Священная Тьма" },
        ONYXIA = { "Ониксия" },
    },
    koKR = {
        HYJAL = { "반달라", "잃어버린 시간의 대대", "늙은 암울잠복자", "귀신 들린 카스리스", "장로 민데렐",
            "가시 의회", "야생왕", "부패의 고대정령", "실베스트리스 더스크송", "심연의 가랄리스", "아나라 칠윈드",
            "추적자 스틸윈드", "꿈결속자 니투스" },
        BARROW = { "한기포효", "공포직공 칼리스", "아메스랙스", "라부스와 달리사", "장로 얽힌발톱",
            "슬픔의 샘", "델리나르 송우드", "소냐 다크할로우" },
        ONYXIA = { "오닉시아" },
    },
    zhCN = {
        HYJAL = { "班达拉尔", "迷时军团", "老暮暗潜伏者", "鬼影缠身的卡斯里斯", "长者敏德雷尔",
            "荆棘议会", "荒野之王", "腐朽古树", "希尔维斯翠丝·暮歌", "深渊者加拉里斯", "阿娜拉·寒风",
            "追踪者静风", "缚梦者尼苏斯" },
        BARROW = { "寒嚎", "恐网者卡利斯", "阿梅斯拉克斯", "拉弗斯与达莉莎", "长者纠爪",
            "悲伤之井", "德利纳尔·歌木", "索尼娅·暗影之谷" },
        ONYXIA = { "奥妮克希亚" },
    },
    zhTW = {
        HYJAL = { "班達拉爾", "迷時軍團", "老暮暗潛伏者", "鬼影纏身的卡斯里斯", "長者敏德雷爾",
            "荊棘議會", "荒野之王", "腐朽古樹", "希爾維斯翠絲·暮歌", "深淵者加拉里斯", "阿娜拉·寒風",
            "追蹤者靜風", "縛夢者尼蘇斯" },
        BARROW = { "寒嚎", "恐網者卡利斯", "阿梅斯拉克斯", "拉弗斯與達莉莎", "長者糾爪",
            "悲傷之井", "德利納爾·歌木", "索尼婭·暗影之谷" },
        ONYXIA = { "奧妮克希亞" },
    },
}







do
    local ACROSS = { HYJAL = { 1, 8, 2, 9, 3, 10, 4, 11, 5, 12, 6, 13, 7 }, BARROW = { 1, 5, 2, 6, 3, 7, 4, 8 } }
    local function Reorder(list, order)
        if type(list) ~= "table" or #list ~= #order then return list end
        local out = {}
        for i, k in ipairs(order) do out[i] = list[k] end
        return out
    end
    for _, raid in ipairs(RAIDS) do
        local order = ACROSS[raid.key]
        if order then
            raid.bosses = Reorder(raid.bosses, order)
            for _, byKey in pairs(BOSSES) do
                if type(byKey) == "table" and byKey[raid.key] then byKey[raid.key] = Reorder(byKey[raid.key], order) end
            end
        end
    end
end

local function L(key, ...)
    if FDJ.L then return FDJ.L(key, ...) end
    return key
end
local function Lang()
    local lang = FDJ.GetLanguage and FDJ.GetLanguage() or "enUS"
    if lang == "esMX" then lang = "esES" end
    return lang
end
local function Num(v, default)
    v = tonumber(v)
    if not v or v <= 0 then return default end
    return v
end
local function Journal() return _G.ForeverDungeonJournalFrame end

function FDJ.RaidName(raid)
    local key = type(raid) == "table" and raid.key or raid
    local names = NAMES[Lang()] or NAMES.enUS
    return names[key] or NAMES.enUS[key] or tostring(key)
end
local function BossName(raid, i)
    local list = BOSSES[Lang()] and BOSSES[Lang()][raid.key]
    return (list and list[i]) or raid.bosses[i]
end





local sizeFont
local function SizeFont()
    if sizeFont ~= nil then return sizeFont or nil end
    sizeFont = false
    local defs = {
        { "roman", "Fonts\\FRIZQT__.TTF", 12 }, { "korean", "Fonts\\2002.TTF", 13 },
        { "simplifiedchinese", "Fonts\\ARKai_T.ttf", 17 }, { "traditionalchinese", "Fonts\\blei00d.TTF", 17 },
        { "russian", "Fonts\\FRIZQT___CYR.TTF", 12 },
    }
    local made
    if type(CreateFontFamily) == "function" then
        local members = {}
        for i, d in ipairs(defs) do members[i] = { alphabet = d[1], file = d[2], height = d[3], flags = "OUTLINE" } end
        local ok, f = pcall(CreateFontFamily, "ForeverDJ_RaidSizeFont", members)
        if ok and f then made = f end
    end
    if not made and type(CreateFont) == "function" then
        local ok, f = pcall(CreateFont, "ForeverDJ_RaidSizeFont")
        if ok and f then
            local locale = GetLocale and GetLocale() or "enUS"
            local d = defs[1]
            if locale == "koKR" then d = defs[2] elseif locale == "zhCN" then d = defs[3]
            elseif locale == "zhTW" then d = defs[4] elseif locale == "ruRU" then d = defs[5] end
            pcall(f.SetFont, f, d[2], d[3], "OUTLINE")
            made = f
        end
    end
    if made then
        local list = { made }
        if made.GetFontObjectForAlphabet then
            for _, d in ipairs(defs) do
                local ok, m = pcall(made.GetFontObjectForAlphabet, made, d[1])
                if ok and m then list[#list + 1] = m end
            end
        end
        for _, f in ipairs(list) do
            pcall(f.SetTextColor, f, 1, 1, 1)
            pcall(f.SetShadowOffset, f, 1, -1)
            pcall(f.SetShadowColor, f, 0, 0, 0, 1)
        end
        sizeFont = made
    end
    return sizeFont or nil
end


local panel, cards = nil, {}

local function MakeCard(parent)
    local c = CreateFrame("Button", nil, parent, "BackdropTemplate")
    c:SetSize(352, 126)
    c:SetBackdrop({ bgFile = WHITE, edgeFile = EDGE, tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    c:SetBackdropColor(0.02, 0.02, 0.02, 0.45)
    c:SetBackdropBorderColor(0.34, 0.34, 0.34, 1)
    c.art = c:CreateTexture(nil, "ARTWORK", nil, 1)
    c.art:SetPoint("TOPLEFT", 4, -4)
    c.art:SetPoint("BOTTOMRIGHT", -4, 4)
    c.topShade = c:CreateTexture(nil, "ARTWORK", nil, 3)
    c.topShade:SetPoint("TOPLEFT", 4, -4)
    c.topShade:SetPoint("TOPRIGHT", -4, -4)
    c.topShade:SetHeight(42)
    c.topShade:SetColorTexture(0, 0, 0, 0.42)
    c.fullShade = c:CreateTexture(nil, "ARTWORK", nil, 0)
    c.fullShade:SetPoint("TOPLEFT", 4, -4)
    c.fullShade:SetPoint("BOTTOMRIGHT", -4, 4)
    c.fullShade:SetColorTexture(0.02, 0.02, 0.02, 0.10)
    c.innerGlow = c:CreateTexture(nil, "ARTWORK", nil, 4)
    c.innerGlow:SetPoint("TOPLEFT", 4, -4)
    c.innerGlow:SetPoint("TOPRIGHT", -4, -4)
    c.innerGlow:SetHeight(1)
    c.innerGlow:SetColorTexture(1.0, 0.84, 0.25, 0.30)
    c.highlight = c:CreateTexture(nil, "HIGHLIGHT")
    c.highlight:SetPoint("TOPLEFT", 4, -4)
    c.highlight:SetPoint("BOTTOMRIGHT", -4, 4)
    c.highlight:SetColorTexture(1, 1, 1, 0.08)
    c.title = c:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontNormalLarge")
    c.title:SetPoint("TOPLEFT", 16, -14)
    c.title:SetWidth(220)
    c.title:SetJustifyH("LEFT")
    c.title:SetTextColor(1.00, 0.88, 0.24)
    c.title:SetShadowColor(0, 0, 0, 1)
    c.title:SetShadowOffset(1, -1)
    c.meta = c:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontHighlightSmall")
    c.meta:SetPoint("BOTTOMLEFT", 14, 10)
    c.meta:SetJustifyH("LEFT")
    c.meta:SetTextColor(1.00, 0.95, 0.82)
    c.meta:SetShadowColor(0, 0, 0, 1)
    c.meta:SetShadowOffset(1, -1)
    c.counts = c:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontHighlight")
    c.counts:SetPoint("TOPRIGHT", -14, -11)
    c.counts:SetJustifyH("RIGHT")
    c.counts:SetTextColor(0.97, 0.89, 0.54)
    c.counts:SetShadowColor(0, 0, 0, 1)
    c.counts:SetShadowOffset(1, -1)



    c:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(1.00, 0.76, 0.22, 1)
        self.fullShade:SetColorTexture(1, 0.82, 0.18, 0.08)
    end)
    c:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(0.34, 0.34, 0.34, 1)
        self.fullShade:SetColorTexture(0.02, 0.02, 0.02, 0.10)
        GameTooltip:Hide()
    end)
    c:SetScript("OnClick", function(self)
        if GameTooltip then GameTooltip:Hide() end
        if self.fdjRaid and FDJ.OpenRaid then FDJ.OpenRaid(self.fdjRaid.key) end
    end)
    return c
end

local function RaidByKey(key)
    for _, raid in ipairs(RAIDS) do
        if raid.key == key then return raid end
    end
end

local function Layout()
    if not panel then return end

    local f = Journal()
    local gap, rowStep = 12, 138
    local homeW = Num(f and f.homePanel and f.homePanel:GetWidth(), 814)
    local cols = math.max(2, math.floor((homeW - 51 + gap) / (383 + gap)))
    local width = Num(panel.cards:GetWidth(), homeW - 33)
    local cardW = math.floor((width - gap * (cols - 1)) / cols)
    for i, raid in ipairs(RAIDS) do
        local c = cards[i] or MakeCard(panel.cards)
        cards[i] = c
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        c:SetWidth(cardW)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", panel.cards, "TOPLEFT", col * (cardW + gap), -row * rowStep)
        c.fdjRaid = raid

        if raid.art and c.art:SetTexture(raid.art) ~= false then
            c.art:SetTexCoord(0, 1, 0, 1)
            c.art:SetVertexColor(1, 1, 1, 1)
        else
            c.art:SetTexture(ROCK)
            c.art:SetTexCoord(0, 1, 0, 1)
            c.art:SetVertexColor(0.42, 0.36, 0.28, 1)
        end
        c.title:SetText(FDJ.RaidName(raid))
        c.meta:SetText(raid.size and L("RAID_SIZE", raid.size) or "")
        local font = SizeFont()
        if font then
            pcall(c.meta.SetFontObject, c.meta, font)
            c.meta:SetTextColor(1.00, 0.95, 0.82)
        end
        c.counts:SetText(#raid.bosses .. " " .. L("BOSSES"))
        c:Show()
    end
    for i = #RAIDS + 1, #cards do cards[i]:Hide() end
end









local function HideList(f)
    if FDJ.IsHomeEditMode and FDJ.IsHomeEditMode() and FDJ.SetHomeEditMode then pcall(FDJ.SetHomeEditMode, false, true) end
    for _, part in ipairs({ f.homeScroll, f.homeEmptyText, f.homeShowAllButton }) do
        if part then part:Hide() end
    end
    if FDJ.ShowHomeTop then pcall(FDJ.ShowHomeTop, f) end
    if f.hideDungeonsButton then f.hideDungeonsButton:Show() end
end

local function Build(f)
    if panel then return panel end
    local home = f.homePanel
    panel = CreateFrame("Frame", "ForeverDungeonJournalRaidsPanel", home)
    panel:SetPoint("TOPLEFT", home, "TOPLEFT", 14, -62)
    panel:SetPoint("BOTTOMRIGHT", home, "BOTTOMRIGHT", -14, 12)
    panel:SetFrameLevel((tonumber(home:GetFrameLevel()) or 1) + 6)
    panel:EnableMouse(true)

    panel.cards = CreateFrame("Frame", nil, panel)
    panel.cards:SetPoint("TOPLEFT", 4, -6)
    panel.cards:SetPoint("BOTTOMRIGHT", -1, 0)
    panel:SetScript("OnSizeChanged", function(self) if self:IsShown() then Layout() end end)
    panel:SetScript("OnShow", function()
        HideList(f)
        if FDJ.PaintHomeTabs then pcall(FDJ.PaintHomeTabs) end
    end)

    panel:SetScript("OnHide", function()
        if f.homeScroll then f.homeScroll:Show() end
        if f.hideDungeonsButton then f.hideDungeonsButton:Show() end
        if FDJ.ShowHomeTop then pcall(FDJ.ShowHomeTop, f) end
        if home:IsShown() and FDJ.RefreshHomeCards then pcall(FDJ.RefreshHomeCards) end
        if FDJ.PaintHomeTabs then pcall(FDJ.PaintHomeTabs) end
    end)

    home:HookScript("OnHide", function() panel:Hide() end)

    if f.hideDungeonsButton and f.hideDungeonsButton.HookScript then
        f.hideDungeonsButton:HookScript("PreClick", function() if panel:IsShown() then panel:Hide() end end)
    end
    panel:Hide()
    return panel
end

function FDJ.IsRaidsPageShown()
    local f = Journal()
    return panel ~= nil and panel:IsShown() and f ~= nil and f.currentView == "home"
end

function FDJ.HideRaidsPage()
    if panel and panel:IsShown() then panel:Hide() end
end

local function ClickBack(f)
    if f and f.currentView ~= "home" and f.backButton then
        local back = f.backButton:GetScript("OnClick")
        if back then pcall(back, f.backButton) end
    end
end

function FDJ.OpenRaidsPage()
    local f = Journal()
    if FDJ.ToggleJournal and not (f and f:IsShown()) then pcall(FDJ.ToggleJournal) end
    f = Journal()
    if not (f and f.homePanel) then return end
    ClickBack(f)
    Build(f)
    local tier = _G.ForeverDungeonJournalTierPanel
    if tier and tier:IsShown() then tier:Hide() end
    if FDJ.HideRealsPage then FDJ.HideRealsPage() end
    if FDJ.HidePvPPage then FDJ.HidePvPPage() end
    panel:Show()
    HideList(f)
    Layout()
    if FDJ.PaintHomeTabs then pcall(FDJ.PaintHomeTabs) end
end



function FDJ.OpenRaid(key)
    local raid = RaidByKey(key)
    if not (raid and FDJ.DB and FDJ.DB[raid.page]) then return end
    local f = Journal()
    if FDJ.ToggleJournal and not (f and f:IsShown()) then pcall(FDJ.ToggleJournal) end
    if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.IG_ABILITY_PAGE_TURN) or 836) end
    if FDJ.OpenBossPage then FDJ.OpenBossPage(raid.page, 1) end
end


local activeBefore = FDJ.ActiveHomeTab
FDJ.ActiveHomeTab = function(...)
    if FDJ.IsRaidsPageShown() then return "raids" end
    if activeBefore then return activeBefore(...) end
    return "dungeons"
end

for _, name in ipairs({ "OpenTierPage", "OpenRealsPage", "OpenPvPPage", "ShowDungeonsTab" }) do
    local before = FDJ[name]
    if before then
        FDJ[name] = function(...)
            FDJ.HideRaidsPage()
            return before(...)
        end
    end
end




do






    local ENTRANCES = {
        HYJAL = { mapID = 2482, x = 0.850, y = 0.330, label = "Hyjal Summit Entrance", markerType = "dungeon", raid = true },
        BARROW = { mapID = 2482, x = 0.700, y = 0.620, label = "Barrow Deeps Entrance", markerType = "dungeon", raid = true },
        ONYXIA = { mapID = 1445, x = 0.526, y = 0.768, label = "Onyxia's Lair Entrance", markerType = "dungeon", raid = true },
    }

    local LANGS = { "deDE", "frFR", "esES", "itIT", "ptBR", "ruRU", "koKR", "zhCN", "zhTW" }
    local PLACES = {}
    for _, raid in ipairs(RAIDS) do
        local e = ENTRANCES[raid.key]
        if e and raid.size then
            e.detail = string.format("%d players", raid.size)
            local list = {}
            for i, lang in ipairs(LANGS) do
                local t = FDJ.Locales and FDJ.Locales[lang]
                list[i] = string.format((t and t.RAID_SIZE) or "%d players", raid.size)
            end
            PLACES[e.detail] = list
        end
    end

















    local LOOT = {
        ["Bandalar"] = {
            {278209, "Bandalar's Grasp", "One-Hand, Fist Weapon", 4},
            {278205, "Longwatch Handguards", "Hands, Mail", 4},
            {278215, "Drape of the Black Thorn", "Back", 4},
            {278204, "Wildkeeper's Cord", "Waist, Leather", 4},
            {278208, "Seed of Eternity", "Trinket", 4},
            {278519, "Votive Ring", "Finger", 4},
            {278202, "Dreampiercer", "Two-Hand, Polearm", 4},
            {278213, "Stormroot Bindings", "Wrist, Mail", 4},
            {278496, "Starbreaker Gauntlets", "Hands, Mail", 4},
            {278509, "Vest of the Lightless Sky", "Chest, Leather", 4},
            {278513, "Belt of Fallen Kingdoms", "Waist, Plate", 4},
            {278203, "Moonwoven Leggings", "Legs, Cloth", 4},
        },
        ["Old Gloomlurker"] = {
            {278508, "Last Seer's Handwraps", "Hands, Cloth", 4},
            {278227, "Dreadmire Hatchet", "One-Hand, Axe", 4},
            {278419, "Old Gloomlurker Eye", "Trinket", 4},
            {278416, "Belt of Faded Steps", "Waist, Mail", 4},
        },
        ["Elder Minderel"] = {
            {278319, "Leggings of the White Summit", "Legs", 4},
            {278313, "Cowl of Winter's Grace", "Head, Leather", 4},
            {278541, "Vest of Unshackled Beasts", "Chest", 4},
        },
        ["Anara Chillwind"] = {
            {278302, "Crown of the Crescent Hunt", "Head, Mail", 4},
            {278305, "Wand of Pale Light", "Ranged, Wand", 4},


            {278300, "Astral Bindings", "", 4},
            {278538, "Oath of Elune", "", 4},
            {278299, "Robe of Veiled Stars", "Chest, Cloth", 4},
            {278306, "Moonstep Slippers", "Feet", 4},
            {278221, "Eventide Blade", "Main Hand, Sword", 4},
            {278500, "Convergence Plate", "", 4},
        },
        ["Tracker Stillwind"] = {
            {279042, "Corrupted Boots of the Harbinger", "", 4},
            {279040, "Corrupted Boots of the Warden", "", 4},
            {278410, "Spaulders of the King's Hunt", "Shoulder", 4},
            {278412, "Cloak of the Unerring", "Back", 4},
            {0, "Tome of Tranquilizing Shot", "", 2},
        },

        ["Chillhowl"] = {
            {277172, "Corrupted Chillhowl Shard", "", 3},
            {18204, "Eskhandar's Pelt", "Back", 4},
            {278616, "Winterhide Cinch", "Waist, Leather", 4},
        },
        ["Khalith the Dreadspinner"] = {
            {277174, "Corrupted Dreadspinner Shard", "", 3},
            {278664, "Gallowsbough", "Two-Hand, Staff", 4},
        },
        ["Well of Sorrow"] = {
            {277178, "Corrupted Sorrowful Shard", "", 3},
            {278932, "Undertow Legplates", "Legs, Plate", 4},
        },
        ["Amethrax"] = {
            {277179, "Corrupted Amethrax Shard", "", 3},
            {278920, "Talusguard Legplates", "Legs, Plate", 4},
        },
        ["Sylvestris Dusksong"] = {
            {278219, "Featherstorm Longbow", "Ranged, Bow", 4},
            {278280, "Tempestwing Circlet", "Head", 4},
        },
        ["Ancient of Decay"] = {
            {278216, "Bulwark of Lost Seasons", "Off Hand, Shield", 4},
            {278511, "Kaldorei Resistance Leggings", "Legs", 4},
            {278238, "Thornrot Treads", "Feet, Mail", 4},
            {278271, "Seed of Unreason", "Neck", 4},
            {278270, "Decayer's Drape", "Back", 4},
            {279486, "Dynastic Breastplate", "Chest, Plate", 4},
            {0, "Gloves of Unbound Thought", "Hands", 4},
            {278240, "Rootbound Girdle", "Waist, Plate", 4},
            {278253, "Fallen Grove Sabatons", "Feet, Plate", 4},
        },
        ["Time-Lost Battalion"] = {
            {278259, "Phantom Commander Cloak", "Back", 4},
            {278539, "Astral Veil", "Back", 4},
            {278264, "Vaelorian's Clutches", "Hands, Leather", 4},
            {278260, "Wraithfang Knives", "", 4},
            {278218, "Rumination", "One-Hand, Sword", 4},
            {278267, "Legguards of the Last Stand", "Legs, Plate", 4},
            {278266, "Legionstriders", "Feet, Mail", 4},
            {0, "Footwraps of the Fallen Watch", "Feet, Cloth", 4},
        },
        ["Kathris the Haunted"] = {
            {279030, "Corrupted Pauldrons of the Harbinger", "", 4},
            {279029, "Corrupted Pauldrons of the Sentinel", "", 4},
            {279028, "Corrupted Pauldrons of the Warden", "", 4},
            {278229, "Soulrip Staff", "Two-Hand, Staff", 4},
            {278474, "Legplates of Mourning", "Legs", 4},
            {278463, "Shriekstep Slippers", "Feet", 4},
            {0, "Tunic of the Restless", "Chest", 4},
        },
        ["Gharalis the Abyssal"] = {
            {280206, "Abysswalker Greathammer", "Two-Hand, Mace", 4},
            {278434, "Specterskin Bracers", "Wrist", 4},
            {278432, "Helm of the Empty Vessel", "Head, Plate", 4},
            {278545, "Dawnbloom Bracers", "Wrist, Plate", 4},
            {278431, "Pauldrons of the Hollow God", "Shoulder, Mail", 4},
            {279491, "Stagspeaker Sash", "Waist", 4},
            {278440, "Totem of The Undergrove", "Relic, Totem", 4},
        },


        ["Onyxia"] = {
            {278548, "Sash of the Broodmother", "Waist, Cloth", 4},
            {278550, "Regent's Veil", "Back", 4},
            {278551, "Matron's Call", "Main Hand, Mace", 4},
            {278553, "Prestor's Stride", "Legs, Mail", 4},






            {17067, "Ancient Cornerstone Grimoire", "Held In Off-hand", 4},
            {279032, "Corrupted Helm of the Sentinel", "", 4},
            {279033, "Corrupted Helm of the Harbinger", "", 4},
            {279031, "Corrupted Helm of the Warden", "", 4},
            {18423, "Head of Onyxia", "Quest Item", 4, byFaction = { Alliance = 18423, Horde = 18422 }},
            {17966, "Onyxia Hide Backpack", "Bag", 2},
            {17064, "Shard of the Scale", "Finger", 4},
            {17075, "Vis'kag the Bloodletter", "One-Hand, Sword", 4},
            {17068, "Deathbringer", "One-Hand, Axe", 4},
        },
    }


    do
        local sideFrame = CreateFrame("Frame")
        sideFrame:RegisterEvent("PLAYER_LOGIN")
        sideFrame:SetScript("OnEvent", function()
            local side = UnitFactionGroup and UnitFactionGroup("player")
            if not side then return end
            for _, list in pairs(LOOT) do
                for _, item in ipairs(list) do
                    if type(item.byFaction) == "table" and item.byFaction[side] then item[1] = item.byFaction[side] end
                end
            end
        end)
    end










    local RAID_NPCS = {
        ["Well of Sorrow"] = 272679,
        ["Sonya Darkhallow"] = 278397,
        ["Anara Chillwind"] = 249787,
        ["Nythus the Dreambound"] = 250078,
        ["Ancient of Decay"] = 250076,
        ["Sylvestris Dusksong"] = 257638,
        ["Bandalar"] = 249790,
        ["Old Gloomlurker"] = 250070,
        ["Gharalis the Abyssal"] = 250075,
        ["Kathris the Haunted"] = 250077,
        ["Elder Minderel"] = 253861,
        ["Tracker Stillwind"] = 250074,
        ["The Wild King"] = 256409,
        ["Time-Lost Battalion"] = 250081,
        ["Onyxia"] = 10184,



        ["Chillhowl"] = 259867,
        ["Khalith the Dreadspinner"] = 259902,
        ["Elder Tangleclaw"] = 259904,
        ["Ravus and Darlissa"] = 259905,
        ["Amethrax"] = 259907,
        ["Del'lynar Songwood"] = 259911,
    }






    local QUESTS = {
        ["Hyjal Summit"] = {
            {
                id = -97401,
                learnTitle = "The Gods of the Summit",
                name = "The Gods of the Summit",
                level = 60,
                requires = 60,
                faction = "Both",
                startsInDungeon = true,
                pickup = "Jereman, inside Hyjal Summit",
                objective = "Fully explore the Verdant Labyrinth, the Undergrove, and the Southern Peaks areas of Hyjal Summit.",
                rewardSummary = "",
            },
        },
    }





    local RAID_TRASH = {
        ["Barrow Deeps"] = {
            {275985, "Unsullied Owl Statuette", "Quest Item", 3},
            {279511, "Rootsilk Cuffs", "Wrist, Cloth", 4},
            {279302, "Pattern: Outlaw's Collar", "Recipe, Leatherworking", 4},
        },
        ["Hyjal Summit"] = {
            {0, "Overgrowth Leggings", "Legs", 4},
        },
    }
    FDJ.DB = FDJ.DB or {}
    for _, raid in ipairs(RAIDS) do
        if FDJ.DB[raid.page] == nil then
            local bosses = {}
            for i, name in ipairs(raid.bosses) do



                bosses[i] = { name = name, npcID = RAID_NPCS[name], customIcon = (not RAID_NPCS[name]) and SKULL or nil, loot = LOOT[name] or {} }
            end
            if RAID_TRASH[raid.page] then
                bosses[#bosses + 1] = { name = "Trash Drops", trash = true, loot = RAID_TRASH[raid.page] }
            end


            FDJ.DB[raid.page] = {
                raidPage = true, raidKey = raid.key,
                level = "60", location = "", description = "",
                bosses = bosses, quests = QUESTS[raid.page] or {},
                entrance = ENTRANCES[raid.key],
            }
            if FDJ.BuildRecipeTab then FDJ.BuildRecipeTab(FDJ.DB[raid.page]) end
            for _, q in ipairs(FDJ.DB[raid.page].quests) do
                if FDJ.QuestStandIn then FDJ.QuestStandIn(q) end
            end
        end
    end



    local QUEST_TEXT = {
        [-97401] = {
            objective = {
                "Erkundet die Gebiete Verdant Labyrinth, Undergrove und Southern Peaks des Hyjalgipfels vollständig.",
                "Explorez entièrement les zones Verdant Labyrinth, Undergrove et Southern Peaks du Sommet d'Hyjal.",
                "Explora por completo las zonas Verdant Labyrinth, Undergrove y Southern Peaks de la Cima Hyjal.",
                "Esplora completamente le zone Verdant Labyrinth, Undergrove e Southern Peaks della Vetta di Hyjal.",
                "Explore completamente as áreas Verdant Labyrinth, Undergrove e Southern Peaks do Pico Hyjal.",
                "Полностью исследуйте области Verdant Labyrinth, Undergrove и Southern Peaks на горе Хиджал.",
                "하이잘 정상의 Verdant Labyrinth, Undergrove, Southern Peaks 지역을 모두 탐험하십시오.",
                "完整探索海加尔峰的Verdant Labyrinth、Undergrove和Southern Peaks区域。",
                "完整探索海加爾峰的Verdant Labyrinth、Undergrove和Southern Peaks區域。",
            },
            pickup = {
                "Jereman, im Hyjalgipfel", "Jereman, dans le Sommet d'Hyjal", "Jereman, dentro de la Cima Hyjal",
                "Jereman, dentro la Vetta di Hyjal", "Jereman, dentro do Pico Hyjal", "Jereman, на горе Хиджал",
                "Jereman, 하이잘 정상 안", "Jereman，海加尔峰内", "Jereman，海加爾峰內",
            },
        },
    }
    FDJ.ContentLocales = FDJ.ContentLocales or {}
    for i, lang in ipairs(LANGS) do
        local content = FDJ.ContentLocales[lang] or {}
        FDJ.ContentLocales[lang] = content
        content.quests = content.quests or {}
        for id, fields in pairs(QUEST_TEXT) do
            local q = content.quests[id] or {}
            content.quests[id] = q
            for field, list in pairs(fields) do
                if q[field] == nil then q[field] = list[i] end
            end
        end
    end

    FDJ.ContentLocales = FDJ.ContentLocales or {}
    for i, lang in ipairs(LANGS) do
        local content = FDJ.ContentLocales[lang] or {}
        FDJ.ContentLocales[lang] = content
        content.dungeons = content.dungeons or {}
        content.bosses = content.bosses or {}
        content.places = content.places or {}
        for _, raid in ipairs(RAIDS) do
            local name = NAMES[lang] and NAMES[lang][raid.key]
            local page = content.dungeons[raid.page] or {}
            content.dungeons[raid.page] = page
            if page.name == nil and name then page.name = name end
            local list = BOSSES[lang] and BOSSES[lang][raid.key]
            for n, english in ipairs(raid.bosses) do
                if content.bosses[english] == nil and list and list[n] and list[n] ~= english then content.bosses[english] = list[n] end
            end
        end
        for english, list in pairs(PLACES) do
            if content.places[english] == nil then content.places[english] = list[i] end
        end
    end
end

local function OnRaidPage()
    local f = Journal()
    local page = FDJ.GetSelectedDungeon and FDJ.GetSelectedDungeon()
    return f ~= nil and f.currentView == "dungeon" and page ~= nil and FDJ.DB[page] ~= nil and FDJ.DB[page].raidPage == true
end
FDJ.OnRaidPage = OnRaidPage



local navBefore = FDJ.DungeonNavList
FDJ.DungeonNavList = function(...)
    if OnRaidPage() then
        local list = {}
        for _, raid in ipairs(RAIDS) do
            if FDJ.DB[raid.page] then list[#list + 1] = raid.page end
        end
        return list
    end
    return navBefore(...)
end



local arrowsBefore = FDJ.UpdateDungeonArrows
FDJ.UpdateDungeonArrows = function(...)
    local r = arrowsBefore and arrowsBefore(...)
    local f = Journal()
    local b = f and f.backButton
    if b then
        local raid = OnRaidPage()
        if raid then b:SetText(L("RAIDS_TITLE")) elseif b.fdjRaidWord then b:SetText(L("DUNGEONS")) end
        b.fdjRaidWord = raid or nil
        if not b.fdjRaidHooked then
            b.fdjRaidHooked = true

            b:HookScript("PreClick", function(self) self.fdjFromRaid = OnRaidPage() end)
            b:HookScript("PostClick", function(self)
                local from = self.fdjFromRaid
                self.fdjFromRaid = nil
                if from and FDJ.OpenRaidsPage then FDJ.OpenRaidsPage() end
            end)
        end
    end
    return r
end






local OPEN_EU = {
    enUS = "Raids open Thursday, December 10 at 00:00 CET - EU",
    deDE = "Raids öffnen am Donnerstag, 10. Dezember um 00:00 MEZ - EU",
    frFR = "Les raids ouvrent le jeudi 10 décembre à 00h00 CET - EU",
    esES = "Las bandas abren el jueves 10 de diciembre a las 00:00 CET - EU",
    itIT = "Le incursioni aprono giovedì 10 dicembre alle 00:00 CET - EU",
    ptBR = "As raides abrem na quinta-feira, 10 de dezembro, às 00:00 CET - EU",
    ruRU = "Рейды открываются в четверг, 10 декабря, в 00:00 CET - EU",
    koKR = "공격대는 12월 10일 목요일 00:00 CET에 열립니다 - EU",
    zhCN = "团队副本于12月10日星期四 00:00 CET 开放 - EU",
    zhTW = "團隊副本於12月10日星期四 00:00 CET 開放 - EU",
}
local OPEN_US = {
    enUS = "December 9 at 15:00 PST - US",
    deDE = "9. Dezember um 15:00 PST - US",
    frFR = "9 décembre à 15h00 PST - US",
    esES = "9 de diciembre a las 15:00 PST - US",
    itIT = "9 dicembre alle 15:00 PST - US",
    ptBR = "9 de dezembro às 15:00 PST - US",
    ruRU = "9 декабря в 15:00 PST - US",
    koKR = "12월 9일 15:00 PST - US",
    zhCN = "12月9日 15:00 PST - US",
    zhTW = "12月9日 15:00 PST - US",
}








local OPEN_AT = 1796857200
local OPEN_IN = {
    enUS = "Raids open in %s", deDE = "Raids öffnen in %s", frFR = "Les raids ouvrent dans %s",
    esES = "Las bandas abren en %s", itIT = "Le incursioni aprono tra %s", ptBR = "As raides abrem em %s",
    ruRU = "Рейды откроются через %s", koKR = "공격대 개방까지 %s", zhCN = "团队副本将在%s后开放", zhTW = "團隊副本將在%s後開放",
}
local CLOCK = {
    enUS = { "%dd", "%02dh", "%02dm", "%02ds" }, deDE = { "%dT", "%02dh", "%02dm", "%02ds" },
    frFR = { "%dj", "%02dh", "%02dm", "%02ds" }, esES = { "%dd", "%02dh", "%02dm", "%02ds" },
    itIT = { "%dg", "%02dh", "%02dm", "%02ds" }, ptBR = { "%dd", "%02dh", "%02dm", "%02ds" },
    ruRU = { "%dд", "%02dч", "%02dм", "%02dс" }, koKR = { "%d일", "%02d시간", "%02d분", "%02d초" },
    zhCN = { "%d天", "%02d小时", "%02d分", "%02d秒" }, zhTW = { "%d天", "%02d小時", "%02d分", "%02d秒" },
}
local function OpenLeft()
    local now = (GetServerTime and GetServerTime()) or (time and time()) or 0
    return OPEN_AT - now
end
FDJ.RaidOpenLeft = OpenLeft
local function CountText(left)
    local c = CLOCK[Lang()] or CLOCK.enUS
    left = math.max(0, math.floor(left))
    local d, h = math.floor(left / 86400), math.floor(left % 86400 / 3600)
    local m, sec = math.floor(left % 3600 / 60), left % 60
    local parts = {}
    if d > 0 then parts[#parts + 1] = string.format(c[1], d) end
    parts[#parts + 1] = string.format(c[2], h)
    parts[#parts + 1] = string.format(c[3], m)
    parts[#parts + 1] = string.format(c[4], sec)
    return string.format(OPEN_IN[Lang()] or OPEN_IN.enUS, table.concat(parts, " "))
end



function FDJ.RaidOpenCountText()
    local left = OpenLeft()
    if left <= 0 then return nil end
    return CountText(left)
end



local LOOT_TBD = {
    enUS = "Full Item Loot TBD",
    deDE = "Vollständige Beute folgt",
    frFR = "Butin complet : à venir",
    esES = "Botín completo: próximamente",
    itIT = "Bottino completo: in arrivo",
    ptBR = "Saque completo: em breve",
    ruRU = "Полный список добычи: позже",
    koKR = "전체 전리품: 추후 공개",
    zhCN = "完整掉落：待定",
    zhTW = "完整掉落：待定",
}
local openEU, openUS, count
local function UpdateOpenNote()
    local f = Journal()
    local meta = f and f.dungeonMeta
    if not (meta and meta.GetParent) then return end
    if not openEU then
        local header = meta:GetParent()
        openEU = header:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontNormal")
        openUS = header:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontNormal")
        for _, t in ipairs({ openEU, openUS }) do
            t:SetTextColor(1.00, 0.10, 0.10)
            t:SetShadowColor(0, 0, 0, 1)
            t:SetShadowOffset(1, -1)
            t:SetJustifyH("LEFT")
        end
        openEU:SetPoint("LEFT", meta, "RIGHT", 14, 0)
        openUS:SetPoint("TOPLEFT", openEU, "BOTTOMLEFT", 0, -2)

        if hooksecurefunc then hooksecurefunc(meta, "SetText", function() UpdateOpenNote() end) end
    end
    local page = FDJ.GetSelectedDungeon and FDJ.GetSelectedDungeon()
    local raidPage = page ~= nil and FDJ.DB and FDJ.DB[page] ~= nil and FDJ.DB[page].raidPage == true
    local on = raidPage and OpenLeft() > 0
    if on then
        openEU:SetText(OPEN_EU[Lang()] or OPEN_EU.enUS)
        openUS:SetText(OPEN_US[Lang()] or OPEN_US.enUS)
    elseif raidPage then
        openEU:SetText(LOOT_TBD[Lang()] or LOOT_TBD.enUS)
    end
    openEU:SetShown(raidPage)
    openUS:SetShown(on)

    local right = f.rightPanel
    if right and not count then
        count = CreateFrame("Frame", nil, right)
        count:SetPoint("TOPLEFT", 12, -124)
        count:SetPoint("TOPRIGHT", -12, -124)
        count:SetHeight(80)
        count.time = count:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontNormalHuge")
        count.time:SetPoint("TOP", 0, 0)
        count.eu = count:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontNormalLarge")
        count.eu:SetPoint("TOP", count.time, "BOTTOM", 0, -10)
        count.us = count:CreateFontString(nil, "OVERLAY", "ForeverDJ_GameFontNormalLarge")
        count.us:SetPoint("TOP", count.eu, "BOTTOM", 0, -4)
        for _, t in ipairs({ count.time, count.eu, count.us }) do
            t:SetTextColor(1.00, 0.10, 0.10)
            t:SetShadowColor(0, 0, 0, 1)
            t:SetShadowOffset(1, -1)
            t:SetJustifyH("CENTER")
        end
        count.time:SetTextColor(1.00, 0.82, 0.00)
        count:SetScript("OnUpdate", function(self, elapsed)
            self.t = (self.t or 0) + elapsed
            if self.t < 0.2 then return end
            self.t = 0
            local left = OpenLeft()
            if left <= 0 then UpdateOpenNote() return end
            self.time:SetText(CountText(left))
        end)
    end
    if count then
        if on then
            count.time:SetText(CountText(OpenLeft()))
            count.eu:SetText(OPEN_EU[Lang()] or OPEN_EU.enUS)
            count.us:SetText(OPEN_US[Lang()] or OPEN_US.enUS)
            count:SetFrameLevel((right:GetFrameLevel() or 1) + 5)
        end
        count:SetShown(on)
    end
    return openEU, openUS, count
end
FDJ.UpdateRaidOpenNote = UpdateOpenNote
local arrowsBeforeOpen = FDJ.UpdateDungeonArrows
FDJ.UpdateDungeonArrows = function(...)
    local r = arrowsBeforeOpen and arrowsBeforeOpen(...)
    pcall(UpdateOpenNote)
    return r
end





local greyBefore = FDJ.GreyRaidTabs
FDJ.GreyRaidTabs = function(...)
    local r = greyBefore and greyBefore(...)
    local f = Journal()
    local tab = f and f.bossesTab
    local page = FDJ.GetSelectedDungeon and FDJ.GetSelectedDungeon()
    if tab and page and FDJ.DB and FDJ.DB[page] and FDJ.DB[page].raidPage then
        if tab.Enable then tab:Enable() end
        tab:SetAlpha(1)
        if tab.text then tab.text:SetTextColor(1.00, 0.82, 0.27) end
        if tab.fdjIcon and tab.fdjIcon.SetDesaturated then tab.fdjIcon:SetDesaturated(false) end
    end
    return r
end


local backBefore = FDJ.GoBackPage
if backBefore then
    FDJ.GoBackPage = function(...)
        local from = OnRaidPage()
        local r = backBefore(...)
        local f = Journal()
        if from and f and f.currentView == "home" and FDJ.OpenRaidsPage then FDJ.OpenRaidsPage() end
        return r
    end
end
