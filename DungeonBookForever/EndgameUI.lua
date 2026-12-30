local _, ns = ...

local EndgameUI = {}
ns.EndgameUI = EndgameUI

local Core = ns.Core
local Util = ns.Util
local L, T = ns.L, ns.T

local function H() return ns.UI and ns.UI.H end

local S = {
	realsMode = "vendor",      -- "vendor" | "track"
	tiersMode = "sets",        -- "sets" | "chain" | "tokens"
	selectedClass = nil,       -- nil -> player's own class, or "ALL" or classFile
	collapsedReals = {},       -- [dungeonKey] = true
	collapsedTiers = {},       -- [tierKey] = true
}

local W = {
	classMenu = nil,
	classCatcher = nil,
}

local SLOT_TR = {
	Head = "Baş", Shoulder = "Omuz", Chest = "Göğüs", Wrist = "Bilek",
	Hands = "El", Waist = "Bel", Legs = "Bacak", Feet = "Ayak",
	Finger = "Yüzük", Back = "Sırt", Trinket = "Tılsım", Relic = "Kalıntı",
	Crate = "Sandık", Neck = "Boyun", Misc = "Diğer",
}

local function locSlot(sl)
	if not sl or sl == "" then return "" end
	if ns.isTr() and SLOT_TR[sl] then return SLOT_TR[sl] end
	return sl
end

local function formatSlotSub(sl, sub)
	local sTxt = locSlot(sl)
	local subTbl = sub and sub > 0 and ns.ARMOR_SUB_LABEL and ns.ARMOR_SUB_LABEL[sub]
	if subTbl and sl ~= "Back" then
		return sTxt .. ", " .. L(subTbl[1], subTbl[2])
	end
	return sTxt
end

local function classHex(cf)
	local c = ns.CLASS_RGB and ns.CLASS_RGB[cf]
	if c and H() and H().rgbHex then return H().rgbHex(c[1], c[2], c[3]) end
	return "|cffffd700"
end

local function getEffectiveClass()
	if S.selectedClass then return S.selectedClass end
	return Core.getPlayerClass() or "MAGE"
end

-- "Boss — Dungeon" or a plain boss name -> the boss, when the dungeon really has one of that name (not trash, not a quest)
local function bossFromSource(src, dungeonKey)
	if type(src) ~= "string" or src == "" then return nil end
	local dash = src:find(" — ", 1, true)
	local boss = dash and src:sub(1, dash - 1) or src
	local loot = dungeonKey and Core.getDungeonLoot(dungeonKey)
	if loot and loot.bosses then
		for _, b in ipairs(loot.bosses) do
			if b.n == boss then return boss end
		end
		return nil
	end
	return (dash and not boss:find("Trash", 1, true)) and boss or nil
end

local function dungeonNameOf(dungeonKey)
	local loot = dungeonKey and Core.getDungeonLoot(dungeonKey)
	return loot and loot.name or nil
end

