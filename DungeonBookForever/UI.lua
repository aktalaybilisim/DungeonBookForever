local ADDON, ns = ...

local UI = {}
ns.UI = UI

local Core = ns.Core
local Util = ns.Util
local L, T = ns.L, ns.T

local FONT = "Fonts\\FRIZQT__.TTF"
local NUM_FONT = "Fonts\\ARIALN.TTF"
local atan2 = math.atan2 or math.atan
local ROCK_BG = "Interface\\FrameGeneral\\UI-Background-Rock"
local DARK_BG = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
local TIP_BG  = "Interface\\Tooltips\\UI-Tooltip-Background"
local TIP_BDR = "Interface\\Tooltips\\UI-Tooltip-Border"
local QL_HL   = "Interface\\QuestFrame\\UI-QuestLogTitleHighlight"
local BD = BackdropTemplateMixin and "BackdropTemplate" or nil

local C_BRONZE2 = { 0.50, 0.38, 0.21 }
local C_TITLE   = { 1.00, 0.82, 0.00 }
local C_PARCH   = { 0.93, 0.85, 0.68 }
local C_MUTED   = { 0.56, 0.51, 0.46 }
local CYAN_RGB  = { 0.22, 0.91, 1.00 }
local GREEN_RGB = { 0.28, 0.90, 0.42 }

local HEAVY = {
	border = "heavybronze-frame-basic",
	tl = "heavybronze-horz-cornerbracket-TL",
	br = "heavybronze-horz-cornerbracket-BR",
}

local W = {}
local S = {
	dungeonSteps = {},
	dungeonChainOpen = {}, -- the chains whose quests are shown
	dungeonTour = false,
	follow = nil,
	guideFilter = "dungeon",
	guideTab = "quests",
	guideWing = 0,
	guideQuery = "",
	guideGalleryOpen = nil,
	guideCollapsed = {},
	guideBossCollapsed = {},
	guideForcedKey = nil,
	guideAutoTab = true,
	lootFocus = nil,           -- { key, itemID, boss, from, jump }: the drop a click on another page asked for
	guideBatchGen = 0,
	trackerQueued = false,
	trackerTries = 0,
	trackerWaiting = false,
	lootTipRow = nil,
	lootCompareOn = false,
	guardedTips = {},
}
local Pools = { texts = {} }
local H = {}
UI.H = H
H.FONT, H.NUM_FONT = FONT, NUM_FONT
H.ROCK_BG, H.DARK_BG, H.TIP_BG, H.TIP_BDR, H.QL_HL, H.BD = ROCK_BG, DARK_BG, TIP_BG, TIP_BDR, QL_HL, BD
H.C_BRONZE2, H.C_TITLE, H.C_PARCH, H.C_MUTED, H.CYAN_RGB, H.GREEN_RGB = C_BRONZE2, C_TITLE, C_PARCH, C_MUTED, CYAN_RGB, GREEN_RGB

-- ---------------------------------------------------------------------------------------------
-- Native Blizzard Art, Fonts & Chrome Primitives (genuine Blizzard textures and atlases only)

local function atlasExists(name)
	if not (C_Texture and C_Texture.GetAtlasInfo) then return false end
	local ok, info = pcall(C_Texture.GetAtlasInfo, name)
	return ok and info ~= nil
end

local function setAtlas(tex, atlas, useAtlasSize)
	return atlas ~= nil and tex.SetAtlas ~= nil and pcall(tex.SetAtlas, tex, atlas, useAtlasSize) == true
end

local function hasHeavyBronze()
	return atlasExists(HEAVY.border)
end

local function hasQuestLogArt()
	return atlasExists("QuestLog-main-background") or atlasExists("QuestLog-frame-devider")
end

local function setTextureOrAtlas(tex, atlasName, fallbackPath, fallbackCoords)
	if atlasName and atlasExists(atlasName) and setAtlas(tex, atlasName, false) then
		return true
	end
	tex:SetTexture(fallbackPath)
	if fallbackCoords and tex.SetTexCoord then
		tex:SetTexCoord(fallbackCoords[1], fallbackCoords[2], fallbackCoords[3], fallbackCoords[4])
	elseif tex.SetTexCoord then
		tex:SetTexCoord(0, 1, 0, 1)
	end
	return false
end

local function setVerticalGradient(tex, botR, botG, botB, botA, topR, topG, topB, topA)
	if tex.SetGradient and type(_G.CreateColor) == "function" then
		local ok = pcall(tex.SetGradient, tex, "VERTICAL",
			_G.CreateColor(botR, botG, botB, botA),
			_G.CreateColor(topR, topG, topB, topA))
		if ok then return true end
	end
	if tex.SetGradientAlpha then
		local ok = pcall(tex.SetGradientAlpha, tex, "VERTICAL", botR, botG, botB, botA, topR, topG, topB, topA)
		if ok then return true end
	end
	tex:SetVertexColor((botR + topR) * 0.5, (botG + topG) * 0.5, (botB + topB) * 0.5, math.max(botA, topA) * 0.50)
	return false
end

local function setHorizontalGradient(tex, leftR, leftG, leftB, leftA, rightR, rightG, rightB, rightA)
	if tex.SetGradient and type(_G.CreateColor) == "function" then
		local ok = pcall(tex.SetGradient, tex, "HORIZONTAL",
			_G.CreateColor(leftR, leftG, leftB, leftA),
			_G.CreateColor(rightR, rightG, rightB, rightA))
		if ok then return true end
	end
	if tex.SetGradientAlpha then
		local ok = pcall(tex.SetGradientAlpha, tex, "HORIZONTAL", leftR, leftG, leftB, leftA, rightR, rightG, rightB, rightA)
		if ok then return true end
	end
	tex:SetVertexColor((leftR + rightR) * 0.5, (leftG + rightG) * 0.5, (leftB + rightB) * 0.5, math.max(leftA, rightA) * 0.65)
	return false
end

local function attachSectionChrome(r)
	local bg = r:CreateTexture(nil, "BACKGROUND", nil, -2)
	bg:SetPoint("TOPLEFT", r, "TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -1, 1)
	bg:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
	bg:Hide()
	r._secBg = bg

	local acc = r:CreateTexture(nil, "ARTWORK", nil, -1)
	acc:SetPoint("TOPLEFT", r, "TOPLEFT", 1, -1)
	acc:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 1, 1)
	acc:SetWidth(3)
	acc:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
	acc:Hide()
	r._secAccent = acc

	local topLn = r:CreateTexture(nil, "ARTWORK", nil, -1)
	topLn:SetPoint("TOPLEFT", r, "TOPLEFT", 1, -1)
	topLn:SetPoint("TOPRIGHT", r, "TOPRIGHT", -1, -1)
	topLn:SetHeight(1)
	topLn:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
	topLn:Hide()
	r._secTop = topLn

	local botLn = r:CreateTexture(nil, "ARTWORK", nil, -1)
	botLn:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 1, 1)
	botLn:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", -1, 1)
	botLn:SetHeight(1)
	botLn:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
	botLn:Hide()
	r._secBot = botLn
end

local function paintSectionChrome(r, show, c)
	if not show then
		if r._secBg then r._secBg:Hide() end
		if r._secAccent then r._secAccent:Hide() end
		if r._secTop then r._secTop:Hide() end
		if r._secBot then r._secBot:Hide() end
		return
	end
	local col = c or C_TITLE
	local cr, cg, cb = col[1] or 1.0, col[2] or 0.82, col[3] or 0.20
	if r._secBg then
		setHorizontalGradient(r._secBg, cr * 0.34, cg * 0.34, cb * 0.34, 0.62, cr * 0.14, cg * 0.14, cb * 0.14, 0.24)
		r._secBg:Show()
	end
	if r._secAccent then
		r._secAccent:ClearAllPoints()
		r._secAccent:SetPoint("TOPLEFT", r, "TOPLEFT", 1, -1)
		r._secAccent:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 1, 1)
		r._secAccent:SetWidth(3)
		r._secAccent:SetVertexColor(cr, cg, cb, 0.96)
		r._secAccent:Show()
	end
	if r._secTop then
		setHorizontalGradient(r._secTop, cr, cg, cb, 0.42, cr, cg, cb, 0.08)
		r._secTop:Show()
	end
	if r._secBot then
		setHorizontalGradient(r._secBot, cr, cg, cb, 0.58, cr, cg, cb, 0.14)
		r._secBot:Show()
	end
end

local function num(v)
	if v == nil or ns.isSecret(v) then return nil end
	return tonumber(v)
end

local function rgbHex(r, g, b)
	return string.format("|cff%02x%02x%02x",
		math.floor((r or 1) * 255 + 0.5),
		math.floor((g or 1) * 255 + 0.5),
		math.floor((b or 1) * 255 + 0.5))
end

H.FLAT_TEX = "Interface\\ChatFrame\\ChatFrameBackground"
H.setHorizontalGradient = setHorizontalGradient
H.attachSectionChrome = attachSectionChrome
H.paintSectionChrome = paintSectionChrome
H.atlasExists = atlasExists
H.setAtlas = setAtlas
H.setTextureOrAtlas = setTextureOrAtlas
H.num = num
H.rgbHex = rgbHex

-- Render a crash-safe 2D boss avatar portrait using Blizzard's SetPortraitTextureFromCreatureDisplayID
-- (zero PlayerModel frames; falls back cleanly to 2D chest or skull icon when displayId is absent).
function H.setBossAvatarTexture(tex, displayId, bossKind, mask)
	if not tex then return false end
	if tex.SetDesaturated then tex:SetDesaturated(false) end
	if bossKind == "chest" then
		if mask and mask.Hide then mask:Hide() end
		tex:SetTexture("Interface\\Icons\\INV_Box_01")
		if tex.SetTexCoord then tex:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
		tex:SetVertexColor(1, 1, 1, 1)
		return false
	end
	if type(displayId) == "number" and displayId > 0 and type(_G.SetPortraitTextureFromCreatureDisplayID) == "function" then
		if mask and mask.Show then mask:Show() end
		if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
		local ok = pcall(_G.SetPortraitTextureFromCreatureDisplayID, tex, displayId)
		if ok then
			tex:SetVertexColor(1, 1, 1, 1)
			return true
		end
	end
	if mask and mask.Hide then mask:Hide() end
	tex:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
	if tex.SetTexCoord then tex:SetTexCoord(0, 1, 0, 1) end
	if bossKind == "rare" then tex:SetVertexColor(0.68, 0.92, 1.0, 1)
	else tex:SetVertexColor(1, 1, 1, 1) end
	return false
end

function H.packList(text, maxLen)
	local items = {}
	local sep = text:find(" / ", 1, true) and " / " or ", "
	local pos = 1
	while true do
		local a, b = text:find(sep, pos, true)
		if not a then
			items[#items + 1] = text:sub(pos)
			break
		end
		items[#items + 1] = text:sub(pos, a - 1)
		pos = b + 1
	end
	local lines, cur = {}, nil
	for _, item in ipairs(items) do
		if cur and #cur + #sep + #item > maxLen then
			lines[#lines + 1] = cur
			cur = item
		else
			cur = cur and (cur .. sep .. item) or item
		end
	end
	if cur then lines[#lines + 1] = cur end
	return lines
end

function H.getUiFont()
	local qmf = QuestMapFrame or (WorldMapFrame and WorldMapFrame.QuestLog)
	local qf = qmf and (type(qmf.QuestsFrame) == "table" or type(qmf.QuestsFrame) == "userdata") and qmf.QuestsFrame or nil
	local sb = (qf and (type(qf.SearchBox) == "table" or type(qf.SearchBox) == "userdata") and qf.SearchBox)
		or (qmf and (type(qmf.SearchBox) == "table" or type(qmf.SearchBox) == "userdata") and qmf.SearchBox)
		or nil
	if sb and sb.GetFont then
		local ok, f = pcall(sb.GetFont, sb)
		if ok and type(f) == "string" and f ~= "" then return f end
	end
	if _G and _G.GameFontNormal and _G.GameFontNormal.GetFont then
		local ok, f = pcall(_G.GameFontNormal.GetFont, _G.GameFontNormal)
		if ok and type(f) == "string" and f ~= "" then return f end
	end
	if _G and _G.GameFontHighlightSmall and _G.GameFontHighlightSmall.GetFont then
		local ok, f = pcall(_G.GameFontHighlightSmall.GetFont, _G.GameFontHighlightSmall)
		if ok and type(f) == "string" and f ~= "" then return f end
	end
	if _G and type(_G.STANDARD_TEXT_FONT) == "string" and _G.STANDARD_TEXT_FONT ~= "" then
		return _G.STANDARD_TEXT_FONT
	end
	return FONT
end

local function makeText(parent, size, fontPath, r, g, b, flags)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	local useLive = (fontPath == nil or fontPath == FONT or fontPath == NUM_FONT)
	local path = useLive and H.getUiFont() or fontPath
	local sz = size or 12
	local fl = flags or ""
	fs:SetFont(path, sz, fl)
	if useLive then
		Pools.texts[#Pools.texts + 1] = { fs = fs, size = sz, flags = fl }
	end
	fs:SetTextColor(r or C_PARCH[1], g or C_PARCH[2], b or C_PARCH[3])
	fs:SetShadowOffset(1, -1)
	fs:SetShadowColor(0, 0, 0, 0.95)
	return fs
end
H.makeText = makeText

function H.textWidth(fs)
	local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
	return (type(w) == "number" and not ns.isSecret(w)) and w or 0
end

-- PWui Forever's theme (optional: without PWui nothing changes).
--   H.themeArt(tex, owner)                    art we never colour: PWui keeps it in the theme from now on
--   H.themed(obj, owner, r, g, b, a, art)     a colour of ours that follows the theme: a backdrop's border (obj is a
--                                             frame), a line, or (art) a picture with colours of its own (a texture)
--   H.meant(obj, r, g, b, a)                  a colour with a meaning (quality, owned, rare, selected, hover): the
--                                             theme leaves it
-- owner: the frame it is worn on. What is pinned to the screen has owner._themeArea = "bars", the rest is "windows".
do
	local worn = setmetatable({}, { __mode = "k" }) -- frame or texture -> { area, r, g, b, a, art }
	local listening = false

	local function call(name, ...)
		local P = _G.PWui
		if type(P) ~= "table" or type(P[name]) ~= "function" then return false end
		return pcall(P[name], ...)
	end

	local function areaOf(frame)
		while frame do
			if frame._themeArea then return frame._themeArea end
			frame = frame.GetParent and frame:GetParent()
		end
		return "windows"
	end

	local function put(obj, r, g, b, a)
		if obj.SetBackdropBorderColor then obj:SetBackdropBorderColor(r, g, b, a) else obj:SetVertexColor(r, g, b, a) end
	end

	local function paint(obj, c)
		local area, r, g, b, a = c[1], c[2], c[3], c[4], c[5]
		if c[6] then
			-- Grey it first, as PWui does with the game's art
			local ok, on, grey, tr, tg, tb = call("Tint", area)
			if ok then
				if obj.SetDesaturated then obj:SetDesaturated(on and grey or false) end
				if on then r, g, b = tr, tg, tb end
			end
		else
			local ok, tr, tg, tb = call("Color", area, r, g, b)
			if ok and tr then r, g, b = tr, tg, tb end
		end
		put(obj, r, g, b, a)
	end

	local function repaint()
		for obj, c in pairs(worn) do paint(obj, c) end
	end

	function H.themeArt(tex, owner)
		call("Dark", tex, areaOf(owner))
	end

	function H.themed(obj, owner, r, g, b, a, art)
		if not listening then listening = (call("OnChange", repaint)) end
		local c = worn[obj] or {}
		c[1], c[2], c[3], c[4], c[5], c[6] = areaOf(owner), r, g, b, a, art
		worn[obj] = c
		paint(obj, c)
	end

	function H.meant(obj, r, g, b, a)
		local c = worn[obj]
		worn[obj] = nil
		if c and c[6] and obj.SetDesaturated then obj:SetDesaturated(false) end
		put(obj, r, g, b, a)
	end
end

-- The game's tooltip background lets what is behind it show through, so a menu needs solid rock under it
function H.solidBack(frame)
	local rock = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
	rock:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
	rock:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
	rock:SetTexture(ROCK_BG)
	H.themed(rock, frame, 0.30, 0.27, 0.24, 1, true)
	frame._solidBack = rock
end

local function styleCamelotWindow(frame)
	if hasHeavyBronze() and frame.CreateTexture then
		if frame.SetBackdrop then
			frame:SetBackdrop(nil)
		end
		local rock = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
		rock:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
		rock:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
		rock:SetTexture(ROCK_BG, "REPEAT", "REPEAT")
		if rock.SetHorizTile then rock:SetHorizTile(true) end
		if rock.SetVertTile then rock:SetVertTile(true) end
		H.themed(rock, frame, 0.55, 0.50, 0.45, 0.96, true)

		local wash = frame:CreateTexture(nil, "BACKGROUND", nil, -4)
		wash:SetPoint("TOPLEFT", frame, "TOPLEFT", 3, -3)
		wash:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, 3)
		wash:SetTexture(DARK_BG)
		wash:SetVertexColor(0.06, 0.05, 0.04, 0.72)

		local bFrame = CreateFrame("Frame", nil, frame)
		bFrame:SetAllPoints(frame)
		bFrame:SetFrameLevel((frame:GetFrameLevel() or 10) + 18)

		local border = bFrame:CreateTexture(nil, "BORDER", nil, 1)
		border:SetPoint("TOPLEFT", frame, "TOPLEFT", -7, 10)
		border:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 7, -10)
		setAtlas(border, HEAVY.border, false)
		H.themeArt(border, frame)

		frame._rivets = {}
		for _, pair in ipairs({ { HEAVY.tl, "TOPLEFT" }, { HEAVY.br, "BOTTOMRIGHT" } }) do
			local rv = bFrame:CreateTexture(nil, "ARTWORK", nil, 2)
			frame._rivets[#frame._rivets + 1] = rv
			if setAtlas(rv, pair[1], true) then
				local rw, rh = rv:GetSize()
				if type(rw) == "number" and rw > 24 and type(rh) == "number" then
					rv:SetSize(24, 24 * rh / rw)
				end
				rv:SetPoint(pair[2], border, pair[2], 0, 0)
				H.themeArt(rv, frame)
			end
		end

		if frame.SetClampRectInsets then frame:SetClampRectInsets(-8, 8, 10, -10) end
		frame._borderFrame = bFrame
		return
	end

	-- Classic Era fallback: authentic Blizzard dark dialog background + tooltip bronze border
	if frame.CreateTexture then H.solidBack(frame) end
	if frame.SetBackdrop then
		frame:SetBackdrop({
			bgFile = DARK_BG,
			edgeFile = TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 14,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		frame:SetBackdropColor(0.08, 0.06, 0.04, 0.96)
		H.themed(frame, frame, 0.82, 0.64, 0.36, 0.95)
	end
end
H.styleCamelotWindow = styleCamelotWindow

local function setButtonText(btn, text)
	if not btn then return end
	if btn._label then
		btn._label:SetText(T(text))
	elseif btn.SetText then
		btn:SetText(T(text))
	end
end
H.setButtonText = setButtonText

local function makeCamelotButton(parent, width, height, text, onClick)
	if atlasExists("common-dropdown-c-button") then
		local b = CreateFrame("Button", nil, parent)
		b:SetSize(width, height)
		local bg = b:CreateTexture(nil, "BACKGROUND")
		bg:SetPoint("TOPLEFT", -6, 6)
		bg:SetPoint("BOTTOMRIGHT", 6, -6)
		setAtlas(bg, "common-dropdown-c-button", false)
		b._bg = bg

		local fs = makeText(b, 11, FONT, C_TITLE[1], C_TITLE[2], C_TITLE[3])
		fs:SetPoint("CENTER", 0, 0)
		fs:SetText(T(text))
		b._label = fs

		b:SetScript("OnEnter", function(self)
			if self.IsEnabled and not self:IsEnabled() then return end
			setAtlas(self._bg, "common-dropdown-c-button-hover-1", false)
			self._label:SetTextColor(1, 1, 1)
		end)
		b:SetScript("OnLeave", function(self)
			if self.IsEnabled and not self:IsEnabled() then return end
			setAtlas(self._bg, "common-dropdown-c-button", false)
			self._label:SetTextColor(C_TITLE[1], C_TITLE[2], C_TITLE[3])
		end)
		b:SetScript("OnMouseDown", function(self)
			if self.IsEnabled and not self:IsEnabled() then return end
			setAtlas(self._bg, "common-dropdown-c-button-pressed-1", false)
			self._label:SetPoint("CENTER", 1, -1)
		end)
		b:SetScript("OnMouseUp", function(self)
			self._label:SetPoint("CENTER", 0, 0)
			if self.IsEnabled and not self:IsEnabled() then return end
			setAtlas(self._bg, "common-dropdown-c-button", false)
		end)
		b:SetScript("OnClick", onClick)
		return b
	end

	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width, height)
	b:SetText(T(text))
	b:SetScript("OnClick", onClick)
	return b
end
H.makeCamelotButton = makeCamelotButton

local function makeCamelotCheck(parent, labelText, onClick)
	local hasQLCheck = atlasExists("questlog-icon-ticksquare") and atlasExists("questlog-icon-checkmark-yellow")
	local hasMin = (not hasQLCheck) and atlasExists("checkbox-minimal") and atlasExists("checkmark-minimal")
	local cb
	if hasQLCheck then
		cb = CreateFrame("CheckButton", nil, parent)
		cb:SetSize(18, 18)
		local box = cb:CreateTexture(nil, "BACKGROUND")
		box:SetAllPoints(cb)
		setAtlas(box, "questlog-icon-ticksquare", false)
		local chk = cb:CreateTexture(nil, "OVERLAY")
		chk:SetPoint("CENTER", 1, 1)
		chk:SetSize(16, 16)
		setAtlas(chk, "questlog-icon-checkmark-yellow", false)
		cb:SetCheckedTexture(chk)
		local hl = cb:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints(cb)
		setAtlas(hl, "questlog-icon-ticksquare", false)
		hl:SetBlendMode("ADD")
		hl:SetAlpha(0.38)
	elseif hasMin then
		cb = CreateFrame("CheckButton", nil, parent)
		cb:SetSize(18, 18)
		local box = cb:CreateTexture(nil, "BACKGROUND")
		box:SetAllPoints(cb)
		setAtlas(box, "checkbox-minimal", false)
		local chk = cb:CreateTexture(nil, "OVERLAY")
		chk:SetPoint("CENTER", 0, 0)
		chk:SetSize(15, 15)
		setAtlas(chk, "checkmark-minimal", false)
		cb:SetCheckedTexture(chk)
		local hl = cb:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints(cb)
		hl:SetTexture(QL_HL)
		hl:SetBlendMode("ADD")
		hl:SetVertexColor(1, 0.85, 0.45, 0.35)
	else
		cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
		cb:SetSize(20, 20)
	end
	local lbl = makeText(parent, 11, FONT, C_PARCH[1], C_PARCH[2], C_PARCH[3])
	lbl:SetPoint("LEFT", cb, "RIGHT", 6, 0)
	lbl:SetText(T(labelText))
	cb._label = lbl
	cb:SetScript("OnClick", onClick)
	return cb
end
H.makeCamelotCheck = makeCamelotCheck

local function makeQuestLogDivider(parent, yOff)
	local line = parent:CreateTexture(nil, "ARTWORK")
	line:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, yOff)
	line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, yOff)
	if atlasExists("QuestLog-frame-devider") and setAtlas(line, "QuestLog-frame-devider", false) then
		line:SetHeight(4)
		line:SetAlpha(0.92)
		H.themeArt(line, parent)
	else
		line:SetHeight(2)
		line:SetTexture(QL_HL)
		H.themed(line, parent, C_BRONZE2[1] * 1.4, C_BRONZE2[2] * 1.4, C_BRONZE2[3] * 1.4, 0.65)
	end
	return line
end
H.makeQuestLogDivider = makeQuestLogDivider

local function makeNativeTextTab(parent, text, fontSize, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(22)
	local glow = b:CreateTexture(nil, "BACKGROUND")
	glow:SetPoint("BOTTOMLEFT", -2, -2)
	glow:SetPoint("BOTTOMRIGHT", 2, -2)
	glow:SetHeight(14)
	if atlasExists("questlog-header-glow-yellow") and setAtlas(glow, "questlog-header-glow-yellow", false) then
		glow:SetBlendMode("ADD")
		glow:SetAlpha(0.75)
	else
		glow:SetHeight(4)
		glow:SetTexture(QL_HL)
		glow:SetBlendMode("ADD")
		glow:SetVertexColor(C_TITLE[1], C_TITLE[2], C_TITLE[3], 0.85)
	end
	glow:Hide()
	b._glow = glow

	local fs = makeText(b, fontSize or 11, FONT, C_MUTED[1], C_MUTED[2], C_MUTED[3])
	fs:SetPoint("CENTER", 0, 1)
	fs:SetText(T(text))
	b._label = fs

	b:SetScript("OnEnter", function(self)
		if not self._active then self._label:SetTextColor(1, 0.96, 0.84) end
	end)
	b:SetScript("OnLeave", function(self)
		if self._active then
			self._label:SetTextColor(self._activeR or C_TITLE[1], self._activeG or C_TITLE[2], self._activeB or C_TITLE[3])
		else
			self._label:SetTextColor(0.68, 0.62, 0.54)
		end
	end)
	b:SetScript("OnClick", onClick)
	return b
end
H.makeNativeTextTab = makeNativeTextTab

local function styleNativeTextTab(btn, active, rgb)
	if not btn then return end
	btn._active = active and true or false
	local c = rgb or C_TITLE
	btn._activeR, btn._activeG, btn._activeB = c[1], c[2], c[3]
	if btn._label then
		if active then
			btn._label:SetTextColor(c[1], c[2], c[3])
		else
			btn._label:SetTextColor(0.68, 0.62, 0.54)
		end
	end
	if btn._glow then btn._glow:SetShown(active) end
end
H.styleNativeTextTab = styleNativeTextTab

-- anyClient: also on Classic Era, which has the same bar without the Quest Log's art
local function attachNativeScrollBar(scroll, host, anyClient)
	local bar = nil
	if hasQuestLogArt() or anyClient then
		local ok, sb = pcall(CreateFrame, "EventFrame", nil, host, "MinimalScrollBar")
		if ok and sb and sb.RegisterCallback then
			bar = sb
			bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 4)
			bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, -4)
		end
	end

	local syncing = false
	local function syncScrollBar()
		local range = (scroll.GetVerticalScrollRange and num(scroll:GetVerticalScrollRange())) or 0
		local viewH = (scroll.GetHeight and num(scroll:GetHeight())) or 340
		if viewH > 600 or viewH < 40 then viewH = 340 end
		if not bar then return end
		if range <= 1 then
			bar:Hide()
			return
		end
		bar:Show()
		syncing = true
		local vis = math.max(0.08, math.min(1, viewH / (viewH + range)))
		local cur = (scroll.GetVerticalScroll and num(scroll:GetVerticalScroll())) or 0
		local pos = math.max(0, math.min(1, cur / range))
		if bar.SetVisibleExtentPercentage then bar:SetVisibleExtentPercentage(vis) end
		if bar.SetPanExtentPercentage then bar:SetPanExtentPercentage(math.max(0.05, vis * 0.25)) end
		if bar.SetScrollPercentage then bar:SetScrollPercentage(pos, true) end
		syncing = false
	end

	if bar and bar.RegisterCallback then
		bar:RegisterCallback("OnScroll", function(_, pos)
			if syncing then return end
			local range = (scroll.GetVerticalScrollRange and num(scroll:GetVerticalScrollRange())) or 0
			if scroll.SetVerticalScroll then
				scroll:SetVerticalScroll(math.max(0, math.min(range, (pos or 0) * range)))
			end
		end, bar)
	end

	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local range = (self.GetVerticalScrollRange and num(self:GetVerticalScrollRange())) or 0
		if range <= 0 then return end
		local cur = (self.GetVerticalScroll and num(self:GetVerticalScroll())) or 0
		local nextPos = math.max(0, math.min(range, cur - (delta or 0) * 44))
		if self.SetVerticalScroll then self:SetVerticalScroll(nextPos) end
		syncScrollBar()
	end)
	if scroll.HookScript then
		scroll:HookScript("OnVerticalScroll", syncScrollBar)
		scroll:HookScript("OnScrollRangeChanged", syncScrollBar)
		scroll:HookScript("OnSizeChanged", syncScrollBar)
	end
	return bar, syncScrollBar
end
H.attachNativeScrollBar = attachNativeScrollBar

H.RED_BUTTON = {
	close    = { "RedButton-Exit",     "RedButton-Exit-Pressed",     "Interface\\Buttons\\UI-Panel-MinimizeButton-Up", "Interface\\Buttons\\UI-Panel-MinimizeButton-Down" },
	condense = { "RedButton-Condense", "RedButton-Condense-Pressed", "Interface\\Buttons\\UI-Panel-CollapseButton-Up", "Interface\\Buttons\\UI-Panel-CollapseButton-Down" },
	expand   = { "RedButton-Expand",   "RedButton-Expand-Pressed",   "Interface\\Buttons\\UI-Panel-ExpandButton-Up",   "Interface\\Buttons\\UI-Panel-ExpandButton-Down" },
}

function H.makeRedButton(f, art, onClick)
	local b = CreateFrame("Button", nil, f)
	b:SetSize(22, 22)
	b:SetFrameLevel((f:GetFrameLevel() or 1) + 4)
	b._atlas = atlasExists(art[1]) and atlasExists(art[2])
	b._normal = b:CreateTexture(nil, "ARTWORK")
	b._normal:SetAllPoints(b)
	b:SetNormalTexture(b._normal)
	b._pushed = b:CreateTexture(nil, "ARTWORK")
	b._pushed:SetAllPoints(b)
	b:SetPushedTexture(b._pushed)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints(b)
	if not (b._atlas and atlasExists("RedButton-Highlight") and setAtlas(hl, "RedButton-Highlight", false)) then
		hl:SetTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight")
	end
	if hl.SetBlendMode then hl:SetBlendMode("ADD") end
	b:SetHighlightTexture(hl)
	b:SetScript("OnClick", onClick)
	H.paintRedButton(b, art)
	return b
end

function H.paintRedButton(b, art)
	if b._atlas then
		setAtlas(b._normal, art[1], false)
		setAtlas(b._pushed, art[2], false)
	else
		b._normal:SetTexture(art[3])
		b._pushed:SetTexture(art[4])
	end
end

function H.paintMiniButton(b, minimized)
	minimized = minimized == true
	H.paintRedButton(b, H.RED_BUTTON[minimized and "expand" or "condense"])
	b._minimized = minimized
end

-- The place of a window that stays on the screen: { point, relativePoint, x, y } in UIParent's units, whatever its size.
-- ns.EditMode keeps one for each Edit Mode layout; without it there is the plain setting alone.
function UI.placeScreenWindow(f, useSaved, point, x, y)
	local s = f:GetScale() or 1
	local key = f._pointKey
	local pt = useSaved and (ns.EditMode and ns.EditMode.savedPlace(key) or not ns.EditMode and ns.db and ns.db[key]) or nil
	f:ClearAllPoints()
	if pt and pt[1] then
		f:SetPoint(pt[1], UIParent, pt[2] or pt[1], (pt[3] or 0) / s, (pt[4] or 0) / s)
	else
		f:SetPoint(point, UIParent, point, x / s, y / s)
	end
	if f._onReposition then f._onReposition(f) end
end

-- Saves where a window is now and hangs it there by its top: its height changes, and it grows downwards
function UI.saveScreenPlace(f)
	local s = f:GetScale() or 1
	local l, r, t = f:GetLeft(), f:GetRight(), f:GetTop()
	if not (l and r and t and ns.db) then return end
	l, r, t = l * s, r * s, t * s
	local w, h = UIParent:GetSize()
	local mid = (l + r) / 2 - w / 2
	local point, x = "TOP", mid
	if l < w - r and l < math.abs(mid) then point, x = "TOPLEFT", l
	elseif w - r < math.abs(mid) then point, x = "TOPRIGHT", r - w end
	local place = { point, point, x, t - h }
	if ns.EditMode then ns.EditMode.savePlace(f._pointKey, place) else ns.db[f._pointKey] = place end
	UI.placeScreenWindow(f, true)
end

