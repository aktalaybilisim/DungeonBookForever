local ADDON, ns = ...

local RunUI = {}
ns.RunUI = RunUI

local Core = ns.Core
local Util = ns.Util
local RT = ns.RunTracker
local L, T = ns.L, ns.T

local W = {}
local S = {
	rollsFilter = "all",    -- "all" | "ninja"
	selectedBoss = nil,     -- { runId, name, npcId } for inline Run HUD boss loot drawer
	expandedRuns = {},      -- [runId] = true in Book Run History
	exposeRoll = nil,
	exposePlayer = nil,
	exposeChannel = "PARTY",
	exposePlain = false,
	suppressResTpl = false,
}

local function H()
	return ns.UI and ns.UI.H or nil
end

local function classRGB(cls)
	local c = cls and ns.CLASS_RGB and ns.CLASS_RGB[cls]
	if c then return c[1], c[2], c[3] end
	return 0.93, 0.85, 0.68
end

local function colorPlayer(name, cls)
	local h = H()
	local r, g, b = classRGB(cls)
	return (h and h.rgbHex(r, g, b) or "|cffffffff") .. T(tostring(name or "?")) .. "|r"
end

local function choiceLabel(ch)
	if ch == "need" then return "|cffff8844Need|r"
	elseif ch == "greed" then return "|cff55ccffGreed|r"
	elseif ch == "de" then return "|cffb48cffDE|r"
	elseif ch == "pass" then return "|cff888888" .. T(L("Pas", "Pass")) .. "|r"
	end
	return "|cff888888-|r"
end

-- One player's own record in a roll (name, class, GUID, chat line, choice, number), or nil when the name is not known.
local function findRollPlayer(entry, name)
	if not entry or not name then return nil end
	for _, pr in ipairs(entry.rolls or {}) do
		if pr.name == name then return pr end
	end
	if name == entry.winner then
		return { name = name, classFile = entry.winnerClass, roll = entry.winnerRoll, choice = entry.winnerType, isWinner = true }
	end
	return { name = name }
end

-- The player a roll is about: the flagged one, else the winner. Nobody while the roll is still open.
local function rollPrimaryPlayer(entry)
	return findRollPlayer(entry, entry and (entry.ninjaPlayer or entry.winner))
end

local function blacklistFromRoll(entry, pr, dungeonName)
	RT.addToBlacklist({
		name = pr.name, guid = pr.guid, classFile = pr.classFile,
		dungeon = dungeonName or (RT.getActiveRun() and RT.getActiveRun().dungeonName) or "",
		itemID = entry.itemID, itemLink = entry.itemLink, itemName = entry.itemName,
		rollVal = pr.roll, rollType = pr.choice, isWinner = pr.isWinner, ninjaLevel = entry.ninjaLevel,
		reason = entry.ninjaReason or L("Kara listeye alındı", "Blacklisted"),
	})
	Core.print(string.format(L("%s kara listeye eklendi.", "%s added to blacklist."), pr.name))
end

-- "Are you sure?" for what cannot be undone or what other players will read.
local function confirmAction(text, yes, fn)
	local dialogs, show = _G.StaticPopupDialogs, _G.StaticPopup_Show
	if type(dialogs) ~= "table" or type(show) ~= "function" then return end
	dialogs.DUNGEONBOOKFOREVER_CONFIRM = dialogs.DUNGEONBOOKFOREVER_CONFIRM or {
		text = "%s", button2 = _G.CANCEL or "Cancel",
		timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
		OnAccept = function(_, data) if type(data) == "function" then data() end end,
	}
	dialogs.DUNGEONBOOKFOREVER_CONFIRM.button1 = T(yes)
	show("DUNGEONBOOKFOREVER_CONFIRM", T(text), nil, fn)
end

-- ---------------------------------------------------------------------------------------------
-- Roll Action Context Menu (DungeonBookForeverRollMenu, Esc + Click-Outside Closable)

function RunUI.closeRollMenu()
	if W.rollMenu and W.rollMenu:IsShown() then W.rollMenu:Hide() end
	if W.rollCatcher and W.rollCatcher:IsShown() then W.rollCatcher:Hide() end
end

