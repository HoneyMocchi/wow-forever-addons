local addonName, addon = ...
if not addon.healthCheck then
	return
end
local L = addon.L
local isRetail = addon.isRetail
local isForever = addon.isForever
local isModern = isRetail and true or isForever and true or false

-- The sack
local window = nil

-- What state is the sack in?
local state = "BugSackTabAll"
local searchResults = {}
local searchThrough = nil

-- Frame state variables
local currentErrorIndex = nil -- Index of the error in the currentSackContents currently shown
local currentSackContents = nil -- List of all the errors currently navigated in the sack
local currentErrorObject = nil

local tabs = nil

local countLabel, sessionLabel, textArea = nil, nil, nil
local scrollArea, optionsFrame, wipeButton = nil, nil, nil
local nextButton, prevButton, sendButton, copyButton, layerButton, repairButton
local errorList, listSlider
local listRows, visibleRows, listOffset = {}, 1, 0
local rowHeight, listWidth = 22, 168
local defaultWidth, defaultHeight = 598, 306
local minWidth, minHeight, maxWidth, maxHeight = 516, 290, 1040, 640
local copyError, displayText
local ko = GetLocale() == "koKR"
local labels = {
	copy = ko and "오류 복사" or "Copy error",
	copyHelp = ko and "전체 오류를 선택합니다. Ctrl+C로 복사하세요. Shift+클릭은 마크다운 형식입니다." or "Select the complete error, then press Ctrl+C. Shift-click uses Markdown.",
	back = ko and "뒤로" or "Lower",
	front = ko and "앞으로" or "Raise",
	backHelp = ko and "다른 일반 UI 창 아래로 보냅니다." or "Place BugSack under other normal UI windows.",
	frontHelp = ko and "일반 UI 창 높이로 되돌립니다." or "Return BugSack to the normal UI layer.",
}
local searchLabel, searchBox = nil, nil

local sessionFormat = "%s - |cffff4411%s|r - |cff44ff44%d|r" -- <date> - <sent by> - <session id>
local countFormat = "%d/%d" -- 1/10
local sourceFormat = L["Sent by %s (%s)"]
local localFormat = L["Local (%s)"]

local updateSackDisplay

local function errorTitle(err)
	-- 목록에는 첫 줄과 반복 횟수만 표시하고, 상세 보기에는 스택과 locals를 남깁니다.
	local firstLine = (err.message or ""):match("[^\r\n]+") or ""
	firstLine = firstLine:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", "||")
	return ("%dx  %s"):format(err.counter or -1, firstLine)
end

local function renderList()
	local size = #currentSackContents
	for rowNumber = 1, visibleRows do
		local row = listRows[rowNumber]
		if not row then
			-- 한 화면 분량만 생성합니다. 스크롤하면 같은 버튼에 다른 오류를 표시합니다.
			row = CreateFrame("Button", nil, errorList)
			row:SetPoint("TOPLEFT", 2, -2 - (rowNumber - 1) * rowHeight)
			row:SetPoint("TOPRIGHT", -15, -2 - (rowNumber - 1) * rowHeight)
			row:SetHeight(rowHeight)
			row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
			row.selected = row:CreateTexture(nil, "BACKGROUND")
			row.selected:SetAllPoints()
			row.selected:SetColorTexture(0.27, 0.46, 0.68, 0.45)
			row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			row.label:SetPoint("TOPLEFT", 5, -2)
			row.label:SetPoint("BOTTOMRIGHT", -4, 2)
			row.label:SetJustifyH("LEFT")
			row.label:SetWordWrap(false)
			row:SetScript("OnClick", function(self)
				updateSackDisplay(false, self.errorIndex)
			end)
			row:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
				GameTooltip:AddLine(self.label:GetText(), 1, 1, 1, true)
				GameTooltip:Show()
			end)
			row:SetScript("OnLeave", function(self)
				if GameTooltip:IsOwned(self) then
					GameTooltip:Hide()
				end
			end)
			listRows[rowNumber] = row
		end
		-- BugGrabber는 오래된 순서로 저장하므로 목록에서만 순서를 뒤집습니다.
		local index = size - listOffset - rowNumber + 1
		local err = currentSackContents[index]
		row.errorIndex = err and index or nil
		if err then
			row.label:SetText(errorTitle(err))
			row.selected:SetShown(index == currentErrorIndex)
		end
		row:SetShown(err ~= nil)
	end
	for rowNumber = visibleRows + 1, #listRows do
		listRows[rowNumber]:Hide()
	end
end

local function refreshList(revealIndex)
	visibleRows = math.max(1, math.floor((errorList:GetHeight() - 4) / rowHeight))
	local size = #currentSackContents
	local maxOffset = math.max(0, size - visibleRows)
	local offset = listOffset
	if revealIndex then
		local rowNumber = size - revealIndex
		offset = math.max(rowNumber - visibleRows + 1, math.min(offset, rowNumber))
	end
	offset = math.min(maxOffset, math.max(0, offset))
	listSlider:SetMinMaxValues(0, math.max(maxOffset, 1))
	listSlider:SetValue(offset)
	listSlider:SetShown(maxOffset > 0)
	listOffset = offset
	renderList()
end