function H.placeScreenWindow(f, pointKey)
	f:ClearAllPoints()
	local pt = pointKey and ns.db and ns.db[pointKey]
	if not (pt and pt[1]) then return false end
	f:SetPoint(pt[1], UIParent, pt[2] or pt[1], pt[3] or 0, pt[4] or 0)
	return true
end

function H.makeScreenWindow(name, w, h, pointKey, minimal)
	local holder = CreateFrame("Frame", nil, UIParent) -- (hidden and shown by "when to show": EditMode.lua)
	holder:SetAllPoints(UIParent)
	holder:SetScript("OnHide", function() -- the menus opened from it are not its children
		H.closeDungeonPicker()
		if W.questCtxMenu and W.questCtxMenu:IsShown() then H.closeQuestContextMenu() end
		if ns.RunUI then ns.RunUI.closeRollMenu(); ns.RunUI.closeLootMenu() end
	end)
	local f = CreateFrame("Frame", name, holder, BD)
	f._holder, f._pointKey = holder, pointKey
	f._themeArea = "bars" -- pinned to the screen: PWui's "bars", for it and everything in it
	f:SetSize(w, h)
	f:SetFrameStrata("LOW")
	f:SetFrameLevel(100) -- over the small bars and buttons other addons keep on this layer (before the children: they follow)
	if f.SetToplevel then f:SetToplevel(true) end -- a click brings it in front of what still covers it
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	if f.SetDontSavePosition then f:SetDontSavePosition(true) end
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	if minimal then
		if f.SetBackdrop then
			f:SetBackdrop({
				bgFile = TIP_BG, edgeFile = TIP_BDR,
				tile = true, tileSize = 16, edgeSize = 10,
				insets = { left = 3, right = 3, top = 3, bottom = 3 },
			})
			f:SetBackdropColor(0.05, 0.05, 0.06, 0.92)
			H.themed(f, f, 0.46, 0.40, 0.30, 0.92)
		end
	else
		styleCamelotWindow(f)
		if f._borderFrame then f._borderFrame:SetFrameLevel((f:GetFrameLevel() or 1) + 3) end
	end
	local function drop(self)
		if not self._moving then return end
		self._moving = nil
		self:StopMovingOrSizing()
		UI.saveScreenPlace(self)
	end
	f:SetScript("OnDragStart", function(self)
		self:SetMovable(true) -- (LibEditMode leaves it off)
		self:StartMoving()
		self._moving = true
	end)
	f:SetScript("OnDragStop", drop)
	f:HookScript("OnHide", drop) -- (hidden in the middle of a drag: it would stay on the mouse)
	local icon = f:CreateTexture(nil, "ARTWORK")
	icon:SetSize(minimal and 16 or 18, minimal and 16 or 18)
	icon:SetPoint("TOPLEFT", f, "TOPLEFT", minimal and 8 or 10, minimal and -6 or -9)
	f._icon = icon
	return f
end

function H.makeNativeProgressBar(parent, h)
	local sb = CreateFrame("StatusBar", nil, parent)
	sb:SetHeight(h or 12)
	sb:SetMinMaxValues(0, 1)
	sb:SetValue(0)
	local hasArt = atlasExists("ui-castingbar-frame") and atlasExists("ui-castingbar-background")
		and atlasExists("ui-castingbar-filling-standard")
	sb._art = hasArt

	local bg = sb:CreateTexture(nil, "BACKGROUND", nil, 0)
	bg:SetPoint("TOPLEFT", sb, "TOPLEFT", -1, 1)
	bg:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", 1, -1)
	if hasArt then
		setAtlas(bg, "ui-castingbar-background", false)
		local border = sb:CreateTexture(nil, "OVERLAY", nil, 2)
		border:SetPoint("TOPLEFT", sb, "TOPLEFT", -2, 2)
		border:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", 2, -2)
		setAtlas(border, "ui-castingbar-frame", false)
		H.themeArt(border, sb)
	else
		bg:SetTexture(TIP_BG)
		bg:SetVertexColor(0.06, 0.05, 0.04, 0.92)
		local bdr = CreateFrame("Frame", nil, sb, BD)
		bdr:SetPoint("TOPLEFT", sb, "TOPLEFT", -2, 2)
		bdr:SetPoint("BOTTOMRIGHT", sb, "BOTTOMRIGHT", 2, -2)
		if bdr.SetBackdrop then
			bdr:SetBackdrop({ edgeFile = TIP_BDR, edgeSize = 8 })
			H.themed(bdr, sb, 0.65, 0.50, 0.28, 0.88)
		end
	end
	local fill = sb:CreateTexture(nil, "ARTWORK")
	sb:SetStatusBarTexture(fill)
	sb._fill = fill
	if hasArt then
		setAtlas(fill, "ui-castingbar-filling-standard", false)
	else
		fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
		fill:SetVertexColor(0.26, 0.78, 0.42, 0.95)
	end

	local txt = makeText(sb, 10, FONT, 1, 1, 1)
	txt:SetPoint("CENTER", sb, "CENTER", 0, 0)
	sb._text = txt
	return sb
end

function H.paintNativeProgressBar(sb, frac, doneAll, insideMode, labelText)
	if not sb then return end
	sb:SetValue(math.max(0, math.min(1, frac or 0)))
	if sb._art then
		if doneAll and atlasExists("ui-castingbar-filling-applyingcrafting") then
			setAtlas(sb._fill, "ui-castingbar-filling-applyingcrafting", false)
		else
			setAtlas(sb._fill, "ui-castingbar-filling-standard", false)
		end
	else
		if doneAll then
			sb._fill:SetVertexColor(0.28, 0.88, 0.42, 0.95)
		elseif insideMode then
			sb._fill:SetVertexColor(0.32, 0.78, 1.00, 0.95)
		else
			sb._fill:SetVertexColor(0.88, 0.72, 0.24, 0.95)
		end
	end
	if sb._text then sb._text:SetText(T(labelText or "")) end
end

-- ---------------------------------------------------------------------------------------------
-- Single Pooled Top-Level 3D Hover Portrait (zero per-row PlayerModel inside ScrollFrames!)

function H.modelHasFace(mdl)
	if not mdl.GetModelFileID then return true end
	local ok, id = pcall(mdl.GetModelFileID, mdl)
	return ok and type(id) == "number" and id > 0
end

function H.hideTipPortrait()
	local pf = W.tipPortrait
	if not pf then return end
	pf._gen = (pf._gen or 0) + 1
	pf._owner = nil
	pf._loaded = false
	pf:SetAlpha(0)
	pf:Hide()
end

