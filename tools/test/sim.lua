-- Fake WoW game harness for DungeonBookForever:
-- Tests Forever 1.60.1 & Classic Era 1.15.9, standalone (no Questie / no Navigator), Questie chains & menus,
-- NavigatorForeverAPI companion bridge, DungeonBookForeverAPI, combat lockdown, loot tooltip, hover 3D portrait,
-- minimap button (round & square), and GET_ITEM_INFO_RECEIVED coalescing.

local DIR = "%DIR%"
local FILES = %FILES%
local ADDON = "%ADDON%"
local unpack = unpack or table.unpack

local function ok(cond, msg)
	if not cond then error("FAIL: " .. tostring(msg), 2) end
end
local function eq(a, b, msg)
	if a ~= b then error("FAIL " .. tostring(msg) .. ": got=" .. tostring(a) .. " want=" .. tostring(b), 2) end
end

local chunks = {}
local function makeEnv(opts)
	opts = opts or {}
	local isForever = opts.forever ~= false
	local frames = {}
	local eventListeners = {}
	local timers = {}
	local chatLog = {}
	local state = {
		inCombat = false,
		inInstance = false,
		instType = "none",
		instName = "",
		instId = 0,
		playerLevel = opts.level or 60,
		playerMap = 1427,
		px = 0.40, py = 0.50,
		inGroup = true,
		inRaid = false,
		inGuild = true,
		lfgListed = false,
		lfgActivities = {},
		lfgActivityNames = {
			[811] = { fullName = "Blackrock Depths - Prison", shortName = "BRD" },
			[809] = { fullName = "Maraudon - Orange", shortName = "Mara" },
			[816] = { fullName = "Stratholme - Live", shortName = "Strat" },
			[815] = { fullName = "Scholomance", shortName = "Scholo" },
			[812] = { fullName = "Lower Blackrock Spire", shortName = "LBRS" },
			[999] = { fullName = "Questing - The Barrens", shortName = "Quest" },
		},
		nowMono = 1000,
		nowEpoch = 1700000000,
		money = 50000,
		xp = 900,
		maxXP = 1000,
		subZone = "",
		playerName = opts.playerName or "TestHero",
		playerClass = opts.playerClass or "WARRIOR",
		playerGUID = "Player-1-00000001",
		playerIsLeader = opts.playerIsLeader == true,
		party = opts.party or {},
		target = nil,
		lootSources = {},
		activeRollInfo = {},
		sentChats = {},
		openedChats = {},
		ignoredPlayers = {},
		blizzReports = {},
		portraitCalls = {},
		activeTickers = {},
		combatLogEvent = nil,
		itemStats = {},
		modernLootDrops = {},
		classicLootItems = {},
		shift = false,
		ctrl = false,
		chatOpen = false,
		insertedLinks = {},
		dressUpLinks = {},
		blizzWaypoints = {},
		tomtomWaypoints = {},
		worldMapShown = false,
		worldMapId = 1427,
		superTrackedQuest = 0,
		selectedQuest = 0,
		pushedQuests = {},
		abandonedPopups = {},
		confirms = {},
		requestedItems = {},
		itemCache = {
			[11726] = { "Savage Gladiator Chain", "|cff0070dd|Hitem:11726|h[Savage Gladiator Chain]|h|r", 3, 57, "", "", "", 1, "INVTYPE_CHEST", 132631 },
		},
		questLog = opts.questLog or {},
		completedQuests = opts.completedQuests or {},
		currencies = opts.currencies or { [3469] = { quantity = 5, maxQuantity = 165, iconFileID = 133799, name = "Tarnished Undermine Real" } },
		ownedItems = opts.ownedItems or {},
		minimapShape = opts.minimapShape or "ROUND",
		modelFileId = opts.modelFileId or 12345,
	}

	local function makeRegion()
		local r = { _shown = true, _alpha = 1, _text = "", _w = 120, _h = 14, _points = {} }
		function r:Show() self._shown = true end
		function r:Hide() self._shown = false end
		function r:SetShown(v) self._shown = v and true or false end
		function r:IsShown() return self._shown end
		function r:SetAlpha(a) self._alpha = a end
		function r:GetAlpha() return self._alpha end
		function r:SetPoint(...) self._points[#self._points + 1] = { ... } end
		function r:SetAllPoints() self._allPoints = true end
		function r:ClearAllPoints() self._points = {} end
		function r:SetSize(w, h) self._w, self._h = w, h end
		function r:SetWidth(w) self._w = w end
		function r:SetHeight(h) self._h = h end
		function r:GetSize() return self._w, self._h end
		function r:GetWidth() return self._w end
		function r:GetHeight() return self._h end
		function r:SetTexture(t) self._tex = t; return true end
		function r:GetTexture() return self._tex end
		function r:SetAtlas(a) self._atlas = a; return true end
		function r:SetTexCoord(l, rt, t, b) self._tc = { l, rt, t, b } end
		function r:SetGradient(orient, c1, c2) self._grad = { orient, c1, c2 } end
		function r:SetGradientAlpha(orient, ...) self._gradAlpha = { orient, ... } end
		function r:SetColorTexture() end -- Snap.lua's red lines, as the game's own (check.js forbids it elsewhere)
		function r:SetHorizTile() end
		function r:SetVertTile() end
		function r:SetVertexColor(cr, cg, cb, ca) self._vcolor = { cr, cg, cb, ca } end
		function r:SetBlendMode() end
		function r:SetDesaturated(v) self._desat = v and true or false end
		function r:AddMaskTexture() end
		function r:SetFont(f, sz, fl) self._font, self._fontSize, self._fontFlags = f, sz, fl end
		function r:GetFont() return self._font or "Fonts\\FRIZQT__.TTF", self._fontSize or 12, self._fontFlags or "" end
		function r:SetText(t) self._text = tostring(t or "") end
		function r:GetText() return self._text end
		function r:SetTextColor(cr, cg, cb) self._r, self._g, self._b = cr, cg, cb end
		function r:SetShadowOffset() end
		function r:SetShadowColor() end
		function r:SetJustifyH() end
		function r:SetWordWrap() end
		function r:SetMaxLines() end
		function r:SetSpacing() end
		function r:GetStringWidth() return #self._text * 6 end
		function r:GetUnboundedStringWidth() return #self._text * 6 end
		function r:GetStringHeight() return 14 end
		return r
	end

	local function makeFrame(ftype, name, parent, tmpl)
		local f = {
			_type = ftype, _name = name, _parent = parent, _tmpl = tmpl,
			_shown = true, _alpha = 1, _w = 300, _h = 200, _level = 10, _strata = "MEDIUM",
			_scripts = {}, _hooks = {}, _points = {}, _checked = false, _enabled = true,
			_scrollY = 0, _child = nil, _lines = {}, _val = 0, _text = "",
			_left = 100, _top = 700,
		}
		function f:Show()
			local was = self._shown
			self._shown = true
			if not was then
				if self._scripts.OnShow then self._scripts.OnShow(self) end
				for _, fn in ipairs(self._hooks.OnShow or {}) do fn(self) end
			end
		end
		function f:Hide()
			local was = self._shown
			self._shown = false
			if was then
				if self._scripts.OnHide then self._scripts.OnHide(self) end
				for _, fn in ipairs(self._hooks.OnHide or {}) do fn(self) end
			end
		end
		function f:SetShown(v) if v then self:Show() else self:Hide() end end
		function f:IsShown() return self._shown end
		function f:IsVisible()
			local p = self
			while p do
				if p._shown == false then return false end
				p = p._parent
			end
			return true
		end
		function f:GetParent() return self._parent end
		function f:GetSize() return self._w, self._h end
		function f:SetScale(v) self._scale = v end
		function f:GetScale() return self._scale or 1 end
		function f:IsMouseOver() return false end
		function f:SetAlpha(a) self._alpha = a end
		function f:GetAlpha() return self._alpha end
		function f:SetSize(w, h) self._w, self._h = w, h end
		function f:SetWidth(w) self._w = w end
		function f:SetHeight(h) self._h = h end
		function f:GetWidth() return self._w end
		function f:GetHeight() return self._h end
		function f:GetLeft() return self._left end
		function f:GetRight() return self._left + self._w end
		function f:GetTop() return self._top end
		function f:GetBottom() return self._top - self._h end
		function f:GetCenter() return self._left + self._w / 2, self._top - self._h / 2 end
		function f:GetEffectiveScale() return 1 end
		function f:SetPoint(...) self._points[#self._points + 1] = { ... } end
		function f:GetPoint()
			local p = self._points[1]
			if p then return p[1], p[2], p[3], p[4] or 0, p[5] or 0 end
			return "CENTER", nil, "CENTER", 0, 0
		end
		function f:SetAllPoints() self._allPoints = true end
		function f:ClearAllPoints() self._points = {} end
		function f:SetFrameStrata(s) self._strata = s end
		function f:SetFrameLevel(l) self._level = l end
		function f:GetFrameLevel() return self._level end
		function f:SetClampedToScreen() end
		function f:SetClampRectInsets() end
		function f:SetMovable() end
		function f:EnableMouse() end
		function f:EnableMouseWheel() end
		function f:RegisterForClicks() end
		function f:RegisterForDrag() end
		function f:StartMoving() self._onMouse = true end
		function f:StopMovingOrSizing() self._onMouse = false end
		function f:SetUserPlaced() end
		function f:Raise() -- (as in the game: over every other frame of its layer)
			for _, o in ipairs(frames) do
				if o ~= self and o._strata == self._strata and o._level >= self._level then self._level = o._level + 1 end
			end
		end
		function f:SetBackdrop(b) self._backdrop = b end
		function f:SetBackdropColor() end
		function f:SetBackdropBorderColor(cr, cg, cb, ca) self._bdColor = { cr, cg, cb, ca } end
		function f:SetHitRectInsets() end
		function f:SetEnabled(v) self._enabled = v and true or false end
		function f:IsEnabled() return self._enabled end
		function f:SetChecked(v) self._checked = v and true or false end
		function f:GetChecked() return self._checked end
		function f:SetCheckedTexture() end
		function f:SetNormalTexture() end
		function f:SetPushedTexture() end
		function f:SetHighlightTexture() end
		function f:SetText(t)
			self._text = tostring(t or "")
			if self._scripts.OnTextChanged then self._scripts.OnTextChanged(self) end
		end
		function f:GetText() return self._text end
		function f:SetFont(fn, sz, fl) self._font, self._fontSize, self._fontFlags = fn, sz, fl end
		function f:GetFont() return self._font or "Fonts\\FRIZQT__.TTF" end
		function f:SetTextColor() end
		function f:SetTextInsets() end
		function f:SetAutoFocus() end
		function f:ClearFocus() end
		function f:CreateTexture() return makeRegion() end
		function f:CreateMaskTexture() return makeRegion() end
		function f:CreateFontString() return makeRegion() end
		function f:SetScrollChild(ch) self._child = ch end
		function f:SetVerticalScroll(v) self._scrollY = v end
		function f:GetVerticalScroll() return self._scrollY end
		function f:GetVerticalScrollRange()
			local chH = self._child and self._child._h or 0
			return math.max(0, chH - self._h)
		end
		function f:RegisterCallback() end
		function f:SetVisibleExtentPercentage() end
		function f:SetPanExtentPercentage() end
		function f:SetScrollPercentage() end
		function f:SetMinMaxValues() end
		function f:SetValue(v) self._val = v end
		function f:SetStatusBarTexture() end
		function f:SetStatusBarColor() end
		function f:SetScript(ev, fn) self._scripts[ev] = fn end
		function f:GetScript(ev) return self._scripts[ev] end
		function f:HookScript(ev, fn)
			self._hooks[ev] = self._hooks[ev] or {}
			self._hooks[ev][#self._hooks[ev] + 1] = fn
		end
		function f:RegisterEvent(ev)
			if forever and ev == "COMBAT_LOG_EVENT_UNFILTERED" then
				state.forbiddenEventCalls = state.forbiddenEventCalls or {}
				state.forbiddenEventCalls[#state.forbiddenEventCalls + 1] = "RegisterEvent:" .. ev
			end
			eventListeners[ev] = eventListeners[ev] or {}
			for _, ex in ipairs(eventListeners[ev]) do if ex == self then return end end
			eventListeners[ev][#eventListeners[ev] + 1] = self
		end
		function f:RegisterUnitEvent(ev)
			self:RegisterEvent(ev)
		end
		function f:UnregisterEvent(ev)
			if forever and ev == "COMBAT_LOG_EVENT_UNFILTERED" then
				state.forbiddenEventCalls = state.forbiddenEventCalls or {}
				state.forbiddenEventCalls[#state.forbiddenEventCalls + 1] = "UnregisterEvent:" .. ev
			end
			local list = eventListeners[ev]
			if not list then return end
			for i = #list, 1, -1 do
				if list[i] == self then table.remove(list, i) end
			end
		end
		function f:AddDoubleLine(l, r) self._lines[#self._lines + 1] = tostring(l or "") .. " | " .. tostring(r or "") end
		function f:SetMultiLine() end
		function f:SetMaxLetters() end
		function f:SetFocus() self._focused = true end
		function f:HighlightText() self._highlighted = true end
		-- Tooltip methods
		function f:SetOwner(o) self._owner = o end
		function f:GetOwner() return self._owner end
		function f:ClearLines() self._lines = {}; self._wraps = {} end
		function f:AddLine(txt, _, _, _, wrap)
			local idx = #self._lines + 1
			self._lines[idx] = tostring(txt or "")
			self._wraps[idx] = wrap == true
		end
		function f:SetItemByID(id)
			self._itemID = id
			self:ClearLines()
			self:AddLine("Item #" .. tostring(id))
			if _G.ShoppingTooltip1 and not self.suppressAutomaticCompareItem then
				_G.ShoppingTooltip1:Show()
			end
			return true
		end
		function f:SetHyperlink(lk) self._link = lk; return true end
		function f:ShowCompareItem()
			if _G.ShoppingTooltip1 then _G.ShoppingTooltip1:Show() end
		end
		-- PlayerModel methods
		function f:ClearModel() self._creatureId = nil end
		function f:SetCreature(id)
			self._creatureId = id
			if self._scripts.OnModelLoaded then self._scripts.OnModelLoaded(self) end
		end
		function f:GetModelFileID() return self._creatureId and state.modelFileId or nil end
		function f:SetPortraitZoom(z) self._zoom = z end

		if opts.editMode then opts.editMode(f, tmpl) end
		if name then _G[name] = f end
		frames[#frames + 1] = f
		return f
	end

	-- Clear prior globals from any previous scenario
	local resetKeys = {
		"DungeonBookForeverDB", "DungeonBookForeverCharDB", "DungeonBookForeverAPI",
		"DungeonBookForeverFrame", "DungeonBookForeverTracker", "DungeonBookForeverPicker",
		"DungeonBookForeverQuestMenu", "DungeonBookForeverLootTooltip", "DungeonBookForeverTipPortrait",
		"DungeonBookForeverMinimapButton", "DungeonBookForeverRunFrame", "DungeonBookForeverRunDrawer", "DungeonBookForeverExposeFrame", "DungeonBookForeverBossLoot",
		"DungeonBookForeverRollMenu", "DungeonBookForeverLootMenu", "DungeonBookForeverMapPin", "DungeonBookForeverClassMenu", "DungeonBookForeverScanTooltip", "NavigatorForeverAPI", "QuestieLoader", "Questie", "TomTom",
		"PortalForeverDB", "SummonForeverDB", "C_LFGList", "GetLFGMode", "C_CurrencyInfo", "GetItemCount",
		"C_LootHistory", "C_CombatLog", "CombatLogGetCurrentEventInfo", "GetItemStats", "C_ChatInfo",
		"C_FriendList", "C_ReportSystem", "ReportFrame", "ReportInfo", "PlayerLocation", "Enum",
		"TooltipDataProcessor", "SetPortraitTextureFromCreatureDisplayID", "ResetInstances", "hooksecurefunc",
		"SLASH_DUNGEONBOOKFOREVER1", "SLASH_DUNGEONBOOKFOREVER2", "SLASH_DUNGEONBOOKFOREVERD1", "SLASH_DUNGEONBOOKFOREVERZ1",
		"SLASH_DUNGEON1", "SLASH_ZINDAN1", "EditModeManagerFrame", "EditModeSystemSettingsDialog", "EventRegistry",
		"EditModeMagnetismManager", "ForeverSnapFrames", "IsMouseButtonDown", "C_EditMode",
		"QuestMapFrame", "QuestMapFrame_OpenToQuestDetails", "QuestMapFrame_ShowQuestDetails", "ToggleWorldMap",
		"QuestLogFrame", "ShowUIPanel", "SelectQuestLogEntry", "QuestLog_UpdateQuestDetails", "PWui",
		"GetNumTalentTabs", "GetTalentTabInfo", "C_SpecializationInfo", "C_Traits", "C_ClassTalents",
	}
	for _, k in ipairs(resetKeys) do _G[k] = nil end

	_G.UIParent = makeFrame("Frame", "UIParent")
	_G.UIParent:SetSize(1920, 1080)
	_G.Minimap = makeFrame("Frame", "Minimap")
	_G.Minimap:SetSize(140, 140)
	_G.GameTooltip = makeFrame("GameTooltip", "GameTooltip")
	_G.ShoppingTooltip1 = makeFrame("GameTooltip", "ShoppingTooltip1")
	_G.ShoppingTooltip1:Hide()
	_G.ShoppingTooltip2 = makeFrame("GameTooltip", "ShoppingTooltip2")
	_G.ShoppingTooltip2:Hide()
	_G.GameTooltip.shoppingTooltips = { _G.ShoppingTooltip1, _G.ShoppingTooltip2 }
	_G.WorldMapFrame = makeFrame("Frame", "WorldMapFrame")
	_G.WorldMapFrame:Hide()
	_G.WorldMapFrame._canvas = makeFrame("Frame", nil, _G.WorldMapFrame)
	_G.WorldMapFrame._canvas:SetSize(1002, 668)
	function _G.WorldMapFrame:GetCanvas() return self._canvas end
	function _G.WorldMapFrame:SetMapID(id)
		if state.inCombat and isForever then error("ADDON_ACTION_BLOCKED: WorldMapFrame:SetMapID") end
		state.worldMapId = id
	end
	function _G.WorldMapFrame:GetMapID() return state.worldMapId end
	_G.ToggleWorldMap = function()
		if state.inCombat then error("ADDON_ACTION_BLOCKED: ToggleWorldMap") end
		_G.WorldMapFrame:SetShown(not _G.WorldMapFrame:IsShown())
		state.worldMapShown = _G.WorldMapFrame:IsShown()
	end
	_G.ShowUIPanel = function(f) f:Show() end
	if isForever then
		-- The game's quest page, on the world map
		_G.QuestMapFrame_ShowQuestDetails = function(qid) state.gameQuestPage = qid end
		_G.QuestMapFrame_OpenToQuestDetails = function(qid)
			_G.WorldMapFrame:Show()
			_G.QuestMapFrame_ShowQuestDetails(qid)
		end
	else
		_G.QuestLogFrame = makeFrame("Frame", "QuestLogFrame")
		_G.QuestLogFrame:Hide()
	end

	state.raidNotices = {}
	_G.RaidWarningFrame = {}
	_G.ChatTypeInfo = { RAID_WARNING = { r = 1, g = 0.3, b = 0 } }
	_G.RaidNotice_AddMessage = function(_, text) state.raidNotices[#state.raidNotices + 1] = text end
	_G.UISpecialFrames = {}
	_G.tinsert = table.insert
	_G.BackdropTemplateMixin = {}
	_G.SlashCmdList = {}
	_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) chatLog[#chatLog + 1] = msg end }
	_G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
	_G.CreateFrame = makeFrame
	_G.GetBuildInfo = function() return isForever and "1.60.1" or "1.15.9", "1", "Jan 1 2026", isForever and 16001 or 11509 end
	_G.GetLocale = function() return opts.locale or "enUS" end
	_G.UnitLevel = function() return state.playerLevel end
	_G.UnitFactionGroup = function() return opts.faction or "Horde" end
	_G.InCombatLockdown = function() return state.inCombat end
	_G.IsInInstance = function() return state.inInstance, state.instType end
	_G.GetInstanceInfo = function() return state.instName, state.instType, 1, "Normal", 5, 0, false, state.instId end
	_G.IsInGroup = function() return state.inGroup end
	_G.IsInRaid = function() return state.inRaid end
	_G.IsInGuild = function() return state.inGuild end
	_G.C_LFGList = {
		HasActiveEntryInfo = function() return state.lfgListed == true end,
		GetActiveEntryInfo = function()
			if not state.lfgListed then return nil end
			return { activityIDs = state.lfgActivities or {}, name = state.lfgTitle or "" }
		end,
		GetActivityInfoTable = function(id)
			return state.lfgActivityNames and state.lfgActivityNames[id] or nil
		end,
	}
	_G.GetLFGMode = function() return nil end
	_G.C_CurrencyInfo = {
		GetCurrencyInfo = function(id) return state.currencies and state.currencies[id] or nil end,
	}
	_G.GetItemCount = function(id) return (state.ownedItems and state.ownedItems[id]) or 0 end
	_G.GetTime = function() return state.nowMono end
	_G.time = function() return state.nowEpoch end
	_G.date = function() return "2026-12-22 01:30" end
	_G.GetMoney = function() return state.money end
	_G.UnitXP = function() return state.xp end
	_G.UnitXPMax = function() return state.maxXP end
	_G.GetSubZoneText = function() return state.subZone end
	_G.strsplit = function(sep, s)
		local out = {}
		for part in (tostring(s or "") .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = part end
		return unpack(out)
	end
	local function resolveUnit(u)
		if u == "player" then return { name = state.playerName, classFile = state.playerClass, guid = state.playerGUID, isPlayer = true, dead = false, isLeader = state.playerIsLeader == true } end
		if u == "target" then return state.target end
		local pIdx = type(u) == "string" and tonumber(u:match("^party(%d+)$"))
		if pIdx then return state.party[pIdx] end
		local rIdx = type(u) == "string" and tonumber(u:match("^raid(%d+)$"))
		if rIdx then return state.party[rIdx] end
		return nil
	end
	_G.UnitExists = function(u) return resolveUnit(u) ~= nil end
	_G.UnitName = function(u) local r = resolveUnit(u); return r and r.name or nil, r and r.realm or nil end
	_G.UnitClass = function(u) local r = resolveUnit(u); return r and r.classFile or nil, r and r.classFile or nil end
	_G.UnitGUID = function(u) local r = resolveUnit(u); return r and r.guid or nil end
	_G.UnitIsDead = function(u) local r = resolveUnit(u); return r and r.dead == true or false end
	_G.UnitIsPlayer = function(u) local r = resolveUnit(u); return r and r.isPlayer ~= false or false end
	_G.UnitIsGroupLeader = function(u) local r = resolveUnit(u); return r and r.isLeader == true or false end
	_G.GetNumGroupMembers = function() return state.inGroup and (#state.party + 1) or 0 end
	_G.GetLootRollItemInfo = function(rid)
		local ri = state.activeRollInfo[rid]
		if ri then return ri.icon, ri.name, 1, ri.quality end
	end
	_G.GetLootRollItemLink = function(rid)
		local ri = state.activeRollInfo[rid]
		return ri and ri.link or nil
	end
	_G.GetNumLootItems = function() return #state.lootSources end
	_G.GetLootSourceInfo = function(slot) return state.lootSources[slot] end
	_G.SetPortraitTextureFromCreatureDisplayID = function(tex, did)
		state.portraitCalls[#state.portraitCalls + 1] = { tex = tex, displayId = did }
		tex._portraitDisplayId = did
	end
	local resetHooks = {}
	_G.ResetInstances = function()
		for _, fn in ipairs(resetHooks) do fn() end
	end
	_G.hooksecurefunc = function(a, b, c)
		if type(a) == "string" and type(b) == "function" then
			if a == "ResetInstances" then resetHooks[#resetHooks + 1] = b end
		elseif type(a) == "table" and type(b) == "string" and type(c) == "function" then
			local orig = a[b]
			if type(orig) == "function" then
				a[b] = function(...)
					local r1, r2, r3 = orig(...)
					c(...)
					return r1, r2, r3
				end
			end
		end
	end
	_G.C_ChatInfo = {
		InChatMessagingLockdown = function() return state.chatLocked == true end,
		SendChatMessage = function(msg, ch, _, tgt)
			state.sentChats[#state.sentChats + 1] = { msg = msg, channel = ch, target = tgt }
		end,
	}
	_G.C_FriendList = {
		AddIgnore = function(nm) state.ignoredPlayers[#state.ignoredPlayers + 1] = nm end,
	}
	_G.Enum = { ReportType = { Chat = 1, InWorld = 2 }, TooltipDataType = { Unit = 2 } }
	_G.C_ReportSystem = {
		CanReportPlayer = function(loc) return loc ~= nil end,
	}
	_G.PlayerLocation = {
		CreateFromChatLineID = function(_, id) return { kind = "chat", id = id } end,
		CreateFromGUID = function(_, g) return { kind = "guid", guid = g } end,
		CreateFromUnit = function(_, u) return { kind = "unit", unit = u } end,
	}
	_G.ReportInfo = {
		CreateReportInfoFromType = function(_, t) return { reportType = t } end,
	}
	_G.ReportFrame = {
		InitiateReport = function(_, info, name, loc)
			if state.inCombat then error("ADDON_ACTION_BLOCKED: ReportFrame") end
			state.blizzReports[#state.blizzReports + 1] = { name = name, info = info, loc = loc }
		end,
	}
	_G.C_TooltipInfo = isForever and { GetHyperlink = function() return { lines = {} } end } or nil
	if isForever then
		_G.C_LootHistory = {
			GetAllEncounterInfos = function() return {} end,
			GetSortedDropsForEncounter = function() return {} end,
			GetSortedInfoForDrop = function(eid, lkey) return state.modernLootDrops[tostring(eid) .. ":" .. tostring(lkey)] end,
		}
		-- Forever 1.60.1 does NOT have C_CombatLog.GetCurrentEventInfo
		_G.C_CombatLog = { IsCombatLogRestricted = function() return true end }
	else
		_G.C_LootHistory = {
			GetNumItems = function() return #state.classicLootItems end,
			GetItem = function(idx)
				local it = state.classicLootItems[idx]
				if it then return it.rollID, it.link, #(it.players or {}), it.done end
			end,
			GetPlayerInfo = function(idx, pIdx)
				local it = state.classicLootItems[idx]
				local pl = it and it.players and it.players[pIdx]
				if pl then return pl.name, pl.classFile, pl.rollType, pl.roll, pl.isWinner, pl.isMe end
			end,
		}
		_G.C_CombatLog = {
			GetCurrentEventInfo = function()
				if state.combatLogEvent then return unpack(state.combatLogEvent) end
			end,
		}
	end
	_G.IsShiftKeyDown = function() return state.shift end
	_G.IsControlKeyDown = function() return state.ctrl end
	_G.IsModifiedClick = function(kind)
		if kind == "CHATLINK" or kind == "COMPAREITEMS" then return state.shift end
		if kind == "DRESSUP" then return state.ctrl end
		return false
	end
	_G.DressUpItemLink = function(lk) state.dressUpLinks[#state.dressUpLinks + 1] = lk end
	_G.GetMinimapShape = function() return state.minimapShape end
	_G.GetCursorPosition = function() return 240, 500 end
	_G.GetQuestGreenRange = function() return 12 end
	_G.ChatFrameUtil = {
		GetActiveWindow = function() return state.chatOpen and {} or nil end,
		InsertLink = function(lk) state.insertedLinks[#state.insertedLinks + 1] = lk; return true end,
		OpenChat = function(txt) state.openedChats[#state.openedChats + 1] = txt; return true end,
	}
	_G.GameFontNormal = makeRegion()
	_G.GameFontNormal:SetFont("Fonts\\CUSTOM_TR.TTF", 12, "")

	_G.C_Texture = {
		GetAtlasInfo = function(name)
			if not isForever then return nil end
			return { width = 32, height = 32 }
		end,
	}
	_G.C_Timer = {
		After = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn } end,
		NewTicker = function(interval, fn)
			local tk = { interval = interval, fn = fn, cancelled = false }
			function tk:Cancel() self.cancelled = true end
			state.activeTickers[#state.activeTickers + 1] = tk
			return tk
		end,
	}
	_G.CreateVector2D = function(x, y)
		local v = { x = x, y = y }
		function v:GetXY() return self.x, self.y end
		function v:SetXY(nx, ny) self.x, self.y = nx, ny end
		return v
	end
	_G.UiMapPoint = {
		CreateFromCoordinates = function(m, x, y) return { uiMapID = m, position = { x = x, y = y } } end,
	}
	local KALIMDOR_MAPS = {
		[1411] = true, [1412] = true, [1413] = true, [1438] = true, [1439] = true,
		[1440] = true, [1441] = true, [1442] = true, [1443] = true, [1444] = true,
		[1445] = true, [1446] = true, [1447] = true, [1448] = true, [1449] = true,
		[1450] = true, [1451] = true, [1452] = true, [1454] = true, [1456] = true,
		[1457] = true, [2482] = true, [2652] = true,
	}
	_G.C_Map = {
		GetMapInfo = function(id)
			local names = {
				[1412] = "Mulgore", [1413] = "The Barrens", [1418] = "Badlands", [1420] = "Tirisfal Glades",
				[1427] = "Searing Gorge", [1428] = "Burning Steppes", [1443] = "Desolace",
				[1445] = "Dustwallow Marsh", [1446] = "Tanaris", [1454] = "Orgrimmar",
				[1456] = "Thunder Bluff", [1458] = "Undercity",
			}
			return { name = names[id] or ("Zone " .. tostring(id)), parentMapID = KALIMDOR_MAPS[id] and 1414 or 1415 }
		end,
		GetBestMapForUnit = function() return state.playerMap end,
		GetPlayerMapPosition = function(mid)
			if mid ~= state.playerMap then return nil end
			return { GetXY = function() return state.px, state.py end }
		end,
		GetWorldPosFromMapPos = function(mid, vec)
			if type(mid) ~= "number" or type(vec) ~= "table" then return nil end
			local cont = KALIMDOR_MAPS[mid] and 1 or 0
			local vx = vec.GetXY and select(1, vec:GetXY()) or vec.x
			local vy = vec.GetXY and select(2, vec:GetXY()) or vec.y
			if type(vx) ~= "number" or type(vy) ~= "number" then return nil end
			-- Deterministic continent-space coordinates matching Blizzard's { x, y } world position table
			return cont, { x = (mid - 1400) * 100 + vx * 1000, y = (mid - 1400) * -50 + vy * 1000 }
		end,
		GetMapWorldSize = function() return 3000, 2000 end,
		SetUserWaypoint = function(pt) state.blizzWaypoints[#state.blizzWaypoints + 1] = pt end,
		HasUserWaypoint = function() return #state.blizzWaypoints > 0 end,
		ClearUserWaypoint = function() state.blizzWaypoints = {} end,
		-- Classic Era has none. The game's own code answers it, at once: it shows the map and switches it.
		OpenWorldMap = isForever and function(mid)
			if state.inCombat then error("ADDON_ACTION_BLOCKED: OpenWorldMap") end
			state.gameRuns = (state.gameRuns or 0) + 1
			state.worldMapShown = true
			_G.WorldMapFrame:Show()
			if mid then _G.WorldMapFrame:SetMapID(mid) end
			state.gameRuns = state.gameRuns - 1
		end or nil,
	}
	_G.C_SuperTrack = {
		SetSuperTrackedUserWaypoint = function() end,
		GetSuperTrackedQuestID = function() return state.superTrackedQuest end,
		SetSuperTrackedQuestID = function(id) state.superTrackedQuest = id end,
	}
	_G.C_Item = {
		GetItemInfo = function(id)
			local key = tonumber(id) or (type(id) == "string" and tonumber(id:match("item:(%d+)")))
			local r = key and state.itemCache[key] or nil
			if r then return unpack(r) end
			return nil
		end,
		GetItemIconByID = function(id) return state.itemCache[id] and state.itemCache[id][10] or 134400 end,
		RequestLoadItemDataByID = function(id) state.requestedItems[id] = (state.requestedItems[id] or 0) + 1 end,
		GetItemStats = isForever and function(link)
			local key = type(link) == "string" and tonumber(link:match("item:(%d+)")) or link
			return state.itemStats[key]
		end or nil,
	}
	if not isForever then
		_G.GetItemStats = function(link)
			local key = type(link) == "string" and tonumber(link:match("item:(%d+)")) or link
			return state.itemStats[key]
		end
	end
	_G.C_QuestLog = {
		IsOnQuest = function(qid) return state.questLog[qid] ~= nil end,
		IsQuestFlaggedCompleted = function(qid) return state.completedQuests[qid] == true end,
		IsComplete = function(qid) return state.questLog[qid] and state.questLog[qid].complete == true or false end,
		GetTitleForQuestID = function(qid) return state.questLog[qid] and state.questLog[qid].title or nil end,
		GetLogIndexForQuestID = function(qid) return state.questLog[qid] and state.questLog[qid].idx or nil end,
		IsPushableQuest = isForever and function(qid) return state.questLog[qid] and state.questLog[qid].pushable == true or false end or nil,
		SetSelectedQuest = isForever and function(qid) state.selectedQuest = qid end or nil,
		GetSelectedQuest = isForever and function() return state.selectedQuest end or nil,
		SetAbandonQuest = isForever and function() state.abandonMarked = state.selectedQuest end or nil,
		GetNumQuestLogEntries = function()
			local n = 0; for _ in pairs(state.questLog) do n = n + 1 end; return n
		end,
		GetInfo = function(i)
			for qid, q in pairs(state.questLog) do
				if q.idx == i then return { questID = qid, title = q.title, level = q.level, isHeader = false } end
			end
			return nil
		end,
		GetQuestObjectives = function(qid)
			local q = state.questLog[qid]
			return q and q.objectives or {}
		end,
	}
	if not isForever then
		-- Classic Era globals
		_G.GetQuestLogIndexByID = function(qid) return state.questLog[qid] and state.questLog[qid].idx or nil end
		_G.SelectQuestLogEntry = function(idx) state.selectedLogIdx = idx end
		_G.GetQuestLogSelection = function() return state.selectedLogIdx or 1 end
		_G.GetQuestLogPushable = function()
			for _, q in pairs(state.questLog) do
				if q.idx == state.selectedLogIdx then return q.pushable and 1 or nil end
			end
			return nil
		end
		_G.SetAbandonQuest = function() state.abandonMarked = state.selectedLogIdx end
		_G.GetAbandonQuestName = function() return "Classic Quest" end
	end
	_G.QuestLogPushQuest = function() state.pushedQuests[#state.pushedQuests + 1] = isForever and state.selectedQuest or state.selectedLogIdx end
	_G.StaticPopupDialogs = {}
	_G.StaticPopup_Show = function(which, arg1, _, data)
		if which == "DUNGEONBOOKFOREVER_CONFIRM" then
			state.confirms[#state.confirms + 1] = { text = arg1, accept = function() _G.StaticPopupDialogs[which].OnAccept({}, data) end }
			return
		end
		state.abandonedPopups[#state.abandonedPopups + 1] = { which = which, name = arg1 }
	end
	_G.StaticPopup_Hide = function() end
	_G.GameTooltip_ShowCompareItem = function(tip) tip:ShowCompareItem() end
	_G.GetQuestLink = function(qid) return "|cffffff00|Hquest:" .. tostring(qid) .. ":55|h[Quest " .. tostring(qid) .. "]|h|r" end

	if opts.withTomTom then
		_G.TomTom = {
			AddWaypoint = function(_, m, x, y, o) state.tomtomWaypoints[#state.tomtomWaypoints + 1] = { mapID = m, nx = x, ny = y, title = o.title } end,
		}
	end

	local finishQuestieInit = nil
	if opts.withQuestie or opts.delayedQuestie then
		local DS = {
			AVAILABLE = 1, COMPLETED = 2, QUEST_LOG = 3, NO_PREQUESTSINGLE = 4,
			NO_PREQUESTGROUP = 5, LEVEL_TOO_LOW = 6, MISSING_REPUTATION = 7,
			WRONG_RACE = 8, WRONG_CLASS = 9, PARENT_ACTIVE = 10, PARENT_INACTIVE = 11,
			NEXTQUESTINCHAIN_ACTIVE_OR_COMPLETED = 12, EXCLUSIVE_COMPLETED = 13,
			BREADCRUMB_FOLLOWUP = 14, ENABLING_QUEST_MISSING = 15, BREADCRUMB_ACTIVE = 16,
		}
		local quests = {
			[4001] = { name = "BRD Outdoor Quest", questLevel = 55, startedBy = { { 9001 } }, finishedBy = { { 9001 } }, objectivesText = { "Slay Emperor Dagran Thaurissan." } },
			[4002] = { name = "BRD Pre-Quest", questLevel = 54, startedBy = { { 9002 } }, finishedBy = { { 9002 } }, nextQuestInChain = 4003, objectivesText = { "Speak to Warlord Goretooth." } },
			[4003] = { name = "BRD Chain Finale", questLevel = 56, startedBy = { { 9002 } }, finishedBy = { { 9002 } }, preQuestSingle = { 4002 }, objectivesText = { "Enter Blackrock Depths." } },
			[3802] = { name = "Dark Iron Legacy", questLevel = 52, startedBy = { { 9003 } }, finishedBy = { { 9003 } }, objectivesText = { "Recover Ironfel." } },
		}
		if opts.oneChainName then quests[4002].name = quests[4003].name end -- as in Hidden Enemies
		local npcs = {
			[9001] = { name = "Commander Gor'shak", spawns = { [46] = { { 34.8, 85.3 } } }, friendlyToFaction = "H" },
			[9002] = { name = "Warlord Goretooth", spawns = { [3] = { { 5.8, 47.5 } } }, friendlyToFaction = "H" },
			[9003] = { name = "Franclorn Forgewright", spawns = { [46] = { { 29.0, 28.9 } } }, friendlyToFaction = "AH" },
		}
		if opts.lordaeronChains then -- two chains that begin outside the dungeon's own quests
			quests[356] = { name = "Rear Guard Patrol", questLevel = 11, startedBy = { { 1495 } }, finishedBy = { { 1495 } } }
			quests[99156] = { name = "Rear Guard Patrol", questLevel = 13, startedBy = { { 1495 } }, finishedBy = { { 1495 } }, preQuestSingle = { 356 } }
			quests[447] = { name = "A Recipe For Death", questLevel = 12, startedBy = { { 1937 } }, finishedBy = { { 1937 } } }
			quests[451] = { name = "A Recipe For Death", questLevel = 18, startedBy = { { 1937 } }, finishedBy = { { 1937 } }, preQuestSingle = { 447 } }
			npcs[1495] = { name = "Deathguard Linnea", spawns = { [85] = { { 65.5, 60.2 } } }, friendlyToFaction = "H" }
			npcs[1937] = { name = "Apothecary Renferrel", spawns = { [130] = { { 42.8, 40.9 } } }, friendlyToFaction = "H" }
		end
		local pointers = {}
		for id in pairs(quests) do pointers[id] = true end
		local QDB = {
			DoableStates = DS,
			QuestPointers = pointers,
			QueryQuestSingle = function(id, f) return quests[id] and quests[id][f] or nil end,
			QueryNPCSingle = function(id, f) return npcs[id] and npcs[id][f] or nil end,
			QueryObjectSingle = function() return nil end,
			QueryItemSingle = function() return nil end,
			IsDoableVerbose = function(id)
				if state.completedQuests[id] then return false, "", DS.COMPLETED end
				if state.questLog[id] then return false, "", DS.QUEST_LOG end
				local pre = quests[id] and quests[id].preQuestSingle
				if pre and not state.completedQuests[pre[1]] then return false, "", DS.NO_PREQUESTSINGLE end
				return true, "", DS.AVAILABLE
			end,
		}
		local ZDB = {
			GetDungeons = function()
				return { [1584] = { "Blackrock Depths", {}, 46, { { 46, 34.8, 85.3 } } } }
			end,
			GetUiMapIdByAreaId = function(_, aid)
				local m = { [46] = 1428, [3] = 1418, [51] = 1427, [85] = 1420, [130] = 1421 }
				return m[aid]
			end,
			GetAreaIdByUiMapId = function(_, mid)
				local m = { [1428] = 46, [1418] = 3, [1427] = 51, [1420] = 85, [1421] = 130 }
				return m[mid]
			end,
			GetDungeonLocation = function(_, aid)
				if aid == 1584 then return { { 51, 34.8, 85.3 } } end
				return nil
			end,
			instanceIdToAreaId = { [230] = 1584 },
		}
		local readyZoneMap = { [1584] = { [4001] = true, [4003] = true } }
		local QJ = {
			zoneMap = (not opts.delayedQuestie) and readyZoneMap or nil,
		}
		local readyCallbacks = {}
		_G.Questie = {
			API = {
				isReady = not opts.delayedQuestie,
				RegisterOnReady = function(cb)
					if _G.Questie.API.isReady then cb()
					else readyCallbacks[#readyCallbacks + 1] = cb end
				end,
			},
		}
		finishQuestieInit = function()
			QJ.zoneMap = readyZoneMap
			_G.Questie.API.isReady = true
			for _, cb in ipairs(readyCallbacks) do cb() end
			readyCallbacks = {}
		end
		_G.QuestieLoader = {
			ImportModule = function(_, name)
				if name == "QuestieDB" then return QDB end
				if name == "ZoneDB" then return ZDB end
				if name == "QuestieJourney" then return QJ end
				return {}
			end,
		}
	end

	local navCalls = { waypoints = {}, details = {}, toggles = {}, focus = {} }
	if opts.withNavigator then
		_G.NavigatorForeverAPI = {
			version = "0.6.4",
			getLang = function() return opts.navLang or "tr" end,
			isRealLetters = function() return false end,
			setWaypoint = function(m, x, y, lbl)
				local t = { mapID = m, nx = x, ny = y, label = lbl }
				navCalls.waypoints[#navCalls.waypoints + 1] = t
				navCalls.activeTarget = t
				return true
			end,
			clearWaypoint = function() navCalls.activeTarget = nil end,
			getActiveTarget = function() return navCalls.activeTarget end,
			getArrivedAt = function() return nil end,
			showMap = function(m) state.worldMapId = m; return true end,
			showMapAtQuest = function(m) state.worldMapId = m; return true end,
			openQuestDetails = function(qid, mid, st, jump)
				navCalls.details[#navCalls.details + 1] = { qid = qid, mapID = mid, status = st, jump = jump }
				return not opts.navRefuses
			end,
			toggleQuestFocus = function(qid)
				navCalls.focus[#navCalls.focus + 1] = qid
				navCalls.focusedId = (navCalls.focusedId == qid) and nil or qid
				return navCalls.focusedId ~= nil
			end,
			getFocusedQuestID = function() return navCalls.focusedId end,
			onDungeonBookToggle = function(shown) navCalls.toggles[#navCalls.toggles + 1] = shown end,
		}
	end

	if opts.editGame then opts.editGame(state) end
	if opts.db then _G.DungeonBookForeverDB = opts.db end
	if opts.pwui then _G.PWui = opts.pwui end -- (OptionalDeps: PWui is there before our files load)
	local ns = {}
	for _, f in ipairs(FILES) do
		-- without Edit Mode the library stops at its first line that needs it, as in the game
		if opts.editGame or not f:find("^libs/") or f:find("namespaced") then
			chunks[f] = chunks[f] or assert(loadfile(DIR .. "/" .. f)) -- parsed once, run anew in every scenario
			chunks[f](ADDON, ns)
		end
	end

	local function fire(ev, ...)
		for _, f in ipairs(eventListeners[ev] or {}) do
			local h = f:GetScript("OnEvent")
			if h then h(f, ev, ...) end
		end
	end
	local function flushTimers()
		local copy = timers
		timers = {}
		for _, t in ipairs(copy) do t.fn() end
	end

	local function advance(sec)
		state.nowMono = state.nowMono + sec
		state.nowEpoch = state.nowEpoch + sec
	end
	local function tickActiveTickers()
		local ran = 0
		for _, tk in ipairs(state.activeTickers) do
			if not tk.cancelled then
				tk.fn(tk)
				ran = ran + 1
			end
		end
		return ran
	end
	local function activeTickerCount()
		local n = 0
		for _, tk in ipairs(state.activeTickers) do
			if not tk.cancelled then n = n + 1 end
		end
		return n
	end

	fire("PLAYER_LOGIN")
	return {
		ns = ns, state = state, frames = frames, chatLog = chatLog, navCalls = navCalls,
		fire = fire, flushTimers = flushTimers, advance = advance,
		tickActiveTickers = tickActiveTickers, activeTickerCount = activeTickerCount,
		eventListeners = eventListeners, finishQuestieInit = finishQuestieInit,
	}
end

-- ============================================================================
-- Scenario 1: Standalone WoW Forever (NO Questie, NO NavigatorForever)
do
	local env = makeEnv({ forever = true, level = 60 })
	local ns = env.ns
	local list = ns.Core.getDungeonBookList()
	eq(#list, 31, "Standalone Forever lists 31 active dungeons/raids (6 unreleased classic raids hidden)")
	for _, d in ipairs(list) do
		ok(not ns.FOREVER_INACTIVE_RAIDS[d.key], "Unreleased Forever raid hidden: " .. tostring(d.key))
	end

	-- Open via /dbf slash command -> opens Cards Gallery defaulted to Dungeons (not All)
	SlashCmdList["DUNGEONBOOKFOREVER"]("")
	local g = _G.DungeonBookForeverFrame
	ok(g and g:IsShown(), "Dungeon Book opens on /dbf")
	ok(g._galleryPane:IsShown() and not g._rightPane:IsShown(), "Opens in Visual Cards Gallery")
	ok(g._tabs.dungeon._active and not g._tabs.all._active, "Defaults to Dungeons orb selected (not All)")

	-- Check show-low-level hides low dungeons at Lv 60, then toggles all 28 dungeons visible
	local visCards = 0
	for _, c in ipairs(g._cards) do if c:IsShown() then visCards = visCards + 1 end end
	ok(visCards > 0 and visCards < 28, "Low-level dungeons filtered by default at Lv 60")
	g._showLowChk:SetChecked(true)
	g._showLowChk:GetScript("OnClick")(g._showLowChk)
	visCards = 0
	for _, c in ipairs(g._cards) do if c:IsShown() then visCards = visCards + 1 end end
	eq(visCards, 28, "Show low-level reveals all 28 Dungeons")

	-- Raids orb on WoW Forever shows ONLY the 3 currently active raids (Onyxia, Barrow Deeps, Hyjal Summit)
	g._tabs.raid:GetScript("OnClick")(g._tabs.raid)
	visCards = 0
	for _, c in ipairs(g._cards) do if c:IsShown() then visCards = visCards + 1 end end
	eq(visCards, 3, "WoW Forever Raids tab shows only the 3 active raids")

	-- All orb shows all 31 active instances
	g._tabs.all:GetScript("OnClick")(g._tabs.all)
	visCards = 0
	for _, c in ipairs(g._cards) do if c:IsShown() then visCards = visCards + 1 end end
	eq(visCards, 31, "All orb reveals all 31 active Forever dungeons and raids")

	-- Favourite star toggle + Favourites orb filter
	g._cards[1]._favBtn:GetScript("OnClick")(g._cards[1]._favBtn)
	ok(ns.db.dungeonFavs[g._cards[1]._key] == true, "Favourite saved in DB")
	g._tabs.fav:GetScript("OnClick")(g._tabs.fav)
	visCards = 0
	for _, c in ipairs(g._cards) do if c:IsShown() then visCards = visCards + 1 end end
	eq(visCards, 1, "Favourites orb filters to 1 starred dungeon")

	-- Open Blackrock Depths via /dbf brd -> opens straight to Detail View + built-in Quests (even without Questie!)
	SlashCmdList["DUNGEONBOOKFOREVER"]("brd")
	ok(not g._galleryPane:IsShown() and g._rightPane:IsShown(), "/dbf brd opens Detail View directly")
	eq(g._selectedKey, "blackrockdepths", "Resolved alias 'brd' -> blackrockdepths")
	eq(g._activeTab, "quests", "Standalone BRD opens on Quests tab using built-in MIT quest catalog")
	ok(g._sum ~= nil and #(g._sum.quests or {}) >= 10, "Standalone BRD loads built-in dungeon quests")
	ok(g._trackBtn:IsEnabled() and g._tourBtn:IsEnabled(), "Track & Tour enabled standalone when built-in quests exist")

	-- Switch to Bosses & Loot tab to inspect bosses, portraits, and private compare-guarded loot tooltip
	g._modeTabs.loot:GetScript("OnClick")(g._modeTabs.loot)
	eq(g._activeTab, "loot", "Switched to Bosses & Loot tab")

	-- Verify boss rows use 2D emblems (zero PlayerModel inside scroll rows) & hover loads single top-level TipPortrait
	local bossRow, itemRow
	for _, r in ipairs(g._rightRows) do
		if r:IsShown() and r._item then
			if not bossRow and r._item.kind == "lootBoss" and r._item.npcId then bossRow = r end
			if not itemRow and r._item.kind == "lootItem" then itemRow = r end
		end
	end
	ok(bossRow ~= nil, "Found a boss row with npcId")
	ok(bossRow._bossPic and bossRow._bossPic:IsShown(), "Boss row uses crash-safe 2D framed emblem")
	ok(bossRow._bossPic._model == nil, "Zero per-row PlayerModel inside scroll rows")
	bossRow:GetScript("OnEnter")(bossRow)
	local tp = _G.DungeonBookForeverTipPortrait
	ok(tp and tp:IsShown() and tp:GetAlpha() == 1 and tp._model._creatureId == bossRow._item.npcId, "Single top-level TipPortrait loads boss 3D model on hover")
	bossRow:GetScript("OnLeave")(bossRow)
	ok(not tp:IsShown(), "TipPortrait hides on OnLeave")

	-- Private Loot Tooltip: suppresses auto-compare on hover, Shift+Click toggles compare, Ctrl+Click previews
	ok(itemRow ~= nil, "Found a loot item row")
	itemRow:GetScript("OnEnter")(itemRow)
	local ltip = _G.DungeonBookForeverLootTooltip
	ok(ltip and ltip:IsShown(), "Private Loot Tooltip opens on hover")
	ok(not _G.ShoppingTooltip1:IsShown(), "Auto-compare suppressed on hover")
	env.state.shift = true
	itemRow:GetScript("OnClick")(itemRow, "LeftButton")
	ok(_G.ShoppingTooltip1:IsShown(), "Shift+Click opens compare tooltip")
	itemRow:GetScript("OnClick")(itemRow, "LeftButton")
	ok(not _G.ShoppingTooltip1:IsShown(), "Second Shift+Click hides compare tooltip")
	env.state.shift = false
	env.state.ctrl = true
	itemRow:GetScript("OnClick")(itemRow, "LeftButton")
	eq(#env.state.dressUpLinks, 1, "Ctrl+Click previews item in Dressing Room")
	env.state.ctrl = false

	-- Standalone Entrance Pin drops Blizzard C_Map.SetUserWaypoint, renders custom Dungeon icon + title map pin, AND opens World Map
	env.state.worldMapShown = false
	_G.WorldMapFrame:Hide()
	g._entranceBtn:GetScript("OnClick")(g._entranceBtn)
	eq(#env.state.blizzWaypoints, 1, "Entrance sets Blizzard user waypoint when standalone")
	eq(env.state.blizzWaypoints[1].uiMapID, 1427, "BRD entrance is in Searing Gorge (1427)")
	ok(env.state.worldMapShown and env.state.worldMapId == 1427, "Standalone Entrance Pin opens World Map directly on Searing Gorge (1427)")
	local mpin = _G.DungeonBookForeverMapPin
	ok(mpin and mpin:IsShown() and mpin._kind == "dungeon", "Standalone Entrance Pin shows native Dungeon icon overlay pin on World Map")
	mpin:GetScript("OnEnter")(mpin)
	local hasBrdTip = false
	for _, ln in ipairs(_G.GameTooltip._lines or {}) do
		if ln:find("Blackrock Depths", 1, true) then hasBrdTip = true; break end
	end
	ok(hasBrdTip, "Custom World Map pin tooltip displays dungeon title")
	mpin:GetScript("OnLeave")(mpin)
	mpin:GetScript("OnClick")(mpin, "RightButton")
	ok(not mpin:IsShown() and #env.state.blizzWaypoints == 0, "Right-clicking custom World Map pin clears both overlay pin and Blizzard pin")
	ok(not g:IsShown(), "Dungeon Book closes cleanly when revealing the World Map")
	g:Show()

	-- GET_ITEM_INFO_RECEIVED filtering & coalescing (drain any progressive quest-badge batch timers first)
	env.flushTimers()
	local redraws = 0
	local origUpdate = ns.UI.updateDungeonGuide
	ns.UI.updateDungeonGuide = function(...) redraws = redraws + 1; return origUpdate(...) end
	env.fire("GET_ITEM_INFO_RECEIVED", 999999, true) -- unrequested item -> ignored
	env.flushTimers()
	eq(redraws, 0, "Ignores unrequested GET_ITEM_INFO_RECEIVED")
	local reqId = next(env.state.requestedItems)
	ok(reqId ~= nil, "Uncached loot item was requested once")
	env.fire("GET_ITEM_INFO_RECEIVED", reqId, true)
	env.fire("GET_ITEM_INFO_RECEIVED", reqId, true)
	env.fire("GET_ITEM_INFO_RECEIVED", reqId, true)
	env.flushTimers()
	eq(redraws, 1, "Burst GET_ITEM_INFO_RECEIVED coalesces into 1 redraw")
	ns.UI.updateDungeonGuide = origUpdate

	-- Multi-wing tabs (Scarlet Monastery -> Bosses & Loot tab)
	SlashCmdList["DUNGEONBOOKFOREVER"]("sm")
	eq(g._selectedKey, "scarletmonastery", "Alias 'sm' resolves Scarlet Monastery")
	g._modeTabs.loot:GetScript("OnClick")(g._modeTabs.loot)
	ok(g._wingBtns[2] and g._wingBtns[2]:IsShown(), "Multi-wing selector tabs shown for Scarlet Monastery")

	-- Dungeon with truly 0 quests (Barrow Deeps) still auto-switches to Bosses & Loot
	SlashCmdList["DUNGEONBOOKFOREVER"]("barrow")
	eq(g._selectedKey, "barrowdeeps", "Alias 'barrow' resolves Barrow Deeps")
	eq(g._activeTab, "loot", "Zero-quest raid auto-switches to Bosses & Loot")

	-- Verify parseLootString handles all 5/6/7-field formats & trailing-digit item names cleanly
	local parsedOut = {}
	ns.Core.parseLootString("100|2|10|Misc|Potion 2;272996|3|18|Main Hand|Trogg Scepter|1;14145|2|18|Main Hand|Cursed Felblade||3/8;272999|2|18|Ranged|Barbaric Crossbow|1|2/13", parsedOut)
	eq(#parsedOut, 4, "parseLootString parses all 4 tuple variants")
	eq(parsedOut[1][5], "Potion 2", "5-field item with trailing digit keeps full name")
	ok(parsedOut[1][6] == nil and parsedOut[1][7] == nil, "5-field item has nil fo and nil rate")
	ok(parsedOut[2][6] == 1 and parsedOut[2][7] == nil, "6-field Forever-only item has fo=1 and nil rate")
	ok(parsedOut[3][6] == nil and parsedOut[3][7] == "3/8", "7-field classic item keeps its recorded drops 3/8")
	ok(parsedOut[4][6] == 1 and parsedOut[4][7] == "2/13", "7-field Forever-only item parses fo=1 and 2/13")

	-- Verify Ragefire Chasm recorded drops show as counts in the tooltip, never as a percentage
	SlashCmdList["DUNGEONBOOKFOREVER"]("rfc")
	g._modeTabs.loot:GetScript("OnClick")(g._modeTabs.loot)
	local felRow = nil
	for _, r in ipairs(g._rightRows) do
		if r:IsShown() and r._item and r._item.itemID == 14145 then felRow = r; break end
	end
	ok(felRow ~= nil, "Found Cursed Felblade (14145) in RFC Bosses & Loot")
	ok(felRow._right:GetText():find("%", 1, true) == nil, "The loot row shows no percentage")
	felRow:GetScript("OnEnter")(felRow)
	local foundRateLine = false
	for _, ln in ipairs(_G.DungeonBookForeverLootTooltip._lines or {}) do
		if ln:find("Dropped in %d+ of %d+ recorded lootings") then foundRateLine = true; break end
	end
	ok(foundRateLine, "The loot tooltip says in how many recorded lootings the item dropped")
	felRow:GetScript("OnLeave")(felRow)

	-- Minimap button round & square + Shift+Click hide + /dbf icon restore
	local mb = _G.DungeonBookForeverMinimapButton
	ok(mb and mb:IsShown(), "Minimap button shown by default")
	env.state.shift = true
	mb:GetScript("OnClick")(mb, "LeftButton")
	env.state.shift = false
	ok(not mb:IsShown(), "Shift+Left-click hides minimap button")
	SlashCmdList["DUNGEONBOOKFOREVER"]("icon")
	ok(mb:IsShown(), "/dbf icon restores minimap button")
	env.state.minimapShape = "SQUARE"
	ns.UI.updateMinimapButton()
	ok(mb:IsShown(), "Square minimap clamp succeeds")
end

-- ============================================================================
-- Scenario 2: Classic Era (1.15.9) + Questie + Share/Abandon Classic Era fallbacks + TomTom
do
	local env = makeEnv({
		forever = false, level = 55, withQuestie = true, withTomTom = true,
		questLog = { [4001] = { idx = 1, title = "BRD Outdoor Quest", level = 55, pushable = true, complete = false } },
	})
	local ns = env.ns
	local list = ns.Core.getDungeonBookList()
	eq(#list, 26, "Classic Era lists strictly 26 non-Forever dungeons/raids")
	for _, d in ipairs(list) do
		ok(d.key ~= "kroldokstronghold" and d.key ~= "hyjalsummit", "Classic Era hides Forever-only dungeon: " .. d.key)
	end

	-- Open BRD -> Quests tab shows active quest + chain quest + Dark Iron Legacy [Key] with distinct status badges & left rails
	_G.DungeonBookForeverAPI.open("blackrockdepths")
	local g = _G.DungeonBookForeverFrame
	eq(g._activeTab, "quests", "With Questie, BRD opens on Quests tab")
	local activeRow
	for _, r in ipairs(g._rightRows) do
		if r:IsShown() and r._item and r._item.quest and r._item.quest.id == 4001 then activeRow = r; break end
	end
	ok(activeRow ~= nil, "Active BRD quest rendered")
	eq(activeRow._right:GetText(), "", "A quest in the log has no badge")
	ok(not activeRow._secAccent:IsShown(), "... and no coloured rail")

	-- Right-click opens DungeonBookForeverQuestMenu clamped inside book, with Classic Era Share & Abandon
	activeRow:GetScript("OnClick")(activeRow, "RightButton")
	local qm = _G.DungeonBookForeverQuestMenu
	ok(qm and qm:IsShown(), "Right-click opens Quest Action Menu")
	local shareBtn, abandonBtn
	for _, rb in ipairs(qm._rows) do
		if rb:IsShown() and rb._key == "share" then shareBtn = rb end
		if rb:IsShown() and rb._key == "abandon" then abandonBtn = rb end
	end
	ok(shareBtn ~= nil and abandonBtn ~= nil, "Classic Era Share & Abandon entries present")
	shareBtn:GetScript("OnClick")(shareBtn)
	eq(#env.state.pushedQuests, 1, "Classic Era Share pushes via withQuestSelected")
	activeRow:GetScript("OnClick")(activeRow, "RightButton")
	abandonBtn:GetScript("OnClick")(abandonBtn)
	eq(#env.state.abandonedPopups, 1, "Classic Era Abandon opens confirmation popup")

	-- TomTom waypoint fallback
	g._entranceBtn:GetScript("OnClick")(g._entranceBtn)
	eq(#env.state.tomtomWaypoints, 1, "Falls back to TomTom when NavigatorForever is absent")

	-- Track on Screen + Picker + Per-character SavedVariable
	g._trackBtn:GetScript("OnClick")(g._trackBtn)
	local trk = _G.DungeonBookForeverTracker
	ok(trk and trk:IsShown(), "Compact Tracker opens on Track on Screen")
	eq(DungeonBookForeverCharDB.trackedDungeon, "blackrockdepths", "Tracked dungeon saved per character")
	_G.DungeonBookForeverAPI.open("blackrockdepths") -- (the way to the entrance closed it)
	trk._pickBtn:GetScript("OnClick")(trk._pickBtn)
	local pk = _G.DungeonBookForeverPicker
	ok(pk and pk:IsShown(), "Dungeon Picker opens from tracker title")
	ok(g:IsShown() and pk._strata == g._strata and pk._level > g._level, "... in front of the open book")
	env.fire("GLOBAL_MOUSE_DOWN")
	ok(not pk:IsShown(), "Dungeon Picker closes on click outside")
end

-- ============================================================================
-- Scenario 3: Companion Integration with NavigatorForeverAPI + Combat Safety
do
	local env = makeEnv({
		forever = true, level = 55, withQuestie = true, withNavigator = true, navLang = "tr",
		questLog = { [4001] = { idx = 1, title = "BRD Outdoor Quest", level = 55, pushable = true, complete = false } },
	})
	local ns = env.ns
	eq(ns.lang, "tr", "Inherits Turkish language from NavigatorForeverAPI on fresh install")

	-- Open via DungeonBookForeverAPI -> notifies NavigatorForeverAPI.onDungeonBookToggle(true)
	ok(_G.DungeonBookForeverAPI.open("brd"), "API.open resolves query")
	eq(env.navCalls.toggles[1], true, "Notifies NavigatorForever when Dungeon Book opens")
	ok(_G.DungeonBookForeverAPI.isShown(), "API.isShown() true while open")

	-- Entrance button routes through NavigatorForeverAPI.setWaypoint (3D Arrow!) and keeps standalone overlay pin hidden
	local g = _G.DungeonBookForeverFrame
	g._entranceBtn:GetScript("OnClick")(g._entranceBtn)
	eq(#env.navCalls.waypoints, 1, "Delegates waypoint to NavigatorForeverAPI.setWaypoint")
	eq(env.navCalls.waypoints[1].mapID, 1427, "Correct entrance map passed to NavigatorForever")
	ok(not (_G.DungeonBookForeverMapPin and _G.DungeonBookForeverMapPin:IsShown()), "Standalone overlay map pin stays hidden when NavigatorForever is installed")

	-- Right-click quest -> Show on Map & Details delegates to NavigatorForeverAPI.openQuestDetails
	local availRow
	for _, r in ipairs(g._rightRows) do
		if r:IsShown() and r._item and r._item.quest and r._item.quest.id == 3802 then availRow = r; break end
	end
	ok(availRow ~= nil, "Found Dark Iron Legacy [Key] quest")
	availRow:GetScript("OnClick")(availRow, "RightButton")
	local qm = _G.DungeonBookForeverQuestMenu
	local detBtn
	for _, rb in ipairs(qm._rows) do if rb:IsShown() and rb._key == "details" then detBtn = rb; break end end
	ok(detBtn ~= nil, "Details button present in context menu")
	detBtn:GetScript("OnClick")(detBtn)
	eq(#env.navCalls.details, 1, "Delegates quest details to NavigatorForeverAPI.openQuestDetails")
	eq(env.navCalls.details[1].qid, 3802, "Passes exact quest ID to NavigatorForever")
	eq(env.navCalls.toggles[#env.navCalls.toggles], false, "Notifies NavigatorForever when Dungeon Book hides")

	-- Combat safety: trying to open map in combat never throws ADDON_ACTION_BLOCKED
	env.state.inCombat = true
	local okCombat = pcall(ns.Core.openQuestOnMap, 3802, 1428, "available")
	ok(okCombat, "Combat guard blocks World Map open cleanly without throwing")
end

-- ============================================================================
-- Scenario 4: Live Dungeon Run HUD (WoW Forever 1.60.1, Standalone) —
-- Timer, 2D Boss Avatar Portraits (0 PlayerModel), Boss Kills, Gold/XP + Level Up,
-- Loot Rolls, 3-Tier Ninja Detector, Expose/Report/Blacklist/Ignore, Ghost Re-entry & Run History
do
	local env = makeEnv({
		forever = true, level = 19, withQuestie = false, withNavigator = false,
		playerName = "IronTank", playerClass = "WARRIOR",
		party = {
			{ name = "SneakyMage", classFile = "MAGE", guid = "Player-1-00000002", isPlayer = true },
			{ name = "HolyPala", classFile = "PALADIN", guid = "Player-1-00000003", isPlayer = true },
			{ name = "QuickRogue", classFile = "ROGUE", guid = "Player-1-00000004", isPlayer = true },
		},
	})
	local ns = env.ns
	local RT = ns.RunTracker
	local RunUI = ns.RunUI

	env.state.itemCache[5194] = { "Taskmaster Axe", "|cff0070dd|Hitem:5194|h[Taskmaster Axe]|h|r", 3, 23, 18, "Weapon", "Two-Handed Axes", 1, "INVTYPE_2HWEAPON", 132400, 3200, 2, 1, 1 }
	env.state.itemCache[10399] = { "Blackened Defias Armor", "|cff0070dd|Hitem:10399|h[Blackened Defias Armor]|h|r", 3, 24, 19, "Armor", "Leather", 1, "INVTYPE_CHEST", 132641, 2800, 4, 2, 1 }
	env.state.itemCache[5193] = { "Cape of the Brotherhood", "|cff0070dd|Hitem:5193|h[Cape of the Brotherhood]|h|r", 3, 25, 20, "Armor", "Cloth", 1, "INVTYPE_CLOAK", 133768, 1900, 4, 1, 1 }
	env.state.itemCache[3019] = { "Noble's Robe", "|cff1eff00|Hitem:3019|h[Noble's Robe]|h|r", 2, 18, 13, "Armor", "Cloth", 1, "INVTYPE_CHEST", 132670, 900, 4, 1, 1 }
	env.state.itemCache[1482] = { "Shadowfang", "|cff0070dd|Hitem:1482|h[Shadowfang]|h|r", 3, 24, 19, "Weapon", "One-Handed Swords", 1, "INVTYPE_WEAPONMAINHAND", 135327, 4100, 2, 7, 2 }
	env.state.itemStats[3019] = { ITEM_MOD_INTELLECT_SHORT = 6, ITEM_MOD_SPIRIT_SHORT = 4 }

	local hud = _G.DungeonBookForeverRunFrame
	ok(hud and not hud:IsShown(), "Run HUD hidden outside dungeon")
	eq(env.activeTickerCount(), 0, "Zero tickers outside dungeon")

	-- Enter The Deadmines (MapID 36)
	env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = true, "party", "Deadmines", 36
	env.fire("PLAYER_ENTERING_WORLD")
	env.flushTimers()
	ok(hud:IsShown(), "Run HUD auto-opens upon entering dungeon")
	eq(env.activeTickerCount(), 1, "1 Hz ticker starts inside dungeon")

	local run = RT.getActiveRun()
	ok(run ~= nil, "Active run created")
	eq(run.dungeonKey, "deadmines", "MapID 36 maps to deadmines")
	eq(run.totalBosses, 8, "Deadmines has 8 main bosses")

	-- Verify 2D boss avatar portraits rendered via SetPortraitTextureFromCreatureDisplayID & ZERO PlayerModel created
	ok(#env.state.portraitCalls >= 8, "2D boss portraits drawn via SetPortraitTextureFromCreatureDisplayID")
	local pmCount = 0
	for _, fr in ipairs(env.frames) do if fr._type == "PlayerModel" then pmCount = pmCount + 1 end end
	eq(pmCount, 0, "Zero PlayerModel frames created for Run HUD boss portraits")

	-- Inline Boss Loot Drawer: left-clicking a boss avatar when HUD is in lower half (above action bars) opens UPWARD & on MEDIUM strata
	local av1 = hud._avatars[1]
	ok(av1 and av1:IsShown(), "First boss avatar button visible")
	hud._top = 300 -- lower third of 1080px screen (right above bottom action bars & bags)
	av1:GetScript("OnClick")(av1, "LeftButton")
	ok(hud._bossLootBox and hud._bossLootBox:IsShown(), "Left-clicking boss avatar opens inline Boss Loot drawer")
	eq(hud._drawer._dir, "UP", "Boss Loot drawer opens UPWARD when HUD sits in lower half of screen (never behind action bars)")
	eq(hud._drawer._strata, "MEDIUM", "Popup drawer uses MEDIUM strata so it renders above low-strata action bars")
	hud._top = 700
	ok(not (_G.DungeonBookForeverFrame and _G.DungeonBookForeverFrame:IsShown()), "Left-click keeps full Dungeon Book closed")
	local inlineLootRow = hud._bossLootRows[1]
	ok(inlineLootRow and inlineLootRow:IsShown() and inlineLootRow._item ~= nil, "Inline drawer shows clicked boss's drops")
	inlineLootRow:GetScript("OnEnter")(inlineLootRow)
	local rTip = _G.DungeonBookForeverLootTooltip
	ok(rTip and rTip:IsShown(), "Hovering inline boss loot row opens private loot tooltip")
	ok(not _G.ShoppingTooltip1:IsShown(), "Auto-compare suppressed while hovering inline Run HUD loot row")
	env.state.shift = true
	inlineLootRow:GetScript("OnClick")(inlineLootRow, "LeftButton")
	ok(_G.ShoppingTooltip1:IsShown(), "Shift+Click toggles compare tooltip from inline Run HUD drawer even when Book is closed")
	inlineLootRow:GetScript("OnClick")(inlineLootRow, "LeftButton")
	ok(not _G.ShoppingTooltip1:IsShown(), "Second Shift+Click hides compare tooltip from inline Run HUD drawer")
	env.state.shift = false
	inlineLootRow:GetScript("OnLeave")(inlineLootRow)
	av1:GetScript("OnClick")(av1, "LeftButton")
	ok(not hud._bossLootBox:IsShown(), "Clicking same boss avatar again collapses inline Boss Loot drawer")
	av1:GetScript("OnClick")(av1, "RightButton")
	ok(_G.DungeonBookForeverFrame and _G.DungeonBookForeverFrame:IsShown(), "Right-clicking boss avatar opens full Dungeon Book")
	_G.DungeonBookForeverFrame:Hide()

	-- Advance 90s + subzone change inside same dungeon must preserve elapsed time
	env.advance(90)
	env.tickActiveTickers()
	env.fire("ZONE_CHANGED_NEW_AREA")
	env.flushTimers()
	eq(RT.getElapsedSeconds(run), 90, "Elapsed time preserved across subzone ZONE_CHANGED_NEW_AREA")
	ok(hud._timer:GetText():find("01:30", 1, true) ~= nil, "HUD timer displays 01:30")

	-- Boss kills: BOSS_KILL + ENCOUNTER_END + LOOT_OPENED (rare)
	env.fire("BOSS_KILL", 2741, "Rhahk'Zor")
	env.fire("ENCOUNTER_END", 2747, "Edwin VanCleef", 1, 5, 1)
	env.state.lootSources = { "Creature-0-1-36-1-3586-00001" } -- Miner Johnson (rare)
	env.fire("LOOT_OPENED")
	env.flushTimers()
	eq(run.killedCount, 2, "2 main bosses marked defeated (Rhahk'Zor + Edwin VanCleef)")
	ok(hud._avatars[1]._chk:IsShown(), "Defeated boss avatar shows green checkmark overlay")

	-- Gold & XP tracking (including level-up wraparound 19 -> 20)
	env.fire("CHAT_MSG_MONEY", "Your share of the loot is 1 Gold, 25 Silver, 50 Copper.")
	env.fire("QUEST_TURNED_IN", 2040, 1200, 5000)
	env.fire("CHAT_MSG_LOOT", "You receive loot: |cff1eff00|Hitem:3019|h[Noble's Robe]|h|r.")
	env.state.playerLevel = 20
	env.state.xp = 350
	env.state.maxXP = 1200
	env.fire("PLAYER_XP_UPDATE")
	env.flushTimers()
	eq(run.lootedCopper, 12550, "Looted coin parsed accurately")
	eq(run.questCopper, 5000, "Quest turn-in gold captured")
	eq(run.vendorCopper, 900, "Looted item vendor estimate captured")
	eq(run.xpGained, 450, "XP wraparound on level up (1000-900)+350 = 450")
	eq(run.levelsGained, 1, "Level-up counted")

	-- Minimal Run HUD KPI layout: compact width, Loot value includes vendorCopper with coin icons, Right-click toggles vendor value
	ok(hud:GetWidth() <= 272 and not hud._scroll:IsShown(), "Run HUD opens in minimal card mode by default (rolls drawer collapsed)")
	ok(hud._goldBtn._lbl:GetText():find("UI-GoldIcon", 1, true) ~= nil, "Loot value renders Blizzard coin textures")
	ok(hud._goldBtn._lbl:GetText():find("1|TInterface\\MoneyFrame\\UI-GoldIcon", 1, true) ~= nil
		and hud._goldBtn._lbl:GetText():find("84|TInterface\\MoneyFrame\\UI-SilverIcon", 1, true) ~= nil,
		"Loot value includes looted + quest + vendor value by default (1g 84s)")
	hud._goldBtn:GetScript("OnClick")(hud._goldBtn, "RightButton")
	eq(ns.db.runHudIncludeVendor, false, "Right-clicking Loot value disables vendor value")
	ok(hud._goldBtn._lbl:GetText():find("75|TInterface\\MoneyFrame\\UI-SilverIcon", 1, true) ~= nil,
		"Loot value updates immediately to exclude vendor value (1g 75s)")
	hud._goldBtn:GetScript("OnClick")(hud._goldBtn, "RightButton")
	eq(ns.db.runHudIncludeVendor, true, "Second right-click re-enables vendor value")

	-- Loot Rolls & Ninja Detection
	local leatherLink = env.state.itemCache[10399][2]
	env.state.activeRollInfo[11] = { icon = 132641, name = "Blackened Defias Armor", quality = 3, link = leatherLink }
	env.fire("START_LOOT_ROLL", 11)
	env.fire("CHAT_MSG_LOOT", "|HlootHistory:77|h[Loot]|h: You have selected Need for: " .. leatherLink)
	env.fire("CHAT_MSG_LOOT", "|HlootHistory:77|h[Loot]|h: SneakyMage has selected Need for: " .. leatherLink)
	env.fire("CHAT_MSG_LOOT", "|HlootHistory:77|h[Loot]|h: Need Roll - 62 for " .. leatherLink .. " by IronTank")
	env.fire("CHAT_MSG_LOOT", "|HlootHistory:77|h[Loot]|h: Need Roll - 89 for " .. leatherLink .. " by SneakyMage")
	env.fire("CHAT_MSG_LOOT", "|HlootHistory:77|h[Loot]|h: SneakyMage won: " .. leatherLink)
	env.flushTimers()

	eq(#run.rolls, 1, "Single deduplicated roll entry for Blackened Defias Armor")
	local r1 = run.rolls[1]
	eq(r1.myChoice, "need", "Captured own choice")
	eq(r1.myRoll, 62, "Captured own roll value")
	eq(r1.winner, "SneakyMage", "Captured winner")
	eq(r1.winnerRoll, 89, "Captured winner roll value")
	eq(r1.ninjaLevel, 2, "Mage needing Leather flagged as Hard Ninja (level 2)")
	eq(r1.ninjaPlayer, "SneakyMage", "Flagged ninja player is SneakyMage")
	eq(run.ninjaCount, 1, "Run ninja count is 1")

	-- False-positive guards
	eq(RT.evaluateNinja(env.state.itemCache[5193][2], "WARRIOR", "need"), 0, "Cloak (INVTYPE_CLOAK) is NEVER falsely flagged")
	eq(RT.evaluateNinja(env.state.itemCache[3019][2], "PALADIN", "need"), 0, "Hybrid Paladin needing Cloth Int/Spirit is NOT falsely flagged")
	eq(RT.evaluateNinja(env.state.itemCache[3019][2], "WARRIOR", "need"), 1, "Warrior needing pure Int/Spirit Cloth flagged as Suspicious (level 1)")
	-- Bind on Equip: a Need on what the class can use is fair; one on what it cannot use is not, unless the group agreed
	local boeSword = env.state.itemCache[1482][2]
	eq(RT.evaluateNinja(boeSword, "ROGUE", "need"), 0, "A Need on a usable BoE is not marked")
	eq(RT.evaluateNinja(boeSword, "PRIEST", "need"), 2, "A Need on a BoE the class cannot use is a ninja")
	ns.db.lootRuleBoe = "all_need"
	eq(RT.evaluateNinja(boeSword, "PRIEST", "need"), 0, "... but not when everyone rolls Need on BoEs")
	eq(RT.evaluateNinja(leatherLink, "MAGE", "need"), 2, "... and that rule is for BoEs only")
	ns.db.lootRuleBoe = "all_greed"
	eq(RT.evaluateNinja(boeSword, "ROGUE", "need"), 1, "With Greed on all BoEs, a Need is doubtful")
	ns.db.lootRuleBoe = "equip_greed"

	-- The alert: once for a player and an item, though the game told of that roll several times; never for a doubt
	eq(#env.state.raidNotices, 1, "One alert on the screen")
	ok(env.state.raidNotices[1]:find("SneakyMage", 1, true) and env.state.raidNotices[1]:find("Blackened Defias Armor", 1, true),
		"... with the player and the item: " .. env.state.raidNotices[1])
	eq(#env.state.sentChats, 0, "... and nothing is sent to anyone")
	local n1, s1 = RT.countFlagged({ { ninjaLevel = 2 }, { ninjaLevel = 1 }, { ninjaLevel = 1 }, { ninjaLevel = 0 } })
	ok(n1 == 1 and s1 == 2, "Ninjas and doubts are counted apart")

	-- Forever Modern C_LootHistory drop sync
	local axeLink = env.state.itemCache[5194][2]
	env.state.modernLootDrops["2742:1"] = {
		lootListKey = 1, itemHyperlink = axeLink, allPassed = false,
		rollInfos = {
			{ playerName = "IronTank", playerGUID = "Player-1-00000001", playerClass = "WARRIOR", isSelf = true, state = 0, roll = 77, isWinner = true },
			{ playerName = "QuickRogue", playerGUID = "Player-1-00000004", playerClass = "ROGUE", isSelf = false, state = 3, roll = 51, isWinner = false },
		},
		winner = { playerName = "IronTank", playerGUID = "Player-1-00000001", playerClass = "WARRIOR", isSelf = true, state = 0, roll = 77, isWinner = true },
	}
	env.fire("LOOT_HISTORY_UPDATE_DROP", 2742, 1)
	env.flushTimers()
	eq(#run.rolls, 2, "Modern C_LootHistory added Taskmaster Axe drop")
	eq(run.rolls[2].winner, "IronTank", "Modern C_LootHistory captured winner")
	eq(run.rolls[2].ninjaLevel, 0, "Warrior winning 2H Axe is clean")

	-- Minimal HUD micro-strip flags Ninja (1)!; clicking Rolls opens smart-positioned popup drawer (flips UP near bottom, DOWN near top!)
	ok(hud._microBar and hud._microBar:IsShown(), "Minimal Run HUD displays slim micro action strip")
	ok(hud._microNinja._label:GetText():find("Ninja (1)!", 1, true) ~= nil, "Micro strip highlights Ninja (1)! in minimal mode")
	local baseHudH = hud:GetHeight()
	hud._top = 180 -- near bottom of 1080px screen (spaceBelow < drawerH)
	hud._microRolls:GetScript("OnClick")(hud._microRolls)
	ok(ns.db.runHudExpanded == true and hud._drawer and hud._drawer:IsShown() and hud._scroll:IsShown(),
		"Clicking micro Rolls link opens docked popup drawer")
	eq(hud:GetHeight(), baseHudH, "Opening Rolls popup keeps minimal HUD card height fixed (no downward overflow)")
	eq(hud._drawer._dir, "UP", "Popup drawer opens UPWARD when HUD sits near the bottom of the screen")
	local dp1, _, dp3 = hud._drawer:GetPoint()
	ok(dp1 == "BOTTOMLEFT" and dp3 == "TOPLEFT", "Upward popup anchors BOTTOMLEFT -> TOPLEFT above HUD")
	-- Moving HUD near top and firing OnDragStop flips popup cleanly DOWNWARD
	hud._top = 920
	for _, fn in ipairs(hud._hooks.OnDragStop or {}) do fn(hud) end
	eq(hud._drawer._dir, "DOWN", "Dragging HUD near top of screen flips popup drawer DOWNWARD")
	-- The whole UI hidden (Alt+Z) runs OnHide too, with the drawer itself still shown: nothing may change
	hud._drawer:GetScript("OnHide")(hud._drawer)
	ok(ns.db.runHudExpanded == true, "Hiding the UI around the drawer does not close it")
	hud._drawer:Hide()
	ok(ns.db.runHudExpanded == false and hud._mini._minimized == true, "Esc closes the drawer and the button follows")
	do -- without a run there is nothing to open, and the click must not wait for the next dungeon
		local RT, real = ns.RunTracker, ns.RunTracker.getActiveRun
		RT.getActiveRun = function() return nil end
		for _, b in ipairs({ hud._microRolls, hud._microNinja, hud._mini }) do b:GetScript("OnClick")(b) end
		RT.getActiveRun = real
		ok(ns.db.runHudExpanded == false, "The run window's buttons change nothing outside a run")
	end
	hud._microRolls:GetScript("OnClick")(hud._microRolls)
	ok(hud._drawer:IsShown(), "Rolls opens the drawer again")
	local cleanRow, ninjaRow = hud._rollRows[1], hud._rollRows[2]
	ok(cleanRow and cleanRow._entry == run.rolls[2] and not cleanRow._expBtn:IsShown() and not cleanRow._repBtn:IsShown(),
		"Clean roll row hides Expose/Report buttons in minimal HUD to avoid clutter")
	local row1 = ninjaRow
	ok(row1 and row1._entry == r1 and row1._expBtn:IsShown() and row1._repBtn:IsShown(),
		"Ninja roll row located in expanded Run HUD with 1-click Expose & Report buttons")
	row1._expBtn:GetScript("OnClick")(row1._expBtn)
	local expDlg = _G.DungeonBookForeverExposeFrame
	ok(expDlg and expDlg:IsShown(), "Clicking Expose opens DungeonBookForeverExposeFrame")
	expDlg._sendBtn:GetScript("OnClick")(expDlg._sendBtn)
	eq(#env.state.sentChats, 1, "Direct Send posts factual proof to PARTY")
	eq(env.state.sentChats[1].channel, "PARTY", "Sent to PARTY channel")
	ok(#env.state.sentChats[1].msg <= 255, "Proof message respects 255-char WoW limit")

	local tradeTab = expDlg._chanBtns[5]
	tradeTab:GetScript("OnClick")(tradeTab)
	ok(not expDlg._sendBtn:IsEnabled(), "Direct send disabled for public Trade channel (ToS/CurseForge safe)")
	expDlg._prepBtn:GetScript("OnClick")(expDlg._prepBtn)
	eq(#env.state.openedChats, 1, "Prepare in Chat opens edit box with /2 prefix")
	ok(env.state.openedChats[1]:sub(1, 3) == "/2 ", "Prepared chat starts with /2 ")

	expDlg._blBtn:GetScript("OnClick")(expDlg._blBtn)
	ok(RT.isBlacklisted("SneakyMage") ~= nil, "SneakyMage saved to personal blacklist")
	expDlg._ignBtn:GetScript("OnClick")(expDlg._ignBtn)
	eq(env.state.ignoredPlayers[1], "SneakyMage", "Ignore calls C_FriendList.AddIgnore")
	env.state.inCombat = true
	expDlg._repBtn:GetScript("OnClick")(expDlg._repBtn)
	eq(#env.state.blizzReports, 0, "Blizzard Report blocked safely while in combat")
	env.state.inCombat = false
	expDlg._repBtn:GetScript("OnClick")(expDlg._repBtn)
	eq(#env.state.blizzReports, 1, "Blizzard Report opens ReportFrame out of combat")

	-- Leave dungeon (ghost run) -> auto-hides Run HUD, pauses & stops ticker, NEVER calls CLEU UnregisterEvent on Forever; re-enter resumes & re-shows!
	env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = false, "none", "", 0
	env.fire("PLAYER_ENTERING_WORLD")
	env.flushTimers()
	ok(run.paused == true, "Run pauses when leaving dungeon")
	ok(not hud:IsShown(), "Run HUD auto-hides immediately when leaving dungeon")
	eq(env.activeTickerCount(), 0, "Ticker stops immediately when leaving dungeon")
	eq(#(env.eventListeners["LOOT_OPENED"] or {}), 0, "LOOT_OPENED unregistered outside dungeon")
	eq(#(env.state.forbiddenEventCalls or {}), 0, "WoW Forever NEVER touches restricted COMBAT_LOG_EVENT_UNFILTERED on enter or exit")
	env.advance(60)
	eq(RT.getElapsedSeconds(run), 90, "Elapsed time does not tick while paused outside")

	-- Manual /dbf run still opens paused HUD outside dungeon if player wants to check summary
	SlashCmdList["DUNGEONBOOKFOREVER"]("run")
	ok(hud:IsShown(), "/dbf run manually shows paused Run HUD outside dungeon")
	SlashCmdList["DUNGEONBOOKFOREVER"]("run")
	ok(not hud:IsShown(), "Second /dbf run hides Run HUD")

	env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = true, "party", "Deadmines", 36
	env.fire("PLAYER_ENTERING_WORLD")
	env.flushTimers()
	ok(hud:IsShown(), "Re-entering same dungeon re-opens Run HUD")
	eq(RT.getActiveRun().id, run.id, "Re-entering same dungeon resumes paused session")
	eq(RT.getActiveRun().killedCount, 2, "Killed boss count preserved after ghost re-entry")

	-- Leave + ResetInstances -> archives into runHistory and clears activeRun
	env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = false, "none", "", 0
	env.fire("PLAYER_ENTERING_WORLD")
	ok(not hud:IsShown(), "Run HUD auto-hides again on second dungeon exit")
	eq(#(env.state.forbiddenEventCalls or {}), 0, "Still zero restricted COMBAT_LOG_EVENT_UNFILTERED calls after repeated exit")
	ResetInstances()
	env.flushTimers()
	ok(RT.getActiveRun() == nil, "ResetInstances clears paused active run")
	eq(#RT.getRunHistory(), 1, "Completed run archived to per-character DungeonBookForeverCharDB.runHistory")
	eq(#(_G.DungeonBookForeverCharDB.runHistory or {}), 1, "Run history saved per-character")
	eq(_G.DungeonBookForeverDB.runHistory, nil, "Run history is NOT leaked into account-wide DB")

	-- Diagnostic ADDON_ACTION_BLOCKED logger + /dbf log command
	env.fire("ADDON_ACTION_BLOCKED", "DungeonBookForever", "SimulatedProtectedCall")
	ok(type(ns.db.actionLog) == "table" and #ns.db.actionLog == 1 and ns.db.actionLog[1].fn == "SimulatedProtectedCall", "ADDON_ACTION_BLOCKED records diagnostic entry")
	SlashCmdList["DUNGEONBOOKFOREVER"]("log")
	SlashCmdList["DUNGEONBOOKFOREVER"]("log clear")
	eq(#ns.db.actionLog, 0, "/dbf log clear empties diagnostic log")

	-- Dungeon Book Run History & Blacklist views
	SlashCmdList["DUNGEONBOOKFOREVER"]("history")
	local g = _G.DungeonBookForeverFrame
	ok(g:IsShown() and g._extraPane:IsShown(), "/dbf history opens Run History pane in Dungeon Book")
	SlashCmdList["DUNGEONBOOKFOREVER"]("ninja")
	ok(g._extraPane:IsShown(), "/dbf ninja opens Blacklist pane in Dungeon Book")

	-- Blacklist warning when joining a new group with SneakyMage
	env.fire("GROUP_ROSTER_UPDATE")
end

-- ============================================================================
-- Scenario 5: Classic Era (1.15.9) Run Tracker — Classic C_LootHistory, GetItemStats,
-- CombatLog UNIT_DIED fallback, Bosses & Loot 2D portraits, and Burst Coalescing
do
	local env = makeEnv({
		forever = false, level = 22, withQuestie = false,
		playerName = "EraWarrior", playerClass = "WARRIOR",
		party = {
			{ name = "GreedyPriest", classFile = "PRIEST", guid = "Player-2-00000009", isPlayer = true },
		},
	})
	local ns = env.ns
	local RT = ns.RunTracker
	local RunUI = ns.RunUI

	env.state.itemCache[6320] = { "Commander's Crest", "|cff0070dd|Hitem:6320|h[Commander's Crest]|h|r", 3, 28, 23, "Armor", "Shields", 1, "INVTYPE_SHIELD", 134955, 4200, 4, 6, 1 }

	_G.DungeonBookForeverAPI.open("shadowfangkeep")
	local g5 = _G.DungeonBookForeverFrame
	eq(g5._activeTab, "quests", "Classic Era Shadowfang Keep opens on Quests tab with built-in quests")
	g5._modeTabs.loot:GetScript("OnClick")(g5._modeTabs.loot)
	ok(#env.state.portraitCalls > 0, "Bosses & Loot rows render 2D boss portraits via SetPortraitTextureFromCreatureDisplayID")

	env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = true, "party", "Shadowfang Keep", 33
	env.fire("PLAYER_ENTERING_WORLD")
	env.flushTimers()
	local run = RT.getActiveRun()
	eq(run.dungeonKey, "shadowfangkeep", "Classic Era MapID 33 maps to shadowfangkeep")

	env.state.combatLogEvent = { 1, "UNIT_DIED", false, "", "", 0, 0, "Creature-0-1-33-1-4278-00009", "Commander Springvale" }
	env.fire("COMBAT_LOG_EVENT_UNFILTERED")
	env.flushTimers()
	eq(run.killedCount, 1, "Classic Era CombatLog UNIT_DIED detects boss kill")

	env.state.classicLootItems[1] = {
		rollID = 42, link = env.state.itemCache[6320][2], done = true,
		players = {
			{ name = "GreedyPriest", classFile = "PRIEST", rollType = 1, roll = 94, isWinner = true, isMe = false },
			{ name = "EraWarrior", classFile = "WARRIOR", rollType = 1, roll = 31, isWinner = false, isMe = true },
		},
	}
	local hudRedraws = 0
	local origHudUpdate = RunUI.updateRunHud
	RunUI.updateRunHud = function(...) hudRedraws = hudRedraws + 1; return origHudUpdate(...) end
	env.fire("LOOT_HISTORY_ROLL_CHANGED", 1)
	env.fire("LOOT_HISTORY_ROLL_CHANGED", 1)
	env.fire("LOOT_HISTORY_ROLL_CHANGED", 1)
	env.fire("CHAT_MSG_MONEY", "You loot 45 Silver, 10 Copper")
	env.fire("CHAT_MSG_MONEY", "You loot 12 Silver")
	env.flushTimers()
	eq(hudRedraws, 1, "Burst loot/money events coalesce into 1 Run HUD redraw")
	RunUI.updateRunHud = origHudUpdate

	eq(#run.rolls, 1, "Classic Era C_LootHistory recorded Commander's Crest roll")
	eq(run.rolls[1].ninjaLevel, 2, "Priest needing Shield flagged as Hard Ninja (level 2)")
	eq(run.lootedCopper, 5710, "Classic Era looted copper summed across burst")
end

-- ============================================================================
-- Scenario 6: Standalone Fallback Quests (Horde Lv 11 RFC + Alliance Opposite-Faction + Questie Async Ready)
do
	-- Part A: Horde Lv 11 on WoW Forever with NO Questie -> ALL 8 Ragefire Chasm quests show immediately
	local envH = makeEnv({ forever = true, level = 11, faction = "Horde", withQuestie = false, withNavigator = false })
	local nsH = envH.ns
	SlashCmdList["DUNGEONBOOKFOREVER"]("rfc")
	local gH = _G.DungeonBookForeverFrame
	eq(gH._selectedKey, "ragefirechasm", "Horde Lv 11 /dbf rfc opens Ragefire Chasm")
	-- The game's countdown before a battleground is on DIALOG too, at level 2: it lay over the title
	ok(gH._strata == "DIALOG" and gH._level >= 20, "The book is in front of the game's countdown bar")
	eq(gH._activeTab, "quests", "Ragefire Chasm opens on Quests tab without Questie")
	ok(gH._sum ~= nil, "Ragefire Chasm summary computed standalone")
	eq(#gH._sum.quests, 8, "All 8 Ragefire Chasm quests shown standalone (standalone + chained)")
	ok(gH._sum.available >= 3, "Standalone RFC quests (no pre-quest) appear as Available Now")
	ok(gH._sum.locked >= 4, "Chained RFC quests appear with their pre-quest steps")

	-- Verify standalone quest giver waypoint + 3D portrait on hover + Compact Tracker without Questie
	local availRow, chainRow
	for _, r in ipairs(gH._rightRows) do
		if r:IsShown() and r._item and r._item.quest then
			if r._item.quest.id == 5723 then availRow = r
			elseif r._item.quest.id == 5724 then chainRow = r end
		end
	end
	ok(availRow ~= nil, "Found standalone RFC quest 'Testing an Enemy's Strength' (5723)")
	eq(availRow._right:GetText(), "", "An available quest has no badge")
	ok(availRow._item.lines:find("- Rahauro, Thunder Bluff", 1, true) and not availRow._item.lines:find("\n", 1, true), "... only who gives it and where: " .. availRow._item.lines)
	ok(chainRow ~= nil and chainRow._item.lines:find("First: ", 1, true), "A chain quest names the one before it")
	ok(chainRow._fold:IsShown() and not availRow._fold:IsShown(), "... and only it has the plus sign")
	availRow:GetScript("OnEnter")(availRow)
	local tpH = _G.DungeonBookForeverTipPortrait
	ok(tpH and tpH:IsShown() and tpH._model._creatureId == 11833, "Hover loads NPC 3D portrait standalone (Rahauro 11833)")
	availRow:GetScript("OnLeave")(availRow)
	availRow:GetScript("OnClick")(availRow, "LeftButton")
	eq(#envH.state.blizzWaypoints, 1, "Clicking standalone quest sets Blizzard waypoint")
	eq(envH.state.blizzWaypoints[1].uiMapID, 1456, "Rahauro waypoint points to Thunder Bluff (1456)")

	-- Standalone Show on Map (Right-click -> Show on Map without Navigator Forever) pins the quest NPC with Blizzard pin + custom Quest ! icon pin AND opens that NPC's map!
	envH.state.blizzWaypoints = {}
	envH.state.worldMapShown = false
	envH.state.worldMapId = 1427
	availRow:GetScript("OnClick")(availRow, "RightButton")
	local qmH = _G.DungeonBookForeverQuestMenu
	local detBtnH
	for _, b in ipairs(qmH and qmH._rows or {}) do
		if b:IsShown() and b._key == "details" then detBtnH = b; break end
	end
	ok(detBtnH ~= nil, "Standalone quest right-click menu has Show on Map button")
	detBtnH:GetScript("OnClick")(detBtnH)
	eq(#envH.state.blizzWaypoints, 1, "Standalone Show on Map drops a Blizzard User Waypoint pin on the quest NPC")
	eq(envH.state.blizzWaypoints[1].uiMapID, 1456, "Blizzard pin placed on Rahauro's map (Thunder Bluff 1456)")
	ok(envH.state.worldMapShown and envH.state.worldMapId == 1456, "Standalone Show on Map opens World Map directly on the NPC's zone")
	local qPin = _G.DungeonBookForeverMapPin
	ok(qPin and qPin:IsShown() and qPin._kind == "questAvail", "Standalone Show on Map renders native Quest ! icon pin on World Map")
	qPin:GetScript("OnEnter")(qPin)
	local hasRahauroTip = false
	for _, ln in ipairs(_G.GameTooltip._lines or {}) do
		if ln:find("Rahauro", 1, true) then hasRahauroTip = true; break end
	end
	ok(hasRahauroTip, "Quest map pin tooltip displays quest giver NPC name (Rahauro)")
	qPin:GetScript("OnLeave")(qPin)

	-- Locked chain quest Show on Map standalone pins the chain starter NPC with amber Chain Quest ! icon on Blizzard's map
	envH.state.blizzWaypoints = {}
	envH.state.worldMapShown = false
	_G.WorldMapFrame:Hide()
	ok(nsH.Core.openQuestOnMap(5724, 1454, "locked"), "Locked quest Show on Map succeeds standalone")
	eq(#envH.state.blizzWaypoints, 1, "Locked quest Show on Map places Blizzard pin on chain starter NPC")
	ok(envH.state.worldMapShown, "Locked quest Show on Map opens World Map")
	ok(qPin and qPin:IsShown() and qPin._kind == "questChain", "Locked chain quest uses distinct amber questChain icon on World Map")

	-- TomTom + Blizzard Pin simultaneous coordination + clean replacement/clearing of prior TomTom UID
	local ttAdded, ttRemoved, ttSeq = {}, {}, 0
	_G.TomTom = {
		AddWaypoint = function(_, m, x, y, opts)
			ttSeq = ttSeq + 1
			local uid = { id = ttSeq, mapID = m, x = x, y = y, title = opts and opts.title }
			ttAdded[#ttAdded + 1] = uid
			return uid
		end,
		RemoveWaypoint = function(_, uid) ttRemoved[#ttRemoved + 1] = uid end,
	}
	envH.state.blizzWaypoints = {}
	ok(nsH.Core.openQuestOnMap(5723, 1454, "available"), "Show on Map works with TomTom + Blizzard Pin together")
	eq(#envH.state.blizzWaypoints, 1, "Blizzard native Map Pin still set when TomTom is installed (for Leatrix/Mapster/ElvUI)")
	eq(#ttAdded, 1, "TomTom waypoint set simultaneously on Show on Map")
	eq(ttAdded[1].mapID, 1456, "TomTom waypoint targets Rahauro in Thunder Bluff (1456)")
	nsH.Core.setWaypoint(1454, 0.526, 0.490, "Ragefire Chasm")
	eq(#ttAdded, 2, "Second waypoint adds new TomTom pin")
	eq(#ttRemoved, 1, "Previous DungeonBook TomTom pin automatically removed before adding new one")
	nsH.Core.clearWaypoint(true)
	eq(#ttRemoved, 2, "clearWaypoint cleanly removes active TomTom pin")
	eq(#envH.state.blizzWaypoints, 0, "clearWaypoint also clears Blizzard native User Waypoint")
	_G.TomTom = nil
	gH:Show()

	gH._trackBtn:GetScript("OnClick")(gH._trackBtn)
	local trkH = _G.DungeonBookForeverTracker
	ok(trkH and trkH:IsShown(), "Compact Tracker works 100% standalone without Questie")
	ok(trkH._strata == "LOW" and trkH._level >= 100, "The tracker is over the small bars of its layer and under every window")

	-- Completing pre-quest 5722 unlocks 5724 (Returning the Lost Satchel) from locked -> available (inside dungeon)
	envH.state.completedQuests[5722] = true
	envH.fire("QUEST_TURNED_IN", 5722)
	envH.flushTimers()
	local unlocked5724 = nil
	for _, q in ipairs(gH._sum.quests or {}) do
		if q.id == 5724 then unlocked5724 = q; break end
	end
	ok(unlocked5724 ~= nil and unlocked5724.status == "available", "Completing pre-quest 5722 unlocks 5724 standalone")
	ok(unlocked5724.giver and unlocked5724.giver.inside == true, "5724 resolves as Starts Inside Dungeon")

	-- Cache reuse proof: repeated reads without quest events reuse cached catalog and quest summary references
	local cat1, cat2 = nsH.Core.getQuestCatalog(), nsH.Core.getQuestCatalog()
	eq(cat1, cat2, "getQuestCatalog reuses memoized table reference")
	local sum1, sum2 = nsH.Core.getDungeonQuests(gH._dungeon), nsH.Core.getDungeonQuests(gH._dungeon)
	eq(sum1, sum2, "getDungeonQuests reuses cached summary reference")

	-- Part B: Alliance Lv 11 on WoW Forever with NO Questie -> RFC stays visible in list & shows clear faction message
	local envA = makeEnv({ forever = true, level = 11, faction = "Alliance", withQuestie = false, withNavigator = false })
	local nsA = envA.ns
	SlashCmdList["DUNGEONBOOKFOREVER"]("rfc")
	local gA = _G.DungeonBookForeverFrame
	eq(gA._selectedKey, "ragefirechasm", "Alliance can still open Ragefire Chasm")
	eq(gA._activeTab, "loot", "Alliance auto-switches to Bosses & Loot for Horde-only dungeon")
	gA._modeTabs.quests:GetScript("OnClick")(gA._modeTabs.quests)
	ok(gA._empty:IsShown(), "Empty message shown on Alliance RFC Quests tab")
	ok(gA._empty:GetText():find("opposite faction", 1, true) ~= nil, "Explains opposite-faction quests instead of blaming Questie")
	ok(gA._empty:GetText():find("Install Questie", 1, true) == nil, "Never shows stale 'Install Questie' message")
	ok(nsA.Core.hasOppositeFactionQuests(gA._dungeon), "hasOppositeFactionQuests detects Horde-only RFC for Alliance")

	-- Part C: Questie async startup race condition (Questie.API.RegisterOnReady upgrades open Dungeon Book automatically)
	local envQ = makeEnv({
		forever = true, level = 55, faction = "Horde", delayedQuestie = true,
		questLog = { [4001] = { idx = 1, title = "BRD Outdoor Quest", level = 55, pushable = true, complete = false } },
	})
	local nsQ = envQ.ns
	ok(not nsQ.Core.hasQuestie(), "Questie not ready yet immediately after PLAYER_LOGIN")
	SlashCmdList["DUNGEONBOOKFOREVER"]("brd")
	local gQ = _G.DungeonBookForeverFrame
	eq(gQ._activeTab, "quests", "Even while Questie is still starting, built-in quests show immediately")
	ok(gQ._sum ~= nil and #(gQ._sum.quests or {}) >= 10, "Built-in BRD quests shown during Questie startup")

	-- Now Questie finishes Stage 2/3 and fires RegisterOnReady -> cache clears & Questie's 4001 merges automatically
	envQ.finishQuestieInit()
	envQ.flushTimers()
	ok(nsQ.Core.hasQuestie(), "Questie becomes ready after async startup")
	local found4001 = false
	for _, q in ipairs(gQ._sum and gQ._sum.quests or {}) do
		if q.id == 4001 then found4001 = true; break end
	end
	ok(found4001, "Open Dungeon Book auto-refreshes and merges Questie quest 4001 on Questie ready")
end

-- ============================================================================
-- Scenario 7: Item Reserve (HR), Loot Context Menu, Rate-Limited Whisper Queue,
--             Reply Classification, Party/Raid Loot Rules, and Reserved Ninja-Need
do
	local env = makeEnv({
		forever = true, level = 60, faction = "Horde", playerName = "TankLead", playerClass = "WARRIOR",
		playerIsLeader = true,
		party = {
			{ name = "OldHealer", classFile = "PRIEST", guid = "Player-1-0010", isLeader = false },
		},
	})
	local ns = env.ns
	local RT = ns.RunTracker
	local RunUI = ns.RunUI
	env.state.itemCache[11815] = {
		"Hand of Justice", "|cff0070dd|Hitem:11815::::::::60:::::::|h[Hand of Justice]|h|r",
		3, 58, 53, "Armor", "Miscellaneous", 1, "INVTYPE_TRINKET", 133458, 0, 4, 0, 1,
	}

	-- 1. Reload/Login safety: existing party member OldHealer receives ZERO whispers on login
	eq(#env.state.sentChats, 0, "Reload/login inside an existing group sends 0 whispers")

	-- 2. Right-click on Boss Loot row opens DungeonBookForeverLootMenu -> Reserve [HR]
	SlashCmdList["DUNGEONBOOKFOREVER"]("brd")
	local g = _G.DungeonBookForeverFrame
	g._modeTabs.loot:GetScript("OnClick")(g._modeTabs.loot)
	local hojRow = nil
	for _, r in ipairs(g._rightRows) do
		if r:IsShown() and r._item and r._item.kind == "lootItem" and r._item.itemID == 11815 then
			hojRow = r; break
		end
	end
	if not hojRow then
		-- Fallback: use any visible boss loot item (e.g. Savage Gladiator Chain 11726)
		for _, r in ipairs(g._rightRows) do
			if r:IsShown() and r._item and r._item.kind == "lootItem" then hojRow = r; break end
		end
	end
	ok(hojRow ~= nil, "Found BRD boss loot item row in Bosses & Loot tab")
	local resItemID = hojRow._item.itemID
	local resBossName = hojRow._item.bossName
	ok(type(resBossName) == "string" and resBossName ~= "", "Boss loot row carries boss name for reserve messages")

	hojRow:GetScript("OnClick")(hojRow, "RightButton")
	local lm = _G.DungeonBookForeverLootMenu
	ok(lm and lm:IsShown(), "Right-click on boss loot row opens DungeonBookForeverLootMenu")
	local resMenuBtn, annMenuBtn
	for _, b in ipairs(lm._rows) do
		if b:IsShown() and b._key == "reserve" then resMenuBtn = b end
		if b:IsShown() and b._key == "announceGroup" then annMenuBtn = b end
	end
	ok(resMenuBtn ~= nil and annMenuBtn ~= nil, "Loot menu has Reserve [HR] and Announce to Party/Raid buttons")
	resMenuBtn:GetScript("OnClick")(resMenuBtn)
	ok(not lm:IsShown(), "Clicking Reserve closes Loot context menu")
	ok(RT.isItemReserved(resItemID, true), "Item is now saved as active [HR] reserve")
	ok(hojRow._name:GetText():find("[HR]", 1, true) ~= nil, "Reserved item row displays gold [HR] badge")

	-- Hover tooltip includes wrapped [HR] reserved notice and compact 2-line wrapped action hints (no horizontal stretch)
	hojRow:GetScript("OnEnter")(hojRow)
	local tip = _G.DungeonBookForeverLootTooltip
	local hasHrLine, hrWrapped = false, false
	local hintLines, hintsWrapped, maxLineLen = 0, true, 0
	for idx, ln in ipairs(tip._lines or {}) do
		if #ln > maxLineLen then maxLineLen = #ln end
		if ln:find("[HR]", 1, true) then
			hasHrLine = true
			hrWrapped = tip._wraps and tip._wraps[idx] == true
		end
		if ln:sub(1, 1) == "<" then
			hintLines = hintLines + 1
			if not (tip._wraps and tip._wraps[idx] == true) then hintsWrapped = false end
		end
	end
	ok(hasHrLine and hrWrapped, "Loot tooltip shows wrapped [HR] Reserved notice")
	eq(hintLines, 2, "Loot tooltip splits action hint into 2 compact lines")
	ok(hintsWrapped, "Both loot tooltip hint lines enable word-wrapping")
	ok(maxLineLen <= 48, "Loot tooltip stays compact without ultra-wide lines (max=" .. tostring(maxLineLen) .. ")")
	hojRow:GetScript("OnLeave")(hojRow)

	-- The automatic whisper to joiners is off until the player turns it on
	eq(ns.DEFAULTS.reserveAutoLeaderWhisper, false, "Auto-whisper to joiners is off on a new install")
	env.state.lfgListed, env.state.lfgActivities = true, { 811 }
	env.state.party[2] = { name = "QuietJoiner", classFile = "PALADIN", guid = "Player-1-0017", isLeader = false }
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, 0, "A new install whispers nobody by itself")
	SlashCmdList["DUNGEONBOOKFOREVER"]("hr")
	local resSum = _G.DungeonBookForeverFrame._extraPane._resBar._sum
	ok(resSum:GetText():find("Auto Messages Off", 1, true), "The reserves bar says automatic messages are off")
	env.state.party[2] = nil
	env.state.lfgListed, env.state.lfgActivities = false, {}
	env.fire("GROUP_ROSTER_UPDATE")
	SlashCmdList["DUNGEONBOOKFOREVER"]("hr auto")
	eq(ns.db.reserveAutoLeaderWhisper, true, "/dbf hr auto turns it on")
	SlashCmdList["DUNGEONBOOKFOREVER"]("hr")
	ok(not resSum:GetText():find("Auto Messages Off", 1, true), "The bar changes when it is turned on")

	-- 2b. City / Open World safety (default reserveAutoDungeonLfgOnly=true): inviting someone outside dungeon & without LFG sends 0 whispers!
	env.state.party[2] = { name = "CityPortalBuyer", classFile = "PALADIN", guid = "Player-1-0018", isLeader = false }
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, 0, "City / open-world invite with no active LFG listing sends 0 auto-whispers (safe for any portal/summon addon)")
	local stCity = RT.getGroupReserveStatus()
	ok(not stCity.autoAllowed and stCity.autoReason == "city", "Reserve status reports city/open-world auto-whisper paused")

	-- 2c. Portal Forever, Summon Forever, and ANY third-party/manual Portal or Ritual of Summoning cast suppress auto-whispers even if LFG is active!
	env.state.lfgListed = true
	env.state.lfgActivities = { 811 } -- Blackrock Depths - Prison
	_G.PortalForeverDB = { enabled = true }
	env.state.party[3] = { name = "PfCustomer", classFile = "PRIEST", guid = "Player-1-0019", isLeader = false }
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, 0, "PortalForeverDB.enabled suppresses auto-whisper even when LFG is active")
	eq(RT.getGroupReserveStatus().autoDetail, "Portal Forever", "Status reports Portal Forever suppression")
	_G.PortalForeverDB.enabled = false

	_G.SummonForeverDB = { enabled = true }
	env.state.party[4] = { name = "SfCustomer", classFile = "WARLOCK", guid = "Player-1-001A", isLeader = false }
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, 0, "SummonForeverDB.enabled suppresses auto-whisper")
	_G.SummonForeverDB = nil

	-- Third-party portal/summon addon or manual cast: casting Portal: Undercity (11418) outside dungeon suppresses auto-whisper for 180s
	env.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-Portal-1", 11418)
	env.state.party[5] = { name = "ThirdPartyBuyer", classFile = "MAGE", guid = "Player-1-001B", isLeader = false }
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, 0, "Outdoor Mage Portal cast suppresses auto-whisper for 180s (protects ANY portal/summon addon)")
	env.state.nowMono = env.state.nowMono + 200 -- cooldown expires; LFG listing still active

	-- 2d. Per-dungeon LFG matching: Non-dungeon LFG (Questing) & unmatched dungeon LFG (Stratholme) send 0 whispers!
	eq(ns.Core.matchLfgDungeonKey("Maraudon - Orange"), "maraudon", "matchLfgDungeonKey resolves winged LFG activity")
	eq(ns.Core.matchLfgDungeonKey("Lower Blackrock Spire"), "blackrockspire", "matchLfgDungeonKey resolves LBRS alias")
	eq(ns.Core.matchLfgDungeonKey("Questing - The Barrens"), nil, "matchLfgDungeonKey ignores non-dungeon LFG activities")

	env.state.lfgActivities = { 999 } -- Questing - The Barrens
	env.state.party = { { name = "OldHealer", classFile = "PRIEST", guid = "Player-1-0010", isLeader = false }, { name = "QuestBuddy", classFile = "DRUID", guid = "Player-1-001C", isLeader = false } }
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, 0, "Non-dungeon LFG (Questing) sends 0 auto-whispers")
	eq(RT.getGroupReserveStatus().autoReason, "lfg_nondungeon", "Status identifies non-dungeon LFG listing")

	env.state.lfgActivities = { 816 } -- Stratholme - Live (we only have BRD reserved -> 0 matching reserves!)
	env.state.party[3] = { name = "StratJoiner", classFile = "SHAMAN", guid = "Player-1-001D", isLeader = false }
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, 0, "LFG for Stratholme with only BRD reserved sends 0 auto-whispers")

	-- 2e. Multi-dungeon LFG: add Maraudon & BRS reserves; test single-match multi-LFG AND 2-dungeon multi-LFG (excluding BRS)!
	RT.toggleReserve({ itemID = 17742, name = "Phytoskin Spaulders", boss = "Razorlash", dungeonKey = "maraudon", dungeonName = "Maraudon" })
	RT.toggleReserve({ itemID = 12590, name = "Felstriker", boss = "Warchief Rend Blackhand", dungeonKey = "blackrockspire", dungeonName = "Blackrock Spire" })

	-- Listed for BRD + Scholomance (only BRD has a reserve) -> conditional "if we run Blackrock Depths" message!
	env.state.lfgActivities = { 811, 815 }
	local multiOneMsg = RT.formatReserveMessage("leader", nil, false, true)
	ok(multiOneMsg and multiOneMsg:find("if we run Blackrock Depths", 1, true) ~= nil, "Multi-dungeon LFG with 1 matching reserve labels 'if we run Blackrock Depths'")
	ok(multiOneMsg:find("Phytoskin", 1, true) == nil and multiOneMsg:find("Felstriker", 1, true) == nil, "Unlisted Maraudon & BRS reserves excluded from BRD+Scholo LFG")

	-- Listed for BRD + Maraudon + Scholomance (BRD & Maraudon match; BRS is NOT listed and excluded!)
	env.state.lfgActivities = { 811, 809, 815 }
	local multiTwoMsg = RT.formatReserveMessage("leader", nil, false, true)
	ok(multiTwoMsg and multiTwoMsg:find("Blackrock Depths:", 1, true) ~= nil and multiTwoMsg:find("Maraudon:", 1, true) ~= nil, "Multi-dungeon LFG groups matching reserves per dungeon")
	ok(multiTwoMsg:find("Felstriker", 1, true) == nil, "Unlisted BRS reserve excluded from BRD+Maraudon+Scholo LFG")
	ok(#multiTwoMsg <= 255, "Multi-dungeon reserve message respects 255-byte WoW chat limit")

	-- Single dungeon LFG (BRD only): Maraudon & BRS reserves are STRICTLY excluded!
	env.state.lfgActivities = { 811 }
	local singleLfgMsg = RT.formatReserveMessage("leader", nil, false, true)
	ok(singleLfgMsg and singleLfgMsg:find("Phytoskin", 1, true) == nil and singleLfgMsg:find("Felstriker", 1, true) == nil, "Single-dungeon LFG (BRD) strictly excludes Maraudon & BRS reserves")
	RT.removeReserve(17742)
	RT.removeReserve(12590)

	-- Clean reset of city test buyers so Step 3 tests LFG listing auto-whisper cleanly
	env.state.party = { { name = "OldHealer", classFile = "PRIEST", guid = "Player-1-0010", isLeader = false } }
	env.fire("GROUP_ROSTER_UPDATE")

	-- 3. Leader auto-whisper while Group Finder (LFG) listing is active: skips "Unknown", rate-limits 2nd joiner via 0.65s queue, never duplicates
	env.state.party[2] = { name = "Unknown", classFile = "MAGE", guid = "Player-1-0020", isLeader = false }
	env.state.party[3] = { name = "NewMage", classFile = "MAGE", guid = "Player-1-0021", isLeader = false }
	env.state.party[4] = { name = "NewRogue", classFile = "ROGUE", guid = "Player-1-0022", isLeader = false }
	env.fire("GROUP_ROSTER_UPDATE")
	eq(#env.state.sentChats, 1, "First new joiner whispered immediately while LFG is active; second waits in 0.65s rate-limit queue")
	eq(env.state.sentChats[1].channel, "WHISPER", "Leader auto-message uses WHISPER channel")
	eq(env.state.sentChats[1].target, "NewMage", "Sorted deterministic whisper to NewMage first (never Unknown)")
	ok(env.state.sentChats[1].msg:find(resBossName, 1, true) ~= nil, "Whisper includes boss name")
	ok(env.state.sentChats[1].msg:find("reserved", 1, true) ~= nil, "Whisper is in polite English")

	env.flushTimers()
	eq(#env.state.sentChats, 2, "Rate-limited 0.65s queue sends second whisper to NewRogue")
	eq(env.state.sentChats[2].target, "NewRogue", "Second queued whisper targets NewRogue")

	-- Repeated GROUP_ROSTER_UPDATE bursts must send ZERO duplicate whispers
	env.fire("GROUP_ROSTER_UPDATE")
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, 2, "Repeated GROUP_ROSTER_UPDATE never double-whispers same players")

	-- 4. Incoming CHAT_MSG_WHISPER reply tracking + O(1) ignore for unrelated senders
	local chatBefore = #env.chatLog
	env.fire("CHAT_MSG_WHISPER", "want to buy water?", "RandomStranger-Realm")
	eq(#env.chatLog, chatBefore, "Unrelated whispers bail out in O(1) with zero notifications")

	env.fire("CHAT_MSG_WHISPER", "sure np, all good!", "NewMage-Realm")
	env.fire("CHAT_MSG_WHISPER", "sorry no, I need it too", "NewRogue")
	local st1 = RT.getGroupReserveStatus()
	local mageSt, rogueSt
	for _, m in ipairs(st1.members) do
		if m.name == "NewMage" then mageSt = m end
		if m.name == "NewRogue" then rogueSt = m end
	end
	ok(mageSt and mageSt.status == "ok", "NewMage 'sure np' classified as ok")
	ok(rogueSt and rogueSt.status == "declined", "NewRogue 'sorry no I need it' classified as declined")

	-- 5. Leader Loot Rules announcement routes to PARTY in 5-man and RAID in raid!
	SlashCmdList["DUNGEONBOOKFOREVER"]("rules os")
	eq(ns.db.lootRuleSpec, "ms_os_need", "/dbf rules os switches spec rule to MS + OS Need")
	SlashCmdList["DUNGEONBOOKFOREVER"]("rules")
	eq(#env.state.sentChats, 3, "/dbf rules as leader announces to PARTY")
	eq(env.state.sentChats[3].channel, "PARTY", "Party loot rules sent to PARTY channel")
	ok(env.state.sentChats[3].msg:find("MS + OS Need", 1, true) ~= nil, "Party message includes MS + OS Need")
	ok(env.state.sentChats[3].msg:find("HR:", 1, true) ~= nil, "Party message appends active HR item")

	env.state.inRaid = true
	SlashCmdList["DUNGEONBOOKFOREVER"]("rules")
	eq(env.state.sentChats[4].channel, "RAID", "In a raid, /dbf rules automatically switches to RAID channel")
	SlashCmdList["DUNGEONBOOKFOREVER"]("hr party")
	eq(env.state.sentChats[5].channel, "RAID", "In a raid, /dbf hr party automatically switches to RAID channel")

	-- Right-click single-item Announce to Raid includes boss name & item link
	hojRow:GetScript("OnClick")(hojRow, "RightButton")
	local lm2 = _G.DungeonBookForeverLootMenu
	for _, b in ipairs(lm2._rows) do
		if b:IsShown() and b._key == "announceGroup" then b:GetScript("OnClick")(b); break end
	end
	eq(env.state.sentChats[6].channel, "RAID", "Context menu Announce sends to RAID when in raid")
	ok(env.state.sentChats[6].msg:find(resBossName, 1, true) ~= nil, "Single-item announce includes boss name")

	-- 6. Leave group -> session resets; Join another leader's party as Member
	env.state.inGroup = false
	env.state.inRaid = false
	env.state.playerIsLeader = false
	env.state.party = {}
	env.fire("GROUP_ROSTER_UPDATE")
	eq(RT.getGroupReserveStatus().inGroup, false, "Leaving group resets group reserve session")

	env.state.inGroup = true
	env.state.party = {
		{ name = "OtherLeader", classFile = "PALADIN", guid = "Player-1-0099", isLeader = true },
		{ name = "OtherDps", classFile = "HUNTER", guid = "Player-1-0100", isLeader = false },
	}
	local chatsBeforeJoin = #env.state.sentChats
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, chatsBeforeJoin, "Default reserveAutoMemberWhisper=false sends 0 unsolicited whispers")

	-- Member 1-click /dbf hr ask whispers leader in English, and /dbf rules asks Party!
	SlashCmdList["DUNGEONBOOKFOREVER"]("hr ask")
	env.flushTimers()
	eq(#env.state.sentChats, chatsBeforeJoin + 1, "/dbf hr ask whispers the party leader")
	eq(env.state.sentChats[#env.state.sentChats].channel, "WHISPER", "Ask leader uses WHISPER")
	eq(env.state.sentChats[#env.state.sentChats].target, "OtherLeader", "Ask leader targets actual party leader")
	ok(env.state.sentChats[#env.state.sentChats].msg:find("reserving", 1, true) ~= nil, "Member whisper asks to reserve item")

	SlashCmdList["DUNGEONBOOKFOREVER"]("rules")
	eq(env.state.sentChats[#env.state.sentChats].channel, "PARTY", "Member /dbf rules asks in PARTY chat")
	ok(env.state.sentChats[#env.state.sentChats].msg:find("MS > OS", 1, true) ~= nil, "Member party ask checks MS > OS vs MS + OS")

	env.fire("CHAT_MSG_WHISPER", "yes all yours", "OtherLeader")
	local stMem = RT.getGroupReserveStatus()
	ok(stMem.askedLeader and stMem.askedLeader.status == "ok", "Leader's 'yes all yours' reply updates askedLeader to ok")

	-- 7. Reserved Item Ninja-Need detection inside dungeon + Run HUD adaptive quick-action bar + strict dungeon reserve match
	env.state.lfgListed = false
	env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = true, "party", "Blackrock Depths", 230
	env.fire("PLAYER_ENTERING_WORLD")
	env.flushTimers()
	ok(RT.canAutoReserveNow(), "Inside a dungeon allows auto-reserve even without an LFG listing")
	-- Unrelated Maraudon reserve is NEVER included when strictDungeon=true inside BRD
	RT.toggleReserve({ itemID = 17742, name = "Phytoskin Spaulders", boss = "Razorlash", dungeonKey = "maraudon", dungeonName = "Maraudon" })
	local brdOnlyMsg = RT.formatReserveMessage("leader", nil, false, true)
	ok(brdOnlyMsg and brdOnlyMsg:find("Phytoskin Spaulders", 1, true) == nil, "Inside BRD, unrelated Maraudon reserve is excluded from auto-whisper")
	RT.removeReserve(17742)
	local run = RT.getActiveRun()
	local hud = _G.DungeonBookForeverRunFrame
	ok(hud and hud:IsShown() and hud._microBar and hud._microBar:IsShown() and hud._microRules and hud._microRules:IsShown(),
		"Minimal Run HUD shows subtle HR/Rules trigger in group without bloating height")
	hud._microRules:GetScript("OnClick")(hud._microRules)
	ok(hud._hrBar and hud._hrBar:IsShown(), "Clicking micro HR/Rules expands adaptive Reserve/Rules quick-action bar in group")
	local resItemLink = (env.state.itemCache[resItemID] and env.state.itemCache[resItemID][2])
		or ("|cff0070dd|Hitem:" .. tostring(resItemID) .. "::::::::60:::::::|h[Reserved Item]|h|r")
	env.fire("CHAT_MSG_LOOT", "Need Roll - 88 for " .. resItemLink .. " by OtherDps")
	env.fire("CHAT_MSG_LOOT", "Need Roll - 55 for " .. resItemLink .. " by TankLead")
	env.flushTimers()
	eq(#run.rolls, 1, "Roll on reserved item recorded")
	eq(run.rolls[1].ninjaLevel, 0, "Need on a reserved item is no ninja while the group was never told about it")
	RT.announceReserveToParty()
	env.fire("CHAT_MSG_LOOT", "Need Roll - 55 for " .. resItemLink .. " by TankLead")
	env.flushTimers()
	eq(run.rolls[1].ninjaLevel, 2, "Another player rolling Need on reserved [HR] item flagged as Hard Ninja (level 2)")
	ok(run.rolls[1].ninjaReason and run.rolls[1].ninjaReason:find("HR", 1, true) ~= nil, "Ninja reason identifies Reserved Item (HR)")

	-- 8. Reserves & Rules Book Tab (/dbf hr) renders cleanly with setup card, group rows, and reserved items
	SlashCmdList["DUNGEONBOOKFOREVER"]("hr")
	ok(g._extraPane and g._extraPane:IsShown(), "/dbf hr opens Reserves & Rules view in Dungeon Book")
	ok(g._extraPane._resSetup and g._extraPane._resSetup:IsShown(), "Setup card (Loot Rules + Templates) is shown")
	local tplIn, tplPos = g._extraPane._resSetup._ldrTplIn, nil
	tplIn.SetCursorPosition = function(_, pos) tplPos = pos end
	local tplWas = ns.db.reserveLeaderTemplate
	ns.db.reserveLeaderTemplate = "Another long text"
	ns.UI.updateDungeonGuide()
	eq(tplPos, 0, "The whisper box shows the start of its text")
	ns.db.reserveLeaderTemplate = tplWas
	ns.UI.updateDungeonGuide()
	ok(g._extraPane._resItemRows[1] and g._extraPane._resItemRows[1]:IsShown(), "Reserved item row rendered in Reserves panel")
	ok(g._extraPane._resGroupRows[1] and g._extraPane._resGroupRows[1]:IsShown(), "Group member status row rendered in Reserves panel")

	-- 9. Run HUD inline Boss Loot Drawer right-click opens DungeonBookForeverLootMenu too
	local av = hud._avatars and hud._avatars[1]
	ok(av and av:IsShown(), "Run HUD boss avatar shown for BRD")
	av:GetScript("OnClick")(av, "LeftButton")
	ok(hud._bossLootBox and hud._bossLootBox:IsShown(), "Clicking Run HUD boss avatar opens inline boss loot drawer")
	local hudLootRow = hud._bossLootRows and hud._bossLootRows[1]
	ok(hudLootRow and hudLootRow:IsShown(), "Run HUD inline boss loot row visible")
	hudLootRow:GetScript("OnClick")(hudLootRow, "RightButton")
	ok(_G.DungeonBookForeverLootMenu and _G.DungeonBookForeverLootMenu:IsShown(), "Right-click on Run HUD boss loot row opens Loot context menu")
	RunUI.closeLootMenu()

	-- 10. Auto-ask rules + auto-whisper leader on fresh group join (when toggled ON)
	env.state.inGroup, env.state.inRaid, env.state.playerIsLeader, env.state.party = false, false, false, {}
	env.fire("GROUP_ROSTER_UPDATE")
	ns.db.reserveAutoMemberWhisper = true
	ns.db.reserveAutoAskRules = true
	local cAutoMem = #env.state.sentChats
	env.state.inGroup = true
	env.state.inRaid = true
	env.state.party = {
		{ name = "RaidLeadTwo", classFile = "WARRIOR", guid = "Player-1-0201", isLeader = true },
	}
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, cAutoMem + 2, "Joining raid with auto-member + auto-rules sends 1 RAID rules ask + 1 WHISPER to leader")
	local sawRaidAsk, sawLeadWhisp = false, false
	for idx = cAutoMem + 1, #env.state.sentChats do
		local sc = env.state.sentChats[idx]
		if sc.channel == "RAID" and sc.msg:find("MS > OS", 1, true) then sawRaidAsk = true end
		if sc.channel == "WHISPER" and sc.target == "RaidLeadTwo" then sawLeadWhisp = true end
	end
	ok(sawRaidAsk and sawLeadWhisp, "Auto-join sent both RAID loot rules question and leader WHISPER")

	-- 11. Leader auto Party/Raid announce on joiner coalesces & respects 15s anti-spam cooldown
	env.state.inGroup, env.state.inRaid, env.state.playerIsLeader, env.state.party = false, false, true, {}
	env.fire("GROUP_ROSTER_UPDATE")
	ns.db.reserveAutoPartyAnnounce = true
	ns.db.reserveAutoLeaderWhisper = false
	env.state.nowMono = 2000
	local cAutoLdr = #env.state.sentChats
	env.state.inGroup = true
	env.state.party = {
		{ name = "JoinerOne", classFile = "MAGE", guid = "Player-1-0301", isLeader = false },
	}
	env.fire("GROUP_ROSTER_UPDATE")
	env.state.party[2] = { name = "JoinerTwo", classFile = "PRIEST", guid = "Player-1-0302", isLeader = false }
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, cAutoLdr + 1, "Two simultaneous joiners coalesce into 1 Party Loot Rules + HR announcement")
	eq(env.state.sentChats[#env.state.sentChats].channel, "PARTY", "Coalesced leader announcement sent to PARTY")
	env.state.nowMono = 2005
	env.state.party[3] = { name = "JoinerThree", classFile = "HUNTER", guid = "Player-1-0303", isLeader = false }
	env.fire("GROUP_ROSTER_UPDATE")
	env.flushTimers()
	eq(#env.state.sentChats, cAutoLdr + 1, "15s cooldown prevents spamming Party when another player joins 5s later")

	-- 12. Cards Gallery artwork crop skips "WORLD OF WARCRAFT" header & uses taller 122px cards
	g._tabs.dungeon:GetScript("OnClick")(g._tabs.dungeon)
	local c1 = g._cards and g._cards[1]
	ok(c1 and c1:IsShown(), "Cards Gallery card visible")
	eq(c1:GetHeight(), 122, "Dungeon card height upgraded to 122px for clear artwork")
	ok(c1._art and c1._art._tc and c1._art._tc[3] >= 0.24, "Card art crops below the top Warcraft logo (v1 >= 0.24)")

	-- 13. Per-character Run History migration only imports matching character's runs (never other alts!)
	ns.charDb.runHistory = {}
	ns.charDb.runHistoryMigrated = nil
	ns.db.runHistory = {
		{ id = "r1", dungeonName = "Ragefire Chasm", charName = "LowLevelAlt", duration = 120 },
		{ id = "r2", dungeonName = "Blackrock Depths", charName = "TankLead", duration = 900 },
	}
	RT.init()
	local hist = RT.getRunHistory()
	eq(#hist, 1, "Per-character migration imports ONLY current character's runs")
	eq(hist[1].dungeonName, "Blackrock Depths", "Imported run belongs to TankLead, skipping LowLevelAlt")
end

-- ---------------------------------------------------------------------------------------------
-- Scenario 8: Cross-zone same-continent distance (Core.estimateLocDistance + /dbf from Orgrimmar)
do
	local env = makeEnv({ forever = true, faction = "Horde", level = 15 })
	env.state.playerMap = 1454 -- Orgrimmar (Kalimdor, continent 1)
	env.state.px, env.state.py = 0.4987, 0.6336
	local ns = env.ns

	-- Direct regression check: Core.estimateLocDistance across different zones on the SAME continent
	-- (previously `local c2, x2, y2 = c1 and Core.getWorldPos(...) or nil` truncated x2/y2 to nil -> crash)
	local tierSameCont, ydSameCont = ns.Core.estimateLocDistance({ mapID = 1412, nx = 0.3335, ny = 0.2254 })
	eq(tierSameCont, 1, "Different zone on same continent returns tier 1")
	ok(type(ydSameCont) == "number" and ydSameCont > 0, "Cross-zone same-continent distance computes numeric yards without nil x2 crash")

	-- Cross-continent still returns tier 2, nil yards
	local tierOtherCont, ydOtherCont = ns.Core.estimateLocDistance({ mapID = 1458, nx = 0.562, ny = 0.918 })
	eq(tierOtherCont, 2, "Different continent returns tier 2")
	eq(ydOtherCont, nil, "Different continent has nil yards")

	-- Opening Dungeon Book via /dbf in Orgrimmar with Ragefire Chasm quests across Orgrimmar/Thunder Bluff/Undercity
	ns.db.dungeonGuideView = "list"
	SlashCmdList["DUNGEONBOOKFOREVER"]("")
	local g = _G.DungeonBookForeverFrame
	ok(g and g:IsShown(), "/dbf opens Dungeon Book cleanly from Orgrimmar with cross-zone quests")
	for _, line in ipairs(env.chatLog or {}) do
		ok(not line:find("Error (/dbf)", 1, true), "No slash command error printed: " .. tostring(line))
	end
end

-- ---------------------------------------------------------------------------------------------
-- Scenario 9: Tarnished Undermine Reals, Track Reals (74 Daily Bosses), Tier Sets,
--             29-Step Tier 0.5 Chain, Tier 1 Token Quests, Only-for-Me Filter & Item Wishlist
do
	local env = makeEnv({
		forever = true, level = 60, faction = "Horde", playerClass = "MAGE",
		currencies = { [3469] = { quantity = 80, maxQuantity = 165, iconFileID = 133799, name = "Tarnished Undermine Real" } },
		completedQuests = {
			[83937] = true, [83946] = true, -- 2 BRD daily Real bosses killed today
			[84157] = true,                 -- Mage Horde Step 1 (An Earnest Proposition) completed
		},
		ownedItems = { [16686] = 1, [279031] = 1 }, -- Owns Magister's Crown + 1 Warden Helm Token
	})
	env.state.itemCache[272393] = {
		"Magician's Cord", "|cffa335ee|Hitem:272393::::::::60:::::::|h[Magician's Cord]|h|r",
		4, 65, 60, "Armor", "Cloth", 1, "INVTYPE_WAIST", 236919, 0, 4, 1, 1,
	}
	env.state.itemCache[16686] = {
		"Magister's Crown", "|cff0070dd|Hitem:16686::::::::60:::::::|h[Magister's Crown]|h|r",
		3, 62, 57, "Armor", "Cloth", 1, "INVTYPE_HEAD", 132768, 0, 4, 1, 1,
	}
	local ns = env.ns
	local Core = ns.Core

	-- 1. Undermine Reals currency & Booty Bay vendor + Only-for-me class filter
	SlashCmdList["DUNGEONBOOKFOREVER"]("reals")
	local g = _G.DungeonBookForeverFrame
	ok(g and g:IsShown() and g._endgamePane and g._endgamePane:IsShown(), "/dbf reals opens Undermine Reals view")
	local ep = g._endgamePane
	ok(ep._realsBar:IsShown(), "Undermine Reals top bar visible")
	ok(ep._realsBar._title:GetText():find("80 / 165", 1, true) ~= nil, "Live Tarnished Undermine Real count (80 / 165) displayed")
	local allVis, cordIcon = 0, nil
	for _, c in ipairs(ep._vendorCards) do
		if c:IsShown() then
			allVis = allVis + 1
			if c._tipInfo and c._tipInfo.itemID == 272393 then cordIcon = c._ico:GetTexture() end
		end
	end
	eq(allVis, 36, "All 36 Pix Xizzix vendor items rendered in 2-column grid")
	eq(cordIcon, 236919, "Undermine Real vendor card renders real item icon (not question mark)")

	-- Enable "Only for me" as MAGE -> hides Plate/Mail/Leather belts & Relics, keeps Cloth/Rings/Cloaks/Trinkets/Crate
	ep._realsBar._onlyChk:SetChecked(true)
	ep._realsBar._onlyChk:GetScript("OnClick")(ep._realsBar._onlyChk)
	local mageVis = 0
	for _, c in ipairs(ep._vendorCards) do if c:IsShown() then mageVis = mageVis + 1 end end
	ok(mageVis > 10 and mageVis < 20, "Only-for-me filter narrows 36 items down to Mage-usable items (" .. tostring(mageVis) .. ")")
	ok(Core.isItemUsableByClass(272393, "Waist", 1, nil, "MAGE"), "Magician's Cord usable by Mage")
	ok(not Core.isItemUsableByClass(272394, "Waist", 1, "PRIEST", "MAGE"), "Priest-only Penitent's Cinch filtered out for Mage")
	ok(not Core.isItemUsableByClass(272427, "Relic", 8, "DRUID", "MAGE"), "Druid Idol filtered out for Mage")

	-- Click Pix Xizzix Booty Bay banner -> drops Blizzard pin + custom pin in Stranglethorn Vale (1434)
	env.state.blizzWaypoints = {}
	ep._npcBanner:GetScript("OnClick")(ep._npcBanner)
	eq(#env.state.blizzWaypoints, 1, "Clicking Pix Xizzix Booty Bay banner drops map waypoint")
	eq(env.state.blizzWaypoints[1].uiMapID, 1434, "Booty Bay waypoint targets Stranglethorn Vale (1434)")
	g:Show()

	-- Toggle Track Reals (74 daily bosses across 8 dungeons, 2 BRD bosses completed today)
	ep._realsBar._trackBtn:GetScript("OnClick")(ep._realsBar._trackBtn)
	local daily = Core.getDailyRealsProgress()
	eq(daily.bossTotal, 74, "Track Reals reports 74 daily Real bosses")
	ok(_G.DungeonBookForeverFrame._filterLabel:GetText():find("(2/" .. daily.bossTotal .. ")", 1, true), "The page title shows today's Real progress")
	eq(daily.killedTotal, 2, "Track Reals detects 2 completed daily BRD bosses via IsQuestFlaggedCompleted")

	-- 2. Tier Sets (/dbf tiers) -> defaults to Mage (Magister's, Sorcerer's, Manaflare) with real icons, async item loading & owned badge
	SlashCmdList["DUNGEONBOOKFOREVER"]("tiers")
	ok(ep._tiersBar:IsShown(), "/dbf tiers opens Tier Sets view")
	ok(ep._tiersBar._chainBtn._label:GetText():find("1/29", 1, true) ~= nil, "Tier 0.5 Quest Chain button displays live 1/29 progress")
	local foundCrownCard, crownIcon, t1ChestCard = false, nil, nil
	for _, tc in ipairs(ep._tierCards) do
		if tc:IsShown() and tc._tipInfo then
			if tc._tipInfo.itemID == 16686 then
				foundCrownCard = true
				crownIcon = tc._ico:GetTexture()
				ok(tc._badge:GetText():find("OK", 1, true) ~= nil, "Owned Magister's Crown shows green OK badge on Tier card")
			elseif tc._tipInfo.itemID == 280450 then
				t1ChestCard = tc
			end
		end
	end
	ok(foundCrownCard, "Mage Tier 0 Magister's Crown card rendered in visual grid")
	eq(crownIcon, 132768, "Tier card displays real item icon from C_Item instead of question mark")
	local dispA = Core.getItemDisplayInfo(16686, "Magister's Crown", 3)
	local dispB = Core.getItemDisplayInfo(16686, "Magister's Crown", 3)
	ok(dispA ~= nil and dispA == dispB, "Cached numeric Core.getItemDisplayInfo reuses pooled table (zero GC churn)")
	ok(t1ChestCard ~= nil, "Forever Tier 1 Manaflare Chest card rendered")
	eq(env.state.requestedItems[280450], 1, "Uncached Forever Tier 1 item requests server data via RequestLoadItemDataByID once")
	-- Simulate server GET_ITEM_INFO_RECEIVED for 280450 -> coalesced redraw fills live icon & live name
	env.state.itemCache[280450] = {
		"Manaflare Robes", "|cffa335ee|Hitem:280450::::::::60:::::::|h[Manaflare Robes]|h|r",
		4, 71, 60, "Armor", "Cloth", 1, "INVTYPE_ROBE", 132690, 0, 4, 1, 1,
	}
	env.fire("GET_ITEM_INFO_RECEIVED", 280450, true)
	env.flushTimers()
	local t1UpdatedIcon, t1UpdatedName = nil, nil
	for _, tc in ipairs(ep._tierCards) do
		if tc:IsShown() and tc._tipInfo and tc._tipInfo.itemID == 280450 then
			t1UpdatedIcon = tc._ico:GetTexture()
			t1UpdatedName = tc._name:GetText()
			break
		end
	end
	eq(t1UpdatedIcon, 132690, "GET_ITEM_INFO_RECEIVED updates Tier 1 card with live item icon")
	ok(t1UpdatedName and t1UpdatedName:find("Manaflare Robes", 1, true) ~= nil, "GET_ITEM_INFO_RECEIVED updates Tier 1 card with live client item name")

	-- Open Tier 0.5 Quest Chain (29 steps) -> Horde Mage step 1 DONE, step 2 NEXT
	ep._tiersBar._chainBtn:GetScript("OnClick")(ep._tiersBar._chainBtn)
	ok(_G.DungeonBookForeverFrame._filterLabel:GetText():find("(1/29)", 1, true), "The page title shows the chain's progress, not a bare number")
	local ch = Core.getT05ChainProgress("MAGE")
	eq(ch.total, 29, "Tier 0.5 Quest Chain has 29 steps")
	eq(ch.done, 1, "Tier 0.5 Quest Chain reflects 1/29 completed")
	eq(ch.steps[1].status, "done", "Step 1 An Earnest Proposition marked done")
	eq(ch.steps[2].status, "next", "Step 2 A Supernatural Device marked next")
	eq(ch.steps[1].npc, "Mokvar", "Horde Tier 0.5 chain points to Mokvar in Orgrimmar")

	-- Open Tier 1 Token Quests (Loren Ravenlock in Mount Hyjal, Warden group for Mage, 1 Helm token owned!)
	ep._tiersBar._tokensBtn:GetScript("OnClick")(ep._tiersBar._tokensBtn)
	local t1 = Core.getT1TokenStatus("MAGE")
	eq(t1.group, "WARDEN", "Mage belongs to Warden Tier 1 token group")
	eq(t1.slots[1].ownedTokens, 1, "Detected 1 owned Corrupted Helm of the Warden token")
	eq(t1.slots[1].boss, "Onyxia", "Helm token boss resolved to Onyxia")

	-- 3. Class Selector Dropdown opens & switches to Warrior (Esc-closable)
	ep._tiersBar._classBtn:GetScript("OnClick")(ep._tiersBar._classBtn)
	local cm = _G.DungeonBookForeverClassMenu
	ok(rawget(cm, "_solidBack") ~= nil, "The class menu has a solid background, nothing behind it shows through")
	ok(cm and cm:IsShown(), "Show Classes dropdown opens")
	for _, b in ipairs(cm._rows) do
		if b._classKey == "WARRIOR" then b:GetScript("OnClick")(b); break end
	end
	ok(not cm:IsShown(), "Selecting Warrior closes Class dropdown")
	ok(ep._tiersBar._classBtn._label:GetText():find("Warrior", 1, true) ~= nil, "Class selector switched to Warrior")

	-- 4. Per-character Item Wishlist (Favourite Items ★) via Core.toggleItemFav & Favourites view
	ok(Core.toggleItemFav({ itemID = 272393, name = "Magician's Cord", quality = 4, cost = 100, src = "Pix Xizzix" }), "Magician's Cord added to item wishlist")
	ok(Core.isItemFav(272393), "Core.isItemFav returns true")
	g._tabs.fav:GetScript("OnClick")(g._tabs.fav)
	ok(g._favItemsBtn and g._favItemsBtn:IsShown(), "Favourites orb shows Fav Items (1) toggle button")
	g._favItemsBtn:GetScript("OnClick")(g._favItemsBtn)
	ok(ep._favBar:IsShown(), "Clicking Fav Items opens Favourite Items Wishlist pane")
	ok(ep._listRows[1] and ep._listRows[1]:IsShown() and ep._listRows[1]._left:GetText():find("Magician's Cord", 1, true) ~= nil, "Wishlisted item rendered cleanly")

	-- 5. Classic Era hides Undermine Reals orb & T1 Token Quests, shows Classic Tier 0 + 0.5 + 1 + 2!
	local envE = makeEnv({ forever = false, level = 60, faction = "Alliance", playerClass = "MAGE" })
	SlashCmdList["DUNGEONBOOKFOREVER"]("tiers")
	local gE = _G.DungeonBookForeverFrame
	ok(gE._tabs.reals and not gE._tabs.reals:IsShown(), "Classic Era hides Forever-only Undermine Reals orb")
	ok(gE._endgamePane._tiersBar._tokensBtn and not gE._endgamePane._tiersBar._tokensBtn:IsShown(), "Classic Era hides Forever T1 Token Quests button")
	local eraSets = envE.ns.Core.getTierSetsForClass("MAGE")
	eq(#eraSets, 4, "Classic Era Mage shows Tier 0, Tier 0.5, Tier 1 (MC) and Tier 2 (BWL/Ony)")
end

-- 14. Names, accusations and outgoing chat: nobody innocent is written to, flagged or reported
do
	print("Scenario 14: names, fair flags, safe chat")
	local LINK = "|cff0070dd|Hitem:17742::::::::60:::::::|h[Phytoskin Spaulders]|h|r"
	local function menuKeys(frame)
		local keys = {}
		for _, b in ipairs(frame._rows) do if b:IsShown() and b._key then keys[b._key] = b end end
		return keys
	end
	local function inGroup(env, list, leader)
		env.state.inGroup, env.state.party, env.state.playerIsLeader = true, list, leader == true
		env.fire("GROUP_ROSTER_UPDATE")
	end
	local function enter(env)
		env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = true, "party", "Maraudon", 349
		env.fire("PLAYER_ENTERING_WORLD", false, false)
		env.flushTimers()
	end

	-- WoW Forever: UnitName's second value is a surname
	local env = makeEnv({ forever = true, level = 50, faction = "Alliance", playerClass = "MAGE" })
	local ns = env.ns
	local RT, RunUI = ns.RunTracker or ns.RT, ns.RunUI
	ns.db.reserveAutoLeaderWhisper = false
	inGroup(env, {
		{ name = "Bora", realm = "Stone", classFile = "WARRIOR", guid = "Player-1-000000B1" },
		{ name = "Bora", realm = "River", classFile = "PRIEST", guid = "Player-1-000000B2" },
	}, true)
	eq(RT.lookupRoster("Bora River").guid, "Player-1-000000B2", "Forever: the surname tells two Boras apart")
	eq(RT.lookupRoster("Bora"), nil, "Forever: a first name two players share names nobody")
	RT.addToBlacklist({ name = "Bora Stone" })
	ok(RT.isBlacklisted("Bora Stone", "Player-1-000000B1"), "The blacklisted player is found")
	eq(RT.isBlacklisted("Bora River", "Player-1-000000B2"), nil, "Another player with the same first name is not blacklisted")
	eq(RT.isBlacklisted("Bora Stone", "Player-1-0000FFFF"), nil, "Both GUIDs known and different: another player")

	-- Whisper Target writes to the target only
	local item = { itemID = 17742, name = "Phytoskin Spaulders", boss = "Razorlash", dungeonKey = "maraudon", dungeonName = "Maraudon" }
	env.state.playerIsLeader = false
	env.state.target = nil
	env.fire("GROUP_ROSTER_UPDATE")
	RunUI.openLootMenu(nil, item)
	ok(not menuKeys(_G.DungeonBookForeverLootMenu).whisperTarget, "No target: the menu offers no whisper to a target")
	env.state.target = { name = "Mira", realm = "Vale", guid = "Player-1-000000C1", classFile = "ROGUE", isPlayer = true }
	RunUI.openLootMenu(nil, item)
	local before = #env.state.sentChats
	local wt = menuKeys(_G.DungeonBookForeverLootMenu).whisperTarget
	ok(wt, "A targeted player can be whispered")
	wt:GetScript("OnClick")(wt)
	env.flushTimers()
	eq(#env.state.sentChats, before + 1, "Whisper Target sends one message")
	eq(env.state.sentChats[#env.state.sentChats].target, "Mira Vale", "Whisper Target uses first name and surname")
	eq(env.state.sentChats[#env.state.sentChats].msg:find("I formed this group", 1, true), nil, "A member does not speak as the leader")

	-- Own Need on an own reserved item is no ninja; an open roll accuses nobody
	enter(env)
	RT.toggleReserve(item)
	RT.announceReserveToParty()
	local run = RT.getActiveRun()
	env.fire("CHAT_MSG_LOOT", "Need Roll - 88 for " .. LINK .. " by " .. env.state.playerName)
	env.flushTimers()
	eq(run.rolls[1].ninjaLevel, 0, "Own Need on an own reserved item is not flagged")
	RunUI.openRollMenu(nil, run.rolls[1], "Maraudon")
	local keys = menuKeys(_G.DungeonBookForeverRollMenu)
	ok(not keys.flag and not keys.blacklist and not keys.ignore and not keys.blizzReport, "An open roll offers nobody to flag, blacklist, ignore or report")
	ok(RT.buildProofMessage(run.rolls[1], nil, true):find("Still rolling", 1, true), "An open roll is not called 'All Passed'")
	env.fire("CHAT_MSG_LOOT", "Need Roll - 91 for " .. LINK .. " by Bora River")
	env.flushTimers()
	eq(run.rolls[1].ninjaPlayer, "Bora River", "Another player's Need on an announced reserve is flagged")

	-- A group line waits for the player's yes, and has no lone "|"
	RunUI.openRollMenu(nil, run.rolls[1], "Maraudon")
	before = #env.state.sentChats
	local party = menuKeys(_G.DungeonBookForeverRollMenu).party
	party:GetScript("OnClick")(party)
	eq(#env.state.sentChats, before, "Sharing proof asks first")
	env.state.confirms[#env.state.confirms].accept()
	eq(#env.state.sentChats, before + 1, "Sharing proof sends after the yes")
	for _, c in ipairs(env.state.sentChats) do
		ok(not c.msg:find("|%s") and not c.msg:find("|$"), "No lone '|' in outgoing chat: " .. c.msg)
	end
	env.state.chatLocked = true
	before = #env.state.sentChats
	eq(RT.sendChatProof("test", "PARTY"), false, "Nothing is sent while the game locks chat")
	eq(#env.state.sentChats, before, "Locked chat gets no message")
	env.state.chatLocked = false

	-- The Expose dialog acts on the shown player, and keeps what the player typed
	RunUI.openExposeDialog(run.rolls[1], nil, "Maraudon")
	local d = _G.DungeonBookForeverExposeFrame
	d._msgBox:SetText("my own words")
	d._blBtn:GetScript("OnClick")(d._blBtn)
	eq(d._msgBox:GetText(), "my own words", "Blacklist in the dialog keeps the edited message")
	local rec = RT.isBlacklisted("Bora River", "Player-1-000000B2")
	ok(rec and rec.rollVal == 91 and rec.guid == "Player-1-000000B2", "The blacklist record has that player's own roll and GUID")

	-- Two copies of one item are two rolls
	env.state.activeRollInfo[501] = { name = "Phytoskin Spaulders", quality = 3, link = LINK }
	env.state.activeRollInfo[502] = { name = "Phytoskin Spaulders", quality = 3, link = LINK }
	local nRolls = #run.rolls
	env.fire("START_LOOT_ROLL", 501)
	env.fire("START_LOOT_ROLL", 502)
	ok(#run.rolls >= nRolls + 1 and run.rolls[#run.rolls].rollID == 502, "Two identical drops are two rolls")
	ok(run.rolls[#run.rolls - 1].rollID == 501, "The first copy keeps its own number")

	-- Another copy of the same dungeon is another run
	local firstRun = run.id
	env.state.target = { name = "Razorlash", guid = "Creature-0-1-349-77-12258-0000000001", isPlayer = false }
	env.fire("PLAYER_TARGET_CHANGED")
	eq(RT.getActiveRun(), run, "The first creature only teaches the copy's number")
	env.state.target = { name = "Razorlash", guid = "Creature-0-1-349-78-12258-0000000002", isPlayer = false }
	env.fire("PLAYER_TARGET_CHANGED")
	ok(RT.getActiveRun() ~= run and #RT.getActiveRun().rolls == 0, "A creature of another copy starts a new run (" .. tostring(firstRun) .. ")")

	-- Clearing the history asks first
	SlashCmdList["DUNGEONBOOKFOREVER"]("history")
	local ep = _G.DungeonBookForeverFrame._extraPane
	local had = #RT.getRunHistory()
	ok(had > 0, "The finished run is in the history")
	ep._runsBar._clrBtn:GetScript("OnClick")(ep._runsBar._clrBtn)
	eq(#RT.getRunHistory(), had, "Clear History asks first")
	env.state.confirms[#env.state.confirms].accept()
	eq(#RT.getRunHistory(), 0, "Clear History clears after the yes")

	-- A name added by hand has no roll to show
	RT.addToBlacklist({ name = "Handmade" })
	SlashCmdList["DUNGEONBOOKFOREVER"]("blacklist")
	for _, r in ipairs(ep._blRows) do
		if r:IsShown() and r._rec.name == "Handmade" then ok(not r._expBtn:IsShown(), "No Expose without a recorded roll") end
	end

	-- After a relog the first full group list is no crowd of newcomers
	local env2 = makeEnv({ forever = true, level = 50, faction = "Alliance", playerClass = "MAGE" })
	local RT2 = env2.ns.RunTracker or env2.ns.RT
	RT2.toggleReserve(item)
	env2.state.inInstance, env2.state.instType, env2.state.instName, env2.state.instId = true, "party", "Maraudon", 349
	env2.state.inGroup, env2.state.playerIsLeader = true, true
	env2.state.party = { { name = "Unknown", guid = "Player-1-D1" }, { name = "Unknown", guid = "Player-1-D2" } }
	env2.fire("PLAYER_ENTERING_WORLD", true, false)
	env2.state.party = { { name = "Ada", realm = "Moss", guid = "Player-1-D1" }, { name = "Unknown", guid = "Player-1-D2" } }
	env2.fire("GROUP_ROSTER_UPDATE")
	env2.state.party[2] = { name = "Cem", realm = "Fern", guid = "Player-1-D2" }
	env2.fire("GROUP_ROSTER_UPDATE")
	env2.flushTimers()
	eq(#env2.state.sentChats, 0, "Members who were here before the relog get no whisper")

	-- Classic Era: the second value is a realm
	local envE = makeEnv({ forever = false, level = 50, faction = "Alliance", playerClass = "MAGE" })
	_G.GetRealmName = function() return "Firemaw" end
	local RTE = envE.ns.RunTracker or envE.ns.RT
	inGroup(envE, { { name = "Grom", realm = "Living Flame", classFile = "WARRIOR", guid = "Player-9-E1" } }, true)
	RTE.addToBlacklist({ name = "Grom" })
	eq(RTE.isBlacklisted("Grom-LivingFlame"), nil, "Era: the same name on another realm is another player")
	ok(RTE.isBlacklisted("Grom-Firemaw"), "Era: our own realm behind the name changes nothing")
	eq(RTE.getGroupReserveStatus().members[1].fullName, "Grom-LivingFlame", "Era: whispers carry the realm")
	_G.GetRealmName = nil
end

-- ---------------------------------------------------------------------------------------------
-- Scenario 15: The game's Edit Mode, with the real LibEditMode: the tracker and the run window
do
	print("Scenario 15: Edit Mode")
	local layouts = { active = 1, own = {} }
	-- Frames that know where they are from their first anchor, in their own units, as the game's
	local function geometry(f, tmpl)
		local function rect(self) -- left, bottom, width, height in UIParent's units
			if self == _G.UIParent or self._name == "UIParent" then return 0, 0, 1920, 1080 end
			if self._allPoints and #self._points == 0 then return rect(self._parent or _G.UIParent) end
			local p = self._points[1] or { "CENTER" }
			local point, rel, relPoint, x, y = p[1], p[2], p[3], p[4], p[5]
			if type(rel) == "number" then rel, relPoint, x, y = nil, nil, p[2], p[3] end
			local rl, rb, rw, rh = rect(type(rel) == "table" and rel or self._parent or _G.UIParent)
			relPoint = type(relPoint) == "string" and relPoint or point
			local k, w, h = self:GetScale(), 0, 0
			w, h = self._w * k, self._h * k
			local function at(pt, l, b, ww, hh)
				return pt:find("LEFT") and l or pt:find("RIGHT") and l + ww or l + ww / 2,
					pt:find("BOTTOM") and b or pt:find("TOP") and b + hh or b + hh / 2
			end
			local ax, ay = at(relPoint, rl, rb, rw, rh)
			local ox, oy = at(point, 0, 0, w, h)
			return ax + (x or 0) * k - ox, ay + (y or 0) * k - oy, w, h
		end
		function f:GetRect()
			local k = self:GetEffectiveScale()
			local l, b, w, h = rect(self)
			return l / k, b / k, w / k, h / k
		end
		function f:GetEffectiveScale() return self:GetScale() end
		function f:GetSize() local _, _, w, h = self:GetRect() return w, h end
		function f:GetLeft() return (self:GetRect()) end
		function f:GetRight() local l, _, w = self:GetRect() return l + w end
		function f:GetTop() local _, b, _, h = self:GetRect() return b + h end
		function f:GetBottom() local _, b = self:GetRect() return b end
		if type(tmpl) == "string" and tmpl:find("^EditModeSystemSelection") then
			f.parent = f._parent
			function f:ShowHighlighted() self.isSelected = false self:Show() end
			function f:ShowSelected() self.isSelected = true self:Show() end
		end
		-- The rest of the game's methods do nothing here
		setmetatable(f, { __index = function(_, k)
			if type(k) == "string" and k:match("^%u%l+%u") and (k:match("^Set") or k:match("^Get") or k:match("^Register")
				or k:match("^Unregister") or k:match("^Clear") or k:match("^Mark")) then return function() end end
			if k == "Layout" or k == "SetupMenu" then return function() end end
		end })
	end
	local function game()
		_G.table.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
		_G.securecallfunction = function(fn, ...) return fn(...) end
		_G.Mixin = function(t, ...)
			for _, m in ipairs({ ... }) do for k, v in pairs(m) do t[k] = v end end
			return t
		end
		_G.CopyTable = function(t)
			local c = {}
			for k, v in pairs(t) do c[k] = type(v) == "table" and _G.CopyTable(v) or v end
			return c
		end
		_G.GenerateClosure = function(fn, a) return function(...) return fn(a, ...) end end
		_G.IsAltKeyDown = function() return false end
		_G.Enum.EditModeSettingDisplayType = { Dropdown = 0, Checkbox = 1, Slider = 2 }
		_G.EDIT_MODE_MODERN_SYSTEM_MAP = {}
		_G.HEADER_COLON, _G.RESET_TO_DEFAULT, _G.HUD_EDIT_MODE_RESET_POSITION = ":", "Reset To Default", "Reset Position"
		_G.EventRegistry = { _cb = {} }
		function _G.EventRegistry:RegisterCallback(ev, fn, owner)
			self._cb[ev] = self._cb[ev] or {}
			table.insert(self._cb[ev], function(...) fn(owner, ...) end)
		end
		_G.EventRegistry.RegisterFrameEventAndCallback = _G.EventRegistry.RegisterCallback
		function _G.EventRegistry:TriggerEvent(ev, ...) for _, fn in ipairs(self._cb[ev] or {}) do fn(...) end end
		_G.C_EditMode = { GetLayouts = function()
			local l = {}
			for i, n in ipairs(layouts.own) do l[i] = { layoutName = n } end
			return { activeLayout = layouts.active, layouts = l }
		end }
		-- The dialog's widgets are the game's own templates: here they only take what they are given
		_G.CreateUnsecuredObjectPool = function()
			return {
				Acquire = function()
					local o = _G.CreateFrame("Frame")
					function o:SetParent() end
					function o:SetOnClickHandler(fn) self._click = fn end
					function o:Setup(data) self._data = data end
					return o, true
				end,
				ReleaseAll = function() end,
			}
		end
		_G.EditModeManagerFrame = _G.CreateFrame("Frame", "EditModeManagerFrame")
		_G.EditModeManagerFrame:Hide()
		_G.EditModeManagerFrame.SelectSystem = function() end
		_G.EditModeManagerFrame.ShowNewLayoutDialog = function() end
		_G.EditModeManagerFrame.ClearSelectedSystem = function() end
		_G.EditModeManagerFrame.IsSnapEnabled = function() return true end
		_G.EditModeSystemSettingsDialog = _G.CreateFrame("Frame", "EditModeSystemSettingsDialog")
	end
	local function near(a, b, msg) ok(type(a) == "number" and math.abs(a - b) < 0.01, msg .. ": got=" .. tostring(a) .. " want=" .. tostring(b)) end
	-- Left and top edge on the screen
	local function corner(f)
		local l, b, _, h = f:GetRect()
		local k = f:GetScale()
		return l * k, (b + h) * k
	end
	local function useLayout(env, i)
		layouts.active = i
		_G.EventRegistry:TriggerEvent("EDIT_MODE_LAYOUTS_UPDATED", _G.C_EditMode.GetLayouts())
		env.flushTimers()
	end
	local function login(opts)
		opts.level, opts.editMode, opts.editGame = 60, geometry, game
		opts.faction = "Alliance"
		layouts.active, layouts.own = 1, opts.layouts or {}
		return makeEnv(opts)
	end

	for _, forever in ipairs({ true, false }) do
		local env = login({ forever = forever, db = { lang = "en", dungeonTrackerPoint = { "TOPRIGHT", "BOTTOMLEFT", 900, 700 } }, layouts = { "Raid" } })
		local ns, lem = env.ns, env.ns.LibEditMode
		for _, m in ipairs(env.chatLog) do ok(not tostring(m):find("Error", 1, true), "no error at login: " .. tostring(m)) end
		local tracker, run = _G.DungeonBookForeverTracker, _G.DungeonBookForeverRunFrame
		ok(lem.frameSelections[tracker] and lem.frameSelections[run], "Both windows have a box in Edit Mode")
		eq(lem.frameSelections[tracker].system:GetSystemName(), "Dungeon Book: Dungeon tracker", "The box has its name")
		useLayout(env, 1)
		near(tracker:GetRight(), 900, "A place saved by 0.1.0 is kept")
		near(tracker:GetTop(), 700, "A place saved by 0.1.0 is kept, up")
		ok(not tracker:IsShown() and not run:IsShown(), "Nothing pinned, no run: both are closed")

		-- Edit Mode opens: something to see in both
		_G.EditModeManagerFrame:Show()
		ok(tracker:IsVisible() and run:IsVisible(), "Edit Mode shows both windows")
		ok(tracker._title:GetText():find("(example)", 1, true), "The tracker shows an example")
		eq(ns.RunUI.isRunHudShown(), false, "The example run window does not count as open")

		-- A drag by the box: 5 px beside the middle of the screen lands on it
		local box = lem.frameSelections[tracker]
		box:GetScript("OnMouseDown")(box)
		box:GetScript("OnDragStart")(box)
		ok(tracker._onMouse, "The box drags the window")
		tracker:ClearAllPoints()
		tracker:SetPoint("BOTTOMLEFT", _G.UIParent, "BOTTOMLEFT", 960 - tracker._w / 2 + 5, 300)
		box:GetScript("OnDragStop")(box)
		local l, t = corner(tracker)
		near(l + tracker._w / 2, 960, "Dropped near the middle: in the middle")
		eq(ns.db.editPlaces.Modern.dungeonTrackerPoint[1], "TOP", "Hung by its top")
		eq(ns.db.dungeonTrackerPoint[1], "TOPRIGHT", "The old place stays for the other layouts")
		tracker:SetHeight(tracker._h + 80)
		near(select(2, corner(tracker)), t, "A longer list grows downwards")

		-- Size: the top and the side it hangs by stay
		local settings = lem.frameSettings[tracker]
		settings[2].set(nil, 150)
		near(tracker:GetScale(), 1.5, "Size 150%")
		near(select(2, corner(tracker)), t, "Its top stays where it is")
		near(corner(tracker) + tracker._w * 1.5 / 2, 960, "Its middle too")
		env.flushTimers()

		-- Another layout: the plain place; a new one: a copy
		useLayout(env, 2)
		near(corner(tracker) + tracker._w * 1.5, 900 * 1, "A layout without a place of its own: the plain one")
		useLayout(env, 1)
		near(corner(tracker) + tracker._w * 1.5 / 2, 960, "Back in the first layout")
		layouts.own = { "Raid", "Fresh" }
		_G.EventRegistry:TriggerEvent("EditMode.SavedLayouts")
		eq(ns.db.editPlaces.Fresh.dungeonTrackerPoint[1], "TOP", "A new layout gets a copy")
		layouts.own = { "Raid", "Newer" }
		_G.EventRegistry:TriggerEvent("EditMode.SavedLayouts")
		ok(ns.db.editPlaces.Newer and not ns.db.editPlaces.Fresh, "Renamed")
		layouts.own = { "Raid" }
		_G.EventRegistry:TriggerEvent("EditMode.SavedLayouts")
		ok(not ns.db.editPlaces.Newer, "Deleted")

		-- A new layout as the game makes it: the window for the copy (no source: plain "New Layout"), the list saved with the
		-- new one in it, the new one in use. An account's layout goes before the characters' own ("Raid" here), and the
		-- library names the last one of the list.
		local function create(source, active, own)
			_G.EditModeManagerFrame:ShowNewLayoutDialog(source and { layoutName = source })
			layouts.own = own
			_G.EventRegistry:TriggerEvent("EditMode.SavedLayouts")
			useLayout(env, active)
		end
		local all = ns.db.editPlaces
		create("Modern", 2, { "Arena", "Raid" })
		near(corner(tracker) + tracker._w * 1.5 / 2, 960, "A new layout in front of a character's one gets the places")
		eq(all.Raid, nil, "The character's one, without places of its own, gets none")
		useLayout(env, 3)
		ns.EditMode.savePlace("dungeonTrackerPoint", { "TOPLEFT", "TOPLEFT", 50, -50 })
		useLayout(env, 2)
		create(nil, 3, { "Arena", "Solo", "Raid" })
		near(corner(tracker) + tracker._w * 1.5 / 2, 960, "Plain New Layout in front of a character's one: the places of the one in use")
		eq(all.Raid.dungeonTrackerPoint[3], 50, "The character's one keeps its own")

		-- The game names its own layouts in the client's language, the library (and our places) in English
		local own = { "Arena", "Solo", "Raid" }
		all.Classic = { dungeonTrackerPoint = { "TOPLEFT", "TOPLEFT", 70, -70 } }
		all.Gamepad = { dungeonTrackerPoint = { "TOPLEFT", "TOPLEFT", 80, -80 } }
		for _, w in ipairs({ { "MODERN", "Moderno", "Modern" }, { "CLASSIC", "Clásico", "Classic" }, { "GAMEPAD", "Mando", "Gamepad" } }) do
			_G["LAYOUT_STYLE_" .. w[1]] = w[2]
			local copy = "My " .. w[2]
			own[#own + 1] = copy
			create(w[2], #own + 1, own)
			eq(all[copy] and all[copy].dungeonTrackerPoint[3], all[w[3]].dungeonTrackerPoint[3], "A copy of the game's " .. w[3] .. " in another language")
		end
		-- The player's own layout with the game's name is not the game's
		own[#own + 1] = "Moderno"
		create("Raid", #own + 1, own)
		own[#own + 1] = "Second"
		create("Moderno", #own + 1, own)
		near(corner(tracker), 50, "A copy of the player's own 'Moderno' gets the places of that one")
		all.Moderno = nil
		own[#own + 1] = "Third"
		create("Moderno", #own + 1, own)
		eq(all.Third, nil, "and none when it has none")
		_G.LAYOUT_STYLE_MODERN, _G.LAYOUT_STYLE_CLASSIC, _G.LAYOUT_STYLE_GAMEPAD = nil, nil, nil
		useLayout(env, 1)
		layouts.own = { "Raid" }
		_G.EventRegistry:TriggerEvent("EditMode.SavedLayouts")

		-- Reset Position, and the size back
		box:GetScript("OnMouseDown")(box)
		lem.internal.dialog:ResetPosition()
		l, t = corner(tracker)
		near(l, 190, "Reset Position at 150%: the first place")
		near(t, 880, "Reset Position at 150%: the first place, up")
		lem.internal.dialog:ResetSettings()
		near(tracker:GetScale(), 1, "Reset To Default: 100%")
		near(corner(tracker), 190, "Reset To Default leaves the place")

		-- A dungeon entered and left while Edit Mode is open
		ns.RunUI.onEnterDungeon()
		eq(ns.RunUI.isRunHudShown(), true, "A real run in Edit Mode")
		ns.RunUI.onLeaveDungeon()
		ok(run:IsShown() and not ns.RunUI.isRunHudShown(), "Left: the example is back")
		_G.EditModeManagerFrame:Hide()
		ok(not tracker:IsShown() and not run:IsShown(), "Edit Mode closed: both examples are gone")

		-- When to show
		ns.UI.trackDungeon("Blackrock Depths")
		ns.UI.trackDungeon(ns.Core.getDungeonList()[1].key)
		ok(tracker:IsVisible() and not tracker._title:GetText():find("example", 1, true), "A pinned dungeon shows")
		settings[1].set(nil, "peace")
		env.fire("PLAYER_REGEN_DISABLED")
		ok(tracker:IsShown() and not tracker:IsVisible(), "Out of a fight: hidden in one, but still open")
		env.fire("PLAYER_REGEN_ENABLED")
		ok(tracker:IsVisible(), "Back after the fight")
		settings[1].set(nil, "inside")
		ok(not tracker:IsVisible(), "In dungeons: hidden outside")
		env.state.inInstance, env.state.instType = true, "party"
		env.fire("ZONE_CHANGED_NEW_AREA")
		ok(tracker:IsVisible(), "In dungeons: there inside")
		settings[1].set(nil, "outside")
		ok(not tracker:IsVisible(), "Outside dungeons: hidden inside")
		_G.EditModeManagerFrame:Show()
		ok(tracker:IsVisible(), "Edit Mode always shows it")
		_G.EditModeManagerFrame:Hide()
		settings[1].set(nil, "always")

		-- The title bar still drags outside Edit Mode without showing Edit Mode snap alignment lines; hidden in the middle: off the mouse
		local snapStarts = 0
		local origSnapStart = ns.Snap.start
		ns.Snap.start = function(...) snapStarts = snapStarts + 1; return origSnapStart(...) end
		tracker:GetScript("OnDragStart")(tracker)
		tracker:ClearAllPoints()
		tracker:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 300, -300)
		tracker:GetScript("OnDragStop")(tracker)
		ns.Snap.start = origSnapStart
		eq(snapStarts, 0, "Dragging a window outside Edit Mode does not show alignment snap lines")
		eq(ns.db.editPlaces.Modern.dungeonTrackerPoint[3], 300, "A drag by the title is saved for the layout")
		tracker:GetScript("OnDragStart")(tracker)
		ns.UI.trackDungeon(nil)
		ok(not tracker._onMouse, "Closed in the middle of a drag: off the mouse")

		-- Language and /dbf reset
		ns.Core.setLanguage("tr", true)
		ok(lem.frameSelections[run].system:GetSystemName():find("Tur penceresi", 1, true), "The box has its Turkish name")
		SlashCmdList["DUNGEONBOOKFOREVER"]("reset")
		near(corner(tracker), 190, "/dbf reset: the first place")
		eq(next(ns.db.editPlaces), nil, "/dbf reset: in every layout")
		for _, m in ipairs(env.chatLog) do ok(not tostring(m):find("Error", 1, true), "no error: " .. tostring(m)) end
	end
end

-- A client without Edit Mode: the windows are dragged and kept as before
do
	local env = makeEnv({ forever = true, level = 60, faction = "Alliance" })
	local tracker = _G.DungeonBookForeverTracker
	tracker:GetScript("OnDragStart")(tracker)
	tracker:GetScript("OnDragStop")(tracker)
	eq(env.ns.db.dungeonTrackerPoint and env.ns.db.dungeonTrackerPoint[1], "TOPLEFT", "Without Edit Mode the place is saved")
	eq(next(env.ns.db.editPlaces), nil, "and no layout has one")
end

-- ============================================================================
-- Scenario 16: The game's quest tracker reads what the map and the game's quest page keep. Whatever an addon's own call
-- writes there is marked as the addon's, the tracker with it, and in combat the game stops the tracker ("Auras cannot be
-- accessed when secret while tainted by ..."). So on WoW Forever nothing here may call these functions itself: the game's
-- code does it, through C_Map.OpenWorldMap.
do
	print("Scenario 16: quests and the map without taint")
	local function questEnv(o)
		o.level, o.withQuestie, o.locale = 55, true, "enUS"
		o.navLang = "en"
		o.questLog = { [4001] = { idx = 7, title = "BRD Outdoor Quest", level = 55, pushable = true, complete = false } }
		local env = makeEnv(o)
		local direct = {}
		for _, w in ipairs({
			{ _G, "ToggleWorldMap" }, { _G, "QuestMapFrame_OpenToQuestDetails" }, { _G, "QuestMapFrame_ShowQuestDetails" },
			{ _G.WorldMapFrame, "SetMapID" },
		}) do
			local owner, name = w[1], w[2]
			local fn = owner[name]
			if fn then
				owner[name] = function(...)
					if (env.state.gameRuns or 0) == 0 then direct[#direct + 1] = name end
					return fn(...)
				end
			end
		end
		function env.clean(what)
			env.flushTimers()
			eq(table.concat(direct, ", "), "", what)
			direct = {}
		end
		function env.forget() direct = {} end
		-- The quest's right-click menu in the book: its entries by key
		function env.questMenu()
			_G.DungeonBookForeverAPI.open("blackrockdepths")
			for _, r in ipairs(_G.DungeonBookForeverFrame._rightRows) do
				if r:IsShown() and r._item and r._item.quest and r._item.quest.id == 4001 then
					r:GetScript("OnClick")(r, "RightButton")
					local byKey = {}
					for _, b in ipairs(_G.DungeonBookForeverQuestMenu._rows) do
						if b:IsShown() and b._key then byKey[b._key] = b end
					end
					return byKey
				end
			end
			error("the active quest is not in the book")
		end
		return env
	end
	local map

	-- WoW Forever alone: the quest's place on the map, with the pin
	local env = questEnv({ forever = true })
	map = _G.WorldMapFrame
	local loc = env.ns.Core.resolveQuestPinLocation(4001, 1427, "active")
	ok(loc and loc.mapID, "The place of the quest is known")
	env.state.worldMapId = loc.mapID + 1
	ok(env.ns.Core.openQuestOnMap(4001, 1427, "active"), "Alone: a quest in the log opens")
	env.clean("... without the game's quest page, and the game opens the map, not the addon")
	eq(env.state.gameQuestPage, nil, "... the game's quest page was not touched")
	ok(map:IsShown() and map:GetMapID() == loc.mapID, "... the map is open at the quest's place")
	eq(#env.state.blizzWaypoints, 1, "... with the game's pin")
	local pin = _G.DungeonBookForeverMapPin
	ok(pin and pin:IsShown() and pin._kind == "questActive", "... and our own")

	map:Hide()
	local menu = env.questMenu()
	ok(menu.showMap and not menu.openLog, "Alone the quest menu has Show on Map, and no Quest Log entry that would do the same")
	menu.showMap:GetScript("OnClick")(menu.showMap)
	ok(map:IsShown() and map:GetMapID() == loc.mapID, "... which opens the map at the quest's place")
	env.clean("... through the game")

	ok(env.ns.Core.showMap(1456, true) and map:GetMapID() == 1456, "An open map switches")
	env.clean("... through the game")
	ok(env.ns.Core.openQuestDetails(4001) == false, "Without a details window of Questie there are no details to open")
	env.clean("... and the game's quest page stays closed")

	-- Should the game's call do nothing, the map opens and switches the old way
	_G.C_Map.OpenWorldMap = function() end
	map:Hide()
	ok(env.ns.Core.showMap(1427, true) and map:IsShown() and map:GetMapID() == 1427, "The old way opens the map")
	ok(env.ns.Core.showMap(1456, true) and map:GetMapID() == 1456, "... and switches it")
	env.forget()

	-- With Navigator Forever: its own page
	env = questEnv({ forever = true, withNavigator = true })
	menu = env.questMenu()
	eq(menu.openLog._label:GetText(), "Show on Map & Details", "The entry says what it does")
	menu.openLog:GetScript("OnClick")(menu.openLog)
	local d = env.navCalls.details[1]
	ok(d and d.qid == 4001 and d.status == "active" and d.jump == true, "With Navigator Forever its page opens the quest")
	env.clean("... without the game's quest page")

	-- Navigator Forever cannot open its page: the map
	env = questEnv({ forever = true, withNavigator = true, navRefuses = true })
	ok(env.ns.Core.openQuestOnMap(4001, 1427, "active") and _G.WorldMapFrame:IsShown(), "Navigator Forever says no: the map opens")
	env.clean("... through the game")

	-- Classic Era: the game's Quest Log, and the map the old way
	env = questEnv({ forever = false })
	menu = env.questMenu()
	ok(menu.openLog, "Classic Era keeps Open in Quest Log")
	menu.openLog:GetScript("OnClick")(menu.openLog)
	ok(_G.QuestLogFrame:IsShown() and env.state.selectedLogIdx == 7, "... which opens the game's Quest Log at the quest")
	ok(not _G.WorldMapFrame:IsShown(), "... and not the map")
	ok(env.ns.Core.showMap(1427, true) and _G.WorldMapFrame:IsShown() and _G.WorldMapFrame:GetMapID() == 1427, "Classic Era opens the map")
	ok(env.ns.Core.showMap(1456, true) and _G.WorldMapFrame:GetMapID() == 1456, "... and switches it")
	env.state.inCombat = true
	ok(env.ns.Core.showMap(1427, true) and _G.WorldMapFrame:GetMapID() == 1427, "... also in combat, when it is open")
end

-- ============================================================================
-- Scenario 17: A chain whose quests all have one name (Hidden Enemies): the next one says that the step before it is in the
-- player's log, and which step that is
do
	print("Scenario 17: a chain with one name")
	local function chainRows(log, locale)
		local env = makeEnv({ forever = true, level = 55, withQuestie = true, oneChainName = true, questLog = log, locale = locale })
		_G.DungeonBookForeverAPI.open("blackrockdepths")
		local finale
		for _, r in ipairs(_G.DungeonBookForeverFrame._rightRows) do
			local it = r:IsShown() and r._item
			if it and it.kind == "quest" and it.quest.id == 4003 and not it.stepFor then finale = it end
		end
		ok(finale and finale.lines, "The last quest of the chain is in the book")
		return finale.lines
	end
	local inLog = { [4002] = { idx = 3, title = "BRD Chain Finale", level = 54, complete = false } }
	local lines = chainRows(inLog)
	ok(lines:find("In your log: ", 1, true) and lines:find("BRD Chain Finale (1/2)", 1, true), "The step in the log says so, with its number: " .. lines)
	lines = chainRows(inLog, "trTR")
	ok(lines:find("nde: ", 1, true) and not lines:find("In your log", 1, true), "... in Turkish too: " .. lines)
	lines = chainRows({})
	ok(lines:find("First: |rBRD Chain Finale (1/2)", 1, true) and not lines:find("In your log", 1, true), "A step not taken yet is not called in the log: " .. lines)
end

-- ============================================================================
-- Scenario 18: Ninja marks saved by 0.2.0, a doubt alone, and the alert switched off
do
	print("Scenario 18: ninja rolls, doubts and the alert")
	local env = makeEnv({
		forever = true, level = 19, withQuestie = false, playerName = "IronTank", playerClass = "WARRIOR", locale = "enUS",
		party = { { name = "OtherWar", classFile = "WARRIOR", guid = "Player-1-00000002", isPlayer = true },
			{ name = "SneakyMage", classFile = "MAGE", guid = "Player-1-00000003", isPlayer = true } },
	})
	local ns = env.ns
	local RT = ns.RunTracker
	env.state.itemCache[3019] = { "Noble's Robe", "|cff1eff00|Hitem:3019|h[Noble's Robe]|h|r", 2, 18, 13, "Armor", "Cloth", 1, "INVTYPE_CHEST", 132670, 900, 4, 1, 2 }
	env.state.itemCache[1482] = { "Shadowfang", "|cff0070dd|Hitem:1482|h[Shadowfang]|h|r", 3, 24, 19, "Weapon", "One-Handed Swords", 1, "INVTYPE_WEAPONMAINHAND", 135327, 4100, 2, 7, 2 }
	env.state.itemCache[10399] = { "Blackened Defias Armor", "|cff0070dd|Hitem:10399|h[Blackened Defias Armor]|h|r", 3, 24, 19, "Armor", "Leather", 1, "INVTYPE_CHEST", 132641, 2800, 4, 2, 1 }
	env.state.itemStats[3019] = { ITEM_MOD_INTELLECT_SHORT = 6 }
	local function old(id)
		return { itemID = id, itemLink = env.state.itemCache[id][2], itemName = env.state.itemCache[id][1], ninjaLevel = 1, ninjaPlayer = "OtherWar",
			ninjaReason = "Rolled Need on BoE item", rolls = { { name = "OtherWar", normName = "otherwar", classFile = "WARRIOR", choice = "need", ninjaLevel = 1 } } }
	end
	local saved = { id = "old", dungeonName = "Ragefire Chasm", ninjaCount = 2, rolls = { old(1482), old(3019) } }
	ns.charDb.runHistory = { saved }
	RT.init()
	eq(saved.ninjaCount, 0, "A run of 0.2.0 has no ninja any more")
	eq(saved.suspectCount, 1, "... and one doubt: the caster's robe")
	eq(saved.rolls[1].ninjaLevel, 0, "... the sword a warrior can use is clean")
	ns.UI.openDungeonGuideView("runs")
	local found
	for _, fr in ipairs(env.frames) do
		local t = fr._sub and fr._sub.GetText and fr._sub:GetText()
		if type(t) == "string" and t:find("1 suspect", 1, true) then found = t end
	end
	ok(found and not found:find("Ninja", 1, true), "The history says 1 suspect, and no ninja")

	env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = true, "party", "Deadmines", 36
	env.fire("PLAYER_ENTERING_WORLD"); env.flushTimers()
	local hud = _G.DungeonBookForeverRunFrame
	local robe, armor = env.state.itemCache[3019][2], env.state.itemCache[10399][2]
	env.fire("CHAT_MSG_LOOT", "|HlootHistory:5|h[Loot]|h: OtherWar has selected Need for: " .. robe)
	env.flushTimers()
	eq(hud._microNinja._label:GetText(), "Suspect (1)", "The run window calls a doubt a doubt")
	eq(#env.state.raidNotices, 0, "... and there is no alert for it")

	ns.UI.openDungeonGuideView("ninja")
	local cb
	for _, fr in ipairs(env.frames) do cb = fr._alertCb or cb end
	ok(cb and cb:GetChecked(), "The alert is on at first")
	cb:SetChecked(false); cb:GetScript("OnClick")(cb)
	env.fire("CHAT_MSG_LOOT", "|HlootHistory:6|h[Loot]|h: SneakyMage has selected Need for: " .. armor)
	eq(#env.state.raidNotices, 0, "Switched off: no alert")
	eq(RT.getActiveRun().ninjaCount, 1, "... though the roll is marked")
	cb:SetChecked(true); cb:GetScript("OnClick")(cb)
	env.advance(400)
	env.fire("CHAT_MSG_LOOT", "|HlootHistory:6|h[Loot]|h: Need Roll - 62 for " .. armor .. " by SneakyMage")
	eq(#env.state.raidNotices, 0, "An old roll gives no late alert")
end

-- ============================================================================
-- Scenario 19: A chain is one row that says where it starts, the nearest chain first; and the book says how many
-- quests of the other faction it leaves out
do
	print("Scenario 19: chain starts and hidden faction quests")
	local function bookRows(o)
		o.forever, o.lordaeronChains = true, true
		local env = makeEnv(o)
		if o.map then env.state.playerMap = o.map end
		_G.DungeonBookForeverAPI.open("ruinsoflordaeron")
		local rows = {}
		for _, r in ipairs(_G.DungeonBookForeverFrame._rightRows) do
			if r:IsShown() and r._item then rows[#rows + 1] = r end
		end
		return rows, env
	end
	local function pick(rows, kind)
		local out = {}
		for i, r in ipairs(rows) do if r._item.kind == kind then out[#out + 1] = { r = r, it = r._item, at = i } end end
		return out
	end
	local rows, env = bookRows({ level = 22, faction = "Horde", locale = "enUS", withQuestie = true, map = 1421 })
	local function chains(rows)
		local out = {}
		for _, q in ipairs(pick(rows, "quest")) do if q.it.foldCount and q.it.lines:find("Start here", 1, true) then out[#out + 1] = q end end
		return out
	end
	local starts = chains(rows)
	eq(#starts, 2, "Two chains say where they start")
	local told = 0
	for _, q in ipairs(pick(rows, "quest")) do if (q.it.lines or ""):find("First: |rUnending Torment", 1, true) then told = told + 1 end end
	eq(told, 4, "The other four follow a quest of this very list: only the one before is named")
	ok(starts[1].it.lines:find("Start here: |rA Recipe For Death", 1, true), "In Silverpine the chain of Silverpine is first: " .. starts[1].it.lines)
	ok(starts[1].it.lines:find("- Apothecary Renferrel, ", 1, true) and starts[1].it.lines:find("42.8", 1, true), "... with the person and the place")
	ok(starts[1].it.lines:find("~", 1, true), "... and how far")
	for _, q in ipairs(pick(rows, "quest")) do
		ok(not q.it.stepFor, "The quests of a chain are folded away")
		ok(not (q.it.lines or ""):find("[", 1, true) and not (q.it.lines or ""):find("|||", 1, true), "No brackets and bars under a quest")
	end
	for _, sec in ipairs(pick(rows, "dungeonSection")) do
		ok(sec.r._barTitle:IsShown() and sec.r._bar[1]:IsShown(), "A header is the bar of the game's Quest Log")
	end
	do -- each line under a quest is a text of its own, and a row used for less lines hides the rest
		local r = starts[1].r
		ok(r._lines[1]:IsShown() and r._lines[2]:IsShown(), "Two lines, two texts")
		ok(not r._lines[1]:GetText():find("\n", 1, true) and r._lines[2]:GetText():find("^%- "), "... each with its dash")
		env.ns.UI.H.hideLogArt(r)
		ok(not r._lines[1]:IsShown() and not r._lines[2]:IsShown(), "A reused row starts without them")
		env.ns.UI.H.paintQuestLines(r, starts[1].it.lines, 300)
	end
	-- The plus sign shows the quests of the chain, a second click hides them
	local n = 0
	starts[1].r._fold:GetScript("OnEnter")(starts[1].r._fold)
	starts[1].r._fold:GetScript("OnClick")(starts[1].r._fold)
	for _, r in ipairs(_G.DungeonBookForeverFrame._rightRows) do
		if r:IsShown() and r._item and r._item.stepForId == starts[1].it.quest.id then
			n = n + 1
			r:GetScript("OnEnter")(r); r:GetScript("OnLeave")(r)
		end
	end
	eq(n, #starts[1].it.quest.steps, "The plus sign shows every quest that comes before")
	starts[1].r._fold:GetScript("OnClick")(starts[1].r._fold)
	n = 0
	for _, r in ipairs(_G.DungeonBookForeverFrame._rightRows) do
		if r:IsShown() and r._item and r._item.stepForId then n = n + 1 end
	end
	eq(n, 0, "... and hides them again")
	-- The loot rows are the same buttons: nothing of the log stays on them
	local gb = _G.DungeonBookForeverFrame
	gb._modeTabs.loot:GetScript("OnClick")(gb._modeTabs.loot)
	for _, r in ipairs(gb._rightRows) do
		if r:IsShown() then ok(not r._barTitle:IsShown() and not r._fold:IsShown() and not r._markBase:IsShown(), "A loot row is clean") end
	end
	gb._modeTabs.quests:GetScript("OnClick")(gb._modeTabs.quests)
	for _, b in ipairs(gb._leftRows) do
		local txt = b:IsShown() and b._right:GetText() or ""
		ok(txt == "" or txt:find("^%d+/%d+$") or txt:find("ReadyCheck", 1, true), "The list of dungeons counts in one way: " .. txt)
	end
	local notes = pick(rows, "note")
	eq(#notes, 1, "One line about the other faction")
	eq(notes[1].at, #rows, "... at the end")
	ok(notes[1].it.display:find("5 Alliance quests", 1, true), "It counts them: " .. notes[1].it.display)
	for _, s in ipairs({ starts[1], notes[1] }) do
		s.r:GetScript("OnEnter")(s.r); s.r:GetScript("OnLeave")(s.r)
		s.r:GetScript("OnClick")(s.r, "RightButton")
	end
	local before = #env.state.blizzWaypoints
	starts[1].r:GetScript("OnClick")(starts[1].r, "LeftButton")
	local pin = env.state.blizzWaypoints[#env.state.blizzWaypoints]
	eq(#env.state.blizzWaypoints, before + 1, "A click on the chain sets the way")
	eq(pin.uiMapID or pin.mapID, 1421, "... to whoever gives the first quest")

	rows = bookRows({ level = 22, faction = "Horde", locale = "enUS", withQuestie = true, map = 1420 })
	ok(chains(rows)[1].it.lines:find("Rear Guard Patrol", 1, true), "In Tirisfal the chain of Tirisfal is first")
	rows = bookRows({ level = 22, faction = "Horde", locale = "enUS", withQuestie = true, map = 1454 })
	ok(chains(rows)[1].it.lines:find("other continent", 1, true), "From Orgrimmar both are on the other continent")
	rows = bookRows({ level = 22, faction = "Horde", locale = "enUS", withQuestie = false })
	ok(rows[1]._item.warn and rows[1]._item.display:find("Questie is not installed", 1, true), "... and the first line says why: " .. tostring(rows[1]._item.display))
	local oldAddOns = _G.C_AddOns
	_G.C_AddOns = { GetAddOnInfo = function(n) return n, n, "", false, "DISABLED" end }
	rows = bookRows({ level = 22, faction = "Horde", locale = "trTR", withQuestie = false })
	ok(rows[1]._item.warn and rows[1]._item.display:find("Questie kapal", 1, true), "Installed but switched off: it says so: " .. tostring(rows[1]._item.display))
	_G.C_AddOns = oldAddOns
	rows = bookRows({ level = 22, faction = "Horde", locale = "enUS", withQuestie = true })
	for _, n in ipairs(pick(rows, "note")) do ok(not n.it.warn, "With Questie there is no warning") end

	rows = bookRows({ level = 22, faction = "Alliance", locale = "trTR" })
	notes = pick(rows, "note")
	notes = { notes[#notes] }
	ok(notes[1] and notes[1].it.display:find("10 Horde", 1, true), "An Alliance character: 10 Horde quests, in Turkish")

	-- The order: nearest first, but a chain stays under the dungeon quest it needs
	rows, env = bookRows({ level = 22, faction = "Horde", locale = "enUS" }) -- the game answers for the newest env only
	local H = env.ns.UI.H
	do
		local function chain(id, stepId, nx, steps)
			local st = { id = stepId, name = "s" .. stepId, status = "available", giver = { mapID = env.state.playerMap, nx = nx, ny = 0.5 }, steps = {} }
			return { id = id, name = "q" .. id, status = "locked", steps = steps or { st }, firstActionStep = st }
		end
		local far, near = chain(1, 11, 0.95), chain(2, 12, 0.70)
		local after = chain(3, 13, 0.41); after.steps = { far, after.firstActionStep }
		local out = H.sortChainsByStart({ far, near, after }, { mapID = env.state.playerMap })
		eq(out[1].id .. "," .. out[2].id .. "," .. out[3].id, "1,3,2", "A needed quest goes above the chain that needs it")
		out = H.sortChainsByStart({ far, near }, { mapID = env.state.playerMap })
		eq(out[1].id, 2, "The nearest chain is first")
	end
end

-- Scenario 20: Bosses without an encounter of their own: the one beside another boss, and the deaths the game tells of
do
	print("Scenario 20: bosses without an encounter")
	local env = makeEnv({ forever = true, level = 60, withQuestie = false, locale = "enUS" })
	local RT = env.ns.RunTracker
	local function enter(name, id)
		env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = true, "party", name, id
		env.fire("PLAYER_ENTERING_WORLD", false, false)
		env.flushTimers()
		return RT.getActiveRun()
	end
	local function boss(run, npcId)
		for _, b in ipairs(run.bosses) do if b.npcId == npcId then return b end end
		error("no boss " .. npcId)
	end
	local run = enter("Dire Maul", 429)
	env.fire("ENCOUNTER_END", 2792, "Pusillin", 1, 5, 1)
	ok(not boss(run, 14349).killed, "Pusillin says nothing about Pimgib")
	env.fire("ENCOUNTER_END", 345, "Lethtendris", 1, 5, 0)
	ok(not boss(run, 14349).killed, "A wipe on Lethtendris kills neither")
	env.fire("ENCOUNTER_END", 345, "Lethtendris", 1, 5, 1)
	ok(boss(run, 14327).killed and boss(run, 14349).killed, "Pimgib counts with Lethtendris")
	eq(run.killedCount, 3, "... 3 bosses in all")

	boss(run, 14349).killed, boss(run, 14349).killedAt = false, nil -- as an older version saved it
	env.state.inInstance, env.state.instType = false, "none"
	env.fire("PLAYER_ENTERING_WORLD", false, false)
	run = enter("Dire Maul", 429)
	ok(boss(run, 14349).killed, "A run saved without Pimgib is mended on the way back in")
	eq(run.killedCount, 3, "... and counted")

	run = enter("Blackrock Depths", 230)
	local n = run.killedCount
	env.fire("UNIT_LOOT", "Creature-0-1-230-1-9042-00001", false)
	eq(run.killedCount, n, "A corpse without loot is not asked")
	env.fire("UNIT_DIED", "Creature-0-1-230-1-9042-00001")
	ok(boss(run, 9042).killed, "UNIT_DIED marks a boss without an encounter (Verek)")
	env.fire("UNIT_LOOT", "Creature-0-1-230-1-9476-00001", true)
	ok(boss(run, 9476).killed, "UNIT_LOOT does so too (Watchman Doomgrip)")
end

-- ============================================================================
-- Scenario 21: The loot of a boss clicked on Navigator Forever's dungeon map, in a window of its own beside the mark
do
	print("Scenario 21: boss loot beside the map")
	local env = makeEnv({ forever = true, level = 20, withQuestie = false, locale = "enUS" })
	local ns, api = env.ns, _G.DungeonBookForeverAPI
	local Core, RunUI = ns.Core, ns.RunUI
	local function data(key, npcId)
		for _, b in ipairs(Core.getDungeonLoot(key).bosses) do if b.id == npcId then return b end end
		error("no boss " .. npcId)
	end
	local function newPin(left, top)
		local pin = _G.CreateFrame("Frame", nil, _G.WorldMapFrame)
		pin:SetSize(33, 33)
		pin._left, pin._top = left, top
		return pin
	end
	local function shownRows(f)
		local out = {}
		for _, r in ipairs(f._rows) do if r:IsShown() then out[#out + 1] = r end end
		return out
	end
	local function click(r, btn) r:GetScript("OnClick")(r, btn or "LeftButton") end
	local RHAHK = { encounterId = 2741, npcId = 644, name = "Rhahk'Zor" }
	local pin = newPin(400, 700)

	-- Found by encounter, by NPC and by name; nothing here has a run
	eq(ns.RunTracker.getActiveRun(), nil, "There is no run")
	api.hideBossLoot() -- (nothing to close yet)
	_G.GameTooltip:SetOwner(pin); _G.GameTooltip:Show()
	eq(api.showBossLoot(36, { { encounterId = 2741 } }, pin), true, "By the encounter ID")
	local f = _G.DungeonBookForeverBossLoot
	ok(f and f:IsShown(), "... the window is open")
	eq(f._parent, _G.UIParent, "... on UIParent")
	eq(f._strata, "DIALOG", "... above the map (MEDIUM) and its border (HIGH)")
	eq(f._head._name:GetText(), "Rhahk'Zor", "... with the boss's name")
	eq(f._head._sub:GetText(), "Level 19 · 3 items", "... his level and how much he drops")
	eq(f._head._bossPic._ico._portraitDisplayId, 14403, "... and his face")
	eq(#shownRows(f), #data("deadmines", 644).items, "... and one row for each item")
	ok(not _G.GameTooltip:IsShown(), "The mark's own tooltip does not lie over it")
	local special = false
	for _, n in ipairs(_G.UISpecialFrames) do special = special or n == "DungeonBookForeverBossLoot" end
	ok(special, "Esc closes it")
	f._close:GetScript("OnClick")(f._close)
	ok(not f:IsShown(), "The close button closes it")

	eq(api.showBossLoot(36, { { encounterId = 0, npcId = 642 } }, pin), true, "By the NPC ID")
	eq(f._head._name:GetText(), "Sneed's Shredder", "... of a boss without an encounter")
	eq(api.showBossLoot(36, { { name = "rhahk zor" } }, pin), true, "By the letters of the name")
	ok(f:IsShown() and f._head._name:GetText() == "Rhahk'Zor", "... and an open window goes over to the other boss")
	eq(api.showBossLoot(109, { { encounterId = 3584, npcId = 5709, name = "Shade of Eranikus" } }, pin), true,
		"An encounter the data does not have: the NPC finds him")
	eq(api.showBossLoot(209, { { encounterId = 598, name = "Nekrum Gutchewer" },
		{ encounterId = 599, name = "Shadowpriest Sezz'ziz" } }, pin), true, "Nekrum and Sezz'ziz at one mark")
	eq(#shownRows(f), #data("zulfarrak", 7796).items + #data("zulfarrak", 7275).items,
		"... with what the data has under both their names, too")

	-- The same boss again closes it
	eq(api.showBossLoot(36, { RHAHK }, pin), true, "Another dungeon's boss")
	eq(api.showBossLoot(36, { RHAHK }, pin), true, "A second click on the same boss is handled")
	ok(not f:IsShown(), "... and closes the window")
	api.showBossLoot(36, { RHAHK }, pin)
	ok(f:IsShown(), "A third one opens it")
	api.hideBossLoot()
	ok(not f:IsShown(), "hideBossLoot closes it")

	-- Hidden with everything else (Alt+Z), it comes back as it was
	api.showBossLoot(36, { RHAHK }, pin)
	f:GetScript("OnHide")(f)
	api.showBossLoot(36, { RHAHK }, pin)
	ok(not f:IsShown(), "After Alt+Z a second click still closes it")

	-- No loot for him: Navigator Forever opens the Book instead
	eq(api.showBossLoot(36, { { encounterId = 9999, npcId = 1, name = "Nobody" } }, pin), false, "An unknown boss")
	eq(api.showBossLoot(36, { {} }, pin), false, "A boss with nothing to go by")
	eq(api.showBossLoot(36, {}, pin), false, "No boss")
	eq(api.showBossLoot(36, nil, pin), false, "No list")
	eq(api.showBossLoot(99999, { RHAHK }, pin), false, "An unknown dungeon")
	eq(api.showBossLoot(nil, { RHAHK }, pin), false, "No dungeon")
	ok(not f:IsShown(), "... and no window")
	api.showBossLoot(36, { RHAHK }, pin)
	eq(api.showBossLoot(36, { { name = "Nobody" } }, pin), false, "An unknown boss while the window is open")
	ok(not f:IsShown(), "... does not leave another boss's loot there")

	-- Two bosses in one place, and one of them named twice
	local two = { { encounterId = 0, name = "Sneed's Shredder" }, { encounterId = 2742, name = "Sneed" }, { npcId = 643 } }
	eq(api.showBossLoot(36, two, pin), true, "Two bosses in one place")
	eq(f._head._name:GetText(), "The Deadmines", "... the title is the dungeon")
	eq(f._head._sub:GetText(), "2 bosses in one place", "... and says how many")
	eq(f._heads[1]._name:GetText() .. "/" .. f._heads[2]._name:GetText(), "Sneed's Shredder/Sneed", "... each has a heading")
	ok(f._heads[1]:IsShown() and f._heads[2]:IsShown() and not f._heads[3], "... and only one")
	local rows, first = shownRows(f), #data("deadmines", 642).items
	eq(#rows, first + #data("deadmines", 643).items, "... with the items of both")
	eq(rows[first]._item.bossName .. "/" .. rows[first + 1]._item.bossName, "Sneed's Shredder/Sneed", "... each under its boss")
	ok(-f._heads[2]._points[1][5] > -rows[first]._points[1][5] and -f._heads[2]._points[1][5] < -rows[first + 1]._points[1][5],
		"... the second heading between them")
	eq(api.showBossLoot(36, { RHAHK }, pin), true, "Back to one boss")
	ok(not f._heads[1]:IsShown() and #shownRows(f) == 3, "... without the headings")

	-- A list longer than the window: a bar and the wheel
	eq(api.showBossLoot(230, { { name = "Ring of Law" } }, pin), true, "Ring of Law, 31 items")
	ok(f._child:GetHeight() > f._scroll:GetHeight() and f._bar:IsShown(), "... has a scroll bar")
	ok(f:GetHeight() < 420, "... and the window stays small: " .. f:GetHeight())
	f:GetScript("OnMouseWheel")(f, -1)
	ok(f._scroll:GetVerticalScroll() > 0, "The wheel over the window turns the list")
	api.hideBossLoot()
	api.showBossLoot(230, { { name = "Ring of Law" } }, pin)
	eq(f._scroll:GetVerticalScroll(), 0, "Opened again it starts at the top")
	api.showBossLoot(36, { RHAHK }, pin)
	ok(not f._bar:IsShown(), "... and a short list has no bar")

	-- The place: beside the mark, on the side with room, whole on the screen
	local function place()
		local p = f._points[1]
		eq(#f._points .. p[1] .. p[3], "1TOPLEFTBOTTOMLEFT", "One point, the top left corner")
		eq(p[2], _G.UIParent, "... on the screen, not on the mark")
		return p[4], p[5]
	end
	local function openAt(where) api.hideBossLoot(); api.showBossLoot(36, { RHAHK }, where); return place() end
	local x, y = openAt(newPin(400, 700))
	eq(x, 443, "Right of the mark"); eq(y, 708, "... at its height")
	x = openAt(newPin(1800, 700))
	eq(x, 1800 - 10 - f:GetWidth(), "At the right edge: left of it")
	x, y = openAt(newPin(400, 60))
	eq(y, f:GetHeight() + 12, "Low on the screen: moved up")
	x, y = openAt(newPin(400, 1079))
	eq(y, 1068, "At the top: moved down")
	local half = newPin(800, 1400)
	half.GetEffectiveScale = function() return 0.5 end
	x, y = openAt(half)
	eq(x, 426.5, "A mark on a scaled map: beside it"); eq(y, 708, "... and at its height")
	local secret = newPin(400, 700)
	secret.GetLeft = function() return "SECRET" end
	_G.issecretvalue = function(v) return v == "SECRET" end
	x, y = openAt(secret)
	eq(x, 262, "A secret place in a fight: beside the mouse"); eq(y, 520, "... and at its height")
	_G.issecretvalue = nil
	x, y = openAt(nil)
	eq(x, 262, "No mark at all: beside the mouse too")

	-- Dragged by the title it stays there, also for the next boss; closed, it goes back to the mark
	f._head:GetScript("OnDragStart")(f._head)
	ok(f._onMouse, "The title drags the window")
	f._left, f._top = 50, 600
	f._head:GetScript("OnDragStop")(f._head)
	ok(not f._onMouse, "... until the button is let go")
	api.showBossLoot(36, { { npcId = 639 } }, pin)
	x, y = place()
	eq(f._head._name:GetText(), "Edwin VanCleef", "The next boss")
	ok(x == 50 and y == 600, "... opens where the player put the window")
	eq((openAt(pin)), 443, "Closed and opened again: beside the mark")

	-- The rows do what they do in the run window
	local ITEM = 872 -- Rockslicer
	local link = "|cff1eff00|Hitem:872|h[Rockslicer]|h|r"
	local function itemRow()
		for _, r in ipairs(shownRows(f)) do if r._item.itemID == ITEM then return r end end
		error("no Rockslicer")
	end
	eq(env.state.requestedItems[ITEM], 1, "An item the client does not know was asked for once")
	local redraws, real = 0, RunUI.updateBossPopup
	RunUI.updateBossPopup = function() redraws = redraws + 1; return real() end
	env.flushTimers()
	redraws = 0
	env.state.itemCache[ITEM] = { "Rockslicer Live", link, 2, 21, 16, "", "", 1, "INVTYPE_2HWEAPON", 132400 }
	env.fire("GET_ITEM_INFO_RECEIVED", ITEM, true)
	env.fire("GET_ITEM_INFO_RECEIVED", ITEM, true)
	env.fire("GET_ITEM_INFO_RECEIVED", 5187, true)
	env.flushTimers()
	eq(redraws, 1, "The names that came are drawn once")
	local row = itemRow()
	ok(row._name:GetText():find("Rockslicer Live", 1, true) and row._ico:GetTexture() == 132400, "... with name and icon")
	api.hideBossLoot()
	env.fire("GET_ITEM_INFO_RECEIVED", 5187, true)
	env.flushTimers()
	eq(redraws, 1, "A closed window is not drawn")
	RunUI.updateBossPopup = real

	api.showBossLoot(36, { RHAHK }, pin)
	row = itemRow()
	ok(not (_G.DungeonBookForeverFrame and _G.DungeonBookForeverFrame:IsShown()) and not RunUI.isRunHudShown(), "Neither the Book nor the run window is open")
	row:GetScript("OnEnter")(row)
	local tip = _G.DungeonBookForeverLootTooltip
	ok(tip and tip:IsShown() and tip._itemID == ITEM and tip:GetOwner() == row, "The mouse on a row shows the item")
	_G.ShoppingTooltip1:Show()
	ok(not _G.ShoppingTooltip1:IsShown(), "... without the game's comparison")
	env.state.shift = true
	click(row)
	ok(_G.ShoppingTooltip1:IsShown(), "Shift + click compares")
	click(row)
	ok(not _G.ShoppingTooltip1:IsShown(), "... and once more does not")
	env.state.chatOpen = true
	click(row)
	eq(env.state.insertedLinks[#env.state.insertedLinks], link, "Shift + click with the chat open links the item")
	env.state.shift, env.state.chatOpen = false, false
	env.state.ctrl = true
	click(row)
	eq(env.state.dressUpLinks[#env.state.dressUpLinks], link, "Ctrl + click tries it on")
	env.state.ctrl = false
	row:GetScript("OnLeave")(row)
	ok(not tip:IsShown() and f:IsShown(), "The mouse leaves: the tooltip goes, the window stays")

	click(row, "RightButton")
	local menu = _G.DungeonBookForeverLootMenu
	ok(menu and menu:IsShown(), "Right-click opens the loot menu")
	ok(menu._rows[1]._label:GetText():find("Rhahk'Zor", 1, true), "... for this boss")
	for _, b in ipairs(menu._rows) do if b:IsShown() and b._key == "reserve" then click(b) break end end
	local rec = ns.charDb.reserves[ITEM]
	eq(rec and rec.dungeonKey, "deadmines", "Reserve keeps the dungeon")
	ok(itemRow()._name:GetText():find("[HR]", 1, true), "... and the row shows it at once")
	click(itemRow(), "RightButton")
	row:GetScript("OnEnter")(row)
	api.hideBossLoot()
	ok(not menu:IsShown() and not tip:IsShown(), "The window takes its menu and its tooltip along")

	-- A long name takes a second line, and the rows under it make room
	api.showBossLoot(36, { RHAHK }, pin)
	rows = shownRows(f)
	eq(rows[2]._points[1][5], -22, "A name of one line")
	rows[1]._name.GetStringHeight = function() return 28 end
	RunUI.updateBossPopup()
	eq(rows[1]:GetHeight(), 36, "A name of two lines has a higher row")
	eq(rows[2]._points[1][5], -36, "... and the next one starts under it")

	-- Another language, and a fight
	Core.setLanguage("tr", true)
	eq(f._head._sub:GetText(), "Seviye 19 · 3 esya", "The open window follows the language")
	api.hideBossLoot()
	env.state.inCombat = true
	eq(api.showBossLoot(36, two, pin), true, "It opens in combat")
	eq(f._head._sub:GetText(), "Ayni yerde 2 boss", "... in Turkish")
	api.hideBossLoot()
	env.state.inCombat = false

	-- In a run: the run window and the window beside the map know the same bosses
	env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = true, "party", "Deadmines", 36
	env.fire("PLAYER_ENTERING_WORLD", false, false)
	env.flushTimers()
	local hud = _G.DungeonBookForeverRunFrame
	local b1 = ns.RunTracker.getActiveRun().bosses[1]
	eq(b1.npcId, 644, "The run's first boss")
	eq(api.showBossLoot(36, { b1 }, pin), true, "A boss of the run")
	hud._avatars[1]:GetScript("OnClick")(hud._avatars[1], "LeftButton")
	eq(hud._bossLootRows[2]._item.itemID, shownRows(f)[2]._item.itemID, "Both windows list the same items")
	eq(hud._bossLootRows[2]:GetHeight(), 22, "... the run window in rows of one height")
	ok(f:IsShown(), "... and each stays open")

	-- Classic Era
	env = makeEnv({ forever = false, level = 60, withQuestie = false, locale = "enUS" })
	api = _G.DungeonBookForeverAPI
	pin = newPin(400, 700)
	eq(api.showBossLoot(329, { { encounterId = 484, npcId = 10440, name = "Baron Rivendare" } }, pin), true, "Classic Era")
	f = _G.DungeonBookForeverBossLoot
	eq(#shownRows(f), 24, "... both lists of Baron Rivendare in one")
	eq(api.showBossLoot(249, { { encounterId = 1084, name = "Onyxia" } }, pin), true, "Onyxia has her loot on Classic Era")
	eq(#shownRows(f), 21, "... with the class helms she drops there")
	eq(api.showBossLoot(289, { { encounterId = 2801, name = "Darkmaster Gandling" } }, pin), true, "... and so has Scholomance")
	local lists = {}
	for _, b in ipairs(env.ns.Core.getDungeonLoot("stratholme").bosses) do if b.id == 10440 then lists[#lists + 1] = #b.items end end
	eq(table.concat(lists, "+"), "15+9", "... and the data stays as it was")
	ok(f._bar and f._bar:IsShown(), "... with a scroll bar here too")
	eq(api.showBossLoot(2999, { { name = "Crest of Lordaeron" } }, pin), false, "A dungeon of WoW Forever is not there")
end

-- ============================================================================
-- Scenario 22: PWui Forever's theme (optional). Our bronze follows it, a colour with a meaning does not, and without
-- PWui nothing changes.
do
	print("Scenario 22: PWui Forever's theme")
	-- A fake PWui: theme = nil is off, a number is a grey theme that bright; off[area] = the player unticked that area
	local function fakePWui(theme)
		local P = { theme = theme, off = {}, art = {}, listeners = {} }
		local function on(area) return P.theme ~= nil and not P.off[area] end
		function P.Tint(area)
			if not on(area) then return false, false, 1, 1, 1 end
			return true, true, P.theme, P.theme, P.theme
		end
		function P.Color(area, r, g, b)
			if not on(area) then return r, g, b end
			return P.theme, P.theme, P.theme
		end
		function P.Dark(tex, area) P.art[tex] = area end
		function P.OnChange(fn) P.listeners[#P.listeners + 1] = fn; fn() end
		function P.change(v)
			P.theme = v
			for _, fn in ipairs(P.listeners) do fn() end
		end
		return P
	end
	local function colour(c, r, g, b, msg)
		ok(c and math.abs(c[1] - r) < 0.001 and math.abs(c[2] - g) < 0.001 and math.abs(c[3] - b) < 0.001,
			msg .. ": got " .. (c and (c[1] .. " " .. c[2] .. " " .. c[3]) or "nothing"))
	end
	-- How many pieces of an atlas PWui was handed, by area
	local function handed(P, atlas, area)
		local n = 0
		for tex, a in pairs(P.art) do if tex._atlas == atlas and a == area then n = n + 1 end end
		return n
	end
	local function openAll(env)
		SlashCmdList["DUNGEONBOOKFOREVER"]("")
		local g = _G.DungeonBookForeverFrame
		_G.DungeonBookForeverAPI.openTracker("deadmines")
		env.state.inInstance, env.state.instType, env.state.instName, env.state.instId = true, "party", "Deadmines", 36
		env.fire("PLAYER_ENTERING_WORLD", false, false)
		env.flushTimers()
		local card
		for _, c in ipairs(g._cards) do if c:IsShown() and not c._highlight then card = c; break end end
		ok(card, "A card without a highlight")
		return g, card, _G.DungeonBookForeverRunFrame
	end
	local CARD = { 0.75, 0.57, 0.315 } -- the card's own bronze

	-- PWui with a theme on
	local P = fakePWui(0.3)
	local env = makeEnv({ forever = true, level = 60, locale = "enUS", pwui = P, playerClass = "MAGE" })
	local g, card, hud = openAll(env)
	ok(#P.listeners == 1, "We ask to be told about theme changes once")
	ok(handed(P, "heavybronze-frame-basic", "windows") >= 1, "The book's heavy border follows the theme")
	ok(handed(P, "heavybronze-horz-cornerbracket-TL", "windows") >= 1, "... and its rivets")
	ok(handed(P, "QuestLog-frame-devider", "windows") >= 1, "... and its dividers")
	ok(handed(P, "heavybronze-frame-basic", "bars") >= 1, "The tracker's border is one of the bars")
	ok(handed(P, "QuestLog-frame-devider", "bars") >= 1, "... so are the dividers of what is pinned to the screen")
	ok(handed(P, "ui-castingbar-frame", "bars") >= 1, "... and the tracker's progress bar")
	colour(card._bdColor, 0.3, 0.3, 0.3, "A card's border")
	eq(card._bdColor[4], 0.95, "... with its own alpha")
	colour(hud._bdColor, 0.3, 0.3, 0.3, "The run window's border")
	colour(hud._drawer._bdColor, 0.3, 0.3, 0.3, "... and its drawer's")
	colour(g._tabs.all._border._vcolor, 0.3, 0.3, 0.3, "The ring of an orb that is not picked")
	eq(g._tabs.all._border._desat, true, "... greyed like the game's art")
	colour(g._tabs.dungeon._border._vcolor, 1.0, 0.88, 0.38, "The picked orb stays gold")

	card:GetScript("OnEnter")(card)
	colour(card._bdColor, 1.0, 0.82, 0.28, "The card under the mouse is gold")
	P.change(0.6)
	colour(card._bdColor, 1.0, 0.82, 0.28, "... also when the theme changes")
	colour(g._tabs.all._border._vcolor, 0.6, 0.6, 0.6, "The other bronze takes the new theme at once")
	colour(hud._bdColor, 0.6, 0.6, 0.6, "... on the screen too")
	card:GetScript("OnLeave")(card)
	colour(card._bdColor, 0.6, 0.6, 0.6, "... and the card when the mouse leaves it")

	-- Quality colours are left as they are
	SlashCmdList["DUNGEONBOOKFOREVER"]("tiers")
	local ep = g._endgamePane
	local tier
	for _, tc in ipairs(ep._tierCards) do if tc:IsShown() then tier = tc; break end end
	ok(tier and tier._bdColor, "A tier card")
	local q = tier._bdColor
	P.change(0.2)
	ok(tier._bdColor == q, "A theme change does not paint over an item's quality")
	SlashCmdList["DUNGEONBOOKFOREVER"]("reals")
	local vendor
	for _, c in ipairs(ep._vendorCards) do if c:IsShown() then vendor = c; break end end
	ok(vendor and vendor._bdColor, "A vendor card")
	q = vendor._bdColor
	P.change(0.4)
	ok(vendor._bdColor == q, "... nor over a vendor card's")

	-- The player's areas, then no theme
	P.off.bars = true
	P.change(0.4)
	colour(hud._bdColor, 0.46, 0.40, 0.30, "Bars unticked: the run window keeps its bronze")
	colour(g._tabs.all._border._vcolor, 0.4, 0.4, 0.4, "... the book does not")
	P.change(nil)
	colour(card._bdColor, CARD[1], CARD[2], CARD[3], "Theme off: the card's bronze is back")
	colour(g._tabs.all._border._vcolor, 0.76, 0.72, 0.64, "... and the orb's ring")
	eq(g._tabs.all._border._desat, false, "... in colour")

	-- Classic Era has the plain backdrop and the rock under it
	P = fakePWui(0.3)
	makeEnv({ forever = false, level = 60, locale = "enUS", pwui = P })
	SlashCmdList["DUNGEONBOOKFOREVER"]("")
	g = _G.DungeonBookForeverFrame
	colour(g._bdColor, 0.3, 0.3, 0.3, "Classic Era's window border")
	colour(g._solidBack._vcolor, 0.3, 0.3, 0.3, "... and its ground")
	eq(g._solidBack._desat, true, "... greyed")
	P.change(nil)
	colour(g._bdColor, 0.82, 0.64, 0.36, "... both back with the theme off")
	colour(g._solidBack._vcolor, 0.30, 0.27, 0.24, "... the ground in its own colour")

	-- Without PWui, and with a PWui that fails, everything is as before
	local function broken() error("broken") end
	for _, case in ipairs({ { nil, "without PWui" }, { { Tint = broken, Color = broken, Dark = broken, OnChange = broken }, "with a broken PWui" } }) do
		env = makeEnv({ forever = true, level = 60, locale = "enUS", pwui = case[1], playerClass = "MAGE" })
		g, card, hud = openAll(env)
		colour(card._bdColor, CARD[1], CARD[2], CARD[3], "A card's border " .. case[2])
		colour(hud._bdColor, 0.46, 0.40, 0.30, "The run window's " .. case[2])
		colour(g._tabs.all._border._vcolor, 0.76, 0.72, 0.64, "An orb's ring " .. case[2])
		ok(not g._tabs.all._border._desat, "... not greyed " .. case[2])
	end
end

-- ---------------------------------------------------------------------------------------------
-- Scenario 23: the best items (BiS) of a class and spec: the page, the marks on the loot rows, the tooltip's lines
do
	print("Scenario 23: best items (BiS)")
	local function shownRows()
		local out = {}
		for _, r in ipairs(_G.DungeonBookForeverFrame._endgamePane._bisRows) do
			if r:IsShown() then out[#out + 1] = r end
		end
		return out
	end
	-- Every item on the page: the best of each line and the small pictures after it
	local function shownItems()
		local out = {}
		for _, r in ipairs(shownRows()) do
			out[#out + 1] = r
			for _, b in ipairs(r._next) do
				if b:IsShown() then out[#out + 1] = b end
			end
		end
		return out
	end
	local function rowOf(id)
		for _, b in ipairs(shownItems()) do
			if b._tipInfo.itemID == id then return b end
		end
	end
	local function click(b, btn) b:GetScript("OnClick")(b, btn or "LeftButton") end
	local function range(key)
		for _, t in ipairs(_G.DungeonBookForeverFrame._endgamePane._bisSub._rangeTabs) do
			if t._range == key then return t end
		end
	end
	local function spec(key)
		for _, t in ipairs(_G.DungeonBookForeverFrame._endgamePane._bisBar._specTabs) do
			if t:IsShown() and t._specKey == key then return t end
		end
	end
	local function kindOf(ns, id) return (ns.Bis.sourceOf(ns.Bis.getItem(id)) or {}).kind end
	local LIONHEART, CAPE = 12640, 13340

	-- The data of both clients: every spec has every slot it needs, every item a name, every dungeon a page in the book
	for _, forever in ipairs({ true, false }) do
		local env = makeEnv({ forever = forever, level = 60, locale = "enUS" })
		local ns, Bis = env.ns, env.ns.Bis
		ok(Bis.isAvailable(), "BiS data is there")
		local loot = ns.Core.getLootTable()
		for _, cf in ipairs(ns.CLASS_ORDER) do
			local specs = Bis.getSpecs(cf)
			ok(#specs >= 1 and #specs <= 4, cf .. " has 1 to 4 specs (the page has four places)")
			for _, sp in ipairs(specs) do
				for _, slot in ipairs(Bis.SLOTS) do
					local name = cf .. " " .. sp.key .. " " .. slot.key
					if slot.key ~= "2H" and slot.key ~= "MH" and slot.key ~= "OH" and slot.key ~= "RANGED" then
						ok(sp.slots[slot.key], name .. " has a list")
					end
					for id in (sp.slots[slot.key] or ""):gmatch("%d+") do
						local item = Bis.getItem(tonumber(id))
						ok(item and item.name and item.name ~= "" and item.lvl >= 1 and item.lvl <= 60, name .. ": item " .. id)
						for _, src in ipairs({ item.src or {}, item.srcH or {} }) do
							if src.kind == "d" or src.kind == "t" then ok(loot[src.place], name .. ": no page for " .. tostring(src.place)) end
						end
					end
				end
				ok(sp.slots["2H"] or sp.slots.MH, cf .. " " .. sp.key .. " has a weapon")
			end
		end
	end

	-- A level 60 Horde warrior on WoW Forever
	local env = makeEnv({ forever = true, level = 60, locale = "enUS", playerClass = "WARRIOR", faction = "Horde", ownedItems = { [LIONHEART] = 1 } })
	local ns, Bis = env.ns, env.ns.Bis
	SlashCmdList["DUNGEONBOOKFOREVER"]("bis")
	local g = _G.DungeonBookForeverFrame
	local ep = g._endgamePane
	ok(g:IsShown() and ep:IsShown() and ep._bisBar:IsShown() and ep._bisSub:IsShown(), "/dbf bis opens the page")
	ok(g._tabs.bis._active and not g._tabs.tiers._active, "... with its own button lit")
	ok(not range("level"):IsShown() and range("pre"):IsShown() and range("pre")._active, "Level 60 starts at \"before raids\", without the levelling list")
	ok(spec("arms") and spec("fury") and spec("prot"), "The warrior's three specs")
	eq(Bis.getSpecKey("WARRIOR"), "arms", "No talents to read: the first spec")
	click(spec("fury"))
	eq(Bis.getSpecKey("WARRIOR"), "fury", "The chosen spec")
	eq(_G.DungeonBookForeverCharDB.bisSpec.WARRIOR, "fury", "... is kept for this character")
	ok(g._filterLabel:GetText():find("(Fury)", 1, true), "... and named in the page's title")

	local helm = shownRows()[1]
	eq(helm._tipInfo.itemID, LIONHEART, "WoWSims' own pick comes first, large on the slot's line")
	eq(helm._slot:GetText(), "Head", "... which names the slot")
	ok(helm._name:GetText():find("[Set]", 1, true) and helm._pic._badge:GetText():find("OK", 1, true), "... marked as the set's, and as owned")
	ok(helm._sub:GetText():find("Crafted: ", 1, true), "... with where it comes from")
	ok(helm._next[1]:IsShown() and helm._next[1]._pic._badge:GetText():find("2", 1, true), "The next best one beside it, with its place")
	eq(#shownRows(), 17, "One line for every slot, two for rings and for trinkets (fury fights with two weapons: no two-hand line)")
	local rings = {}
	for _, r in ipairs(shownRows()) do if r._slot:GetText():find("^Finger") then rings[#rings + 1] = r end end
	ok(#rings == 2 and rings[1]._tipInfo.itemID ~= rings[2]._tipInfo.itemID, "Two different rings")
	eq(rings[1]._next[1]._tipInfo.itemID, rings[2]._next[1]._tipInfo.itemID, "... with the same third choice")
	local cape = rowOf(CAPE)
	ok(cape and cape._tipInfo.sourceText:find("Baron Rivendare — Stratholme", 1, true), "A drop names its boss and dungeon")
	ok(not ep._bisSub._est:GetText():find("Estimated", 1, true), "WoWSims' own order is no estimate")
	for _, r in ipairs(shownItems()) do
		local item = Bis.getItem(r._tipInfo.itemID)
		ok(item.side ~= "A", "Nothing only the Alliance can get: " .. item.name)
	end
	local alt = helm._next[1]
	alt:GetScript("OnEnter")(alt)
	ok(_G.DungeonBookForeverLootTooltip:IsShown(), "The small pictures have the item's tooltip too")
	alt:GetScript("OnLeave")(alt)

	-- Only what drops in dungeons
	ep._bisSub._dungeonChk:SetChecked(true)
	click(ep._bisSub._dungeonChk)
	ok(#shownRows() > 12, "Dungeon drops for most slots")
	for _, r in ipairs(shownItems()) do
		local kind = kindOf(ns, r._tipInfo.itemID)
		ok(kind == "d" or kind == "t", "Only dungeon drops are left")
	end
	ok(not rowOf(LIONHEART), "... no crafted helmet")
	ep._bisSub._dungeonChk:SetChecked(false)
	click(ep._bisSub._dungeonChk)

	-- Before raids there is no raid item, unless WoWSims itself wears it there; the raid list has them
	local function raidItems()
		local n = 0
		for _, slot in ipairs(Bis.SLOTS) do
			for _, e in ipairs(Bis.getSlotItems(Bis.getSpec("WARRIOR", "fury"), slot.key, Bis.getRange())) do
				if e.item.raid and not e.pick then n = n + 1 end
			end
		end
		return n
	end
	eq(raidItems(), 0, "No raid items before raids")
	click(range("raid"))
	eq(Bis.getRange(), "raid", "The raid list")
	ok(raidItems() > 0, "... has raid items")
	click(range("pre"))

	-- Search, and one class at a time in the class menu
	g._searchBox:SetText("rivendare")
	if g._searchBox:GetScript("OnTextChanged") then g._searchBox:GetScript("OnTextChanged")(g._searchBox, true) end
	env.flushTimers()
	ok(rowOf(CAPE) and not rowOf(LIONHEART), "The search finds a boss's items")
	g._searchBox:SetText("")
	if g._searchBox:GetScript("OnTextChanged") then g._searchBox:GetScript("OnTextChanged")(g._searchBox, true) end
	env.flushTimers()
	ns.EndgameUI.setSelectedClass("ALL")
	ns.UI.updateDungeonGuide()
	ok(spec("fury"), "\"All Classes\" chosen on another page means the player's own class here")
	click(ep._bisBar._classBtn)
	local menu = _G.DungeonBookForeverClassMenu
	ok(menu:IsShown() and not menu._rows[1]:IsShown(), "The class menu has no \"All Classes\" here")
	for _, b in ipairs(menu._rows) do if b._classKey == "MAGE" then click(b); break end end
	ok(spec("frost") and not spec("fury") and not menu:IsShown(), "Another class")
	ok(ep._bisSub._est:GetText():find("Estimated", 1, true) and ep._bisNote:GetText():find("our own estimate", 1, true), "A spec without WoWSims' values says so")
	ok(ep._bisNote:GetText():find("github.com/wowsims", 1, true), "The page names its source")
	ns.EndgameUI.setSelectedClass(nil)
	SlashCmdList["DUNGEONBOOKFOREVER"]("tiers")
	ok(not ep._bisBar:IsShown() and not ep._bisSub:IsShown() and not ep._bisNote:IsShown() and not ep._bisHeads[1]:IsShown() and #shownRows() == 0, "Nothing of the page is left on another one")
	click(ep._tiersBar._classBtn)
	ok(menu._rows[1]:IsShown(), "The tier page's menu still has \"All Classes\"")
	ns.EndgameUI.closeClassMenu()

	-- A click on a drop opens its dungeon at the bosses' loot, where the item wears the mark
	SlashCmdList["DUNGEONBOOKFOREVER"]("bis")
	click(rowOf(CAPE))
	eq(g._selectedKey, "stratholme", "A click opens the dungeon")
	eq(g._activeTab, "loot", "... at its loot")
	local lootRow
	for _, r in ipairs(g._rightRows) do
		if r:IsShown() and r._item and r._item.itemID == CAPE then lootRow = r end
	end
	local mark = Bis.rowTag(CAPE)
	ok(mark and mark:find("BiS", 1, true), "The cape is one of the best three")
	ok(lootRow and lootRow._name:GetText():find(mark, 1, true) == 1, "Its loot row starts with the mark")
	ns.UI.H.showLootItemTip(lootRow, lootRow._item, false)
	local tip, found = _G.DungeonBookForeverLootTooltip, false
	for _, line in ipairs(tip._lines or {}) do
		local text = type(line) == "table" and (line.text or line[1]) or line
		if tostring(text):find("BiS, Fury: Before raids #", 1, true) then found = true end
	end
	ok(found, "The tooltip says for which spec and list, and at which place")
	eq(#Bis.tipLines(2589), 0, "Linen cloth is nobody's best")
	eq(Bis.rowTag(2589), nil, "... and has no mark")

	-- The marks can be switched off
	SlashCmdList["DUNGEONBOOKFOREVER"]("bis")
	ep._bisBar._markChk:SetChecked(false)
	click(ep._bisBar._markChk)
	eq(ns.db.bisMarks, false, "Marks off")
	eq(Bis.rowTag(CAPE), nil, "... no mark on the rows")
	eq(#Bis.tipLines(CAPE), 0, "... and no line in the tooltip")

	-- The talents choose the spec until the player does; a choice that agrees with them is not kept
	local points = { 5, 0, 46 }
	_G.GetNumTalentTabs = function() return 3 end
	_G.GetTalentTabInfo = function(i) return i, "Tree", "", 1, points[i] end
	env.advance(10)
	_G.DungeonBookForeverCharDB.bisSpec = {}
	eq(Bis.getSpecKey("WARRIOR"), "prot", "Points in the third tree: Protection")
	Bis.setSpecKey("WARRIOR", "prot")
	eq(_G.DungeonBookForeverCharDB.bisSpec.WARRIOR, nil, "Choosing it again saves nothing")
	points = { 0, 51, 0 }
	env.advance(10)
	eq(Bis.getSpecKey("WARRIOR"), "fury", "... so a respec is followed")
	_G.GetTalentTabInfo = function(i) return "Tree", 1, points[i] end
	points = { 31, 20, 0 }
	env.advance(10)
	eq(Bis.getSpecKey("WARRIOR"), "arms", "The older form of the same call")
	_G.GetTalentTabInfo = function() error("gone") end
	_G.C_SpecializationInfo = { GetSpecialization = function() return 2 end }
	env.advance(10)
	eq(Bis.getSpecKey("WARRIOR"), "fury", "Without it, the game's own spec")
	_G.C_SpecializationInfo = nil
	_G.C_ClassTalents = { GetActiveConfigID = function() return 7 end }
	_G.C_Traits = {
		GetConfigInfo = function() return { treeIDs = { 70 } } end,
		GetGroupDisplayInfoByTreeID = function() return { { groupID = 3, orderIndex = 3 }, { groupID = 1, orderIndex = 1 }, { groupID = 2, orderIndex = 2 } } end,
		GetTreeNodes = function() return { 11, 12, 13 } end,
		GetNodeInfo = function(_, n) return { activeRank = n == 13 and 5 or 1, groupIDs = { n - 10 } } end,
	}
	env.advance(10)
	eq(Bis.getSpecKey("WARRIOR"), "prot", "... or the talent tree's groups")

	for _, case in ipairs({ { true, "melee" }, { false, "ranged" } }) do
		env = makeEnv({ forever = case[1], level = 60, locale = "enUS", playerClass = "HUNTER" })
		points = { 0, 10, 41 }
		_G.GetNumTalentTabs = function() return 3 end
		_G.GetTalentTabInfo = function(i) return i, "Tree", "", 1, points[i] end
		env.advance(10)
		eq(env.ns.Bis.getSpecKey("HUNTER"), case[2], "Survival is a melee spec where the client's list has one")
	end

	-- A level 25 Alliance rogue, in Turkish
	env = makeEnv({ forever = true, level = 25, locale = "trTR", playerClass = "ROGUE", faction = "Alliance" })
	ns, Bis = env.ns, env.ns.Bis
	SlashCmdList["DUNGEONBOOKFOREVER"]("bis")
	ok(range("level"):IsShown() and range("level")._active, "While levelling the page starts at the player's level")
	ok(range("level")._label:GetText():find("(25)", 1, true), "... and names it")
	local rows = shownRows()
	ok(#rows > 13 and #shownItems() > 25, "Items for nearly every slot")
	for _, r in ipairs(shownItems()) do
		local item = Bis.getItem(r._tipInfo.itemID)
		ok(item.lvl <= 25 and not item.raid and item.side ~= "H", "Usable now: " .. item.name)
	end
	ok(_G.DungeonBookForeverFrame._endgamePane._bisSub._est:GetText():find("Tahmini", 1, true), "The levelling order is called an estimate")
	local hood = Bis.getSlotItems(Bis.getSpec("ROGUE", Bis.getSpecKey("ROGUE")), "BACK", "level")[1]
	ok(Bis.tipLines(hood.id)[1]:find("(25) 1. s", 1, true), "The tooltip's line in Turkish")
	env.state.playerLevel = 26
	ok(Bis.getRange() == "level" and Bis.rangeLabel("level"):find("26", 1, true), "The list follows the level")

	-- Classic Era has its own items and specs
	env = makeEnv({ forever = false, level = 60, locale = "enUS", playerClass = "WARLOCK", faction = "Horde" })
	ns, Bis = env.ns, env.ns.Bis
	SlashCmdList["DUNGEONBOOKFOREVER"]("bis")
	eq(#Bis.getSpecs("WARLOCK"), 1, "One list for the Classic Era warlock")
	ok(#shownRows() > 13 and #shownItems() > 40, "Classic Era's page has items")
	for _, r in ipairs(shownItems()) do ok(r._tipInfo.itemID < 40000, "No WoW Forever item on Classic Era: " .. r._tipInfo.itemID) end

	-- After a /reload that does not load the new files yet the book works as before
	env = makeEnv({ forever = true, level = 60, locale = "enUS" })
	env.ns.Bis = nil
	SlashCmdList["DUNGEONBOOKFOREVER"]("bis")
	g = _G.DungeonBookForeverFrame
	ok(g:IsShown() and not g._tabs.bis:IsShown() and not g._endgamePane:IsShown(), "Without the BiS files: no button, no page, no error")
end

-- ---------------------------------------------------------------------------------------------
-- Scenario 24: a click on an item goes to it: its dungeon, its boss, its row in view and lit
do
	print("Scenario 24: from an item to its boss")
	local function click(b) b:GetScript("OnClick")(b, "LeftButton") end
	local function litRows(g)
		local out = {}
		for _, r in ipairs(g._rightRows) do
			if r:IsShown() and r._item and r._item.focused then out[#out + 1] = r end
		end
		return out
	end

	-- Every piece of every tier set that names a dungeon: the book knows its row there, or at least its boss's
	for _, forever in ipairs({ true, false }) do
		local env = makeEnv({ forever = forever, level = 60, locale = "enUS", playerClass = "MAGE" })
		local ns = env.ns
		SlashCmdList["DUNGEONBOOKFOREVER"]("tiers")
		local g = _G.DungeonBookForeverFrame
		local items, bosses, clicked, lost = 0, 0, {}, {}
		for _, cf in ipairs(ns.CLASS_ORDER) do
			for _, set in ipairs(ns.Core.getTierSetsForClass(cf)) do
				for _, p in ipairs(set.items) do
					local loot = p.dk and ns.Core.getDungeonLoot(p.dk)
					local found
					for _, b in ipairs(loot and loot.bosses or {}) do
						for _, tup in ipairs(b.items or {}) do if tup[1] == p.id then found = "item" end end
						if not found and (p.src or ""):sub(1, #b.n) == b.n then found = "boss" end
					end
					for _, tup in ipairs(loot and loot.trash or {}) do if tup[1] == p.id then found = "item" end end
					if found == "item" then items = items + 1 elseif found then bosses = bosses + 1
					elseif not p.qid then lost[#lost + 1] = p.id .. " (" .. tostring(p.src) .. ")" end
					if found == "item" and not clicked[p.dk] then -- one click for every dungeon
						clicked[p.dk] = true
						ns.UI.openDungeonItem(p.dk, p.id)
						local lit = litRows(g)
						ok(#lit == 1 and lit[1]._item.itemID == p.id, (forever and "Forever " or "Era ") .. cf .. " " .. p.id .. ": its row is lit, and only that")
						eq(g._selectedKey, p.dk, "... in its dungeon")
					end
				end
			end
		end
		eq(#lost, 0, "Tier pieces without a way to their boss: " .. table.concat(lost, "; "))
		ok(items > 40, "Tier pieces with a row of their own: " .. items)
	end

	-- A mage clicks Magister's Mantle on the tier page
	local env = makeEnv({ forever = true, level = 60, locale = "enUS", playerClass = "MAGE", faction = "Horde" })
	local ns = env.ns
	SlashCmdList["DUNGEONBOOKFOREVER"]("tiers")
	local g = _G.DungeonBookForeverFrame
	local ep = g._endgamePane
	local card
	for _, c in ipairs(ep._tierCards) do
		if c:IsShown() and c._tipInfo.itemID == 16689 then card = c end
	end
	ok(card, "Magister's Mantle is on the tier page")
	ok(card._src:GetText():find("Shoulder", 1, true) and card._src:GetText():find("Ras Frostwhisper", 1, true), "Its card names the slot and the boss")
	card:GetScript("OnEnter")(card)
	card:GetScript("OnLeave")(card)
	g._scroll:SetHeight(330) -- as tall as in the game
	click(card)
	local lit = litRows(g)[1]
	ok(g._rightPane:IsShown() and g._selectedKey == "scholomance" and g._activeTab == "loot", "A click opens Scholomance at the bosses' loot")
	ok(lit and lit._item.itemID == 16689 and lit._item.bossName == "Ras Frostwhisper", "... at Ras Frostwhisper's Mantle")
	ok(lit._followEdge:IsShown() and lit._hl:IsShown(), "... lit")
	local bossY
	for _, r in ipairs(g._rightRows) do
		if r:IsShown() and r._item and r._item.kind == "lootBoss" and r._item.bossName == "Ras Frostwhisper" then bossY = r._item._y end
	end
	ok(bossY > 340 and g._scroll._scrollY > 0, "Far down the list, so the page scrolls there")
	ok(g._scroll._scrollY <= bossY and lit._item._y - g._scroll._scrollY < 340, "... with the boss's name and the item in view")
	env.flushTimers()
	ok(lit._item._y - g._scroll._scrollY < 340, "... also a moment later")
	lit:GetScript("OnEnter")(lit)
	lit:GetScript("OnLeave")(lit)
	ok(lit._followEdge:IsShown(), "The light stays after the mouse went over it")

	-- Two cells beside each other, none on top of another
	local seen = {}
	for _, r in ipairs(g._rightRows) do
		if r:IsShown() and r._item.kind == "lootItem" then
			local pt = r._points[1]
			local at = pt[4] .. ":" .. pt[5]
			ok(not seen[at], "No two items in one place: " .. at)
			seen[at] = true
		end
	end
	ok(lit._pic:IsShown() and lit._sub:GetText():find("iLv", 1, true), "An item shows its picture, slot and level")

	-- Back to the tier page, where the click was
	ok(g._backBtn._label:GetText():find("Tier Sets", 1, true), "The way back is the tier page")
	click(g._backBtn)
	ok(ep:IsShown() and ep._tiersBar:IsShown() and not g._rightPane:IsShown(), "... one click")

	-- A folded boss opens, and "Only for me" does not hide the item that was asked for
	ns.db.lootOnlyForMe = true
	ns.UI.openDungeonItem("scholomance", 16689, "Ras Frostwhisper")
	for _, r in ipairs(g._rightRows) do
		if r:IsShown() and r._item.kind == "lootBoss" and r._item.bossName == "Ras Frostwhisper" then click(r); break end
	end
	eq(#litRows(g), 0, "The boss's list is folded")
	local plate -- a drop a mage cannot use
	for _, b in ipairs(ns.Core.getDungeonLoot("scholomance").bosses) do
		for _, tup in ipairs(b.items) do
			if b.n == "Ras Frostwhisper" and tup[1] ~= 16689 then plate = plate or tup[1] end
		end
	end
	local usable = ns.Core.isItemUsableByClass
	ns.Core.isItemUsableByClass = function(id, ...) return id ~= plate and usable(id, ...) end
	ns.UI.openDungeonItem("scholomance", plate, "Ras Frostwhisper")
	ok(#litRows(g) == 1 and litRows(g)[1]._item.itemID == plate, "Asked for by a click: unfolded, and shown although it is not for this class")
	ns.Core.isItemUsableByClass = usable
	ns.db.lootOnlyForMe = false

	-- An item the book does not know at that boss: the boss himself. Another dungeon, or opening the book again: no light
	ns.UI.openDungeonItem("scholomance", 999999, "Vectus")
	ok(#litRows(g) == 1 and litRows(g)[1]._item.kind == "lootBoss" and litRows(g)[1]._item.bossName == "Vectus", "Then the boss's own row")
	ns.UI.openDungeonGuide("scholomance")
	eq(#litRows(g), 0, "Opened the ordinary way, nothing is lit")
	ok(g._backBtn._label:GetText():find("Dungeons", 1, true), "... and the way back is the dungeons")
	ns.UI.openDungeonItem("deadmines", 999999, "Nobody")
	eq(g._selectedKey, "deadmines", "Neither item nor boss known: the dungeon, as before")

	-- A trash drop
	local trash = ns.Core.getDungeonLoot("scholomance").trash[1][1]
	ns.UI.openDungeonItem("scholomance", trash)
	ok(#litRows(g) == 1 and litRows(g)[1]._item.itemID == trash, "A drop of the trash or of a boss, wherever it is")

	-- The quests' rows use the same buttons: no item picture is left on them
	click(g._modeTabs.quests)
	for _, r in ipairs(g._rightRows) do
		ok(not (r:IsShown() and r._pic and r._pic:IsShown()), "No item picture on a quest row")
	end
end

print("SIM DONE")