local lastState
updateSackDisplay = function(forceRefresh, targetIndex)
	forceRefresh = forceRefresh or state ~= lastState
	lastState = state
	for _, tab in ipairs(tabs) do
		if state == tab:GetName() then
			PanelTemplates_SelectTab(tab)
		else
			PanelTemplates_DeselectTab(tab)
		end
	end

	local isOptions = state == "BugSackTabOptions"
	if isOptions and textArea:HasFocus() then
		textArea:ClearFocus()
	end
	optionsFrame:SetShown(isOptions)
	errorList:SetShown(not isOptions)
	scrollArea:SetShown(not isOptions)
	nextButton:SetShown(not isOptions)
	prevButton:SetShown(not isOptions)
	copyButton:SetShown(not isOptions)
	if repairButton then repairButton:SetShown(not isOptions) end
	if sendButton then
		sendButton:SetShown(not isOptions)
	end
	wipeButton:SetShown(isOptions)
	if isOptions then
		wipeButton:SetEnabled(#addon:GetErrors() > 0)
		sessionLabel:SetText(addonName .. " " .. OPTIONS)
		countLabel:SetText()
		return
	end

	local session = BugGrabber:GetSessionId()
	if state == "BugSackTabSession" then
		currentSackContents = addon:GetErrors(session)
	elseif state == "BugSackTabLast" then
		session = session - 1
		currentSackContents = addon:GetErrors(session)
	elseif state == "BugSackSearch" then
		currentSackContents = searchResults
	else
		currentSackContents = addon:GetErrors()
	end
	local size = #currentSackContents
	local previous = currentErrorObject
	local index = targetIndex
	if not index and not forceRefresh and previous then
		-- 새 오류가 도착하거나 오래된 오류가 밀려나도 읽던 오류 객체를 유지합니다.
		for i, err in ipairs(currentSackContents) do
			if err == previous then
				index = i
				break
			end
		end
	end
	if forceRefresh then
		listOffset = 0
	end
	currentErrorIndex = index or size
	local eo = currentSackContents[currentErrorIndex]
	currentErrorObject = eo
	if eo then
		local source = eo.source and sourceFormat:format(eo.source, "error") or localFormat:format("error")
		local timeText = tostring(eo.time)
		if type(eo.time) == "number" then
			local today = eo.session == BugGrabber:GetSessionId() and date("%Y%m%d") == date("%Y%m%d", eo.time)
			timeText = date(today and "%H:%M:%S" or "%Y/%m/%d %H:%M:%S", eo.time)
		end
		sessionLabel:SetText(sessionFormat:format(timeText, source, eo.session))
		countLabel:SetText(countFormat:format(currentErrorIndex, size))
	else
		countLabel:SetText()
		sessionLabel:SetText(session == BugGrabber:GetSessionId() and ("%s (%d)"):format(L["Today"], session) or tostring(session))
	end

	local changed = previous ~= eo
	if changed and textArea:HasFocus() then
		textArea:ClearFocus()
	end
	local formatted = eo and addon:FormatError(eo) or L["You have no bugs, yay!"]
	if changed or formatted ~= displayText then
		displayText = formatted
		-- 새 오류나 반복 횟수 갱신이 Ctrl+C를 위해 선택한 텍스트를 덮어쓰지 않게 합니다.
		if not copyError then
			textArea:SetText(displayText)
		end
	end
	if forceRefresh or changed then
		textArea:SetCursorPosition(0)
		scrollArea:SetVerticalScroll(0)
	end

	nextButton:SetEnabled(eo ~= nil and currentErrorIndex < size)
	prevButton:SetEnabled(eo ~= nil and currentErrorIndex > 1)
	copyButton:SetEnabled(eo ~= nil)
	if repairButton then
		repairButton:SetEnabled(eo ~= nil and not eo.source and WoWForeverGPT
			and type(WoWForeverGPT.RequestBugRepair) == "function" or false)
	end
	if sendButton then
		sendButton:SetEnabled(eo ~= nil)
	end
	refreshList((forceRefresh or changed or targetIndex) and currentErrorIndex or nil)
end

hooksecurefunc(addon, "UpdateDisplay", function()
	if window and window:IsShown() then
		updateSackDisplay()
	end
end)

-- Only invoked when actually clicking a tab
local function setActiveMethod(tab)
	searchLabel:Hide()
	searchBox:Hide()
	sessionLabel:Show()
	wipe(searchResults)
	--[[if searchThrough then
		wipe(searchThrough)
		searchThrough = nil
	end]]

	state = type(tab) == "table" and tab:GetName() or tab
	updateSackDisplay(true)
end

local function filterSack(editbox, userInput)
	-- SetText로 검색창을 비울 때는 탭을 전환하거나 목록을 다시 만들지 않습니다.
	if not userInput then
		return
	end
	for i, t in next, tabs do
		PanelTemplates_DeselectTab(t)
	end
	wipe(searchResults)

	local text = editbox:GetText()
	-- If there's no text in the box, we reset to all bugs so the search can start over
	if not searchThrough or not text or text:trim():len() == 0 then
		state = "BugSackTabAll"
	else
		for i, err in next, searchThrough do
			if err.message and err.message:find(text, 1, true) then
				searchResults[#searchResults + 1] = err
			elseif err.stack and err.stack:find(text, 1, true) then
				searchResults[#searchResults + 1] = err
			elseif err.locals and err.locals:find(text, 1, true) then
				searchResults[#searchResults + 1] = err
			end
		end
		state = "BugSackSearch"
	end
	updateSackDisplay(true)
end

local showSendPopup
do
	local sendPopup, sendText, sendEditBox, sendConfirmButton, sendSession
	function showSendPopup(session)
		if not sendPopup then
			sendPopup = isModern and CreateFrame("Frame", nil, UIParent, "PortraitFrameTexturedBaseTemplate") or CreateFrame("Frame", nil, UIParent)
			sendPopup:Hide()
			sendPopup:SetFrameStrata("DIALOG")
			sendPopup:SetFixedFrameStrata(true)
			sendPopup:SetFrameLevel(1005)
			sendPopup:SetFixedFrameLevel(true)
			sendPopup:SetSize(400, isModern and 164 or 140)
			sendPopup:SetPoint("CENTER")
			sendPopup:EnableMouse(true)

			sendText = sendPopup:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
			sendText:SetSize(360, 0)
			sendText:SetJustifyH("CENTER")
			sendText:SetJustifyV("TOP")
			sendText:SetNonSpaceWrap(true)

			if isModern then
				sendPopup:SetFrameLevelsFromBaseLevel(1005)
				sendPopup:SetTitle(addonName)
				sendPopup:SetTitleOffsets(0, 0)
				sendPopup:SetBorder("HeldBagLayout")
				sendPopup:SetPortraitTextureSizeAndOffset(38, -5, 0)
				sendPopup:SetPortraitTextureRaw(133642)

				sendText:SetPoint("TOP", 0, -40)
			else
				local border = CreateFrame("Frame", nil, sendPopup, "DialogBorderOpaqueTemplate")
				border:SetAllPoints(sendPopup)

				sendText:SetPoint("TOP", 0, -16)
			end

			sendEditBox = CreateFrame("EditBox", nil, sendPopup, "InputBoxTemplate")
			sendEditBox:SetAutoFocus(false)
			sendEditBox:SetSize(220, 20)
			sendEditBox:SetPoint("TOP", sendText, "BOTTOM", 2, -12)
			sendEditBox:SetTextInsets(0, 6, 0, 0)

			local buttonTemplate = isModern and "SharedButtonTemplate" or "UIPanelButtonTemplate"
			sendConfirmButton = CreateFrame("Button", nil, sendPopup, buttonTemplate)
			sendConfirmButton:SetSize(128, 32)
			sendConfirmButton:SetPoint("BOTTOMRIGHT", sendPopup, "BOTTOM", -6, 16)
			sendConfirmButton:SetText(L["Send"])
			sendConfirmButton:SetScript("OnClick", function()
				local recipient = sendEditBox:GetText()
				local sessionId = sendSession
				sendPopup:Hide()
				addon:SendBugsToUser(recipient, sessionId)
			end)

			local closeButton = CreateFrame("Button", nil, sendPopup, buttonTemplate)
			closeButton:SetSize(128, 32)
			closeButton:SetPoint("LEFT", sendConfirmButton, "RIGHT", 12, 0)
			closeButton:SetText(CLOSE)
			closeButton:SetScript("OnClick", function()
				sendPopup:Hide()
			end)

			sendEditBox:SetScript("OnTextChanged", function(self)
				local t = self:GetText():trim()
				if strlenutf8(t) >= 2 and (isForever or not t:find("%s")) then
					sendConfirmButton:Enable()
				else
					sendConfirmButton:Disable()
				end
			end)
			sendEditBox:SetScript("OnEnterPressed", function()
				if sendConfirmButton:IsEnabled() then
					sendConfirmButton:Click()
				end
			end)
			sendEditBox:SetScript("OnEscapePressed", function()
				sendPopup:Hide()
			end)

			sendPopup:SetScript("OnHide", function()
				sendEditBox:ClearFocus()
				sendEditBox:SetText("")
				sendSession = nil
			end)
		end

		sendSession = session
		local msg = L["Send all bugs from the currently viewed session (%d) in the sack to the player specified below."]:format(session)
		sendText:SetText(msg)
		sendEditBox:SetText("")
		sendConfirmButton:Disable()
		sendPopup:Show()
		local height = (isModern and 134 or 110) + sendText:GetStringHeight()
		sendPopup:SetHeight(height)
		sendEditBox:SetFocus()
	end
end

local copyAsMarkdown
local function copyText(err)
	local text = addon:FormatError(err, true)
	-- Use the plain stack for Markdown as well. Color escapes and shortened
	-- paths remain limited to the detail pane.
	if copyAsMarkdown then return ("```\n%s\n```"):format(text:gsub("\n+$", "")) end
	return text
end

local function setWindowLayer(lowered)
	window:SetFrameStrata(lowered and "LOW" or "MEDIUM")
	layerButton:SetText(lowered and labels.front or labels.back)
end

local function positionWindow(x, y)
	local screenWidth, screenHeight = UIParent:GetSize()
	local width, height = window:GetSize()
	-- 프레임 전체 대신 제목줄의 일부만 화면에 남겨, 화면 가장자리로 밀 수 있고
	-- 언제든 그 부분을 잡아 다시 가져올 수 있게 합니다.
	local horizontalLimit = math.max(0, (screenWidth + width) / 2 - 52)
	local minY = -(screenHeight + height) / 2 + 25
	local maxY = (screenHeight - height) / 2 + 7
	x = math.max(-horizontalLimit, math.min(x, horizontalLimit))
	y = math.max(minY, math.min(y, maxY))
	window:ClearAllPoints()
	window:SetPoint("CENTER", UIParent, "CENTER", x, y)
	window:SetUserPlaced(false)
	return x, y
end

local function saveWindowSettings()
	local x, y = window:GetCenter()
	local parentX, parentY = UIParent:GetCenter()
	if not (x and y and parentX and parentY) then
		return
	end
	x, y = positionWindow(x - parentX, y - parentY)
	local width, height = window:GetSize()
	addon.db.sackWindow = { x = x, y = y, width = width, height = height, lowered = window:GetFrameStrata() == "LOW" }
end

local function applyWindowSettings()
	local saved = type(addon.db.sackWindow) == "table" and addon.db.sackWindow or {}
	local function boundedSize(value, fallback, minimum, maximum)
		return math.max(minimum, math.min(tonumber(value) or fallback, maximum))
	end
	window:SetSize(boundedSize(saved.width, defaultWidth, minWidth, maxWidth),
		boundedSize(saved.height, defaultHeight, minHeight, maxHeight))
	positionWindow(tonumber(saved.x) or 0, tonumber(saved.y) or 0)
	setWindowLayer(saved.lowered == true)
end

local function createBugSack()
	window = CreateFrame("Frame", "BugSackFrame", UIParent, isModern and "PortraitFrameTemplate" or nil)
	window:Hide()

	-- UI를 다시 불러오거나 해상도를 바꿔도 마지막 위치와 크기를 복원합니다.
	window:SetMovable(true)
	window:SetResizable(true)
	window:EnableMouse(true)
	window:SetClampedToScreen(false)
	if window.SetResizeBounds then
		window:SetResizeBounds(minWidth, minHeight, maxWidth, maxHeight)
	else
		window:SetMinResize(minWidth, minHeight)
		window:SetMaxResize(maxWidth, maxHeight)
	end
	tinsert(UISpecialFrames, window:GetName())
	if isModern then
		window:SetTitleOffsets(0, 0)
		window:SetBorder("HeldBagLayout")
		window:SetPortraitTextureSizeAndOffset(38, -5, 0)
		window:SetPortraitTextureRaw(133642)
		window.CloseButton:UnregisterAllEvents()
		window.CloseButton:SetScript("OnClick", addon.CloseSack)
	end

	local moving
	local function startMoving()
		moving = true
		window:StartMoving()
	end
	local function stopMoving()
		if moving then
			moving = nil
			window:StopMovingOrSizing()
			saveWindowSettings()
		end
	end

	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", startMoving)
	window:SetScript("OnDragStop", stopMoving)
	window:SetScript("OnShow", function()
		if currentSackContents and state ~= "BugSackTabOptions" then
			refreshList(currentErrorIndex)
		end
		PlaySound(844) -- SOUNDKIT.IG_QUEST_LOG_OPEN
	end)
	window:SetScript("OnHide", function()
		stopMoving()
		textArea:ClearFocus()
		searchBox:Hide()
		searchLabel:Hide()
		sessionLabel:Show()
		searchThrough = nil
		if state == "BugSackSearch" then
			state = "BugSackTabAll"
		end
		currentErrorObject = nil
		currentSackContents = nil
		PlaySound(845) -- SOUNDKIT.IG_QUEST_LOG_CLOSE
	end)


	local titlebg
	if not isModern then
		titlebg = window:CreateTexture(nil, "BORDER")
		titlebg:SetTexture(251966) --"Interface\\PaperDollInfoFrame\\UI-GearManager-Title-Background"
		titlebg:SetPoint("TOPLEFT", 9, -6)
		titlebg:SetPoint("BOTTOMRIGHT", window, "TOPRIGHT", -28, -24)

		local dialogbg = window:CreateTexture(nil, "BACKGROUND")
		dialogbg:SetTexture(136548) --"Interface\\PaperDollInfoFrame\\UI-Character-CharacterTab-L1"
		dialogbg:SetPoint("TOPLEFT", 8, -12)
		dialogbg:SetPoint("BOTTOMRIGHT", -6, 8)
		dialogbg:SetTexCoord(0.255, 1, 0.29, 1)

		local topleft = window:CreateTexture(nil, "BORDER")
		topleft:SetTexture(251963) --"Interface\\PaperDollInfoFrame\\UI-GearManager-Border"
		topleft:SetWidth(64)
		topleft:SetHeight(64)
		topleft:SetPoint("TOPLEFT")
		topleft:SetTexCoord(0.501953125, 0.625, 0, 1)

		local topright = window:CreateTexture(nil, "BORDER")
		topright:SetTexture(251963) --"Interface\\PaperDollInfoFrame\\UI-GearManager-Border"
		topright:SetWidth(64)
		topright:SetHeight(64)
		topright:SetPoint("TOPRIGHT")
		topright:SetTexCoord(0.625, 0.75, 0, 1)

		local top = window:CreateTexture(nil, "BORDER")
		top:SetTexture(251963) --"Interface\\PaperDollInfoFrame\\UI-GearManager-Border"
		top:SetHeight(64)
		top:SetPoint("TOPLEFT", topleft, "TOPRIGHT")
		top:SetPoint("TOPRIGHT", topright, "TOPLEFT")
		top:SetTexCoord(0.25, 0.369140625, 0, 1)

		local bottomleft = window:CreateTexture(nil, "BORDER")
		bottomleft:SetTexture(251963) --"Interface\\PaperDollInfoFrame\\UI-GearManager-Border"
		bottomleft:SetWidth(64)
		bottomleft:SetHeight(64)
		bottomleft:SetPoint("BOTTOMLEFT")
		bottomleft:SetTexCoord(0.751953125, 0.875, 0, 1)

		local bottomright = window:CreateTexture(nil, "BORDER")
		bottomright:SetTexture(251963) --"Interface\\PaperDollInfoFrame\\UI-GearManager-Border"
		bottomright:SetWidth(64)
		bottomright:SetHeight(64)
		bottomright:SetPoint("BOTTOMRIGHT")
		bottomright:SetTexCoord(0.875, 1, 0, 1)

		local bottom = window:CreateTexture(nil, "BORDER")
		bottom:SetTexture(251963) --"Interface\\PaperDollInfoFrame\\UI-GearManager-Border"
		bottom:SetHeight(64)
		bottom:SetPoint("BOTTOMLEFT", bottomleft, "BOTTOMRIGHT")
		bottom:SetPoint("BOTTOMRIGHT", bottomright, "BOTTOMLEFT")
		bottom:SetTexCoord(0.376953125, 0.498046875, 0, 1)

		local left = window:CreateTexture(nil, "BORDER")
		left:SetTexture(251963) --"Interface\\PaperDollInfoFrame\\UI-GearManager-Border"
		left:SetWidth(64)
		left:SetPoint("TOPLEFT", topleft, "BOTTOMLEFT")
		left:SetPoint("BOTTOMLEFT", bottomleft, "TOPLEFT")
		left:SetTexCoord(0.001953125, 0.125, 0, 1)

		local right = window:CreateTexture(nil, "BORDER")
		right:SetTexture(251963) --"Interface\\PaperDollInfoFrame\\UI-GearManager-Border"
		right:SetWidth(64)
		right:SetPoint("TOPRIGHT", topright, "BOTTOMRIGHT")
		right:SetPoint("BOTTOMRIGHT", bottomright, "TOPRIGHT")
		right:SetTexCoord(0.1171875, 0.2421875, 0, 1)

		local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", isModern and -3 or 2, isModern and -3 or 1)
		close:SetScript("OnClick", addon.CloseSack)
	end

	if isModern then
		countLabel = window.TitleContainer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		countLabel:SetPoint("RIGHT", window.CloseButton, "LEFT", -5, 0)
	else
		countLabel = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		countLabel:SetPoint("TOPRIGHT", titlebg, -6, -3)
	end
	countLabel:SetJustifyH("RIGHT")
	countLabel:SetTextColor(1, 1, 1, 1)

	if isModern then
		sessionLabel = CreateFrame("Button", nil, window.TitleContainer)
		sessionLabel:SetPoint("TOPLEFT", window.TitleContainer, "TOPLEFT", 40, isRetail and -2 or 0)
		sessionLabel:SetPoint("BOTTOMRIGHT", window.TitleContainer, "BOTTOMRIGHT", -60, 0)
	else
		sessionLabel = CreateFrame("Button", nil, window)
		sessionLabel:SetPoint("TOPLEFT", titlebg, 6, -1)
		sessionLabel:SetPoint("BOTTOMRIGHT", titlebg, "BOTTOMRIGHT", -26, 1)
	end
	sessionLabel:SetNormalFontObject("GameFontNormalLeft")
	sessionLabel:SetHighlightFontObject("GameFontHighlightLeft")
	sessionLabel:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
	sessionLabel:RegisterForDrag("LeftButton")
	sessionLabel:SetScript("OnDragStart", startMoving)
	sessionLabel:SetScript("OnDragStop", stopMoving)
	sessionLabel:SetScript("OnDoubleClick", function()
		sessionLabel:Hide()
		searchLabel:Show()
		searchBox:Show()
		searchThrough = state == "BugSackTabOptions" and addon:GetErrors() or currentSackContents
	end)
	sessionLabel:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT", -8, 8)
		GameTooltip:AddLine(addonName)
		GameTooltip:AddLine(L.quickTipsDoubleClick, 1, 1, 1, 1)
		GameTooltip:AddLine(L.quickTipsLeftClick, 1, 1, 1, 1)
		GameTooltip:Show()
	end)
	sessionLabel:SetScript("OnLeave", function(self)
		if GameTooltip:IsOwned(self) then
			GameTooltip:Hide()
		end
	end)

	if isModern then
		searchLabel = window.TitleContainer:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		searchLabel:SetPoint("TOPLEFT", window.TitleContainer, "TOPLEFT", 40, isRetail and -2 or 0)
		searchLabel:SetPoint("BOTTOMLEFT", window.TitleContainer, "BOTTOMLEFT", 40, 0)
	else
		searchLabel = window:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		searchLabel:SetPoint("TOPLEFT", titlebg, 6, -3)
	end
	searchLabel:SetText(L["Filter"] .. ":")
	searchLabel:SetJustifyH("LEFT")
	searchLabel:SetTextColor(1, 1, 1, 1)
	searchLabel:Hide()

	if isModern then
		searchBox = CreateFrame("EditBox", nil, window.TitleContainer)
		searchBox:SetPoint("TOPLEFT", searchLabel, "TOPRIGHT", 6, 1)
		searchBox:SetPoint("BOTTOMRIGHT", window.TitleContainer, "BOTTOMRIGHT", -60, 0)
	else
		searchBox = CreateFrame("EditBox", nil, window, "BackdropTemplate")
		searchBox:SetPoint("TOPLEFT", searchLabel, "TOPRIGHT", 6, 1)
		searchBox:SetPoint("BOTTOMRIGHT", titlebg, "BOTTOMRIGHT", -26, 1)
		searchBox:SetBackdrop({
			edgeFile = nil,
			bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
			insets = { left = 0, right = 0, top = 0, bottom = 0 },
			tile = true,
			tileSize = 16,
			edgeSize = 1,
		})
		searchBox:SetBackdropColor(0, 0, 0, 0.5)
	end
	searchBox:SetTextInsets(4, 4, 0, 0)
	searchBox:SetMaxLetters(50)
	searchBox:SetFontObject("ChatFontNormal")
	searchBox:SetScript("OnShow", function(self)
		self:SetFocus()
	end)
	searchBox:SetScript("OnHide", function(self)
		self:ClearFocus()
		self:SetText("")
	end)
	searchBox:SetScript("OnEscapePressed", addon.CloseSack)
	searchBox:SetScript("OnTextChanged", filterSack)
	searchBox:SetAutoFocus(false)
	searchBox:Hide()

	local buttonTemplate = isModern and "SharedButtonTemplate" or "UIPanelButtonTemplate"
	local function footerButton(name, width, text, onClick)
		local button = CreateFrame("Button", name, window, buttonTemplate)
		button:SetSize(width, 25)
		button:SetText(text)
		button:SetScript("OnClick", onClick)
		return button
	end
	local function addTooltip(button, getText)
		button:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(getText(), 1, 1, 1, true)
			GameTooltip:Show()
		end)
		button:SetScript("OnLeave", function(self)
			if GameTooltip:IsOwned(self) then
				GameTooltip:Hide()
			end
		end)
	end

	prevButton = footerButton("BugSackPrevButton", 94, L["< Previous"], function()
		updateSackDisplay(false, IsShiftKeyDown() and 1 or currentErrorIndex - 1)
	end)
	prevButton:SetPoint("BOTTOMLEFT", 13, 10)
	nextButton = footerButton("BugSackNextButton", 94, L["Next >"], function()
		updateSackDisplay(false, IsShiftKeyDown() and #currentSackContents or currentErrorIndex + 1)
	end)
	nextButton:SetPoint("LEFT", prevButton, "RIGHT", 5, 0)

	layerButton = footerButton("BugSackLayerButton", 72, labels.back, function()
		setWindowLayer(window:GetFrameStrata() ~= "LOW")
		saveWindowSettings()
	end)
	layerButton:SetPoint("BOTTOMRIGHT", -27, 10)
	addTooltip(layerButton, function()
		return window:GetFrameStrata() == "LOW" and labels.frontHelp or labels.backHelp
	end)

	copyButton = footerButton("BugSackCopyButton", 96, labels.copy, function()
		if currentErrorObject then
			-- 게임의 키보드 복사를 사용합니다. 오류 전체를 올려 두고 한 번에 선택합니다.
			textArea:SetFocus()
			copyError = currentErrorObject
			copyAsMarkdown = IsShiftKeyDown()
			textArea:SetText(copyText(copyError))
			textArea:SetCursorPosition(0)
			textArea:HighlightText()
			copyButton:SetText("Ctrl+C")
		end
	end)
	copyButton:SetPoint("RIGHT", layerButton, "LEFT", -5, 0)
	addTooltip(copyButton, function() return labels.copyHelp end)

	if isForever then
		repairButton = footerButton("BugSackAIRepairButton", 100, ko and "AI 자동 수정" or "AI repair", function()
			local err = currentErrorObject
			if not err or err.source or not WoWForeverGPT or not WoWForeverGPT.RequestBugRepair then return end
			-- Send the selected local error only. Captured locals can contain
			-- character names or text and are never attached to this request.
			local accepted, reason = WoWForeverGPT.RequestBugRepair(err.message, err.stack)
			if not accepted then print("[BugSack AI] " .. reason) end
		end)
		repairButton:SetPoint("BOTTOM", 0, 10)
		addTooltip(repairButton, function()
			return ko and "선택한 오류를 WoW AI에 보내고 검증된 수정을 적용합니다."
				or "Send the selected error to WoW AI and apply a validated fix."
		end)
	end

	if addon.Serialize then
		sendButton = footerButton("BugSackSendButton", 102, L["Send bugs"], function()
			local eo = currentErrorObject
			if eo then showSendPopup(eo.session) end
		end)
		sendButton:SetPoint("RIGHT", copyButton, "LEFT", -5, 0)
	end

	wipeButton = footerButton("BugSackWipeButton", 202, L["Wipe saved bugs"], function()
		addon:Reset()
	end)
	wipeButton:SetPoint("BOTTOM", 0, 10)

	errorList = CreateFrame("Frame", nil, window)
	errorList:SetWidth(listWidth)
	errorList:SetPoint("TOPLEFT", 12, isModern and -38 or -34)
	errorList:SetPoint("BOTTOMLEFT", 12, 39)
	errorList:EnableMouse(true)
	errorList:EnableMouseWheel(true)
	local listBackground = errorList:CreateTexture(nil, "BACKGROUND")
	listBackground:SetAllPoints()
	listBackground:SetColorTexture(0, 0, 0, 0.35)

	listSlider = CreateFrame("Slider", nil, errorList)
	listSlider:SetPoint("TOPRIGHT", -2, -3)
	listSlider:SetPoint("BOTTOMRIGHT", -2, 3)
	listSlider:SetWidth(10)
	listSlider:SetOrientation("VERTICAL")
	listSlider:SetValueStep(1)
	listSlider:SetObeyStepOnDrag(true)
	listSlider:EnableMouse(true)
	local track = listSlider:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	track:SetColorTexture(1, 1, 1, 0.11)
	listSlider:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
	local thumb = listSlider:GetThumbTexture()
	thumb:SetSize(10, 19)
	thumb:SetTexCoord(0.20, 0.80, 0.125, 0.875)
	listSlider:SetScript("OnValueChanged", function(_, value)
		if currentSackContents then
			local maxOffset = math.max(0, #currentSackContents - visibleRows)
			listOffset = math.min(maxOffset, math.floor(value + 0.5))
			renderList()
		end
	end)
	errorList:SetScript("OnMouseWheel", function(_, delta)
		if listSlider:IsShown() then
			listSlider:SetValue(listSlider:GetValue() - delta * 3)
		end
	end)

	local resize = CreateFrame("Button", nil, window)
	resize:SetSize(17, 17)
	resize:SetPoint("BOTTOMRIGHT", -6, 7)
	resize:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	resize:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	local sizing
	resize:SetScript("OnMouseDown", function(_, button)
		if button == "LeftButton" then
			sizing = true
			window:StartSizing("BOTTOMRIGHT")
		end
	end)
	local function stopSizing()
		if sizing then
			sizing = nil
			window:StopMovingOrSizing()
			saveWindowSettings()
		end
	end
	resize:SetScript("OnMouseUp", stopSizing)
	resize:SetScript("OnHide", stopSizing)
	applyWindowSettings()


	wipeButton:SetScript("OnClick", function()
		addon:Reset()
	end)
	wipeButton:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Wipe saved bugs"])
		GameTooltip:AddLine(L.wipeDesc, 1, 1, 1, 1)
		GameTooltip:Show()
	end)
	wipeButton:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	if isModern then
		scrollArea = CreateFrame("ScrollFrame", nil, window, "ScrollFrameTemplate")
		scrollArea:SetPoint("TOPLEFT", errorList, "TOPRIGHT", 10, 0)
		scrollArea:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -24, 39)

		textArea = CreateFrame("EditBox", "BugSackScrollText", scrollArea)
		scrollArea:SetScrollChild(textArea)
		textArea:SetTextColor(1, 1, 1, 1)
	else
		scrollArea = CreateFrame("ScrollFrame", nil, window, "UIPanelScrollFrameTemplate")
		scrollArea:SetPoint("TOPLEFT", errorList, "TOPRIGHT", 10, 0)
		scrollArea:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -30, 39)

		textArea = CreateFrame("EditBox", "BugSackScrollText", scrollArea)
		scrollArea:SetScrollChild(textArea)
		textArea:SetTextColor(0.5, 0.5, 0.5, 1)
	end
	textArea:SetAutoFocus(false)
	textArea:SetMultiLine(true)
	textArea:SetFontObject(_G[addon.db.fontSize] or GameFontHighlightSmall)
	textArea:SetMaxLetters(0)
	textArea:EnableMouse(true)
	textArea:SetScript("OnEscapePressed", addon.CloseSack)
	textArea:SetScript("OnEditFocusLost", function()
		if copyError then
			copyError = nil
			copyButton:SetText(labels.copy)
			textArea:SetText(displayText or "")
		end
	end)
	textArea:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			-- 복사할 수 있는 EditBox를 쓰되, 키 입력이나 붙여넣기로 로그가 바뀌지 않게 복구합니다.
			self:SetText(copyError and copyText(copyError) or displayText or "")
			if copyError then
				self:HighlightText()
			end
		end
	end)
	scrollArea:HookScript("OnSizeChanged", function(_, width)
		textArea:SetWidth(math.max(width, 1))
	end)
	textArea:SetWidth(math.max(scrollArea:GetWidth(), 1))

	optionsFrame = CreateFrame("Frame", nil, window)
	optionsFrame:SetPoint("TOPLEFT", errorList)
	optionsFrame:SetPoint("BOTTOMRIGHT", scrollArea)
	errorList:SetScript("OnSizeChanged", function()
		if currentSackContents then
			refreshList(state ~= "BugSackTabOptions" and currentErrorIndex or nil)
		end
	end)
	addon:CreateOptionsTab(optionsFrame)

	if isModern then
		local allBugsTab = CreateFrame("Button", "BugSackTabAll", window, "PanelTabButtonTemplate")
		allBugsTab:SetPoint("BOTTOMLEFT", 10, -30)
		allBugsTab.Text:SetText(L["All bugs"])
		allBugsTab:SetScript("OnClick", setActiveMethod)
		allBugsTab.bugs = "all"

		local currentSessionTab = CreateFrame("Button", "BugSackTabSession", window, "PanelTabButtonTemplate")
		currentSessionTab:SetPoint("LEFT", allBugsTab, "RIGHT", 4, 0)
		currentSessionTab.Text:SetText(L["Current session"])
		currentSessionTab:SetScript("OnClick", setActiveMethod)
		currentSessionTab.bugs = "currentSession"

		local previousSessionTab = CreateFrame("Button", "BugSackTabLast", window, "PanelTabButtonTemplate")
		previousSessionTab:SetPoint("LEFT", currentSessionTab, "RIGHT", 4, 0)
		previousSessionTab.Text:SetText(L["Previous session"])
		previousSessionTab:SetScript("OnClick", setActiveMethod)
		previousSessionTab.bugs = "previousSession"

		local optionsTab = CreateFrame("Button", "BugSackTabOptions", window, "PanelTabButtonTemplate")
		optionsTab:SetPoint("LEFT", previousSessionTab, "RIGHT", 4, 0)
		optionsTab.Text:SetText(OPTIONS)
		optionsTab:SetScript("OnClick", setActiveMethod)

		tabs = { allBugsTab, currentSessionTab, previousSessionTab, optionsTab }
		for i = 1, #tabs do
			local tab = tabs[i]
			if i == 1 then
				PanelTemplates_SelectTab(tab)
			else
				PanelTemplates_DeselectTab(tab)
			end
		end
	else
		local all = CreateFrame("Button", "BugSackTabAll", window, "CharacterFrameTabButtonTemplate")
		all:SetPoint("TOPLEFT", window, "BOTTOMLEFT", isRetail and 10 or 0, isRetail and 6 or 8)
		all:SetText(L["All bugs"])
		all:SetScript("OnLoad", nil)
		all:SetScript("OnShow", nil)
		all:SetScript("OnClick", setActiveMethod)
		all.bugs = "all"

		local session = CreateFrame("Button", "BugSackTabSession", window, "CharacterFrameTabButtonTemplate")
		session:SetPoint("LEFT", all, "RIGHT")
		session:SetText(L["Current session"])
		session:SetScript("OnLoad", nil)
		session:SetScript("OnShow", nil)
		session:SetScript("OnClick", setActiveMethod)
		session.bugs = "currentSession"

		local last = CreateFrame("Button", "BugSackTabLast", window, "CharacterFrameTabButtonTemplate")
		last:SetPoint("LEFT", session, "RIGHT")
		last:SetText(L["Previous session"])
		last:SetScript("OnLoad", nil)
		last:SetScript("OnShow", nil)
		last:SetScript("OnClick", setActiveMethod)
		last.bugs = "previousSession"

		local options = CreateFrame("Button", "BugSackTabOptions", window, "CharacterFrameTabButtonTemplate")
		options:SetPoint("LEFT", last, "RIGHT")
		options:SetText(OPTIONS)
		options:SetScript("OnLoad", nil)
		options:SetScript("OnShow", nil)
		options:SetScript("OnClick", setActiveMethod)

		tabs = { all, session, last, options }
		local size = 112
		for i, t in next, tabs do
			PanelTemplates_TabResize(t, nil, size, size)
			if i == 1 then
				PanelTemplates_SelectTab(t)
			else
				PanelTemplates_DeselectTab(t)
			end
		end
	end
end

-- Called when the sack is supposed to be opened or refreshed,
-- and can only be called by :OpenSack or something that is available
-- from the sack window, so we know that currentSackContents is set.
local function show()
	if createBugSack then
		createBugSack()
		createBugSack = nil
	end
	updateSackDisplay(true)
	window:Show()
end

function addon:ResetWindowPosition()
	addon.db.sackWindow = nil
	if window then
		applyWindowSettings()
	end
	addon:OpenSack()
end

function addon:CloseSack()
	if window and window:IsShown() then
		window:Hide()
	end
end

function addon:OpenSack()
	if window and window:IsShown() then
		-- Window is already open, we just need to update various texts.
		return
	end
	if state == "BugSackTabOptions" then
		state = "BugSackTabAll"
	end

	-- XXX we should show the most recent error (from this session) that has not previously been shown in the sack
	-- XXX so, 5 errors are caught, the user clicks the icon, we start it at the first of those 5 errors.
	--[[if not currentSackContents then
		currentSackContents = BugGrabber:GetDB(currentSackSession)
	end]]
	show()
end

function addon:OpenConfig()
	state = "BugSackTabOptions"
	show()
end