local function ensureRollMenu()
	if W.rollMenu then return W.rollMenu end
	local h = H()
	local catcher = CreateFrame("Button", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN_DIALOG")
	catcher:SetFrameLevel(18)
	catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	catcher:SetScript("OnClick", RunUI.closeRollMenu)
	catcher:Hide()
	W.rollCatcher = catcher

	local m = CreateFrame("Frame", "DungeonBookForeverRollMenu", UIParent, h.BD)
	m:SetSize(230, 140)
	m:SetFrameStrata("FULLSCREEN_DIALOG")
	m:SetFrameLevel(28)
	m:SetClampedToScreen(true)
	m:EnableMouse(true)
	h.styleCamelotWindow(m)
	local bg = m:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("TOPLEFT", 4, -4)
	bg:SetPoint("BOTTOMRIGHT", -4, 4)
	bg:SetTexture(h.DARK_BG)
	bg:SetVertexColor(0.08, 0.06, 0.05, 0.96)
	m._rows = {}
	m:SetScript("OnHide", RunUI.closeRollMenu)
	m:Hide()
	if UISpecialFrames and tinsert then tinsert(UISpecialFrames, "DungeonBookForeverRollMenu") end
	W.rollMenu = m
	return m
end

local function anchorMenuSmart(m, anchor, preferRightEdge)
	m:ClearAllPoints()
	if not anchor then
		m:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
		return
	end
	local uiH = (UIParent and UIParent.GetHeight and tonumber(UIParent:GetHeight())) or 768
	local uiW = (UIParent and UIParent.GetWidth and tonumber(UIParent:GetWidth())) or 1366
	local mh = (m.GetHeight and tonumber(m:GetHeight())) or 160
	local mw = (m.GetWidth and tonumber(m:GetWidth())) or 220
	local aScale = (anchor.GetEffectiveScale and tonumber(anchor:GetEffectiveScale())) or 1
	local uScale = (UIParent and UIParent.GetEffectiveScale and tonumber(UIParent:GetEffectiveScale())) or 1
	local k = (uScale > 0) and (aScale / uScale) or 1
	local bot = anchor.GetBottom and tonumber(anchor:GetBottom())
	local top = anchor.GetTop and tonumber(anchor:GetTop())
	local left = anchor.GetLeft and tonumber(anchor:GetLeft())
	local right = anchor.GetRight and tonumber(anchor:GetRight())
	local openUp = false
	if bot and top then
		local botU, topU = bot * k, top * k
		if ((botU + topU) * 0.5) < (uiH * 0.5) or botU < (mh + 12) then
			openUp = true
		end
	end
	local alignRight = preferRightEdge == true
	if left and right then
		local leftU, rightU = left * k, right * k
		if not alignRight and (leftU + mw + 16) > uiW then alignRight = true
		elseif alignRight and (rightU - mw) < 8 then alignRight = false end
	end
	local vSelf, vRel, yOff = openUp and "BOTTOM" or "TOP", openUp and "TOP" or "BOTTOM", openUp and 2 or -2
	local hPt, xOff = alignRight and "RIGHT" or "LEFT", alignRight and 0 or 12
	m:SetPoint(vSelf .. hPt, anchor, vRel .. hPt, xOff, yOff)
end

function RunUI.openRollMenu(anchor, rollEntry, dungeonName)
	if not rollEntry then return end
	local h = H()
	RunUI.closeRollMenu()
	local m = ensureRollMenu()
	local primary = rollPrimaryPlayer(rollEntry)
	local pName, pGuid = primary and primary.name, primary and primary.guid
	local pOther = primary ~= nil and not primary.isSelf -- nobody flags, ignores or reports themselves
	local isBl = pName and RT.isBlacklisted(pName, pGuid) ~= nil or false

	local entries = {}
	entries[#entries + 1] = {
		kind = "title",
		text = (rollEntry.itemName or "Item") .. (pName and (" — " .. pName) or ""),
		r = h.C_TITLE[1], g = h.C_TITLE[2], b = h.C_TITLE[3],
	}
	entries[#entries + 1] = {
		key = "expose",
		text = L("İfşa / Kopyala & Sohbete Hazırla", "Expose / Copy & Prepare Chat"),
		r = 1.0, g = 0.72, b = 0.30,
		func = function() RunUI.openExposeDialog(rollEntry, pName, dungeonName) end,
	}
	entries[#entries + 1] = {
		key = "party",
		text = L("Gruba Kanıt Paylaş (Party/Raid)", "Share Roll Proof (Party/Raid)"),
		r = 0.42, g = 0.88, b = 1.0,
		func = function()
			local msg = RT.buildProofMessage(rollEntry, pName, true)
			confirmAction(L("Bu mesaj gruba gönderilsin mi?", "Send this message to your group?") .. "\n\n" .. msg,
				L("Gönder", "Send"), function() RT.sendChatProof(msg, "PARTY") end)
		end,
	}
	entries[#entries + 1] = {
		key = "guild",
		text = L("Loncaya Paylaş (Guild)", "Share to Guild"),
		r = 0.48, g = 0.94, b = 0.56,
		func = function()
			local msg = RT.buildProofMessage(rollEntry, pName, true)
			confirmAction(L("Bu mesaj loncaya gönderilsin mi?", "Send this message to your guild?") .. "\n\n" .. msg,
				L("Gönder", "Send"), function() RT.sendChatProof(msg, "GUILD") end)
		end,
	}
	if pOther or rollEntry.ninjaManual then
		entries[#entries + 1] = { kind = "sep" }
		entries[#entries + 1] = {
			key = "flag",
			text = rollEntry.ninjaManual
				and L("Manuel Ninja İşaretini Kaldır", "Remove Manual Ninja Flag")
				or L("Ninja Need Olarak İşaretle", "Flag as Ninja Need"),
			r = 1.0, g = 0.42, b = 0.38,
			func = function() RT.toggleManualNinja(rollEntry, pName) end,
		}
	end
	if pOther then
		entries[#entries + 1] = {
			key = "blacklist",
			text = isBl
				and L("Kara Listeden Çıkar: ", "Remove from Blacklist: ") .. pName
				or L("Kara Listeye Ekle: ", "Add to Blacklist: ") .. pName,
			r = isBl and 0.72 or 1.0, g = isBl and 0.90 or 0.34, b = isBl and 0.72 or 0.34,
			func = function()
				if isBl then
					RT.removeFromBlacklist(pName)
					Core.print(string.format(L("%s kara listeden çıkarıldı.", "%s removed from blacklist."), pName))
				else
					blacklistFromRoll(rollEntry, primary, dungeonName)
				end
			end,
		}
		entries[#entries + 1] = {
			key = "ignore",
			text = L("Oyuncuyu Sustur (Ignore): ", "Ignore Player: ") .. pName,
			r = 0.92, g = 0.76, b = 0.62,
			func = function() RT.ignorePlayer(pName) end,
		}
		entries[#entries + 1] = {
			key = "blizzReport",
			text = L("Blizzard Rapor Penceresi", "Open Blizzard Report Dialog"),
			r = 1.0, g = 0.56, b = 0.46,
			func = function() RT.openBlizzardReport(pName, pGuid, primary.chatLineID) end,
		}
	end

	for i = 1, #m._rows do m._rows[i]:Hide() end
	local y = -8
	local maxW = 216
	for i, e in ipairs(entries) do
		local b = m._rows[i]
		if not b then
			b = CreateFrame("Button", nil, m)
			b:RegisterForClicks("LeftButtonUp")
			local hl = b:CreateTexture(nil, "BACKGROUND")
			hl:SetAllPoints(b)
			hl:SetTexture(h.QL_HL)
			hl:SetBlendMode("ADD")
			hl:SetVertexColor(1.0, 0.84, 0.32, 0.40)
			hl:Hide()
			b._hl = hl
			local sep = b:CreateTexture(nil, "ARTWORK")
			sep:SetPoint("LEFT", 6, 0)
			sep:SetPoint("RIGHT", -6, 0)
			sep:SetHeight(2)
			sep:SetTexture(h.QL_HL)
			h.themed(sep, m, 0.55, 0.44, 0.26, 0.55)
			sep:Hide()
			b._sep = sep
			local fs = h.makeText(b, 11, h.FONT, h.C_PARCH[1], h.C_PARCH[2], h.C_PARCH[3])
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
				RunUI.closeRollMenu()
				if fn then fn() end
			end)
			m._rows[i] = b
		end
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", m, "TOPLEFT", 6, y)
		b:SetPoint("TOPRIGHT", m, "TOPRIGHT", -6, y)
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
			local w = h.textWidth(b._label) + 32
			if w > maxW then maxW = w end
			y = y - 22
		else
			b:SetHeight(20)
			b._clickable, b._fn = true, e.func
			b._sep:Hide()
			b._label:SetText(T(e.text))
			b._label:SetTextColor(e.r, e.g, e.b)
			b._label:Show()
			local w = h.textWidth(b._label) + 32
			if w > maxW then maxW = w end
			y = y - 20
		end
		b:Show()
	end

	m:SetSize(math.min(316, math.ceil(maxW)), math.abs(y) + 8)
	anchorMenuSmart(m, anchor, true)
	if W.rollCatcher then W.rollCatcher:Show() end
	m:Show()
	if m.Raise then m:Raise() end
end

-- ---------------------------------------------------------------------------------------------
-- Boss / Trash Loot Right-Click Context Menu (DungeonBookForeverLootMenu, Esc + Click-Outside)

function RunUI.closeLootMenu()
	if W.lootMenu and W.lootMenu:IsShown() then W.lootMenu:Hide() end
	if W.lootCatcher and W.lootCatcher:IsShown() then W.lootCatcher:Hide() end
end

local function ensureLootMenu()
	if W.lootMenu then return W.lootMenu end
	local h = H()
	local catcher = CreateFrame("Button", nil, UIParent)
	catcher:SetAllPoints(UIParent)
	catcher:SetFrameStrata("FULLSCREEN_DIALOG")
	catcher:SetFrameLevel(18)
	catcher:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	catcher:SetScript("OnClick", RunUI.closeLootMenu)
	catcher:Hide()
	W.lootCatcher = catcher

	local m = CreateFrame("Frame", "DungeonBookForeverLootMenu", UIParent, h.BD)
	m:SetSize(250, 140)
	m:SetFrameStrata("FULLSCREEN_DIALOG")
	m:SetFrameLevel(28)
	m:SetClampedToScreen(true)
	m:EnableMouse(true)
	h.styleCamelotWindow(m)
	local bg = m:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("TOPLEFT", 4, -4)
	bg:SetPoint("BOTTOMRIGHT", -4, 4)
	bg:SetTexture(h.DARK_BG)
	bg:SetVertexColor(0.08, 0.06, 0.05, 0.96)
	m._rows = {}
	m:SetScript("OnHide", RunUI.closeLootMenu)
	m:Hide()
	if UISpecialFrames and tinsert then tinsert(UISpecialFrames, "DungeonBookForeverLootMenu") end
	W.lootMenu = m
	return m
end

function RunUI.openLootMenu(anchor, itemInfo)
	if type(itemInfo) ~= "table" or not itemInfo.itemID then return end
	local h = H()
	RunUI.closeRollMenu()
	RunUI.closeLootMenu()
	local m = ensureLootMenu()

	local isRes = RT.isItemReserved(itemInfo.itemID, false)
	local st = RT.getGroupReserveStatus()
	local qr = h.LOOT_Q_RGB[itemInfo.quality or 3] or h.C_TITLE
	local bossSuffix = (type(itemInfo.boss) == "string" and itemInfo.boss ~= "") and (" — " .. itemInfo.boss) or ""
	local grpLblTr = st.isRaid and "Baskına (Raid) Duyur" or (st.inGroup and "Partiye Duyur" or "Sohbete Duyuru Hazırla")
	local grpLblEn = st.isRaid and "Announce to Raid" or (st.inGroup and "Announce to Party" or "Prepare Announcement in Chat")

	local entries = {}
	entries[#entries + 1] = {
		kind = "title",
		text = (itemInfo.name or ("Item #" .. tostring(itemInfo.itemID))) .. bossSuffix,
		r = qr[1], g = qr[2], b = qr[3],
	}
	entries[#entries + 1] = {
		key = "reserve",
		text = isRes
			and L("Rezerveyi Kaldır [HR]", "Remove Reserve [HR]")
			or L("Rezerve Et [HR]", "Reserve Item [HR]"),
		r = 1.0, g = isRes and 0.45 or 0.86, b = isRes and 0.38 or 0.24,
		func = function() RT.toggleReserve(itemInfo) end,
	}
	local isFavItem = Core.isItemFav and Core.isItemFav(itemInfo.itemID)
	entries[#entries + 1] = {
		key = "favItem",
		text = isFavItem
			and L("Favori Eşyalardan Çıkar", "Remove from Favourite Items")
			or L("Favori Eşyalara Ekle", "Add to Favourite Items"),
		r = 1.0, g = isFavItem and 0.65 or 0.92, b = isFavItem and 0.40 or 0.35,
		func = function() if Core.toggleItemFav then Core.toggleItemFav(itemInfo) end end,
	}
	entries[#entries + 1] = {
		key = "announceGroup",
		text = L(grpLblTr .. " (Link + Boss)", grpLblEn .. " (Link + Boss)"),
		r = 0.42, g = 0.88, b = 1.0,
		func = function() RT.announceSingleItemReserve(itemInfo) end,
	}
	if st.inGroup and not st.isLeader and st.leader then
		entries[#entries + 1] = {
			key = "whisperLeader",
			text = string.format(L("Lidere Fısılda (Rezerve İste): %s", "Whisper Leader (Ask Reserve): %s"), st.leader.name),
			r = 0.48, g = 0.94, b = 0.56,
			func = function() RT.askLeaderForSingleItem(itemInfo) end,
		}
	end
	if st.inGroup and st.isLeader and #(st.members or {}) > 0 then
		entries[#entries + 1] = {
			key = "whisperGroup",
			text = string.format(L("Gruba Fısılda (%d oyuncu, Link + Boss)", "Whisper Group (%d players, Link + Boss)"), #st.members),
			r = 0.95, g = 0.82, b = 0.42,
			func = function() RT.whisperGroupSingleItem(itemInfo) end,
		}
	end
	local targetName = RT.getWhisperTarget()
	if targetName then
		entries[#entries + 1] = {
			key = "whisperTarget",
			text = string.format(L("Hedefe Fısılda: %s", "Whisper Target: %s"), targetName),
			r = 0.95, g = 0.82, b = 0.42,
			func = function() RT.whisperTargetSingleItem(itemInfo, targetName) end,
		}
	end
	entries[#entries + 1] = {
		key = "prepareChat",
		text = L("Sohbet Kutusuna Hazırla (LFG / Özel)", "Prepare Message in Chat Box"),
		r = 0.86, g = 0.82, b = 0.72,
		func = function()
			local kind = (st.inGroup and not st.isLeader) and "member" or "party"
			local msg = RT.formatSingleItemReserveMessage(itemInfo, kind, true)
			if msg then RT.prepareChatBox(msg) end
		end,
	}
	entries[#entries + 1] = { kind = "sep" }
	entries[#entries + 1] = {
		key = "linkItem",
		text = L("Eşyayı Sohbete Bağla (Item Link)", "Link Item to Chat"),
		r = 0.72, g = 0.88, b = 1.0,
		func = function()
			local lk = itemInfo.link
			if (not lk or lk == "") and C_Item and C_Item.GetItemInfo then
				local okI, _, liveLk = pcall(C_Item.GetItemInfo, itemInfo.itemID)
				if okI and type(liveLk) == "string" and liveLk ~= "" then lk = liveLk end
			end
			if (not lk or lk == "") and GetItemInfo then
				local okI, _, liveLk = pcall(GetItemInfo, itemInfo.itemID)
				if okI and type(liveLk) == "string" and liveLk ~= "" then lk = liveLk end
			end
			RT.prepareChatBox(lk or ("[" .. tostring(itemInfo.name or ("Item #" .. tostring(itemInfo.itemID))) .. "]"))
		end,
	}
	entries[#entries + 1] = {
		key = "preview",
		text = L("Önizle (Dressing Room)", "Preview (Dressing Room)"),
		r = 0.82, g = 0.78, b = 0.70,
		func = function()
			if type(_G.DressUpItemLink) == "function" then
				pcall(_G.DressUpItemLink, itemInfo.link or ("item:" .. tostring(itemInfo.itemID)))
			end
		end,
	}

	for i = 1, #m._rows do m._rows[i]:Hide() end
	local y = -8
	local maxW = 240
	for i, e in ipairs(entries) do
		local b = m._rows[i]
		if not b then
			b = CreateFrame("Button", nil, m)
			b:RegisterForClicks("LeftButtonUp")
			local hl = b:CreateTexture(nil, "BACKGROUND")
			hl:SetAllPoints(b)
			hl:SetTexture(h.QL_HL)
			hl:SetBlendMode("ADD")
			hl:SetVertexColor(1.0, 0.84, 0.32, 0.40)
			hl:Hide()
			b._hl = hl
			local sep = b:CreateTexture(nil, "ARTWORK")
			sep:SetPoint("LEFT", 6, 0)
			sep:SetPoint("RIGHT", -6, 0)
			sep:SetHeight(2)
			sep:SetTexture(h.QL_HL)
			h.themed(sep, m, 0.55, 0.44, 0.26, 0.55)
			sep:Hide()
			b._sep = sep
			local fs = h.makeText(b, 11, h.FONT, h.C_PARCH[1], h.C_PARCH[2], h.C_PARCH[3])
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
				RunUI.closeLootMenu()
				if fn then fn() end
			end)
			m._rows[i] = b
		end
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", m, "TOPLEFT", 6, y)
		b:SetPoint("TOPRIGHT", m, "TOPRIGHT", -6, y)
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
			local w = h.textWidth(b._label) + 32
			if w > maxW then maxW = w end
			y = y - 22
		else
			b:SetHeight(20)
			b._clickable, b._fn = true, e.func
			b._sep:Hide()
			b._label:SetText(T(e.text))
			b._label:SetTextColor(e.r, e.g, e.b)
			b._label:Show()
			local w = h.textWidth(b._label) + 32
			if w > maxW then maxW = w end
			y = y - 20
		end
		b:Show()
	end

	m:SetSize(math.min(340, math.ceil(maxW)), math.abs(y) + 8)
	anchorMenuSmart(m, anchor, false)
	if W.lootCatcher then W.lootCatcher:Show() end
	m:Show()
	if m.Raise then m:Raise() end
end

-- ---------------------------------------------------------------------------------------------
-- Expose & Report Dialog (DungeonBookForeverExposeFrame, Esc-Closable, Policy-Safe)

local EXPOSE_CHANNELS = {
	{ key = "PARTY", slash = "/p", tr = "Grup/Baskın", en = "Party/Raid", direct = true },
	{ key = "GUILD", slash = "/g", tr = "Lonca",       en = "Guild",      direct = true },
	{ key = "SAY",   slash = "/s", tr = "Yakın (/s)",  en = "Say (/s)",   direct = false },
	{ key = "GEN",   slash = "/1", tr = "Genel (/1)",  en = "General /1", direct = false },
	{ key = "TRADE", slash = "/2", tr = "Ticaret (/2)", en = "Trade /2",  direct = false },
	{ key = "WORLD", slash = "/4", tr = "World (/4)",  en = "LFG/World",  direct = false },
}

local function findChannelSpec(key)
	for _, ch in ipairs(EXPOSE_CHANNELS) do
		if ch.key == key then return ch end
	end
	return EXPOSE_CHANNELS[1]
end

local function refreshExposePreview(keepText)
	local d = W.exposeDialog
	if not d or not S.exposeRoll then return end
	local h = H()
	local roll = S.exposeRoll
	local pName = S.exposePlayer
	local spec = findChannelSpec(S.exposeChannel)

	for _, btn in ipairs(d._chanBtns or {}) do
		h.styleNativeTextTab(btn, btn._chKey == S.exposeChannel, h.C_TITLE)
	end
	if not keepText then d._msgBox:SetText(RT.buildProofMessage(roll, pName, not S.exposePlain)) end -- never over the player's own edits

	if d._sendBtn then
		local direct = spec.direct == true
		if d._sendBtn.SetEnabled then d._sendBtn:SetEnabled(direct) end
		d._sendBtn:SetAlpha(direct and 1.0 or 0.42)
		h.setButtonText(d._sendBtn, S.exposeChannel == "GUILD"
			and L("Loncaya Gönder", "Send to Guild")
			or L("Gruba Gönder", "Send to Group"))
	end
	if d._hint then
		if spec.direct then
			d._hint:SetText(T(L("Grup/Lonca için direkt gönderebilir veya 'Sohbete Hazırla' ile onaylayarak atabilirsin.",
				"Send directly to Group/Guild, or use 'Prepare in Chat' to review and press Enter.")))
		else
			d._hint:SetText(T(L("Genel kanallarda spam/ceza riskine karşı mesaj sohbet kutusuna hazırlanır; Enter ile sen gönderirsin.",
				"To keep public channels policy-safe, message is prepared in your chat box for you to press Enter.")))
		end
	end

	local pr = findRollPlayer(roll, pName)
	local isBl = pr and RT.isBlacklisted(pName, pr.guid) ~= nil or false
	local pOther = pr ~= nil and not pr.isSelf
	for _, btn in ipairs({ d._blBtn, d._ignBtn, d._repBtn }) do
		if btn.SetEnabled then btn:SetEnabled(pOther) end
		btn:SetAlpha(pOther and 1.0 or 0.42)
	end
	if d._blBtn then
		h.setButtonText(d._blBtn, isBl and L("Kara Listede", "Blacklisted") or L("Kara Listeye Ekle", "Add to Blacklist"))
	end
end

local function buildExposeDialog()
	if W.exposeDialog then return W.exposeDialog end
	local h = H()
	local d = CreateFrame("Frame", "DungeonBookForeverExposeFrame", UIParent, h.BD)
	d:SetSize(468, 306)
	d:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
	d:SetFrameStrata("DIALOG")
	d:SetFrameLevel(40)
	d:SetClampedToScreen(true)
	d:SetMovable(true)
	d:EnableMouse(true)
	d:RegisterForDrag("LeftButton")
	h.styleCamelotWindow(d)
	if d._borderFrame then d._borderFrame:SetFrameLevel((d:GetFrameLevel() or 40) + 6) end
	d:SetScript("OnDragStart", function(self) self:StartMoving() end)
	d:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		if self.SetUserPlaced then self:SetUserPlaced(false) end
	end)
	if UISpecialFrames and tinsert then tinsert(UISpecialFrames, "DungeonBookForeverExposeFrame") end

	local title = h.makeText(d, 13, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	title:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -10)
	title:SetText(T(L("Ninja İfşa & Kanıt Paylaşımı", "Ninja Expose & Roll Proof")))
	d._title = title

	local close = h.makeRedButton(d, h.RED_BUTTON.close, function() d:Hide() end)
	close:SetPoint("TOPRIGHT", d, "TOPRIGHT", -6, -6)
	h.makeQuestLogDivider(d, -32)

	local ico = d:CreateTexture(nil, "ARTWORK")
	ico:SetSize(28, 28)
	ico:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -40)
	d._itemIcon = ico

	local itemLbl = h.makeText(d, 12, h.FONT, 1, 1, 1)
	itemLbl:SetPoint("TOPLEFT", ico, "TOPRIGHT", 8, 0)
	itemLbl:SetPoint("TOPRIGHT", d, "TOPRIGHT", -14, -40)
	itemLbl:SetJustifyH("LEFT")
	d._itemLbl = itemLbl

	local reasonLbl = h.makeText(d, 11, h.FONT, 1.0, 0.48, 0.42)
	reasonLbl:SetPoint("TOPLEFT", itemLbl, "BOTTOMLEFT", 0, -2)
	reasonLbl:SetPoint("TOPRIGHT", d, "TOPRIGHT", -14, -56)
	reasonLbl:SetJustifyH("LEFT")
	d._reasonLbl = reasonLbl

	local rollsTxt = h.makeText(d, 10, h.FONT, 0.84, 0.80, 0.72)
	rollsTxt:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -74)
	rollsTxt:SetPoint("TOPRIGHT", d, "TOPRIGHT", -14, -74)
	rollsTxt:SetJustifyH("LEFT")
	if rollsTxt.SetWordWrap then rollsTxt:SetWordWrap(true) end
	if rollsTxt.SetMaxLines then rollsTxt:SetMaxLines(3) end
	d._rollsTxt = rollsTxt

	h.makeQuestLogDivider(d, -114)

	-- Channel Tabs Row
	local chBar = CreateFrame("Frame", nil, d)
	chBar:SetPoint("TOPLEFT", d, "TOPLEFT", 10, -120)
	chBar:SetPoint("TOPRIGHT", d, "TOPRIGHT", -10, -120)
	chBar:SetHeight(22)
	d._chanBtns = {}
	local cx = 2
	for i, ch in ipairs(EXPOSE_CHANNELS) do
		local cb = h.makeNativeTextTab(chBar, L(ch.tr, ch.en), 10, function()
			S.exposeChannel = ch.key
			S.exposePlain = false
			refreshExposePreview()
		end)
		cb._chKey = ch.key
		cb:SetHeight(20)
		local bw = math.max(54, math.ceil(h.textWidth(cb._label)) + 12)
		cb:SetWidth(bw)
		cb:SetPoint("LEFT", chBar, "LEFT", cx, 0)
		cx = cx + bw + 4
		d._chanBtns[i] = cb
	end

	-- Message EditBox (editable + Ctrl+C copyable, H.getUiFont())
	local boxWrap = CreateFrame("Frame", nil, d, h.BD)
	boxWrap:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -148)
	boxWrap:SetPoint("TOPRIGHT", d, "TOPRIGHT", -14, -148)
	boxWrap:SetHeight(56)
	if boxWrap.SetBackdrop then
		boxWrap:SetBackdrop({
			bgFile = h.DARK_BG, edgeFile = h.TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 10,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		boxWrap:SetBackdropColor(0.04, 0.04, 0.05, 0.94)
		h.themed(boxWrap, d, h.C_BRONZE2[1] * 1.4, h.C_BRONZE2[2] * 1.4, h.C_BRONZE2[3] * 1.4, 0.90)
	end
	local eb = CreateFrame("EditBox", nil, boxWrap)
	eb:SetPoint("TOPLEFT", boxWrap, "TOPLEFT", 7, -6)
	eb:SetPoint("BOTTOMRIGHT", boxWrap, "BOTTOMRIGHT", -7, 6)
	eb:SetAutoFocus(false)
	if eb.SetMultiLine then eb:SetMultiLine(true) end
	if eb.SetMaxLetters then eb:SetMaxLetters(255) end
	eb:SetFont(h.getUiFont(), 11, "")
	eb:SetTextColor(0.96, 0.93, 0.85)
	eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	d._msgBox = eb

	local hint = h.makeText(d, 10, h.FONT, 0.72, 0.70, 0.64)
	hint:SetPoint("TOPLEFT", boxWrap, "BOTTOMLEFT", 2, -5)
	hint:SetPoint("TOPRIGHT", boxWrap, "BOTTOMRIGHT", -2, -5)
	hint:SetJustifyH("LEFT")
	if hint.SetWordWrap then hint:SetWordWrap(true) end
	d._hint = hint

	-- Row 1 Buttons: Direct Group/Guild Send | Prepare in Chat Box | Copy Plain Text (Discord)
	local sendBtn = h.makeCamelotButton(d, 138, 22, L("Gruba Gönder", "Send to Group"), function()
		local spec = findChannelSpec(S.exposeChannel)
		if not spec.direct then return end
		local txt = d._msgBox:GetText() or ""
		if txt ~= "" and RT.sendChatProof(txt, S.exposeChannel) then
			Core.print(L("Kanıt mesajı gönderildi.", "Roll proof message sent."))
		end
	end)
	sendBtn:SetPoint("TOPLEFT", d, "TOPLEFT", 14, -238)
	d._sendBtn = sendBtn

	local prepBtn = h.makeCamelotButton(d, 146, 22, L("Sohbete Hazırla", "Prepare in Chat"), function()
		local spec = findChannelSpec(S.exposeChannel)
		local txt = d._msgBox:GetText() or ""
		if txt ~= "" then
			RT.prepareChatBox(txt, spec.slash)
		end
	end)
	prepBtn:SetPoint("LEFT", sendBtn, "RIGHT", 8, 0)
	d._prepBtn = prepBtn

	local copyBtn = h.makeCamelotButton(d, 140, 22, L("Kopyala (Discord)", "Copy (Discord)"), function()
		S.exposePlain = true
		refreshExposePreview()
		if d._msgBox.SetFocus then d._msgBox:SetFocus() end
		if d._msgBox.HighlightText then d._msgBox:HighlightText() end
		Core.print(L("Düz metin seçildi — kopyalamak için Ctrl+C bas.", "Plain text selected — press Ctrl+C to copy."))
	end)
	copyBtn:SetPoint("LEFT", prepBtn, "RIGHT", 8, 0)
	d._copyBtn = copyBtn

	-- Row 2 Buttons: Add to Blacklist | Ignore Player | Blizzard Report
	local blBtn = h.makeCamelotButton(d, 146, 22, L("Kara Listeye Ekle", "Add to Blacklist"), function()
		local pr = findRollPlayer(S.exposeRoll, S.exposePlayer)
		if not pr or pr.isSelf then return end
		local _, blKey = RT.isBlacklisted(pr.name, pr.guid)
		if blKey then
			RT.removeFromBlacklist(blKey)
			Core.print(string.format(L("%s kara listeden çıkarıldı.", "%s removed from blacklist."), S.exposePlayer))
		else
			blacklistFromRoll(S.exposeRoll, pr, S.exposeDungeon)
		end
		refreshExposePreview(true)
	end)
	blBtn:SetPoint("TOPLEFT", sendBtn, "BOTTOMLEFT", 0, -8)
	d._blBtn = blBtn

	local ignBtn = h.makeCamelotButton(d, 138, 22, L("Sustur (Ignore)", "Ignore Player"), function()
		local pr = findRollPlayer(S.exposeRoll, S.exposePlayer)
		if pr and not pr.isSelf then RT.ignorePlayer(pr.name) end
	end)
	ignBtn:SetPoint("LEFT", blBtn, "RIGHT", 8, 0)
	d._ignBtn = ignBtn

	local repBtn = h.makeCamelotButton(d, 140, 22, L("Blizzard Rapor", "Blizzard Report"), function()
		local pr = findRollPlayer(S.exposeRoll, S.exposePlayer)
		if pr and not pr.isSelf then RT.openBlizzardReport(pr.name, pr.guid, pr.chatLineID) end
	end)
	repBtn:SetPoint("LEFT", ignBtn, "RIGHT", 8, 0)
	d._repBtn = repBtn

	d:Hide()
	W.exposeDialog = d
	return d
end

function RunUI.openExposeDialog(rollEntry, playerName, dungeonName)
	if not rollEntry then return end
	local h = H()
	local d = buildExposeDialog()
	local primary = playerName and findRollPlayer(rollEntry, playerName) or rollPrimaryPlayer(rollEntry)
	S.exposeRoll = rollEntry
	S.exposePlayer = primary and primary.name or nil
	S.exposeDungeon = dungeonName or (RT.getActiveRun() and RT.getActiveRun().dungeonName) or ""
	S.exposePlain = false

	d._title:SetText(T(L("Ninja İfşa & Kanıt Paylaşımı", "Ninja Expose & Roll Proof")))
	d._itemIcon:SetTexture(rollEntry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
	local qr = h.LOOT_Q_RGB[rollEntry.quality or 1] or h.LOOT_Q_RGB[1]
	d._itemLbl:SetText(h.rgbHex(qr[1], qr[2], qr[3]) .. T(rollEntry.itemName or "Item") .. "|r"
		.. (primary and ("   " .. colorPlayer(primary.name, primary.classFile)) or ""))
	if rollEntry.ninjaReason then
		d._reasonLbl:SetText(T(L("Sebep: ", "Reason: ") .. rollEntry.ninjaReason))
		d._reasonLbl:SetTextColor(1.0, 0.45, 0.38)
	else
		d._reasonLbl:SetText(T(L("Zar Kanıtı Paylaşımı", "Roll Proof Summary")))
		d._reasonLbl:SetTextColor(0.76, 0.84, 0.94)
	end

	local rParts = {}
	for _, pr in ipairs(rollEntry.rolls or {}) do
		local tag = colorPlayer(pr.name, pr.classFile) .. ": " .. choiceLabel(pr.choice)
		if pr.roll then tag = tag .. " |cffffd700" .. tostring(pr.roll) .. "|r" end
		if pr.isWinner then tag = tag .. " |cff47e66b[" .. T(L("Kazandı", "Won")) .. "]|r" end
		rParts[#rParts + 1] = tag
	end
	d._rollsTxt:SetText(#rParts > 0 and table.concat(rParts, "   |   ") or T(L("Zar detayı bulunamadı.", "No roll details recorded.")))

	for i, ch in ipairs(EXPOSE_CHANNELS) do
		if d._chanBtns[i] then h.setButtonText(d._chanBtns[i], L(ch.tr, ch.en)) end
	end
	h.setButtonText(d._prepBtn, L("Sohbete Hazırla", "Prepare in Chat"))
	h.setButtonText(d._copyBtn, L("Kopyala (Discord)", "Copy (Discord)"))
	h.setButtonText(d._ignBtn, L("Sustur (Ignore)", "Ignore Player"))
	h.setButtonText(d._repBtn, L("Blizzard Rapor", "Blizzard Report"))

	refreshExposePreview()
	d:Show()
	if d.Raise then d:Raise() end
end

-- ---------------------------------------------------------------------------------------------
-- Live Dungeon Run HUD (DungeonBookForeverRunFrame)

local HUD = {
	w = 268, head = 27, stats = 38, avatarSize = 36, avatarGap = 5, cols = 6,
	bossItemH = 22, maxBossLootH = 144, rollH = 38, maxRollsH = 156,
	microH = 19, foot = 21, pad = 8,
}

local function sameBossRef(sel, boss)
	if not sel or not boss then return false end
	if sel.npcId and boss.npcId then return sel.npcId == boss.npcId end
	return sel.name == boss.name
end

local function findBossLootEntry(run, boss)
	return run and run.dungeonKey and Core.findBossLoot(run.dungeonKey, boss) or nil
end

local function hudTipAnchor()
	local f = W.runHud
	if f and f.GetCenter and UIParent and UIParent.GetWidth then
		local scale = (f.GetScale and tonumber(f:GetScale())) or 1
		if scale <= 0 then scale = 1 end
		local cx = f:GetCenter()
		cx = tonumber(cx)
		local uiW = tonumber(UIParent:GetWidth())
		if cx and uiW and (cx * scale) > (uiW * 0.5) then
			return "ANCHOR_LEFT"
		end
	end
	return "ANCHOR_RIGHT"
end

local function showBossAvatarTip(btn)
	local b = btn._boss
	if not b or not GameTooltip then return end
	local h = H()
	GameTooltip:SetOwner(btn, hudTipAnchor())
	GameTooltip:ClearLines()
	GameTooltip:AddLine(T(b.name), h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	local meta = {}
	if b.kind == "rare" then meta[#meta + 1] = L("Nadir", "Rare") end
	if b.level and b.level > 0 then meta[#meta + 1] = L("Seviye ", "Level ") .. tostring(b.level) end
	if b.wing and b.wing ~= "" then meta[#meta + 1] = b.wing end
	if #meta > 0 then GameTooltip:AddLine(T(table.concat(meta, "  |  ")), 0.84, 0.80, 0.72) end
	if b.killed then
		local tStr = b.killedAt and (" (" .. Util.formatDuration(b.killedAt) .. ")") or ""
		GameTooltip:AddLine(T(L("Kesildi", "Defeated") .. tStr), 0.32, 0.94, 0.45)
	else
		GameTooltip:AddLine(T(L("Hayatta", "Alive")), 1.0, 0.76, 0.34)
	end
	local run = RT.getActiveRun()
	local lb = findBossLootEntry(run, b)
	if lb and lb.items and #lb.items > 0 then
		GameTooltip:AddLine(T(string.format(L("%d eşya düşürür", "%d drops"), #lb.items)), 0.72, 0.88, 1.0)
	end
	GameTooltip:AddLine(T(L("<Sol tık: Eşyalarını göster / gizle>", "<Left-click: Show / hide drops>")), 0.10, 1.00, 0.10, true)
	GameTooltip:AddLine(T(L("<Sağ tık: Zindan Kitabında aç>", "<Right-click: Open in Dungeon Book>")), 0.72, 0.72, 0.72, true)
	GameTooltip:Show()
end

local function getBossAvatarBtn(f, idx)
	local b = f._avatars[idx]
	if b then return b end
	b = CreateFrame("Button", nil, f._bossBox)
	b:SetSize(HUD.avatarSize, HUD.avatarSize)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	local ico = b:CreateTexture(nil, "ARTWORK")
	ico:SetSize(26, 26)
	ico:SetPoint("CENTER", 0, 0)
	if b.CreateMaskTexture then
		local mask = b:CreateMaskTexture()
		if mask and mask.SetTexture then
			mask:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetAllPoints(ico)
			if ico.AddMaskTexture then ico:AddMaskTexture(mask) end
			b._mask = mask
		end
	end
	b._ico = ico

	local ring = b:CreateTexture(nil, "OVERLAY", nil, 1)
	ring:SetSize(60, 60)
	ring:SetPoint("TOPLEFT", 0, 0)
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	b._ring = ring

	local selGlow = b:CreateTexture(nil, "OVERLAY", nil, 2)
	selGlow:SetSize(42, 42)
	selGlow:SetPoint("CENTER", 0, 0)
	selGlow:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	selGlow:SetBlendMode("ADD")
	selGlow:SetVertexColor(1.0, 0.84, 0.26, 0.95)
	selGlow:Hide()
	b._selGlow = selGlow

	local chk = b:CreateTexture(nil, "OVERLAY", nil, 3)
	chk:SetSize(15, 15)
	chk:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	chk:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
	chk:Hide()
	b._chk = chk

	b:SetScript("OnEnter", showBossAvatarTip)
	b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	b:SetScript("OnClick", function(self, btn)
		local run = RT.getActiveRun()
		local boss = self._boss
		if not run or not boss then return end
		if btn == "RightButton" then
			if run.dungeonKey and ns.UI and ns.UI.openDungeonGuide then
				ns.UI.openDungeonGuide(run.dungeonKey)
			end
			return
		end
		if S.selectedBoss and S.selectedBoss.runId == run.id and sameBossRef(S.selectedBoss, boss) then
			S.selectedBoss = nil
		else
			S.selectedBoss = { runId = run.id, name = boss.name, npcId = boss.npcId }
		end
		if f._bossLootScroll and f._bossLootScroll.SetVerticalScroll then
			f._bossLootScroll:SetVerticalScroll(0)
		end
		RunUI.updateRunHud()
	end)
	f._avatars[idx] = b
	return b
end

-- One item of a boss, in the run window's drawer and in the window beside a boss on the map: tooltip, link, compare,
-- preview and the loot menu
local function getBossLootRow(parent, pool, idx)
	local r = pool[idx]
	if r then return r end
	local h = H()
	r = CreateFrame("Button", nil, parent)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local hl = r:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(r)
	hl:SetTexture(h.QL_HL)
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1.0, 0.85, 0.36, 0.36)
	hl:Hide()
	r._hl = hl

	local ico = r:CreateTexture(nil, "ARTWORK")
	ico:SetSize(16, 16)
	ico:SetPoint("LEFT", r, "LEFT", 4, 0)
	if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	r._ico = ico

	local meta = h.makeText(r, 10, h.FONT, 0.76, 0.72, 0.64)
	meta:SetPoint("RIGHT", r, "RIGHT", -4, 0)
	meta:SetJustifyH("RIGHT")
	r._meta = meta

	local name = h.makeText(r, 11, h.FONT, 1, 1, 1)
	name:SetPoint("LEFT", ico, "RIGHT", 6, 0)
	name:SetPoint("RIGHT", meta, "LEFT", -6, 0)
	name:SetJustifyH("LEFT")
	if name.SetWordWrap then name:SetWordWrap(false) end
	r._name = name

	r:SetScript("OnEnter", function(self)
		self._hl:Show()
		if self._item then h.showLootItemTip(self, self._item, false) end
	end)
	r:SetScript("OnLeave", function(self)
		self._hl:Hide()
		h.hideLootTooltip()
	end)
	r:SetScript("OnClick", function(self, btn)
		local it = self._item
		if not it then return end
		if btn == "RightButton" then
			h.hideLootTooltip()
			RunUI.openLootMenu(self, {
				itemID = it.itemID,
				name = it._name,
				quality = it._q,
				icon = it._icon,
				link = it._link,
				boss = it.bossName,
				dungeonKey = it.dungeonKey,
				dungeonName = it.dungeonName,
			})
			return
		end
		if Core.tryLinkItemToChat(it.itemID, it._name, it._q, it._link) then return end
		local shift = (IsShiftKeyDown and IsShiftKeyDown()) or (IsModifiedClick and IsModifiedClick("COMPAREITEMS"))
		if shift then
			h.toggleLootCompareForRow(self, it)
			return
		end
		local dress = (IsModifiedClick and IsModifiedClick("DRESSUP")) or (IsControlKeyDown and IsControlKeyDown())
		if dress and type(_G.DressUpItemLink) == "function" then
			pcall(_G.DressUpItemLink, it._link or ("item:" .. tostring(it.itemID)))
		end
	end)
	pool[idx] = r
	return r
end

-- Fills a row and returns its height. wrap: a long name goes on in a second line; the run window keeps rows of one height.
local function paintBossLootRow(r, tup, bossName, dungeonKey, dungeonName, rowW, wrap)
	local h = H()
	local name, q, ilvl, slot, icon, link, isFo, seenDrops = Core.getItemDisplayInfo(tup)
	r._item = {
		itemID = tup[1], tuple = tup, indent = 0, sourceText = L("Kaynak: ", "Drops from: ") .. bossName,
		bossName = bossName, dungeonKey = dungeonKey, dungeonName = dungeonName,
		_name = name, _q = q, _ilvl = ilvl, _slot = slot, _icon = icon, _link = link, _seenDrops = seenDrops,
	}
	r._ico:SetTexture(icon)
	local qr = h.LOOT_Q_RGB[q] or h.LOOT_Q_RGB[1]
	local disp = T(name)
	local isRes, resRec = RT.isItemReserved(tup[1], false)
	if isRes then
		local active = not resRec or resRec.enabled ~= false
		disp = (active and "|cffffd700[HR]|r " or "|cff888888[HR]|r ") .. disp
	end
	if isFo then disp = disp .. " |cff55d6ff[" .. T(L("Yeni", "New")) .. "]|r" end
	r._name:SetText(disp)
	r._name:SetTextColor(qr[1], qr[2], qr[3])

	local slotTxt = h.formatLootSlot(slot)
	local mParts = {}
	if slotTxt ~= "" then mParts[#mParts + 1] = slotTxt end
	if ilvl > 0 then mParts[#mParts + 1] = "iLv " .. tostring(ilvl) end
	local mTxt = table.concat(mParts, " · ")
	r._meta:SetText(T(mTxt))
	local mw = mTxt ~= "" and math.min(wrap and 140 or 96, math.max(32, math.ceil(h.textWidth(r._meta)) + 4)) or 1
	r._meta:SetWidth(mw)

	local rowH = HUD.bossItemH
	if wrap then
		r._name:ClearAllPoints()
		r._name:SetPoint("LEFT", r._ico, "RIGHT", 6, 0)
		r._name:SetWidth(rowW - mw - 36)
		if r._name.SetWordWrap then r._name:SetWordWrap(true) end
		rowH = math.max(rowH, math.ceil(h.num(r._name:GetStringHeight()) or 0) + 8)
	end
	r:SetSize(rowW, rowH)
	r:Show()
	return rowH
end

local function showRollRowTooltip(row)
	local entry = row._entry
	if not entry or not GameTooltip then return end
	local h = H()
	GameTooltip:SetOwner(row, hudTipAnchor())
	GameTooltip:ClearLines()
	local qr = h.LOOT_Q_RGB[entry.quality or 1] or h.LOOT_Q_RGB[1]
	GameTooltip:AddLine(T(entry.itemName or "Item"), qr[1], qr[2], qr[3])
	if (entry.ninjaLevel or 0) > 0 then
		GameTooltip:AddLine(
			T((entry.ninjaLevel >= 2 and L("[NINJA NEED] ", "[NINJA NEED] ") or L("[ŞÜPHELİ] ", "[SUSPICIOUS] "))
				.. (entry.ninjaReason or "")),
			entry.ninjaLevel >= 2 and 1.0 or 1.0,
			entry.ninjaLevel >= 2 and 0.30 or 0.78,
			entry.ninjaLevel >= 2 and 0.28 or 0.22, true)
	end
	if #(entry.rolls or {}) > 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(T(L("Zar Dökümü:", "Roll Breakdown:")), h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
		for _, pr in ipairs(entry.rolls) do
			local left = colorPlayer(pr.name, pr.classFile)
			local right = choiceLabel(pr.choice) .. (pr.roll and ("  |cffffd700" .. tostring(pr.roll) .. "|r") or "")
			if pr.isWinner then right = right .. "  |cff47e66b[" .. T(L("Kazandı", "Won")) .. "]|r" end
			GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
		end
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(T(L("<Sağ tık: Rapor / Kara Liste / İfşa menüsü>", "<Right-click: Report / Blacklist / Expose menu>")), 0.10, 1.00, 0.10, true)
	GameTooltip:Show()
end

local function makeRollRow(parent, pool, idx, rowW, dungeonNameGetter)
	local r = pool[idx]
	if r then return r end
	local h = H()
	r = CreateFrame("Button", nil, parent)
	r:SetSize(rowW, HUD.rollH)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local bg = r:CreateTexture(nil, "BACKGROUND", nil, -1)
	bg:SetAllPoints(r)
	bg:SetTexture(h.QL_HL)
	bg:SetVertexColor(0.95, 0.18, 0.18, 0.24)
	bg:Hide()
	r._ninjaBg = bg

	local hl = r:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(r)
	hl:SetTexture(h.QL_HL)
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1.0, 0.84, 0.34, 0.32)
	hl:Hide()
	r._hl = hl

	-- Item Icon button (hover shows private compare-guarded loot tooltip, Shift+Click links to chat)
	local icoBtn = CreateFrame("Button", nil, r)
	icoBtn:SetSize(24, 24)
	icoBtn:SetPoint("LEFT", r, "LEFT", 4, 0)
	icoBtn:RegisterForClicks("LeftButtonUp")
	local ico = icoBtn:CreateTexture(nil, "ARTWORK")
	ico:SetAllPoints(icoBtn)
	if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	icoBtn._tex = ico
	icoBtn:SetScript("OnEnter", function(self)
		local e = r._entry
		if e and e.itemID then
			h.showLootItemTip(r, { itemID = e.itemID, _name = e.itemName, _q = e.quality, _link = e.itemLink, indent = 0 }, false)
		end
	end)
	icoBtn:SetScript("OnLeave", function() h.hideLootTooltip() end)
	icoBtn:SetScript("OnClick", function()
		local e = r._entry
		if e then Core.tryLinkItemToChat(e.itemID, e.itemName, e.quality, e.itemLink) end
	end)
	r._icoBtn = icoBtn

	local repBtn = h.makeCamelotButton(r, 44, 18, L("Rapor", "Report"), function(self)
		if r._entry then
			local dn = dungeonNameGetter and dungeonNameGetter(r) or nil
			RunUI.openRollMenu(self, r._entry, dn)
		end
	end)
	repBtn:SetPoint("RIGHT", r, "RIGHT", -2, 0)
	r._repBtn = repBtn

	local expBtn = h.makeCamelotButton(r, 38, 18, L("İfşa", "Expose"), function()
		if r._entry then
			local dn = dungeonNameGetter and dungeonNameGetter(r) or nil
			RunUI.openExposeDialog(r._entry, nil, dn)
		end
	end)
	expBtn:SetPoint("RIGHT", repBtn, "LEFT", -3, 0)
	r._expBtn = expBtn

	local topLbl = h.makeText(r, 11, h.FONT, 1, 1, 1)
	topLbl:SetPoint("TOPLEFT", icoBtn, "TOPRIGHT", 6, 1)
	topLbl:SetPoint("RIGHT", expBtn, "LEFT", -4, 0)
	topLbl:SetJustifyH("LEFT")
	if topLbl.SetWordWrap then topLbl:SetWordWrap(false) end
	r._top = topLbl

	local subLbl = h.makeText(r, 10, h.FONT, 0.80, 0.76, 0.68)
	subLbl:SetPoint("TOPLEFT", topLbl, "BOTTOMLEFT", 0, -2)
	subLbl:SetPoint("RIGHT", expBtn, "LEFT", -4, 0)
	subLbl:SetJustifyH("LEFT")
	if subLbl.SetWordWrap then subLbl:SetWordWrap(false) end
	r._sub = subLbl

	r:SetScript("OnEnter", function(self)
		self._hl:Show()
		showRollRowTooltip(self)
	end)
	r:SetScript("OnLeave", function(self)
		self._hl:Hide()
		if GameTooltip then GameTooltip:Hide() end
	end)
	r:SetScript("OnClick", function(self, btn)
		local e = self._entry
		if not e then return end
		if Core.tryLinkItemToChat(e.itemID, e.itemName, e.quality, e.itemLink) then return end
		local dn = dungeonNameGetter and dungeonNameGetter(self) or nil
		if btn == "RightButton" then
			RunUI.openRollMenu(self, e, dn)
		else
			RunUI.openExposeDialog(e, nil, dn)
		end
	end)

	pool[idx] = r
	return r
end

local function paintRollRow(r, entry, compactClean)
	local h = H()
	r._entry = entry
	r._icoBtn._tex:SetTexture(entry.icon or "Interface\\Icons\\INV_Misc_QuestionMark")

	local qr = h.LOOT_Q_RGB[entry.quality or 1] or h.LOOT_Q_RGB[1]
	local ninjaLvl = entry.ninjaLevel or 0
	local badge = ""
	if ninjaLvl >= 2 then
		badge = "|cffff3838[" .. T(L("NİNJA", "NINJA")) .. "]|r "
		r._ninjaBg:SetVertexColor(0.95, 0.16, 0.16, 0.28)
		r._ninjaBg:Show()
	elseif ninjaLvl == 1 then
		badge = "|cffffc436[?]|r "
		r._ninjaBg:SetVertexColor(0.95, 0.72, 0.16, 0.18)
		r._ninjaBg:Show()
	else
		r._ninjaBg:Hide()
	end

	local showBtns = (not compactClean) or (ninjaLvl > 0)
	r._expBtn:SetShown(showBtns)
	r._repBtn:SetShown(showBtns)
	r._top:ClearAllPoints()
	r._top:SetPoint("TOPLEFT", r._icoBtn, "TOPRIGHT", 6, 1)
	r._sub:ClearAllPoints()
	r._sub:SetPoint("TOPLEFT", r._top, "BOTTOMLEFT", 0, -2)
	if showBtns then
		r._top:SetPoint("RIGHT", r._expBtn, "LEFT", -4, 0)
		r._sub:SetPoint("RIGHT", r._expBtn, "LEFT", -4, 0)
		h.setButtonText(r._expBtn, L("İfşa", "Expose"))
		h.setButtonText(r._repBtn, L("Rapor", "Report"))
	else
		r._top:SetPoint("RIGHT", r, "RIGHT", -4, 0)
		r._sub:SetPoint("RIGHT", r, "RIGHT", -4, 0)
	end

	r._top:SetText(badge .. h.rgbHex(qr[1], qr[2], qr[3]) .. T(entry.itemName or "Item") .. "|r")

	local mePart
	if entry.myChoice then
		mePart = T(L("Sen: ", "You: ")) .. choiceLabel(entry.myChoice) .. (entry.myRoll and (" |cffffd700" .. tostring(entry.myRoll) .. "|r") or "")
	else
		mePart = T(L("Sen: -", "You: -"))
	end
	local winPart
	if entry.allPassed then
		winPart = "|cff888888" .. T(L("Herkes Pas", "All Passed")) .. "|r"
	elseif entry.winner then
		local wr = entry.winnerRoll and (" (" .. tostring(entry.winnerRoll) .. ")") or ""
		winPart = T(L("Kazanan: ", "Won: ")) .. colorPlayer(entry.winner, entry.winnerClass) .. wr
	else
		winPart = "|cff9ec5e6" .. T(L("Zar atılıyor...", "Rolling...")) .. "|r"
	end
	r._sub:SetText(mePart .. "  |cff6e655a|||r  " .. winPart)
end

-- "Ninja (1)", "Suspect (2)" or, with both, "Ninja (1) [?] (2)"
local function flagLabel(ninjas, suspects)
	if ninjas > 0 and suspects > 0 then return string.format("Ninja (%d) [?] (%d)", ninjas, suspects) end
	if suspects > 0 then return string.format(L("Şüpheli (%d)", "Suspect (%d)"), suspects) end
	return string.format("Ninja (%d)", ninjas)
end

local function makeMicroLink(parent, txt, onClick)
	local h = H()
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(17)
	b:RegisterForClicks("LeftButtonUp")
	local lbl = h.makeText(b, 9.5, h.FONT, 0.66, 0.64, 0.58)
	lbl:SetPoint("CENTER", 0, 0)
	b._label = lbl
	b._baseRGB = { 0.66, 0.64, 0.58 }
	b:SetScript("OnEnter", function(self)
		self._label:SetTextColor(1.0, 0.86, 0.36)
	end)
	b:SetScript("OnLeave", function(self)
		local c = self._baseRGB
		self._label:SetTextColor(c[1], c[2], c[3])
	end)
	b:SetScript("OnClick", onClick)
	lbl:SetText(T(txt))
	return b
end

local function setMicroLink(btn, txt, r, g, b)
	local h = H()
	btn._label:SetText(T(txt))
	btn._baseRGB = { r or 0.66, g or 0.64, b or 0.58 }
	btn._label:SetTextColor(btn._baseRGB[1], btn._baseRGB[2], btn._baseRGB[3])
	btn:SetWidth(math.max(28, math.ceil(h.textWidth(btn._label)) + 8))
end

local function showGoldTooltip(btn)
	local run = RT.getActiveRun()
	if not run or not GameTooltip then return end
	local h = H()
	local el = math.max(1, RT.getElapsedSeconds(run))
	local includeVendor = not ns.db or ns.db.runHudIncludeVendor ~= false
	local cash = (run.lootedCopper or 0) + (run.questCopper or 0)
	local vendor = run.vendorCopper or 0
	local total = cash + (includeVendor and vendor or 0)
	local gph = math.floor(total * 3600 / el)
	GameTooltip:SetOwner(btn, hudTipAnchor())
	GameTooltip:ClearLines()
	GameTooltip:AddLine(T(L("Ganimet değeri", "Loot value")), h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	GameTooltip:AddLine(T(includeVendor
		and L("Topladığın altın ile düşen eşyaların satıcı (vendor) değerinin toplamı.",
			"The gold you looted plus what the items you looted sell for at a vendor.")
		or L("Yalnızca doğrudan topladığın altın (eşya satıcı değeri kapalı).",
			"Only the gold you looted directly (vendor value is off).")),
		0.92, 0.90, 0.86, true)
	GameTooltip:AddLine(" ")
	GameTooltip:AddDoubleLine(T(L("Toplanan Nakit:", "Looted Coin:")), Core.formatMoney(run.lootedCopper or 0, true) or "0c", 0.85, 0.85, 0.85, 1, 1, 1)
	if (run.questCopper or 0) > 0 then
		GameTooltip:AddDoubleLine(T(L("Görev Altını:", "Quest Gold:")), Core.formatMoney(run.questCopper or 0, true) or "0c", 0.85, 0.85, 0.85, 1, 1, 1)
	end
	GameTooltip:AddDoubleLine(T(L("Eşya Satıcı Değeri:", "Items Vendor Est.:")), Core.formatMoney(vendor, true) or "0c", 0.80, 0.85, 0.90, 1, 1, 1)
	GameTooltip:AddDoubleLine(T(L("Saatlik Hız:", "Gold / Hour:")), (Core.formatMoney(gph, true) or "0c") .. "/h", 0.55, 0.92, 0.62, 1, 1, 1)
	GameTooltip:AddLine(T(includeVendor
		and L("Sağ tık: satıcı değerini kapat", "Right-click to disable vendor value")
		or L("Sağ tık: satıcı değerini aç", "Right-click to enable vendor value")),
		0.10, 1.00, 0.10, true)
	GameTooltip:Show()
end

local function buildRunHud()
	if W.runHud then return W.runHud end
	local h = H()
	local f = h.makeScreenWindow("DungeonBookForeverRunFrame", HUD.w, 132, "runHudPoint", true)

	local close = h.makeRedButton(f, h.RED_BUTTON.close, function() f:Hide() end)
	close:SetSize(18, 18)
	close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -5, -4)
	f._close = close

	local mini = h.makeRedButton(f, h.RED_BUTTON.expand, function()
		if not ns.db or not RT.getActiveRun() then return end -- (no run: there is nothing to open)
		ns.db.runHudExpanded = not (ns.db.runHudExpanded == true)
		RunUI.updateRunHud()
	end)
	mini:SetSize(18, 18)
	mini:SetPoint("RIGHT", close, "LEFT", -2, 0)
	mini:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		local exp = ns.db and ns.db.runHudExpanded == true
		GameTooltip:SetOwner(self, hudTipAnchor())
		GameTooltip:ClearLines()
		GameTooltip:AddLine(T(exp and L("Minimal Görünüm", "Minimal View") or L("Detayları Aç", "Expand Details")), h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
		GameTooltip:AddLine(T(exp
			and L("Zarları, grup kurallarını ve alt menüyü gizle.", "Hide rolls, group rules and tools.")
			or L("Zar geçmişini, ninja uyarılarını ve grup kurallarını göster.", "Show rolls, ninja alerts and group rules.")),
			0.9, 0.88, 0.84, true)
		GameTooltip:Show()
	end)
	mini:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	f._mini = mini

	local title = h.makeText(f, 11.5, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	title:SetPoint("LEFT", f._icon, "RIGHT", 6, 0)
	title:SetWidth(148)
	title:SetJustifyH("LEFT")
	if title.SetWordWrap then title:SetWordWrap(false) end
	f._title = title

	-- Compact Reset icon button right beside dungeon name (matches minimal widget style)
	local resetBtn = CreateFrame("Button", nil, f, h.BD)
	resetBtn:SetSize(18, 18)
	resetBtn:SetPoint("LEFT", title, "RIGHT", 5, 0)
	resetBtn:RegisterForClicks("LeftButtonUp")
	if resetBtn.SetBackdrop then
		resetBtn:SetBackdrop({
			bgFile = h.DARK_BG, edgeFile = h.TIP_BDR,
			tile = true, tileSize = 12, edgeSize = 8,
			insets = { left = 2, right = 2, top = 2, bottom = 2 },
		})
		resetBtn:SetBackdropColor(0.08, 0.07, 0.06, 0.92)
		h.themed(resetBtn, f, 0.62, 0.50, 0.24, 0.95)
	end
	local rIco = resetBtn:CreateTexture(nil, "ARTWORK")
	rIco:SetSize(11, 11)
	rIco:SetPoint("CENTER", 0, 0)
	h.setTextureOrAtlas(rIco, "UI-RefreshButton", "Interface\\Buttons\\UI-RefreshButton")
	rIco:SetVertexColor(1.0, 0.86, 0.34, 1.0)
	resetBtn._ico = rIco
	resetBtn:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight")
	resetBtn:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		GameTooltip:SetOwner(self, hudTipAnchor())
		GameTooltip:ClearLines()
		GameTooltip:AddLine(T(L("Turu Sıfırla", "Reset Run")), h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
		GameTooltip:AddLine(T(L("Mevcut turu geçmişe kaydeder ve sayacı sıfırlar.", "Archives the current run and starts fresh.")), 0.9, 0.88, 0.84, true)
		GameTooltip:Show()
	end)
	resetBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	resetBtn:SetScript("OnClick", function() RT.resetActiveRun() end)
	f._resetBtn = resetBtn

	h.makeQuestLogDivider(f, -HUD.head)

	-- Minimal 3-Column KPI Stats Row: Time | XP (or Bosses at 60) | Loot value
	local stats = CreateFrame("Frame", nil, f)
	stats:SetPoint("TOPLEFT", f, "TOPLEFT", HUD.pad, -(HUD.head + 2))
	stats:SetPoint("TOPRIGHT", f, "TOPRIGHT", -HUD.pad, -(HUD.head + 2))
	stats:SetHeight(HUD.stats)
	f._statsBar = stats

	-- Col 1: Time
	local timeBtn = CreateFrame("Button", nil, stats)
	timeBtn:SetSize(66, 34)
	timeBtn:SetPoint("TOPLEFT", stats, "TOPLEFT", 0, -1)
	local timeK = h.makeText(timeBtn, 9, h.FONT, 0.62, 0.60, 0.56)
	timeK:SetPoint("TOPLEFT", timeBtn, "TOPLEFT", 2, -1)
	timeK:SetText(T(L("Süre", "Time")))
	local timerLbl = h.makeText(timeBtn, 13, h.NUM_FONT, 0.96, 0.96, 0.96)
	timerLbl:SetPoint("TOPLEFT", timeBtn, "TOPLEFT", 2, -14)
	timerLbl:SetJustifyH("LEFT")
	timeBtn._kLbl = timeK
	timeBtn:SetScript("OnEnter", function(self)
		local run = RT.getActiveRun()
		if not run or not GameTooltip then return end
		GameTooltip:SetOwner(self, hudTipAnchor())
		GameTooltip:ClearLines()
		GameTooltip:AddLine(T(run.dungeonName or L("Zindan Turu", "Dungeon Run")), h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
		GameTooltip:AddDoubleLine(T(L("Süre:", "Elapsed:")), Util.formatDuration(RT.getElapsedSeconds(run)), 0.85, 0.85, 0.85, 1, 1, 1)
		GameTooltip:AddDoubleLine(T(L("Bosslar:", "Bosses:")), tostring(run.killedCount or 0) .. "/" .. tostring(run.totalBosses or 0), 0.85, 0.85, 0.85, 0.45, 0.95, 0.55)
		if run.paused then
			GameTooltip:AddLine(T(L("Duraklatıldı", "Paused")), 1.0, 0.72, 0.30)
		end
		GameTooltip:Show()
	end)
	timeBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	f._timeBtn = timeBtn
	f._timer = timerLbl

	-- Col 2: XP (switches cleanly to Bosses at Lv 60 with 0 XP)
	local xpBtn = CreateFrame("Button", nil, stats)
	xpBtn:SetSize(78, 34)
	xpBtn:SetPoint("TOPLEFT", stats, "TOPLEFT", 68, -1)
	local xpK = h.makeText(xpBtn, 9, h.FONT, 0.62, 0.60, 0.56)
	xpK:SetPoint("TOPLEFT", xpBtn, "TOPLEFT", 2, -1)
	xpK:SetText("XP")
	local xpLbl = h.makeText(xpBtn, 13, h.NUM_FONT, 0.96, 0.96, 0.96)
	xpLbl:SetPoint("TOPLEFT", xpBtn, "TOPLEFT", 2, -14)
	xpLbl:SetJustifyH("LEFT")
	xpBtn._kLbl, xpBtn._lbl = xpK, xpLbl
	xpBtn:SetScript("OnEnter", function(self)
		local run = RT.getActiveRun()
		if not run or not GameTooltip then return end
		local el = math.max(1, RT.getElapsedSeconds(run))
		local xp = run.xpGained or 0
		local xph = math.floor(xp * 3600 / el)
		GameTooltip:SetOwner(self, hudTipAnchor())
		GameTooltip:ClearLines()
		GameTooltip:AddLine(T(L("Zindan XP & Boss Detayı", "Dungeon XP & Bosses")), h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
		GameTooltip:AddDoubleLine(T(L("Kazanılan XP:", "XP Gained:")), Util.formatNumberWithCommas(xp) .. " XP", 0.85, 0.85, 0.85, 0.82, 0.74, 1.0)
		GameTooltip:AddDoubleLine(T(L("Saatlik XP:", "XP / Hour:")), Util.formatCompactNumber(xph) .. " XP/h", 0.85, 0.85, 0.85, 0.82, 0.74, 1.0)
		if (run.levelsGained or 0) > 0 then
			GameTooltip:AddDoubleLine(T(L("Seviye Artışı:", "Levels Gained:")), "+" .. tostring(run.levelsGained), 0.4, 0.95, 0.45, 0.4, 0.95, 0.45)
		end
		GameTooltip:AddDoubleLine(T(L("Kesilen Bosslar:", "Bosses Defeated:")), tostring(run.killedCount or 0) .. "/" .. tostring(run.totalBosses or 0), 0.85, 0.85, 0.85, 1.0, 0.88, 0.42)
		GameTooltip:Show()
	end)
	xpBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	f._xpBtn = xpBtn

	-- Col 3: Loot value (with real Blizzard coin icons & right-click vendor value toggle)
	local goldBtn = CreateFrame("Button", nil, stats)
	goldBtn:SetSize(104, 34)
	goldBtn:SetPoint("TOPLEFT", stats, "TOPLEFT", 148, -1)
	goldBtn:RegisterForClicks("RightButtonUp")
	local goldK = h.makeText(goldBtn, 9, h.FONT, 0.62, 0.60, 0.56)
	goldK:SetPoint("TOPLEFT", goldBtn, "TOPLEFT", 2, -1)
	goldK:SetText(T(L("Ganimet", "Loot value")))
	local goldLbl = h.makeText(goldBtn, 12.5, h.NUM_FONT, 0.96, 0.96, 0.96)
	goldLbl:SetPoint("TOPLEFT", goldBtn, "TOPLEFT", 2, -14)
	goldLbl:SetPoint("RIGHT", goldBtn, "RIGHT", -1, 0)
	goldLbl:SetJustifyH("LEFT")
	if goldLbl.SetWordWrap then goldLbl:SetWordWrap(false) end
	goldBtn._kLbl, goldBtn._lbl = goldK, goldLbl
	goldBtn:SetScript("OnEnter", showGoldTooltip)
	goldBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	goldBtn:SetScript("OnClick", function(self, btn)
		if btn ~= "RightButton" or not ns.db then return end
		ns.db.runHudIncludeVendor = not (ns.db.runHudIncludeVendor ~= false)
		RunUI.updateRunHud()
		showGoldTooltip(self)
	end)
	f._goldBtn = goldBtn

	-- Blacklist in Group Warning Banner (hidden when 0)
	local blWarn = CreateFrame("Button", nil, f)
	blWarn:SetHeight(19)
	local blBg = blWarn:CreateTexture(nil, "BACKGROUND")
	blBg:SetAllPoints(blWarn)
	blBg:SetTexture(h.QL_HL)
	blBg:SetVertexColor(0.95, 0.14, 0.14, 0.42)
	local blTxt = h.makeText(blWarn, 9.5, h.FONT, 1.0, 0.38, 0.34)
	blTxt:SetPoint("LEFT", 4, 0)
	blTxt:SetPoint("RIGHT", -4, 0)
	blTxt:SetJustifyH("CENTER")
	blWarn._txt = blTxt
	blWarn:SetScript("OnClick", function()
		if ns.UI and ns.UI.openDungeonGuideView then ns.UI.openDungeonGuideView("ninja") end
	end)
	blWarn:Hide()
	f._blWarn = blWarn

	-- Multi-Wing Selector Bar (hidden for single-wing dungeons)
	local wingBar = CreateFrame("Frame", nil, f)
	wingBar:SetHeight(19)
	wingBar._btns = {}
	wingBar:Hide()
	f._wingBar = wingBar

	-- 2D Boss Avatar Grid Box
	local bossBox = CreateFrame("Frame", nil, f)
	bossBox:SetHeight(HUD.avatarSize + 6)
	f._bossBox = bossBox
	f._avatars = {}

	-- Idle prompt text shown directly on the minimal card when outside a dungeon
	local idleTxt = h.makeText(f, 9.5, h.FONT, 0.66, 0.62, 0.56)
	idleTxt:SetPoint("TOPLEFT", f, "TOPLEFT", HUD.pad + 2, -(HUD.head + HUD.stats + 4))
	idleTxt:SetWidth(HUD.w - HUD.pad * 2 - 4)
	idleTxt:SetJustifyH("LEFT")
	if idleTxt.SetWordWrap then idleTxt:SetWordWrap(true) end
	idleTxt:Hide()
	f._idleTxt = idleTxt

	-- Ultra-Slim Micro Footer Strip (always on minimal card: 1-click popup toggle for Rolls, Ninja, Rules & Book)
	local micro = CreateFrame("Frame", nil, f)
	micro:SetHeight(HUD.microH)
	h.makeQuestLogDivider(micro, 0)
	local mRolls = makeMicroLink(micro, L("Zarlar (0)", "Rolls (0)"), function()
		if not ns.db or not RT.getActiveRun() then return end
		if ns.db.runHudExpanded == true and S.rollsFilter ~= "ninja" then
			ns.db.runHudExpanded = false
		else
			S.rollsFilter = "all"
			ns.db.runHudExpanded = true
		end
		RunUI.updateRunHud()
	end)
	mRolls:SetPoint("LEFT", micro, "LEFT", 0, -1)
	local mNinja = makeMicroLink(micro, L("Ninja (0)", "Ninja (0)"), function()
		if not ns.db or not RT.getActiveRun() then return end
		if ns.db.runHudExpanded == true and S.rollsFilter == "ninja" then
			ns.db.runHudExpanded = false
		else
			S.rollsFilter = "ninja"
			ns.db.runHudExpanded = true
		end
		RunUI.updateRunHud()
	end)
	mNinja:SetPoint("LEFT", mRolls, "RIGHT", 4, 0)
	local mBook = makeMicroLink(micro, L("Kitap", "Book"), function()
		local run = RT.getActiveRun()
		if ns.UI and ns.UI.openDungeonGuide then ns.UI.openDungeonGuide(run and run.dungeonKey or nil) end
	end)
	mBook:SetPoint("RIGHT", micro, "RIGHT", 0, -1)
	local mRules = makeMicroLink(micro, L("Kurallar", "Rules"), function()
		if not ns.db then return end
		ns.db.runHudExpanded = not (ns.db.runHudExpanded == true)
		RunUI.updateRunHud()
	end)
	mRules:SetPoint("RIGHT", mBook, "LEFT", -4, 0)
	f._microBar = micro
	f._microRolls, f._microNinja, f._microRules, f._microBook = mRolls, mNinja, mRules, mBook

	-- Smart-Positioned Docked Popup Drawer (opens UPWARD in lower half of screen, DOWNWARD in upper half)
	local drawer = CreateFrame("Frame", "DungeonBookForeverRunDrawer", f, h.BD)
	drawer:SetSize(HUD.w, 120)
	drawer:SetFrameStrata("MEDIUM")
	if drawer.SetFrameLevel then drawer:SetFrameLevel(30) end
	drawer:SetClampedToScreen(true)
	drawer:EnableMouse(true)
	if drawer.SetBackdrop then
		drawer:SetBackdrop({
			bgFile = h.TIP_BG, edgeFile = h.TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 10,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		drawer:SetBackdropColor(0.05, 0.05, 0.06, 0.94)
		h.themed(drawer, drawer, 0.46, 0.40, 0.30, 0.92)
	end
	if UISpecialFrames then tinsert(UISpecialFrames, "DungeonBookForeverRunDrawer") end
	drawer:SetScript("OnHide", function(self)
		-- Still "shown" here: only something around it was hidden (Alt+Z, the window, "when to show"). It comes back as it was.
		if self._syncing or self:IsShown() then return end
		S.selectedBoss = nil
		if ns.db then ns.db.runHudExpanded = false end
		h.hideLootTooltip()
		if f._mini and f._mini._minimized ~= true then h.paintMiniButton(f._mini, true) end
	end)
	drawer:Hide()
	f._drawer = drawer

	-- Selected Boss Loot Box (inside smart-positioned popup drawer)
	local blBox = CreateFrame("Frame", nil, drawer, h.BD)
	if blBox.SetBackdrop then
		blBox:SetBackdrop({
			bgFile = h.DARK_BG, edgeFile = h.TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 10,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		blBox:SetBackdropColor(0.05, 0.04, 0.04, 0.92)
		h.themed(blBox, blBox, h.C_BRONZE2[1] * 1.4, h.C_BRONZE2[2] * 1.4, h.C_BRONZE2[3] * 1.4, 0.90)
	end
	local blClose = h.makeRedButton(blBox, h.RED_BUTTON.close, function()
		S.selectedBoss = nil
		h.hideLootTooltip()
		RunUI.updateRunHud()
	end)
	blClose:SetSize(16, 16)
	blClose:SetPoint("TOPRIGHT", blBox, "TOPRIGHT", -4, -4)
	blBox._close = blClose

	local blTitle = h.makeText(blBox, 10.5, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	blTitle:SetPoint("TOPLEFT", blBox, "TOPLEFT", 7, -6)
	blTitle:SetPoint("RIGHT", blClose, "LEFT", -4, 0)
	blTitle:SetJustifyH("LEFT")
	if blTitle.SetWordWrap then blTitle:SetWordWrap(false) end
	blBox._title = blTitle

	h.makeQuestLogDivider(blBox, -22)

	local blScroll = CreateFrame("ScrollFrame", nil, blBox)
	blScroll:SetPoint("TOPLEFT", blBox, "TOPLEFT", 4, -25)
	local blChild = CreateFrame("Frame", nil, blScroll)
	blScroll:SetScrollChild(blChild)
	blBox._bar, blBox._syncBar = h.attachNativeScrollBar(blScroll, blBox)
	if blBox._bar then
		blBox._bar:ClearAllPoints()
		blBox._bar:SetPoint("TOPLEFT", blScroll, "TOPRIGHT", -1, -1)
		blBox._bar:SetPoint("BOTTOMLEFT", blScroll, "BOTTOMRIGHT", -1, 1)
	end
	blBox:Hide()
	f._bossLootBox = blBox
	f._bossLootScroll = blScroll
	f._bossLootChild = blChild
	f._bossLootRows = {}

	-- Adaptive Group Reserve / Loot Rules Quick-Action Bar (inside smart-positioned popup drawer)
	local hrBar = CreateFrame("Frame", nil, drawer)
	hrBar:SetHeight(20)
	local halfW = math.floor((HUD.w - HUD.pad * 2 - 4) / 2)
	local hrBtnL = h.makeCamelotButton(hrBar, halfW, 19, L("Kural Duyur", "Announce Rules"), function()
		local st = RT.getGroupReserveStatus()
		if st.isLeader then
			RT.announceLootRules(true)
		elseif RT.getActiveReserveCount() > 0 then
			RT.askLeaderForReserve()
		elseif ns.UI and ns.UI.openDungeonGuideView then
			ns.UI.openDungeonGuideView("reserve")
		end
	end)
	hrBtnL:SetPoint("LEFT", hrBar, "LEFT", 0, 0)
	local hrBtnR = h.makeCamelotButton(hrBar, halfW, 19, L("Kural Sor", "Ask Rules"), function()
		local st = RT.getGroupReserveStatus()
		if st.isLeader then
			if RT.getActiveReserveCount() > 0 then
				RT.announceReserveToParty()
			elseif ns.UI and ns.UI.openDungeonGuideView then
				ns.UI.openDungeonGuideView("reserve")
			end
		else
			RT.askLootRulesInGroup(RT.getActiveReserveCount() > 0)
		end
	end)
	hrBtnR:SetPoint("RIGHT", hrBar, "RIGHT", 0, 0)
	hrBar._btnL, hrBar._btnR = hrBtnL, hrBtnR
	hrBar:Hide()
	f._hrBar = hrBar

	local bossDiv = h.makeQuestLogDivider(drawer, 0)
	f._bossDiv = bossDiv

	-- Rolls Filter Header: All Rolls | Ninja Only + Close popup button
	local rollHead = CreateFrame("Frame", nil, drawer)
	rollHead:SetHeight(20)
	local tAll = h.makeNativeTextTab(rollHead, L("Zarlar (0)", "Rolls (0)"), 10, function()
		S.rollsFilter = "all"; RunUI.updateRunHud()
	end)
	tAll:SetPoint("LEFT", rollHead, "LEFT", 0, 0)
	tAll:SetWidth(86)
	local tNinja = h.makeNativeTextTab(rollHead, L("Ninja (0)", "Ninja (0)"), 10, function()
		S.rollsFilter = "ninja"; RunUI.updateRunHud()
	end)
	tNinja:SetPoint("LEFT", tAll, "RIGHT", 4, 0)
	tNinja:SetWidth(112)
	local rClose = h.makeRedButton(rollHead, h.RED_BUTTON.close, function()
		if ns.db then ns.db.runHudExpanded = false end
		RunUI.updateRunHud()
	end)
	rClose:SetSize(16, 16)
	rClose:SetPoint("RIGHT", rollHead, "RIGHT", 0, 0)
	rollHead._all = tAll
	rollHead._ninja = tNinja
	rollHead._close = rClose
	f._rollHead = rollHead

	-- Scrollable Loot Roll Feed (inside smart-positioned popup drawer)
	local rScroll = CreateFrame("ScrollFrame", nil, drawer)
	local rChild = CreateFrame("Frame", nil, rScroll)
	rScroll:SetScrollChild(rChild)
	f._scroll, f._child = rScroll, rChild
	f._bar, f._syncBar = h.attachNativeScrollBar(rScroll, drawer)
	if f._bar then
		f._bar:ClearAllPoints()
		f._bar:SetPoint("TOPLEFT", rScroll, "TOPRIGHT", -1, -2)
		f._bar:SetPoint("BOTTOMLEFT", rScroll, "BOTTOMRIGHT", -1, 2)
	end
	local empty = h.makeText(rChild, 9.5, h.FONT, 0.66, 0.62, 0.56)
	empty:SetPoint("TOPLEFT", rChild, "TOPLEFT", 4, -4)
	empty:SetWidth(HUD.w - 28)
	empty:SetJustifyH("LEFT")
	f._empty = empty
	f._rollRows = {}

	-- Footer (inside smart-positioned popup drawer): Book | History | Blacklist
	local foot = CreateFrame("Frame", nil, drawer)
	foot:SetPoint("BOTTOMLEFT", drawer, "BOTTOMLEFT", HUD.pad - 2, 5)
	foot:SetPoint("BOTTOMRIGHT", drawer, "BOTTOMRIGHT", -(HUD.pad - 2), 5)
	foot:SetHeight(HUD.foot)
	h.makeQuestLogDivider(foot, 0)
	local fw = math.floor((HUD.w - 16) / 3)
	local bBook = h.makeNativeTextTab(foot, L("Kitap", "Book"), 9.5, function()
		local run = RT.getActiveRun()
		if ns.UI and ns.UI.openDungeonGuide then ns.UI.openDungeonGuide(run and run.dungeonKey or nil) end
	end)
	bBook:SetPoint("LEFT", foot, "LEFT", 0, -2); bBook:SetWidth(fw)
	local bHist = h.makeNativeTextTab(foot, L("Geçmiş", "History"), 9.5, function()
		if ns.UI and ns.UI.openDungeonGuideView then ns.UI.openDungeonGuideView("runs") end
	end)
	bHist:SetPoint("LEFT", bBook, "RIGHT", 0, 0); bHist:SetWidth(fw)
	local bNinja = h.makeNativeTextTab(foot, L("Kara Liste", "Blacklist"), 9.5, function()
		if ns.UI and ns.UI.openDungeonGuideView then ns.UI.openDungeonGuideView("ninja") end
	end)
	bNinja:SetPoint("LEFT", bHist, "RIGHT", 0, 0); bNinja:SetWidth(fw)
	foot._book, foot._hist, foot._ninja = bBook, bHist, bNinja
	f._footer = foot

	f._onReposition = function(self)
		if self._drawer and self._drawer:IsShown() then RunUI.positionRunDrawer() end
	end
	f:HookScript("OnDragStop", f._onReposition)

	f:Hide()
	W.runHud = f
	RunUI.resetRunHudPosition(true)
	return f
end

function RunUI.positionRunDrawer(drawerH)
	local f = W.runHud
	local drawer = f and f._drawer
	if not drawer then return end
	local dh = drawerH or (drawer.GetHeight and tonumber(drawer:GetHeight())) or 120
	local scale = (f.GetScale and tonumber(f:GetScale())) or 1
	if scale <= 0 then scale = 1 end
	local uiH = ((UIParent and UIParent.GetHeight and tonumber(UIParent:GetHeight())) or 768) / scale
	local bot = f.GetBottom and tonumber(f:GetBottom())
	local top = f.GetTop and tonumber(f:GetTop())
	local dir = "DOWN"
	if bot and top then
		local spaceBelow = bot
		local spaceAbove = uiH - top
		local midY = (bot + top) * 0.5
		if midY < (uiH * 0.5) or (spaceBelow < (dh + 12) and spaceAbove > spaceBelow) then
			dir = "UP"
		end
	else
		local pt = f.GetPoint and select(1, f:GetPoint())
		if type(pt) == "string" and pt:find("BOTTOM", 1, true) then
			dir = "UP"
		end
	end
	drawer._dir = dir
	drawer:ClearAllPoints()
	if dir == "UP" then
		drawer:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 3)
	else
		drawer:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -3)
	end
end

function RunUI.resetRunHudPosition(useSaved)
	local f = W.runHud
	if not f then return end
	ns.UI.placeScreenWindow(f, useSaved, "TOPRIGHT", -220, -140)
	if f._drawer and f._drawer:IsShown() then RunUI.positionRunDrawer() end
end

function RunUI.updateTimerText()
	local f = W.runHud
	if not f or not f:IsShown() then return end
	local run = RT.getActiveRun()
	if not run then
		f._timer:SetText("00:00")
		return
	end
	local tStr = Util.formatDuration(RT.getElapsedSeconds(run))
	if run.paused then
		f._timer:SetText("|cffffb84d" .. tStr .. "|r")
	else
		f._timer:SetText("|cfff6f6f6" .. tStr .. "|r")
	end
end

local function layoutTitleAndReset(f, titleText, showReset)
	local h = H()
	f._title:SetText(T(titleText))
	local maxW = showReset and 154 or 178
	local tw = math.max(36, math.min(maxW, math.ceil(h.textWidth(f._title)) + 2))
	f._title:SetWidth(tw)
	if f._resetBtn then
		f._resetBtn:SetShown(showReset == true)
	end
end

function RunUI.updateRunHud()
	local f = W.runHud
	if not f then return end
	local h = H()
	local run = RT.getActiveRun()
	local zeroCopperTex = "0|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:1:-1|t"

	f._timeBtn._kLbl:SetText(T(L("Süre", "Time")))
	f._goldBtn._kLbl:SetText(T(L("Ganimet", "Loot value")))

	if not run then
		S.selectedBoss = nil
		h.setTextureOrAtlas(f._icon, "Dungeon", "Interface\\Minimap\\Dungeon_Icon")
		layoutTitleAndReset(f, L("Zindan Turu", "Dungeon Run"), false)
		f._statsBar:Show()
		f._timer:SetText("00:00")
		f._xpBtn._kLbl:SetText("XP")
		f._xpBtn._lbl:SetText("0")
		f._xpBtn._lbl:SetTextColor(0.96, 0.96, 0.96)
		f._goldBtn._lbl:SetText(zeroCopperTex)
		f._blWarn:Hide()
		if f._hrBar then f._hrBar:Hide() end
		f._wingBar:Hide()
		f._bossBox:Hide()
		if f._bossLootBox then f._bossLootBox:Hide() end
		f._bossDiv:Hide()
		f._rollHead:Hide()
		f._scroll:Hide()
		f._footer:Hide()
		if f._bar then f._bar:Hide() end
		if f._drawer then f._drawer._syncing = true; f._drawer:Hide(); f._drawer._syncing = false end
		for i = 1, #f._avatars do f._avatars[i]:Hide() end
		for i = 1, #f._rollRows do f._rollRows[i]:Hide() end

		local y = HUD.head + HUD.stats + 4
		f._idleTxt:SetText(T(L("Zindana girdiğinde süre, bosslar, XP ve ganimet otomatik başlar.",
			"Enter a dungeon to track time, bosses, XP and loot value.")))
		f._idleTxt:Show()
		y = y + 28

		setMicroLink(f._microRolls, L("Zarlar (0)", "Rolls (0)"), 0.56, 0.54, 0.50)
		setMicroLink(f._microNinja, L("Ninja (0)", "Ninja (0)"), 0.50, 0.48, 0.44)
		setMicroLink(f._microBook, L("Kitap", "Book"), 0.84, 0.76, 0.52)
		f._microRules:Hide()
		f._microBar:ClearAllPoints()
		f._microBar:SetPoint("TOPLEFT", f, "TOPLEFT", HUD.pad, -y)
		f._microBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -HUD.pad, -y)
		f._microBar:Show()

		if f._mini._minimized ~= true then h.paintMiniButton(f._mini, true) end
		f:SetSize(HUD.w, y + HUD.microH + 6)
		return
	end

	f._idleTxt:Hide()

	h.setTextureOrAtlas(f._icon, run.isRaid and "Raid" or "Dungeon",
		run.isRaid and "Interface\\Minimap\\Raid_Icon" or "Interface\\Minimap\\Dungeon_Icon")
	layoutTitleAndReset(f, run.dungeonName or L("Zindan", "Dungeon"), true)
	RunUI.updateTimerText()

	local expanded = ns.db and ns.db.runHudExpanded == true
	if f._mini._minimized ~= (not expanded) then h.paintMiniButton(f._mini, not expanded) end
	f._statsBar:Show()

	-- 3-Column KPI Stats: Time | XP (or Bosses at Lv 60 with 0 XP) | Loot value (with coin icons)
	local kN, tN = run.killedCount or 0, run.totalBosses or 0
	local pLvl = Core.getPlayerLevel()
	if (run.xpGained or 0) > 0 then
		f._xpBtn._kLbl:SetText("XP")
		f._xpBtn._lbl:SetText(Util.formatNumberWithCommas(run.xpGained))
		f._xpBtn._lbl:SetTextColor(0.96, 0.96, 0.96)
	elseif pLvl >= 60 and tN > 0 then
		f._xpBtn._kLbl:SetText(T(L("Bosslar", "Bosses")))
		local bColor = (kN >= tN) and "|cff47e66b" or "|cfff6f6f6"
		f._xpBtn._lbl:SetText(bColor .. tostring(kN) .. "/" .. tostring(tN) .. "|r")
	else
		f._xpBtn._kLbl:SetText("XP")
		f._xpBtn._lbl:SetText("0")
		f._xpBtn._lbl:SetTextColor(0.82, 0.80, 0.78)
	end

	local includeVendor = not ns.db or ns.db.runHudIncludeVendor ~= false
	local totalVal = (run.lootedCopper or 0) + (run.questCopper or 0) + (includeVendor and (run.vendorCopper or 0) or 0)
	f._goldBtn._lbl:SetText(Core.formatMoney(totalVal, true, true) or zeroCopperTex)

	local y = HUD.head + HUD.stats + 4

	-- Blacklist warning banner if any blacklisted player is in group (always shown as safety alert)
	local blNames = {}
	for _, bl in pairs(run.blacklistedInGroup or {}) do
		blNames[#blNames + 1] = bl.name
	end
	if #blNames > 0 then
		table.sort(blNames)
		f._blWarn:ClearAllPoints()
		f._blWarn:SetPoint("TOPLEFT", f, "TOPLEFT", HUD.pad, -y)
		f._blWarn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -HUD.pad, -y)
		f._blWarn._txt:SetText(T(L("KARA LİSTE: ", "BLACKLIST: ") .. table.concat(blNames, ", ")))
		f._blWarn:Show()
		y = y + 21
	else
		f._blWarn:Hide()
	end

	-- Multi-wing selector bar (only for multi-wing dungeons)
	local wings = run.wings
	if wings and #wings > 1 then
		f._wingBar:ClearAllPoints()
		f._wingBar:SetPoint("TOPLEFT", f, "TOPLEFT", HUD.pad, -y)
		f._wingBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -HUD.pad, -y)
		local labels = { L("Tümü", "All") }
		for _, wn in ipairs(wings) do labels[#labels + 1] = wn end
		local wx = 0
		for i, lbl in ipairs(labels) do
			local wb = f._wingBar._btns[i]
			if not wb then
				local idx = i - 1
				wb = h.makeNativeTextTab(f._wingBar, lbl, 9, function() RT.setSelectedWing(idx) end)
				wb:SetHeight(17)
				f._wingBar._btns[i] = wb
			end
			h.setButtonText(wb, lbl)
			local bw = math.max(28, math.min(64, math.ceil(h.textWidth(wb._label)) + 8))
			wb:ClearAllPoints()
			wb:SetPoint("LEFT", f._wingBar, "LEFT", wx, 0)
			wb:SetWidth(bw)
			h.styleNativeTextTab(wb, (run.selectedWing or 0) == (i - 1), h.C_TITLE)
			wb:Show()
			wx = wx + bw + 2
		end
		for i = #labels + 1, #f._wingBar._btns do f._wingBar._btns[i]:Hide() end
		f._wingBar:Show()
		y = y + 21
	else
		f._wingBar:Hide()
	end

	-- 2D Boss Avatar Portraits Grid (pure images only — zero text clutter!)
	local visBosses = RT.getVisibleBosses(run)
	if S.selectedBoss and S.selectedBoss.runId ~= run.id then
		S.selectedBoss = nil
	end
	local selectedBossObj = nil
	if #visBosses > 0 then
		local innerW = HUD.w - HUD.pad * 2
		local pitch = HUD.avatarSize + HUD.avatarGap
		local cols = math.max(1, math.min(HUD.cols, math.floor((innerW + HUD.avatarGap) / pitch)))
		local rowsN = math.ceil(#visBosses / cols)
		local boxH = rowsN * HUD.avatarSize + math.max(0, rowsN - 1) * HUD.avatarGap + 4
		f._bossBox:ClearAllPoints()
		f._bossBox:SetPoint("TOPLEFT", f, "TOPLEFT", HUD.pad, -y)
		f._bossBox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -HUD.pad, -y)
		f._bossBox:SetHeight(boxH)
		f._bossBox:Show()

		for i, boss in ipairs(visBosses) do
			local btn = getBossAvatarBtn(f, i)
			btn._boss = boss
			local isSel = sameBossRef(S.selectedBoss, boss)
			if isSel then selectedBossObj = boss end
			local col = (i - 1) % cols
			local row = math.floor((i - 1) / cols)
			local rowCount = math.min(cols, #visBosses - row * cols)
			local rowTotalW = rowCount * HUD.avatarSize + math.max(0, rowCount - 1) * HUD.avatarGap
			local startX = math.floor((innerW - rowTotalW) * 0.5)
			btn:ClearAllPoints()
			btn:SetPoint("TOPLEFT", f._bossBox, "TOPLEFT", startX + col * pitch, -(2 + row * pitch))

			local usedPortrait = h.setBossAvatarTexture(btn._ico, boss.displayId, boss.kind, btn._mask)
			btn._ico:SetSize(usedPortrait and 26 or 20, usedPortrait and 26 or 20)
			if btn._selGlow then btn._selGlow:SetShown(isSel) end
			if boss.killed then
				if btn._ico.SetDesaturated then btn._ico:SetDesaturated(true) end
				btn._ico:SetAlpha(isSel and 0.85 or 0.55)
				btn._ring:SetVertexColor(isSel and 1.0 or 0.38, isSel and 0.90 or 0.92, isSel and 0.34 or 0.44, 1.0)
				btn._chk:Show()
			else
				if btn._ico.SetDesaturated then btn._ico:SetDesaturated(false) end
				btn._ico:SetAlpha(1.0)
				if isSel then btn._ring:SetVertexColor(1.0, 0.90, 0.36, 1.0)
				elseif boss.kind == "rare" then btn._ring:SetVertexColor(0.55, 0.86, 1.0, 0.95)
				else btn._ring:SetVertexColor(0.92, 0.78, 0.42, 0.95) end
				btn._chk:Hide()
			end
			btn:Show()
		end
		for i = #visBosses + 1, #f._avatars do f._avatars[i]:Hide() end
		y = y + boxH + 4
	else
		f._bossBox:Hide()
		for i = 1, #f._avatars do f._avatars[i]:Hide() end
	end

	local allRolls = run.rolls or {}
	local ninjaCnt, suspectCnt = run.ninjaCount or 0, run.suspectCount or 0
	local grpSt = RT.getGroupReserveStatus()

	-- Always keep the minimal card fixed-height with the slim micro strip (opens/closes smart popup drawer!)
	local rollsActive = expanded and S.rollsFilter ~= "ninja"
	local ninjaActive = expanded and S.rollsFilter == "ninja"
	if rollsActive then
		setMicroLink(f._microRolls, string.format(L("Zarlar (%d)", "Rolls (%d)"), #allRolls), 1.0, 0.86, 0.34)
	else
		setMicroLink(f._microRolls, string.format(L("Zarlar (%d)", "Rolls (%d)"), #allRolls),
			#allRolls > 0 and 0.84 or 0.58, #allRolls > 0 and 0.80 or 0.56, #allRolls > 0 and 0.72 or 0.52)
	end
	if ninjaCnt > 0 then
		setMicroLink(f._microNinja, string.format("Ninja (%d)!", ninjaCnt), 1.0, 0.28, 0.26)
	elseif suspectCnt > 0 then
		setMicroLink(f._microNinja, flagLabel(0, suspectCnt), 1.0, 0.77, 0.21)
	elseif ninjaActive then
		setMicroLink(f._microNinja, L("Ninja (0)", "Ninja (0)"), 1.0, 0.86, 0.34)
	else
		setMicroLink(f._microNinja, L("Ninja (0)", "Ninja (0)"), 0.52, 0.50, 0.46)
	end
	setMicroLink(f._microBook, L("Kitap", "Book"), 0.84, 0.76, 0.52)
	if grpSt.inGroup then
		local resCnt = RT.getActiveReserveCount()
		setMicroLink(f._microRules, resCnt > 0 and L("HR/Kural", "HR/Rules") or L("Kurallar", "Rules"),
			expanded and 1.0 or 0.74, expanded and 0.86 or 0.84, expanded and 0.34 or 0.94)
		f._microRules:Show()
	else
		f._microRules:Hide()
	end
	f._microBar:ClearAllPoints()
	f._microBar:SetPoint("TOPLEFT", f, "TOPLEFT", HUD.pad, -y)
	f._microBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -HUD.pad, -y)
	f._microBar:Show()
	f:SetSize(HUD.w, y + HUD.microH + 6)

	-- Smart-Positioned Docked Popup Drawer (Boss Loot and/or Rolls + Ninja + HR/Rules; flips UP when near bottom!)
	local drawer = f._drawer
	local dy = 7
	local hasBossLoot = false
	local lbEntry = selectedBossObj and findBossLootEntry(run, selectedBossObj) or nil
	if selectedBossObj and lbEntry and lbEntry.items and #lbEntry.items > 0 then
		hasBossLoot = true
		local blBox = f._bossLootBox
		local lvStr = (selectedBossObj.level and selectedBossObj.level > 0)
			and (" (" .. T(L("Sv ", "Lv ")) .. tostring(selectedBossObj.level) .. ")") or ""
		blBox._title:SetText(T(selectedBossObj.name) .. lvStr .. "  |cffb8afa0(" .. tostring(#lbEntry.items) .. ")|r")

		local lRowW = HUD.w - HUD.pad * 2 - 18
		local ly = 0
		for i, tup in ipairs(lbEntry.items) do
			local lr = getBossLootRow(f._bossLootChild, f._bossLootRows, i)
			local lh = paintBossLootRow(lr, tup, selectedBossObj.name, run.dungeonKey, run.dungeonName, lRowW)
			lr:ClearAllPoints()
			lr:SetPoint("TOPLEFT", f._bossLootChild, "TOPLEFT", 0, -ly)
			ly = ly + lh
		end
		for i = #lbEntry.items + 1, #f._bossLootRows do
			f._bossLootRows[i]._item = nil
			f._bossLootRows[i]:Hide()
		end

		local lViewH = math.min(ly, HUD.maxBossLootH)
		f._bossLootChild:SetSize(lRowW, ly)
		f._bossLootScroll:SetSize(lRowW, lViewH)
		local boxTotalH = 26 + lViewH + 6
		blBox:ClearAllPoints()
		blBox:SetPoint("TOPLEFT", drawer, "TOPLEFT", HUD.pad - 2, -dy)
		blBox:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", -(HUD.pad - 2), -dy)
		blBox:SetHeight(boxTotalH)
		blBox:Show()
		blBox._syncBar()
		dy = dy + boxTotalH + 4
	else
		if not selectedBossObj then S.selectedBoss = nil end
		if f._bossLootBox then f._bossLootBox:Hide() end
		for i = 1, #f._bossLootRows do
			f._bossLootRows[i]._item = nil
			f._bossLootRows[i]:Hide()
		end
	end

	if expanded then
		if f._hrBar and grpSt.inGroup then
			local resCnt = RT.getActiveReserveCount()
			local chLbl = grpSt.isRaid and "Raid" or L("Parti", "Party")
			if grpSt.isLeader then
				h.setButtonText(f._hrBar._btnL, L("Kural Duyur", "Rules") .. " (" .. chLbl .. ")")
				h.setButtonText(f._hrBar._btnR, resCnt > 0
					and (L("HR Duyur", "HR") .. " (" .. tostring(resCnt) .. ")")
					or L("Rezerve", "Reserves"))
			else
				if resCnt > 0 then
					h.setButtonText(f._hrBar._btnL, grpSt.askedLeader
						and L("Soruldu", "Asked")
						or (L("Lidere Sor", "Ask Leader") .. " (" .. tostring(resCnt) .. ")"))
				else
					h.setButtonText(f._hrBar._btnL, L("Rezerve Ekle", "Add Reserve"))
				end
				h.setButtonText(f._hrBar._btnR, L("Kural Sor", "Ask Rules"))
			end
			f._hrBar:ClearAllPoints()
			f._hrBar:SetPoint("TOPLEFT", drawer, "TOPLEFT", HUD.pad, -dy)
			f._hrBar:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", -HUD.pad, -dy)
			f._hrBar:Show()
			dy = dy + 23
		elseif f._hrBar then
			f._hrBar:Hide()
		end

		if hasBossLoot or (f._hrBar and f._hrBar:IsShown()) then
			f._bossDiv:ClearAllPoints()
			f._bossDiv:SetPoint("TOPLEFT", drawer, "TOPLEFT", 4, -dy)
			f._bossDiv:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", -4, -dy)
			f._bossDiv:Show()
			dy = dy + 3
		else
			f._bossDiv:Hide()
		end

		h.setButtonText(f._rollHead._all, string.format(L("Zarlar (%d)", "Rolls (%d)"), #allRolls))
		h.setButtonText(f._rollHead._ninja, flagLabel(ninjaCnt, suspectCnt))
		h.styleNativeTextTab(f._rollHead._all, S.rollsFilter ~= "ninja", h.C_TITLE)
		h.styleNativeTextTab(f._rollHead._ninja, S.rollsFilter == "ninja", ninjaCnt > 0 and { 1.0, 0.36, 0.32 } or suspectCnt > 0 and { 1.0, 0.77, 0.21 } or h.C_TITLE)
		f._rollHead:ClearAllPoints()
		f._rollHead:SetPoint("TOPLEFT", drawer, "TOPLEFT", HUD.pad, -dy)
		f._rollHead:SetPoint("TOPRIGHT", drawer, "TOPRIGHT", -HUD.pad, -dy)
		f._rollHead:Show()
		dy = dy + 22

		local shownRolls = {}
		for i = #allRolls, 1, -1 do
			local r = allRolls[i]
			if S.rollsFilter ~= "ninja" or (r.ninjaLevel or 0) > 0 then
				shownRolls[#shownRolls + 1] = r
			end
		end

		local rowW = HUD.w - HUD.pad * 2 - 12
		local ry = 0
		for i, entry in ipairs(shownRolls) do
			local row = makeRollRow(f._child, f._rollRows, i, rowW, function()
				local cur = RT.getActiveRun() -- rows are reused from run to run
				return cur and cur.dungeonName
			end)
			paintRollRow(row, entry, true)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", f._child, "TOPLEFT", 0, -ry)
			row:SetSize(rowW, HUD.rollH)
			row:Show()
			ry = ry + HUD.rollH
		end
		for i = #shownRolls + 1, #f._rollRows do f._rollRows[i]:Hide() end

		f._empty:SetShown(#shownRolls == 0)
		if #shownRolls == 0 then
			f._empty:SetText(T(S.rollsFilter == "ninja"
				and L("Şüpheli veya ninja Need tespit edilmedi.", "No suspicious or ninja Need rolls yet.")
				or L("Henüz ganimet zarı atılmadı.", "No loot rolls yet.")))
			ry = 26
		end

		local viewH = math.min(ry, HUD.maxRollsH)
		f._child:SetSize(rowW, ry)
		f._scroll:ClearAllPoints()
		f._scroll:SetPoint("TOPLEFT", drawer, "TOPLEFT", HUD.pad - 2, -dy)
		f._scroll:SetSize(rowW, viewH)
		f._scroll:Show()
		f._syncBar()

		h.setButtonText(f._footer._book, L("Kitap", "Book"))
		h.setButtonText(f._footer._hist, L("Geçmiş", "History"))
		h.setButtonText(f._footer._ninja, L("Kara Liste", "Blacklist"))
		f._footer:Show()
		dy = dy + viewH + HUD.foot + 8
	else
		if f._hrBar then f._hrBar:Hide() end
		f._bossDiv:Hide()
		f._rollHead:Hide()
		f._scroll:Hide()
		if f._bar then f._bar:Hide() end
		f._footer:Hide()
	end

	if hasBossLoot or expanded then
		local drawerH = dy + 3
		drawer:SetSize(HUD.w, drawerH)
		RunUI.positionRunDrawer(drawerH)
		drawer:Show()
	else
		drawer._syncing = true
		drawer:Hide()
		drawer._syncing = false
	end
end

-- Open or closed, as the player or the dungeon wants it. While Edit Mode is open a closed one stays as an example.
local function setHudOpen(f, on)
	f._preview = not on and ns.EditMode ~= nil and ns.EditMode.isEditing() or nil
	f:SetShown(on or f._preview == true)
end

function RunUI.setPreview(on)
	local f = W.runHud
	if not f then return end
	if on and not f:IsShown() then
		RunUI.updateRunHud()
		setHudOpen(f, false)
	elseif not on and f._preview then
		setHudOpen(f, false)
	end
end

function RunUI.onEnterDungeon()
	local f = W.runHud or buildRunHud()
	RunUI.updateRunHud()
	if not ns.db or ns.db.runHudAutoOpen ~= false then
		setHudOpen(f, true)
	end
end

function RunUI.onLeaveDungeon()
	S.selectedBoss = nil
	RunUI.closeRollMenu()
	RunUI.closeLootMenu()
	local h = H()
	if h and h.hideLootTooltip and RunUI.isBossLootVisible() then
		h.hideLootTooltip()
	end
	if RunUI.isRunHudShown() then setHudOpen(W.runHud, false) end
end

function RunUI.toggleRunHud()
	local f = W.runHud or buildRunHud()
	if RunUI.isRunHudShown() then
		setHudOpen(f, false)
	else
		RunUI.updateRunHud()
		setHudOpen(f, true)
	end
end

function RunUI.isRunHudShown()
	return W.runHud ~= nil and W.runHud:IsShown() == true and not W.runHud._preview
end

local function isHudBossLootShown()
	return W.runHud ~= nil and W.runHud:IsShown() == true
		and W.runHud._bossLootBox ~= nil and W.runHud._bossLootBox:IsShown() == true
end

-- ---------------------------------------------------------------------------------------------
-- What a boss drops, beside its mark on Navigator Forever's dungeon map (DungeonBookForeverBossLoot). Opened and closed
-- through DungeonBookForeverAPI.showBossLoot / hideBossLoot. It needs no run, and nothing in it is protected.

local POP = { w = 330, pad = 10, list = 330, bar = 12, gap = 10, margin = 12 }

function RunUI.isBossPopupShown()
	return W.bossPopup ~= nil and W.bossPopup:IsShown() == true
end

function RunUI.hideBossLoot()
	if W.bossPopup then W.bossPopup:Hide() end
end

local function buildBossPopup()
	if W.bossPopup then return W.bossPopup end
	local h = H()
	local f = CreateFrame("Frame", "DungeonBookForeverBossLoot", UIParent, h.BD)
	f:SetSize(POP.w, 160)
	f:SetFrameStrata("DIALOG") -- (the world map is MEDIUM and its border HIGH; the loot menu and the tooltip lie above DIALOG)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	if f.SetDontSavePosition then f:SetDontSavePosition(true) end
	f:EnableMouse(true)
	h.styleCamelotWindow(f)
	if f._borderFrame then f._borderFrame:SetFrameLevel((f:GetFrameLevel() or 1) + 3) end
	if UISpecialFrames and tinsert then tinsert(UISpecialFrames, "DungeonBookForeverBossLoot") end

	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT", f, "TOPLEFT", POP.pad, -6)
	head:SetPoint("TOPRIGHT", f, "TOPRIGHT", -POP.pad, -6)
	f._head = head

	local close = h.makeRedButton(f, h.RED_BUTTON.close, RunUI.hideBossLoot)
	close:SetSize(20, 20)
	close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -7, -7)
	f._close = close

	f._line = h.makeQuestLogDivider(f, -40)

	local scroll = CreateFrame("ScrollFrame", nil, f)
	local child = CreateFrame("Frame", nil, scroll)
	scroll:SetScrollChild(child)
	f._scroll, f._child, f._rows, f._heads = scroll, child, {}, {}
	f._bar, f._syncBar = h.attachNativeScrollBar(scroll, f, true)
	if f._bar then
		f._bar:ClearAllPoints()
		f._bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 1, -1)
		f._bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 1, 1)
	end
	-- The wheel turns the list from the whole window, and never the floors of the map under it
	f:EnableMouseWheel(true)
	f:SetScript("OnMouseWheel", function(_, delta) scroll:GetScript("OnMouseWheel")(scroll, delta) end)

	-- Hung by its top left corner after a drag too: its height changes when item names arrive
	local function drop()
		if not f._moving then return end
		f._moving = nil
		f:StopMovingOrSizing()
		local x, y = h.num(f:GetLeft()), h.num(f:GetTop())
		if x and y then
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
			f._placed = true
		end
	end
	head:EnableMouse(true)
	head:RegisterForDrag("LeftButton")
	head:SetScript("OnDragStart", function()
		f:StartMoving()
		f._moving = true
	end)
	head:SetScript("OnDragStop", drop)
	f:SetScript("OnHide", function(self)
		drop()
		-- Still "shown" here: only something around it was hidden (Alt+Z). It comes back as it was.
		if self:IsShown() then return end
		self._sig, self._placed = nil, nil
		RunUI.closeLootMenu()
		for _, r in ipairs(self._rows) do
			if r._hl:IsShown() then
				r._hl:Hide()
				h.hideLootTooltip()
			end
		end
	end)
	f:Hide()
	W.bossPopup = f
	return f
end

-- A face, a name and a line under it: the window's title, and each boss's own heading when there are several. Returns the
-- height. lb: the boss; without one the face is the dungeon's sign.
local function layBossHead(hd, w, size, lb, title, sub, isRaid)
	local h = H()
	local pic = h.ensureGuideBossPortrait(hd)
	if not hd._name then
		hd._name = h.makeText(hd, 12, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
		hd._name:SetPoint("TOPLEFT", pic, "TOPRIGHT", 8, -1)
		hd._name:SetJustifyH("LEFT")
		if hd._name.SetWordWrap then hd._name:SetWordWrap(true) end
		hd._sub = h.makeText(hd, 10, h.FONT, 0.80, 0.76, 0.68)
		hd._sub:SetPoint("TOPLEFT", hd._name, "BOTTOMLEFT", 0, -3)
		hd._sub:SetJustifyH("LEFT")
		if hd._sub.SetWordWrap then hd._sub:SetWordWrap(true) end
	end
	pic:SetSize(size, size)
	pic:ClearAllPoints()
	pic:SetPoint("TOPLEFT", hd, "TOPLEFT", 2, -3)
	local face = false
	if lb then
		face = h.setBossAvatarTexture(pic._ico, lb.d, lb.k, pic._mask)
	else
		if pic._mask then pic._mask:Hide() end
		pic._ico:SetVertexColor(1, 1, 1, 1)
		h.setTextureOrAtlas(pic._ico, isRaid and "Raid" or "Dungeon",
			isRaid and "Interface\\Minimap\\Raid_Icon" or "Interface\\Minimap\\Dungeon_Icon")
	end
	pic._ico:SetSize(size - (face and 6 or 10), size - (face and 6 or 10))
	hd._name:SetWidth(w - size - 12)
	hd._name:SetText(T(title))
	hd._sub:SetWidth(w - size - 12)
	hd._sub:SetText(T(sub))
	local textH = (h.num(hd._name:GetStringHeight()) or 12) + (h.num(hd._sub:GetStringHeight()) or 10) + 4
	local height = math.ceil(math.max(size, textH)) + 7
	hd:SetHeight(height)
	return height
end

local function bossLootLine(lb)
	local parts = {}
	if lb.k == "rare" then parts[#parts + 1] = L("Nadir", "Rare") end
	if lb.lv and lb.lv > 0 then parts[#parts + 1] = L("Seviye ", "Level ") .. tostring(lb.lv) end
	parts[#parts + 1] = string.format(#lb.items == 1 and L("%d eşya", "%d item") or L("%d eşya", "%d items"), #lb.items)
	return table.concat(parts, " · ")
end

local function layBossPopup(f)
	local h = H()
	local loot, list = f._loot, f._bosses
	local many = #list > 1
	local inner = POP.w - POP.pad * 2
	local rowW = inner - POP.bar

	local headH
	if many then
		headH = layBossHead(f._head, inner - 24, 34, nil, loot.name,
			string.format(L("Aynı yerde %d boss", "%d bosses in one place"), #list), loot.isRaid)
	else
		headH = layBossHead(f._head, inner - 24, 34, list[1], list[1].n, bossLootLine(list[1]))
	end
	local top = 6 + headH
	f._line:ClearAllPoints()
	f._line:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -top)
	f._line:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -top)
	top = top + 6

	local y, n = 0, 0
	for i, lb in ipairs(list) do
		if many then
			local hd = f._heads[i]
			if not hd then
				hd = CreateFrame("Frame", nil, f._child)
				local glow = hd:CreateTexture(nil, "BACKGROUND")
				glow:SetAllPoints(hd)
				glow:SetTexture(h.QL_HL)
				glow:SetBlendMode("ADD")
				glow:SetVertexColor(1.0, 0.82, 0.30, 0.22)
				f._heads[i] = hd
			end
			if i > 1 then y = y + 6 end
			hd:ClearAllPoints()
			hd:SetPoint("TOPLEFT", f._child, "TOPLEFT", 0, -y)
			hd:SetWidth(rowW)
			y = y + layBossHead(hd, rowW, 28, lb, lb.n, bossLootLine(lb)) + 2
			hd:Show()
		end
		for _, tup in ipairs(lb.items) do
			n = n + 1
			local r = getBossLootRow(f._child, f._rows, n)
			local rowH = paintBossLootRow(r, tup, lb.n, loot.key, loot.name, rowW, true)
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", f._child, "TOPLEFT", 0, -y)
			y = y + rowH
		end
	end
	for i = n + 1, #f._rows do
		f._rows[i]._item = nil
		f._rows[i]:Hide()
	end
	for i = many and #list + 1 or 1, #f._heads do f._heads[i]:Hide() end

	local uiH = h.num(UIParent:GetHeight()) or 768
	local view = math.min(y, POP.list, uiH - POP.margin * 2 - top - POP.pad)
	f._child:SetSize(rowW, y)
	f._scroll:ClearAllPoints()
	f._scroll:SetPoint("TOPLEFT", f, "TOPLEFT", POP.pad, -top)
	f._scroll:SetSize(rowW, view)
	if (h.num(f._scroll:GetVerticalScroll()) or 0) > y - view then f._scroll:SetVerticalScroll(y - view) end
	f:SetSize(POP.w, top + view + POP.pad)
	f._syncBar()
end

-- New item names, a reserve or another language: the open window is drawn again where it is
function RunUI.updateBossPopup()
	if RunUI.isBossPopupShown() then layBossPopup(W.bossPopup) end
end

-- Beside what was clicked, on the side with room, whole on the screen. In a fight the game can keep the places on the map
-- secret: then beside the mouse, which has just clicked there.
local function placeBossPopup(f, anchor)
	local num = H().num
	local uiW, uiH = num(UIParent:GetWidth()) or 1366, num(UIParent:GetHeight()) or 768
	local uiS = num(UIParent:GetEffectiveScale()) or 1
	if uiS <= 0 then uiS = 1 end
	local function ask(name)
		if type(anchor) ~= "table" or type(anchor[name]) ~= "function" then return nil end
		local ok, v = pcall(anchor[name], anchor)
		return ok and num(v) or nil
	end
	local l, r, t, s = ask("GetLeft"), ask("GetRight"), ask("GetTop"), ask("GetEffectiveScale")
	if l and r and t and s then
		l, r, t = l * s / uiS, r * s / uiS, t * s / uiS
	else
		local ok, cx, cy = pcall(GetCursorPosition)
		cx, cy = ok and num(cx) or uiW * uiS / 2, ok and num(cy) or uiH * uiS / 2
		l, r, t = cx / uiS - 12, cx / uiS + 12, cy / uiS + 12
	end
	local w, hgt = POP.w, f:GetHeight()
	local x = r + POP.gap
	if x + w > uiW - POP.margin then
		x = l - POP.gap - w
		if x < POP.margin then x = (uiW - r > l) and uiW - POP.margin - w or POP.margin end
	end
	local y = math.max(hgt + POP.margin, math.min(uiH - POP.margin, t + 8))
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end

-- See DungeonBookForeverAPI.showBossLoot in Core.lua
function RunUI.showBossLoot(instanceID, bosses, anchor)
	local id = not ns.isSecret(instanceID) and tonumber(instanceID) or nil
	local key = id and Core.getDungeonKeyForInstance({ instanceID = id })
	local list, seen, sig = {}, {}, tostring(key)
	for _, who in ipairs(key and type(bosses) == "table" and bosses or {}) do
		local lb = Core.findBossLoot(key, who)
		local mark = lb and (lb.n .. ":" .. tostring(lb.id))
		if lb and not seen[mark] then
			seen[mark] = true
			list[#list + 1] = lb
			sig = sig .. "|" .. mark
		end
	end
	if #list == 0 then
		RunUI.hideBossLoot() -- (what is open belongs to another boss than the one clicked)
		return false
	end
	local f = buildBossPopup()
	if f:IsShown() and f._sig == sig then
		f:Hide()
		return true
	end
	f._sig, f._loot, f._bosses = sig, Core.getDungeonLoot(key), list
	f._scroll:SetVerticalScroll(0)
	layBossPopup(f)
	if not f._placed then placeBossPopup(f, anchor) end -- (dragged by the player: the next boss opens there too)
	-- The mark's own tooltip would lie over the window
	if GameTooltip and GameTooltip.GetOwner then
		local ok, owner = pcall(GameTooltip.GetOwner, GameTooltip)
		if ok and owner ~= nil and owner == anchor then GameTooltip:Hide() end
	end
	f:Show()
	if f.Raise then f:Raise() end
	return true
end

function RunUI.isBossLootVisible()
	return isHudBossLootShown() or RunUI.isBossPopupShown()
end

function RunUI.onItemInfoReceived()
	if isHudBossLootShown() then RunUI.updateRunHud() end
	RunUI.updateBossPopup()
end

-- ---------------------------------------------------------------------------------------------
-- Dungeon Book Extra Pane: Run History ("runs") & Personal Ninja Blacklist ("ninja")

local function ensureBookExtraWidgets(g)
	local ep = g._extraPane
	if ep._built then return ep end
	local h = H()

	local top = CreateFrame("Frame", nil, ep)
	top:SetPoint("TOPLEFT", ep, "TOPLEFT", 8, -6)
	top:SetPoint("TOPRIGHT", ep, "TOPRIGHT", -8, -6)
	top:SetHeight(34)
	ep._topBar = top

	-- Runs Top Controls
	local runsBar = CreateFrame("Frame", nil, top)
	runsBar:SetAllPoints(top)
	local runsSum = h.makeText(runsBar, 11, h.FONT, h.C_PARCH[1], h.C_PARCH[2], h.C_PARCH[3])
	runsSum:SetPoint("LEFT", runsBar, "LEFT", 4, 0)
	runsBar._sum = runsSum
	local clrBtn = h.makeCamelotButton(runsBar, 126, 22, L("Geçmişi Temizle", "Clear History"), function()
		confirmAction(L("Kayıtlı bütün zindan turları silinsin mi? Bu geri alınamaz.",
			"Delete all saved dungeon runs? This cannot be undone."), L("Sil", "Delete"), function()
			RT.clearRunHistory()
			if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
		end)
	end)
	clrBtn:SetPoint("RIGHT", runsBar, "RIGHT", -2, 0)
	runsBar._clrBtn = clrBtn
	local liveBtn = h.makeCamelotButton(runsBar, 138, 22, L("Tur Sayacını Aç", "Open Run HUD"), function()
		RunUI.toggleRunHud()
	end)
	liveBtn:SetPoint("RIGHT", clrBtn, "LEFT", -8, 0)
	runsBar._liveBtn = liveBtn
	ep._runsBar = runsBar

	-- Blacklist Top Controls (Manual Add: Player Name + Reason + Add button)
	local blBar = CreateFrame("Frame", nil, top)
	blBar:SetAllPoints(top)
	local function makeSmallInput(parent, w, placeholder)
		local eb = CreateFrame("EditBox", nil, parent)
		eb:SetSize(w, 20)
		eb:SetAutoFocus(false)
		eb:SetFont(h.getUiFont(), 11, "")
		eb:SetTextColor(0.95, 0.92, 0.84)
		if eb.SetTextInsets then eb:SetTextInsets(6, 6, 0, 0) end
		local bg = eb:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints(eb)
		bg:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
		bg:SetVertexColor(0.06, 0.05, 0.04, 0.88)
		local ph = h.makeText(eb, 10, h.FONT, 0.56, 0.52, 0.46)
		ph:SetPoint("LEFT", 6, 0)
		ph:SetText(T(placeholder))
		eb._ph = ph
		eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
		eb:SetScript("OnTextChanged", function(self) ph:SetShown((self:GetText() or "") == "") end)
		return eb
	end
	local nameIn = makeSmallInput(blBar, 150, L("Oyuncu adı...", "Player name..."))
	nameIn:SetPoint("LEFT", blBar, "LEFT", 4, 0)
	local reasonIn = makeSmallInput(blBar, 260, L("Sebep / Not (örn. Ninja Need)...", "Reason / Note (e.g. Ninja Need)..."))
	reasonIn:SetPoint("LEFT", nameIn, "RIGHT", 8, 0)
	local addBtn = h.makeCamelotButton(blBar, 128, 22, L("Kara Listeye Ekle", "Add to Blacklist"), function()
		local nm = (nameIn:GetText() or ""):match("^%s*(.-)%s*$") or ""
		local rs = (reasonIn:GetText() or ""):match("^%s*(.-)%s*$") or ""
		if nm == "" then return end
		RT.addToBlacklist({ name = nm, reason = rs ~= "" and rs or L("Elle eklendi", "Added by hand") })
		nameIn:SetText("")
		reasonIn:SetText("")
		if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
	end)
	addBtn:SetPoint("LEFT", reasonIn, "RIGHT", 8, 0)
	blBar._nameIn, blBar._reasonIn, blBar._addBtn = nameIn, reasonIn, addBtn
	local alertCb = h.makeCamelotCheck(blBar, L("Ninja zarında uyar", "Alert on ninja rolls"), function(self)
		if ns.db then ns.db.ninjaAlert = self:GetChecked() and true or false end
	end)
	alertCb:SetSize(15, 15)
	alertCb:SetPoint("LEFT", addBtn, "RIGHT", 12, 0)
	if alertCb.SetHitRectInsets then alertCb:SetHitRectInsets(0, -130, -2, -2) end
	blBar._alertCb = alertCb
	ep._blBar = blBar

	-- Reserves & Loot Rules Top Controls
	local resBar = CreateFrame("Frame", nil, top)
	resBar:SetAllPoints(top)
	local resSum = h.makeText(resBar, 11, h.FONT, h.C_PARCH[1], h.C_PARCH[2], h.C_PARCH[3])
	resSum:SetPoint("LEFT", resBar, "LEFT", 4, 0)
	resBar._sum = resSum
	local resClrBtn = h.makeCamelotButton(resBar, 64, 22, L("Temizle", "Clear"), function()
		confirmAction(L("Rezerveli bütün eşyalar listeden silinsin mi? Bu geri alınamaz.",
			"Remove all reserved items from the list? This cannot be undone."), L("Sil", "Delete"), RT.clearReserves)
	end)
	resClrBtn:SetPoint("RIGHT", resBar, "RIGHT", -2, 0)
	local resAskBtn = h.makeCamelotButton(resBar, 92, 22, L("Lidere Sor", "Ask Leader"), function()
		RT.askLeaderForReserve()
	end)
	resAskBtn:SetPoint("RIGHT", resClrBtn, "LEFT", -6, 0)
	local resHrBtn = h.makeCamelotButton(resBar, 92, 22, L("HR Duyur", "Announce HR"), function()
		RT.announceReserveToParty()
	end)
	resHrBtn:SetPoint("RIGHT", resAskBtn, "LEFT", -6, 0)
	local resRulesBtn = h.makeCamelotButton(resBar, 116, 22, L("Kural Duyur", "Announce Rules"), function()
		local st = RT.getGroupReserveStatus()
		if st.isLeader then
			RT.announceLootRules(true)
		else
			RT.askLootRulesInGroup(RT.getActiveReserveCount() > 0)
		end
	end)
	resRulesBtn:SetPoint("RIGHT", resHrBtn, "LEFT", -6, 0)
	resBar._clrBtn, resBar._askBtn, resBar._hrBtn, resBar._rulesBtn = resClrBtn, resAskBtn, resHrBtn, resRulesBtn
	resBar:Hide()
	ep._resBar = resBar

	h.makeQuestLogDivider(ep, -44)

	local scr = CreateFrame("ScrollFrame", nil, ep)
	scr:SetPoint("TOPLEFT", ep, "TOPLEFT", 8, -48)
	scr:SetPoint("BOTTOMRIGHT", ep, "BOTTOMRIGHT", -20, 8)
	local ch = CreateFrame("Frame", nil, scr)
	ch:SetSize(736, 200)
	scr:SetScrollChild(ch)
	ep._scroll, ep._child = scr, ch
	ep._bar, ep._syncBar = h.attachNativeScrollBar(scr, ep)
	if ep._bar then
		ep._bar:ClearAllPoints()
		ep._bar:SetPoint("TOPLEFT", scr, "TOPRIGHT", 1, -2)
		ep._bar:SetPoint("BOTTOMLEFT", scr, "BOTTOMRIGHT", 1, 2)
	end

	-- Reserves & Loot Rules Setup Card (pooled single frame inside ScrollChild)
	local setup = CreateFrame("Frame", nil, ch, h.BD)
	setup:SetSize(734, 268)
	if setup.SetBackdrop then
		setup:SetBackdrop({
			bgFile = h.DARK_BG, edgeFile = h.TIP_BDR,
			tile = true, tileSize = 16, edgeSize = 10,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		setup:SetBackdropColor(0.06, 0.05, 0.04, 0.86)
		h.themed(setup, ep, h.C_BRONZE2[1] * 1.4, h.C_BRONZE2[2] * 1.4, h.C_BRONZE2[3] * 1.4, 0.85)
	end

	local function refreshSetupPreview()
		if not setup._preview then return end
		local st = RT.getGroupReserveStatus()
		local role = st.isLeader and "leader" or (st.inGroup and "member" or "leader")
		local chTag = st.isRaid and "RAID" or "PARTY"
		local msg = RT.formatLootRulesMessage(role, true, nil, false)
		setup._preview:SetText("|cff8ec8ff[" .. chTag .. " EN]:|r " .. T(msg or ""))
	end
	setup._refreshPreview = refreshSetupPreview

	local function makeRuleTabs(yOff, lblTr, lblEn, dbKey, opts)
		local lbl = h.makeText(setup, 10, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
		lbl:SetPoint("TOPLEFT", setup, "TOPLEFT", 10, yOff)
		lbl:SetText(T(L(lblTr, lblEn)))
		local x = 104
		local btns = {}
		for _, o in ipairs(opts) do
			local b = h.makeNativeTextTab(setup, L(o.tr, o.en), 10, function()
				if ns.db then ns.db[dbKey] = o.key end
				if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
			end)
			b:SetSize(o.w, 19)
			b:SetPoint("TOPLEFT", setup, "TOPLEFT", x, yOff + 4)
			b._optKey = o.key
			b._tr, b._en = o.tr, o.en
			btns[#btns + 1] = b
			x = x + o.w + 6
		end
		return lbl, btns
	end

	setup._specLbl, setup._specBtns = makeRuleTabs(-10, "Roll Kuralı:", "Loot Spec:", "lootRuleSpec", {
		{ key = "ms_os",      tr = "MS > OS (Önerilen)", en = "MS > OS (Recommended)", w = 132 },
		{ key = "ms_only",    tr = "Sadece Main Spec",   en = "Main Spec Only",        w = 120 },
		{ key = "ms_os_need", tr = "MS + OS Need",       en = "MS + OS Need",          w = 102 },
	})
	setup._boeLbl, setup._boeBtns = makeRuleTabs(-33, "BoE Kuralı:", "BoE Rule:", "lootRuleBoe", {
		{ key = "equip_greed", tr = "Giyen Need / Greed", en = "Equip=Need / Greed", w = 132 },
		{ key = "all_need",    tr = "BoE Hepsi Need",     en = "All Need BoEs",      w = 112 },
		{ key = "all_greed",   tr = "Hepsi Greed",        en = "All Greed",          w = 92 },
	})

	local chestLbl = h.makeText(setup, 10, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	chestLbl:SetPoint("TOPLEFT", setup, "TOPLEFT", 10, -56)
	setup._chestLbl = chestLbl
	local cx = 104
	setup._chestBtns = {}
	for _, o in ipairs({
		{ key = "roll",         tr = "/roll",       en = "/roll",        w = 54 },
		{ key = "rogue_locked", tr = "Kilit=Rogue", en = "Locked=Rogue", w = 92 },
		{ key = "none",         tr = "Gizle",       en = "Hide",         w = 48 },
	}) do
		local b = h.makeNativeTextTab(setup, L(o.tr, o.en), 10, function()
			if ns.db then ns.db.lootRuleChest = o.key end
			if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
		end)
		b:SetSize(o.w, 19)
		b:SetPoint("TOPLEFT", setup, "TOPLEFT", cx, -52)
		b._optKey, b._tr, b._en = o.key, o.tr, o.en
		setup._chestBtns[#setup._chestBtns + 1] = b
		cx = cx + o.w + 4
	end

	local styleLbl = h.makeText(setup, 10, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	styleLbl:SetPoint("TOPLEFT", setup, "TOPLEFT", 336, -56)
	setup._styleLbl = styleLbl
	local sx = 398
	setup._styleBtns = {}
	for _, o in ipairs({
		{ key = "full",      tr = "Tam+Görev",  en = "Full+Quests", w = 86 },
		{ key = "boss_rush", tr = "Hızlı Boss", en = "Boss Rush",   w = 82 },
		{ key = "none",      tr = "Gizle",      en = "Hide",        w = 48 },
	}) do
		local b = h.makeNativeTextTab(setup, L(o.tr, o.en), 10, function()
			if ns.db then ns.db.lootRuleRunStyle = o.key end
			if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
		end)
		b:SetSize(o.w, 19)
		b:SetPoint("TOPLEFT", setup, "TOPLEFT", sx, -52)
		b._optKey, b._tr, b._en = o.key, o.tr, o.en
		setup._styleBtns[#setup._styleBtns + 1] = b
		sx = sx + o.w + 4
	end

	h.makeQuestLogDivider(setup, -78)

	local cbAutoL = h.makeCamelotCheck(setup, L("Liderken yeni katılana fısılda (EN)", "Auto-whisper joiners as Leader (EN)"), function(self)
		if ns.db then ns.db.reserveAutoLeaderWhisper = self:GetChecked() and true or false end
	end)
	cbAutoL:SetSize(15, 15)
	cbAutoL:SetPoint("TOPLEFT", setup, "TOPLEFT", 10, -86)
	if cbAutoL.SetHitRectInsets then cbAutoL:SetHitRectInsets(0, -290, -2, -2) end

	local cbAutoP = h.makeCamelotCheck(setup, L("Liderken katılanda Parti/Raid'e de duyur", "Also announce to Party/Raid on join"), function(self)
		if ns.db then ns.db.reserveAutoPartyAnnounce = self:GetChecked() and true or false end
	end)
	cbAutoP:SetSize(15, 15)
	cbAutoP:SetPoint("TOPLEFT", setup, "TOPLEFT", 368, -86)
	if cbAutoP.SetHitRectInsets then cbAutoP:SetHitRectInsets(0, -290, -2, -2) end

	local cbAutoM = h.makeCamelotCheck(setup, L("Gruba girince lidere otomatik fısılda", "Auto-whisper leader on group join"), function(self)
		if ns.db then ns.db.reserveAutoMemberWhisper = self:GetChecked() and true or false end
	end)
	cbAutoM:SetSize(15, 15)
	cbAutoM:SetPoint("TOPLEFT", setup, "TOPLEFT", 10, -108)
	if cbAutoM.SetHitRectInsets then cbAutoM:SetHitRectInsets(0, -290, -2, -2) end

	local cbAutoA = h.makeCamelotCheck(setup, L("Gruba girince kuralı sor (Parti/Raid)", "Auto-ask loot rules in Party/Raid"), function(self)
		if ns.db then ns.db.reserveAutoAskRules = self:GetChecked() and true or false end
	end)
	cbAutoA:SetSize(15, 15)
	cbAutoA:SetPoint("TOPLEFT", setup, "TOPLEFT", 368, -108)
	if cbAutoA.SetHitRectInsets then cbAutoA:SetHitRectInsets(0, -290, -2, -2) end

	local cbDungeonOnly = h.makeCamelotCheck(setup,
		L("Sadece Zindan veya Grup Bulucu (LFG) açıkken otomatik (Şehir / Portal / Summon güvenli)",
			"Only auto-send inside Dungeon or Group Finder (LFG) (Safe in cities / portals / summons)"),
		function(self)
			if ns.db then ns.db.reserveAutoDungeonLfgOnly = self:GetChecked() and true or false end
			if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
		end
	)
	cbDungeonOnly:SetSize(15, 15)
	cbDungeonOnly:SetPoint("TOPLEFT", setup, "TOPLEFT", 10, -130)
	if cbDungeonOnly.SetHitRectInsets then cbDungeonOnly:SetHitRectInsets(0, -640, -2, -2) end
	setup._cbAutoL, setup._cbAutoP, setup._cbAutoM, setup._cbAutoA, setup._cbDungeonOnly = cbAutoL, cbAutoP, cbAutoM, cbAutoA, cbDungeonOnly

	local prevLbl = h.makeText(setup, 10, h.FONT, 0.88, 0.86, 0.78)
	prevLbl:SetPoint("TOPLEFT", setup, "TOPLEFT", 10, -154)
	prevLbl:SetWidth(714)
	prevLbl:SetJustifyH("LEFT")
	if prevLbl.SetWordWrap then prevLbl:SetWordWrap(true) end
	if prevLbl.SetMaxLines then prevLbl:SetMaxLines(2) end
	setup._preview = prevLbl

	h.makeQuestLogDivider(setup, -186)

	local function makeTplInput(yOff, lblTr, lblEn, dbKey)
		local lbl = h.makeText(setup, 10, h.FONT, 0.84, 0.78, 0.66)
		lbl:SetPoint("TOPLEFT", setup, "TOPLEFT", 10, yOff)
		lbl:SetText(T(L(lblTr, lblEn)))
		local eb = makeSmallInput(setup, 488, "")
		eb:SetPoint("TOPLEFT", setup, "TOPLEFT", 148, yOff + 4)
		eb:SetScript("OnTextChanged", function(self)
			if S.suppressResTpl then return end
			local txt = self:GetText() or ""
			if ns.db then ns.db[dbKey] = txt end
		end)
		eb:HookScript("OnEditFocusLost", function(self) self:SetCursorPosition(0) end)
		return lbl, eb
	end
	setup._ldrTplLbl, setup._ldrTplIn = makeTplInput(-198, "Lider Fısıltı (EN):", "Leader Whisper (EN):", "reserveLeaderTemplate")
	setup._memTplLbl, setup._memTplIn = makeTplInput(-224, "Üye Fısıltı (EN):", "Member Whisper (EN):", "reserveMemberTemplate")

	local rstTplBtn = h.makeCamelotButton(setup, 82, 20, L("Varsayılan", "Reset"), function()
		RT.resetReserveTemplates()
	end)
	rstTplBtn:SetPoint("TOPLEFT", setup._ldrTplIn, "TOPRIGHT", 8, 0)
	setup._rstTplBtn = rstTplBtn

	local tokHint = h.makeText(setup, 9, h.FONT, 0.62, 0.58, 0.50)
	tokHint:SetPoint("TOPLEFT", setup._memTplIn, "TOPRIGHT", 8, -3)
	tokHint:SetText("{item} {boss}")
	setup._tokHint = tokHint

	setup:Hide()
	ep._resSetup = setup

	local hdrGroup = h.makeText(ch, 11, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	hdrGroup:Hide()
	ep._resHdrGroup = hdrGroup

	local hdrItems = h.makeText(ch, 11, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	hdrItems:Hide()
	ep._resHdrItems = hdrItems

	local empty = h.makeText(ch, 12, h.FONT, h.C_PARCH[1], h.C_PARCH[2], h.C_PARCH[3])
	empty:SetPoint("TOPLEFT", ch, "TOPLEFT", 10, -14)
	empty:SetWidth(700)
	empty:SetJustifyH("LEFT")
	empty:Hide()
	ep._empty = empty
	ep._runRows = {}
	ep._rollRows = {}
	ep._blRows = {}
	ep._resGroupRows = {}
	ep._resItemRows = {}
	ep._built = true
	return ep
end

local function getHistoryRunRow(ep, idx, rowW)
	local r = ep._runRows[idx]
	if r then return r end
	local h = H()
	r = CreateFrame("Button", nil, ep._child)
	r:SetSize(rowW, 38)
	r:RegisterForClicks("LeftButtonUp")
	local bg = r:CreateTexture(nil, "BACKGROUND", nil, -1)
	bg:SetAllPoints(r)
	bg:SetTexture(h.QL_HL)
	bg:SetVertexColor(0.55, 0.42, 0.20, 0.28)
	local hl = r:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(r)
	hl:SetTexture(h.QL_HL)
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1.0, 0.85, 0.36, 0.35)
	hl:Hide()
	r._hl = hl

	local ico = r:CreateTexture(nil, "ARTWORK")
	ico:SetSize(20, 20)
	ico:SetPoint("LEFT", r, "LEFT", 6, 0)
	r._icon = ico

	local exp = h.makeText(r, 12, h.FONT, 0.88, 0.76, 0.42)
	exp:SetPoint("RIGHT", r, "RIGHT", -8, 0)
	exp:SetWidth(16)
	exp:SetJustifyH("RIGHT")
	r._exp = exp

	local right = h.makeText(r, 11, h.FONT, 0.86, 0.84, 0.78)
	right:SetPoint("RIGHT", exp, "LEFT", -8, 0)
	right:SetJustifyH("RIGHT")
	r._right = right

	local name = h.makeText(r, 12, h.FONT, h.C_TITLE[1], h.C_TITLE[2], h.C_TITLE[3])
	name:SetPoint("TOPLEFT", ico, "TOPRIGHT", 8, 5)
	name:SetPoint("RIGHT", right, "LEFT", -8, 0)
	name:SetJustifyH("LEFT")
	r._name = name

	local sub = h.makeText(r, 10, h.FONT, 0.76, 0.72, 0.64)
	sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
	sub:SetPoint("RIGHT", right, "LEFT", -8, 0)
	sub:SetJustifyH("LEFT")
	r._sub = sub

	r:SetScript("OnEnter", function(self) self._hl:Show() end)
	r:SetScript("OnLeave", function(self) self._hl:Hide() end)
	r:SetScript("OnClick", function(self)
		if self._runId then
			S.expandedRuns[self._runId] = not (S.expandedRuns[self._runId] == true)
			if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
		end
	end)
	ep._runRows[idx] = r
	return r
end

local function getBlacklistRow(ep, idx, rowW)
	local r = ep._blRows[idx]
	if r then return r end
	local h = H()
	r = CreateFrame("Frame", nil, ep._child)
	r:SetSize(rowW, 40)
	local bg = r:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(r)
	bg:SetTexture(h.QL_HL)
	bg:SetVertexColor(0.68, 0.16, 0.16, 0.22)

	local remBtn = h.makeCamelotButton(r, 64, 20, L("Kaldır", "Remove"), function()
		if r._rec then
			RT.removeFromBlacklist(r._rec.normName or r._rec.name)
			if ns.UI and ns.UI.updateDungeonGuide then ns.UI.updateDungeonGuide() end
		end
	end)
	remBtn:SetPoint("RIGHT", r, "RIGHT", -6, 0)
	r._remBtn = remBtn

	local ignBtn = h.makeCamelotButton(r, 68, 20, L("Sustur", "Ignore"), function()
		if r._rec then RT.ignorePlayer(r._rec.name) end
	end)
	ignBtn:SetPoint("RIGHT", remBtn, "LEFT", -6, 0)
	r._ignBtn = ignBtn

	local expBtn = h.makeCamelotButton(r, 64, 20, L("İfşa", "Expose"), function()
		if r._rec then
			local rec = r._rec
			local fakeRoll = {
				itemID = rec.itemID, itemLink = rec.itemLink, itemName = rec.itemName or "Item",
				quality = 3, winner = rec.isWinner and rec.name or nil, resolved = true,
				ninjaLevel = rec.ninjaLevel or 0, ninjaPlayer = rec.name, ninjaReason = rec.reason,
				rolls = { { name = rec.name, classFile = rec.classFile, guid = rec.guid, choice = rec.rollType, roll = rec.rollVal, isWinner = rec.isWinner } },
			}
			RunUI.openExposeDialog(fakeRoll, rec.name, rec.dungeon)
		end
	end)
	expBtn:SetPoint("RIGHT", ignBtn, "LEFT", -6, 0)
	r._expBtn = expBtn

	local top = h.makeText(r, 12, h.FONT, 1, 1, 1)
	top:SetPoint("TOPLEFT", r, "TOPLEFT", 10, -5)
	top:SetPoint("RIGHT", expBtn, "LEFT", -8, 0)
	top:SetJustifyH("LEFT")
	r._top = top

	local sub = h.makeText(r, 10, h.FONT, 0.80, 0.76, 0.68)
	sub:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -3)
	sub:SetPoint("RIGHT", expBtn, "LEFT", -8, 0)
	sub:SetJustifyH("LEFT")
	r._sub = sub

	ep._blRows[idx] = r
	return r
end

local function getReserveGroupRow(ep, idx, rowW)
	local r = ep._resGroupRows[idx]
	if r then return r end
	local h = H()
	r = CreateFrame("Frame", nil, ep._child)
	r:SetSize(rowW, 28)
	local bg = r:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(r)
	bg:SetTexture(h.QL_HL)
	bg:SetVertexColor(0.32, 0.42, 0.56, 0.20)
	r._bg = bg

	local btn = h.makeCamelotButton(r, 92, 20, L("Fısılda", "Whisper"), function()
		local m = r._member
		if not m then return end
		if m.isLeader and not r._selfIsLeader then
			RT.askLeaderForReserve()
		else
			RT.whisperMemberReserve(m.fullName or m.name)
		end
	end)
	btn:SetPoint("RIGHT", r, "RIGHT", -6, 0)
	r._btn = btn

	local left = h.makeText(r, 11, h.FONT, 1, 1, 1)
	left:SetPoint("LEFT", r, "LEFT", 8, 0)
	left:SetPoint("RIGHT", btn, "LEFT", -8, 0)
	left:SetJustifyH("LEFT")
	if left.SetWordWrap then left:SetWordWrap(false) end
	r._left = left

	ep._resGroupRows[idx] = r
	return r
end

local function getReserveItemRow(ep, idx, rowW)
	local r = ep._resItemRows[idx]
	if r then return r end
	local h = H()
	r = CreateFrame("Button", nil, ep._child)
	r:SetSize(rowW, 34)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local bg = r:CreateTexture(nil, "BACKGROUND", nil, -1)
	bg:SetAllPoints(r)
	bg:SetTexture(h.QL_HL)
	bg:SetVertexColor(0.58, 0.46, 0.16, 0.22)
	local hl = r:CreateTexture(nil, "BACKGROUND", nil, 0)
	hl:SetAllPoints(r)
	hl:SetTexture(h.QL_HL)
	hl:SetBlendMode("ADD")
	hl:SetVertexColor(1.0, 0.84, 0.32, 0.30)
	hl:Hide()
	r._hl = hl

	local chk = h.makeCamelotCheck(r, "", function(self)
		if r._rec then RT.setReserveEnabled(r._rec.itemID, self:GetChecked() and true or false) end
	end)
	chk:SetSize(16, 16)
	chk:SetPoint("LEFT", r, "LEFT", 6, 0)
	r._chk = chk

	local ico = r:CreateTexture(nil, "ARTWORK")
	ico:SetSize(22, 22)
	ico:SetPoint("LEFT", chk, "RIGHT", 6, 0)
	if ico.SetTexCoord then ico:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	r._ico = ico

	local remBtn = h.makeCamelotButton(r, 62, 20, L("Kaldır", "Remove"), function()
		if r._rec then RT.removeReserve(r._rec.itemID) end
	end)
	remBtn:SetPoint("RIGHT", r, "RIGHT", -6, 0)
	r._remBtn = remBtn

	local annBtn = h.makeCamelotButton(r, 74, 20, L("Duyur", "Announce"), function()
		if r._rec then RT.announceSingleItemReserve(r._rec) end
	end)
	annBtn:SetPoint("RIGHT", remBtn, "LEFT", -6, 0)
	r._annBtn = annBtn

	local name = h.makeText(r, 11, h.FONT, 1, 1, 1)
	name:SetPoint("TOPLEFT", ico, "TOPRIGHT", 8, 2)
	name:SetPoint("RIGHT", annBtn, "LEFT", -8, 0)
	name:SetJustifyH("LEFT")
	if name.SetWordWrap then name:SetWordWrap(false) end
	r._name = name

	local sub = h.makeText(r, 10, h.FONT, 0.76, 0.72, 0.64)
	sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
	sub:SetPoint("RIGHT", annBtn, "LEFT", -8, 0)
	sub:SetJustifyH("LEFT")
	if sub.SetWordWrap then sub:SetWordWrap(false) end
	r._sub = sub

	r:SetScript("OnEnter", function(self)
		self._hl:Show()
		local rec = self._rec
		if rec and rec.itemID then
			local src = (rec.boss and rec.boss ~= "") and (L("Kaynak: ", "Drops from: ") .. rec.boss) or nil
			h.showLootItemTip(self, { itemID = rec.itemID, _name = rec.name, _q = rec.quality, sourceText = src, indent = 24 }, false)
		end
	end)
	r:SetScript("OnLeave", function(self)
		self._hl:Hide()
		h.hideLootTooltip()
	end)
	r:SetScript("OnClick", function(self, btn)
		local rec = self._rec
		if not rec then return end
		if btn == "RightButton" then
			h.hideLootTooltip()
			RunUI.openLootMenu(self, rec)
		else
			Core.tryLinkItemToChat(rec.itemID, rec.name, rec.quality)
		end
	end)

	ep._resItemRows[idx] = r
	return r
end

local function formatMemberStatusTag(m)
	if m.status == "ok" then
		local rep = (m.reply and m.reply ~= "") and (" — \"" .. T(m.reply) .. "\"") or ""
		return "|cff47e66b[" .. T(L("ONAY", "OK")) .. "]|r" .. rep
	elseif m.status == "declined" then
		local rep = (m.reply and m.reply ~= "") and (" — \"" .. T(m.reply) .. "\"") or ""
		return "|cffff4040[" .. T(L("ÇAKIŞMA", "CONFLICT")) .. "]|r" .. rep
	elseif m.status == "replied" then
		local rep = (m.reply and m.reply ~= "") and (" — \"" .. T(m.reply) .. "\"") or ""
		return "|cff68d8ff[" .. T(L("YANIT", "REPLY")) .. "]|r" .. rep
	elseif m.status == "sent" then
		return "|cffffd700[" .. T(L("Fısıldandı", "Whispered")) .. "]|r"
	elseif m.status == "queued" then
		return "|cffb8afa0[" .. T(L("Sırada...", "Queued...")) .. "]|r"
	end
	return "|cff8c8478[" .. T(L("Bildirilmedi", "Not whispered")) .. "]|r"
end

function RunUI.paintBookExtraPane(g, mode, query)
	local h = H()
	local ep = ensureBookExtraWidgets(g)
	local q = (type(query) == "string" and query:lower()) or ""
	local rowW = 736
	ep._child:SetWidth(rowW)

	-- Hide all pooled rows & panels before repaint
	for _, r in ipairs(ep._runRows) do r:Hide() end
	for _, r in ipairs(ep._rollRows) do r:Hide() end
	for _, r in ipairs(ep._blRows) do r:Hide() end
	for _, r in ipairs(ep._resGroupRows) do r:Hide() end
	for _, r in ipairs(ep._resItemRows) do r:Hide() end
	if ep._resSetup then ep._resSetup:Hide() end
	if ep._resHdrGroup then ep._resHdrGroup:Hide() end
	if ep._resHdrItems then ep._resHdrItems:Hide() end

	if mode == "runs" then
		ep._runsBar:Show()
		ep._blBar:Hide()
		if ep._resBar then ep._resBar:Hide() end
		ep._empty:ClearAllPoints()
		ep._empty:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 10, -14)
		h.setButtonText(ep._runsBar._liveBtn, L("Tur Sayacını Aç", "Open Run HUD"))
		h.setButtonText(ep._runsBar._clrBtn, L("Geçmişi Temizle", "Clear History"))

		-- Build combined list: active run (if any) + archived runHistory
		local runs = {}
		local active = RT.getActiveRun()
		local seenId = {}
		if active then
			seenId[active.id] = true
			runs[#runs + 1] = {
				id = active.id, dungeonName = active.dungeonName, isRaid = active.isRaid,
				date = active.paused and L("Duraklatıldı", "Paused") or L("CANLI", "LIVE"),
				duration = RT.getElapsedSeconds(active),
				killedCount = active.killedCount or 0, totalBosses = active.totalBosses or 0,
				lootedCopper = active.lootedCopper or 0, questCopper = active.questCopper or 0,
				xpGained = active.xpGained or 0, ninjaCount = active.ninjaCount or 0, suspectCount = active.suspectCount or 0,
				rolls = active.rolls or {}, isLive = true,
			}
		end
		for _, hr in ipairs(RT.getRunHistory()) do
			if not seenId[hr.id] then runs[#runs + 1] = hr end
		end

		local filtered, totCopper, totXP = {}, 0, 0
		for _, rn in ipairs(runs) do
			local hit = (q == "") or ((rn.dungeonName or ""):lower():find(q, 1, true) ~= nil)
			if not hit then
				for _, rl in ipairs(rn.rolls or {}) do
					if (rl.itemName and rl.itemName:lower():find(q, 1, true))
						or (rl.winner and rl.winner:lower():find(q, 1, true)) then
						hit = true; break
					end
				end
			end
			if hit then
				filtered[#filtered + 1] = rn
				totCopper = totCopper + (rn.lootedCopper or 0) + (rn.questCopper or 0)
				totXP = totXP + (rn.xpGained or 0)
			end
		end

		ep._runsBar._sum:SetText(T(string.format(L("%d Tur  |  Toplam: %s  |  +%s XP", "%d Runs  |  Total: %s  |  +%s XP"),
			#filtered, Core.formatMoney(totCopper, true) or "0c", Util.formatCompactNumber(totXP))))

		local y, rIdx, rollIdx = 2, 0, 0
		for _, rn in ipairs(filtered) do
			rIdx = rIdx + 1
			local row = getHistoryRunRow(ep, rIdx, rowW)
			row._runId = rn.id
			h.setTextureOrAtlas(row._icon, rn.isRaid and "Raid" or "Dungeon",
				rn.isRaid and "Interface\\Minimap\\Raid_Icon" or "Interface\\Minimap\\Dungeon_Icon")
			local liveTag = rn.isLive and (" |cff38e8ff[" .. T(rn.date) .. "]|r") or (" |cff8e867a" .. tostring(rn.date or "") .. "|r")
			row._name:SetText(T(rn.dungeonName or L("Zindan", "Dungeon")) .. liveTag)

			local cashStr = Core.formatMoney((rn.lootedCopper or 0) + (rn.questCopper or 0), true) or "0c"
			local xpStr = (rn.xpGained or 0) > 0 and ("  |  |cffb49cff+" .. Util.formatCompactNumber(rn.xpGained) .. " XP|r") or ""
			local ninjaStr = ((rn.ninjaCount or 0) > 0 and ("  |  |cffff4040" .. tostring(rn.ninjaCount) .. " Ninja|r") or "")
				.. ((rn.suspectCount or 0) > 0 and ("  |  |cffffc436" .. tostring(rn.suspectCount) .. T(L(" şüpheli", " suspect")) .. "|r") or "")
			row._sub:SetText(T(string.format(L("Süre: %s  |  Boss: %d/%d  |  Zar: %d", "Time: %s  |  Bosses: %d/%d  |  Rolls: %d"),
				Util.formatDuration(rn.duration or 0), rn.killedCount or 0, rn.totalBosses or 0, #(rn.rolls or {}))) .. ninjaStr)
			row._right:SetText(cashStr .. xpStr)
			local isOpen = S.expandedRuns[rn.id] == true
			row._exp:SetText(isOpen and "-" or "+")
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
			row:Show()
			y = y + 40

			if isOpen then
				for _, rl in ipairs(rn.rolls or {}) do
					rollIdx = rollIdx + 1
					local rr = makeRollRow(ep._child, ep._rollRows, rollIdx, rowW - 20, function(self) return self._dungeonName end)
					rr._dungeonName = rn.dungeonName
					paintRollRow(rr, rl)
					rr:ClearAllPoints()
					rr:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 16, -y)
					rr:SetSize(rowW - 20, HUD.rollH)
					rr:Show()
					y = y + HUD.rollH
				end
				y = y + 4
			end
		end

		ep._empty:SetShown(#filtered == 0)
		if #filtered == 0 then
			ep._empty:SetText(T(q ~= "" and L("Aramana uyan tur yok.", "No runs match your search.") or L("Henüz kayıtlı zindan turu yok. Bir zindana girdiğinde tur otomatik kaydedilir.",
				"No dungeon runs recorded yet. Runs are saved automatically when you enter a dungeon or raid.")))
			y = 48
		end
		ep._child:SetHeight(math.max(48, y + 8))
		ep._syncBar()
		return #filtered
	elseif mode == "reserve" then
		ep._runsBar:Hide()
		ep._blBar:Hide()
		ep._resBar:Show()

		local st = RT.getGroupReserveStatus()
		local allRes = RT.getReservesSorted()
		local activeCnt = RT.getActiveReserveCount()
		local chName = st.isRaid and "Raid" or L("Parti", "Party")
		local roleSummary
		if not st.inGroup then
			roleSummary = L("Grupta Değil", "Solo")
		elseif st.isLeader then
			roleSummary = L("Lider", "Leader") .. " (" .. chName .. ")"
		else
			roleSummary = L("Üye", "Member") .. " (" .. chName .. (st.leader and (", " .. st.leader.name) or "") .. ")"
		end
		local autoBadge
		local db = ns.db or {}
		if not (db.reserveAutoLeaderWhisper or db.reserveAutoPartyAnnounce or db.reserveAutoMemberWhisper or db.reserveAutoAskRules) then
			autoBadge = "|cff9ab4d4[" .. L("Otomatik Mesaj Kapalı", "Auto Messages Off") .. "]|r"
		elseif st.autoReason == "service" then
			local svc = st.autoDetail or "Portal / Summon"
			autoBadge = "|cffff9040[" .. svc .. ": " .. L("Oto Duraklatıldı", "Auto Paused") .. "]|r"
		elseif st.autoReason == "lfg_nondungeon" then
			autoBadge = "|cff9ab4d4[" .. L("LFG: Zindan Dışı (Oto Kapalı)", "LFG: Non-Dungeon (Auto Off)") .. "]|r"
		elseif st.autoReason == "city" then
			autoBadge = "|cff9ab4d4[" .. L("Şehir/Dışarı: Oto Kapalı", "City/World: Auto Off") .. "]|r"
		elseif st.autoReason == "lfg" then
			local nLfg = #(st.lfgKeys or {})
			local nMatch = st.matchedReserveCount or 0
			if nLfg > 1 then
				autoBadge = (nMatch > 0 and "|cff47e66b[" or "|cff9ab4d4[")
					.. string.format(L("LFG: %d Zindan (%d HR)", "LFG: %d Dungeons (%d HR)"), nLfg, nMatch) .. "]|r"
			elseif nLfg == 1 then
				local dName = st.lfgKeys[1]
				for _, d in ipairs(Core.getDungeonBookList() or {}) do
					if d.key == st.lfgKeys[1] then dName = d.name; break end
				end
				autoBadge = (nMatch > 0 and "|cff47e66b[" or "|cff9ab4d4[")
					.. "LFG: " .. dName .. " (" .. tostring(nMatch) .. " HR)]|r"
			else
				autoBadge = "|cff47e66b[LFG: " .. L("Oto Hazır", "Auto Ready") .. "]|r"
			end
		elseif st.autoReason == "dungeon" then
			autoBadge = "|cff47e66b[" .. L("Zindan", "Dungeon") .. ": " .. tostring(st.matchedReserveCount or 0) .. " HR]|r"
		else
			autoBadge = "|cffffd700[" .. L("Oto: Her Yer", "Auto: Everywhere") .. "]|r"
		end
		ep._resBar._sum:SetText(T(roleSummary .. "  |  |cffffd700" .. tostring(activeCnt) .. " HR|r  " .. autoBadge))
		h.setButtonText(ep._resBar._rulesBtn, st.isLeader
			and (L("Kural Duyur", "Rules") .. " (" .. chName .. ")")
			or (L("Kural Sor", "Ask Rules") .. " (" .. chName .. ")"))
		h.setButtonText(ep._resBar._hrBtn, L("HR Duyur", "Announce HR"))
		h.setButtonText(ep._resBar._askBtn, L("Lidere Sor", "Ask Leader"))
		h.setButtonText(ep._resBar._clrBtn, L("Temizle", "Clear"))

		-- Paint Setup Card
		local setup = ep._resSetup
		setup:ClearAllPoints()
		setup:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -2)
		setup:Show()

		setup._specLbl:SetText(T(L("Roll Kuralı:", "Loot Spec:")))
		setup._boeLbl:SetText(T(L("BoE Kuralı:", "BoE Rule:")))
		setup._chestLbl:SetText(T(L("Sandık:", "Chests:")))
		setup._styleLbl:SetText(T(L("Tur:", "Run:")))
		setup._ldrTplLbl:SetText(T(L("Lider Fısıltı (EN):", "Leader Whisper (EN):")))
		setup._memTplLbl:SetText(T(L("Üye Fısıltı (EN):", "Member Whisper (EN):")))
		h.setButtonText(setup._rstTplBtn, L("Varsayılan", "Reset"))

		local curSpec = (ns.db and ns.db.lootRuleSpec) or ns.DEFAULTS.lootRuleSpec
		for _, b in ipairs(setup._specBtns) do
			h.setButtonText(b, L(b._tr, b._en))
			h.styleNativeTextTab(b, b._optKey == curSpec, h.C_TITLE)
		end
		local curBoe = (ns.db and ns.db.lootRuleBoe) or ns.DEFAULTS.lootRuleBoe
		for _, b in ipairs(setup._boeBtns) do
			h.setButtonText(b, L(b._tr, b._en))
			h.styleNativeTextTab(b, b._optKey == curBoe, h.C_TITLE)
		end
		local curChest = (ns.db and ns.db.lootRuleChest) or ns.DEFAULTS.lootRuleChest
		for _, b in ipairs(setup._chestBtns) do
			h.setButtonText(b, L(b._tr, b._en))
			h.styleNativeTextTab(b, b._optKey == curChest, h.C_TITLE)
		end
		local curStyle = (ns.db and ns.db.lootRuleRunStyle) or ns.DEFAULTS.lootRuleRunStyle
		for _, b in ipairs(setup._styleBtns) do
			h.setButtonText(b, L(b._tr, b._en))
			h.styleNativeTextTab(b, b._optKey == curStyle, h.C_TITLE)
		end

		setup._cbAutoL:SetChecked(ns.db and ns.db.reserveAutoLeaderWhisper == true)
		setup._cbAutoL._label:SetText(T(L("Liderken yeni katılana fısılda (EN)", "Auto-whisper joiners as Leader (EN)")))
		setup._cbAutoP:SetChecked(ns.db and ns.db.reserveAutoPartyAnnounce == true)
		setup._cbAutoP._label:SetText(T(L("Liderken katılanda Parti/Raid'e de duyur", "Also announce to Party/Raid on join")))
		setup._cbAutoM:SetChecked(ns.db and ns.db.reserveAutoMemberWhisper == true)
		setup._cbAutoM._label:SetText(T(L("Gruba girince lidere otomatik fısılda", "Auto-whisper leader on group join")))
		setup._cbAutoA:SetChecked(ns.db and ns.db.reserveAutoAskRules == true)
		setup._cbAutoA._label:SetText(T(L("Gruba girince kuralı sor (Parti/Raid)", "Auto-ask loot rules in Party/Raid")))
		if setup._cbDungeonOnly then
			setup._cbDungeonOnly:SetChecked(not ns.db or ns.db.reserveAutoDungeonLfgOnly ~= false)
			setup._cbDungeonOnly._label:SetText(T(L(
				"Sadece Zindan veya Grup Bulucu (LFG) açıkken otomatik (Şehir / Portal / Summon güvenli)",
				"Only auto-send inside Dungeon or Group Finder (LFG) (Safe in cities / portals / summons)"
			)))
		end

		S.suppressResTpl = true
		local wantL = (ns.db and ns.db.reserveLeaderTemplate) or ns.DEFAULTS.reserveLeaderTemplate
		if setup._ldrTplIn:GetText() ~= wantL then
			setup._ldrTplIn:SetText(wantL)
			setup._ldrTplIn:SetCursorPosition(0) -- show the start of a long text, not its end
		end
		local wantM = (ns.db and ns.db.reserveMemberTemplate) or ns.DEFAULTS.reserveMemberTemplate
		if setup._memTplIn:GetText() ~= wantM then
			setup._memTplIn:SetText(wantM)
			setup._memTplIn:SetCursorPosition(0) -- show the start of a long text, not its end
		end
		S.suppressResTpl = false
		setup._refreshPreview()

		local y = 278

		-- Group Members Whisper / Reply Status Section (when in group)
		if st.inGroup and #(st.members or {}) > 0 then
			ep._resHdrGroup:ClearAllPoints()
			ep._resHdrGroup:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 6, -y)
			ep._resHdrGroup:SetText(T(string.format(L("Gruptaki Oyuncular (%d) — Fısıltı & Yanıt Durumu", "Group Members (%d) — Whisper & Reply Status"), #st.members)))
			ep._resHdrGroup:Show()
			y = y + 18

			for i, m in ipairs(st.members) do
				local row = getReserveGroupRow(ep, i, rowW)
				row._member = m
				row._selfIsLeader = st.isLeader
				local ldrTag = m.isLeader and (" |cffffd700[" .. T(L("Lider", "Leader")) .. "]|r") or ""
				row._left:SetText(colorPlayer(m.name, m.classFile) .. ldrTag .. "   " .. formatMemberStatusTag(m))
				h.setButtonText(row._btn, (m.isLeader and not st.isLeader) and L("Lidere Sor", "Ask Leader") or L("Fısılda", "Whisper"))
				row._btn:SetShown(st.isLeader or m.isLeader) -- a member asks the leader, nobody else
				row:ClearAllPoints()
				row:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
				row:Show()
				y = y + 30
			end
			y = y + 6
		end

		-- Reserved Items Section
		local filtered = {}
		for _, rec in ipairs(allRes) do
			local hit = (q == "")
				or ((rec.name or ""):lower():find(q, 1, true) ~= nil)
				or ((rec.boss or ""):lower():find(q, 1, true) ~= nil)
				or ((rec.dungeonName or ""):lower():find(q, 1, true) ~= nil)
			if hit then filtered[#filtered + 1] = rec end
		end

		ep._resHdrItems:ClearAllPoints()
		ep._resHdrItems:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 6, -y)
		ep._resHdrItems:SetText(T(string.format(L("Rezerveli Eşyalar [HR] (%d aktif / %d toplam)", "Reserved Items [HR] (%d active / %d total)"), activeCnt, #allRes)))
		ep._resHdrItems:Show()
		y = y + 18

		for i, rec in ipairs(filtered) do
			local row = getReserveItemRow(ep, i, rowW)
			row._rec = rec
			row._chk:SetChecked(rec.enabled ~= false)
			row._ico:SetTexture(rec.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			local qr = h.LOOT_Q_RGB[rec.quality or 3] or h.LOOT_Q_RGB[3]
			local tag = (rec.enabled ~= false) and "|cffffd700[HR]|r " or ("|cff888888" .. T(L("[Pasif]", "[Paused]")) .. "|r ")
			row._name:SetText(tag .. h.rgbHex(qr[1], qr[2], qr[3]) .. T(rec.name or ("Item #" .. tostring(rec.itemID))) .. "|r")
			local subParts = {}
			if rec.boss and rec.boss ~= "" then subParts[#subParts + 1] = T(rec.boss) end
			if rec.dungeonName and rec.dungeonName ~= "" then subParts[#subParts + 1] = T(rec.dungeonName) end
			row._sub:SetText(#subParts > 0 and table.concat(subParts, "  |  ") or T(L("Sağ tık: Fısılda / Duyur menüsü", "Right-click: Whisper / Announce menu")))
			h.setButtonText(row._annBtn, L("Duyur", "Announce"))
			h.setButtonText(row._remBtn, L("Kaldır", "Remove"))
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
			row:Show()
			y = y + 36
		end

		ep._empty:SetShown(#filtered == 0)
		if #filtered == 0 then
			ep._empty:ClearAllPoints()
			ep._empty:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 10, -y)
			ep._empty:SetText(T(L("Henüz rezerveli eşya yok. Herhangi bir zindanın 'Bosslar & Ganimet' sekmesinde istediğin eşyaya sağ tıklayıp 'Rezerve Et [HR]' seçebilirsin.",
				"No reserved items yet. Right-click any drop in a dungeon's 'Bosses & Loot' tab and choose 'Reserve Item [HR]'.")))
			y = y + 44
		else
			ep._empty:ClearAllPoints()
			ep._empty:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 10, -14)
		end

		ep._child:SetHeight(math.max(300, y + 10))
		ep._syncBar()
		return activeCnt
	else
		ep._runsBar:Hide()
		ep._blBar:Show()
		if ep._resBar then ep._resBar:Hide() end
		ep._empty:ClearAllPoints()
		ep._empty:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 10, -14)
		ep._blBar._nameIn._ph:SetText(T(L("Oyuncu adı...", "Player name...")))
		ep._blBar._reasonIn._ph:SetText(T(L("Sebep / Not (örn. Ninja Need)...", "Reason / Note (e.g. Ninja Need)...")))
		h.setButtonText(ep._blBar._addBtn, L("Kara Listeye Ekle", "Add to Blacklist"))
		ep._blBar._alertCb:SetChecked(not ns.db or ns.db.ninjaAlert ~= false)
		ep._blBar._alertCb._label:SetText(T(L("Ninja zarında uyar", "Alert on ninja rolls")))

		local list = RT.getBlacklistSorted()
		local filtered = {}
		for _, rec in ipairs(list) do
			local hit = (q == "")
				or ((rec.name or ""):lower():find(q, 1, true) ~= nil)
				or ((rec.reason or ""):lower():find(q, 1, true) ~= nil)
				or ((rec.itemName or ""):lower():find(q, 1, true) ~= nil)
				or ((rec.dungeon or ""):lower():find(q, 1, true) ~= nil)
			if hit then filtered[#filtered + 1] = rec end
		end

		local y = 2
		for i, rec in ipairs(filtered) do
			local row = getBlacklistRow(ep, i, rowW)
			row._rec = rec
			local dt = rec.date and ("  |cff8c8478(" .. tostring(rec.date) .. ")|r") or ""
			row._top:SetText(colorPlayer(rec.name, rec.classFile) .. "  —  |cffff5048" .. T(rec.reason or "Ninja Need") .. "|r" .. dt)
			local subParts = {}
			if rec.dungeon and rec.dungeon ~= "" then subParts[#subParts + 1] = T(rec.dungeon) end
			if rec.itemName and rec.itemName ~= "" then
				local rTxt = rec.rollVal and (" (" .. choiceLabel(rec.rollType) .. " " .. tostring(rec.rollVal) .. ")") or ""
				subParts[#subParts + 1] = "|cffffd866[" .. T(rec.itemName) .. "]|r" .. rTxt
			end
			row._sub:SetText(#subParts > 0 and table.concat(subParts, "  |  ") or T(L("Kişisel Kara Liste kaydı", "Personal Blacklist entry")))
			h.setButtonText(row._expBtn, L("İfşa", "Expose"))
			-- Proof exists only for a roll the addon saw; a name added by hand has none
			row._expBtn:SetShown(rec.itemID ~= nil and rec.rollType ~= nil)
			h.setButtonText(row._ignBtn, L("Sustur", "Ignore"))
			h.setButtonText(row._remBtn, L("Kaldır", "Remove"))
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", ep._child, "TOPLEFT", 0, -y)
			row:Show()
			y = y + 42
		end

		ep._empty:SetShown(#filtered == 0)
		if #filtered == 0 then
			ep._empty:SetText(T(L("Kara listen boş. Canlı Tur penceresindeki bir zar satırından veya yukarıdan oyuncu ekleyebilirsin. Bu kişilerle tekrar gruba girersen seni anında uyarırız.",
				"Your blacklist is empty. Add players from any loot roll row or above — you will be alerted immediately if they ever join your group again.")))
			y = 56
		end
		ep._child:SetHeight(math.max(56, y + 8))
		ep._syncBar()
		return #filtered
	end
end

-- ---------------------------------------------------------------------------------------------
-- Refresh & Init

function RunUI.refreshAll()
	if W.runHud and W.runHud:IsShown() then RunUI.updateRunHud() end
	if W.exposeDialog and W.exposeDialog:IsShown() then refreshExposePreview(true) end
	RunUI.updateBossPopup()
end

function RunUI.init()
	buildRunHud()
	if RT.isInDungeon() and (not ns.db or ns.db.runHudAutoOpen ~= false) then
		RunUI.onEnterDungeon()
	end
end