function H.ensureTipPortrait()
	if W.tipPortrait then return W.tipPortrait end
	local pf = CreateFrame("Frame", "DungeonBookForeverTipPortrait", UIParent, BD)
	pf:SetSize(64, 64)
	pf:SetFrameStrata("TOOLTIP")
	pf:SetClampedToScreen(true)
	pf:EnableMouse(false)
	if pf.SetBackdrop then
		pf:SetBackdrop({
			bgFile = TIP_BG, edgeFile = TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		pf:SetBackdropColor(0.06, 0.05, 0.04, 0.96)
		H.themed(pf, pf, C_BRONZE2[1] * 1.6, C_BRONZE2[2] * 1.6, C_BRONZE2[3] * 1.6, 0.95)
	end
	local ok, mdl = pcall(CreateFrame, "PlayerModel", nil, pf)
	if ok and mdl then
		mdl:SetPoint("TOPLEFT", pf, "TOPLEFT", 4, -4)
		mdl:SetPoint("BOTTOMRIGHT", pf, "BOTTOMRIGHT", -4, 4)
		mdl:SetScript("OnModelLoaded", function(self)
			pcall(self.SetPortraitZoom, self, 1)
			if H.modelHasFace(self) and pf._owner and GameTooltip and GameTooltip:IsShown() then
				pf._loaded = true
				pf:SetAlpha(1)
				pf:Show()
			end
		end)
		pf._model = mdl
	end
	if GameTooltip and GameTooltip.HookScript and not W._tipPortraitHooked then
		W._tipPortraitHooked = true
		GameTooltip:HookScript("OnHide", H.hideTipPortrait)
	end
	pf:SetAlpha(0)
	pf:Hide()
	W.tipPortrait = pf
	return pf
end

function H.showTipPortrait(owner, npcId, side, gen, tries)
	if not npcId or type(npcId) ~= "number" or npcId <= 0 then
		H.hideTipPortrait()
		return
	end
	local pf = H.ensureTipPortrait()
	local mdl = pf._model
	if not mdl then return end
	if not gen then
		pf._gen = (pf._gen or 0) + 1
		gen, tries = pf._gen, 6
		pf._owner = owner
		pf._loaded = false
		pf._side = side or "RIGHT"
		pf:ClearAllPoints()
		if GameTooltip then
			local placeRight = (pf._side == "RIGHT")
			local tRight = num(GameTooltip.GetRight and GameTooltip:GetRight())
			local sW = num(UIParent and UIParent.GetWidth and UIParent:GetWidth())
			if placeRight and tRight and sW and (tRight + 68) > sW then placeRight = false end
			if placeRight then
				pf:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", 3, 0)
			else
				pf:SetPoint("TOPRIGHT", GameTooltip, "TOPLEFT", -3, 0)
			end
		end
	elseif gen ~= pf._gen or pf._owner ~= owner or not (GameTooltip and GameTooltip:IsShown()) then
		return
	end
	pf:Show()
	if pf._npcId ~= npcId or not H.modelHasFace(mdl) then
		pf._npcId = npcId
		pcall(mdl.ClearModel, mdl)
		pcall(mdl.SetCreature, mdl, npcId)
	end
	if H.modelHasFace(mdl) then
		pcall(mdl.SetPortraitZoom, mdl, 1)
		pf._loaded = true
		pf:SetAlpha(1)
	else
		pf._loaded = false
		pf:SetAlpha(0)
		if tries > 1 and C_Timer and C_Timer.After then
			C_Timer.After(0.4, function()
				H.showTipPortrait(owner, npcId, side, gen, tries - 1)
			end)
		else
			pf:Hide()
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Quest Formatting, Difficulty Colors, Tooltips & Right-Click Quest Action Menu

function H.getQuestGreenRange()
	if GetQuestGreenRange then
		local ok, gr = pcall(GetQuestGreenRange)
		if ok and not ns.isSecret(gr) and type(gr) == "number" and gr > 0 then return gr end
	end
	return Util.questGreenRange(Core.getPlayerLevel())
end

function H.getQuestDifficultyColor(questLvl)
	return Util.questDifficultyColor(questLvl, Core.getPlayerLevel(), H.getQuestGreenRange())
end

function H.isHiddenLow(q)
	return ns.db and ns.db.hideLowLevelQuests == true and q.status ~= "active"
		and Util.isLowLevelQuest(q.level, Core.getPlayerLevel(), H.getQuestGreenRange())
end

function H.giverName(loc)
	if not loc or not loc.giverName then return "" end
	local inside = loc.inside and L(" (zindanın içinde)", " (inside the dungeon)") or ""
	if loc.starterItem then
		local prefix = loc.giverKind == "ItemVendor" and L("Satıcı: ", "Vendor: ")
			or loc.giverKind == "ItemObject" and L("Nesne: ", "Object: ")
			or L("Düşüren: ", "Drop: ")
		return prefix .. loc.giverName .. inside
	end
	return loc.giverName .. inside
end

function H.formatRewardInline(q)
	if not q then return nil end
	local r = {}
	if q.xp and q.xp > 0 then r[#r + 1] = string.format("|cffb49cff%d XP|r", q.xp) end
	if q.money and q.money > 0 then
		local mStr = Core.formatMoney(q.money, true)
		if mStr then r[#r + 1] = mStr end
	end
	if q.repText and q.repText ~= "" then
		local shortRep = q.repText:match("^[^,/]+") or q.repText
		r[#r + 1] = "|cff7cb4ff" .. T(shortRep) .. "|r"
	end
	if #r == 0 then return nil end
	return table.concat(r, "  ")
end

-- Where a quest is picked up, as one line: who, and where. In the book also how far.
function H.placeText(loc, starterItem, withDistance)
	if not loc then return starterItem and (L("Eşyadan başlar: ", "From an item: ") .. starterItem) or nil end
	local who = loc.giverName or ""
	if loc.starterItem then
		local from = loc.giverKind == "ItemVendor" and L("Satıcı: ", "Vendor: ")
			or loc.giverKind == "ItemObject" and L("Nesne: ", "Object: ") or L("Düşüren: ", "Drop: ")
		who = loc.starterItem .. (who ~= "" and (" (" .. from .. who .. ")") or "")
	end
	local where
	if loc.inside then
		where = L("zindanın içinde", "inside the dungeon")
	else
		where = Core.getMapName(loc.mapID)
		if loc.nx and loc.ny then where = where .. " (" .. Util.formatCoords(loc.nx, loc.ny) .. ")" end
		if withDistance then
			local tier, yd = Core.estimateLocDistance(loc)
			if yd then
				where = where .. ", ~" .. (Util.formatDistance(yd, ns.isTr()) or "")
			elseif tier == 2 and Core.getContinentOf(loc.mapID) then
				where = where .. ", " .. L("başka kıta", "other continent")
			end
		end
	end
	return who ~= "" and (who .. ", " .. where) or where
end

function H.getListedGiver(q, dungeon)
	if q.giver == nil then
		local loc, item = Core.getQuestGiver(q.id, dungeon.mapID)
		q.giver, q.giverItem = loc or false, item
	end
	return q.giver or nil, q.giverItem
end

function H.getCurrentInstanceDungeon()
	local inst = Core.getCurrentInstanceInfo()
	if not inst then return nil end
	local list = Core.getDungeonBookList()
	local key = Core.getDungeonKeyForInstance and Core.getDungeonKeyForInstance(inst) or nil
	if key then
		for _, d in ipairs(list) do
			if d.key == key then return d end
		end
	end
	if inst.areaIds then
		for _, d in ipairs(list) do
			for _, aid in ipairs(inst.areaIds) do
				if d.areaIds and d.areaIds[aid] then return d end
			end
		end
	end
	if type(inst.name) == "string" and inst.name ~= "" then
		local iname = Core.normDungeonName(inst.name)
		for _, d in ipairs(list) do
			if d.key == iname then return d end
		end
	end
	return nil
end

function H.buildBaseQuestItem(q)
	local dr, dg, db = H.getQuestDifficultyColor(q.level)
	local lvlStr = (q.level and q.level > 0) and ("[" .. tostring(q.level) .. (q.elite and "+" or "") .. "] ") or ""
	local complete = (q.status == "active") and (q.complete or Core.isQuestComplete(q.id)) or false
	return {
		kind = "quest",
		quest = q,
		display = lvlStr .. T(q.name or ("Quest #" .. tostring(q.id))),
		diffR = dr, diffG = dg, diffB = db,
		complete = complete,
		right = "",
	}
end

-- One quest as the game's Quest Log shows it: its name, and under it only what to do next. The tooltip has the rest.
-- forQuest: this is a quest that comes before it. opts: showRewards, wide (the book), ownById (the quests of the list)
function H.buildDungeonQuestItem(q, dungeon, forQuest, stepNo, opts)
	opts = type(opts) == "table" and opts or {}
	local it = H.buildBaseQuestItem(q)
	local loc, starterItem = H.getListedGiver(q, dungeon)
	it.mapID = loc and loc.mapID or dungeon.mapID
	local lines, tags = {}, {}
	local function add(text)
		if text and text ~= "" then lines[#lines + 1] = "- " .. T(text) end
	end
	local function place(l, item) return H.placeText(l, item, opts.wide == true) end

	if q.keyTag == "key" then tags[#tags + 1] = L("(Anahtar)", "(Key)")
	elseif q.keyTag == "attune" then tags[#tags + 1] = L("(Giriş İzni)", "(Attunement)") end

	if q.status == "active" and it.complete then
		local to = q.finisher ~= nil and (q.finisher or nil) or Core.getQuestFinisher(q.id, dungeon.mapID)
		add(L("Teslime hazır", "Ready for turn-in") .. (to and (": " .. place(to)) or ""))
	elseif q.status == "active" then
		for _, o in ipairs(Core.getQuestObjectives(q.id) or {}) do
			if not o.done then add(o.text) end
		end
		if #lines == 0 then add(q.summary) end
	elseif q.status == "available" then
		add(place(loc, starterItem))
	elseif q.status == "locked" then
		if q.needLevel then tags[#tags + 1] = L("(Sv ", "(Lv ") .. q.needLevel .. ")"
		elseif q.needReputation then tags[#tags + 1] = L("(İtibar)", "(Reputation)") end
		local fs = not forQuest and q.steps and #q.steps > 0 and q.firstActionStep or nil
		if fs and fs.status ~= "active" and opts.ownById and opts.ownById[fs.id] then
			-- The chain starts with a quest of this list, which says where: here only the one right before this
			local prev = q.steps[#q.steps]
			local no = (prev.name == q.name and q.chainTotal)
				and string.format(" (%d/%d)", (q.chainDone or 0) + #q.steps, q.chainTotal) or ""
			lines[#lines + 1] = "- |cffffd100" .. T(L("Önce: ", "First: ")) .. "|r" .. T(prev.name .. no)
		elseif fs then
			-- Some chains have one name for every quest (Hidden Enemies): the step's number tells them apart
			local no = (fs.name == q.name and q.firstActionNo and q.chainTotal)
				and string.format(" (%d/%d)", q.firstActionNo, q.chainTotal) or ""
			local label = fs.status == "active" and L("Günlüğünde: ", "In your log: ")
				or fs.status == "available" and L("Buradan başla: ", "Start here: ") or L("Önce: ", "First: ")
			lines[#lines + 1] = "- |cffffd100" .. T(label) .. "|r" .. T((fs.name or ("#" .. tostring(fs.id))) .. no)
			if fs.status ~= "active" then add(place(H.getListedGiver(fs, dungeon))) end
		elseif not forQuest then
			add(place(loc, starterItem))
		end
	end
	if opts.showRewards and not forQuest then
		local rew = H.formatRewardInline(q)
		if rew then lines[#lines + 1] = "- " .. rew end
	end
	it.lines = #lines > 0 and table.concat(lines, "\n") or nil
	it.right = table.concat(tags, " ")

	if forQuest then
		it.indent = 20
		it.stepFor = forQuest.name
		it.stepNo = stepNo
		it.stepCount = #forQuest.steps
		it.stepForId = forQuest.id
		it.chainStep = opts.chainStep or stepNo
		it.chainTotal = opts.chainTotal or #forQuest.steps
		it.display = tostring(it.chainStep) .. ". " .. it.display
	end
	return it
end

-- How near a chain's first step is: { tier, 100-yard bucket }. In the log first, not open yet last.
function H.getChainStartRank(q, d)
	local fs = q.firstActionStep
	if fs and fs.status == "active" then return -1, 0 end
	if not fs or fs.status ~= "available" then return 9, 0 end
	local tier, yd = Core.estimateLocDistance(H.getListedGiver(fs, d))
	return tier, yd and math.floor(yd / 100) or 9999
end

-- Nearest chain first; one whose pre-quest is a dungeon quest of its own stays below that quest
function H.sortChainsByStart(list, d)
	if #list <= 1 then return list end
	local rank, byId = {}, {}
	for i, q in ipairs(list) do
		local tier, bucket = H.getChainStartRank(q, d)
		rank[q.id] = { key = q.keyTag ~= nil, tier = tier, bucket = bucket, pos = i }
		byId[q.id] = q
	end
	local sorted, out, placed = {}, {}, {}
	for i, q in ipairs(list) do sorted[i] = q end
	table.sort(sorted, function(a, b)
		local ra, rb = rank[a.id], rank[b.id]
		if ra.key ~= rb.key then return ra.key end
		if ra.tier ~= rb.tier then return ra.tier < rb.tier end
		if ra.bucket ~= rb.bucket then return ra.bucket < rb.bucket end
		return ra.pos < rb.pos
	end)
	local function place(q)
		if placed[q.id] then return end
		placed[q.id] = true
		for _, st in ipairs(q.steps or {}) do
			if byId[st.id] then place(byId[st.id]) end
		end
		out[#out + 1] = q
	end
	for _, q in ipairs(sorted) do place(q) end
	return out
end

function H.addDungeonQuestRows(rows, quests, d, opts)
	opts = type(opts) == "table" and opts or {}
	local collapsed = opts.collapsed or {}
	local insideMode = opts.insideMode == true
	local ownById = {}
	for _, q in ipairs(quests) do ownById[q.id] = q end
	local rowOpts = { showRewards = opts.showRewards == true, wide = opts.wide == true, ownById = ownById }

	-- A chain is one row. Its quests come out under it when the player opens it with the plus sign.
	local function appendQuest(q)
		local it = H.buildDungeonQuestItem(q, d, nil, nil, rowOpts)
		rows[#rows + 1] = it
		if q.status == "done" or not q.steps or #q.steps == 0 then return end
		it.foldCount = #q.steps
		it.foldOpen = S.dungeonChainOpen[q.id] == true
		if not it.foldOpen then return end
		for i, st in ipairs(q.steps) do
			rows[#rows + 1] = H.buildDungeonQuestItem(st, d, q, i, {
				chainStep = (q.chainDone or 0) + i, chainTotal = q.chainTotal, wide = rowOpts.wide,
			})
		end
	end

	local ready, active, availOut, availIn, locked = {}, {}, {}, {}, {}
	for _, q in ipairs(quests) do
		if q.status == "active" and q.complete then
			ready[#ready + 1] = q
		elseif q.status == "active" then
			active[#active + 1] = q
		elseif q.status == "available" then
			local gLoc = H.getListedGiver(q, d)
			if gLoc and gLoc.inside == true then availIn[#availIn + 1] = q else availOut[#availOut + 1] = q end
		else
			locked[#locked + 1] = q
		end
	end

	if insideMode and #active > 1 then
		table.sort(active, function(a, b)
			if (a.inDungeon == true) ~= (b.inDungeon == true) then return a.inDungeon == true end
			if a.level ~= b.level then return a.level < b.level end
			return a.name < b.name
		end)
	end
	local function sortAvail(list)
		if #list <= 1 then return end
		local distOf = {}
		for _, q in ipairs(list) do
			local tier, yd = Core.estimateLocDistance(q.giver or nil)
			distOf[q.id] = { tier = tier, yd = yd or 999999 }
		end
		table.sort(list, function(a, b)
			local da, db = distOf[a.id], distOf[b.id]
			if (a.keyTag ~= nil) ~= (b.keyTag ~= nil) then return a.keyTag ~= nil end
			if da.tier ~= db.tier then return da.tier < db.tier end
			local ba, bb = math.floor(da.yd / 100), math.floor(db.yd / 100)
			if ba ~= bb then return ba < bb end
			if a.level ~= b.level then return a.level < b.level end
			return a.id < b.id
		end)
	end
	sortAvail(availOut)
	sortAvail(availIn)
	locked = H.sortChainsByStart(locked, d)

	local function join(a, b)
		local out = {}
		for _, q in ipairs(a) do out[#out + 1] = q end
		for _, q in ipairs(b) do out[#out + 1] = q end
		return out
	end
	local groups = {
		{ key = "active", list = join(ready, active), title = L("Günlüğündeki Görevler", "In Your Quest Log") },
		{ key = "avail", list = insideMode and join(availIn, availOut) or join(availOut, availIn), title = L("Alınabilir Görevler", "Available Quests") },
		{ key = "locked", list = locked, title = L("Henüz Alınamayanlar", "Not Available Yet") },
		{ key = "done", list = opts.showDone and opts.doneQuests or {}, title = L("Tamamlananlar", "Completed") },
	}
	for _, g in ipairs(groups) do
		if #g.list > 0 then
			local isCol = collapsed[g.key] == true
			rows[#rows + 1] = {
				kind = "dungeonSection", sectionKey = g.key, collapsed = isCol, count = #g.list, right = "",
				display = T(g.title) .. (isCol and (" (" .. #g.list .. ")") or ""),
			}
			if not isCol then
				for _, q in ipairs(g.list) do appendQuest(q) end
			end
		end
	end
end

function H.placeGuideRowTip(row, tip)
	if not row or not tip or not tip.ClearAllPoints then return end
	local it = row._item
	local nameW = (row._name and row._name.GetStringWidth and num(row._name:GetStringWidth())) or 160
	local maxNameW = (row._name and row._name.GetWidth and num(row._name:GetWidth())) or nameW
	local nameEnd = ((it and it.indent) or 0) + 28 + math.min(nameW, maxNameW)
	local anchorX = nameEnd + 14
	local rLeft = row.GetLeft and num(row:GetLeft())
	local rW = (row.GetWidth and num(row:GetWidth())) or 440
	if rLeft and GetCursorPosition then
		local okC, cx = pcall(GetCursorPosition)
		local sc = (row.GetEffectiveScale and num(row:GetEffectiveScale())) or 1
		if okC and num(cx) and sc > 0 then
			local relX = (num(cx) / sc) - rLeft
			if relX > anchorX - 10 and relX <= rW + 8 then anchorX = relX + 16 end
		end
	end
	anchorX = math.max(96, math.min(rW + 10, anchorX))
	tip:ClearAllPoints()
	local tipW = num(tip.GetWidth and tip:GetWidth()) or 280
	local sW = num(UIParent and UIParent.GetWidth and UIParent:GetWidth())
	if rLeft and sW and (rLeft + anchorX + tipW) > (sW - 12) then
		tip:SetPoint("TOPRIGHT", row, "TOPLEFT", math.max(40, anchorX - 24), 4)
	else
		tip:SetPoint("TOPLEFT", row, "TOPLEFT", anchorX, 4)
	end
end

function H.placeTrackerTip(row)
	local f = W.dungeonTracker
	local cx, half = f and num(f:GetCenter()), num(UIParent:GetWidth())
	GameTooltip:ClearAllPoints()
	if cx and half and cx > half / 2 then
		GameTooltip:SetPoint("TOPRIGHT", row, "TOPLEFT", -18, 0)
	else
		GameTooltip:SetPoint("TOPLEFT", row, "TOPRIGHT", 22, 0)
	end
end

function H.showQuestTip(self, it)
	local q = it.quest
	local inLog = (q.status == "active") or Core.isQuestInLog(q.id)
	local navLoc = inLog and Core.resolveActiveQuestNavTarget(q.id, it.mapID) or nil
	local loc, starterItem = Core.getQuestGiver(q.id, it.mapID)
	local det = Core.getQuestDetails(q.id, it.mapID)
	GameTooltip:SetOwner(self, "ANCHOR_NONE")
	GameTooltip:ClearLines()

	local lastBlank = true
	local function add(text, r, g, b, wrap)
		GameTooltip:AddLine(text, r, g, b, wrap)
		lastBlank = false
	end
	local function gap()
		if not lastBlank then GameTooltip:AddLine(" "); lastBlank = true end
	end
	local GREEN = { 0.10, 1.00, 0.10 }
	local GREY  = { 0.50, 0.50, 0.50 }

	add(T(q.name), C_TITLE[1], C_TITLE[2], C_TITLE[3])
	if q.keyTag == "key" then
		add(T(L("Zindan Anahtarı Görevi", "Dungeon Key Quest")), 1.00, 0.84, 0.20)
	elseif q.keyTag == "attune" then
		add(T(L("Baskın Giriş (Attunement) Görevi", "Raid Attunement Quest")), 1.00, 0.68, 0.28)
	end
	if q.dungeon then
		local whereTag = q.inDungeon == true and L(" (Zindan İçi)", " (Inside Dungeon)")
			or (q.inDungeon == false and L(" (Dış Hazırlık)", " (Outdoor Prep)") or "")
		add(T(L("Zindan: ", "Dungeon: ") .. q.dungeon .. whereTag), 1, 1, 1)
	end
	if it.stepFor then
		local stepLbl = string.format(L("Ön görev %d/%d: ", "Pre-quest %d/%d for: "), it.stepNo, it.stepCount) .. it.stepFor
		if it.chainStep and it.chainTotal and it.chainTotal > 1 then
			stepLbl = stepLbl .. string.format(L(" (Zincir %d/%d)", " (Chain %d/%d)"), it.chainStep, it.chainTotal)
		end
		add(T(stepLbl), 1.0, 0.85, 0.40)
	elseif q.chainTotal and q.chainTotal > 1 then
		add(T(string.format(L("Zincir ilerlemesi: %d/%d adım tamamlandı", "Chain progress: %d/%d steps completed"), q.chainDone or 0, q.chainTotal)), 0.86, 0.82, 0.68)
	end
	if q.status == "done" then
		add(T(L("Tamamlandı", "Completed")), GREEN[1], GREEN[2], GREEN[3])
	elseif q.status == "locked" and not (q.steps and #q.steps == 0 and (q.needLevel or q.needReputation)) then
		add(T(L("Önce bir ön görev gerekiyor", "Requires a prerequisite quest")), 1.00, 0.13, 0.13)
	end
	if q.needLevel then add(T(string.format(L("%d. seviye gerekiyor", "Requires level %d"), q.needLevel)), 1.00, 0.13, 0.13) end
	if q.needReputation then add(T(L("Daha yüksek itibar gerekiyor", "Requires a higher reputation")), 1.00, 0.13, 0.13) end
	gap()

	if inLog and Core.isQuestComplete(q.id) then
		add(T(L("Teslim edilmeye hazır", "Ready for turn-in")), GREEN[1], GREEN[2], GREEN[3])
		gap()
	else
		local objText = Core.getQuestObjectivesText(q.id)
		if objText then
			for _, s in ipairs(objText) do add(T(s), 1, 1, 1, true) end
			gap()
		end
		local objs = inLog and Core.getQuestObjectives(q.id) or nil
		if objs and #objs > 0 then
			for _, o in ipairs(objs) do
				local line = "- " .. T(o.text)
				if not o.done and o.have and o.need and o.need > 1 and o.need > o.have then
					line = line .. "  |cffffd100" .. T(string.format(L("(%d kaldı)", "(%d left)"), o.need - o.have)) .. "|r"
				end
				add(line, o.done and GREY[1] or 1, o.done and GREY[2] or 1, o.done and GREY[3] or 1, true)
			end
			gap()
		end
	end

	if q.steps and #q.steps > 0 then
		if q.completedSteps and #q.completedSteps > 0 then
			add(T(string.format(L("Tamamlanan ön görevler (%d):", "Completed pre-quests (%d):"), #q.completedSteps)), 0.45, 0.90, 0.52)
			for ci = 1, math.min(#q.completedSteps, 4) do
				local cs = q.completedSteps[ci]
				local cl = (cs.level and cs.level > 0) and ("[" .. tostring(cs.level) .. "] ") or ""
				add("  |cff47e66b[OK]|r " .. T(cl .. cs.name), 0.72, 0.78, 0.72)
			end
		end
		add(T(string.format(L("Önce yapılacaklar (%d):", "To be done first (%d):"), #q.steps)), C_TITLE[1], C_TITLE[2], C_TITLE[3])
		for i = 1, math.min(#q.steps, 10) do
			local st = q.steps[i]
			local mark = st.status == "active" and ("|cff5cc8ff" .. T(L("[Aktif]", "[Active]")) .. "|r ")
				or st.status == "available" and "|cffffd140[!]|r " or ""
			local pl = (st.level and st.level > 0) and ("[" .. tostring(st.level) .. "] ") or ""
			local stLoc = st.giver or nil
			local stZone = stLoc and stLoc.mapID and (" |cff66c8ff(" .. T(Core.getMapName(stLoc.mapID)) .. ")|r") or ""
			add("  " .. i .. ". " .. mark .. T(pl .. st.name) .. stZone, 1, 1, 1)
		end
		if #q.steps > 10 then
			add(T(string.format(L("  ... +%d görev daha", "  ... +%d more quests"), #q.steps - 10)), GREY[1], GREY[2], GREY[3])
		end
		gap()
	end

	if det and ((det.xp and det.xp > 0) or (det.money and det.money > 0) or det.repText) then
		add(T(L("Ödüller:", "Rewards:")), C_TITLE[1], C_TITLE[2], C_TITLE[3])
		local rLine = {}
		if det.xp and det.xp > 0 then rLine[#rLine + 1] = string.format("|cffb49cff%d XP|r", det.xp) end
		if det.money and det.money > 0 then
			local mStr = Core.formatMoney(det.money, true)
			if mStr then rLine[#rLine + 1] = mStr end
		end
		if #rLine > 0 then add("  " .. table.concat(rLine, "   "), 1, 1, 1) end
		if det.repText and det.repText ~= "" then
			for _, rl in ipairs(H.packList(T(det.repText), 46)) do add("  " .. rl, 0.48, 0.72, 1.0) end
		end
		gap()
	end

	local showLoc = (inLog and navLoc) or loc
	local portraitNpcId
	if q.status == "locked" and det and det.chainRoot and det.chainRoot.loc then
		local rl = det.chainRoot.loc
		if rl.giverKind == "NPC" and type(rl.giverId) == "number" then portraitNpcId = rl.giverId end
		add(T(L("Zincir Başlangıcı: ", "Chain Starter: ") .. det.chainRoot.name), C_TITLE[1], C_TITLE[2], C_TITLE[3])
		if rl.starterItem then add(T(L("Başlangıç Eşyası: ", "Starter Item: ") .. rl.starterItem), 0.95, 0.84, 0.52) end
		if rl.giverName then add(T(L("Görev Veren: ", "Quest Giver: ") .. H.giverName(rl)), 1, 1, 1) end
		add(T(L("Konum: ", "Location: ") .. Core.getMapName(rl.mapID) .. " (" .. Util.formatCoords(rl.nx, rl.ny) .. ")"), 0.80, 0.80, 0.80)
	elseif showLoc then
		if not inLog and loc and loc.starterItem then add(T(L("Başlangıç Eşyası: ", "Starter Item: ") .. loc.starterItem), 0.95, 0.84, 0.52) end
		if not inLog and loc and loc.giverName then
			add(T(L("Görev Veren: ", "Quest Giver: ") .. H.giverName(loc)), 1, 1, 1)
		elseif inLog and loc and loc.giverName and (not navLoc or navLoc.mapID == loc.mapID) then
			add(T(L("Görev Veren: ", "Quest Giver: ") .. loc.giverName), 1, 1, 1)
		end
		local where = L("Konum: ", "Location: ") .. Core.getMapName(showLoc.mapID) .. " (" .. Util.formatCoords(showLoc.nx, showLoc.ny) .. ")"
		local px, py = Core.getPlayerPosOnMap(showLoc.mapID)
		if px and py then
			local ww, wh = Core.getMapWorldSize(showLoc.mapID)
			local yd = Util.estimateYards(px, py, showLoc.nx, showLoc.ny, ww, wh)
			if yd then where = where .. ", ~" .. (Util.formatDistance(yd, ns.isTr()) or (tostring(yd) .. " yd")) end
		end
		add(T(where), 0.80, 0.80, 0.80)
	elseif starterItem then
		add(T(L("Bir eşyadan başlıyor: ", "Starts from an item: ") .. starterItem), GREY[1], GREY[2], GREY[3], true)
	end

	if not portraitNpcId then
		if inLog and Core.isQuestComplete(q.id) and det and det.finishLoc and det.finishLoc.giverKind == "NPC" and type(det.finishLoc.giverId) == "number" then
			portraitNpcId = det.finishLoc.giverId
		elseif loc and loc.giverKind == "NPC" and type(loc.giverId) == "number" then
			portraitNpcId = loc.giverId
		elseif det and det.startLoc and det.startLoc.giverKind == "NPC" and type(det.startLoc.giverId) == "number" then
			portraitNpcId = det.startLoc.giverId
		elseif det and det.finishLoc and det.finishLoc.giverKind == "NPC" and type(det.finishLoc.giverId) == "number" then
			portraitNpcId = det.finishLoc.giverId
		end
	end

	gap()
	local navWord = Core.hasNavigator() and L("3D ok", "3D arrow") or L("Rota", "Waypoint")
	if it.fromGuide then
		add(T(L("<Sol tık: ", "<Left-click: ") .. navWord .. L(" sıradaki yere götürsün>", " to its next place>")), GREEN[1], GREEN[2], GREEN[3])
		add(T(L("<Sağ tık: Görev menüsü>", "<Right-click: Quest menu>")), GREEN[1], GREEN[2], GREEN[3])
	else
		add(T(L("<Sol tık: ", "<Left-click: ") .. navWord .. L(" sıradaki yere götürsün>", " to its next place>")), GREEN[1], GREEN[2], GREEN[3])
		add(T(inLog and ns.isClassicEra and L("<Sağ tık: Görev Günlüğünde aç>", "<Right-click: Open in Quest Log>")
			or L("<Sağ tık: Haritada aç>", "<Right-click: Open on the map>")), GREEN[1], GREEN[2], GREEN[3])
	end
	if Core.isChatInputOpen() then
		add(T(L("<Shift+Sol tık: Sohbete bağla>", "<Shift+Left-click: Link to chat>")), GREEN[1], GREEN[2], GREEN[3])
	end
	GameTooltip:Show()

	local portraitSide = "RIGHT"
	if it.fromGuide and W.dungeonGuide then
		H.placeGuideRowTip(self, GameTooltip)
	else
		H.placeTrackerTip(self)
		local f = W.dungeonTracker
		local cx, half = f and num(f:GetCenter()), num(UIParent:GetWidth())
		portraitSide = (cx and half and cx > half / 2) and "LEFT" or "RIGHT"
	end
	H.showTipPortrait(self, portraitNpcId, portraitSide)
end

-- Quest Right-Click Context Menu (clamped strictly inside the Dungeon Book beside the quest title)
function H.closeQuestContextMenu()
	local prevRow = W.questCtxMenu and W.questCtxMenu._anchorRow or nil
	if W.questCtxMenu then
		W.questCtxMenu._anchorRow = nil
		W.questCtxMenu._fromGuide = nil
		if W.questCtxMenu:IsShown() then W.questCtxMenu:Hide() end
	end
	if W.questCtxCatcher and W.questCtxCatcher:IsShown() then W.questCtxCatcher:Hide() end
	if prevRow and prevRow._item then H.lightTrackerRow(prevRow) end
end

function H.placeGuideMenu(anchorRow, menu)
	if not anchorRow or not menu then return end
	local g = W.dungeonGuide
	local edgeX, edgeY, pad = 7, 10, 12
	local rW = num(anchorRow.GetWidth and anchorRow:GetWidth()) or 440
	local mW = num(menu.GetWidth and menu:GetWidth()) or 220
	local mH = num(menu.GetHeight and menu:GetHeight()) or 140
	local it = anchorRow._item
	local nameW = (anchorRow._name and anchorRow._name.GetStringWidth and num(anchorRow._name:GetStringWidth())) or 150
	local maxNameW = (anchorRow._name and anchorRow._name.GetWidth and num(anchorRow._name:GetWidth())) or nameW
	local wantX = ((it and it.indent) or 0) + 24 + math.min(nameW, maxNameW) + 10

	local rScale = num(anchorRow.GetEffectiveScale and anchorRow:GetEffectiveScale()) or 1
	local mScale = num(menu.GetEffectiveScale and menu:GetEffectiveScale()) or 1
	local rLeft = num(anchorRow.GetLeft and anchorRow:GetLeft())
	if rLeft and GetCursorPosition and rScale > 0 then
		local okC, cx = pcall(GetCursorPosition)
		if okC and num(cx) then
			local relX = (num(cx) / rScale) - rLeft
			if relX >= 0 and relX <= rW and (relX + 12) > wantX then wantX = relX + 12 end
		end
	end

	local maxX = rW - mW - edgeX - 4
	if g and g.IsShown and g:IsShown() and rLeft and rScale > 0 and mScale > 0 then
		local gRight = num(g.GetRight and g:GetRight())
		local gScale = num(g.GetEffectiveScale and g:GetEffectiveScale()) or 1
		if gRight and gScale > 0 then
			local roomPx = (gRight * gScale - rLeft * rScale) - (mW + edgeX + pad) * mScale
			maxX = roomPx / rScale
		end
	end
	local anchorX = math.max(12, math.min(math.max(12, maxX), wantX))

	local anchorY = -edgeY
	if g and g.IsShown and g:IsShown() and rScale > 0 and mScale > 0 then
		local rTop = num(anchorRow.GetTop and anchorRow:GetTop())
		local gBottom = num(g.GetBottom and g:GetBottom())
		local gTop = num(g.GetTop and g:GetTop())
		local gScale = num(g.GetEffectiveScale and g:GetEffectiveScale()) or 1
		if rTop and gBottom and gTop and gScale > 0 then
			local top = rTop * rScale
			local bottom = top - (mH + 2 * edgeY) * mScale
			local minBottom = gBottom * gScale + pad * mScale
			local maxTop = gTop * gScale - pad * mScale
			if bottom < minBottom then
				local lift = math.min(minBottom - bottom, math.max(0, maxTop - top))
				if lift > 0 then anchorY = (lift / rScale) - edgeY end
			end
		end
	end

	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", anchorRow, "TOPLEFT", anchorX, anchorY)
end

function H.buildQuestContextMenu()
	if W.questCtxMenu then return W.questCtxMenu end
	local catcher = CreateFrame("Button", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN_DIALOG")
	catcher:SetFrameLevel(10)
	catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	catcher:SetScript("OnClick", H.closeQuestContextMenu)
	catcher:Hide()
	W.questCtxCatcher = catcher

	local menu = CreateFrame("Frame", "DungeonBookForeverQuestMenu", UIParent, BD)
	menu:SetSize(228, 120)
	menu:SetFrameStrata("FULLSCREEN_DIALOG")
	menu:SetFrameLevel(20)
	menu:SetClampedToScreen(true)
	menu:EnableMouse(true)
	styleCamelotWindow(menu)
	local bg = menu:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("TOPLEFT", 4, -4)
	bg:SetPoint("BOTTOMRIGHT", -4, 4)
	bg:SetTexture(DARK_BG)
	bg:SetVertexColor(0.08, 0.06, 0.05, 0.96)
	menu._rows = {}
	menu:SetScript("OnHide", H.closeQuestContextMenu)
	menu:Hide()
	if UISpecialFrames and tinsert then tinsert(UISpecialFrames, "DungeonBookForeverQuestMenu") end
	W.questCtxMenu = menu
	return menu
end

function H.openQuestContextMenu(anchorRow, item)
	if not item or not item.quest or not item.quest.id then return end
	local q = item.quest
	local qid = q.id
	if W.questCtxMenu and W.questCtxMenu:IsShown() and W.questCtxMenu._anchorRow == anchorRow then
		H.closeQuestContextMenu()
		return
	end
	H.closeQuestContextMenu()

	local menu = H.buildQuestContextMenu()
	local inLog = (q.status == "active") or Core.isQuestInLog(qid)
	local isFocused = inLog and (Core.getFocusedQuestID() == qid) or false
	local hasNav = Core.hasNavigator()
	local entries = {}

	local titlePrefix = (q.level and q.level > 0) and ("[" .. tostring(q.level) .. "] ") or ""
	entries[#entries + 1] = {
		kind = "title",
		text = titlePrefix .. (q.name or Core.getQuestTitle(qid) or ("Quest #" .. tostring(qid))),
		r = C_TITLE[1], g = C_TITLE[2], b = C_TITLE[3],
	}

	if inLog then
		entries[#entries + 1] = {
			key = "nav",
			text = hasNav and L("3D Ok Koy", "Point 3D Arrow") or L("Rota İşaretle", "Set Waypoint"),
			r = 0.35, g = 0.85, b = 1.0,
			func = function()
				H.followQuest(item)
				UI.updateDungeonTracker()
			end,
		}
		local objs = Core.getNavigableQuestObjectives(qid, item.mapID)
		if #objs > 1 then
			for oi = 1, #objs do
				local o = objs[oi]
				entries[#entries + 1] = {
					key = "obj_" .. tostring(oi),
					text = "   - " .. o.text,
					r = 0.82, g = 0.92, b = 0.98,
					func = function() Core.navigateToQuestObjective(qid, o.objective, item.mapID) end,
				}
			end
		end
		entries[#entries + 1] = { kind = "sep" }
		entries[#entries + 1] = {
			key = "focus",
			text = isFocused and L("Odaktan Çık", "Unfocus Quest") or L("Göreve Odaklan", "Focus Quest"),
			r = 1.0, g = 0.86, b = 0.28,
			func = function() Core.toggleQuestFocus(qid) end,
		}
		if item.mapID then
			entries[#entries + 1] = {
				key = "showMap",
				text = L("Bölgeye Git: ", "Show on Map: ") .. Core.getMapName(item.mapID),
				r = C_PARCH[1], g = C_PARCH[2], b = C_PARCH[3],
				func = function()
					if W.dungeonGuide and W.dungeonGuide:IsShown() then W.dungeonGuide:Hide() end
					Core.showMapAtQuest(item.mapID, qid)
				end,
			}
		end
		-- Classic Era: the game's Quest Log. WoW Forever: Navigator Forever's page; without it the entry above does the same
		if ns.isClassicEra or hasNav or not item.mapID then
			entries[#entries + 1] = {
				key = "openLog",
				text = ns.isClassicEra and L("Görev Günlüğünde Aç", "Open in Quest Log")
					or hasNav and L("Haritada ve Detayda Aç", "Show on Map & Details") or L("Haritada Göster", "Show on Map"),
				r = C_PARCH[1], g = C_PARCH[2], b = C_PARCH[3],
				func = function() H.openTrackedQuest(item, true) end,
			}
		end
		if Core.canShareQuest(qid) then
			entries[#entries + 1] = {
				key = "share",
				text = L("Görevi Paylaş", "Share Quest"),
				r = 0.55, g = 0.94, b = 0.58,
				func = function() Core.shareQuest(qid) end,
			}
		end
		entries[#entries + 1] = { kind = "sep" }
		entries[#entries + 1] = {
			key = "abandon",
			text = L("Görevi Bırak", "Abandon Quest"),
			r = 1.0, g = 0.44, b = 0.40,
			func = function() Core.abandonQuest(qid) end,
		}
	else
		if q.status ~= "done" then
			entries[#entries + 1] = {
				key = "nav",
				text = (q.status == "locked")
					and (hasNav and L("3D Ok: Zincir Başı", "3D Arrow: Chain Starter") or L("Rota: Zincir Başı", "Waypoint: Chain Starter"))
					or (hasNav and L("3D Ok: Görev Veren", "3D Arrow: Quest Giver") or L("Rota: Görev Veren", "Waypoint: Quest Giver")),
				r = 0.35, g = 0.85, b = 1.0,
				func = function()
					H.followQuest(item)
					UI.updateDungeonTracker()
				end,
			}
		end
		entries[#entries + 1] = {
			key = "details",
			text = hasNav and L("Haritada ve Detayda Aç", "Show on Map & Details") or L("Haritada Göster", "Show on Map"),
			r = C_PARCH[1], g = C_PARCH[2], b = C_PARCH[3],
			func = function() H.openTrackedQuest(item, true) end,
		}
	end

	for i = 1, #menu._rows do menu._rows[i]:Hide() end

	local y = -8
	local maxW = 196
	for i = 1, #entries do
		local e = entries[i]
		local b = menu._rows[i]
		if not b then
			b = CreateFrame("Button", nil, menu)
			b:RegisterForClicks("LeftButtonUp")
			local hl = b:CreateTexture(nil, "BACKGROUND")
			hl:SetAllPoints(b)
			hl:SetTexture(QL_HL)
			hl:SetBlendMode("ADD")
			hl:SetVertexColor(1.0, 0.84, 0.32, 0.40)
			hl:Hide()
			b._hl = hl
			local sep = b:CreateTexture(nil, "ARTWORK")
			sep:SetPoint("LEFT", 6, 0)
			sep:SetPoint("RIGHT", -6, 0)
			sep:SetHeight(2)
			sep:SetTexture(QL_HL)
			H.themed(sep, menu, 0.55, 0.44, 0.26, 0.55)
			sep:Hide()
			b._sep = sep
			local fs = makeText(b, 11, FONT, C_PARCH[1], C_PARCH[2], C_PARCH[3])
			fs:SetPoint("LEFT", 10, 0)
			fs:SetPoint("RIGHT", -10, 0)
			fs:SetJustifyH("LEFT")
			if fs.SetWordWrap then fs:SetWordWrap(false) end
			b._label = fs
			b:SetScript("OnEnter", function(self) if self._clickable and self._hl then self._hl:Show() end end)
			b:SetScript("OnLeave", function(self) if self._hl then self._hl:Hide() end end)
			b:SetScript("OnClick", function(self)
				if not self._clickable then return end
				local fn = self._fn
				H.closeQuestContextMenu()
				if fn then fn() end
			end)
			menu._rows[i] = b
		end
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", menu, "TOPLEFT", 6, y)
		b:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -6, y)
		b._hl:Hide()
		b._key = e.key
		if e.kind == "sep" then
			b:SetHeight(7)
			b._clickable, b._fn = false, nil
			b._sep:Show()
			b._label:Hide()
			y = y - 7
		elseif e.kind == "title" then
			b:SetHeight(20)
			b._clickable, b._fn = false, nil
			b._sep:Hide()
			b._label:SetText(T(e.text))
			b._label:SetTextColor(e.r, e.g, e.b)
			b._label:Show()
			local w = H.textWidth(b._label) + 32
			if w > maxW then maxW = w end
			y = y - 22
		else
			b:SetHeight(20)
			b._clickable, b._fn = true, e.func
			b._sep:Hide()
			b._label:SetText(T(e.text))
			b._label:SetTextColor(e.r, e.g, e.b)
			b._label:Show()
			local w = H.textWidth(b._label) + 32
			if w > maxW then maxW = w end
			y = y - 20
		end
		b:Show()
	end

	menu:SetSize(math.min(310, math.ceil(maxW)), math.abs(y) + 8)
	menu._anchorRow = anchorRow
	menu._fromGuide = true
	menu._entries = entries
	if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
	H.hideTipPortrait()
	if anchorRow._hl then anchorRow._hl:Show() end
	if W.questCtxCatcher then W.questCtxCatcher:Show() end
	H.placeGuideMenu(anchorRow, menu)
	menu:Show()
	if menu.Raise then menu:Raise() end
end

-- ---------------------------------------------------------------------------------------------
-- Waypoint Following & Compact On-Screen Dungeon Tracker

H.TRACKER = { w = 324, head = 32, ctrl = 64, foot = 20, pad = 12, gutter = 12, list = 370, empty = 34 }

function H.getTrackedKey()
	return ns.charDb and ns.charDb.trackedDungeon or nil
end

function H.closeDungeonPicker()
	if W.dungeonPicker then W.dungeonPicker:Hide() end
end

function H.trackDungeon(key)
	if not ns.charDb then return end
	H.closeDungeonPicker()
	local before = H.getTrackedKey()
	ns.charDb.trackedDungeon = key
	if key and ns.db then ns.db.dungeonTrackerMinimized = false end
	if not (S.follow and S.follow.key and S.follow.key ~= before) then S.follow = nil end
	S.dungeonTour = false
	if W.dungeonTracker then W.dungeonTracker._scroll:SetVerticalScroll(0) end
	UI.updateDungeonTracker()
end
UI.trackDungeon = H.trackDungeon

function UI.toggleTracker()
	local cur = H.getTrackedKey()
	if cur and W.dungeonTracker and W.dungeonTracker:IsShown() then
		H.trackDungeon(nil)
		return
	end
	local pick = cur
	if not pick then
		local instD = H.getCurrentInstanceDungeon()
		pick = instD and instD.key or nil
	end
	if not pick then
		local g = W.dungeonGuide
		if g and g._selectedKey and g._sum then pick = g._selectedKey end
	end
	if pick then
		H.trackDungeon(pick)
	else
		UI.openDungeonGuide()
	end
end

function H.goToQuest(it)
	local inLog = (it.quest.status == "active") or Core.isQuestInLog(it.quest.id)
	local loc, label, pinMeta = nil, it.quest.name, nil
	if inLog then
		local isDone = Core.isQuestComplete(it.quest.id)
		local nav = Core.resolveActiveQuestNavTarget(it.quest.id, it.mapID)
		if nav then
			loc, label = nav, nav.label or it.quest.name
			pinMeta = {
				title = it.quest.name,
				sub = isDone and L("Teslime Hazır", "Ready to Turn In") or L("Aktif Görev Hedefi", "Active Quest Target"),
				kind = isDone and "questTurnIn" or "questActive",
			}
		end
	end
	if not loc and it.quest.status == "locked" then
		local det = Core.getQuestDetails(it.quest.id, it.mapID)
		if det and det.chainRoot and det.chainRoot.loc then
			loc = det.chainRoot.loc
			label = Util.withGiver(det.chainRoot.name, loc.giverName)
			pinMeta = {
				title = it.quest.name,
				sub = L("Zincir Başı: ", "Chain Starter: ") .. label,
				kind = "questChain",
			}
		end
	end
	if not loc then
		loc = Core.getQuestGiver(it.quest.id, it.mapID)
		if loc then
			local gName = loc.giverName and H.giverName(loc) or nil
			if gName then label = Util.withGiver(it.quest.name, gName) end
			pinMeta = {
				title = it.quest.name,
				sub = gName and (L("Görev Veren: ", "Quest Giver: ") .. gName) or L("Görev Konumu", "Quest Location"),
				kind = "questAvail",
			}
		end
	end
	if loc then
		return Core.setWaypoint(loc.mapID, loc.nx, loc.ny, label, pinMeta)
	end
	Core.print(L("Bu görevin haritada sabit başlangıç noktası yok (eşya/drop görevi olabilir).", "This quest has no static map start location (may start from an item/drop)."))
	return false
end

function H.getFollowDungeon()
	local key = S.follow and S.follow.key
	if not key then return nil end
	local f = W.dungeonTracker
	if f and f._dungeon and f._dungeon.key == key then return f._dungeon, f._sum end
	for _, d in ipairs(Core.getDungeonList()) do
		if d.key == key then return d, Core.getDungeonQuests(d) end
	end
	return nil
end

function H.getTrackedItem(id, fromGuide)
	for _, it in ipairs(W.dungeonTracker and W.dungeonTracker._items or {}) do
		if it.kind == "quest" and it.quest and it.quest.id == id then return it end
	end
	if fromGuide and W.dungeonGuide and W.dungeonGuide:IsShown() then
		for _, it in ipairs(W.dungeonGuide._items or {}) do
			if it.kind == "quest" and it.quest and it.quest.id == id then return it end
		end
	end
	local f = W.dungeonTracker
	local d1, s1 = f and f._dungeon, f and f._sum
	local d2, s2 = H.getFollowDungeon()
	for _, pair in ipairs({ { d1, s1 }, { d2, s2 } }) do
		local d, sum = pair[1], pair[2]
		for _, q in ipairs(d and sum and sum.quests or {}) do
			if q.id == id then
				return { kind = "quest", quest = q, mapID = d.mapID, tracked = true, dungeonKey = d.key,
					complete = q.status == "active" and Core.isQuestComplete(q.id) }
			end
			for _, st in ipairs(q.steps or {}) do
				if st.id == id then
					return { kind = "quest", quest = st, mapID = d.mapID, tracked = true, stepForId = q.id, dungeonKey = d.key,
						complete = st.status == "active" and Core.isQuestComplete(st.id) }
				end
			end
		end
	end
	return nil
end

function H.getQuestStage(it)
	local st = it.quest.status
	if st ~= "active" then return st == "available" and 1 or 0 end
	if it.complete then return 3 end
	local objectives, done = Core.getQuestObjectives(it.quest.id) or {}, 0
	for _, o in ipairs(objectives) do if o.done then done = done + 1 end end
	return (#objectives > 0 and 2 or 1.9) + done / 100
end

function H.followQuest(it, keepTour)
	if not keepTour then S.dungeonTour = false end
	local key = it.dungeonKey or (S.follow and S.follow.key) or H.getTrackedKey()
	local rootId = it.stepForId or it.quest.id
	if it.quest.status == "locked" then
		local root = H.getTrackedItem(rootId, true)
		for _, st in ipairs(root and root.quest.steps or {}) do
			local step = st.status ~= "locked" and (H.getTrackedItem(st.id, true) or {
				kind = "quest", quest = st, mapID = it.mapID, tracked = true, stepForId = rootId,
				complete = st.complete, dungeonKey = key,
			})
			if step then it = step; break end
		end
	end
	S.follow = nil
	if H.goToQuest(it) then
		S.follow = { id = it.quest.id, root = rootId, stage = H.getQuestStage(it), target = Core.getActiveTarget(), key = key }
		return true
	end
	return false
end

function H.runNextDungeonStep(dungeon, sum)
	local step = Core.getDungeonNextStep(dungeon, sum, H.isHiddenLow)
	if not step or step.action == "done" then
		S.dungeonTour = false
		return false
	end
	if step.action == "wait" then
		S.dungeonTour = false
		Core.print(step.headline .. ((step.reason and step.reason ~= "") and (": " .. step.reason) or ""))
		UI.updateDungeonTracker()
		return false
	end
	S.dungeonTour = true
	if step.action == "enter" and step.loc then
		S.follow = nil
		Core.setWaypoint(step.loc.mapID, step.loc.nx, step.loc.ny, dungeon.name)
		UI.updateDungeonTracker()
		return true
	end
	if step.quest then
		local it = H.getTrackedItem(step.quest.id)
		if not it then
			it = H.buildDungeonQuestItem(step.quest, dungeon, step.rootQuest, step.stepNo)
			it.tracked = true
			if step.rootQuest then it.stepForId = step.rootQuest.id end
		end
		local ok = H.followQuest(it, true)
		UI.updateDungeonTracker()
		return ok
	end
	return false
end

function H.followOn(dungeon, sum)
	local fo = S.follow
	if not fo then return end
	local at = Core.getActiveTarget()
	if at and at.isCorpse then return end
	if at and fo.target and at.mapID == fo.target.mapID and at.nx == fo.target.nx and at.ny == fo.target.ny then fo.target = at end
	if at ~= fo.target and not (at == nil and Core.getArrivedAt() == fo.target) then
		S.follow = nil
		S.dungeonTour = false
		return
	end
	local it = H.getTrackedItem(fo.id)
	if it then
		if it.quest.status == "locked" then
			local root = H.getTrackedItem(fo.root)
			for _, st in ipairs(root and root.quest.steps or {}) do
				if st.status ~= "locked" and H.getTrackedItem(st.id) then
					H.followQuest(root, S.dungeonTour)
					return
				end
			end
		end
		local stage = H.getQuestStage(it)
		if stage <= fo.stage then return end
		if S.dungeonTour and fo.stage == 1 and stage >= 1.9 and stage < 3 and fo.root == fo.id and it.quest.inDungeon and dungeon and sum then
			local nextStep = Core.getDungeonNextStep(dungeon, sum, H.isHiddenLow)
			if nextStep and nextStep.action ~= "done" and (not nextStep.quest or nextStep.quest.id ~= fo.id) then
				if nextStep.action == "enter" and nextStep.loc then
					S.follow = nil
					Core.setWaypoint(nextStep.loc.mapID, nextStep.loc.nx, nextStep.loc.ny, dungeon.name)
					return
				elseif nextStep.quest then
					local nextIt = H.getTrackedItem(nextStep.quest.id)
					if nextIt then H.followQuest(nextIt, true); return end
				end
			end
		end
		if stage < 3 and fo.stage > 1 then
			if Core.getCurrentInstanceInfo() then return end
			local nav = Core.resolveActiveQuestNavTarget(fo.id, it.mapID)
			local t = fo.target
			if not nav or (t and nav.mapID == t.mapID and math.abs(nav.nx - t.nx) < 0.01 and math.abs(nav.ny - t.ny) < 0.01) then
				fo.stage = stage
				return
			end
		end
		it.stepForId = fo.root
		H.followQuest(it, S.dungeonTour)
		return
	end
	local root = fo.root ~= fo.id and H.getTrackedItem(fo.root)
	if root then
		H.followQuest(root, S.dungeonTour)
	elseif S.dungeonTour and dungeon and sum then
		local nextStep = Core.getDungeonNextStep(dungeon, sum, H.isHiddenLow)
		if nextStep and nextStep.action == "enter" and nextStep.loc then
			S.follow = nil
			Core.setWaypoint(nextStep.loc.mapID, nextStep.loc.nx, nextStep.loc.ny, dungeon.name)
		elseif nextStep and nextStep.quest then
			local nextIt = H.getTrackedItem(nextStep.quest.id)
			if nextIt then H.followQuest(nextIt, true) else S.follow = nil end
		else
			S.follow = nil
			S.dungeonTour = false
		end
	else
		S.follow = nil
	end
end

function H.openTrackedQuest(it, fromGuide)
	local q = it.quest
	if Core.mapLocked(true) then return end
	if fromGuide and W.dungeonGuide and W.dungeonGuide:IsShown() then
		W.dungeonGuide:Hide()
	end
	Core.openQuestOnMap(q.id, it.mapID, q.status)
end

function H.lightTrackerRow(r)
	local it = r._item
	local on = (S.follow ~= nil and it ~= nil and it.kind == "quest" and it.quest ~= nil and S.follow.id == it.quest.id)
		or (it ~= nil and it.focused == true)
	r._hl:SetAlpha(0.40)
	r._hl:SetShown(on)
	if r._followEdge then r._followEdge:SetShown(on) end
	if r._markBase and r._markBase:IsShown() then
		setAtlas(r._markBase, on and "UI-QuestPoi-QuestNumber-SuperTracked" or "UI-QuestPoi-QuestNumber", false)
		setAtlas(r._markSign, it.complete and "UI-QuestIcon-TurnIn-Normal"
			or on and "Quest-In-Progress-Icon-Brown" or "Quest-In-Progress-Icon-yellow", false)
	end
end

-- The look of the game's Quest Log on a list row: the bar of a header, the round mark of a quest in the log, the plus sign
-- of a chain. The loot rows of the book use the same buttons: H.hideLogArt puts all of it away.
function H.attachLogArt(r)
	local bar = {}
	if atlasExists("common-button-list-collapseExpand") then
		local b = r:CreateTexture(nil, "BACKGROUND", nil, -1)
		b:SetAllPoints(r)
		setAtlas(b, "common-button-list-collapseExpand", false)
		H.themed(b, r, 1, 1, 1, 1, true)
		local lit = r:CreateTexture(nil, "HIGHLIGHT")
		lit:SetAllPoints(r)
		setAtlas(lit, "common-button-list-collapseExpand", false)
		lit:SetBlendMode("ADD")
		lit:SetAlpha(0.4)
		bar[1], bar[2] = b, lit
	elseif atlasExists("Options_ListExpand_Left") then
		-- Classic Era: the bars of its Settings window, the plus and minus are part of the right end
		local left = r:CreateTexture(nil, "BACKGROUND", nil, -1)
		left:SetPoint("TOPLEFT", 0, 0)
		left:SetPoint("BOTTOMLEFT", 0, 0)
		left:SetWidth(12)
		setAtlas(left, "Options_ListExpand_Left", false)
		local right = r:CreateTexture(nil, "BACKGROUND", nil, -1)
		right:SetPoint("TOPRIGHT", 0, 0)
		right:SetPoint("BOTTOMRIGHT", 0, 0)
		right:SetWidth(28)
		r._barEnd = right
		local mid = r:CreateTexture(nil, "BACKGROUND", nil, -1)
		mid:SetPoint("TOPLEFT", left, "TOPRIGHT", 0, 0)
		mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", 0, 0)
		setAtlas(mid, "_Options_ListExpand_Middle", false)
		bar[1], bar[2], bar[3] = left, mid, right
	end
	r._bar = bar
	local sign = r:CreateTexture(nil, "ARTWORK")
	sign:SetPoint("CENTER", r, "RIGHT", -16, 0)
	r._barSign = sign
	local title = makeText(r, 14, FONT, C_PARCH[1], C_PARCH[2], C_PARCH[3])
	title:SetPoint("LEFT", r, "LEFT", 8, 0)
	title:SetJustifyH("LEFT")
	r._barTitle = title

	if atlasExists("UI-QuestPoi-QuestNumber") and atlasExists("Quest-In-Progress-Icon-yellow") then
		local base = r:CreateTexture(nil, "ARTWORK", nil, 1)
		base:SetSize(32, 32)
		r._markBase = base
		local mark = r:CreateTexture(nil, "ARTWORK", nil, 2)
		mark:SetSize(32, 32)
		mark:SetPoint("CENTER", base, "CENTER", 0, 0)
		r._markSign = mark
	end

	local fold = CreateFrame("Button", nil, r)
	fold:SetSize(18, 18)
	fold:SetPoint("TOPRIGHT", r, "TOPRIGHT", -6, -3)
	fold:RegisterForClicks("LeftButtonUp")
	local ft = fold:CreateTexture(nil, "ARTWORK")
	ft:SetPoint("CENTER", 0, 0)
	fold._sign = ft
	fold:SetScript("OnClick", function() H.toggleChain(r._item) end)
	fold:SetScript("OnEnter", function(self)
		local it = r._item
		if not (it and it.foldCount and GameTooltip) then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:ClearLines()
		GameTooltip:AddLine(T(string.format(L("Önce yapılacak görevler: %d", "Quests to do first: %d"), it.foldCount)), C_TITLE[1], C_TITLE[2], C_TITLE[3])
		GameTooltip:AddLine(T(it.foldOpen and L("<Sol tık: Gizle>", "<Left-click: Hide them>") or L("<Sol tık: Göster>", "<Left-click: Show them>")), 0.10, 1.00, 0.10)
		GameTooltip:Show()
	end)
	fold:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	fold:Hide()
	r._fold = fold
end

-- The lines under a quest, each a text of its own: a long one goes on under its words, not under its dash (the game's
-- indent would push every line after the first to the right). Returns their height.
function H.paintQuestLines(r, text, width)
	r._lines = r._lines or {}
	local n, total = 0, 0
	for line in text:gmatch("[^\n]+") do
		n = n + 1
		local fs = r._lines[n]
		if not fs then
			fs = makeText(r, 11, FONT, 0.76, 0.72, 0.64)
			fs:SetPoint("TOPLEFT", n == 1 and r._name or r._lines[n - 1], "BOTTOMLEFT", 0, n == 1 and -2 or -1)
			fs:SetJustifyH("LEFT")
			if fs.SetWordWrap then fs:SetWordWrap(true) end
			if fs.SetIndentedWordWrap then fs:SetIndentedWordWrap(true) end
			r._lines[n] = fs
		end
		fs:SetWidth(width)
		fs:SetText(line)
		fs:Show()
		total = total + math.max(11, fs.GetStringHeight and num(fs:GetStringHeight()) or 11) + 1
	end
	return total + 1
end

function H.hideLogArt(r)
	for _, fs in ipairs(r._lines or {}) do fs:Hide() end
	for _, t in ipairs(r._bar) do t:Hide() end
	r._barSign:Hide()
	r._barTitle:Hide()
	r._fold:Hide()
	if r._pic then r._pic:Hide() end
	if r._markBase then r._markBase:Hide(); r._markSign:Hide() end
end

function H.setFoldSign(tex, open)
	if atlasExists("common-button-list-plus") and setAtlas(tex, open and "common-button-list-minus" or "common-button-list-plus", true) then return end
	tex:SetSize(16, 16)
	tex:SetTexture(open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
end

function H.toggleChain(it)
	if not (it and it.foldCount and it.quest) then return end
	S.dungeonChainOpen[it.quest.id] = not S.dungeonChainOpen[it.quest.id] or nil
	if GameTooltip then GameTooltip:Hide() end
	UI.updateDungeonTracker() -- paints the book too
end

function H.paintDungeonListRows(container, rowsPool, getRowFn, items, rowW, lightFn)
	local y = 0
	local function textH(fs, least) return math.max(least, fs.GetStringHeight and num(fs:GetStringHeight()) or least) end
	for i, it in ipairs(items) do
		local r = getRowFn(container, i)
		r._item = it
		if r._bossPic then r._bossPic:Hide() end
		paintSectionChrome(r, false)
		H.hideLogArt(r)
		if r._followEdge then r._followEdge:Hide() end
		r._icon:Hide()
		r._name:ClearAllPoints()
		if r._name.SetWordWrap then r._name:SetWordWrap(true) end
		r._right:ClearAllPoints()
		r._right:SetText("")
		r._right:SetWidth(1)
		r._sub:SetText("")
		r._sub:Hide()
		local x = it.indent or 0
		local h
		if it.kind == "dungeonSection" then
			if y > 0 then y = y + 6 end
			for _, t in ipairs(r._bar) do t:Show() end
			r._name:SetPoint("LEFT", r, "LEFT", 8, 0)
			r._name:SetText("")
			r._barTitle:Show()
			r._barTitle:SetWidth(rowW - 40)
			r._barTitle:SetText(it.display)
			if r._barEnd then
				setAtlas(r._barEnd, it.collapsed and "Options_ListExpand_Right" or "Options_ListExpand_Right_Expanded", false)
			else
				r._barSign:Show()
				H.setFoldSign(r._barSign, not it.collapsed)
			end
			h = textH(r._barTitle, 14) + 9
		elseif it.kind == "note" then
			if y > 0 then y = y + 6 end
			r._name:SetPoint("TOPLEFT", r, "TOPLEFT", 9, -4)
			if it.warn then r._name:SetTextColor(1.00, 0.62, 0.26) else r._name:SetTextColor(0.72, 0.68, 0.60) end
			r._name:SetWidth(rowW - 18)
			r._name:SetText(it.display)
			h = 8 + textH(r._name, 12)
		else
			local st = it.quest.status
			if st == "active" and r._markBase then
				r._markBase:ClearAllPoints()
				r._markBase:SetPoint("CENTER", r, "TOPLEFT", 16 + x, -13)
				r._markBase:Show()
				r._markSign:Show()
			else
				r._icon:Show()
				r._icon:SetSize(16, 16)
				if r._icon.SetTexCoord then r._icon:SetTexCoord(0, 1, 0, 1) end
				r._icon:ClearAllPoints() -- a loot row had it at its left edge
				r._icon:SetPoint("CENTER", r, "TOPLEFT", 16 + x, -12)
				r._icon:SetTexture(st == "done" and "Interface\\RaidFrame\\ReadyCheck-Ready"
					or st == "active" and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\AvailableQuestIcon")
				if r._icon.SetDesaturated then r._icon:SetDesaturated(st == "locked" or (st == "active" and not it.complete)) end
				r._icon:SetVertexColor(1, 1, 1, st == "locked" and 0.7 or 1)
			end
			local edge = 8
			if it.foldCount then
				edge = 28
				r._fold:Show()
				H.setFoldSign(r._fold._sign, it.foldOpen)
			end
			r._right:SetPoint("TOPRIGHT", r, "TOPRIGHT", -edge, -6)
			r._right:SetText(T(it.right or ""))
			local tagW = (it.right or "") ~= "" and math.ceil(H.textWidth(r._right)) + 4 or 1
			r._right:SetWidth(tagW)
			local cr, cg, cb = it.diffR, it.diffG, it.diffB
			if st == "done" then cr, cg, cb = 0.55, 0.55, 0.55 end
			r._name:SetTextColor(cr, cg, cb)
			r._right:SetTextColor(cr, cg, cb)
			r._name:SetPoint("TOPLEFT", r, "TOPLEFT", 31 + x, -6)
			r._name:SetWidth(rowW - 31 - x - edge - tagW - 6)
			r._name:SetText(it.display)
			h = 6 + textH(r._name, 12) + 5
			if it.lines then
				h = h + H.paintQuestLines(r, it.lines, rowW - 31 - x - 8)
			end
		end
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", container._child, "TOPLEFT", 0, -y)
		r:SetSize(rowW, h)
		if lightFn then lightFn(r) end
		r:Show()
		y = y + h
	end
	for i = #items + 1, #rowsPool do
		local pr = rowsPool[i]
		pr._item = nil
		if pr._bossPic then pr._bossPic:Hide() end
		pr:Hide()
	end
	return y
end

function H.openDungeonPicker(anchor)
	local p = W.dungeonPicker
	if p and p:IsShown() then p:Hide(); return end
	if not p then
		p = CreateFrame("Frame", "DungeonBookForeverPicker", UIParent, BD)
		p:SetFrameStrata("DIALOG")
		if UISpecialFrames and tinsert then tinsert(UISpecialFrames, "DungeonBookForeverPicker") end
		pcall(p.RegisterEvent, p, "GLOBAL_MOUSE_DOWN")
		p:SetScript("OnEvent", function(self, event)
			if event == "GLOBAL_MOUSE_DOWN" and self:IsShown() and not self:IsMouseOver()
				and not (self._anchor and self._anchor.IsMouseOver and self._anchor:IsMouseOver()) then
				self:Hide()
			end
		end)
		p:SetClampedToScreen(true)
		p:EnableMouse(true)
		p._themeArea = "bars" -- the tracker's own menu
		styleCamelotWindow(p)
		if p._borderFrame then p._borderFrame:SetFrameLevel((p:GetFrameLevel() or 10) + 6) end

		local scr = CreateFrame("ScrollFrame", nil, p)
		scr:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -8)
		local ch = CreateFrame("Frame", nil, scr)
		scr:SetScrollChild(ch)
		p._scroll, p._child = scr, ch
		p._bar, p._syncBar = attachNativeScrollBar(scr, p)
		if p._bar then
			p._bar:ClearAllPoints()
			p._bar:SetPoint("TOPLEFT", scr, "TOPRIGHT", 0, -2)
			p._bar:SetPoint("BOTTOMLEFT", scr, "BOTTOMRIGHT", 0, 2)
		end
		p._rows = {}
		p:Hide()
		W.dungeonPicker = p
	end

	local list = Core.getDungeonList()
	local curKey = H.getTrackedKey()
	local pLvl = Core.getPlayerLevel()
	local w = H.TRACKER.w - 16
	local innerW = w - 26
	local rowH = 22
	local y = 0

	for i, d in ipairs(list) do
		local b = p._rows[i]
		if not b then
			b = CreateFrame("Button", nil, p._child)
			b:SetHeight(rowH)
			b:RegisterForClicks("LeftButtonUp")
			local hl = b:CreateTexture(nil, "BACKGROUND")
			hl:SetAllPoints(b)
			if atlasExists("questlog-quest-glow-yellow") and setAtlas(hl, "questlog-quest-glow-yellow", false) then
				hl:SetBlendMode("ADD")
				hl:SetAlpha(0.45)
			else
				hl:SetTexture(QL_HL)
				hl:SetBlendMode("ADD")
				hl:SetVertexColor(1.0, 0.84, 0.32, 0.45)
			end
			hl:Hide()
			b._hl = hl
			local ico = b:CreateTexture(nil, "ARTWORK")
			ico:SetSize(13, 13)
			ico:SetPoint("LEFT", 4, 0)
			b._icon = ico
			local rt = makeText(b, 10, FONT, 0.74, 0.70, 0.62)
			rt:SetPoint("RIGHT", -4, 0)
			rt:SetWidth(42)
			rt:SetJustifyH("RIGHT")
			b._right = rt
			local lbl = makeText(b, 11, FONT, C_PARCH[1], C_PARCH[2], C_PARCH[3])
			lbl:SetPoint("LEFT", ico, "RIGHT", 5, 0)
			lbl:SetPoint("RIGHT", rt, "LEFT", -4, 0)
			lbl:SetJustifyH("LEFT")
			if lbl.SetWordWrap then lbl:SetWordWrap(false) end
			b._label = lbl
			b:SetScript("OnEnter", function(self) if self._hl then self._hl:Show() end end)
			b:SetScript("OnLeave", function(self) if self._hl and not self._picked then self._hl:Hide() end end)
			b:SetScript("OnClick", function(self) if self._key then H.trackDungeon(self._key) end end)
			p._rows[i] = b
		end
		b._key = d.key
		b._picked = (d.key == curKey)
		setTextureOrAtlas(b._icon, d.isRaid and "Raid" or "Dungeon",
			d.isRaid and "Interface\\Minimap\\Raid_Icon" or "Interface\\Minimap\\Dungeon_Icon")
		local lv = d.minLvl and ((d.minLvl == d.maxLvl) and tostring(d.minLvl) or (d.minLvl .. "-" .. d.maxLvl)) or nil
		local lvStr = lv and (rgbHex(Util.levelColor(d.minLvl, d.maxLvl, pLvl)) .. "[" .. lv .. "]|r ") or ""
		b._label:SetText(lvStr .. T(d.name))
		b._label:SetTextColor(b._picked and C_TITLE[1] or C_PARCH[1], b._picked and C_TITLE[2] or C_PARCH[2], b._picked and C_TITLE[3] or C_PARCH[3])
		local sum = Core.peekDungeonQuests(d)
		if sum then
			local done, rem = sum.completed or 0, #(sum.quests or {})
			if rem == 0 then
				b._right:SetText(T(L("Tamam", "Done")))
				b._right:SetTextColor(0.40, 0.92, 0.45)
			else
				b._right:SetText(done > 0 and (done .. "/" .. (done + rem)) or ("(" .. rem .. ")"))
				b._right:SetTextColor(0.84, 0.80, 0.72)
			end
		else
			b._right:SetText("")
		end
		b._hl:SetShown(b._picked)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", p._child, "TOPLEFT", 0, -y)
		b:SetSize(innerW, rowH)
		b:Show()
		y = y + rowH
	end
	for i = #list + 1, #p._rows do p._rows[i]:Hide() end

	local totalH = math.max(rowH, y)
	local viewH = math.min(totalH, 264)
	p._child:SetSize(innerW, totalH)
	p._scroll:SetSize(innerW, viewH)
	p._scroll:SetVerticalScroll(0)
	p:SetSize(w, viewH + 16)
	p:ClearAllPoints()
	p._anchor = (anchor and anchor._pickBtn) or anchor
	p:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
	p._syncBar()
	p:Show()
	if p.Raise then p:Raise() end -- over the book, which is on the same layer
end

function H.buildDungeonTracker()
	local K = H.TRACKER
	local f = H.makeScreenWindow("DungeonBookForeverTracker", K.w, K.head + K.empty, "dungeonTrackerPoint")

	local close = H.makeRedButton(f, H.RED_BUTTON.close, function() H.trackDungeon(nil) end)
	close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5, -6)
	f._close = close
	local mini = H.makeRedButton(f, H.RED_BUTTON.condense, function()
		if not ns.db then return end
		H.closeDungeonPicker()
		ns.db.dungeonTrackerMinimized = not ns.db.dungeonTrackerMinimized
		UI.updateDungeonTracker()
	end)
	mini:SetPoint("RIGHT", close, "LEFT", 1, 0)
	f._mini = mini

	local count = makeText(f, 12, FONT, 1, 1, 1)
	count:SetPoint("RIGHT", mini, "LEFT", -6, 0)
	count:SetJustifyH("RIGHT")
	f._count = count

	local pickBtn = CreateFrame("Button", nil, f)
	pickBtn:SetPoint("TOPLEFT", f._icon, "TOPRIGHT", 4, 2)
	pickBtn:SetPoint("BOTTOMRIGHT", count, "BOTTOMLEFT", -6, -2)
	pickBtn:SetFrameLevel((f:GetFrameLevel() or 1) + 4)
	pickBtn:RegisterForClicks("LeftButtonUp")
	pickBtn:RegisterForDrag("LeftButton")
	pickBtn:SetScript("OnDragStart", function() H.closeDungeonPicker(); local fn = f:GetScript("OnDragStart") if fn then fn(f) end end)
	pickBtn:SetScript("OnDragStop", function() local fn = f:GetScript("OnDragStop") if fn then fn(f) end end)
	local title = makeText(pickBtn, 12, FONT, C_TITLE[1], C_TITLE[2], C_TITLE[3])
	title:SetPoint("LEFT", pickBtn, "LEFT", 2, 0)
	title:SetJustifyH("LEFT")
	if title.SetWordWrap then title:SetWordWrap(false) end
	f._title = title
	local arrowTex = pickBtn:CreateTexture(nil, "ARTWORK")
	arrowTex:SetSize(13, 13)
	arrowTex:SetPoint("LEFT", title, "RIGHT", 3, -1)
	arrowTex:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
	arrowTex:SetVertexColor(0.95, 0.82, 0.36, 0.90)
	f._pickArrow = arrowTex
	pickBtn:SetScript("OnEnter", function(self)
		title:SetTextColor(1, 0.96, 0.65)
		arrowTex:SetVertexColor(1, 1, 1, 1)
		if GameTooltip and f._dungeon then
			GameTooltip:SetOwner(self, "ANCHOR_NONE")
			GameTooltip:ClearLines()
			local d = f._dungeon
			local lv = d.minLvl and ((d.minLvl == d.maxLvl) and tostring(d.minLvl) or (d.minLvl .. "-" .. d.maxLvl)) or nil
			GameTooltip:AddLine(T(d.name) .. (lv and (" (" .. T(L("Sv ", "Lv ")) .. lv .. ")") or ""), C_TITLE[1], C_TITLE[2], C_TITLE[3])
			if d.mapID then GameTooltip:AddLine(T(L("Giriş: ", "Entrance: ") .. Core.getMapName(d.mapID)), 0.82, 0.86, 0.92) end
			GameTooltip:AddLine(T(L("<Sol tık: Zindan değiştir>", "<Left-click: Switch dungeon>")), 0.10, 1.00, 0.10)
			GameTooltip:AddLine(T(L("<Sürükle: Pencereyi taşı>", "<Drag: Move window>")), 0.72, 0.72, 0.72)
			GameTooltip:Show()
			H.placeTrackerTip(self)
		end
	end)
	pickBtn:SetScript("OnLeave", function()
		title:SetTextColor(C_TITLE[1], C_TITLE[2], C_TITLE[3])
		arrowTex:SetVertexColor(0.95, 0.82, 0.36, 0.90)
		if GameTooltip then GameTooltip:Hide() end
	end)
	pickBtn:SetScript("OnClick", function() H.openDungeonPicker(f) end)
	f._pickBtn = pickBtn

	local ctrl = CreateFrame("Frame", nil, f)
	ctrl:SetPoint("TOPLEFT", f, "TOPLEFT", K.pad - 2, -K.head)
	ctrl:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(K.pad - 2), -K.head)
	ctrl:SetHeight(K.ctrl)
	f._ctrlBar = ctrl

	local prog = H.makeNativeProgressBar(ctrl, 12)
	prog:SetPoint("TOPLEFT", ctrl, "TOPLEFT", 2, -2)
	prog:SetPoint("TOPRIGHT", ctrl, "TOPRIGHT", -2, -2)
	f._progBar = prog

	local innerW = K.w - (K.pad - 2) * 2
	local gap = 6
	local btnW1 = math.floor((innerW - gap * 2) * 0.42)
	local btnW2 = math.floor((innerW - gap * 2) * 0.30)
	local btnW3 = innerW - gap * 2 - btnW1 - btnW2

	local tourBtn = makeCamelotButton(ctrl, btnW1, 20, L("Sıradaki Adım", "Next Step"), nil)
	tourBtn:SetPoint("TOPLEFT", ctrl, "TOPLEFT", 0, -19)
	tourBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	tourBtn:SetScript("OnClick", function(_, btn)
		local d, sum, step = f._dungeon, f._sum, f._nextStep
		if not d or not sum then return end
		if btn == "RightButton" then
			if step and step.quest then
				local it = H.getTrackedItem(step.quest.id) or { quest = step.quest, mapID = d.mapID }
				H.openTrackedQuest(it)
			elseif d.mapID then
				Core.showMap(d.mapID, true)
			end
		else
			H.runNextDungeonStep(d, sum)
		end
	end)
	tourBtn:HookScript("OnEnter", function(self)
		local step = f._nextStep
		if GameTooltip and step then
			GameTooltip:SetOwner(self, "ANCHOR_NONE")
			GameTooltip:ClearLines()
			GameTooltip:AddLine(T(step.headline or L("Sıradaki Adım", "Next Step")), C_TITLE[1], C_TITLE[2], C_TITLE[3])
			if step.detail and step.detail ~= "" then GameTooltip:AddLine(T(step.detail), 1, 1, 1, true) end
			if step.reason and step.reason ~= "" then GameTooltip:AddLine(T(step.reason), 0.78, 0.84, 0.92, true) end
			if step.action ~= "done" and step.action ~= "wait" then
				GameTooltip:AddLine(" ")
				GameTooltip:AddLine(T(L("<Sol tık: Toplanma Turunu başlat>", "<Left-click: Start Pickup Tour>")), 0.10, 1.00, 0.10)
				GameTooltip:AddLine(T(L("<Sağ tık: Haritada konumunu aç>", "<Right-click: Show location on map>")), 0.10, 1.00, 0.10)
			end
			GameTooltip:Show()
			H.placeTrackerTip(self)
		end
	end)
	tourBtn:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	f._tourBtn = tourBtn

	local entBtn = makeCamelotButton(ctrl, btnW2, 20, L("Girişe Git", "Entrance"), function()
		local d = f._dungeon
		if d and d.mapID and d.nx and d.ny then
			S.follow = nil
			S.dungeonTour = false
			Core.setWaypoint(d.mapID, d.nx, d.ny, d.name, {
				title = d.name,
				sub = d.isRaid and L("Baskın Girişi", "Raid Entrance") or L("Zindan Girişi", "Dungeon Entrance"),
				kind = d.isRaid and "raid" or "dungeon",
			})
			if not Core.hasNavigator() and not (InCombatLockdown and InCombatLockdown()) then
				Core.showMap(d.mapID, true)
			end
			UI.updateDungeonTracker()
		end
	end)
	entBtn:SetPoint("LEFT", tourBtn, "RIGHT", gap, 0)
	f._entranceBtn = entBtn

	local guideBtn = makeCamelotButton(ctrl, btnW3, 20, L("Kitap", "Book"), function()
		UI.openDungeonGuide(H.getTrackedKey())
	end)
	guideBtn:SetPoint("LEFT", entBtn, "RIGHT", gap, 0)
	f._guideBtn = guideBtn

	local doneChk = makeCamelotCheck(ctrl, L("Biten (0)", "Done (0)"), function(self)
		if not ns.db then return end
		ns.db.dungeonTrackerShowDone = self:GetChecked() and true or false
		UI.updateDungeonTracker()
	end)
	doneChk:SetSize(15, 15)
	doneChk:SetPoint("TOPLEFT", ctrl, "TOPLEFT", 2, -44)
	if doneChk.SetHitRectInsets then doneChk:SetHitRectInsets(0, -80, -2, -2) end
	f._doneBtn = doneChk

	local rewChk = makeCamelotCheck(ctrl, L("Ödüller", "Rewards"), function(self)
		if not ns.db then return end
		ns.db.dungeonTrackerShowRewards = self:GetChecked() and true or false
		UI.updateDungeonTracker()
	end)
	rewChk:SetSize(15, 15)
	rewChk:SetPoint("TOPLEFT", ctrl, "TOPLEFT", 122, -44)
	if rewChk.SetHitRectInsets then rewChk:SetHitRectInsets(0, -70, -2, -2) end
	f._rewBtn = rewChk

	local modeLbl = makeText(ctrl, 10, FONT, 0.78, 0.84, 0.90)
	modeLbl:SetPoint("TOPRIGHT", ctrl, "TOPRIGHT", -2, -46)
	modeLbl:SetJustifyH("RIGHT")
	f._modeLabel = modeLbl

	makeQuestLogDivider(ctrl, -(K.ctrl - 2))

	local scroll = CreateFrame("ScrollFrame", nil, f)
	scroll:SetPoint("TOPLEFT", ctrl, "BOTTOMLEFT", -2, -3)
	scroll:SetSize(K.w - K.pad - K.gutter, K.empty)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(K.w - K.pad - K.gutter, K.empty)
	scroll:SetScrollChild(child)
	f._scroll, f._child = scroll, child
	f._bar, f._syncBar = attachNativeScrollBar(scroll, f)
	if f._bar then
		f._bar:ClearAllPoints()
		f._bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", -1, -2)
		f._bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", -1, 4)
	end

	local empty = makeText(child, 11, FONT, C_PARCH[1], C_PARCH[2], C_PARCH[3])
	empty:SetPoint("TOPLEFT", child, "TOPLEFT", 6, -6)
	empty:SetWidth(K.w - K.pad - K.gutter - 12)
	empty:SetJustifyH("LEFT")
	f._empty = empty

	local footer = CreateFrame("Frame", nil, f)
	footer:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", K.pad - 2, 7)
	footer:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -(K.pad - 2), 7)
	footer:SetHeight(K.foot)
	makeQuestLogDivider(footer, 0)
	local footTxt = makeText(footer, 10, FONT, 0.70, 0.66, 0.58)
	footTxt:SetPoint("BOTTOMLEFT", footer, "BOTTOMLEFT", 2, 1)
	footTxt:SetPoint("BOTTOMRIGHT", footer, "BOTTOMRIGHT", -2, 1)
	footTxt:SetJustifyH("CENTER")
	f._footer = footer
	f._footerText = footTxt

	f._rows, f._items = {}, {}
	f:Hide()
	W.dungeonTracker = f
	UI.resetDungeonTrackerPosition(true)
	return f
end

function UI.resetDungeonTrackerPosition(useSaved)
	local f = W.dungeonTracker
	if not f then return end
	UI.placeScreenWindow(f, useSaved, "TOPLEFT", 190, -200)
end

function H.getTrackerRow(f, i)
	local r = f._rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, f._child)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r:RegisterForDrag("LeftButton")
	r:SetScript("OnDragStart", function() H.closeDungeonPicker(); local fn = f:GetScript("OnDragStart") if fn then fn(f) end end)
	r:SetScript("OnDragStop", function() local fn = f:GetScript("OnDragStop") if fn then fn(f) end end)

	attachSectionChrome(r)

	local hl = r:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(r)
	if atlasExists("questlog-quest-glow-yellow") and setAtlas(hl, "questlog-quest-glow-yellow", false) then
		hl:SetBlendMode("ADD")
	else
		hl:SetTexture(QL_HL)
		hl:SetBlendMode("ADD")
		hl:SetVertexColor(1, 0.85, 0.42, 0.45)
	end
	hl:Hide()
	r._hl = hl

	local edge = r:CreateTexture(nil, "BACKGROUND", nil, 1)
	edge:SetAllPoints(r)
	if not edge:SetTexture(QL_HL) then setAtlas(edge, "questlog-quest-glow-yellow", false) end
	edge:SetBlendMode("ADD")
	edge:SetVertexColor(1.0, 0.82, 0.30, 0.85)
	edge:Hide()
	r._followEdge = edge

	local icon = r:CreateTexture(nil, "ARTWORK")
	icon:SetSize(14, 14)
	r._icon = icon
	local right = makeText(r, 11, FONT, 0.75, 0.70, 0.62)
	right:SetPoint("TOPRIGHT", r, "TOPRIGHT", -4, -4)
	r._right = right
	local name = makeText(r, 12, FONT, C_TITLE[1], C_TITLE[2], C_TITLE[3])
	name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 5, -1)
	name:SetJustifyH("LEFT")
	r._name = name
	local under = makeText(r, 11, FONT, 0.76, 0.72, 0.64)
	under:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
	under:SetJustifyH("LEFT")
	if under.SetSpacing then under:SetSpacing(1) end
	r._sub = under
	H.attachLogArt(r)

	r:SetScript("OnEnter", function(self)
		local it = self._item
		if not it or it.kind ~= "quest" then return end
		self._hl:SetAlpha(0.55)
		self._hl:Show()
		if it.kind == "quest" and GameTooltip then
			H.showQuestTip(self, it)
		end
	end)
	r:SetScript("OnLeave", function(self)
		H.lightTrackerRow(self)
		H.hideTipPortrait()
		if GameTooltip then GameTooltip:Hide() end
	end)
	r:SetScript("OnClick", function(self, btn)
		local it = self._item
		if not it then return end
		if it.kind == "dungeonSection" then
			if ns.db then
				ns.db.dungeonTrackerCollapsed = type(ns.db.dungeonTrackerCollapsed) == "table" and ns.db.dungeonTrackerCollapsed or {}
				ns.db.dungeonTrackerCollapsed[it.sectionKey] = not (ns.db.dungeonTrackerCollapsed[it.sectionKey] == true)
				UI.updateDungeonTracker()
			end
			return
		end
		if not it.quest or Core.tryLinkQuestToChat(it.quest.id) then return end
		if it.quest.status == "done" then
			if btn == "RightButton" then H.openTrackedQuest(it) end
			return
		end
		if IsShiftKeyDown and IsShiftKeyDown() and it.foldCount then
			H.toggleChain(it)
			return
		end
		if btn == "RightButton" then
			H.openTrackedQuest(it)
		else
			S.dungeonTour = false
			H.followQuest(it)
			UI.updateDungeonTracker()
		end
	end)
	f._rows[i] = r
	return r
end

function UI.updateDungeonTracker()
	S.trackerQueued = false
	H.paintDungeonTracker()
	local fo, f = S.follow, W.dungeonTracker
	if fo and fo.key and not (f and f:IsShown() and f._dungeon and f._dungeon.key == fo.key) then
		local d, sum = H.getFollowDungeon()
		if d then H.followOn(d, sum) else S.follow = nil end
	end
	if W.dungeonGuide and W.dungeonGuide:IsShown() then UI.updateDungeonGuide() end
end

function UI.queueDungeonTracker()
	if S.trackerQueued then return end
	if not (C_Timer and C_Timer.After) then return UI.updateDungeonTracker() end
	S.trackerQueued = true
	C_Timer.After(0.25, function()
		if S.trackerQueued then UI.updateDungeonTracker() end
	end)
end

function H.paintDungeonTracker()
	local f = W.dungeonTracker
	if not f then return end
	local key = H.getTrackedKey()
	local dungeon
	for _, d in ipairs(key and Core.getDungeonList() or {}) do
		if d.key == key then dungeon = d end
	end
	local example = false
	if not key and ns.EditMode and ns.EditMode.isEditing() then -- nothing pinned: one to see where the window will be
		dungeon = Core.getDungeonList()[1]
		example = dungeon ~= nil
	end
	if not dungeon then
		H.closeDungeonPicker()
		f._dungeon, f._sum, f._items = nil, nil, {}
		f:Hide()
		if key and #Core.getDungeonList() == 0 and (S.trackerTries or 0) < 60 and not S.trackerWaiting
			and C_Timer and C_Timer.After then
			S.trackerTries, S.trackerWaiting = (S.trackerTries or 0) + 1, true
			C_Timer.After(2, function() S.trackerWaiting = false; UI.updateDungeonTracker() end)
		end
		return
	end
	S.trackerTries = 0

	local K = H.TRACKER
	local sum = Core.getDungeonQuests(dungeon)
	local insideMode = Core.isPlayerInDungeon(dungeon)
	local showDone = ns.db and ns.db.dungeonTrackerShowDone == true
	local showRew = ns.db and ns.db.dungeonTrackerShowRewards == true
	local collapsed = (ns.db and type(ns.db.dungeonTrackerCollapsed) == "table") and ns.db.dungeonTrackerCollapsed or {}

	local quests, items = {}, {}
	for _, q in ipairs(sum and sum.quests or {}) do
		if not H.isHiddenLow(q) then quests[#quests + 1] = q end
	end
	H.addDungeonQuestRows(items, quests, dungeon, {
		collapsed = collapsed,
		showDone = showDone, doneQuests = sum and sum.doneQuests,
		showRewards = showRew, insideMode = insideMode,
	})
	for _, it in ipairs(items) do
		it.tracked = true
		it.dungeonKey = dungeon.key
	end
	f._dungeon, f._sum, f._items = dungeon, sum, items
	if not (S.follow and S.follow.key and S.follow.key ~= dungeon.key) then H.followOn(dungeon, sum) end

	setTextureOrAtlas(f._icon, dungeon.isRaid and "Raid" or "Dungeon",
		dungeon.isRaid and "Interface\\Minimap\\Raid_Icon" or "Interface\\Minimap\\Dungeon_Icon")
	f._title:SetText(T(dungeon.name .. (example and L(" (örnek)", " (example)") or "")))
	local maxTitleW = K.w - 132
	f._title:SetWidth(math.max(40, math.min(maxTitleW, math.ceil(H.textWidth(f._title)) + 2)))
	local done = sum and sum.completed or 0
	local total = done + #(sum and sum.quests or {})
	f._count:SetText(done .. "/" .. total)
	if total > 0 and done == total then f._count:SetTextColor(0.42, 0.95, 0.48) else f._count:SetTextColor(1, 1, 1) end

	local mini = ns.db and ns.db.dungeonTrackerMinimized == true
	if f._mini._minimized ~= mini then H.paintMiniButton(f._mini, mini) end
	for _, rv in ipairs(f._rivets or {}) do rv:SetShown(not mini) end
	if f._ctrlBar then f._ctrlBar:SetShown(not mini) end
	if f._footer then f._footer:SetShown(not mini) end
	f._scroll:SetShown(not mini)
	if mini then
		if f._bar then f._bar:Hide() end
		f:SetSize(K.w, K.head + 2)
		f:Show()
		return
	end

	local nextStep = Core.getDungeonNextStep(dungeon, sum, H.isHiddenLow)
	f._nextStep = nextStep

	local act = sum and sum.active or 0
	local frac = total > 0 and ((done + act * 0.35) / total) or 0
	H.paintNativeProgressBar(f._progBar, frac, total > 0 and done == total, insideMode,
		string.format(L("%d/%d görev tamam", "%d/%d quests done"), done, total))

	local waiting = nextStep and (nextStep.action == "wait" or nextStep.action == "done")
	local tourLabel = S.dungeonTour and L("Tur Aktif", "Tour On")
		or (nextStep and nextStep.mode == "ready") and L("Girişe Hazır!", "Ready: Enter!")
		or L("Sıradaki Adım", "Next Step")
	setButtonText(f._tourBtn, tourLabel)
	f._tourBtn:SetAlpha(waiting and 0.45 or 1.0)
	setButtonText(f._entranceBtn, L("Girişe Git", "Entrance"))
	setButtonText(f._guideBtn, L("Kitap", "Book"))
	local hasEnt = dungeon.mapID ~= nil and dungeon.nx ~= nil and dungeon.ny ~= nil
	if f._entranceBtn.SetEnabled then f._entranceBtn:SetEnabled(hasEnt) end
	f._entranceBtn:SetAlpha(hasEnt and 1.0 or 0.45)

	f._doneBtn:SetChecked(showDone)
	if f._doneBtn._label then f._doneBtn._label:SetText(T(string.format(L("Biten (%d)", "Done (%d)"), done))) end
	f._rewBtn:SetChecked(showRew)
	if f._rewBtn._label then f._rewBtn._label:SetText(T(L("Ödüller", "Rewards"))) end
	if f._footerText then
		local navLbl = Core.hasNavigator() and L("Sol tık: 3D ok", "Left-click: 3D arrow") or L("Sol tık: Rota", "Left-click: Waypoint")
		f._footerText:SetText(T(navLbl .. L("  |  Sağ tık: Haritada aç", "  |  Right-click: Show on map")))
	end

	local mTxt, mR, mG, mB
	if insideMode then mTxt, mR, mG, mB = L("Zindan İçi", "Inside"), CYAN_RGB[1], CYAN_RGB[2], CYAN_RGB[3]
	elseif nextStep and nextStep.mode == "ready" then mTxt, mR, mG, mB = L("Hazır!", "Ready!"), GREEN_RGB[1], GREEN_RGB[2], GREEN_RGB[3]
	elseif S.dungeonTour then mTxt, mR, mG, mB = L("Tur", "Tour"), C_TITLE[1], C_TITLE[2], C_TITLE[3]
	else mTxt, mR, mG, mB = L("Hazırlık", "Prep"), 0.72, 0.68, 0.60 end
	f._modeLabel:SetText(T(mTxt))
	f._modeLabel:SetTextColor(mR, mG, mB)

	local rowW = K.w - K.pad - K.gutter
	local y = H.paintDungeonListRows(f, f._rows, H.getTrackerRow, items, rowW, H.lightTrackerRow)
	f._empty:SetShown(#items == 0)
	if #items == 0 then
		f._empty:SetText(T(#(sum and sum.quests or {}) > 0
			and L("Kalan zindan görevlerinin tümü düşük seviyeli (gizli).", "All remaining dungeon quests are low-level (hidden).")
			or L("Bu zindanın bütün görevleri tamam!", "Every quest of this dungeon is done!")))
		y = K.empty
	end

	local topH = K.head + K.ctrl + 4
	local view = math.min(y, K.list)
	f._child:SetHeight(y)
	f._scroll:SetHeight(view)
	f:SetSize(K.w, topH + view + K.foot + 12)
	if f._scroll:GetVerticalScroll() > y - view then f._scroll:SetVerticalScroll(math.max(0, y - view)) end
	f._syncBar()
	f:Show()
end

-- ---------------------------------------------------------------------------------------------
-- Visual Dungeon Book Window (DungeonBookForeverFrame)

H.GUIDE = { w = 796, h = 548, leftW = 244, head = 34, iconBar = 44, banner = 86, modeBar = 24, subBar = 24, foot = 22 }

H.LOOT_Q_RGB = {
	[0] = { 0.62, 0.62, 0.62 }, [1] = { 0.95, 0.95, 0.95 }, [2] = { 0.12, 1.00, 0.00 },
	[3] = { 0.00, 0.58, 1.00 }, [4] = { 0.76, 0.36, 1.00 }, [5] = { 1.00, 0.50, 0.00 },
}

H.SLOT_TR = {
	Head = "Kafa", Neck = "Boyun", Shoulder = "Omuz", Chest = "Göğüs", Waist = "Bel",
	Legs = "Bacak", Feet = "Ayak", Wrist = "Bilek", Hands = "El", Finger = "Yüzük",
	Trinket = "Tılsım", Back = "Sırt", Shield = "Kalkan", Ranged = "Menzilli",
	["One-Hand"] = "Tek El", ["Two-Hand"] = "Çift El", ["Main Hand"] = "Ana El",
	["Off Hand"] = "Yan El", ["Held In Off-hand"] = "Yan El", Thrown = "Fırlatma",
	Relic = "Kalıntı", Bag = "Çanta", Recipe = "Tarif", Quest = "Görev",
	Misc = "Diğer", Ammo = "Mühimmat", Shirt = "Gömlek", Tabard = "Tabard",
}

function H.formatLootSlot(slot)
	if not slot or slot == "" then return "" end
	if ns.isTr() and H.SLOT_TR[slot] then return H.SLOT_TR[slot] end
	return slot
end

-- "3/6" -> how often players saw the item. A percentage would look surer than so few lootings are.
function H.formatSeenDrops(seenTxt)
	local drops, total = tostring(seenTxt or ""):match("^(%d+)/(%d+)$")
	if not drops then return nil end
	return string.format(L("Kaydedilen %s ganimette %s kez düştü", "Dropped in %s of %s recorded lootings"),
		ns.isTr() and total or drops, ns.isTr() and drops or total)
end

function H.isLowLevelDungeon(d, pLvl)
	return type(d) == "table" and type(d.maxLvl) == "number" and type(pLvl) == "number" and pLvl >= (d.maxLvl + 5)
end

function H.isDungeonFav(key)
	return key ~= nil and ns.db ~= nil and type(ns.db.dungeonFavs) == "table" and ns.db.dungeonFavs[key] == true
end

function H.toggleDungeonFav(key)
	if not key or not ns.db then return false end
	if type(ns.db.dungeonFavs) ~= "table" then ns.db.dungeonFavs = {} end
	local on = not (ns.db.dungeonFavs[key] == true)
	ns.db.dungeonFavs[key] = on and true or nil
	UI.updateDungeonGuide()
	return on
end

function H.getDungeonArt(key)
	local art = ns.DUNGEON_ART and key and ns.DUNGEON_ART[key] or nil
	if art then return art end
	return "Interface\\LFGFrame\\UI-LFG-BACKGROUND-GENERICDUNGEON"
end

function H.matchDungeonLoot(loot, gq)
	if not loot or not gq or gq == "" then return false, false end
	local mBoss, mTrash = false, false
	for _, b in ipairs(loot.bosses or {}) do
		if b.n and b.n:lower():find(gq, 1, true) then mBoss = true; break end
		for _, it in ipairs(b.items or {}) do
			if it[5] and it[5]:lower():find(gq, 1, true) then mBoss = true; break end
		end
		if mBoss then break end
	end
	for _, it in ipairs(loot.trash or {}) do
		if it[5] and it[5]:lower():find(gq, 1, true) then mTrash = true; break end
	end
	return mBoss, mTrash
end

-- Private Opaque Loot Tooltip (blocks automatic equipped compare on hover; Shift+Click toggles compare)
function H.getLootTooltip()
	if W.lootTip == nil then
		local ok, tip = pcall(CreateFrame, "GameTooltip", "DungeonBookForeverLootTooltip", UIParent, "GameTooltipTemplate")
		if ok and tip and (tip.SetItemByID or tip.SetHyperlink) then
			tip:SetFrameStrata("TOOLTIP")
			if tip.SetFrameLevel then tip:SetFrameLevel(60) end
			if tip.EnableMouse then tip:EnableMouse(false) end
			if tip.SetClampedToScreen then tip:SetClampedToScreen(true) end
			if type(_G.SharedTooltip_SetBackdropStyle) == "function" and _G.GAME_TOOLTIP_BACKDROP_STYLE_DEFAULT then
				pcall(_G.SharedTooltip_SetBackdropStyle, tip, _G.GAME_TOOLTIP_BACKDROP_STYLE_DEFAULT)
			end
			local bg = tip:CreateTexture(nil, "BACKGROUND", nil, -8)
			bg:SetPoint("TOPLEFT", tip, "TOPLEFT", 3, -3)
			bg:SetPoint("BOTTOMRIGHT", tip, "BOTTOMRIGHT", -3, 3)
			bg:SetTexture(TIP_BG)
			bg:SetVertexColor(0.05, 0.05, 0.08, 0.96)
			tip._solidBg = bg
			tip.suppressAutomaticCompareItem = true
			if not tip.shoppingTooltips and _G.ShoppingTooltip1 then
				tip.shoppingTooltips = { _G.ShoppingTooltip1, _G.ShoppingTooltip2 }
			end
			W.lootTip = tip
		else
			W.lootTip = false
		end
	end
	return W.lootTip or GameTooltip
end

function H.isLootTipActive()
	local bookShown = W.dungeonGuide and W.dungeonGuide:IsShown()
	local runShown = ns.RunUI and (ns.RunUI.isRunHudShown() or ns.RunUI.isBossPopupShown())
	if not (S.lootTipRow and (bookShown or runShown)) then return false end
	local tip = H.getLootTooltip()
	if tip and tip.GetOwner then
		local ok, owner = pcall(tip.GetOwner, tip)
		if ok and owner ~= nil and owner ~= S.lootTipRow then return false end
	end
	return true
end

function H.toggleLootCompareForRow(row, it)
	local want = not (S.lootCompareOn and S.lootTipRow == row)
	H.showLootItemTip(row, it, want)
end

function H.hideCompareTooltips()
	local s1, s2 = _G.ShoppingTooltip1, _G.ShoppingTooltip2
	if s1 and s1.Hide then s1:Hide() end
	if s2 and s2.Hide then s2:Hide() end
	local tip = H.getLootTooltip()
	if tip and type(tip.shoppingTooltips) == "table" then
		for _, st in ipairs(tip.shoppingTooltips) do if st and st.Hide then st:Hide() end end
	end
end

function H.hookLootCompareGuard()
	local function guardTip(st)
		if (type(st) ~= "table" and type(st) ~= "userdata") or S.guardedTips[st] then return end
		if st.HookScript then
			S.guardedTips[st] = true
			pcall(st.HookScript, st, "OnShow", function(self)
				if H.isLootTipActive() and not S.lootCompareOn then self:Hide() end
			end)
		end
	end
	guardTip(_G.ShoppingTooltip1)
	guardTip(_G.ShoppingTooltip2)
	if GameTooltip and type(GameTooltip.shoppingTooltips) == "table" then
		for _, st in ipairs(GameTooltip.shoppingTooltips) do guardTip(st) end
	end
end

function H.showCompareTooltips(tip)
	if not tip then return false end
	if not tip.shoppingTooltips and _G.ShoppingTooltip1 then
		tip.shoppingTooltips = { _G.ShoppingTooltip1, _G.ShoppingTooltip2 }
	end
	if tip == W.lootTip then tip.suppressAutomaticCompareItem = false end
	if type(_G.GameTooltip_ShowCompareItem) == "function" then
		pcall(_G.GameTooltip_ShowCompareItem, tip)
	elseif type(tip.ShowCompareItem) == "function" then
		pcall(tip.ShowCompareItem, tip)
	end
	local s1, s2 = _G.ShoppingTooltip1, _G.ShoppingTooltip2
	local anyShown = (s1 and s1.IsShown and s1:IsShown()) or (s2 and s2.IsShown and s2:IsShown()) or false
	if tip == W.lootTip then tip.suppressAutomaticCompareItem = true end
	return anyShown
end

function H.hideLootTooltip()
	S.lootTipRow = nil
	S.lootCompareOn = false
	H.hideCompareTooltips()
	if W.lootTip and W.lootTip.Hide then W.lootTip:Hide() end
	if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
end

function H.showLootItemTip(row, it, compareOn)
	local tip = H.getLootTooltip()
	if not tip or not it or not it.itemID then return end
	H.hookLootCompareGuard()
	if tip ~= GameTooltip and GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
	S.lootTipRow = row
	S.lootCompareOn = compareOn == true
	if tip == W.lootTip then tip.suppressAutomaticCompareItem = true end

	tip:SetOwner(row, "ANCHOR_NONE")
	local nameW = (row._name and row._name.GetStringWidth and num(row._name:GetStringWidth())) or 150
	local maxNameW = (row._name and row._name.GetWidth and num(row._name:GetWidth())) or nameW
	local nameEnd = (it.indent or 0) + 30 + math.min(nameW, maxNameW)
	local anchorX = nameEnd + 14
	local rLeft = row.GetLeft and num(row:GetLeft())
	local rW = (row.GetWidth and num(row:GetWidth())) or 450
	if rLeft and GetCursorPosition then
		local okC, cx = pcall(GetCursorPosition)
		local sc = (row.GetEffectiveScale and num(row:GetEffectiveScale())) or 1
		if okC and num(cx) and sc > 0 then
			local relX = (num(cx) / sc) - rLeft
			if relX > anchorX - 10 and relX <= rW + 8 then anchorX = relX + 16 end
		end
	end
	anchorX = it.beside and rW + 4 or math.max(96, math.min(rW + 10, anchorX))
	tip:ClearAllPoints()
	tip:SetPoint("TOPLEFT", row, "TOPLEFT", anchorX, 4)

	local shownNative = false
	if tip.SetItemByID then
		shownNative = pcall(tip.SetItemByID, tip, it.itemID) == true
	elseif tip.SetHyperlink then
		shownNative = pcall(tip.SetHyperlink, tip, it._link or ("item:" .. tostring(it.itemID))) == true
	end
	if not shownNative then
		local qr = H.LOOT_Q_RGB[it._q or 1] or H.LOOT_Q_RGB[1]
		tip:ClearLines()
		tip:AddLine(T(it._name or ("Item #" .. tostring(it.itemID))), qr[1], qr[2], qr[3])
		if it._slot and it._slot ~= "" then tip:AddLine(T(H.formatLootSlot(it._slot)), 0.86, 0.82, 0.74) end
		if it._ilvl and it._ilvl > 0 then tip:AddLine(T(L("Eşya Seviyesi ", "Item Level ")) .. tostring(it._ilvl), 1.0, 0.82, 0.0) end
	end
	if it.sourceText and it.sourceText ~= "" then
		tip:AddLine(" ")
		tip:AddLine(T(it.sourceText), 0.68, 0.86, 1.0, true)
	end
	for _, line in ipairs(ns.Bis and ns.Bis.tipLines(it.itemID) or {}) do tip:AddLine(T(line), 1.0, 0.82, 0.0, true) end
	local seenLine = H.formatSeenDrops(it._seenDrops or (it.tuple and it.tuple[7]))
	if seenLine then
		if not (it.sourceText and it.sourceText ~= "") then tip:AddLine(" ") end
		tip:AddLine(T(seenLine), 1.0, 0.85, 0.35, true)
	end
	if ns.RunTracker and ns.RunTracker.isItemReserved and it.itemID then
		local isRes, resRec = ns.RunTracker.isItemReserved(it.itemID, false)
		if isRes then
			local active = not resRec or resRec.enabled ~= false
			tip:AddLine(T(active
				and ((ns.db and ns.db.reserveAutoLeaderWhisper == true)
					and L("[HR] Rezerveli (katılanlara fısıldanır)", "[HR] Reserved (auto-whisper on join)")
					or L("[HR] Rezerveli", "[HR] Reserved"))
				or L("[HR] Rezerve Duraklatıldı", "[HR] Reserve Paused")),
				active and 1.0 or 0.65, active and 0.84 or 0.65, active and 0.15 or 0.65, true)
		end
	end
	local hint1 = S.lootCompareOn
		and L("<Shift+Tık: Karşılaştırmayı gizle>", "<Shift+Click: Hide compare>")
		or L("<Shift: Karşılaştır / Bağla | Ctrl: Önizle>", "<Shift: Compare / Link | Ctrl: Preview>")
	local hint2 = L("<Sağ tık: Rezerve / Duyur>", "<Right-click: Reserve / Announce>")
	tip:AddLine(T(hint1), 0.10, 1.00, 0.10, true)
	tip:AddLine(T(hint2), 0.10, 1.00, 0.10, true)
	tip:Show()
	if S.lootCompareOn then
		if not H.showCompareTooltips(tip) then S.lootCompareOn = false end
	else
		H.hideCompareTooltips()
	end
end

function H.makeGuideFilterOrb(parent, key, iconTex, tipTr, tipEn, descTr, descEn, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(31, 31)
	b:RegisterForClicks("LeftButtonUp")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local ico = b:CreateTexture(nil, "ARTWORK")
	ico:SetSize(22, 22)
	ico:SetPoint("CENTER", 0, 0)
	ico:SetTexture(iconTex)
	if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	if b.CreateMaskTexture then
		local mask = b:CreateMaskTexture()
		if mask and mask.SetTexture then
			mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetAllPoints(ico)
			if ico.AddMaskTexture then ico:AddMaskTexture(mask) end
		end
	end
	b._icon = ico

	local border = b:CreateTexture(nil, "OVERLAY", nil, 1)
	border:SetSize(52, 52)
	border:SetPoint("TOPLEFT", 0, 0)
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	b._border = border

	local glow = b:CreateTexture(nil, "OVERLAY", nil, 2)
	glow:SetSize(36, 36)
	glow:SetPoint("CENTER", 0, 0)
	glow:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	glow:SetBlendMode("ADD")
	glow:SetVertexColor(1.0, 0.84, 0.26, 0.95)
	glow:Hide()
	b._glow = glow

	b._filterKey = key
	b._tipTr, b._tipEn, b._descTr, b._descEn = tipTr, tipEn, descTr, descEn
	b:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
		GameTooltip:ClearLines()
		GameTooltip:AddLine(T(L(self._tipTr, self._tipEn)), C_TITLE[1], C_TITLE[2], C_TITLE[3])
		if self._descTr then GameTooltip:AddLine(T(L(self._descTr, self._descEn)), C_PARCH[1], C_PARCH[2], C_PARCH[3], true) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	b:SetScript("OnClick", onClick)
	return b
end

function H.styleGuideFilterOrb(b, active)
	if not b then return end
	b._active = active == true
	if b._glow then b._glow:SetShown(b._active) end
	if b._border then
		if b._active then H.meant(b._border, 1.0, 0.88, 0.38, 1.0)
		else H.themed(b._border, b, 0.76, 0.72, 0.64, 0.88, true) end
	end
	if b._icon then
		if b._icon.SetDesaturated then b._icon:SetDesaturated(false) end
		b._icon:SetVertexColor(b._active and 1 or 0.76, b._active and 1 or 0.74, b._active and 1 or 0.70, 1)
	end
end

function H.getGuideCard(g, i)
	local c = g._cards[i]
	if c then return c end
	c = CreateFrame("Button", nil, g._cardChild, BD)
	c:SetSize(242, 122)
	c:RegisterForClicks("LeftButtonUp")
	if c.SetBackdrop then
		c:SetBackdrop({
			bgFile = DARK_BG, edgeFile = TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		c:SetBackdropColor(0.08, 0.07, 0.06, 0.96)
		H.themed(c, c, C_BRONZE2[1] * 1.5, C_BRONZE2[2] * 1.5, C_BRONZE2[3] * 1.5, 0.95)
	end

	-- Crop cleanly below the "WORLD OF WARCRAFT" LoadingScreen header (v=0.25..0.77) at natural ~2:1 ratio
	local art = c:CreateTexture(nil, "BACKGROUND", nil, 1)
	art:SetPoint("TOPLEFT", 3, -3)
	art:SetPoint("BOTTOMRIGHT", -3, 3)
	if art.SetTexCoord then art:SetTexCoord(0.04, 0.96, 0.25, 0.77) end
	art:SetVertexColor(0.96, 0.96, 0.96, 1.0)
	c._art = art

	-- Feather-soft transparent gradient scrims ONLY behind top title & bottom counters (zero opaque bars or full-card dim!)
	local topBand = c:CreateTexture(nil, "ARTWORK", nil, -2)
	topBand:SetPoint("TOPLEFT", 3, -3)
	topBand:SetPoint("TOPRIGHT", -3, -3)
	topBand:SetHeight(30)
	topBand:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
	setVerticalGradient(topBand, 0.02, 0.02, 0.02, 0.00, 0.02, 0.02, 0.02, 0.72)

	local botBand = c:CreateTexture(nil, "ARTWORK", nil, -2)
	botBand:SetPoint("BOTTOMLEFT", 3, 3)
	botBand:SetPoint("BOTTOMRIGHT", -3, 3)
	botBand:SetHeight(26)
	botBand:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
	setVerticalGradient(botBand, 0.02, 0.02, 0.02, 0.76, 0.02, 0.02, 0.02, 0.00)

	local hl = c:CreateTexture(nil, "OVERLAY", nil, 1)
	hl:SetPoint("TOPLEFT", 3, -3)
	hl:SetPoint("BOTTOMRIGHT", -3, 3)
	if atlasExists("questlog-quest-glow-yellow") and setAtlas(hl, "questlog-quest-glow-yellow", false) then
		hl:SetBlendMode("ADD")
		hl:SetAlpha(0.22)
	else
		hl:SetTexture(QL_HL)
		hl:SetBlendMode("ADD")
		hl:SetVertexColor(1.0, 0.85, 0.36, 0.20)
	end
	hl:Hide()
	c._hl = hl

	local fav = CreateFrame("Button", nil, c)
	fav:SetSize(20, 20)
	fav:SetPoint("TOPRIGHT", c, "TOPRIGHT", -6, -5)
	fav:RegisterForClicks("LeftButtonUp")
	local fIco = fav:CreateTexture(nil, "OVERLAY")
	fIco:SetSize(15, 15)
	fIco:SetPoint("CENTER")
	fIco:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
	fav._icon = fIco
	fav:SetScript("OnEnter", function(self)
		if self._icon then self._icon:SetAlpha(1.0) end
		if GameTooltip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:ClearLines()
			local isF = H.isDungeonFav(c._key)
			GameTooltip:AddLine(T(isF and L("Favorilerden çıkar", "Remove from Favourites") or L("Favorilere ekle", "Add to Favourites")), C_TITLE[1], C_TITLE[2], C_TITLE[3])
			GameTooltip:Show()
		end
	end)
	fav:SetScript("OnLeave", function(self)
		if self._icon then self._icon:SetAlpha(H.isDungeonFav(c._key) and 1.0 or 0.25) end
		if GameTooltip then GameTooltip:Hide() end
	end)
	fav:SetScript("OnClick", function() H.toggleDungeonFav(c._key) end)
	c._favBtn = fav

	local nm = makeText(c, 12, FONT, C_TITLE[1], C_TITLE[2], C_TITLE[3])
	nm:SetPoint("TOPLEFT", c, "TOPLEFT", 9, -7)
	nm:SetPoint("RIGHT", fav, "LEFT", -4, 0)
	nm:SetJustifyH("LEFT")
	if nm.SetWordWrap then nm:SetWordWrap(true) end
	if nm.SetMaxLines then nm:SetMaxLines(2) end
	c._name = nm

	local matchBadge = makeText(c, 10, FONT, 0.56, 0.88, 1.0)
	matchBadge:SetPoint("TOPLEFT", nm, "BOTTOMLEFT", 0, -2)
	matchBadge:SetPoint("TOPRIGHT", c, "TOPRIGHT", -8, -28)
	matchBadge:SetJustifyH("LEFT")
	matchBadge:Hide()
	c._matchBadge = matchBadge

	local lvl = makeText(c, 11, FONT, C_PARCH[1], C_PARCH[2], C_PARCH[3])
	lvl:SetPoint("BOTTOMLEFT", c, "BOTTOMLEFT", 9, 7)
	lvl:SetJustifyH("LEFT")
	c._lvl = lvl

	local meta = makeText(c, 11, FONT, 0.92, 0.88, 0.78)
	meta:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -9, 7)
	meta:SetJustifyH("RIGHT")
	c._meta = meta

	c:SetScript("OnEnter", function(self)
		if self._hl then self._hl:Show() end
		if self._art then self._art:SetVertexColor(1.0, 1.0, 1.0, 1.0) end
		if self.SetBackdropBorderColor then H.meant(self, 1.0, 0.82, 0.28, 1.0) end
		local d = self._dungeon
		if d and GameTooltip then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:ClearLines()
			GameTooltip:AddLine(T(d.name), C_TITLE[1], C_TITLE[2], C_TITLE[3])
			local p = { d.isRaid and L("Baskın", "Raid") or L("Zindan", "Dungeon") }
			if d.minLvl and d.maxLvl then
				local lv = (d.minLvl == d.maxLvl) and tostring(d.minLvl) or (d.minLvl .. "-" .. d.maxLvl)
				p[#p + 1] = L("Sv ", "Lv ") .. lv
			end
			if d.mapID then
				local ez = Core.getMapName(d.mapID)
				if d.nx and d.ny then ez = ez .. " (" .. Util.formatCoords(d.nx, d.ny) .. ")" end
				p[#p + 1] = ez
			end
			GameTooltip:AddLine(T(table.concat(p, "  |  ")), 0.84, 0.80, 0.72)
			local dSum = not d.lootOnly and Core.peekDungeonQuests(d) or nil
			if dSum then
				local dn, rm = dSum.completed or 0, #(dSum.quests or {})
				GameTooltip:AddLine(T(string.format(L("Görevler: %d/%d tamam  (%d kalan)", "Quests: %d/%d done  (%d remaining)"), dn, dn + rm, rm)), 0.72, 0.90, 1.0)
			end
			local bc = Core.getDungeonBossCount(d.key)
			if bc > 0 then GameTooltip:AddLine(T(string.format(L("Boss sayısı: %d", "Bosses: %d"), bc)), 0.92, 0.76, 0.62) end
			GameTooltip:AddLine(T(L("<Sol tık: Zindanı aç>", "<Left-click: Open dungeon>")), 0.10, 1.00, 0.10)
			GameTooltip:Show()
		end
	end)
	c:SetScript("OnLeave", function(self)
		if self._hl then self._hl:Hide() end
		if self._art then self._art:SetVertexColor(0.96, 0.96, 0.96, 1.0) end
		if self.SetBackdropBorderColor then
			if self._highlight then H.meant(self, 0.95, 0.78, 0.28, 0.95)
			else H.themed(self, self, C_BRONZE2[1] * 1.5, C_BRONZE2[2] * 1.5, C_BRONZE2[3] * 1.5, 0.95) end
		end
		if GameTooltip then GameTooltip:Hide() end
	end)
	c:SetScript("OnClick", function(self)
		if not self._key then return end
		g._selectedKey = self._key
		S.guideGalleryOpen = false
		S.guideForcedKey = nil
		S.guideWing = 0
		S.guideAutoTab = true
		g._scroll:SetVerticalScroll(0)
		UI.updateDungeonGuide()
	end)
	g._cards[i] = c
	return c
end

function H.ensureGuideBossPortrait(r)
	if r._bossPic then return r._bossPic end
	local pic = CreateFrame("Frame", nil, r, BD)
	pic:SetSize(26, 26)
	pic:SetPoint("LEFT", r, "LEFT", 5, 0)
	if pic.SetBackdrop then
		pic:SetBackdrop({
			bgFile = DARK_BG, edgeFile = TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 8,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		})
		H.themed(pic, r, C_BRONZE2[1] * 1.6, C_BRONZE2[2] * 1.6, C_BRONZE2[3] * 1.6, 0.95)
	end
	local ico = pic:CreateTexture(nil, "ARTWORK")
	ico:SetSize(20, 20)
	ico:SetPoint("CENTER")
	if pic.CreateMaskTexture then
		local mask = pic:CreateMaskTexture()
		if mask and mask.SetTexture then
			mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetAllPoints(ico)
			if ico.AddMaskTexture then ico:AddMaskTexture(mask) end
			pic._mask = mask
		end
	end
	pic._ico = ico
	r._bossPic = pic
	return pic
end

function H.getGuideRow(g, i)
	local r = g._rightRows[i]
	if r then return r end
	r = CreateFrame("Button", nil, g._child)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	attachSectionChrome(r)

	local hl = r:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(r)
	if atlasExists("questlog-quest-glow-yellow") and setAtlas(hl, "questlog-quest-glow-yellow", false) then
		hl:SetBlendMode("ADD")
	else
		hl:SetTexture(QL_HL)
		hl:SetBlendMode("ADD")
		hl:SetVertexColor(1, 0.85, 0.42, 0.50)
	end
	hl:Hide()
	r._hl = hl

	local edge = r:CreateTexture(nil, "BACKGROUND", nil, 1)
	edge:SetAllPoints(r)
	if not edge:SetTexture(QL_HL) then setAtlas(edge, "questlog-quest-glow-yellow", false) end
	edge:SetBlendMode("ADD")
	edge:SetVertexColor(1.0, 0.82, 0.30, 0.85)
	edge:Hide()
	r._followEdge = edge

	local icon = r:CreateTexture(nil, "ARTWORK")
	icon:SetSize(14, 14)
	r._icon = icon
	local right = makeText(r, 11, FONT, 0.75, 0.70, 0.62)
	right:SetPoint("TOPRIGHT", r, "TOPRIGHT", -4, -4)
	right:SetJustifyH("RIGHT")
	r._right = right
	local name = makeText(r, 12, FONT, C_TITLE[1], C_TITLE[2], C_TITLE[3])
	name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 5, -1)
	name:SetJustifyH("LEFT")
	r._name = name
	local under = makeText(r, 11, FONT, 0.76, 0.72, 0.64)
	under:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
	under:SetJustifyH("LEFT")
	if under.SetSpacing then under:SetSpacing(1) end
	r._sub = under
	H.attachLogArt(r)

	r:SetScript("OnEnter", function(self)
		local it = self._item
		if not it or it.kind == "note" or it.kind == "dungeonSection" then return end
		self._hl:SetAlpha(0.50)
		self._hl:Show()
		if it.kind == "quest" and GameTooltip then
			H.hideLootTooltip()
			H.showQuestTip(self, it)
		elseif it.kind == "lootBoss" and GameTooltip then
			H.hideLootTooltip()
			GameTooltip:SetOwner(self, "ANCHOR_NONE")
			GameTooltip:ClearLines()
			GameTooltip:AddLine(T(it.bossName or ""), C_TITLE[1], C_TITLE[2], C_TITLE[3])
			local meta = {}
			if it.bossKind == "rare" then meta[#meta + 1] = L("Nadir", "Rare")
			elseif it.bossKind == "chest" then meta[#meta + 1] = L("Sandık", "Chest") end
			if it.bossLevel and it.bossLevel > 0 then meta[#meta + 1] = L("Seviye ", "Level ") .. tostring(it.bossLevel) end
			if it.bossWing and it.bossWing ~= "" then meta[#meta + 1] = it.bossWing end
			if #meta > 0 then GameTooltip:AddLine(T(table.concat(meta, "  |  ")), 0.84, 0.80, 0.72) end
			if it.dropCount and it.dropCount > 0 then
				GameTooltip:AddLine(T(string.format(L("%d eşya düşürür", "%d drops"), it.dropCount)), 0.72, 0.88, 1.0)
			end
			GameTooltip:AddLine(T(L("<Sol tık: Eşyaları aç/kapat>", "<Left-click: Expand/collapse drops>")), 0.10, 1.00, 0.10)
			GameTooltip:Show()
			H.placeGuideRowTip(self, GameTooltip)
			H.showTipPortrait(self, it.npcId, "RIGHT")
		elseif it.kind == "lootItem" then
			H.hideTipPortrait()
			H.showLootItemTip(self, it, false)
		end
	end)
	r:SetScript("OnLeave", function(self)
		local menuOpen = W.questCtxMenu and W.questCtxMenu:IsShown() and W.questCtxMenu._anchorRow == self
		if not menuOpen then H.lightTrackerRow(self) end
		H.hideTipPortrait()
		if GameTooltip then GameTooltip:Hide() end
		H.hideLootTooltip()
	end)
	r:SetScript("OnClick", function(self, btn)
		local it = self._item
		if not it then return end
		if it.kind == "dungeonSection" then
			S.guideCollapsed[it.sectionKey] = not (S.guideCollapsed[it.sectionKey] == true)
			UI.updateDungeonGuide()
			return
		end
		if it.kind == "lootBoss" then
			S.guideBossCollapsed[it.bossKey] = not (S.guideBossCollapsed[it.bossKey] == true)
			UI.updateDungeonGuide()
			return
		end
		if it.kind == "lootItem" then
			if btn == "RightButton" then
				H.hideLootTooltip()
				if ns.RunUI and ns.RunUI.openLootMenu then
					ns.RunUI.openLootMenu(self, {
						itemID = it.itemID,
						name = it._name,
						quality = it._q,
						icon = it._icon,
						link = it._link,
						boss = it.bossName,
						dungeonKey = it.dungeonKey or g._selectedKey,
						dungeonName = it.dungeonName,
					})
				end
				return
			end
			if Core.tryLinkItemToChat(it.itemID, it._name, it._q, it._link) then return end
			local shift = (IsShiftKeyDown and IsShiftKeyDown()) or (IsModifiedClick and IsModifiedClick("COMPAREITEMS"))
			if shift then
				local want = not (S.lootCompareOn and S.lootTipRow == self)
				H.showLootItemTip(self, it, want)
				return
			end
			local dress = (IsModifiedClick and IsModifiedClick("DRESSUP")) or (IsControlKeyDown and IsControlKeyDown())
			if dress and type(_G.DressUpItemLink) == "function" then
				pcall(_G.DressUpItemLink, it._link or ("item:" .. tostring(it.itemID)))
			end
			return
		end
		if not it.quest or Core.tryLinkQuestToChat(it.quest.id) then return end
		if btn == "RightButton" then
			H.openQuestContextMenu(self, it)
		elseif it.quest.status ~= "done" then
			it.dungeonKey = g._selectedKey
			H.followQuest(it)
			UI.updateDungeonTracker()
		end
	end)
	g._rightRows[i] = r
	return r
end

-- An item's picture in a frame of its quality's colour, with a short mark on its corner
function H.makeQualityIcon(parent, size)
	local w = CreateFrame("Frame", nil, parent, BD)
	w:SetSize(size, size)
	if w.SetBackdrop then
		w:SetBackdrop({
			bgFile = DARK_BG, edgeFile = TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 8,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		})
		w:SetBackdropColor(0.05, 0.04, 0.04, 0.95)
	end
	local ico = w:CreateTexture(nil, "ARTWORK")
	ico:SetPoint("TOPLEFT", 3, -3)
	ico:SetPoint("BOTTOMRIGHT", -3, 3)
	if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	w._ico = ico
	local badge = makeText(w, 10, FONT, 1, 1, 1, "OUTLINE")
	badge:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", -3, 3)
	w._badge = badge
	return w
end

function H.paintQualityIcon(w, icon, quality, badge)
	local qr = H.LOOT_Q_RGB[quality] or H.LOOT_Q_RGB[1]
	w._ico:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
	if w.SetBackdropBorderColor then w:SetBackdropBorderColor(qr[1], qr[2], qr[3], 0.96) end
	w._badge:SetText(badge or "")
end

-- "Shoulder, Cloth": the slot, and the armour's kind where it matters
function H.lootSlotText(itemID, slot)
	local txt = H.formatLootSlot(slot)
	if txt == "" or slot == "Back" or not (C_Item and C_Item.GetItemInfoInstant) then return txt end
	local okI, _, _, _, _, _, classID, subID = pcall(C_Item.GetItemInfoInstant, itemID)
	local kind = okI and not ns.isSecret(classID) and classID == 4 and num(subID) or nil
	if not kind or kind < 1 or kind > 4 then return txt end
	return txt .. ", " .. L(ns.ARMOR_SUB_LABEL[kind][1], ns.ARMOR_SUB_LABEL[kind][2])
end

-- A boss's name across the whole list, its items under it in cells: two beside each other where there is room
function H.paintDungeonLootRows(g, items, rowW)
	local y = 0
	local cols = rowW >= 600 and 2 or 1
	local cellW = math.floor((rowW - (cols - 1) * 6) / cols)
	local line, lineH = {}, 0
	local function endLine()
		if #line == 0 then return end
		for _, cell in ipairs(line) do cell:SetHeight(lineH) end
		y = y + lineH + 4
		line, lineH = {}, 0
	end
	for i, it in ipairs(items) do
		local r = H.getGuideRow(g, i)
		r._item = it
		if r._followEdge then r._followEdge:Hide() end
		H.hideLogArt(r)
		r._hl:Hide()
		r._sub:SetText("")
		r._sub:Hide()
		if it.focused then H.lightTrackerRow(r) end
		local h
		if it.kind == "lootBoss" then
			endLine()
			if y > 0 then y = y + 3 end
			local bCol = (it.bossKind == "rare") and { 0.48, 0.84, 1.00 } or C_TITLE
			paintSectionChrome(r, true, bCol)
			r._icon:Hide()
			local pic = H.ensureGuideBossPortrait(r)
			pic:Show()
			if pic.SetBackdropBorderColor then
				if it.bossKind == "rare" then H.meant(pic, 0.58, 0.86, 1.0, 0.95)
				else H.themed(pic, r, C_BRONZE2[1] * 1.6, C_BRONZE2[2] * 1.6, C_BRONZE2[3] * 1.6, 0.95) end
			end
			local usedPortrait = H.setBossAvatarTexture(pic._ico, it.displayId, it.bossKind, pic._mask)
			pic._ico:SetSize(usedPortrait and 20 or 16, usedPortrait and 20 or 16)
			pic._ico:Show()
			r._right:ClearAllPoints()
			r._right:SetPoint("RIGHT", r, "RIGHT", -6, 0)
			r._right:SetWidth(22)
			r._right:SetText(it.collapsed and "[+]" or "[-]")
			r._right:SetTextColor(bCol[1], bCol[2], bCol[3])
			r._name:ClearAllPoints()
			r._name:SetPoint("LEFT", pic, "RIGHT", 7, 0)
			if r._name.SetWordWrap then r._name:SetWordWrap(false) end
			r._name:SetWidth(rowW - 64)
			r._name:SetText(it.display)
			r._name:SetTextColor(C_TITLE[1], C_TITLE[2], C_TITLE[3])
			h = 30
		else
			paintSectionChrome(r, false)
			if r._bossPic then r._bossPic:Hide() end
			local name, q, ilvl, slot, icon, link, isFo, seenDrops = Core.getItemDisplayInfo(it.tuple)
			it._name, it._q, it._ilvl, it._slot, it._icon, it._link, it._seenDrops = name, q, ilvl, slot, icon, link, seenDrops
			if #line == cols then endLine() end
			setHorizontalGradient(r._secBg, 0.20, 0.17, 0.13, 0.55, 0.12, 0.10, 0.08, 0.22)
			r._secBg:Show()
			r._icon:Hide()
			r._pic = r._pic or H.makeQualityIcon(r, 34)
			r._pic:ClearAllPoints()
			r._pic:SetPoint("LEFT", r, "LEFT", 4, 0)
			H.paintQualityIcon(r._pic, icon, q)
			r._pic:Show()
			r._right:SetText("")
			r._right:SetWidth(1)
			local textW = cellW - 54
			local meta = H.lootSlotText(it.itemID, slot)
			if ilvl > 0 then meta = meta .. (meta ~= "" and "  |  " or "") .. "iLv " .. tostring(ilvl) end
			r._sub:SetWidth(textW)
			r._sub:SetText(T(meta))
			r._sub:Show()
			r._name:ClearAllPoints()
			if r._name.SetWordWrap then r._name:SetWordWrap(true) end
			r._name:SetWidth(textW)
			local disp = T(name)
			if ns.RunTracker and ns.RunTracker.isItemReserved and it.itemID then
				local isRes, resRec = ns.RunTracker.isItemReserved(it.itemID, false)
				if isRes then
					local active = not resRec or resRec.enabled ~= false
					disp = (active and "|cffffd700[HR]|r " or "|cff888888[HR]|r ") .. disp
				end
			end
			if Core.isItemFav and it.itemID and Core.isItemFav(it.itemID) then
				disp = "|cffffd700*|r " .. disp
			end
			if isFo then disp = disp .. " |cff55d6ff[" .. T(L("Yeni", "New")) .. "]|r" end
			local bis = ns.Bis and it.itemID and ns.Bis.rowTag(it.itemID)
			if bis then disp = bis .. " " .. disp end
			r._name:SetText(disp)
			local qr = H.LOOT_Q_RGB[q] or H.LOOT_Q_RGB[1]
			r._name:SetTextColor(qr[1], qr[2], qr[3])
			local nameH, subH = math.max(12, num(r._name:GetStringHeight()) or 12), math.max(11, num(r._sub:GetStringHeight()) or 11)
			h = math.max(40, math.ceil(nameH + subH) + 12)
			r._name:SetPoint("TOPLEFT", r, "TOPLEFT", 46, -math.floor((h - nameH - subH - 2) / 2))
		end
		it._y = y
		r:ClearAllPoints()
		if it.kind == "lootBoss" then
			r:SetPoint("TOPLEFT", g._child, "TOPLEFT", 0, -y)
			r:SetSize(rowW, h)
			y = y + h + 4
		else
			r:SetPoint("TOPLEFT", g._child, "TOPLEFT", #line * (cellW + 6), -y)
			r:SetSize(cellW, h)
			line[#line + 1] = r
			lineH = math.max(lineH, h)
		end
		r:Show()
	end
	endLine()
	for i = #items + 1, #g._rightRows do
		local pr = g._rightRows[i]
		pr._item = nil
		if pr._bossPic then pr._bossPic:Hide() end
		pr:Hide()
	end
	return y
end

-- Brings the row a click on another page asked for into view, with its boss's name above it where both have room
function H.scrollToFocus(g, items, height)
	local focus, bossY, y = S.lootFocus, nil, nil
	for _, it in ipairs(items) do
		if it.kind == "lootBoss" then bossY = it._y end
		if it.focused then y = it._y; break end
	end
	if not y then return end
	local function go()
		if S.lootFocus ~= focus then return end
		local view = num(g._scroll:GetHeight()) or 0
		if view < 40 or view > 600 then view = 340 end
		local top = (bossY and y + 44 - bossY <= view) and bossY or (y - view / 2)
		g._scroll:SetVerticalScroll(math.max(0, math.min(top, height - view)))
		g._syncBar()
	end
	go()
	if C_Timer and C_Timer.After then C_Timer.After(0, go) end -- again when a window that was closed has its size
end

function H.hasDungeonLoot()
	return Core.getLootTable() ~= nil
end

function H.showLootTabs(g)
	local on = H.hasDungeonLoot()
	g._modeTabs.loot:SetShown(on)
	g._modeTabs.trash:SetShown(on)
	return on
end

function H.guideSearchHint()
	return T(H.hasDungeonLoot() and L("Zindan, görev, boss, eşya ara...", "Search dungeon, quest, boss, item...")
		or L("Zindan ya da görev ara...", "Search dungeon or quest..."))
end

function H.buildDungeonGuide()
	local G = H.GUIDE
	local g = CreateFrame("Frame", "DungeonBookForeverFrame", UIParent, BD)
	g:SetSize(G.w, G.h)
	g:SetFrameStrata("DIALOG")
	g:SetFrameLevel(20) -- over the game's countdown bar (TimerTracker: same layer, level 2), which hid the title; its popups raise themselves
	g:SetClampedToScreen(true)
	g:SetMovable(true)
	g:EnableMouse(true)
	g:RegisterForDrag("LeftButton")
	styleCamelotWindow(g)
	if g._borderFrame then g._borderFrame:SetFrameLevel((g:GetFrameLevel() or 10) + 8) end
	g:SetScript("OnDragStart", function(self) self:StartMoving() end)
	g:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		if self.SetUserPlaced then self:SetUserPlaced(false) end
		if ns.db then
			local p, _, rp, x, y = self:GetPoint()
			ns.db.dungeonGuidePoint = { p, rp, x, y }
		end
	end)
	local function syncCompanion()
		local shown = g:IsShown() == true
		if not shown then
			H.hideLootTooltip()
			H.hideTipPortrait()
			if W.questCtxMenu and W.questCtxMenu:IsShown() then H.closeQuestContextMenu() end
		end
		local nav = Core.getNavAPI()
		if nav and type(nav.onDungeonBookToggle) == "function" then
			pcall(nav.onDungeonBookToggle, shown)
		end
	end
	if UISpecialFrames and tinsert then tinsert(UISpecialFrames, "DungeonBookForeverFrame") end

	-- Header: Search Box (left) + Centered Book Title + Close Button (right)
	local sb = CreateFrame("EditBox", nil, g)
	sb:SetPoint("TOPLEFT", g, "TOPLEFT", 14, -7)
	sb:SetSize(232, 20)
	sb:SetAutoFocus(false)
	sb:SetFont(H.getUiFont(), 11, "")
	sb:SetTextColor(0.95, 0.92, 0.84)
	if sb.SetTextInsets then sb:SetTextInsets(6, 18, 0, 0) end
	local sL = sb:CreateTexture(nil, "BACKGROUND")
	local sM = sb:CreateTexture(nil, "BACKGROUND")
	local sR = sb:CreateTexture(nil, "BACKGROUND")
	if atlasExists("common-search-border-left") and atlasExists("common-search-border-middle") and atlasExists("common-search-border-right") then
		sL:SetSize(8, 20); sL:SetPoint("LEFT", sb, "LEFT", 0, 0); setAtlas(sL, "common-search-border-left", false)
		sR:SetSize(8, 20); sR:SetPoint("RIGHT", sb, "RIGHT", 0, 0); setAtlas(sR, "common-search-border-right", false)
		sM:SetPoint("TOPLEFT", sL, "TOPRIGHT", 0, 0); sM:SetPoint("BOTTOMRIGHT", sR, "BOTTOMLEFT", 0, 0); setAtlas(sM, "common-search-border-middle", false)
	else
		sM:SetAllPoints(sb); sM:SetTexture("Interface\\ChatFrame\\ChatFrameBackground"); sM:SetVertexColor(0.06, 0.05, 0.04, 0.85)
	end
	local sPh = makeText(sb, 10, FONT, 0.56, 0.52, 0.46)
	sPh:SetPoint("LEFT", sb, "LEFT", 7, 0)
	sPh:SetText(H.guideSearchHint())
	sb._placeholder = sPh
	sb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	sb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	sb:SetScript("OnTextChanged", function(self)
		local txt = self:GetText() or ""
		sPh:SetShown(txt == "")
		if S.suppressSearch then return end
		S.guideQuery = txt:lower():match("^%s*(.-)%s*$") or ""
		S.guideAutoTab = true
		if S.guideQuery ~= "" and (not ns.db or ns.db.dungeonGuideView ~= "list") then S.guideGalleryOpen = true end
		UI.updateDungeonGuide()
	end)
	g._searchBox = sb

	local hTitle = makeText(g, 14, FONT, C_TITLE[1], C_TITLE[2], C_TITLE[3])
	hTitle:SetPoint("TOP", g, "TOP", 10, -10)
	hTitle:SetText(T(L("Zindan Kitabı", "Dungeon Book")))
	g._hTitle = hTitle
	local hIcon = g:CreateTexture(nil, "ARTWORK")
	hIcon:SetSize(20, 20)
	hIcon:SetPoint("RIGHT", hTitle, "LEFT", -6, 0)
	hIcon:SetTexture(ns.LOGO)

	local close = H.makeRedButton(g, H.RED_BUTTON.close, function() g:Hide() end)
	close:SetPoint("TOPRIGHT", g, "TOPRIGHT", -5, -6)
	g._close = close
	makeQuestLogDivider(g, -G.head)

	-- Iconic Round Category Filter Bar + Show low-level + Cards/List View toggle
	local iconBar = CreateFrame("Frame", nil, g)
	iconBar:SetPoint("TOPLEFT", g, "TOPLEFT", 12, -(G.head + 2))
	iconBar:SetPoint("TOPRIGHT", g, "TOPRIGHT", -12, -(G.head + 2))
	iconBar:SetHeight(G.iconBar)
	g._iconBar = iconBar

	local function setGuideFilter(key)
		S.guideFilter = key
		if not ns.db or ns.db.dungeonGuideView ~= "list" then S.guideGalleryOpen = true end
		if g._cardScroll and g._cardScroll.SetVerticalScroll then g._cardScroll:SetVerticalScroll(0) end
		UI.updateDungeonGuide()
	end
	local orbAll = H.makeGuideFilterOrb(iconBar, "all", "Interface\\Icons\\INV_Misc_Map_01",
		"Tümü", "All", "Tüm zindan ve baskınları göster.", "Show all dungeons and raids.",
		function() setGuideFilter("all") end)
	local orbDung = H.makeGuideFilterOrb(iconBar, "dungeon", "Interface\\Icons\\INV_Misc_Key_14",
		"Zindanlar", "Dungeons", "Yalnızca 5 kişilik zindanları göster.", "Show 5-player dungeons only.",
		function() setGuideFilter("dungeon") end)
	local orbRaid = H.makeGuideFilterOrb(iconBar, "raid", "Interface\\Icons\\INV_Misc_Head_Dragon_01",
		"Baskınlar", "Raids", "Yalnızca baskınları göster.", "Show raids only.",
		function() setGuideFilter("raid") end)
	local orbQuests = H.makeGuideFilterOrb(iconBar, "quests", "Interface\\Icons\\INV_Misc_Note_01",
		"Görevi Olanlar", "With Quests", "Tamamlanmamış görevi olan zindanları göster.", "Show dungeons with unfinished quests.",
		function() setGuideFilter("quests") end)
	local orbFav = H.makeGuideFilterOrb(iconBar, "fav", "Interface\\Icons\\INV_Misc_Gem_Topaz_01",
		"Favoriler", "Favourites", "Yıldızladığın favori zindanları ve eşyaları göster.", "Show your starred favourite dungeons and items.",
		function() setGuideFilter("fav") end)
	local orbTiers = H.makeGuideFilterOrb(iconBar, "tiers", "Interface\\Icons\\INV_Helmet_24",
		"Tier Setleri", "Tier Sets", "Sınıf Tier 0, Tier 0.5 (+ 29 görev zinciri) ve Tier 1 setleri.", "Class Tier 0, Tier 0.5 (+ 29-quest chain) and Tier 1 sets.",
		function() setGuideFilter("tiers") end)
	local orbReals = H.makeGuideFilterOrb(iconBar, "reals", 133799,
		"Undermine Real", "Undermine Reals", "Tarnished Undermine Real satıcısı (Booty Bay) ve günlük boss takibi.", "Tarnished Undermine Real Booty Bay vendor and daily boss tracker.",
		function() setGuideFilter("reals") end)
	local orbBis = H.makeGuideFilterOrb(iconBar, "bis", "Interface\\Icons\\INV_Sword_39",
		"En İyi Eşyalar (BiS)", "Best Items (BiS)", "Sınıfın ve uzmanlığın için her yuvanın en iyi eşyaları ve nereden düştükleri.",
		"The best items for your class and spec, slot by slot, and where they drop.",
		function() setGuideFilter("bis") end)
	local orbRuns = H.makeGuideFilterOrb(iconBar, "runs", "Interface\\Icons\\INV_Misc_PocketWatch_01",
		"Tur Geçmişi", "Run History", "Tamamlanan zindan turları, süre, gold, XP ve loot zarları.", "Past dungeon runs with timer, gold, XP and loot rolls.",
		function() setGuideFilter("runs") end)
	local orbNinja = H.makeGuideFilterOrb(iconBar, "ninja", "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01",
		"Kara Liste", "Ninja Blacklist", "İşaretlediğin ninja oyuncular, kanıtlar ve hızlı ifşa/susturma.", "Personal ninja blacklist, roll proofs and quick actions.",
		function() setGuideFilter("ninja") end)
	local orbReserve = H.makeGuideFilterOrb(iconBar, "reserve", "Interface\\Icons\\INV_Crown_01",
		"Rezerve & Kural", "Reserves & Rules", "Eşya rezerve (HR), fısıltı şablonları ve parti/baskın ganimet kuralları.", "Item reserves (HR), whisper templates, and party/raid loot rules.",
		function() setGuideFilter("reserve") end)
	-- WoW Forever has one button more; closer together, the title after them still has its room
	local gap = ns.isForever and 2 or 5
	orbAll:SetPoint("LEFT", iconBar, "LEFT", 4, 0)
	orbDung:SetPoint("LEFT", orbAll, "RIGHT", gap, 0)
	orbRaid:SetPoint("LEFT", orbDung, "RIGHT", gap, 0)
	orbTiers:SetPoint("LEFT", orbRaid, "RIGHT", gap, 0)
	orbBis:SetPoint("LEFT", orbTiers, "RIGHT", gap, 0)
	if ns.isForever then
		orbReals:SetPoint("LEFT", orbBis, "RIGHT", gap, 0)
		orbQuests:SetPoint("LEFT", orbReals, "RIGHT", gap, 0)
		orbReals:Show()
	else
		orbReals:Hide()
		orbQuests:SetPoint("LEFT", orbBis, "RIGHT", gap, 0)
	end
	orbFav:SetPoint("LEFT", orbQuests, "RIGHT", gap, 0)
	orbRuns:SetPoint("LEFT", orbFav, "RIGHT", gap + 5, 0)
	orbNinja:SetPoint("LEFT", orbRuns, "RIGHT", gap, 0)
	orbReserve:SetPoint("LEFT", orbNinja, "RIGHT", gap, 0)
	g._tabs = {
		all = orbAll, dungeon = orbDung, raid = orbRaid, tiers = orbTiers, bis = orbBis, reals = orbReals,
		quests = orbQuests, fav = orbFav, runs = orbRuns, ninja = orbNinja, reserve = orbReserve,
	}

	local filterLbl = makeText(iconBar, 12, FONT, C_TITLE[1], C_TITLE[2], C_TITLE[3])
	filterLbl:SetPoint("LEFT", orbReserve, "RIGHT", 10, 0)
	filterLbl:SetJustifyH("LEFT")
	g._filterLabel = filterLbl

	local favItemsBtn = makeCamelotButton(iconBar, 126, 22, L("Favori Eşyalar", "Favourite Items"), function()
		S.guideFilter = "favItems"
		UI.updateDungeonGuide()
	end)
	favItemsBtn:SetPoint("RIGHT", iconBar, "RIGHT", -104, 0)
	favItemsBtn:Hide()
	g._favItemsBtn = favItemsBtn

	local viewBtn = makeCamelotButton(iconBar, 96, 22, L("Liste", "List View"), function()
		if not ns.db then return end
		local nextV = (ns.db.dungeonGuideView == "list") and "cards" or "list"
		ns.db.dungeonGuideView = nextV
		if nextV == "cards" then S.guideGalleryOpen = true end
		UI.updateDungeonGuide()
	end)
	viewBtn:SetPoint("RIGHT", iconBar, "RIGHT", -2, 0)
	g._viewBtn = viewBtn

	local lowChk = makeCamelotCheck(iconBar, L("Düşük seviyeleri göster", "Show low-level"), function(self)
		if not ns.db then return end
		ns.db.dungeonGuideShowLow = self:GetChecked() and true or false
		S.guideForcedKey = nil
		UI.updateDungeonGuide()
	end)
	lowChk:SetSize(15, 15)
	lowChk:SetPoint("RIGHT", viewBtn, "LEFT", -168, 0)
	if lowChk.SetHitRectInsets then lowChk:SetHitRectInsets(0, -155, -2, -2) end
	g._showLowChk = lowChk

	local bodyTopY = -(G.head + G.iconBar + 4)
	makeQuestLogDivider(g, bodyTopY + 2)

	-- Extra Pane (Run History & Ninja Blacklist managed by RunUI.lua)
	local extraPane = CreateFrame("Frame", nil, g, BD)
	extraPane:SetPoint("TOPLEFT", g, "TOPLEFT", 12, bodyTopY - 2)
	extraPane:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", -12, 12)
	local ebg = extraPane:CreateTexture(nil, "BACKGROUND")
	ebg:SetAllPoints(extraPane)
	if not (atlasExists("QuestLog-main-background") and setAtlas(ebg, "QuestLog-main-background", false)) then
		ebg:SetTexture(DARK_BG)
		ebg:SetVertexColor(0.85, 0.80, 0.72, 0.90)
	end
	extraPane:Hide()
	g._extraPane = extraPane

	-- Endgame Pane (Tier Sets, Undermine Reals & Favourite Items Wishlist managed by EndgameUI.lua)
	local endgamePane = CreateFrame("Frame", nil, g, BD)
	endgamePane:SetPoint("TOPLEFT", g, "TOPLEFT", 12, bodyTopY - 2)
	endgamePane:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", -12, 12)
	local endBg = endgamePane:CreateTexture(nil, "BACKGROUND")
	endBg:SetAllPoints(endgamePane)
	if not (atlasExists("QuestLog-main-background") and setAtlas(endBg, "QuestLog-main-background", false)) then
		endBg:SetTexture(DARK_BG)
		endBg:SetVertexColor(0.85, 0.80, 0.72, 0.90)
	end
	endgamePane:Hide()
	g._endgamePane = endgamePane

	-- Gallery Pane (3-column Visual Dungeon Cards Grid)
	local galleryPane = CreateFrame("Frame", nil, g, BD)
	galleryPane:SetPoint("TOPLEFT", g, "TOPLEFT", 12, bodyTopY - 2)
	galleryPane:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", -12, 12)
	local gbg = galleryPane:CreateTexture(nil, "BACKGROUND")
	gbg:SetAllPoints(galleryPane)
	if not (atlasExists("QuestLog-main-background") and setAtlas(gbg, "QuestLog-main-background", false)) then
		gbg:SetTexture(DARK_BG)
		gbg:SetVertexColor(0.85, 0.80, 0.72, 0.90)
	end
	local cScroll = CreateFrame("ScrollFrame", nil, galleryPane)
	cScroll:SetPoint("TOPLEFT", galleryPane, "TOPLEFT", 6, -6)
	cScroll:SetPoint("BOTTOMRIGHT", galleryPane, "BOTTOMRIGHT", -18, 6)
	local cChild = CreateFrame("Frame", nil, cScroll)
	cChild:SetSize(G.w - 48, 200)
	cScroll:SetScrollChild(cChild)
	g._galleryPane, g._cardScroll, g._cardChild = galleryPane, cScroll, cChild
	g._cardBar, g._syncCardBar = attachNativeScrollBar(cScroll, galleryPane)
	if g._cardBar then
		g._cardBar:ClearAllPoints()
		g._cardBar:SetPoint("TOPLEFT", cScroll, "TOPRIGHT", 1, -2)
		g._cardBar:SetPoint("BOTTOMLEFT", cScroll, "BOTTOMRIGHT", 1, 2)
	end
	local cEmpty = makeText(cChild, 12, FONT, C_PARCH[1], C_PARCH[2], C_PARCH[3])
	cEmpty:SetPoint("TOPLEFT", cChild, "TOPLEFT", 12, -16)
	cEmpty:SetWidth(G.w - 84)
	cEmpty:SetJustifyH("LEFT")
	cEmpty:Hide()
	g._cardEmpty = cEmpty
	g._cards = {}

	-- Left Pane (2-Pane List mode)
	local leftPane = CreateFrame("Frame", nil, g, BD)
	leftPane:SetPoint("TOPLEFT", g, "TOPLEFT", 12, bodyTopY - 2)
	leftPane:SetPoint("BOTTOMLEFT", g, "BOTTOMLEFT", 12, 12)
	leftPane:SetWidth(G.leftW)
	local lbg = leftPane:CreateTexture(nil, "BACKGROUND")
	lbg:SetAllPoints(leftPane)
	if not (atlasExists("QuestLog-main-background") and setAtlas(lbg, "QuestLog-main-background", false)) then
		lbg:SetTexture(DARK_BG)
		lbg:SetVertexColor(0.85, 0.80, 0.72, 0.90)
	end
	g._leftPane = leftPane

	local lScroll = CreateFrame("ScrollFrame", nil, leftPane)
	lScroll:SetPoint("TOPLEFT", leftPane, "TOPLEFT", 4, -6)
	lScroll:SetPoint("BOTTOMRIGHT", leftPane, "BOTTOMRIGHT", -16, 4)
	local lChild = CreateFrame("Frame", nil, lScroll)
	lChild:SetSize(G.leftW - 20, 200)
	lScroll:SetScrollChild(lChild)
	g._leftScroll, g._leftChild = lScroll, lChild
	g._leftBar, g._syncLeftBar = attachNativeScrollBar(lScroll, leftPane)
	if g._leftBar then
		g._leftBar:ClearAllPoints()
		g._leftBar:SetPoint("TOPLEFT", lScroll, "TOPRIGHT", 1, -2)
		g._leftBar:SetPoint("BOTTOMLEFT", lScroll, "BOTTOMRIGHT", 1, 2)
	end
	g._leftRows = {}

	-- Right Pane (Detail View)
	local rightPane = CreateFrame("Frame", nil, g, BD)
	rightPane:SetPoint("TOPLEFT", leftPane, "TOPRIGHT", 8, 0)
	rightPane:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", -12, 12)
	local rbg = rightPane:CreateTexture(nil, "BACKGROUND")
	rbg:SetAllPoints(rightPane)
	if not (atlasExists("QuestLog-main-background") and setAtlas(rbg, "QuestLog-main-background", false)) then
		rbg:SetTexture(DARK_BG)
		rbg:SetVertexColor(0.85, 0.80, 0.72, 0.90)
	end
	g._rightPane = rightPane

	local banner = CreateFrame("Frame", nil, rightPane)
	banner:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 4, -4)
	banner:SetPoint("TOPRIGHT", rightPane, "TOPRIGHT", -4, -4)
	banner:SetHeight(G.banner)
	local bArt = banner:CreateTexture(nil, "BACKGROUND", nil, 1)
	bArt:SetAllPoints(banner)
	if bArt.SetTexCoord then bArt:SetTexCoord(0.04, 0.96, 0.26, 0.60) end
	g._bannerArt = bArt
	local bShade = banner:CreateTexture(nil, "BACKGROUND", nil, 2)
	bShade:SetAllPoints(banner)
	bShade:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
	setVerticalGradient(bShade, 0.04, 0.03, 0.02, 0.38, 0.04, 0.03, 0.02, 0.54)
	g._banner = banner

	local backBtn = makeCamelotButton(banner, 98, 20, L("< Zindanlar", "< Dungeons"), function()
		S.guideGalleryOpen = true
		if S.lootFocus and S.lootFocus.from then S.guideFilter = S.lootFocus.from end -- back to the page the click was on
		S.lootFocus = nil
		UI.updateDungeonGuide()
	end)
	backBtn:SetPoint("TOPLEFT", banner, "TOPLEFT", 8, -7)
	g._backBtn = backBtn

	local dIcon = banner:CreateTexture(nil, "ARTWORK")
	dIcon:SetSize(20, 20)
	dIcon:SetPoint("LEFT", backBtn, "RIGHT", 8, 0)
	g._dIcon = dIcon

	local favBtn = CreateFrame("Button", nil, banner)
	favBtn:SetSize(20, 20)
	favBtn:SetPoint("TOPRIGHT", banner, "TOPRIGHT", -6, -7)
	favBtn:RegisterForClicks("LeftButtonUp")
	local bfIco = favBtn:CreateTexture(nil, "OVERLAY")
	bfIco:SetSize(16, 16)
	bfIco:SetPoint("CENTER")
	bfIco:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
	favBtn._icon = bfIco
	favBtn:SetScript("OnEnter", function(self)
		if self._icon then self._icon:SetAlpha(1.0) end
		if GameTooltip and g._selectedKey then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:ClearLines()
			local isF = H.isDungeonFav(g._selectedKey)
			GameTooltip:AddLine(T(isF and L("Favorilerden çıkar", "Remove from Favourites") or L("Favorilere ekle", "Add to Favourites")), C_TITLE[1], C_TITLE[2], C_TITLE[3])
			GameTooltip:Show()
		end
	end)
	favBtn:SetScript("OnLeave", function(self)
		if self._icon then self._icon:SetAlpha(H.isDungeonFav(g._selectedKey) and 1.0 or 0.25) end
		if GameTooltip then GameTooltip:Hide() end
	end)
	favBtn:SetScript("OnClick", function() if g._selectedKey then H.toggleDungeonFav(g._selectedKey) end end)
	g._favBtn = favBtn

	local dMeta = makeText(banner, 11, FONT, 0.84, 0.88, 0.96)
	dMeta:SetPoint("RIGHT", favBtn, "LEFT", -6, 0)
	dMeta:SetJustifyH("RIGHT")
	g._dMeta = dMeta

	local dTitle = makeText(banner, 14, FONT, C_TITLE[1], C_TITLE[2], C_TITLE[3])
	dTitle:SetPoint("LEFT", dIcon, "RIGHT", 7, 0)
	dTitle:SetPoint("RIGHT", dMeta, "LEFT", -8, 0)
	dTitle:SetJustifyH("LEFT")
	if dTitle.SetWordWrap then dTitle:SetWordWrap(false) end
	g._dTitle = dTitle

	local gProg = H.makeNativeProgressBar(banner, 14)
	gProg:SetPoint("TOPLEFT", banner, "TOPLEFT", 8, -34)
	gProg:SetPoint("TOPRIGHT", banner, "TOPRIGHT", -8, -34)
	g._progBar = gProg

	local bTrack = makeCamelotButton(banner, 146, 22, L("Ekranda Takip Et", "Track on Screen"), function()
		if not g._selectedKey or not g._sum then return end
		local on = H.getTrackedKey() == g._selectedKey
		H.trackDungeon(not on and g._selectedKey or nil)
	end)
	bTrack:SetPoint("TOPLEFT", banner, "TOPLEFT", 8, -56)
	g._trackBtn = bTrack

	local bEnt = makeCamelotButton(banner, 132, 22, L("Girişe Git", "Entrance Arrow"), function()
		local d = g._dungeon
		if d and d.mapID and d.nx and d.ny then
			S.follow = nil
			S.dungeonTour = false
			Core.setWaypoint(d.mapID, d.nx, d.ny, d.name, {
				title = d.name,
				sub = d.isRaid and L("Baskın Girişi", "Raid Entrance") or L("Zindan Girişi", "Dungeon Entrance"),
				kind = d.isRaid and "raid" or "dungeon",
			})
			if not Core.hasNavigator() and not (InCombatLockdown and InCombatLockdown()) then
				if g:IsShown() then g:Hide() end
				Core.showMap(d.mapID, true)
			end
		end
	end)
	bEnt:SetPoint("LEFT", bTrack, "RIGHT", 8, 0)
	g._entranceBtn = bEnt

	local bTour = makeCamelotButton(banner, 160, 22, L("Sıradaki Adım (Tur)", "Next Step (Tour)"), function()
		if g._dungeon and g._sum then
			if H.getTrackedKey() ~= g._dungeon.key then H.trackDungeon(g._dungeon.key) end
			H.runNextDungeonStep(g._dungeon, g._sum)
		end
	end)
	bTour:SetPoint("LEFT", bEnt, "RIGHT", 8, 0)
	g._tourBtn = bTour

	makeQuestLogDivider(rightPane, -(G.banner + 5))

	-- Mode Tabs: Quests | Bosses & Loot | Trash Drops
	local modeY = -(G.banner + 8)
	local mQuests = makeNativeTextTab(rightPane, L("Görevler", "Quests"), 11, function()
		S.guideTab = "quests"; S.guideAutoTab = false; g._scroll:SetVerticalScroll(0); UI.updateDungeonGuide()
	end)
	local mLoot = makeNativeTextTab(rightPane, L("Boss & Eşya", "Bosses & Loot"), 11, function()
		S.guideTab = "loot"; S.guideAutoTab = false; g._scroll:SetVerticalScroll(0); UI.updateDungeonGuide()
	end)
	local mTrash = makeNativeTextTab(rightPane, L("Diğer Ganimet", "Trash Drops"), 11, function()
		S.guideTab = "trash"; S.guideAutoTab = false; g._scroll:SetVerticalScroll(0); UI.updateDungeonGuide()
	end)
	mQuests:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 8, modeY); mQuests:SetWidth(134)
	mLoot:SetPoint("LEFT", mQuests, "RIGHT", 6, 0); mLoot:SetWidth(174)
	mTrash:SetPoint("LEFT", mLoot, "RIGHT", 6, 0); mTrash:SetWidth(144)
	g._modeTabs = { quests = mQuests, loot = mLoot, trash = mTrash }

	local subDivY = -(G.banner + G.modeBar + 8)
	makeQuestLogDivider(rightPane, subDivY)

	local qSub = CreateFrame("Frame", nil, rightPane)
	qSub:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 6, subDivY - 2)
	qSub:SetPoint("TOPRIGHT", rightPane, "TOPRIGHT", -6, subDivY - 2)
	qSub:SetHeight(G.subBar)
	local gDoneChk = makeCamelotCheck(qSub, L("Tamamlananları göster", "Show completed"), function(self)
		if not ns.db then return end
		ns.db.dungeonTrackerShowDone = self:GetChecked() and true or false
		if W.dungeonTracker and W.dungeonTracker:IsShown() then UI.updateDungeonTracker() else UI.updateDungeonGuide() end
	end)
	gDoneChk:SetSize(15, 15)
	gDoneChk:SetPoint("LEFT", qSub, "LEFT", 4, 0)
	if gDoneChk.SetHitRectInsets then gDoneChk:SetHitRectInsets(0, -150, -2, -2) end
	g._doneChk = gDoneChk

	local gRewChk = makeCamelotCheck(qSub, L("Ödülleri göster", "Show rewards"), function(self)
		if not ns.db then return end
		ns.db.dungeonTrackerShowRewards = self:GetChecked() and true or false
		if W.dungeonTracker and W.dungeonTracker:IsShown() then UI.updateDungeonTracker() else UI.updateDungeonGuide() end
	end)
	gRewChk:SetSize(15, 15)
	gRewChk:SetPoint("LEFT", qSub, "LEFT", 214, 0)
	if gRewChk.SetHitRectInsets then gRewChk:SetHitRectInsets(0, -120, -2, -2) end
	g._rewChk = gRewChk
	g._questSub = qSub

	local lSub = CreateFrame("Frame", nil, rightPane)
	lSub:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 6, subDivY - 2)
	lSub:SetPoint("TOPRIGHT", rightPane, "TOPRIGHT", -6, subDivY - 2)
	lSub:SetHeight(G.subBar)
	local lSumTxt = makeText(lSub, 10, FONT, 0.78, 0.74, 0.66)
	lSumTxt:SetPoint("LEFT", lSub, "LEFT", 6, 0)
	lSumTxt:SetPoint("RIGHT", lSub, "RIGHT", -136, 0)
	lSumTxt:SetJustifyH("LEFT")
	if lSumTxt.SetWordWrap then lSumTxt:SetWordWrap(false) end
	g._lootSummary = lSumTxt
	local lootOnlyChk = makeCamelotCheck(lSub, L("Sadece benim için", "Only for me"), function(self)
		if ns.db then ns.db.lootOnlyForMe = self:GetChecked() and true or false end
		UI.updateDungeonGuide()
	end)
	lootOnlyChk:SetSize(15, 15)
	lootOnlyChk:SetPoint("RIGHT", lSub, "RIGHT", -114, 0)
	if lootOnlyChk.SetHitRectInsets then lootOnlyChk:SetHitRectInsets(0, -110, -2, -2) end
	g._lootOnlyChk = lootOnlyChk
	g._wingBtns = {}
	lSub:Hide()
	g._lootSub = lSub

	local listTopY = -(G.banner + G.modeBar + G.subBar + 11)
	makeQuestLogDivider(rightPane, listTopY + 2)

	local rScroll = CreateFrame("ScrollFrame", nil, rightPane)
	rScroll:SetPoint("TOPLEFT", rightPane, "TOPLEFT", 6, listTopY - 2)
	rScroll:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", -18, G.foot + 8)
	local rChild = CreateFrame("Frame", nil, rScroll)
	rChild:SetSize(G.w - G.leftW - 60, 200)
	rScroll:SetScrollChild(rChild)
	g._scroll, g._child = rScroll, rChild
	g._bar, g._syncBar = attachNativeScrollBar(rScroll, rightPane)
	if g._bar then
		g._bar:ClearAllPoints()
		g._bar:SetPoint("TOPLEFT", rScroll, "TOPRIGHT", 1, -2)
		g._bar:SetPoint("BOTTOMLEFT", rScroll, "BOTTOMRIGHT", 1, 2)
	end

	local gEmpty = makeText(rChild, 11, FONT, C_PARCH[1], C_PARCH[2], C_PARCH[3])
	gEmpty:SetPoint("TOPLEFT", rChild, "TOPLEFT", 8, -8)
	gEmpty:SetWidth(G.w - G.leftW - 76)
	gEmpty:SetJustifyH("LEFT")
	g._empty = gEmpty

	local gFooter = CreateFrame("Frame", nil, rightPane)
	gFooter:SetPoint("BOTTOMLEFT", rightPane, "BOTTOMLEFT", 4, 4)
	gFooter:SetPoint("BOTTOMRIGHT", rightPane, "BOTTOMRIGHT", -4, 4)
	gFooter:SetHeight(G.foot)
	makeQuestLogDivider(gFooter, 0)
	local gfTxt = makeText(gFooter, 10, FONT, 0.72, 0.68, 0.60)
	gfTxt:SetPoint("LEFT", gFooter, "LEFT", 4, -1)
	gfTxt:SetPoint("RIGHT", gFooter, "RIGHT", -4, -1)
	gfTxt:SetJustifyH("CENTER")
	if gfTxt.SetWordWrap then gfTxt:SetWordWrap(false) end
	g._footerText = gfTxt

	g._rightRows, g._items = {}, {}
	g:Hide()
	g:SetScript("OnShow", syncCompanion)
	g:SetScript("OnHide", function()
		if ns.RunUI and ns.RunUI.closeLootMenu then ns.RunUI.closeLootMenu() end
		if ns.RunUI and ns.RunUI.closeRollMenu then ns.RunUI.closeRollMenu() end
		if ns.EndgameUI and ns.EndgameUI.closeClassMenu then ns.EndgameUI.closeClassMenu() end
		syncCompanion()
	end)
	W.dungeonGuide = g
	UI.resetDungeonGuidePosition(true)
	return g
end

function UI.resetDungeonGuidePosition(useSaved)
	local g = W.dungeonGuide
	if not g then return end
	if not H.placeScreenWindow(g, useSaved and "dungeonGuidePoint") then
		g:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
	end
end

function UI.isGuideShown()
	return W.dungeonGuide ~= nil and W.dungeonGuide:IsShown() == true
end

function UI.getSelectedDungeon()
	return W.dungeonGuide and W.dungeonGuide._dungeon or nil
end

function UI.toggleDungeonGuide(dungeonKey)
	local g = W.dungeonGuide
	if g and g:IsShown() and (not dungeonKey or g._selectedKey == dungeonKey) then
		g:Hide()
		return
	end
	UI.openDungeonGuide(dungeonKey)
end

function UI.openDungeonGuide(dungeonKey)
	local g = W.dungeonGuide or H.buildDungeonGuide()
	if S.lootFocus and not S.lootFocus.jump then S.lootFocus = nil end
	local directOpen = false
	local function clearSearchSilently()
		if g._searchBox then
			S.suppressSearch = true
			g._searchBox:SetText("")
			S.suppressSearch = false
		end
	end
	local function filterForKey(k)
		for _, d in ipairs(Core.getDungeonBookList()) do
			if d.key == k then return d.isRaid and "raid" or "dungeon" end
		end
		return "dungeon"
	end
	if dungeonKey then
		g._selectedKey = dungeonKey
		S.guideForcedKey = dungeonKey
		S.guideFilter = filterForKey(dungeonKey)
		S.guideWing = 0
		S.guideQuery = ""
		directOpen = true
		clearSearchSilently()
	else
		local instD = H.getCurrentInstanceDungeon()
		if instD then
			g._selectedKey = instD.key
			S.guideForcedKey = instD.key
			S.guideFilter = instD.isRaid and "raid" or "dungeon"
			S.guideWing = 0
			S.guideQuery = ""
			directOpen = true
			clearSearchSilently()
		end
	end
	if not g._selectedKey then
		g._selectedKey = H.getTrackedKey()
		if not g._selectedKey then
			local pLvl = Core.getPlayerLevel()
			for _, d in ipairs(Core.getDungeonBookList()) do
				if d.minLvl and d.maxLvl and type(pLvl) == "number" and pLvl >= d.minLvl and pLvl <= d.maxLvl then
					g._selectedKey = d.key
					break
				end
			end
		end
	end
	if directOpen then
		S.guideGalleryOpen = false
	elseif S.guideGalleryOpen == nil then
		S.guideGalleryOpen = (not ns.db or ns.db.dungeonGuideView ~= "list")
	end
	UI.updateDungeonGuide()
	g:Show()
	if g.Raise then g:Raise() end
end

-- A dungeon's page straight at one drop: its boss's list (or the trash's), scrolled to the item, the row lit. Without the
-- item in the book's data, or without an itemID, the boss's own row.
function UI.openDungeonItem(dungeonKey, itemID, boss)
	local loot = dungeonKey and Core.getDungeonLoot(dungeonKey)
	local tab, at, named
	for _, b in ipairs(loot and loot.bosses or {}) do
		if b.n == boss then named = b.n end
		for _, tup in ipairs(b.items or {}) do
			if tup[1] == itemID and (not at or b.n == boss) then tab, at = "loot", b.n end
		end
	end
	for _, tup in ipairs(not at and loot and loot.trash or {}) do
		if tup[1] == itemID then tab = "trash" end
	end
	if not tab and named then tab, at, itemID = "loot", named, nil end
	if tab then
		S.guideTab, S.guideAutoTab = tab, false
		S.lootFocus = { key = dungeonKey, itemID = itemID, boss = at, from = S.guideFilter, jump = true }
	end
	UI.openDungeonGuide(dungeonKey)
end

function UI.openDungeonGuideView(viewKey)
	local g = W.dungeonGuide or H.buildDungeonGuide()
	if viewKey == "ninja" or viewKey == "reserve" or viewKey == "runs" or viewKey == "tiers" or viewKey == "favItems" or viewKey == "bis" then
		S.guideFilter = viewKey
	elseif viewKey == "reals" and ns.isForever then
		S.guideFilter = "reals"
	else
		S.guideFilter = "runs"
	end
	S.guideGalleryOpen = true
	UI.updateDungeonGuide()
	g:Show()
	if g.Raise then g:Raise() end
end

function UI.openDungeonGuideFavDungeons()
	S.guideFilter = "fav"
	S.guideGalleryOpen = true
	UI.updateDungeonGuide()
end

function UI.getGuideQuery()
	return S.guideQuery or ""
end

function UI.isDungeonLootVisible()
	local g = W.dungeonGuide
	if not (g and g:IsShown()) then return false end
	if g._endgamePane and g._endgamePane:IsShown() then return true end
	if g._galleryPane and g._galleryPane:IsShown() then return false end
	local tab = g._activeTab or S.guideTab
	return tab == "loot" or tab == "trash"
end

function UI.onItemInfoReceived()
	if UI.isDungeonLootVisible() then UI.updateDungeonGuide() end
end

function UI.updateDungeonGuide()
	local g = W.dungeonGuide
	if not g then return end
	if g._hTitle then g._hTitle:SetText(T(L("Zindan Kitabı", "Dungeon Book"))) end
	if g._searchBox and g._searchBox._placeholder then g._searchBox._placeholder:SetText(H.guideSearchHint()) end
	local hasNav = Core.hasNavigator()
	setButtonText(g._entranceBtn, hasNav and L("Girişe 3D Ok", "Entrance Arrow") or L("Girişe Rota", "Entrance Pin"))
	setButtonText(g._tourBtn, L("Sıradaki Adım (Tur)", "Next Step (Tour)"))
	if g._backBtn then
		local from = S.lootFocus and S.lootFocus.from
		setButtonText(g._backBtn, from == "tiers" and L("< Tier Setleri", "< Tier Sets")
			or from == "bis" and L("< En İyiler", "< Best Items")
			or from == "favItems" and L("< Favoriler", "< Favourites")
			or from == "reals" and L("< Real'lar", "< Reals")
			or L("< Zindanlar", "< Dungeons"))
	end
	if g._doneChk and g._doneChk._label then g._doneChk._label:SetText(T(L("Tamamlananları göster", "Show completed"))) end
	if g._rewChk and g._rewChk._label then g._rewChk._label:SetText(T(L("Ödülleri göster", "Show rewards"))) end

	local all = Core.getDungeonBookList()
	local flt = S.guideFilter or "all"
	if flt == "reals" and not ns.isForever then flt = "dungeon"; S.guideFilter = flt end
	local hasBis = ns.Bis ~= nil and ns.Bis.isAvailable() -- a /reload does not load a new file yet, only a restart of the game
	if flt == "bis" and not hasBis then flt = "all"; S.guideFilter = flt end
	g._tabs.bis:SetShown(hasBis)
	H.styleGuideFilterOrb(g._tabs.all, flt == "all")
	H.styleGuideFilterOrb(g._tabs.dungeon, flt == "dungeon")
	H.styleGuideFilterOrb(g._tabs.raid, flt == "raid")
	H.styleGuideFilterOrb(g._tabs.tiers, flt == "tiers")
	H.styleGuideFilterOrb(g._tabs.bis, flt == "bis")
	if g._tabs.reals then H.styleGuideFilterOrb(g._tabs.reals, flt == "reals") end
	H.styleGuideFilterOrb(g._tabs.quests, flt == "quests")
	H.styleGuideFilterOrb(g._tabs.fav, flt == "fav" or flt == "favItems")
	H.styleGuideFilterOrb(g._tabs.runs, flt == "runs")
	H.styleGuideFilterOrb(g._tabs.ninja, flt == "ninja")
	H.styleGuideFilterOrb(g._tabs.reserve, flt == "reserve")

	local isExtra = (flt == "runs" or flt == "ninja" or flt == "reserve")
	local isEndgame = (flt == "tiers" or flt == "reals" or flt == "favItems" or flt == "bis")
	local isSpecialPane = isExtra or isEndgame
	if g._extraPane then g._extraPane:SetShown(isExtra) end
	if g._endgamePane then g._endgamePane:SetShown(isEndgame) end
	if g._favItemsBtn then
		local showFavItems = (flt == "fav")
		g._favItemsBtn:SetShown(showFavItems)
		if showFavItems then
			local favItemCnt = Core.getItemFavsSorted and #Core.getItemFavsSorted() or 0
			setButtonText(g._favItemsBtn, string.format(L("Favori Eşyalar (%d)", "Fav Items (%d)"), favItemCnt))
		end
	end
	if g._showLowChk then
		local showLowCtrl = (not isSpecialPane) and (flt ~= "fav")
		g._showLowChk:SetShown(showLowCtrl)
		if g._showLowChk._label then g._showLowChk._label:SetShown(showLowCtrl) end
	end
	if g._viewBtn then g._viewBtn:SetShown(not isSpecialPane) end
	if isSpecialPane then
		g._galleryPane:Hide()
		g._leftPane:Hide()
		g._rightPane:Hide()
		if W.questCtxMenu and W.questCtxMenu:IsShown() then H.closeQuestContextMenu() end
		if ns.RunUI and ns.RunUI.closeLootMenu then ns.RunUI.closeLootMenu() end
		if not isEndgame and ns.EndgameUI and ns.EndgameUI.closeClassMenu then ns.EndgameUI.closeClassMenu() end
		if isExtra and ns.RunUI and ns.RunUI.paintBookExtraPane then
			local cnt = ns.RunUI.paintBookExtraPane(g, flt, S.guideQuery or "")
			if g._filterLabel then
				local fName
				if flt == "runs" then fName = L("Tur Geçmişi", "Run History")
				elseif flt == "ninja" then fName = L("Kara Liste", "Ninja Blacklist")
				else fName = L("Rezerve & Kural", "Reserves & Rules") end
				g._filterLabel:SetText(T(fName .. " (" .. tostring(cnt or 0) .. ")"))
			end
		elseif isEndgame and ns.EndgameUI and ns.EndgameUI.paintBookPane then
			local cnt = ns.EndgameUI.paintBookPane(g, flt, S.guideQuery or "")
			if g._filterLabel then
				local fName
				if flt == "reals" then fName = L("Undermine Real", "Undermine Reals")
				elseif flt == "tiers" then fName = L("Tier Setleri", "Tier Sets")
				elseif flt == "bis" then fName = L("En İyi Eşyalar (BiS)", "Best Items (BiS)")
				else fName = L("Favori Eşyalar", "Favourite Items") end
				g._filterLabel:SetText(T(fName .. " (" .. tostring(cnt or 0) .. ")"))
			end
		end
		return
	end
	if ns.EndgameUI and ns.EndgameUI.closeClassMenu then ns.EndgameUI.closeClassMenu() end

	local isListView = ns.db and ns.db.dungeonGuideView == "list"
	if g._viewBtn then setButtonText(g._viewBtn, isListView and L("Kartlar", "Cards View") or L("Liste", "List View")) end

	local pLvl = Core.getPlayerLevel()
	local showLow = ns.db and ns.db.dungeonGuideShowLow == true
	local trackedKey = H.getTrackedKey()
	local instD = H.getCurrentInstanceDungeon()
	local insideKey = instD and instD.key or nil
	local forcedKey = S.guideForcedKey

	local profFn = _G.debugprofilestop
	local t0 = type(profFn) == "function" and profFn() or nil
	local computed, pending = 0, false
	local shown, matchMeta = {}, {}
	local gq = S.guideQuery or ""
	local lootTbl = Core.getLootTable()
	local hiddenLow, totalLow = 0, 0
	for _, d in ipairs(all) do
		local catMatch = (flt == "all")
			or (flt == "raid" and d.isRaid)
			or (flt == "dungeon" and not d.isRaid)
			or (flt == "fav" and H.isDungeonFav(d.key))
			or (flt == "quests")
		if catMatch then
			local dSum, known
			if d.lootOnly then
				dSum, known = nil, true
			else
				dSum, known = Core.peekDungeonQuests(d)
				if not known then
					if d.key == g._selectedKey or (computed < 6 and (not t0 or profFn() - t0 < 3.5)) then
						dSum, known = Core.getDungeonQuests(d), true
						computed = computed + 1
					else
						pending = true
					end
				end
			end
			local hasLoot = lootTbl ~= nil and lootTbl[d.key] ~= nil
			local keepEntry = d.lootOnly or hasLoot or not (known and not dSum)
			if keepEntry and flt == "quests" then keepEntry = dSum ~= nil and #(dSum.quests or {}) > 0 end
			if keepEntry then
				local nameMatch = (gq == "") or (d.name ~= nil and d.name:lower():find(gq, 1, true) ~= nil)
				local questMatch, bossMatch, trashMatch = false, false, false
				if gq ~= "" and not nameMatch then
					if dSum then
						for _, q in ipairs(dSum.quests or {}) do
							if q.name and q.name:lower():find(gq, 1, true) then questMatch = true; break end
							for _, st in ipairs(q.steps or {}) do
								if st.name and st.name:lower():find(gq, 1, true) then questMatch = true; break end
							end
							if questMatch then break end
						end
					end
					local loot = Core.getDungeonLoot(d.key)
					if loot then bossMatch, trashMatch = H.matchDungeonLoot(loot, gq) end
				end
				if nameMatch or questMatch or bossMatch or trashMatch then
					local isLow = H.isLowLevelDungeon(d, pLvl)
					if isLow then totalLow = totalLow + 1 end
					local keepLow = showLow or gq ~= "" or flt == "fav" or d.key == trackedKey or d.key == insideKey or d.key == forcedKey
					if isLow and not keepLow then
						hiddenLow = hiddenLow + 1
					else
						shown[#shown + 1] = d
						matchMeta[d.key] = { name = nameMatch, quest = questMatch, boss = bossMatch, trash = trashMatch }
					end
				end
			end
		end
	end
	if pending and g:IsShown() and C_Timer and C_Timer.After then
		local gen = (S.guideBatchGen or 0) + 1
		S.guideBatchGen = gen
		C_Timer.After(0.01, function()
			if S.guideBatchGen ~= gen then return end
			if W.dungeonGuide and W.dungeonGuide:IsShown() then UI.updateDungeonGuide() end
		end)
	end

	if g._filterLabel then
		local fName = flt == "dungeon" and L("Zindanlar", "Dungeons")
			or flt == "raid" and L("Baskınlar", "Raids")
			or flt == "quests" and L("Görevi Olanlar", "With Quests")
			or flt == "fav" and L("Favoriler", "Favourites")
			or L("Tümü", "All")
		g._filterLabel:SetText(T(fName .. " (" .. tostring(#shown) .. ")"))
	end

	if g._showLowChk then
		g._showLowChk:SetChecked(showLow)
		local lowN = (not showLow) and hiddenLow or totalLow
		if g._showLowChk._label then
			local lbl = lowN > 0
				and string.format(L("Düşük seviyeler (%d)", "Show low-level (%d)"), lowN)
				or L("Düşük seviyeleri göster", "Show low-level")
			g._showLowChk._label:SetText(T(lbl))
		end
	end

	local selected
	for _, d in ipairs(shown) do if d.key == g._selectedKey then selected = d; break end end
	if not selected then
		selected = shown[1]
		if selected and selected.key ~= g._selectedKey then S.guideWing = 0 end
		g._selectedKey = selected and selected.key or nil
	end

	local showGallery = (not isListView) and (S.guideGalleryOpen ~= false) and not (gq ~= "" and #shown == 1)
	g._galleryPane:SetShown(showGallery)
	g._leftPane:SetShown(isListView)
	g._rightPane:SetShown(not showGallery)

	-- Populate Left List (2-Pane List mode)
	local lRowW = H.GUIDE.leftW - 22
	local ly = 0
	for i, d in ipairs(shown) do
		local b = g._leftRows[i]
		if not b then
			b = CreateFrame("Button", nil, g._leftChild)
			b:SetHeight(23)
			b:RegisterForClicks("LeftButtonUp")
			local hl = b:CreateTexture(nil, "BACKGROUND")
			hl:SetAllPoints(b)
			if atlasExists("questlog-quest-glow-yellow") and setAtlas(hl, "questlog-quest-glow-yellow", false) then
				hl:SetBlendMode("ADD")
				hl:SetAlpha(0.45)
			else
				hl:SetTexture(QL_HL)
				hl:SetBlendMode("ADD")
				hl:SetVertexColor(1, 0.85, 0.42, 0.45)
			end
			hl:Hide()
			b._hl = hl
			local ico = b:CreateTexture(nil, "ARTWORK")
			ico:SetSize(13, 13)
			ico:SetPoint("LEFT", 4, 0)
			b._icon = ico
			local rt = makeText(b, 10, FONT, 0.78, 0.74, 0.66)
			rt:SetPoint("RIGHT", -4, 0)
			rt:SetWidth(38)
			rt:SetJustifyH("RIGHT")
			b._right = rt
			local lbl = makeText(b, 11, FONT, C_PARCH[1], C_PARCH[2], C_PARCH[3])
			lbl:SetPoint("LEFT", ico, "RIGHT", 5, 0)
			lbl:SetPoint("RIGHT", rt, "LEFT", -3, 0)
			lbl:SetJustifyH("LEFT")
			if lbl.SetWordWrap then lbl:SetWordWrap(true) end
			if lbl.SetMaxLines then lbl:SetMaxLines(2) end
			b._label = lbl
			b:SetScript("OnEnter", function(self) if self._hl then self._hl:Show() end end)
			b:SetScript("OnLeave", function(self) if self._hl and not self._picked then self._hl:Hide() end end)
			b:SetScript("OnClick", function(self)
				g._selectedKey = self._key
				S.guideGalleryOpen = false
				S.guideForcedKey = nil
				S.guideWing = 0
				S.guideAutoTab = true
				g._scroll:SetVerticalScroll(0)
				UI.updateDungeonGuide()
			end)
			g._leftRows[i] = b
		end
		b._key = d.key
		b._picked = (selected ~= nil and d.key == selected.key)
		setTextureOrAtlas(b._icon, d.isRaid and "Raid" or "Dungeon",
			d.isRaid and "Interface\\Minimap\\Raid_Icon" or "Interface\\Minimap\\Dungeon_Icon")
		local lv = d.minLvl and ((d.minLvl == d.maxLvl) and tostring(d.minLvl) or (d.minLvl .. "-" .. d.maxLvl)) or nil
		local lvStr = lv and (rgbHex(Util.levelColor(d.minLvl, d.maxLvl, pLvl)) .. "[" .. lv .. "]|r ") or ""
		b._label:SetText(lvStr .. T(d.name))
		b._label:SetTextColor(b._picked and C_TITLE[1] or C_PARCH[1], b._picked and C_TITLE[2] or C_PARCH[2], b._picked and C_TITLE[3] or C_PARCH[3])
		local dSum = not d.lootOnly and Core.peekDungeonQuests(d) or nil
		if dSum then
			local dn, rm = dSum.completed or 0, #(dSum.quests or {})
			if rm == 0 then b._right:SetText("|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t")
			else b._right:SetText(dn .. "/" .. (dn + rm)); b._right:SetTextColor(0.84, 0.80, 0.72) end
		else
			b._right:SetText("") -- no quests here
		end
		b._hl:SetShown(b._picked)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", g._leftChild, "TOPLEFT", 0, -ly)
		b:SetWidth(lRowW)
		local rowH = math.max(23, math.ceil(num(b._label.GetStringHeight and b._label:GetStringHeight()) or 0) + 9)
		b:SetSize(lRowW, rowH)
		b:Show()
		ly = ly + rowH
	end
	for i = #shown + 1, #g._leftRows do g._leftRows[i]:Hide() end
	g._leftChild:SetHeight(math.max(24, ly + 4))
	g._syncLeftBar()

	-- Visual Dungeon Cards Gallery
	if showGallery then
		if W.questCtxMenu and W.questCtxMenu:IsShown() then H.closeQuestContextMenu() end
		local cols, cardW, cardH, gapX, gapY = 3, 242, 122, 8, 8
		local padX, padY = 4, 4
		for i, d in ipairs(shown) do
			local c = H.getGuideCard(g, i)
			local col = (i - 1) % cols
			local row = math.floor((i - 1) / cols)
			c._key, c._dungeon = d.key, d
			c._highlight = (d.key == trackedKey or d.key == insideKey)
			c._art:SetTexture(H.getDungeonArt(d.key))
			c._name:SetText(T(d.name))
			if c._favBtn and c._favBtn._icon then c._favBtn._icon:SetAlpha(H.isDungeonFav(d.key) and 1.0 or 0.25) end
			if c.SetBackdropBorderColor then
				if c._highlight then H.meant(c, 0.95, 0.78, 0.28, 0.95)
				else H.themed(c, c, C_BRONZE2[1] * 1.5, C_BRONZE2[2] * 1.5, C_BRONZE2[3] * 1.5, 0.95) end
			end
			local mm = matchMeta[d.key]
			if gq ~= "" and mm and not mm.name then
				local tags = {}
				if mm.quest then tags[#tags + 1] = L("Görev", "Quest") end
				if mm.boss then tags[#tags + 1] = L("Boss/Eşya", "Boss/Loot") end
				if mm.trash then tags[#tags + 1] = L("Diğer Ganimet", "Trash") end
				c._matchBadge:SetText(T(table.concat(tags, " · ")))
				c._matchBadge:SetShown(#tags > 0)
			else
				c._matchBadge:Hide()
			end
			local lv = d.minLvl and ((d.minLvl == d.maxLvl) and tostring(d.minLvl) or (d.minLvl .. "-" .. d.maxLvl)) or nil
			local lvStr = lv and (rgbHex(Util.levelColor(d.minLvl, d.maxLvl, pLvl)) .. T(L("Sv ", "Lv ")) .. lv .. "|r") or ""
			if d.isRaid then lvStr = lvStr .. (lvStr ~= "" and "  " or "") .. "|cffff9858[" .. T(L("Baskın", "Raid")) .. "]|r" end
			c._lvl:SetText(lvStr)
			local mParts = {}
			local dSum = not d.lootOnly and Core.peekDungeonQuests(d) or nil
			if dSum then
				local dn, rm = dSum.completed or 0, #(dSum.quests or {})
				if rm == 0 then mParts[#mParts + 1] = "|cff6ae878" .. T(L("Tamam", "Done")) .. "|r"
				else mParts[#mParts + 1] = "|cffffd866" .. (dn > 0 and (dn .. "/" .. (dn + rm)) or ("! " .. rm)) .. "|r" end
			end
			local bc = Core.getDungeonBossCount(d.key)
			if bc > 0 then mParts[#mParts + 1] = "|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:12:12:0:0|t " .. tostring(bc) end
			c._meta:SetText(table.concat(mParts, "   "))
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", g._cardChild, "TOPLEFT", padX + col * (cardW + gapX), -(padY + row * (cardH + gapY)))
			c:SetSize(cardW, cardH)
			c:Show()
		end
		for i = #shown + 1, #g._cards do g._cards[i]:Hide() end
		local rowsN = math.ceil(#shown / cols)
		local totalH = rowsN > 0 and (padY * 2 + rowsN * cardH + (rowsN - 1) * gapY) or 64
		g._cardEmpty:SetShown(#shown == 0)
		if #shown == 0 then
			if flt == "fav" then
				g._cardEmpty:SetText(T(L("Henüz favori zindan eklemedin. Bir zindan kartındaki yıldıza tıklayarak favorilere ekleyebilirsin.",
					"No favourite dungeons yet. Click the star on any dungeon card to add it to your favourites.")))
			elseif hiddenLow > 0 then
				g._cardEmpty:SetText(T(L("Seviyene uygun zindan kalmadı. Düşük seviye zindanları görmek için üstteki 'Düşük seviyeler' kutusunu işaretle.",
					"No dungeons match your current level. Check 'Show low-level' above to browse lower dungeons.")))
			else
				g._cardEmpty:SetText(T(L("Bu filtrede eşleşen zindan bulunamadı.", "No matching dungeons found for this filter.")))
			end
		end
		g._cardChild:SetHeight(math.max(48, totalH))
		g._syncCardBar()
		return
	end

	-- Anchor Detail Pane
	local bodyTopY = -(H.GUIDE.head + H.GUIDE.iconBar + 4)
	g._rightPane:ClearAllPoints()
	if isListView then
		g._rightPane:SetPoint("TOPLEFT", g._leftPane, "TOPRIGHT", 8, 0)
		g._rightPane:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", -12, 12)
		g._backBtn:Hide()
		g._dIcon:ClearAllPoints()
		g._dIcon:SetPoint("TOPLEFT", g._banner, "TOPLEFT", 8, -8)
	else
		g._rightPane:SetPoint("TOPLEFT", g, "TOPLEFT", 12, bodyTopY - 2)
		g._rightPane:SetPoint("BOTTOMRIGHT", g, "BOTTOMRIGHT", -12, 12)
		g._backBtn:Show()
		g._dIcon:ClearAllPoints()
		g._dIcon:SetPoint("LEFT", g._backBtn, "RIGHT", 8, 0)
	end

	if not selected then
		g._dungeon, g._sum, g._loot, g._items, g._activeTab = nil, nil, nil, {}, S.guideTab or "quests"
		if g._bannerArt then g._bannerArt:SetTexture(H.getDungeonArt(nil)) end
		if g._favBtn then g._favBtn:Hide() end
		g._dTitle:SetText(T(L("Zindan bulunamadı", "No dungeons found")))
		g._dMeta:SetText("")
		H.paintNativeProgressBar(g._progBar, 0, false, false, "")
		setButtonText(g._modeTabs.quests, L("Görevler", "Quests"))
		setButtonText(g._modeTabs.loot, L("Boss & Eşya", "Bosses & Loot"))
		setButtonText(g._modeTabs.trash, L("Diğer Ganimet", "Trash Drops"))
		H.showLootTabs(g)
		for i = 1, #g._rightRows do
			local pr = g._rightRows[i]
			if pr._bossPic then pr._bossPic:Hide() end
			pr:Hide()
		end
		g._empty:SetText(T(hiddenLow > 0
			and L("Seviyene uygun zindan kalmadı. Düşük seviye zindanları görmek için üstteki 'Düşük seviyeler' kutusunu işaretle.",
				"No dungeons match your current level. Check 'Show low-level' above to browse lower dungeons.")
			or L("Bu filtrede eşleşen zindan bulunamadı.", "No matching dungeons found for this filter.")))
		g._empty:Show()
		g._child:SetHeight(48)
		g._syncBar()
		return
	end

	local sum = not selected.lootOnly and Core.getDungeonQuests(selected) or nil
	local loot = Core.getDungeonLoot(selected.key)
	local insideMode = Core.isPlayerInDungeon(selected)
	local showDone = ns.db and ns.db.dungeonTrackerShowDone == true
	local showRew = ns.db and ns.db.dungeonTrackerShowRewards == true
	g._dungeon, g._sum, g._loot = selected, sum, loot

	if g._bannerArt then g._bannerArt:SetTexture(H.getDungeonArt(selected.key)) end
	if g._favBtn then
		g._favBtn:Show()
		if g._favBtn._icon then g._favBtn._icon:SetAlpha(H.isDungeonFav(selected.key) and 1.0 or 0.25) end
	end
	setTextureOrAtlas(g._dIcon, selected.isRaid and "Raid" or "Dungeon",
		selected.isRaid and "Interface\\Minimap\\Raid_Icon" or "Interface\\Minimap\\Dungeon_Icon")
	g._dTitle:SetText(T(selected.name))
	local metaParts = {}
	if selected.minLvl and selected.maxLvl then
		local lv = (selected.minLvl == selected.maxLvl) and tostring(selected.minLvl) or (selected.minLvl .. "-" .. selected.maxLvl)
		metaParts[#metaParts + 1] = L("Sv ", "Lv ") .. lv
	end
	if selected.mapID then
		local ez = Core.getMapName(selected.mapID)
		if selected.nx and selected.ny then ez = ez .. " (" .. Util.formatCoords(selected.nx, selected.ny) .. ")" end
		metaParts[#metaParts + 1] = ez
	end
	g._dMeta:SetText(T(table.concat(metaParts, "  |  ")))

	local done, act = sum and sum.completed or 0, sum and sum.active or 0
	local quests = sum and sum.quests or {}
	local total = done + #quests
	if total > 0 then
		H.paintNativeProgressBar(g._progBar, (done + act * 0.35) / total, done == total, insideMode,
			string.format(L("%d/%d görev tamam", "%d/%d quests done"), done, total))
	elseif loot then
		H.paintNativeProgressBar(g._progBar, 0, false, insideMode,
			string.format(L("%d Boss  |  %d Boss Eşyası  |  %d Trash Eşyası", "%d Bosses  |  %d Boss Drops  |  %d Trash Drops"),
				loot.bossCount or 0, loot.bossItemCount or 0, loot.trashCount or 0))
	else
		H.paintNativeProgressBar(g._progBar, 0, false, insideMode, "")
	end

	local hasQuests = sum ~= nil
	local isTracked = hasQuests and H.getTrackedKey() == selected.key
	setButtonText(g._trackBtn, isTracked and L("Takibi Kapat", "Close Tracker") or L("Ekranda Takip Et", "Track on Screen"))
	if g._trackBtn.SetEnabled then g._trackBtn:SetEnabled(hasQuests) end
	g._trackBtn:SetAlpha(hasQuests and 1.0 or 0.45)
	if g._tourBtn.SetEnabled then g._tourBtn:SetEnabled(hasQuests) end
	g._tourBtn:SetAlpha(hasQuests and 1.0 or 0.45)
	local hasEnt = selected.mapID ~= nil and selected.nx ~= nil and selected.ny ~= nil
	if g._entranceBtn.SetEnabled then g._entranceBtn:SetEnabled(hasEnt) end
	g._entranceBtn:SetAlpha(hasEnt and 1.0 or 0.45)
	g._doneChk:SetChecked(showDone)
	g._rewChk:SetChecked(showRew)

	local bCount, tCount = loot and loot.bossCount or 0, loot and loot.trashCount or 0
	setButtonText(g._modeTabs.quests, total > 0 and (L("Görevler", "Quests") .. " (" .. total .. ")") or L("Görevler", "Quests"))
	setButtonText(g._modeTabs.loot, bCount > 0 and (L("Boss & Eşya", "Bosses & Loot") .. " (" .. bCount .. ")") or L("Boss & Eşya", "Bosses & Loot"))
	setButtonText(g._modeTabs.trash, tCount > 0 and (L("Diğer Ganimet", "Trash Drops") .. " (" .. tCount .. ")") or L("Diğer Ganimet", "Trash Drops"))

	local effTab = S.guideTab or "quests"
	local mm = matchMeta[selected.key]
	if S.guideAutoTab ~= false then
		if gq ~= "" and mm and not mm.name then
			if effTab == "quests" and not mm.quest then
				if mm.boss then effTab = "loot" elseif mm.trash then effTab = "trash" end
			elseif effTab == "loot" and not mm.boss then
				if mm.trash then effTab = "trash" elseif mm.quest and hasQuests then effTab = "quests" end
			elseif effTab == "trash" and not mm.trash then
				if mm.boss then effTab = "loot" elseif mm.quest and hasQuests then effTab = "quests" end
			end
		elseif effTab == "quests" and not hasQuests and loot then
			effTab = "loot"
		end
	end
	if not H.showLootTabs(g) then effTab = "quests" end
	g._activeTab = effTab
	styleNativeTextTab(g._modeTabs.quests, effTab == "quests", C_TITLE)
	styleNativeTextTab(g._modeTabs.loot, effTab == "loot", C_TITLE)
	styleNativeTextTab(g._modeTabs.trash, effTab == "trash", C_TITLE)

	local rRowW = isListView and (H.GUIDE.w - H.GUIDE.leftW - 60) or (H.GUIDE.w - 56)
	g._child:SetWidth(rRowW)
	if g._empty then g._empty:SetWidth(rRowW - 16) end
	local items, ry = {}, 0

	if effTab == "quests" then
		g._questSub:Show()
		g._lootSub:Hide()
		if g._footerText then
			local leftLbl = hasNav and L("Sol tık: 3D ok", "Left-click: 3D arrow") or L("Sol tık: Rota", "Left-click: Waypoint")
			g._footerText:SetText(T(leftLbl .. L("  |  Sağ tık: Görev menüsü  |  Shift+Tık: Sohbete bağla", "  |  Right-click: Quest menu  |  Shift+Click: Link")))
		end
		if hasQuests then
			H.addDungeonQuestRows(items, quests, selected, {
				collapsed = S.guideCollapsed, showDone = showDone, doneQuests = sum and sum.doneQuests,
				showRewards = showRew, insideMode = insideMode, wide = true,
			})
			local problem = #items > 0 and Core.getQuestieProblem() or nil
			if problem then
				table.insert(items, 1, {
					kind = "note", warn = true,
					display = T(problem == "disabled"
						and L("Questie kapalı: zincirlerin nereden başladığı eksik kalır. Eklenti listesinden aç, sonra /reload yaz.",
							"Questie is switched off: where the chains start is missing here. Switch it on in the AddOns list, then type /reload.")
						or L("Questie kurulu değil: zincirlerin nereden başladığı eksik kalır. Görmek için Questie eklentisini kur.",
							"Questie is not installed: where the chains start is missing here. Install the Questie addon to see it.")),
				})
			end
			local hiddenN, otherFac, myFac = Core.countHiddenFactionQuests(selected)
			if #items > 0 and hiddenN > 0 then
				items[#items + 1] = {
					kind = "note",
					display = T(ns.isTr()
						and string.format("Bu zindanın %d %s görevi gizli: karakterin %s.", hiddenN, otherFac, myFac)
						or string.format(hiddenN == 1 and "%d %s quest of this dungeon is hidden: your character is %s."
							or "%d %s quests of this dungeon are hidden: your character is %s.", hiddenN, otherFac, myFac)),
				}
			end
			for _, it in ipairs(items) do
				it.tracked = true
				it.fromGuide = true
				it.dungeonKey = selected.key
			end
		end
		g._items = items
		ry = H.paintDungeonListRows(g, g._rightRows, H.getGuideRow, items, rRowW, H.lightTrackerRow)
		g._empty:SetShown(#items == 0)
		if #items == 0 then
			local noQMsg
			if hasQuests then
				noQMsg = L("Bu zindanın bütün görevleri tamam!", "Every quest of this dungeon is done!")
			elseif Core.hasOppositeFactionQuests and Core.hasOppositeFactionQuests(selected) then
				noQMsg = L("Bu zindanın görevleri yalnızca karşı fraksiyona aittir. Boss & Eşya sekmesinden tüm ganimetleri inceleyebilirsin.",
					"This dungeon's quests belong to the opposite faction. Switch to Bosses & Loot to inspect all drops.")
			elseif not Core.hasQuestie() and not Core.getQuestCatalog() then
				noQMsg = L("Görev zincirleri için Questie eklentisi gereklidir. Boss & Eşya sekmesinden tüm ganimetleri inceleyebilirsin.",
					"Install Questie to browse quest chains & pre-quests. Switch to Bosses & Loot to inspect all drops.")
			else
				noQMsg = L("Bu zindan için kayıtlı görev yok. Boss & Eşya sekmesinden ganimetleri inceleyebilirsin.",
					"No quests recorded for this instance. Switch to Bosses & Loot to inspect drops.")
			end
			g._empty:SetText(T(noQMsg))
			ry = 36
		end
	else
		g._questSub:Hide()
		g._lootSub:Show()
		if g._footerText then
			g._footerText:SetText(T(L(
				"Sağ tık: Rezerve / Duyur  |  Shift+Tık: Karşılaştır / Bağla  |  Ctrl+Tık: Önizle",
				"Right-click: Reserve / Announce  |  Shift-click: Compare / Link  |  Ctrl-click: Preview"
			)))
		end

		local wings = loot and loot.wings or nil
		local activeWing = S.guideWing or 0
		if not wings or activeWing < 0 or activeWing > #wings then activeWing, S.guideWing = 0, 0 end
		if wings and #wings > 1 then
			g._lootSummary:Hide()
			local labels = { L("Tümü", "All") }
			for _, w in ipairs(wings) do labels[#labels + 1] = w.name end
			local wx = 2
			for idx, wlbl in ipairs(labels) do
				local wb = g._wingBtns[idx]
				if not wb then
					local wingIdx = idx - 1
					wb = makeNativeTextTab(g._lootSub, wlbl, 10, function()
						S.guideWing = wingIdx; g._scroll:SetVerticalScroll(0); UI.updateDungeonGuide()
					end)
					wb:SetHeight(20)
					g._wingBtns[idx] = wb
				end
				setButtonText(wb, wlbl)
				local bw = math.max(38, math.min(110, math.ceil(H.textWidth(wb._label)) + 14))
				wb:ClearAllPoints()
				wb:SetPoint("LEFT", g._lootSub, "LEFT", wx, 0)
				wb:SetWidth(bw)
				styleNativeTextTab(wb, activeWing == (idx - 1), C_TITLE)
				wb:Show()
				wx = wx + bw + 4
			end
			for idx = #labels + 1, #g._wingBtns do g._wingBtns[idx]:Hide() end
		else
			for idx = 1, #g._wingBtns do g._wingBtns[idx]:Hide() end
			g._lootSummary:Show()
			if effTab == "loot" then
				g._lootSummary:SetText(T(string.format(L("%d Boss  |  %d Eşya  (Aç/kapat için boss adına tıkla)",
					"%d Bosses  |  %d Drops  (Click a boss to expand/collapse)"), bCount, loot and loot.bossItemCount or 0)))
			else
				g._lootSummary:SetText(T(string.format(L("%d Önemli Trash Eşyası", "%d Notable Trash Drops"), tCount)))
			end
		end

		local filterByQ = (gq ~= "") and not (mm and mm.name)
		local onlyMe = ns.db and ns.db.lootOnlyForMe == true
		if S.lootFocus and S.lootFocus.key ~= selected.key then S.lootFocus = nil end
		local focus, lit = S.lootFocus, false
		if g._lootOnlyChk then
			g._lootOnlyChk:SetChecked(onlyMe)
			if g._lootOnlyChk._label then g._lootOnlyChk._label:SetText(T(L("Sadece benim için", "Only for me"))) end
		end
		if effTab == "loot" and loot then
			local srcBosses = (wings and activeWing > 0) and wings[activeWing].bosses or loot.bosses
			for bIdx, b in ipairs(srcBosses or {}) do
				local bossHit = (not filterByQ) or (b.n and b.n:lower():find(gq, 1, true) ~= nil)
				local matchedItems = {}
				for _, tup in ipairs(b.items or {}) do
					local okCls = (not onlyMe) or Core.isItemUsableByClass(tup[1], tup[4]) or (focus ~= nil and tup[1] == focus.itemID)
					if okCls and (bossHit or (tup[5] and tup[5]:lower():find(gq, 1, true))) then
						matchedItems[#matchedItems + 1] = tup
					end
				end
				if #matchedItems > 0 then
					local bKey = selected.key .. ":" .. (b.wing or "") .. ":" .. tostring(bIdx) .. ":" .. b.n
					local focusHere = focus ~= nil and not lit and b.n == focus.boss
					if focusHere and focus.jump then S.guideBossCollapsed[bKey] = nil end
					local isClosed = (not filterByQ) and (S.guideBossCollapsed[bKey] == true)
					local title = T(b.n)
					if b.wing and activeWing == 0 then title = title .. "  |cff9ab4d4[" .. T(b.wing) .. "]|r" end
					if b.k == "rare" then title = title .. "  |cff68d8ff[" .. T(L("Nadir", "Rare")) .. "]|r"
					elseif b.k == "chest" then title = title .. "  |cffffd140[" .. T(L("Sandık", "Chest")) .. "]|r" end
					if b.lv and b.lv > 0 then title = title .. "  |cffb0a894(" .. T(L("Sv ", "Lv ")) .. tostring(b.lv) .. ")|r" end
					title = title .. "  |cffc8b88a(" .. tostring(#matchedItems) .. ")|r"
					items[#items + 1] = {
						kind = "lootBoss", bossKey = bKey, bossName = b.n, bossKind = b.k or "boss",
						bossLevel = b.lv, bossWing = b.wing, dropCount = #matchedItems, npcId = b.id, displayId = b.d,
						collapsed = isClosed, display = title, focused = focusHere and not focus.itemID,
					}
					if not isClosed then
						local srcLabel = L("Kaynak: ", "Drops from: ") .. b.n .. (b.wing and (" (" .. b.wing .. ")") or "")
						for _, tup in ipairs(matchedItems) do
							local on = focusHere and tup[1] == focus.itemID
							lit = lit or on
							items[#items + 1] = {
								kind = "lootItem", itemID = tup[1], tuple = tup, indent = 14, sourceText = srcLabel,
								bossName = b.n, dungeonKey = selected.key, dungeonName = selected.name, focused = on,
							}
						end
					end
				end
			end
		elseif effTab == "trash" and loot then
			local srcTrash = (wings and activeWing > 0) and wings[activeWing].trash or loot.trash
			local srcLabel = L("Kaynak: Zindan Trash Yaratıkları", "Drops from: Dungeon Trash Mobs")
				.. ((wings and activeWing > 0) and (" (" .. wings[activeWing].name .. ")") or "")
			for _, tup in ipairs(srcTrash or {}) do
				local on = focus ~= nil and not focus.boss and tup[1] == focus.itemID
				local okCls = (not onlyMe) or on or Core.isItemUsableByClass(tup[1], tup[4])
				if okCls and ((not filterByQ) or (tup[5] and tup[5]:lower():find(gq, 1, true))) then
					items[#items + 1] = {
						kind = "lootItem", itemID = tup[1], tuple = tup, indent = 14, sourceText = srcLabel,
						bossName = "", dungeonKey = selected.key, dungeonName = selected.name, focused = on,
					}
				end
			end
		end

		g._items = items
		ry = H.paintDungeonLootRows(g, items, rRowW)
		g._empty:SetShown(#items == 0)
		if #items == 0 then
			g._empty:SetText(T(effTab == "trash"
				and L("Bu zindanda kayıtlı önemli trash eşyası yok.", "No notable trash drops recorded for this dungeon.")
				or L("Bu zindanda eşleşen boss veya eşya bulunamadı.", "No matching bosses or items found for this dungeon.")))
			ry = 36
		end
	end

	g._child:SetHeight(math.max(24, ry + 8))
	if S.lootFocus and S.lootFocus.jump and effTab ~= "quests" then
		S.lootFocus.jump = nil
		H.scrollToFocus(g, items, math.max(24, ry + 8))
	end
	g._syncBar()
end

-- ---------------------------------------------------------------------------------------------
-- Minimap Button (round & square minimap support, Shift+Click hides, /dbf icon restores)

function H.isMinimapSquare()
	local fn = _G and _G.GetMinimapShape
	if type(fn) == "function" then
		local ok, sh = pcall(fn)
		if ok and type(sh) == "string" then return sh == "SQUARE" end
	end
	return false
end

local function positionMinimapButton()
	if not W.miniBtn or not Minimap then return end
	local angle = math.rad((ns.db and ns.db.minimapAngle) or 160)
	local mw = (Minimap.GetWidth and num(Minimap:GetWidth())) or 140
	local mh = (Minimap.GetHeight and num(Minimap:GetHeight())) or mw
	if mw <= 0 then mw = 140 end
	if mh <= 0 then mh = mw end
	local rx, ry = (mw * 0.5) + 6, (mh * 0.5) + 6
	local cx, cy = math.cos(angle), math.sin(angle)
	local x, y
	if H.isMinimapSquare() then
		local diag = 1.41421356
		x = math.max(-rx, math.min(rx, cx * rx * diag))
		y = math.max(-ry, math.min(ry, cy * ry * diag))
	else
		x, y = cx * rx, cy * ry
	end
	W.miniBtn:ClearAllPoints()
	W.miniBtn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function buildMinimapButton()
	if W.miniBtn or not Minimap then return end
	local btn = CreateFrame("Button", "DungeonBookForeverMinimapButton", Minimap)
	btn:SetSize(31, 31)
	btn:SetFrameStrata("MEDIUM")
	btn:SetFrameLevel(8)
	btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	btn:RegisterForDrag("LeftButton")
	btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local icon = btn:CreateTexture(nil, "BACKGROUND")
	icon:SetSize(20, 20)
	icon:SetPoint("CENTER", 0, 0)
	icon:SetTexture(ns.LOGO)
	if btn.CreateMaskTexture then
		local mask = btn:CreateMaskTexture()
		if mask and mask.SetTexture then
			mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetAllPoints(icon)
			if icon.AddMaskTexture then icon:AddMaskTexture(mask) end
		end
	end

	local border = btn:CreateTexture(nil, "OVERLAY")
	border:SetSize(52, 52)
	border:SetPoint("TOPLEFT")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

	local function hideTip() if GameTooltip then GameTooltip:Hide() end end
	local function followCursor()
		if not GetCursorPosition or not Minimap.GetCenter then return end
		local mx, my = GetCursorPosition()
		local sc = Minimap.GetEffectiveScale and Minimap:GetEffectiveScale() or 1
		local cx, cy = Minimap:GetCenter()
		if not cx or not cy or sc == 0 then return end
		local ang = math.deg(atan2((my / sc) - cy, (mx / sc) - cx))
		if ns.db then ns.db.minimapAngle = ang end
		positionMinimapButton()
	end
	local function stopDrag(self) self:SetScript("OnUpdate", nil) end
	btn:SetScript("OnDragStart", function(self) hideTip(); self:SetScript("OnUpdate", followCursor) end)
	btn:SetScript("OnDragStop", stopDrag)
	btn:SetScript("OnHide", stopDrag)
	btn:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			UI.toggleTracker()
		elseif IsShiftKeyDown and IsShiftKeyDown() then
			hideTip()
			Core.setMinimapButton(false)
		else
			UI.toggleDungeonGuide()
		end
	end)
	btn:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:ClearLines()
		GameTooltip:AddLine("Dungeon Book Forever " .. ns.VERSION, C_TITLE[1], C_TITLE[2], C_TITLE[3])
		GameTooltip:AddLine(T(L("Sol tık: Zindan Kitabını aç/kapat", "Left-click: Toggle Dungeon Book")), 0.9, 0.9, 0.9)
		GameTooltip:AddLine(T(L("Sağ tık: Ekran takipçisini aç/kapat", "Right-click: Toggle on-screen tracker")), 0.78, 0.92, 1.0)
		GameTooltip:AddLine(T(L("Shift+Sol tık: Bu düğmeyi gizle", "Shift+Left-click: Hide this button")), 0.9, 0.9, 0.9)
		GameTooltip:AddLine(T(L("Sürükle: Yerini değiştir", "Drag: Move it")), 0.7, 0.7, 0.7)
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", hideTip)

	W.miniBtn = btn
	positionMinimapButton()
	if Minimap.HookScript then pcall(Minimap.HookScript, Minimap, "OnSizeChanged", positionMinimapButton) end
	btn:SetShown(ns.db and ns.db.showMinimapButton ~= false)
end

function UI.updateMinimapButton()
	if W.miniBtn then
		W.miniBtn:SetShown(ns.db and ns.db.showMinimapButton ~= false)
		positionMinimapButton()
	end
end

-- ---------------------------------------------------------------------------------------------
-- Standalone Custom World Map Pin (Exact Quest/Dungeon Icon + Custom Title Tooltip)

local function getMapCanvas()
	if not WorldMapFrame then return nil end
	if type(WorldMapFrame.GetCanvas) == "function" then
		local ok, cv = pcall(WorldMapFrame.GetCanvas, WorldMapFrame)
		if ok and cv then return cv end
	end
	if WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child then
		return WorldMapFrame.ScrollContainer.Child
	end
	return WorldMapFrame
end

local function ensureMapPinHooks()
	if S.mapPinHooked or not WorldMapFrame then return end
	S.mapPinHooked = true
	if WorldMapFrame.HookScript then
		pcall(WorldMapFrame.HookScript, WorldMapFrame, "OnShow", UI.updateMapPin)
	end
	if type(_G.hooksecurefunc) == "function" and type(WorldMapFrame.SetMapID) == "function" then
		pcall(_G.hooksecurefunc, WorldMapFrame, "SetMapID", UI.updateMapPin)
	end
	local canvas = getMapCanvas()
	if canvas and canvas.HookScript then
		pcall(canvas.HookScript, canvas, "OnSizeChanged", UI.updateMapPin)
	end
end

local function ensureMapPin()
	ensureMapPinHooks()
	if W.mapPin then return W.mapPin end
	local canvas = getMapCanvas()
	if not canvas then return nil end

	local p = CreateFrame("Button", "DungeonBookForeverMapPin", canvas)
	p:SetSize(28, 28)
	p:SetFrameStrata("HIGH")
	p:SetFrameLevel(200)
	p:RegisterForClicks("RightButtonUp")

	local halo = p:CreateTexture(nil, "BACKGROUND", nil, -1)
	halo:SetSize(40, 40)
	halo:SetPoint("CENTER", 0, 0)
	halo:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	halo:SetBlendMode("ADD")
	halo:SetVertexColor(1.0, 0.85, 0.30, 0.72)
	p._halo = halo

	local bg = p:CreateTexture(nil, "BACKGROUND", nil, 0)
	bg:SetSize(24, 24)
	bg:SetPoint("CENTER", 0, 0)
	bg:SetTexture(DARK_BG)
	bg:SetVertexColor(0.08, 0.06, 0.04, 0.90)
	if p.CreateMaskTexture then
		local mask = p:CreateMaskTexture()
		if mask and mask.SetTexture then
			mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetAllPoints(bg)
			if bg.AddMaskTexture then bg:AddMaskTexture(mask) end
		end
	end
	p._bg = bg

	local ico = p:CreateTexture(nil, "ARTWORK", nil, 1)
	ico:SetSize(20, 20)
	ico:SetPoint("CENTER", 0, 0)
	p._ico = ico

	local ring = p:CreateTexture(nil, "OVERLAY", nil, 1)
	ring:SetSize(46, 46)
	ring:SetPoint("TOPLEFT", p, "TOPLEFT", -1, 1)
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	ring:SetVertexColor(1.0, 0.86, 0.35, 0.96)
	p._ring = ring

	p:SetScript("OnEnter", function(self)
		local info = ns.mapPin
		if not info or not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:ClearLines()
		GameTooltip:AddLine(T(info.title or L("Zindan Kitabı", "Dungeon Book")), C_TITLE[1], C_TITLE[2], C_TITLE[3])
		if info.sub and info.sub ~= "" then
			GameTooltip:AddLine(T(info.sub), 0.72, 0.90, 1.0, true)
		end
		GameTooltip:AddLine(T(Core.getMapName(info.mapID) .. " (" .. Util.formatCoords(info.nx, info.ny) .. ")"), 0.88, 0.84, 0.74)
		GameTooltip:AddLine(T(L("<Sağ tık: Harita işaretini temizle>", "<Right-click: Clear map pin>")), 0.10, 1.00, 0.10)
		GameTooltip:Show()
	end)
	p:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	p:SetScript("OnClick", function(_, btn)
		if btn == "RightButton" then
			if GameTooltip then GameTooltip:Hide() end
			Core.clearWaypoint(true)
		end
	end)
	p:Hide()
	W.mapPin = p
	return p
end

function UI.updateMapPin()
	ensureMapPinHooks()
	local info = ns.mapPin
	if not info or Core.hasNavigator() or not WorldMapFrame or not (WorldMapFrame.IsShown and WorldMapFrame:IsShown()) then
		if W.mapPin then W.mapPin:Hide() end
		return
	end
	local curMap = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID() or nil
	if curMap ~= info.mapID then
		if W.mapPin then W.mapPin:Hide() end
		return
	end
	local p = ensureMapPin()
	if not p then return end
	local canvas = getMapCanvas()
	local cw = canvas and canvas.GetWidth and num(canvas:GetWidth()) or 0
	local ch = canvas and canvas.GetHeight and num(canvas:GetHeight()) or 0
	if cw <= 1 or ch <= 1 then
		cw, ch = 1002, 668
	end

	local kind = info.kind or "pin"
	p._kind = kind
	if p._ico.SetTexCoord then p._ico:SetTexCoord(0, 1, 0, 1) end -- an atlas set earlier leaves its own cut-out behind
	if kind == "dungeon" then
		setTextureOrAtlas(p._ico, "Dungeon", "Interface\\Minimap\\Dungeon_Icon")
		p._ico:SetSize(22, 22)
		p._ico:SetVertexColor(1, 1, 1, 1)
		p._halo:SetVertexColor(0.35, 0.82, 1.0, 0.78)
	elseif kind == "raid" then
		setTextureOrAtlas(p._ico, "Raid", "Interface\\Minimap\\Raid_Icon")
		p._ico:SetSize(22, 22)
		p._ico:SetVertexColor(1, 1, 1, 1)
		p._halo:SetVertexColor(0.35, 0.96, 0.45, 0.78)
	elseif kind == "questTurnIn" then
		p._ico:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
		p._ico:SetSize(20, 20)
		p._ico:SetVertexColor(1, 1, 1, 1)
		p._halo:SetVertexColor(0.36, 0.98, 0.48, 0.80)
	elseif kind == "questActive" then
		p._ico:SetTexture("Interface\\GossipFrame\\IncompleteQuestIcon")
		p._ico:SetSize(20, 20)
		p._ico:SetVertexColor(0.45, 0.88, 1.0, 1)
		p._halo:SetVertexColor(0.38, 0.84, 1.0, 0.78)
	elseif kind == "questChain" then
		p._ico:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
		p._ico:SetSize(20, 20)
		p._ico:SetVertexColor(1.0, 0.76, 0.28, 1)
		p._halo:SetVertexColor(1.0, 0.68, 0.22, 0.82)
	else
		p._ico:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
		p._ico:SetSize(20, 20)
		p._ico:SetVertexColor(1, 1, 1, 1)
		p._halo:SetVertexColor(1.0, 0.88, 0.26, 0.82)
	end

	p:ClearAllPoints()
	p:SetPoint("CENTER", canvas, "TOPLEFT", (info.nx or 0.5) * cw, -(info.ny or 0.5) * ch)
	p:Show()
end

function UI.refreshAll()
	UI.updateMinimapButton()
	UI.updateDungeonTracker()
	UI.updateMapPin()
	if ns.RunUI and ns.RunUI.refreshAll then ns.RunUI.refreshAll() end
	if ns.EditMode then ns.EditMode.refreshTexts() end
end

function UI.init()
	buildMinimapButton()
	H.buildDungeonTracker()
	UI.updateDungeonTracker()
end