local function showNpcTip(owner, name, npcId)
	local h = H()
	if not (npcId and h.showTipPortrait and GameTooltip) then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:ClearLines()
	GameTooltip:AddLine(T(name or ""), h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	GameTooltip:Show()
	h.showTipPortrait(owner, npcId, "RIGHT") -- hangs on the tooltip
end

local function hideNpcTip()
	local h = H()
	if h.hideTipPortrait then h.hideTipPortrait() end
	if GameTooltip then GameTooltip:Hide() end
end

local function openLootContextOrAction(row, itemInfo, btn, fallbackClickFn)
	local h = H()
	if btn == "RightButton" then
		h.hideLootTooltip()
		if ns.RunUI and ns.RunUI.openLootMenu then
			ns.RunUI.openLootMenu(row, itemInfo)
		end
		return
	end
	if Core.tryLinkItemToChat(itemInfo.itemID, itemInfo.name, itemInfo.quality) then return end
	if IsControlKeyDown and IsControlKeyDown() then
		if type(_G.DressUpItemLink) == "function" then
			pcall(_G.DressUpItemLink, itemInfo.link or ("item:" .. tostring(itemInfo.itemID)))
		end
		return
	end
	if IsShiftKeyDown and IsShiftKeyDown() then
		h.toggleLootCompareForRow(row, itemInfo)
		return
	end
	if fallbackClickFn then fallbackClickFn() end
end

-- ---------------------------------------------------------------------------------------------
-- Class Selector Dropdown Menu (DungeonBookForeverClassMenu, Esc & click-outside closed)

function EndgameUI.closeClassMenu()
	if W.classMenu then W.classMenu:Hide() end
	if W.classCatcher then W.classCatcher:Hide() end
end

local function buildClassMenu()
	if W.classMenu then return W.classMenu end
	local h = H()
	local catcher = CreateFrame("Button", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN_DIALOG")
	catcher:SetFrameLevel(90)
	catcher:EnableMouse(true)
	catcher:RegisterForClicks("AnyDown")
	catcher:SetScript("OnClick", EndgameUI.closeClassMenu)
	catcher:Hide()
	W.classCatcher = catcher

	local m = CreateFrame("Frame", "DungeonBookForeverClassMenu", UIParent, h.BD)
	m:SetFrameStrata("FULLSCREEN_DIALOG")
	m:SetFrameLevel(100)
	m:SetClampedToScreen(true)
	m:EnableMouse(true)
	h.solidBack(m)
	if m.SetBackdrop then
		m:SetBackdrop({
			bgFile = h.DARK_BG, edgeFile = h.TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 12,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		m:SetBackdropColor(0.06, 0.05, 0.04, 0.96)
		h.themed(m, m, 0.82, 0.68, 0.34, 0.95)
	end
	m:SetScript("OnHide", function() if W.classCatcher then W.classCatcher:Hide() end end)
	if UISpecialFrames and tinsert then tinsert(UISpecialFrames, "DungeonBookForeverClassMenu") end

	m._rows = {}
	local opts = { { key = "ALL", label = nil } }
	for _, cf in ipairs(ns.CLASS_ORDER or {}) do
		opts[#opts + 1] = { key = cf, label = (ns.CLASS_LABEL and ns.CLASS_LABEL[cf]) or cf }
	end

	local y = -6
	for i, o in ipairs(opts) do
		local b = CreateFrame("Button", nil, m)
		b:SetSize(136, 20)
		b:SetPoint("TOPLEFT", m, "TOPLEFT", 6, y)
		b:RegisterForClicks("LeftButtonUp")
		local hl = b:CreateTexture(nil, "BACKGROUND")
		hl:SetAllPoints(b)
		hl:SetTexture(h.QL_HL)
		hl:SetBlendMode("ADD")
		hl:SetVertexColor(1.0, 0.85, 0.36, 0.38)
		hl:Hide()
		b._hl = hl
		local ico = b:CreateTexture(nil, "ARTWORK")
		ico:SetSize(14, 14)
		ico:SetPoint("LEFT", b, "LEFT", 6, 0)
		if o.key == "ALL" then
			ico:SetTexture("Interface\\Icons\\INV_Helmet_24")
		else
			ico:SetTexture((ns.CLASS_ICON and ns.CLASS_ICON[o.key]) or "Interface\\Icons\\INV_Helmet_24")
		end
		if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
		local fs = h.makeText(b, 11, h.FONT, h.C_PARCH[1], h.C_PARCH[2], h.C_PARCH[3])
		fs:SetPoint("LEFT", ico, "RIGHT", 6, 0)
		fs:SetPoint("RIGHT", b, "RIGHT", -6, 0)
		fs:SetJustifyH("LEFT")
		b._label = fs
		b._classKey = o.key
		b:SetScript("OnEnter", function(self) self._hl:Show() end)
		b:SetScript("OnLeave", function(self) self._hl:Hide() end)
		b:SetScript("OnClick", function(self)
			S.selectedClass = self._classKey
			EndgameUI.closeClassMenu()
			if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
		end)
		m._rows[i] = b
		y = y - 20
	end
	m:SetSize(148, math.abs(y) + 6)
	m:Hide()
	W.classMenu = m
	return m
end

-- oneClass: the page shows one class at a time, so the menu has no "All Classes"
local function toggleClassMenu(anchor, oneClass)
	local m = buildClassMenu()
	if m:IsShown() then
		EndgameUI.closeClassMenu()
		return
	end
	local cur = getEffectiveClass()
	local myCls = Core.getPlayerClass()
	if oneClass and cur == "ALL" then cur = myCls end
	local y = -6
	for _, b in ipairs(m._rows) do
		local k = b._classKey
		local show = not (oneClass and k == "ALL")
		b:SetShown(show)
		if show then
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", m, "TOPLEFT", 6, y)
			y = y - 20
		end
		local txt
		if k == "ALL" then
			txt = L("Tüm Sınıflar", "All Classes")
		else
			local nm = (ns.CLASS_LABEL and ns.CLASS_LABEL[k]) or k
			txt = classHex(k) .. nm .. "|r" .. (k == myCls and (" |cff888888(" .. L("Sen", "You") .. ")|r") or "")
		end
		if k == cur then txt = "|cffffd700>|r " .. txt end
		b._label:SetText(T(txt))
	end
	m:SetHeight(6 - y)
	m:ClearAllPoints()
	if oneClass then
		m:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
	else
		m:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
	end
	if W.classCatcher then W.classCatcher:Show() end
	m:Show()
	if m.Raise then m:Raise() end
end

-- ---------------------------------------------------------------------------------------------
-- Shared Pooled Endgame Pane (inside DungeonBookForeverFrame._endgamePane)

local function ensureEndgameWidgets(g)
	local ep = g._endgamePane
	if ep._built then return ep end
	local h = H()

	-- 1. Undermine Reals Top Bar (40px)
	local rBar = CreateFrame("Frame", nil, ep)
	rBar:SetPoint("TOPLEFT", ep, "TOPLEFT", 10, -6)
	rBar:SetPoint("TOPRIGHT", ep, "TOPRIGHT", -10, -6)
	rBar:SetHeight(36)

	local rIco = rBar:CreateTexture(nil, "ARTWORK")
	rIco:SetSize(24, 24)
	rIco:SetPoint("LEFT", rBar, "LEFT", 2, 0)
	rIco:SetTexture(133799)
	if rIco.SetTexCoord then rIco:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	rBar._ico = rIco

	local rTitle = h.makeText(rBar, 13, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	rTitle:SetPoint("LEFT", rIco, "RIGHT", 8, 0)
	rTitle:SetJustifyH("LEFT")
	rBar._title = rTitle

	local rOnly = h.makeCamelotCheck(rBar, L("Sadece benim için", "Only for me"), function(self)
		if ns.db then ns.db.lootOnlyForMe = self:GetChecked() and true or false end
		if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
	end)
	rOnly:SetSize(15, 15)
	rOnly:SetPoint("RIGHT", rBar, "RIGHT", -114, 0)
	if rOnly.SetHitRectInsets then rOnly:SetHitRectInsets(0, -110, -2, -2) end
	rBar._onlyChk = rOnly

	local rCompact = h.makeCamelotButton(rBar, 96, 22, L("Kompakt", "Compact"), function()
		if ns.db then ns.db.realsCompact = not (ns.db.realsCompact == true) end
		if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
	end)
	rCompact:SetPoint("RIGHT", rOnly, "LEFT", -10, 0)
	rBar._compactBtn = rCompact

	local rTrack = h.makeCamelotButton(rBar, 134, 22, L("Realları Takip Et", "Track Reals"), function()
		S.realsMode = (S.realsMode == "track") and "vendor" or "track"
		ep._scroll:SetVerticalScroll(0)
		if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
	end)
	rTrack:SetPoint("RIGHT", rCompact, "LEFT", -8, 0)
	rBar._trackBtn = rTrack

	rBar:Hide()
	ep._realsBar = rBar

	-- 2. Tier Sets Top Bar (40px)
	local tBar = CreateFrame("Frame", nil, ep)
	tBar:SetPoint("TOPLEFT", ep, "TOPLEFT", 10, -6)
	tBar:SetPoint("TOPRIGHT", ep, "TOPRIGHT", -10, -6)
	tBar:SetHeight(36)

	local tTitle = h.makeText(tBar, 13, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	tTitle:SetPoint("LEFT", tBar, "LEFT", 4, 0)
	tTitle:SetJustifyH("LEFT")
	tBar._title = tTitle

	local tClsBtn = h.makeCamelotButton(tBar, 118, 22, L("Sınıf Seç", "Show Classes"), function(self)
		toggleClassMenu(self)
	end)
	tClsBtn:SetPoint("RIGHT", tBar, "RIGHT", -2, 0)
	tBar._classBtn = tClsBtn

	local tCompact = h.makeCamelotButton(tBar, 88, 22, L("Kompakt", "Compact"), function()
		if ns.db then ns.db.tiersCompact = not (ns.db.tiersCompact == true) end
		if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
	end)
	tCompact:SetPoint("RIGHT", tClsBtn, "LEFT", -6, 0)
	tBar._compactBtn = tCompact

	local tTokBtn = h.makeCamelotButton(tBar, 124, 22, L("T1 Token Görevleri", "T1 Token Quests"), function()
		S.tiersMode = (S.tiersMode == "tokens") and "sets" or "tokens"
		ep._scroll:SetVerticalScroll(0)
		if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
	end)
	tTokBtn:SetPoint("RIGHT", tCompact, "LEFT", -6, 0)
	tBar._tokensBtn = tTokBtn

	local tChainBtn = h.makeCamelotButton(tBar, 152, 22, L("T0.5 Zinciri", "T0.5 Chain"), function()
		S.tiersMode = (S.tiersMode == "chain") and "sets" or "chain"
		ep._scroll:SetVerticalScroll(0)
		if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
	end)
	tChainBtn:SetPoint("RIGHT", tTokBtn, "LEFT", -6, 0)
	tBar._chainBtn = tChainBtn

	tBar:Hide()
	ep._tiersBar = tBar

	-- 3. Favourite Items Wishlist Top Bar (when user switches Favourites sub-mode to Items)
	local fBar = CreateFrame("Frame", nil, ep)
	fBar:SetPoint("TOPLEFT", ep, "TOPLEFT", 10, -6)
	fBar:SetPoint("TOPRIGHT", ep, "TOPRIGHT", -10, -6)
	fBar:SetHeight(36)
	local fTitle = h.makeText(fBar, 13, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	fTitle:SetPoint("LEFT", fBar, "LEFT", 4, 0)
	fBar._title = fTitle
	local fBack = h.makeCamelotButton(fBar, 136, 22, L("< Favori Zindanlar", "< Favourite Dungeons"), function()
		if ns.UI and ns.UI.openDungeonGuideFavDungeons then ns.UI.openDungeonGuideFavDungeons() end
	end)
	fBack:SetPoint("RIGHT", fBar, "RIGHT", -2, 0)
	fBar._backBtn = fBack
	fBar:Hide()
	ep._favBar = fBar

	-- 4. BiS: class and spec above the line, the range below it
	local bBar = CreateFrame("Frame", nil, ep)
	bBar:SetPoint("TOPLEFT", ep, "TOPLEFT", 10, -6)
	bBar:SetPoint("TOPRIGHT", ep, "TOPRIGHT", -10, -6)
	bBar:SetHeight(36)
	local function repaintBis()
		ep._scroll:SetVerticalScroll(0)
		if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
	end
	local bClass = h.makeCamelotButton(bBar, 118, 22, L("Sınıf Seç", "Show Classes"), function(self)
		toggleClassMenu(self, true)
	end)
	bClass:SetPoint("LEFT", bBar, "LEFT", 2, 0)
	bBar._classBtn = bClass
	bBar._specTabs = {}
	for i = 1, 4 do
		local tab = h.makeNativeTextTab(bBar, "", 11, function(self)
			ns.Bis.setSpecKey(self._classFile, self._specKey)
			repaintBis()
		end)
		tab:SetPoint("LEFT", i == 1 and bClass or bBar._specTabs[i - 1], "RIGHT", i == 1 and 14 or 6, 0)
		bBar._specTabs[i] = tab
	end
	local function bisCheck(parent, field)
		local chk = h.makeCamelotCheck(parent, "", function(self)
			if ns.db then ns.db[field] = self:GetChecked() and true or false end
			repaintBis()
		end)
		chk:SetSize(15, 15)
		return chk
	end
	bBar._markChk = bisCheck(bBar, "bisMarks")
	bBar:Hide()
	ep._bisBar = bBar

	local bSub = CreateFrame("Frame", nil, ep)
	bSub:SetPoint("TOPLEFT", ep, "TOPLEFT", 10, -50)
	bSub:SetPoint("TOPRIGHT", ep, "TOPRIGHT", -10, -50)
	bSub:SetHeight(24)
	bSub._rangeTabs = {}
	for i, range in ipairs(ns.Bis and ns.Bis.RANGES or {}) do
		local tab = h.makeNativeTextTab(bSub, "", 11, function(self)
			ns.Bis.setRange(self._range)
			repaintBis()
		end)
		tab._range = range
		bSub._rangeTabs[i] = tab
	end
	bSub._dungeonChk = bisCheck(bSub, "bisDungeonOnly")
	bSub._est = h.makeText(bSub, 11, h.FONT, 1.0, 0.62, 0.26)
	bSub:Hide()
	ep._bisSub = bSub

	h.makeQuestLogDivider(ep, -44)

	local scr = CreateFrame("ScrollFrame", nil, ep)
	scr:SetPoint("TOPLEFT", ep, "TOPLEFT", 8, -48)
	scr:SetPoint("BOTTOMRIGHT", ep, "BOTTOMRIGHT", -20, 8)
	local ch = CreateFrame("Frame", nil, scr)
	ch:SetSize(736, 200)
	scr:SetScrollChild(ch)
	ep._scroll, ep._child = scr, ch
	local note = h.makeText(ch, 10, h.FONT, 0.78, 0.76, 0.68)
	note:SetWidth(712)
	note:SetJustifyH("LEFT")
	if note.SetWordWrap then note:SetWordWrap(true) end
	note:Hide()
	if note.SetSpacing then note:SetSpacing(2) end
	ep._bisNote = note
	local heads = {}
	for i, x in ipairs({ 12, 152, 584 }) do
		local fs = h.makeText(ch, 10, h.FONT, 0.62, 0.58, 0.50)
		fs:SetPoint("TOPLEFT", ch, "TOPLEFT", x, -3)
		heads[i] = fs
	end
	ep._bisHeads = heads
	ep._bar, ep._syncBar = h.attachNativeScrollBar(scr, ep)
	if ep._bar then
		ep._bar:ClearAllPoints()
		ep._bar:SetPoint("TOPLEFT", scr, "TOPRIGHT", 1, -2)
		ep._bar:SetPoint("BOTTOMLEFT", scr, "BOTTOMRIGHT", 1, 2)
	end

	-- Reusable Vendor / NPC Action Banner (Pix Xizzix in Booty Bay OR Loren Ravenlock in Mount Hyjal)
	local npcBanner = CreateFrame("Button", nil, ch, h.BD)
	npcBanner:SetSize(732, 46)
	npcBanner:RegisterForClicks("LeftButtonUp")
	if npcBanner.SetBackdrop then
		npcBanner:SetBackdrop({
			bgFile = h.DARK_BG, edgeFile = h.TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 10,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		npcBanner:SetBackdropColor(0.08, 0.06, 0.04, 0.88)
		h.themed(npcBanner, ep, 0.76, 0.60, 0.28, 0.90)
	end
	local nHl = npcBanner:CreateTexture(nil, "BACKGROUND", nil, 0)
	nHl:SetAllPoints(npcBanner)
	nHl:SetTexture(h.QL_HL)
	nHl:SetBlendMode("ADD")
	nHl:SetVertexColor(1.0, 0.85, 0.36, 0.26)
	nHl:Hide()
	npcBanner._hl = nHl

	local nIco = npcBanner:CreateTexture(nil, "ARTWORK")
	nIco:SetSize(32, 32)
	nIco:SetPoint("LEFT", npcBanner, "LEFT", 8, 0)
	if nIco.SetTexCoord then nIco:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	npcBanner._ico = nIco

	local nPin = h.makeText(npcBanner, 10, h.FONT, 0.38, 0.96, 0.52)
	nPin:SetPoint("RIGHT", npcBanner, "RIGHT", -10, 0)
	nPin:SetJustifyH("RIGHT")
	npcBanner._pin = nPin

	local nTitle = h.makeText(npcBanner, 12, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	nTitle:SetPoint("TOPLEFT", nIco, "TOPRIGHT", 10, -2)
	nTitle:SetPoint("RIGHT", nPin, "LEFT", -8, 0)
	nTitle:SetJustifyH("LEFT")
	npcBanner._title = nTitle

	local nSub = h.makeText(npcBanner, 10, h.FONT, 0.78, 0.76, 0.68)
	nSub:SetPoint("TOPLEFT", nTitle, "BOTTOMLEFT", 0, -2)
	nSub:SetPoint("RIGHT", nPin, "LEFT", -8, 0)
	nSub:SetJustifyH("LEFT")
	npcBanner._sub = nSub

	npcBanner:SetScript("OnEnter", function(self)
		self._hl:Show()
		showNpcTip(self, self._label, self._npcId)
	end)
	npcBanner:SetScript("OnLeave", function(self)
		self._hl:Hide()
		hideNpcTip()
	end)
	npcBanner:SetScript("OnClick", function(self)
		if self._mapID and self._nx and self._ny then
			Core.setWaypoint(self._mapID, self._nx, self._ny, self._label or "NPC", {
				title = self._label or "NPC",
				sub = self._subLabel or "",
				kind = "questAvail",
			})
			if not Core.hasNavigator() and not (InCombatLockdown and InCombatLockdown()) then
				if g:IsShown() then g:Hide() end
				Core.showMap(self._mapID, true)
			end
		end
	end)
	npcBanner:Hide()
	ep._npcBanner = npcBanner

	local empty = h.makeText(ch, 12, h.FONT, h.C_PARCH[1], h.C_PARCH[2], h.C_PARCH[3])
	empty:SetPoint("TOPLEFT", ch, "TOPLEFT", 12, -16)
	empty:SetWidth(700)
	empty:SetJustifyH("LEFT")
	empty:Hide()
	ep._empty = empty

	ep._vendorCards = {}
	ep._secHeaders = {}
	ep._bossChips = {}
	ep._tierCards = {}
	ep._listRows = {}
	ep._bisRows = {}
	ep._built = true
	return ep
end

-- ---------------------------------------------------------------------------------------------
-- Pooled Widget Factories (Zero GC churn across repaints)

local function getVendorCard(ep, idx)
	local c = ep._vendorCards[idx]
	if c then return c end
	local h = H()
	c = CreateFrame("Button", nil, ep._child, h.BD)
	c:SetSize(362, 52)
	c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	if c.SetBackdrop then
		c:SetBackdrop({
			bgFile = h.DARK_BG, edgeFile = h.TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 10,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		c:SetBackdropColor(0.07, 0.06, 0.05, 0.88)
		h.themed(c, ep, 0.42, 0.34, 0.22, 0.90)
	end
	local hl = c:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(c)
	hl:SetTexture(h.QL_HL)
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1.0, 0.85, 0.36, 0.28)
	hl:Hide()
	c._hl = hl

	local ico = c:CreateTexture(nil, "ARTWORK")
	ico:SetSize(34, 34)
	ico:SetPoint("LEFT", c, "LEFT", 8, 0)
	if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	c._ico = ico

	local coin = c:CreateTexture(nil, "ARTWORK")
	coin:SetSize(16, 16)
	coin:SetPoint("RIGHT", c, "RIGHT", -10, 0)
	coin:SetTexture(133799)
	if coin.SetTexCoord then coin:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	c._coin = coin

	local cost = h.makeText(c, 12, h.NUM_FONT, 1.0, 0.86, 0.32)
	cost:SetPoint("RIGHT", coin, "LEFT", -4, 0)
	cost:SetJustifyH("RIGHT")
	c._cost = cost

	local name = h.makeText(c, 11, h.FONT, 1, 1, 1)
	name:SetPoint("TOPLEFT", ico, "TOPRIGHT", 8, -2)
	name:SetPoint("RIGHT", cost, "LEFT", -8, 0)
	name:SetJustifyH("LEFT")
	if name.SetWordWrap then name:SetWordWrap(false) end
	c._name = name

	local sub = h.makeText(c, 10, h.FONT, 0.72, 0.68, 0.60)
	sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
	sub:SetPoint("RIGHT", cost, "LEFT", -8, 0)
	sub:SetJustifyH("LEFT")
	if sub.SetWordWrap then sub:SetWordWrap(false) end
	c._sub = sub

	c:SetScript("OnEnter", function(self)
		self._hl:Show()
		if self._tipInfo then h.showLootItemTip(self, self._tipInfo, false) end
	end)
	c:SetScript("OnLeave", function(self)
		self._hl:Hide()
		h.hideLootTooltip()
	end)
	c:SetScript("OnClick", function(self, btn)
		if self._tipInfo then
			openLootContextOrAction(self, self._tipInfo, btn, nil)
		end
	end)
	ep._vendorCards[idx] = c
	return c
end

local function getSecHeader(ep, idx, rowW)
	local r = ep._secHeaders[idx]
	if r then
		if r._ico.SetTexCoord then r._ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end -- undo an atlas from the last paint
		r:SetWidth(rowW)
		return r
	end
	local h = H()
	r = CreateFrame("Button", nil, ep._child)
	r:SetSize(rowW, 25)
	r:RegisterForClicks("LeftButtonUp")
	if h.attachSectionChrome then h.attachSectionChrome(r) end

	local hl = r:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(r)
	hl:SetTexture(h.QL_HL)
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1.0, 0.85, 0.36, 0.25)
	hl:Hide()
	r._hl = hl

	local ico = r:CreateTexture(nil, "ARTWORK")
	ico:SetSize(15, 15)
	ico:SetPoint("LEFT", r, "LEFT", 10, 0)
	if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	r._ico = ico

	local right = h.makeText(r, 10, h.FONT, 0.86, 0.82, 0.72)
	right:SetPoint("RIGHT", r, "RIGHT", -10, 0)
	right:SetJustifyH("RIGHT")
	r._right = right

	local title = h.makeText(r, 11, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	title:SetPoint("LEFT", ico, "RIGHT", 6, 0)
	title:SetPoint("RIGHT", right, "LEFT", -8, 0)
	title:SetJustifyH("LEFT")
	if title.SetWordWrap then title:SetWordWrap(false) end
	r._title = title

	r:SetScript("OnEnter", function(self) self._hl:Show() end)
	r:SetScript("OnLeave", function(self) self._hl:Hide() end)
	r:SetScript("OnClick", function(self)
		if self._onClick then self._onClick(self) end
	end)
	ep._secHeaders[idx] = r
	return r
end

local function getBossChip(ep, idx)
	local b = ep._bossChips[idx]
	if b then return b end
	local h = H()
	b = CreateFrame("Button", nil, ep._child)
	b:SetSize(358, 20)
	b:RegisterForClicks("LeftButtonUp")
	local hl = b:CreateTexture(nil, "BACKGROUND")
	hl:SetAllPoints(b)
	hl:SetTexture(h.QL_HL)
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1.0, 0.85, 0.36, 0.22)
	hl:Hide()
	b._hl = hl
	local lbl = h.makeText(b, 10, h.FONT, h.C_PARCH[1], h.C_PARCH[2], h.C_PARCH[3])
	lbl:SetPoint("LEFT", b, "LEFT", 12, 0)
	lbl:SetPoint("RIGHT", b, "RIGHT", -8, 0)
	lbl:SetJustifyH("LEFT")
	if lbl.SetWordWrap then lbl:SetWordWrap(false) end
	b._label = lbl
	b:SetScript("OnEnter", function(self)
		self._hl:Show()
		showNpcTip(self, self._bossName or self._label:GetText(), self._npcId)
	end)
	b:SetScript("OnLeave", function(self)
		self._hl:Hide()
		hideNpcTip()
	end)
	b:SetScript("OnClick", function(self)
		if self._dungeonKey and ns.UI and ns.UI.openDungeonItem then
			ns.UI.openDungeonItem(self._dungeonKey, nil, self._bossName)
		end
	end)
	ep._bossChips[idx] = b
	return b
end

local function getTierCard(ep, idx)
	local c = ep._tierCards[idx]
	if c then return c end
	local h = H()
	c = CreateFrame("Button", nil, ep._child, h.BD)
	c:SetSize(363, 48)
	c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	if c.SetBackdrop then
		c:SetBackdrop({
			bgFile = h.DARK_BG, edgeFile = h.TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 8,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		})
		c:SetBackdropColor(0.06, 0.05, 0.04, 0.84)
		h.themed(c, ep, 0.36, 0.30, 0.20, 0.82)
	end
	local hl = c:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(c)
	hl:SetTexture(h.QL_HL)
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1.0, 0.85, 0.36, 0.28)
	hl:Hide()
	c._hl = hl

	local pic = h.makeQualityIcon(c, 38)
	pic:SetPoint("LEFT", c, "LEFT", 5, 0)
	c._icoWrap, c._ico, c._badge = pic, pic._ico, pic._badge

	local name = h.makeText(c, 12, h.FONT, 1, 1, 1)
	name:SetPoint("TOPLEFT", c, "TOPLEFT", 51, -8)
	name:SetWidth(304)
	name:SetJustifyH("LEFT")
	c._name = name

	local src = h.makeText(c, 10, h.FONT, 0.76, 0.72, 0.64)
	src:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
	src:SetWidth(304)
	src:SetJustifyH("LEFT")
	if src.SetWordWrap then src:SetWordWrap(true) end
	c._src = src

	c:SetScript("OnEnter", function(self)
		self._hl:Show()
		if self._tipInfo then h.showLootItemTip(self, self._tipInfo, false) end
	end)
	c:SetScript("OnLeave", function(self)
		self._hl:Hide()
		h.hideLootTooltip()
	end)
	c:SetScript("OnClick", function(self, btn)
		if self._tipInfo then
			openLootContextOrAction(self, self._tipInfo, btn, self._onLeftClick)
		end
	end)
	ep._tierCards[idx] = c
	return c
end

local function getListRow(ep, idx, rowW)
	local r = ep._listRows[idx]
	if r then r:SetWidth(rowW); return r end
	local h = H()
	r = CreateFrame("Button", nil, ep._child)
	r:SetSize(rowW, 26)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local rail = r:CreateTexture(nil, "BACKGROUND", nil, -1)
	rail:SetWidth(2)
	rail:SetPoint("TOPLEFT", r, "TOPLEFT", 1, -2)
	rail:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 1, 2)
	rail:SetTexture(h.FLAT_TEX or "Interface\\ChatFrame\\ChatFrameBackground")
	rail:Hide()
	r._rail = rail

	local wash = r:CreateTexture(nil, "BACKGROUND", nil, -2)
	wash:SetAllPoints(r)
	wash:SetTexture(h.FLAT_TEX or "Interface\\ChatFrame\\ChatFrameBackground")
	wash:Hide()
	r._wash = wash

	local hl = r:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(r)
	hl:SetTexture(h.QL_HL)
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1.0, 0.85, 0.36, 0.28)
	hl:Hide()
	r._hl = hl

	local ico = r:CreateTexture(nil, "ARTWORK")
	ico:SetSize(18, 18)
	ico:SetPoint("LEFT", r, "LEFT", 8, 0)
	if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	r._ico = ico

	local right = h.makeText(r, 10, h.FONT, 0.86, 0.82, 0.72)
	right:SetPoint("RIGHT", r, "RIGHT", -8, 0)
	right:SetJustifyH("RIGHT")
	r._right = right

	local left = h.makeText(r, 11, h.FONT, h.C_PARCH[1], h.C_PARCH[2], h.C_PARCH[3])
	left:SetPoint("LEFT", ico, "RIGHT", 6, 0)
	left:SetPoint("RIGHT", right, "LEFT", -8, 0)
	left:SetJustifyH("LEFT")
	if left.SetWordWrap then left:SetWordWrap(false) end
	r._left = left

	r:SetScript("OnEnter", function(self)
		self._hl:Show()
		if self._tipInfo then h.showLootItemTip(self, self._tipInfo, false) end
	end)
	r:SetScript("OnLeave", function(self)
		self._hl:Hide()
		h.hideLootTooltip()
	end)
	r:SetScript("OnClick", function(self, btn)
		if self._tipInfo then
			openLootContextOrAction(self, self._tipInfo, btn, self._onLeftClick)
		elseif self._onLeftClick then
			self._onLeftClick()
		end
	end)
	ep._listRows[idx] = r
	return r
end

local function paintRowRail(r, col)
	local h = H()
	if not col then
		r._rail:Hide()
		r._wash:Hide()
		return
	end
	r._rail:SetVertexColor(col[1], col[2], col[3], 0.90)
	r._rail:Show()
	if h.setHorizontalGradient then
		h.setHorizontalGradient(r._wash, col[1] * 0.40, col[2] * 0.40, col[3] * 0.40, 0.16, col[1] * 0.12, col[2] * 0.12, col[3] * 0.12, 0.0)
		r._wash:Show()
	else
		r._wash:Hide()
	end
end

-- ---------------------------------------------------------------------------------------------
-- Screen Renderers: Undermine Reals, Tier Sets & Favourite Items Wishlist

local function paintUndermineReals(g, ep, query)
	local h = H()
	local rowW = 732
	local rInfo = Core.getUndermineRealInfo()
	local daily = Core.getDailyRealsProgress()
	local compact = ns.db and ns.db.realsCompact == true
	local onlyMe = ns.db and ns.db.lootOnlyForMe == true
	local q = (type(query) == "string" and query:lower()) or ""

	ep._realsBar:Show()
	ep._realsBar._ico:SetTexture(rInfo.icon or 133799)
	local countCol = (rInfo.count >= (rInfo.maxCap or 165)) and "|cff47e66b" or "|cffffd700"
	ep._realsBar._title:SetText(T(rInfo.name .. "   " .. countCol .. tostring(rInfo.count) .. " / " .. tostring(rInfo.maxCap or 165) .. "|r"))
	h.setButtonText(ep._realsBar._trackBtn, S.realsMode == "track"
		and L("< Satıcı Eşyaları", "< Vendor Items")
		or string.format(L("Takip (%d/%d)", "Track Reals (%d/%d)"), daily.killedTotal, daily.bossTotal))
	h.setButtonText(ep._realsBar._compactBtn, compact and L("Kart Görünümü", "Card View") or L("Kompakt", "Compact"))
	ep._realsBar._onlyChk:SetChecked(onlyMe)
	ep._realsBar._onlyChk._label:SetText(T(L("Sadece benim için", "Only for me")))
	ep._realsBar._onlyChk:SetShown(S.realsMode == "vendor")
	ep._realsBar._onlyChk._label:SetShown(S.realsMode == "vendor")
	ep._realsBar._compactBtn:SetShown(S.realsMode == "vendor")

	local y = 2
	local ur = ns.UNDERMINE_REALS
	local v = ur and ur.vendor
	if v then
		local nb = ep._npcBanner
		nb._npcId, nb._mapID, nb._nx, nb._ny = v.npcId, v.mapID, v.nx, v.ny
		nb._label = v.name .. " (Booty Bay)"
		nb._subLabel = L("Tarnished Undermine Real Satıcısı", "Tarnished Undermine Real Vendor")
		nb._ico:SetTexture(rInfo.icon or 133799)
		nb._title:SetText(T(L("Booty Bay'de Harca — ", "Redeem in Booty Bay — ") .. v.name .. " (" .. Util.formatCoords(v.nx, v.ny) .. ")"))
		nb._sub:SetText(T(L("Sunken Temple'dan itibaren yüksek seviye zindan bosslarından günde 1 kez düşer.",
			"Drops once a day from bosses in high-level dungeons, starting from Sunken Temple.")))
		nb._pin:SetText(T(Core.hasNavigator() and L("[3D Ok]", "[3D Arrow]") or L("[Haritada Göster]", "[Show on Map]")))
		nb:ClearAllPoints()
		nb:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
		nb:Show()
		y = y + 52
	end

	if S.realsMode == "track" then
		local secIdx, chipIdx, listIdx = 0, 0, 0
		-- Weekly "In Demand" Quests Section
		local wqs = Core.getRealWeeklyQuestsStatus()
		if #wqs > 0 then
			secIdx = secIdx + 1
			local sh = getSecHeader(ep, secIdx, rowW)
			if h.paintSectionChrome then h.paintSectionChrome(sh, true, { 1.0, 0.82, 0.28 }) end
			sh._ico:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
			sh._title:SetText(T(L("Haftalık & Başlangıç Real Görevleri (Pix Xizzix)", "Weekly & Intro Real Quests (Pix Xizzix)")))
			local wDone = 0
			for _, wq in ipairs(wqs) do if wq.status == "done" then wDone = wDone + 1 end end
			sh._right:SetText(tostring(wDone) .. "/" .. tostring(#wqs))
			sh._onClick = nil
			sh:ClearAllPoints()
			sh:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
			sh:Show()
			y = y + 27

			for _, wq in ipairs(wqs) do
				listIdx = listIdx + 1
				local row = getListRow(ep, listIdx, rowW)
				row._tipInfo = nil
				row._ico:SetTexture(wq.status == "done" and "Interface\\RaidFrame\\ReadyCheck-Ready"
					or (wq.status == "active" and "Interface\\GossipFrame\\ActiveQuestIcon" or "Interface\\GossipFrame\\AvailableQuestIcon"))
				local col = wq.status == "done" and { 0.32, 0.88, 0.44 }
					or (wq.status == "active" and { 0.36, 0.84, 1.0 } or { 1.0, 0.82, 0.28 })
				paintRowRail(row, col)
				local tag = wq.weekly and ("|cff68d8ff[" .. T(L("Haftalık", "Weekly")) .. "]|r ") or ""
				local objTxt = (#wq.objs > 0) and ("  |cff989288(" .. table.concat(wq.objs, ", ") .. ")|r") or ""
				row._left:SetText(tag .. T(wq.name) .. objTxt)
				row._right:SetText(wq.status == "done" and ("|cff47e66b[" .. T(L("TAMAM", "DONE")) .. "]|r")
					or (wq.status == "active" and ("|cff55dcff[" .. T(L("BİZDE", "IN LOG")) .. "]|r") or ("|cffffd700[" .. T(L("AL", "PICK UP")) .. "]|r")))
				row._onLeftClick = function()
					if v then
						Core.setWaypoint(v.mapID, v.nx, v.ny, wq.name .. " (" .. v.name .. ")", {
							title = wq.name, sub = v.name .. " (Booty Bay)", kind = "questAvail",
						})
						if not Core.hasNavigator() and not (InCombatLockdown and InCombatLockdown()) then
							if g:IsShown() then g:Hide() end
							Core.showMap(v.mapID, true)
						end
					end
				end
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
				row:Show()
				y = y + 25
			end
			y = y + 8
		end

		-- 8 High-Level Dungeons Daily Boss Lockouts
		for _, dd in ipairs(daily.dungeons) do
			if q == "" or dd.name:lower():find(q, 1, true) then
				secIdx = secIdx + 1
				local sh = getSecHeader(ep, secIdx, rowW)
				local allDone = dd.total > 0 and dd.killed >= dd.total
				local cCol = allDone and { 0.34, 0.88, 0.44 } or (dd.killed > 0 and { 0.36, 0.84, 1.0 } or { 0.95, 0.78, 0.28 })
				if h.paintSectionChrome then h.paintSectionChrome(sh, true, cCol) end
				h.setTextureOrAtlas(sh._ico, "Dungeon", "Interface\\Minimap\\Dungeon_Icon")
				local isClosed = S.collapsedReals[dd.key] == true
				sh._title:SetText(T(dd.name))
				local progStr = string.format("%d/%d Real", dd.killed, dd.total)
				sh._right:SetText((allDone and "|cff47e66b" or "|cffffd700") .. progStr .. "|r   " .. (isClosed and "[+]" or "[-]"))
				sh._onClick = function()
					S.collapsedReals[dd.key] = not isClosed
					if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
				end
				sh:ClearAllPoints()
				sh:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
				sh:Show()
				y = y + 27

				if not isClosed then
					for bi, b in ipairs(dd.bosses) do
						chipIdx = chipIdx + 1
						local chp = getBossChip(ep, chipIdx)
						local colIdx = (bi - 1) % 2
						local rowIdx = math.floor((bi - 1) / 2)
						chp._npcId = b.id
						chp._bossName = b.name
						chp._dungeonKey = dd.key
						local mark = b.killed and "|cff47e66b[OK]|r " or "|cffffd700[+1]|r "
						local nmCol = b.killed and "|cff7d857e" or "|cffe8dfc8"
						chp._label:SetText(mark .. nmCol .. T(b.name) .. "|r")
						chp:ClearAllPoints()
						chp:SetPoint("TOPLEFT", ep._child, "TOPLEFT", colIdx * 366, -(y + rowIdx * 21))
						chp:Show()
					end
					local rows = math.ceil(#dd.bosses / 2)
					y = y + rows * 21 + 6
				else
					y = y + 3
				end
			end
		end
		ep._child:SetHeight(math.max(120, y + 10))
		ep._syncBar()
		return daily.killedTotal .. "/" .. daily.bossTotal
	end

	-- Vendor Items Grid (2-column cards) or Compact List
	local shown = {}
	for _, vi in ipairs(ur and ur.vendorItems or {}) do
		local okCls = (not onlyMe) or Core.isItemUsableByClass(vi.id, vi.sl, vi.sub, vi.cls)
		local disp = Core.getItemDisplayInfo(vi.id, vi.n, vi.q)
		local nm = (disp and disp.name) or vi.n or ("Item #" .. tostring(vi.id))
		local okQ = (q == "") or nm:lower():find(q, 1, true) ~= nil or (vi.sl and vi.sl:lower():find(q, 1, true) ~= nil)
		if okCls and okQ then
			shown[#shown + 1] = { vi = vi, disp = disp, name = nm }
		end
	end

	if compact then
		for i, entry in ipairs(shown) do
			local vi, disp, nm = entry.vi, entry.disp, entry.name
			local qNum = (disp and disp.quality) or vi.q or 3
			local qr = h.LOOT_Q_RGB[qNum] or h.LOOT_Q_RGB[3]
			local owned = Core.getOwnedItemCount(vi.id)
			local favMark = Core.isItemFav(vi.id) and "|cffffd700*|r " or ""
			local ownMark = (owned > 0) and (" |cff47e66b[" .. tostring(owned) .. "]|r") or ""
			local row = getListRow(ep, i, rowW)
			paintRowRail(row, qr)
			row._ico:SetTexture((disp and disp.icon) or "Interface\\Icons\\INV_Misc_QuestionMark")
			row._left:SetText(favMark .. h.rgbHex(qr[1], qr[2], qr[3]) .. T(nm) .. "|r" .. ownMark .. "  |cff989288" .. T(formatSlotSub(vi.sl, vi.sub)) .. "|r")
			local canBuy = rInfo.count >= vi.cost
			row._right:SetText((canBuy and "|cff47e66b" or "|cffffd700") .. tostring(vi.cost) .. " Real|r")
			row._tipInfo = {
				itemID = vi.id, name = nm, _name = nm, quality = qNum, _q = qNum, link = disp and disp.link,
				sourceText = string.format(L("Pix Xizzix (Booty Bay) — %d Tarnished Undermine Real", "Pix Xizzix (Booty Bay) — %d Tarnished Undermine Real"), vi.cost),
				bossName = "Pix Xizzix", dungeonName = "Booty Bay", cost = vi.cost, slot = vi.sl, indent = 24,
			}
			row._onLeftClick = nil
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
			row:Show()
			y = y + 26
		end
	else
		for i, entry in ipairs(shown) do
			local vi, disp, nm = entry.vi, entry.disp, entry.name
			local qNum = (disp and disp.quality) or vi.q or 3
			local qr = h.LOOT_Q_RGB[qNum] or h.LOOT_Q_RGB[3]
			local owned = Core.getOwnedItemCount(vi.id)
			local favMark = Core.isItemFav(vi.id) and "|cffffd700*|r " or ""
			local ownMark = (owned > 0) and (" |cff47e66b[OK]|r") or ""
			local card = getVendorCard(ep, i)
			local col = (i - 1) % 2
			local rIdx = math.floor((i - 1) / 2)
			card._ico:SetTexture((disp and disp.icon) or "Interface\\Icons\\INV_Misc_QuestionMark")
			card._coin:SetTexture(rInfo.icon or 133799)
			card._name:SetText(favMark .. h.rgbHex(qr[1], qr[2], qr[3]) .. T(nm) .. "|r" .. ownMark)
			card._sub:SetText(T(formatSlotSub(vi.sl, vi.sub)))
			local canBuy = rInfo.count >= vi.cost
			card._cost:SetText(tostring(vi.cost))
			card._cost:SetTextColor(canBuy and 0.42 or 0.96, canBuy and 0.96 or 0.80, canBuy and 0.52 or 0.36)
			if card.SetBackdropBorderColor then
				h.meant(card, qr[1] * 0.52, qr[2] * 0.52, qr[3] * 0.52, 0.85)
			end
			card._tipInfo = {
				itemID = vi.id, name = nm, _name = nm, quality = qNum, _q = qNum, link = disp and disp.link,
				sourceText = string.format(L("Pix Xizzix (Booty Bay) — %d Tarnished Undermine Real", "Pix Xizzix (Booty Bay) — %d Tarnished Undermine Real"), vi.cost),
				bossName = "Pix Xizzix", dungeonName = "Booty Bay", cost = vi.cost, slot = vi.sl, indent = 24,
			}
			card:ClearAllPoints()
			card:SetPoint("TOPLEFT", ep._child, "TOPLEFT", col * 370, -(y + rIdx * 58))
			card:Show()
		end
		y = y + math.ceil(#shown / 2) * 58
	end

	ep._empty:SetShown(#shown == 0)
	if #shown == 0 then
		ep._empty:SetText(T(L("Bu filtreyle eşleşen Undermine Real eşyası yok.", "No Undermine Real items match this filter.")))
		y = y + 36
	end
	ep._child:SetHeight(math.max(120, y + 10))
	ep._syncBar()
	return #shown
end

local function paintTierSets(g, ep, query)
	local h = H()
	local rowW = 732
	local curCls = getEffectiveClass()
	local myCls = Core.getPlayerClass() or "MAGE"
	local chainCls = (curCls == "ALL") and myCls or curCls
	local chain = Core.getT05ChainProgress(chainCls)
	local compact = ns.db and ns.db.tiersCompact == true
	local q = (type(query) == "string" and query:lower()) or ""

	ep._tiersBar:Show()
	ep._tiersBar._title:SetText(T(L("Tier Setleri", "Tier Sets")))
	h.setButtonText(ep._tiersBar._chainBtn, S.tiersMode == "chain"
		and L("< Setlere Dön", "< Back to Sets")
		or string.format(L("T0.5 Zinciri %d/%d", "T0.5 Chain %d/%d"), chain.done, chain.total))
	ep._tiersBar._tokensBtn:SetShown(ns.isForever == true)
	if ns.isForever then
		h.setButtonText(ep._tiersBar._tokensBtn, S.tiersMode == "tokens"
			and L("< Setlere Dön", "< Back to Sets")
			or L("T1 Token Görevleri", "T1 Token Quests"))
		ep._tiersBar._chainBtn:ClearAllPoints()
		ep._tiersBar._chainBtn:SetPoint("RIGHT", ep._tiersBar._tokensBtn, "LEFT", -6, 0)
	else
		ep._tiersBar._chainBtn:ClearAllPoints()
		ep._tiersBar._chainBtn:SetPoint("RIGHT", ep._tiersBar._compactBtn, "LEFT", -6, 0)
	end
	h.setButtonText(ep._tiersBar._compactBtn, compact and L("Kartlar", "Grid") or L("Kompakt", "Compact"))
	ep._tiersBar._compactBtn:SetShown(S.tiersMode == "sets")
	local clsDisp = (curCls == "ALL") and L("Tümü", "All") or ((ns.CLASS_LABEL and ns.CLASS_LABEL[curCls]) or curCls)
	h.setButtonText(ep._tiersBar._classBtn, L("Sınıf: ", "Class: ") .. clsDisp)

	local y = 2
	local secIdx, cardIdx, listIdx = 0, 0, 0

	-- Sub-View A: 29-Step Tier 0.5 Quest Chain
	if S.tiersMode == "chain" then
		secIdx = secIdx + 1
		local sh = getSecHeader(ep, secIdx, rowW)
		if h.paintSectionChrome then h.paintSectionChrome(sh, true, { 0.82, 0.58, 1.0 }) end
		sh._ico:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
		local facLbl = Core.getPlayerFaction() == "Horde" and "Horde" or "Alliance"
		sh._title:SetText(T(string.format(
			L("Tier 0.5 Yükseltme Zinciri (%s — %s)  |  Sol tık: NPC rotası", "Tier 0.5 Upgrade Chain (%s — %s)  |  Click: NPC Pin"),
			(ns.CLASS_LABEL and ns.CLASS_LABEL[chainCls]) or chainCls, facLbl)))
		sh._right:SetText(tostring(chain.done) .. "/" .. tostring(chain.total))
		sh._onClick = nil
		sh:ClearAllPoints()
		sh:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
		sh:Show()
		y = y + 28

		for _, st in ipairs(chain.steps) do
			if q == "" or st.name:lower():find(q, 1, true) or (st.npc and st.npc:lower():find(q, 1, true)) then
				listIdx = listIdx + 1
				local row = getListRow(ep, listIdx, rowW)
				row._tipInfo = nil
				local col, badgeTxt, icoTex
				if st.status == "done" then
					col = { 0.34, 0.88, 0.44 }
					badgeTxt = "|cff47e66b[" .. T(L("TAMAM", "DONE")) .. "]|r"
					icoTex = "Interface\\RaidFrame\\ReadyCheck-Ready"
				elseif st.status == "active" then
					col = { 0.36, 0.84, 1.0 }
					badgeTxt = "|cff55dcff[" .. T(L("BİZDE", "IN LOG")) .. "]|r"
					icoTex = "Interface\\GossipFrame\\ActiveQuestIcon"
				elseif st.status == "next" then
					col = { 1.0, 0.82, 0.28 }
					badgeTxt = "|cffffd700[" .. T(L("SIRADAKİ", "NEXT")) .. "]|r"
					icoTex = "Interface\\GossipFrame\\AvailableQuestIcon"
				else
					col = { 0.52, 0.48, 0.44 }
					badgeTxt = "|cff88847c[" .. T(L("KİLİTLİ", "LOCKED")) .. "]|r"
					icoTex = "Interface\\GossipFrame\\IncompleteQuestIcon"
				end
				paintRowRail(row, col)
				row._ico:SetTexture(icoTex)
				local locStr = st.mapID and (Core.getMapName(st.mapID) .. " (" .. Util.formatCoords(st.nx, st.ny) .. ")") or ""
				row._left:SetText(string.format("|cffc8b88a#%02d|r  %s  |cff8ea8c8%s — %s|r", st.step, T(st.name), T(st.npc or ""), T(locStr)))
				row._right:SetText(badgeTxt)
				row._onLeftClick = function()
					if st.mapID and st.nx and st.ny then
						Core.setWaypoint(st.mapID, st.nx, st.ny, st.name .. " (" .. (st.npc or "") .. ")", {
							title = st.name, sub = st.npc or "",
							kind = st.status == "active" and "questActive" or (st.status == "next" and "questAvail" or "questChain"),
						})
						if not Core.hasNavigator() and not (InCombatLockdown and InCombatLockdown()) then
							if g:IsShown() then g:Hide() end
							Core.showMap(st.mapID, true)
						end
					end
				end
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
				row:Show()
				y = y + 25
			end
		end
		ep._child:SetHeight(math.max(120, y + 10))
		ep._syncBar()
		return chain.done .. "/" .. chain.total
	end

	-- Sub-View B: Forever Tier 1 Token Quests (Mount Hyjal — Loren Ravenlock)
	if S.tiersMode == "tokens" and ns.isForever then
		local t1 = Core.getT1TokenStatus(chainCls)
		if t1 then
			local nb = ep._npcBanner
			nb._npcId, nb._mapID, nb._nx, nb._ny = t1.npcId, t1.mapID, t1.nx, t1.ny
			nb._label = t1.name .. " (Mount Hyjal)"
			nb._subLabel = L("Tier 1 Token Takas NPC", "Tier 1 Token Exchange NPC")
			nb._ico:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
			nb._title:SetText(T(t1.name .. " — " .. Core.getMapName(t1.mapID) .. " (" .. Util.formatCoords(t1.nx, t1.ny) .. ")"))
			local grpDesc
			if t1.group == "HARBINGER" then grpDesc = "Harbinger (Warrior / Warlock / Shaman)"
			elseif t1.group == "SENTINEL" then grpDesc = "Sentinel (Rogue / Priest / Paladin)"
			else grpDesc = "Warden (Mage / Hunter / Druid)" end
			nb._sub:SetText(T(L("Token Grubu: ", "Token Group: ") .. grpDesc))
			nb._pin:SetText(T(Core.hasNavigator() and L("[3D Ok]", "[3D Arrow]") or L("[Haritada Göster]", "[Show on Map]")))
			nb:ClearAllPoints()
			nb:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
			nb:Show()
			y = y + 54

			for _, sl in ipairs(t1.slots) do
				listIdx = listIdx + 1
				local row = getListRow(ep, listIdx, rowW)
				local disp = Core.getItemDisplayInfo(sl.tokenId, sl.tokenName, 4)
				local tokName = (disp and disp.name) or sl.tokenName
				local col = sl.ownedTokens > 0 and { 0.34, 0.92, 0.48 } or { 0.72, 0.46, 0.98 }
				paintRowRail(row, col)
				row._ico:SetTexture((disp and disp.icon) or "Interface\\Icons\\INV_Misc_QuestionMark")
				local tokMark = sl.ownedTokens > 0 and (" |cff47e66b[" .. tostring(sl.ownedTokens) .. "x]|r") or ""
				row._left:SetText("|cffa335ee[" .. T(locSlot(sl.slot)) .. "]|r  " .. T(sl.questName) .. "  |cff9ab4d4(" .. T(tokName) .. ")|r" .. tokMark)
				row._right:SetText("|cffffd700" .. T(sl.boss) .. "|r  |cff8e867a(" .. T(sl.dungeonName) .. ")|r")
				row._tipInfo = {
					itemID = sl.tokenId, name = tokName, _name = tokName, quality = 4, _q = 4,
					link = disp and disp.link,
					sourceText = L("Kaynak: ", "Drops from: ") .. sl.boss .. " (" .. sl.dungeonName .. ")",
					boss = sl.boss, bossName = sl.boss, dungeonKey = sl.dungeonKey, dungeonName = sl.dungeonName, indent = 24,
				}
				row._onLeftClick = function()
					if sl.dungeonKey and ns.UI and ns.UI.openDungeonItem then
						ns.UI.openDungeonItem(sl.dungeonKey, sl.tokenId, sl.boss)
					end
				end
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
				row:Show()
				y = y + 28
			end
		end
		ep._child:SetHeight(math.max(120, y + 10))
		ep._syncBar()
		return t1 and #t1.slots or 0
	end

	-- Default View: Tier 0 / Tier 0.5 / Tier 1 (/ Tier 2 Era) Sets
	local showClasses = (curCls == "ALL") and (ns.CLASS_ORDER or {}) or { curCls }
	local shownSetCount = 0
	for _, cf in ipairs(showClasses) do
		local tiers = Core.getTierSetsForClass(cf)
		if #tiers > 0 then
			if curCls == "ALL" then
				secIdx = secIdx + 1
				local chdr = getSecHeader(ep, secIdx, rowW)
				local cc = ns.CLASS_RGB and ns.CLASS_RGB[cf] or { 1, 0.82, 0.28 }
				if h.paintSectionChrome then h.paintSectionChrome(chdr, true, cc) end
				chdr._ico:SetTexture((ns.CLASS_ICON and ns.CLASS_ICON[cf]) or "Interface\\Icons\\INV_Helmet_24")
				chdr._title:SetText(classHex(cf) .. ((ns.CLASS_LABEL and ns.CLASS_LABEL[cf]) or cf) .. "|r")
				chdr._right:SetText("")
				chdr._onClick = nil
				chdr:ClearAllPoints()
				chdr:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
				chdr:Show()
				y = y + 27
			end

			for ti, setRec in ipairs(tiers) do
				-- Filter by search query if present
				local matchedItems = {}
				local setHit = (q == "") or (setRec.name and setRec.name:lower():find(q, 1, true) ~= nil)
					or (setRec.label and setRec.label:lower():find(q, 1, true) ~= nil)
				for _, p in ipairs(setRec.items or {}) do
					local disp = Core.getItemDisplayInfo(p.id, p.n, p.q)
					local nm = (disp and disp.name) or p.n or ("Item #" .. tostring(p.id))
					if setHit or nm:lower():find(q, 1, true) or (p.src and p.src:lower():find(q, 1, true)) then
						matchedItems[#matchedItems + 1] = { p = p, disp = disp, name = nm }
					end
				end

				if #matchedItems > 0 then
					shownSetCount = shownSetCount + 1
					local tKey = cf .. ":" .. setRec.tier .. ":" .. tostring(ti)
					local isClosed = (q == "") and (S.collapsedTiers[tKey] == true)
					local ownedCnt = 0
					for _, e in ipairs(matchedItems) do
						if Core.getOwnedItemCount(e.p.id) > 0 then ownedCnt = ownedCnt + 1 end
					end

					secIdx = secIdx + 1
					local sh = getSecHeader(ep, secIdx, rowW)
					local sCol = setRec.tier == "t0" and { 0.32, 0.68, 1.0 }
						or (setRec.tier == "t05" and { 0.72, 0.46, 1.0 } or { 1.0, 0.72, 0.24 })
					if h.paintSectionChrome then h.paintSectionChrome(sh, true, sCol) end
					sh._ico:SetTexture((ns.CLASS_ICON and ns.CLASS_ICON[cf]) or "Interface\\Icons\\INV_Helmet_24")
					local specTxt = setRec.spec and ("  |cff9ab4d4[" .. T(setRec.spec) .. "]|r") or ""
					sh._title:SetText(T(setRec.label) .. "  —  " .. classHex(cf) .. T(setRec.name) .. "|r" .. specTxt)
					local ownCol = (ownedCnt >= #matchedItems) and "|cff47e66b" or "|cffc8b88a"
					sh._right:SetText(ownCol .. tostring(ownedCnt) .. "/" .. tostring(#matchedItems) .. "|r   " .. (isClosed and "[+]" or "[-]"))
					sh._onClick = function()
						S.collapsedTiers[tKey] = not isClosed
						if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
					end
					sh:ClearAllPoints()
					sh:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
					sh:Show()
					y = y + 28

					if not isClosed then
						if compact then
							for _, e in ipairs(matchedItems) do
								listIdx = listIdx + 1
								local p, disp, nm = e.p, e.disp, e.name
								local qNum = (disp and disp.quality) or p.q or 3
								local qr = h.LOOT_Q_RGB[qNum] or h.LOOT_Q_RGB[3]
								local owned = Core.getOwnedItemCount(p.id) > 0
								local favMark = Core.isItemFav(p.id) and "|cffffd700*|r " or ""
								local ownMark = owned and " |cff47e66b[OK]|r" or ""
								local row = getListRow(ep, listIdx, rowW)
								paintRowRail(row, qr)
								row._ico:SetTexture((disp and disp.icon) or "Interface\\Icons\\INV_Misc_QuestionMark")
								row._left:SetText(favMark .. h.rgbHex(qr[1], qr[2], qr[3]) .. T(nm) .. "|r" .. ownMark .. "  |cff8e867a[" .. T(locSlot(p.sl)) .. "]|r")
								local srcPrefix = (setRec.tier == "t05") and "|cffffd700! |r" or ""
								row._right:SetText(srcPrefix .. T(p.src or ""))
								row._tipInfo = {
									itemID = p.id, name = nm, _name = nm, quality = qNum, _q = qNum, link = disp and disp.link,
									sourceText = (setRec.tier == "t05" and L("Görev: ", "Quest: ") or L("Kaynak: ", "Drops from: ")) .. (p.src or ""),
									boss = bossFromSource(p.src, p.dk), bossName = p.src or "", dungeonKey = p.dk, dungeonName = dungeonNameOf(p.dk), slot = p.sl, indent = 24,
								}
								row._onLeftClick = function()
									if p.dk and ns.UI and ns.UI.openDungeonItem then
										ns.UI.openDungeonItem(p.dk, p.id, bossFromSource(p.src, p.dk))
									elseif setRec.tier == "t05" then
										S.tiersMode = "chain"
										if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
									end
								end
								row:ClearAllPoints()
								row:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
								row:Show()
								y = y + 25
							end
							y = y + 6
						else
							local nCols, gap = 2, 6
							local cw = math.floor((rowW - (nCols - 1) * gap) / nCols)
							local chCard = 48
							for idxM, e in ipairs(matchedItems) do
								cardIdx = cardIdx + 1
								local p, disp, nm = e.p, e.disp, e.name
								local qNum = (disp and disp.quality) or p.q or 3
								local qr = h.LOOT_Q_RGB[qNum] or h.LOOT_Q_RGB[3]
								local owned = Core.getOwnedItemCount(p.id) > 0
								local fav = Core.isItemFav(p.id)
								local hr = ns.RunTracker and ns.RunTracker.isItemReserved and ns.RunTracker.isItemReserved(p.id, true)
								local card = getTierCard(ep, cardIdx)
								card:SetSize(cw, chCard)
								local col = (idxM - 1) % nCols
								local rIdx = math.floor((idxM - 1) / nCols)
								card._ico:SetTexture((disp and disp.icon) or "Interface\\Icons\\INV_Misc_QuestionMark")
								if card._icoWrap.SetBackdropBorderColor then
									card._icoWrap:SetBackdropBorderColor(qr[1], qr[2], qr[3], 0.96)
								end
								if card.SetBackdropBorderColor then
									if owned then h.meant(card, 0.32, 0.90, 0.44, 0.90)
									else h.meant(card, qr[1] * 0.45, qr[2] * 0.45, qr[3] * 0.45, 0.80) end
								end
								local bStr = ""
								if owned then bStr = "|cff47e66bOK|r"
								elseif hr then bStr = "|cffffd700HR|r"
								elseif fav then bStr = "|cffffd700*|r" end
								card._badge:SetText(bStr)
								card._name:SetText(h.rgbHex(qr[1], qr[2], qr[3]) .. T(nm) .. "|r")
								local srcTxt = (setRec.tier == "t05") and ("|cffffd700!|r " .. T(p.src or "")) or T(p.src or "")
								card._src:SetText("|cffc8b88a" .. T(locSlot(p.sl)) .. "|r   " .. srcTxt)
								card._tipInfo = {
									itemID = p.id, name = nm, _name = nm, quality = qNum, _q = qNum, link = disp and disp.link,
									sourceText = (setRec.tier == "t05" and L("Görev: ", "Quest: ") or L("Kaynak: ", "Drops from: ")) .. (p.src or ""),
									boss = bossFromSource(p.src, p.dk), bossName = p.src or "", dungeonKey = p.dk, dungeonName = dungeonNameOf(p.dk), slot = p.sl, indent = 12,
								}
								card._onLeftClick = function()
									if p.dk and ns.UI and ns.UI.openDungeonItem then
										ns.UI.openDungeonItem(p.dk, p.id, bossFromSource(p.src, p.dk))
									elseif setRec.tier == "t05" then
										S.tiersMode = "chain"
										if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
									end
								end
								card:ClearAllPoints()
								card:SetPoint("TOPLEFT", ep._child, "TOPLEFT", col * (cw + gap), -(y + rIdx * (chCard + 5)))
								card:Show()
							end
							y = y + math.ceil(#matchedItems / nCols) * (chCard + 5) + 6
						end
					else
						y = y + 3
					end
				end
			end
		end
	end

	ep._empty:SetShown(shownSetCount == 0)
	if shownSetCount == 0 then
		ep._empty:SetText(T(L("Bu aramayla eşleşen Tier seti bulunamadı.", "No Tier Sets match this search.")))
		y = y + 36
	end
	ep._child:SetHeight(math.max(120, y + 10))
	ep._syncBar()
	return shownSetCount
end

local function paintFavItems(g, ep, query)
	local h = H()
	local rowW = 732
	local q = (type(query) == "string" and query:lower()) or ""
	local list = Core.getItemFavsSorted()

	ep._favBar:Show()
	ep._favBar._title:SetText(T(string.format(L("Favori Eşyalar (%d) — Sağ tık: Rezerve / Kaldır", "Favourite Items (%d) — Right-click: Reserve / Remove"), #list)))
	h.setButtonText(ep._favBar._backBtn, L("< Favori Zindanlar", "< Favourite Dungeons"))

	local y, shown = 4, 0
	for _, rec in ipairs(list) do
		local disp = Core.getItemDisplayInfo(rec.id, rec.n, rec.q)
		local nm = (disp and disp.name) or rec.n or ("Item #" .. tostring(rec.id))
		if q == "" or nm:lower():find(q, 1, true) or (rec.src and rec.src:lower():find(q, 1, true)) then
			shown = shown + 1
			local qNum = (disp and disp.quality) or rec.q or 3
			local qr = h.LOOT_Q_RGB[qNum] or h.LOOT_Q_RGB[3]
			local owned = Core.getOwnedItemCount(rec.id) > 0
			local row = getListRow(ep, shown, rowW)
			paintRowRail(row, qr)
			row._ico:SetTexture((disp and disp.icon) or "Interface\\Icons\\INV_Misc_QuestionMark")
			local ownTxt = owned and " |cff47e66b[OK]|r" or ""
			row._left:SetText("|cffffd700*|r " .. h.rgbHex(qr[1], qr[2], qr[3]) .. T(nm) .. "|r" .. ownTxt)
			local rTxt = rec.cost and (tostring(rec.cost) .. " Real — Booty Bay") or (rec.src or "")
			row._right:SetText(T(rTxt))
			row._tipInfo = {
				itemID = rec.id, name = nm, _name = nm, quality = qNum, _q = qNum, link = disp and disp.link,
				sourceText = rec.src or "", boss = bossFromSource(rec.src, rec.dk), bossName = rec.src or "", dungeonKey = rec.dk, dungeonName = dungeonNameOf(rec.dk), slot = rec.sl, cost = rec.cost, indent = 24,
			}
			row._onLeftClick = function()
				if rec.dk and rec.dk ~= "" and ns.UI and ns.UI.openDungeonItem then
					ns.UI.openDungeonItem(rec.dk, rec.id, bossFromSource(rec.src, rec.dk))
				end
			end
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
			row:Show()
			y = y + 27
		end
	end

	ep._empty:SetShown(shown == 0)
	if shown == 0 then
		ep._empty:SetText(T(L("Henüz favori eşyan yok. Herhangi bir boss ganimeti, Undermine Real eşyası veya Tier set parçasına sağ tıklayıp 'Favori Eşyalara Ekle' seçebilirsin.",
			"No favourite items yet. Right-click any boss drop, Undermine Real item, or Tier Set piece and choose 'Add to Favourite Items'.")))
		y = 48
	end
	ep._child:SetHeight(math.max(120, y + 10))
	ep._syncBar()
	return shown
end

-- One slot on the BiS page: the slot, its best item with where it comes from, the next ones as small pictures
local BIS_NEXT = 4

local function wireBisItem(b, light)
	local h = H()
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetScript("OnEnter", function(self)
		light(true)
		if self._tipInfo then h.showLootItemTip(self, self._tipInfo, false) end
	end)
	b:SetScript("OnLeave", function()
		light(false)
		h.hideLootTooltip()
	end)
	b:SetScript("OnClick", function(self, btn)
		if self._tipInfo then openLootContextOrAction(self, self._tipInfo, btn, self._onLeftClick) end
	end)
end

local function getBisLine(ep, idx)
	local c = ep._bisRows[idx]
	if c then return c end
	local h = H()
	c = CreateFrame("Button", nil, ep._child, h.BD)
	c:SetSize(732, 48)
	if c.SetBackdrop then
		c:SetBackdrop({
			bgFile = h.DARK_BG, edgeFile = h.TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 10,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		c:SetBackdropColor(0.07, 0.06, 0.05, 0.88)
		h.themed(c, ep, 0.42, 0.34, 0.22, 0.90)
	end
	local hl = c:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(c)
	hl:SetTexture(h.QL_HL)
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1.0, 0.85, 0.36, 0.28)
	hl:Hide()
	c._hl = hl

	local slotIco = c:CreateTexture(nil, "ARTWORK")
	slotIco:SetSize(24, 24)
	slotIco:SetPoint("LEFT", c, "LEFT", 10, 0)
	c._slotIco = slotIco
	local slotTxt = h.makeText(c, 11, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	slotTxt:SetPoint("LEFT", slotIco, "RIGHT", 8, 0)
	slotTxt:SetWidth(100)
	slotTxt:SetJustifyH("LEFT")
	c._slot = slotTxt

	local pic = h.makeQualityIcon(c, 38)
	pic:SetPoint("LEFT", c, "LEFT", 150, 0)
	c._pic = pic
	local name = h.makeText(c, 12, h.FONT, 1, 1, 1)
	name:SetWidth(376)
	name:SetJustifyH("LEFT")
	c._name = name
	local sub = h.makeText(c, 10, h.FONT, 0.76, 0.72, 0.64)
	sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
	sub:SetWidth(376)
	sub:SetJustifyH("LEFT")
	c._sub = sub
	wireBisItem(c, function(on) hl:SetShown(on) end)

	c._next = {}
	for i = 1, BIS_NEXT do
		local b = CreateFrame("Button", nil, c)
		b:SetSize(32, 32)
		b:SetPoint("LEFT", c, "LEFT", 582 + (i - 1) * 36, 0)
		b._pic = h.makeQualityIcon(b, 32)
		b._pic:SetPoint("CENTER", b, "CENTER", 0, 0)
		local lit = b._pic:CreateTexture(nil, "OVERLAY")
		lit:SetAllPoints(b._pic._ico)
		lit:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
		lit:SetBlendMode("ADD")
		lit:Hide()
		wireBisItem(b, function(on) lit:SetShown(on) end)
		c._next[i] = b
	end
	ep._bisRows[idx] = c
	return c
end

local function paintBis(g, ep, query)
	local h, Bis = H(), ns.Bis
	local q = (type(query) == "string" and query:lower()) or ""
	local cf = S.selectedClass
	if not cf or #Bis.getSpecs(cf) == 0 then cf = Core.getPlayerClass() or "MAGE" end
	local specKey, range = Bis.getSpecKey(cf), Bis.getRange()
	local spec = Bis.getSpec(cf, specKey)
	local dungeonOnly = ns.db ~= nil and ns.db.bisDungeonOnly == true

	local bar, sub = ep._bisBar, ep._bisSub
	bar:Show()
	sub:Show()
	h.setButtonText(bar._classBtn, classHex(cf) .. ((ns.CLASS_LABEL and ns.CLASS_LABEL[cf]) or cf) .. "|r")
	local specs = Bis.getSpecs(cf)
	for i, tab in ipairs(bar._specTabs) do
		local sp = specs[i]
		tab:SetShown(sp ~= nil)
		if sp then
			tab._classFile, tab._specKey = cf, sp.key
			tab._label:SetText(T(Bis.specLabel(sp)))
			tab:SetWidth(math.ceil(h.textWidth(tab._label)) + 16)
			h.styleNativeTextTab(tab, sp.key == specKey, h.C_TITLE)
		end
	end
	local prev
	for _, tab in ipairs(sub._rangeTabs) do
		local show = Bis.hasRange(tab._range)
		tab:SetShown(show)
		if show then
			tab._label:SetText(T(Bis.rangeLabel(tab._range)))
			tab:SetWidth(math.ceil(h.textWidth(tab._label)) + 16)
			tab:ClearAllPoints()
			tab:SetPoint("LEFT", prev or sub, prev and "RIGHT" or "LEFT", prev and 8 or 2, 0)
			h.styleNativeTextTab(tab, tab._range == range, h.C_TITLE)
			prev = tab
		end
	end
	local function paintCheck(chk, on, text)
		chk:SetChecked(on)
		chk._label:SetText(T(text))
		local w = math.ceil(h.textWidth(chk._label)) + 8
		chk:ClearAllPoints()
		chk:SetPoint("RIGHT", chk:GetParent(), "RIGHT", -w, 0)
		if chk.SetHitRectInsets then chk:SetHitRectInsets(0, -w, -2, -2) end
	end
	paintCheck(bar._markChk, ns.db == nil or ns.db.bisMarks ~= false, L("Ganimette işaretle", "Mark on loot rows"))
	paintCheck(sub._dungeonChk, dungeonOnly, L("Yalnız zindan ve baskından düşenler", "Dungeon and raid drops only"))

	local guess = range == "level" or (spec ~= nil and spec.est == true)
	sub._est:SetText(guess and T(L("Tahmini sıralama", "Estimated order")) or "")
	sub._est:ClearAllPoints()
	if prev then sub._est:SetPoint("LEFT", prev, "RIGHT", 16, 0) end

	for i, txt in ipairs({ L("Yuva", "Slot"), L("En iyisi", "Best"), L("Sıradakiler", "Next best") }) do
		ep._bisHeads[i]:SetText(T(txt))
		ep._bisHeads[i]:Show()
	end

	-- What a click, the tooltip and the picture need, the same for the best item and the small ones after it
	local function fill(b, pic, e, indent)
		local disp, qNum = e.disp, (e.disp and e.disp.quality) or e.item.q
		local badge = Core.getOwnedItemCount(e.id) > 0 and "|cff47e66bOK|r" or e.rank > (e.worn or 1) and ("|cffc8b88a" .. e.rank .. "|r") or ""
		h.paintQualityIcon(pic, disp and disp.icon, qNum, badge)
		b._tipInfo = {
			itemID = e.id, name = e.name, _name = e.name, quality = qNum, _q = qNum, link = disp and disp.link,
			sourceText = L("Kaynak: ", "Source: ") .. e.from, boss = e.boss, bossName = e.boss or e.from,
			dungeonKey = e.dungeonKey, dungeonName = e.dungeonName, slot = disp and disp.slot or "",
			indent = indent or 0, beside = indent == nil,
		}
		b._onLeftClick = function()
			if e.dungeonKey and ns.UI and ns.UI.openDungeonItem then
				ns.UI.openDungeonItem(e.dungeonKey, e.id, e.boss)
			end
		end
	end

	local y, shown = 20, 0
	for _, slot in ipairs(Bis.SLOTS) do
		local list, worn = {}, slot.worn or 1
		for rank, e in ipairs(Bis.getSlotItems(spec, slot.key, range, dungeonOnly)) do
			local disp = Core.getItemDisplayInfo(e.id, e.item.name, e.item.q)
			e.rank, e.disp, e.worn = rank, disp, worn
			e.name = (disp and disp.name) or e.item.name or ("Item #" .. tostring(e.id))
			e.from, e.dungeonKey, e.dungeonName, e.boss = Bis.describeSource(e.item)
			if q == "" or e.name:lower():find(q, 1, true) or e.from:lower():find(q, 1, true) then list[#list + 1] = e end
		end
		for n = 1, math.min(worn, #list) do -- rings and trinkets have two lines
			local e = list[n]
			shown = shown + 1
			local c = getBisLine(ep, shown)
			c._slotIco:SetTexture(slot.icon)
			c._slot:SetText(T(Bis.slotLabel(slot, cf) .. (worn > 1 and (" " .. n) or "")))
			fill(c, c._pic, e, 166)
			local qr = h.LOOT_Q_RGB[c._tipInfo.quality] or h.LOOT_Q_RGB[3]
			c._name:SetText((Core.isItemFav(e.id) and "|cffffd700*|r " or "") .. h.rgbHex(qr[1], qr[2], qr[3]) .. T(e.name) .. "|r"
				.. (e.pick and " |cff7fe08a[Set]|r" or ""))
			local need = e.item.lvl > 1 and e.item.lvl < 60 and (L("Sv ", "Lv ") .. e.item.lvl .. ", ") or ""
			c._sub:SetText("|cffc8b88a" .. T(need) .. "iLv " .. e.item.ilvl .. "|r   " .. T(e.from))
			for i, b in ipairs(c._next) do
				local other = list[worn + i]
				b:SetShown(other ~= nil)
				if other then fill(b, b._pic, other) end
			end
			local nameH, subH = math.max(12, c._name:GetStringHeight() or 12), math.max(10, c._sub:GetStringHeight() or 10)
			local tall = math.max(48, math.ceil(nameH + subH) + 16)
			c._name:ClearAllPoints()
			c._name:SetPoint("TOPLEFT", c, "TOPLEFT", 196, -math.floor((tall - nameH - subH - 3) / 2))
			c:SetHeight(tall)
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
			c:Show()
			y = y + tall + 3
		end
	end

	ep._empty:SetShown(shown == 0)
	if shown == 0 then
		ep._empty:ClearAllPoints()
		ep._empty:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 12, -y)
		ep._empty:SetText(T(q ~= "" and L("Bu aramayla eşleşen eşya yok.", "No item matches this search.")
			or L("Bu seçimle gösterilecek eşya yok.", "There are no items to show for this choice.")))
		y = y + 36
	end
	-- What the order means, and whose data it is: at the end, where it is out of the way
	local lines = {}
	if spec and spec.est then
		lines[#lines + 1] = L("Bu uzmanlığın stat değerleri WoWSims'te henüz yok; sıralama bizim tahminimiz.",
			"WoWSims has no stat values for this spec yet; the order is our own estimate.")
	end
	if range == "level" then
		lines[#lines + 1] = L("Seviye atlarken sıralama 60. seviyenin stat değerleriyle yapılır, bu yüzden tahminidir.",
			"While levelling, the order uses the stat values of level 60, so it is an estimate.")
	end
	lines[#lines + 1] = L("Sıralama eşyanın statlarına göre. Set bonusları ve \"vuruşta şans\" etkileri hesaba katılmaz.",
		"The order follows the items' stats. Set bonuses and \"chance on hit\" effects are not counted.")
	lines[#lines + 1] = L("|cff7fe08a[Set]|r = WoWSims'in hazır setindeki eşya.   Veri: WoWSims (github.com/wowsims)",
		"|cff7fe08a[Set]|r = worn in WoWSims' own gear set.   Data: WoWSims (github.com/wowsims)")
	ep._bisNote:SetText(T(table.concat(lines, "\n")))
	ep._bisNote:ClearAllPoints()
	ep._bisNote:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 12, -(y + 8))
	ep._bisNote:Show()
	y = y + 8 + math.max(24, math.ceil(ep._bisNote:GetStringHeight() or 24))
	ep._child:SetHeight(math.max(120, y + 10))
	ep._syncBar()
	return Bis.specLabel(spec)
end

function EndgameUI.paintBookPane(g, mode, query)
	local ep = ensureEndgameWidgets(g)
	ep._bisBar:Hide()
	ep._bisSub:Hide()
	ep._bisNote:Hide()
	for _, fs in ipairs(ep._bisHeads) do fs:Hide() end
	if ep._mode ~= mode then
		ep._mode = mode
		ep._scroll:SetVerticalScroll(0)
		ep._scroll:SetPoint("TOPLEFT", ep, "TOPLEFT", 8, mode == "bis" and -78 or -48) -- the BiS page has a second bar
		ep._empty:ClearAllPoints()
		ep._empty:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 12, -16)
	end
	ep._realsBar:Hide()
	ep._tiersBar:Hide()
	ep._favBar:Hide()
	ep._npcBanner:Hide()
	ep._empty:Hide()
	for _, c in ipairs(ep._vendorCards) do c:Hide() end
	for _, s in ipairs(ep._secHeaders) do s:Hide() end
	for _, b in ipairs(ep._bossChips) do b:Hide() end
	for _, t in ipairs(ep._tierCards) do t:Hide() end
	for _, r in ipairs(ep._listRows) do r:Hide() end
	for _, r in ipairs(ep._bisRows) do r:Hide() end

	if mode == "bis" then
		return paintBis(g, ep, query)
	elseif mode == "reals" then
		return paintUndermineReals(g, ep, query)
	elseif mode == "tiers" then
		return paintTierSets(g, ep, query)
	else
		return paintFavItems(g, ep, query)
	end
end

function EndgameUI.openReals(showTrack)
	if not ns.isForever then return end
	S.realsMode = showTrack and "track" or "vendor"
	if ns.UI and ns.UI.openDungeonGuideView then
		ns.UI.openDungeonGuideView("reals")
	end
end

function EndgameUI.openTiers(showChain, showTokens)
	if showChain then S.tiersMode = "chain"
	elseif showTokens and ns.isForever then S.tiersMode = "tokens"
	else S.tiersMode = "sets" end
	if ns.UI and ns.UI.openDungeonGuideView then
		ns.UI.openDungeonGuideView("tiers")
	end
end

function EndgameUI.setSelectedClass(cf)
	S.selectedClass = cf
end
