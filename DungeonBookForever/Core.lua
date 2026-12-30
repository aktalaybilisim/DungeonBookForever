local ADDON, ns = ...

local Core = {}
ns.Core = Core

local Util = ns.Util
local L, T = ns.L, ns.T

local qMods = nil
local questCache = {}
local Special = { dungeonMetaIndex = nil }
local PerfCache = {
	questStatus = {},
	dungeonList = nil,
	dungeonBookList = nil,
	dungeonLoot = {},
	lootTables = {},
	questTables = {},
	questIndex = {},
	requestedItems = {},
	itemCardCache = {},
	itemRefreshPending = false,
	dungeonOutdoor = {},
	otherFaction = {},
	activeDungeons = nil,
	logSig = nil,
	logIdsSig = nil,
	questieReadyHooked = false,
	questiePollActive = false,
	questiePollTries = 0,
}

ns.activeTarget = nil
ns.arrivedAt = nil

local function copyDefaults(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			copyDefaults(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
end

function Core.print(msg)
	local text = "|cff5cc8ffDungeon Book Forever:|r " .. T(tostring(msg))
	if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(text)
	end
end

-- Optional companion bridge to Navigator Forever (returns nil when standalone)
function Core.getNavAPI()
	local api = _G and _G.NavigatorForeverAPI
	if type(api) == "table" then return api end
	return nil
end

function Core.hasNavigator()
	return Core.getNavAPI() ~= nil
end

function Core.getPlayerFactionBit()
	local f = UnitFactionGroup and UnitFactionGroup("player")
	if f == "Alliance" then return 1 end
	if f == "Horde" then return 2 end
	return 3
end

function Core.getPlayerLevel()
	local lvl = UnitLevel and UnitLevel("player")
	if ns.isSecret(lvl) or type(lvl) ~= "number" or lvl <= 0 then return 60 end
	return lvl
end

function Core.getPlayerClassToken()
	if not UnitClass then return nil end
	local ok, _, cls = pcall(UnitClass, "player")
	if ok and type(cls) == "string" and cls ~= "" and not ns.isSecret(cls) then return cls end
	return nil
end
Core.getPlayerClass = Core.getPlayerClassToken

function Core.getPlayerFaction()
	local f = UnitFactionGroup and UnitFactionGroup("player")
	if type(f) == "string" and not ns.isSecret(f) then return f end
	return "Horde"
end

function Core.getMapName(mapID)
	if not mapID then return "" end
	if C_Map and C_Map.GetMapInfo then
		local ok, info = pcall(C_Map.GetMapInfo, mapID)
		if ok and info and info.name and not ns.isSecret(info.name) then
			return info.name
		end
	end
	return "Map " .. tostring(mapID)
end

function Core.getParentMapID(mapID)
	if not mapID or not C_Map or not C_Map.GetMapInfo then return nil end
	local ok, info = pcall(C_Map.GetMapInfo, mapID)
	if ok and info and info.parentMapID and not ns.isSecret(info.parentMapID)
		and type(info.parentMapID) == "number" and info.parentMapID > 0 then
		return info.parentMapID
	end
	return nil
end

function Core.getContinentOf(mapID)
	for _ = 1, 5 do
		if not mapID then return nil end
		if mapID == 1414 or mapID == 1415 then return mapID end
		local cid = ns.ZONE_CONTINENT and ns.ZONE_CONTINENT[mapID]
		if cid then return cid end
		mapID = Core.getParentMapID(mapID)
	end
	return nil
end

function Core.getPlayerMapAndPos()
	if not C_Map or not C_Map.GetBestMapForUnit then return nil, nil, nil end
	local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
	if not ok or not mapID or ns.isSecret(mapID) then return nil, nil, nil end
	local ok2, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
	if not ok2 or not pos then return mapID, nil, nil end
	local ok3, nx, ny = pcall(pos.GetXY, pos)
	if not ok3 or not nx or not ny or ns.isSecret(nx) or ns.isSecret(ny) then
		return mapID, nil, nil
	end
	return mapID, nx, ny
end

function Core.getPlayerPosOnMap(mapID)
	if not mapID or not C_Map or not C_Map.GetPlayerMapPosition then return nil, nil end
	local ok, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
	if not ok or not pos then return nil, nil end
	local ok2, nx, ny = pcall(pos.GetXY, pos)
	if not ok2 or not nx or not ny or ns.isSecret(nx) or ns.isSecret(ny) then
		return nil, nil
	end
	return nx, ny
end

function Core.getMapWorldSize(mapID)
	if not mapID or not C_Map or not C_Map.GetMapWorldSize then return nil, nil end
	local ok, w, h = pcall(C_Map.GetMapWorldSize, mapID)
	if ok and not ns.isSecret(w) and not ns.isSecret(h)
		and type(w) == "number" and w > 0 and type(h) == "number" and h > 0 then
		return w, h
	end
	return nil, nil
end

local vec2Fn, vec2Scratch = nil, nil
local function reuseVec2(nx, ny)
	if vec2Fn ~= CreateVector2D or not vec2Scratch then
		vec2Fn = CreateVector2D
		vec2Scratch = CreateVector2D(nx, ny)
	elseif vec2Scratch.SetXY then
		vec2Scratch:SetXY(nx, ny)
	else
		vec2Scratch.x, vec2Scratch.y = nx, ny
	end
	return vec2Scratch
end

function Core.readXY(pos)
	if type(pos) ~= "table" then return nil, nil end
	local x, y
	if pos.GetXY then
		local ok, a, b = pcall(pos.GetXY, pos)
		if not ok then return nil, nil end
		x, y = a, b
	else
		x, y = pos.x, pos.y
	end
	if ns.isSecret(x) or ns.isSecret(y) or type(x) ~= "number" or type(y) ~= "number" then return nil, nil end
	return x, y
end

function Core.getWorldPos(mapID, nx, ny)
	if not (mapID and nx and ny and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end
	local ok, continent, world = pcall(C_Map.GetWorldPosFromMapPos, mapID, reuseVec2(nx, ny))
	if not ok or ns.isSecret(continent) or type(continent) ~= "number" then return nil end
	local wx, wy = Core.readXY(world)
	if not wx then return nil end
	return continent, wx, wy
end

function Core.estimateLocDistance(loc)
	if not loc or not loc.mapID or not loc.nx or not loc.ny then return 3, nil end
	local pMap, px, py = Core.getPlayerMapAndPos()
	if not pMap then return 3, nil end
	if pMap == loc.mapID and px and py then
		local ww, wh = Core.getMapWorldSize(pMap)
		local yd = Util.estimateYards(px, py, loc.nx, loc.ny, ww, wh)
		if yd then return 0, yd end
		local dx, dy = loc.nx - px, loc.ny - py
		return 0, math.floor(math.sqrt(dx * dx + dy * dy) * 3000 + 0.5)
	end
	if px and py then
		local c1, x1, y1 = Core.getWorldPos(pMap, px, py)
		if c1 and x1 and y1 then
			local c2, x2, y2 = Core.getWorldPos(loc.mapID, loc.nx, loc.ny)
			if c2 and x2 and y2 and c1 == c2 then
				local dx, dy = x2 - x1, y2 - y1
				return 1, math.floor(math.sqrt(dx * dx + dy * dy) + 0.5)
			end
		end
	end
	local pCont, tCont = Core.getContinentOf(pMap), Core.getContinentOf(loc.mapID)
	if pCont and tCont and pCont == tCont then return 1, nil end
	return 2, nil
end

function Core.formatMoney(copper, useTextures, compact)
	local c = tonumber(copper) or 0
	if c <= 0 then return nil end
	local g = math.floor(c / 10000)
	local s = math.floor((c % 10000) / 100)
	local k = c % 100
	if useTextures then
		if not compact then
			local ci = _G and _G.C_CurrencyInfo
			local fn = (type(ci) == "table" and ci.GetCoinTextureString) or GetCoinTextureString
			if type(fn) == "function" then
				local ok, str = pcall(fn, c)
				if ok and type(str) == "string" and str ~= "" then return str end
			end
		end
		local parts = {}
		if g > 0 then parts[#parts + 1] = tostring(g) .. "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12:1:-1|t" end
		if s > 0 then parts[#parts + 1] = tostring(s) .. "|TInterface\\MoneyFrame\\UI-SilverIcon:12:12:1:-1|t" end
		if (not compact or g == 0) and (k > 0 or #parts == 0) then
			parts[#parts + 1] = tostring(k) .. "|TInterface\\MoneyFrame\\UI-CopperIcon:12:12:1:-1|t"
		end
		if #parts > 0 then return table.concat(parts, " ") end
	end
	local parts = {}
	if g > 0 then parts[#parts + 1] = string.format("|cffffd700%dg|r", g) end
	if s > 0 then parts[#parts + 1] = string.format("|cffc7c7cf%ds|r", s) end
	if k > 0 or #parts == 0 then parts[#parts + 1] = string.format("|cffeda55f%dc|r", k) end
	return table.concat(parts, " ")
end

-- ---------------------------------------------------------------------------------------------
-- Navigation & Map Bridge (prefers Navigator Forever 3D Arrow, falls back to TomTom / Blizzard Pin)

function Core.mapLocked(opening)
	if not (InCombatLockdown and InCombatLockdown()) then return false end
	if ns.isClassicEra and not opening then return false end
	Core.print(L("Savaş sırasında harita açılamaz.", "Can't open World Map while in combat."))
	return true
end

-- WoW Forever's own call to open the world map or switch it (Classic Era has none). The game's code does the work then, not
-- the addon's: with SetMapID or ToggleWorldMap called from here, what the map and the Quest Log keep is marked as the
-- addon's, and the game's quest tracker, which reads some of it, fails in combat (see Core.openQuestDetails). True when
-- the map shows mapID; when the game did not do it, Core.showMap does it the old way.
local function openMapByGame(mapID)
	if not (C_Map and C_Map.OpenWorldMap) then return false end
	pcall(C_Map.OpenWorldMap, mapID)
	return WorldMapFrame:IsShown() and WorldMapFrame:GetMapID() == mapID
end

-- Shows mapID on the world map: every opening and every switch goes through here. openIfClosed: opens a closed map too.
function Core.showMap(mapID, openIfClosed)
	if not mapID then return false end
	local nav = Core.getNavAPI()
	if not openIfClosed and nav and type(nav.showMap) == "function" then
		local ok, res = pcall(nav.showMap, mapID)
		if ok then return res == true end
	end
	local wm = WorldMapFrame
	if not wm then return false end
	local shown = wm:IsShown()
	if not shown and not openIfClosed then return false end
	if not (shown and wm:GetMapID() == mapID) then
		if Core.mapLocked(not shown) then return false end
		if not openMapByGame(mapID) then
			if not wm:IsShown() and _G.ToggleWorldMap then pcall(_G.ToggleWorldMap) end
			if wm:GetMapID() ~= mapID then pcall(wm.SetMapID, wm, mapID) end
		end
	end
	if ns.UI and ns.UI.updateMapPin then ns.UI.updateMapPin() end
	return wm:IsShown() and wm:GetMapID() == mapID
end

function Core.setBlizzardPin(mapID, nx, ny)
	if not mapID or not nx or not ny then return false end
	if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then
		return false
	end
	if type(C_Map.CanSetUserWaypointOnMap) == "function" then
		local okCan, canSet = pcall(C_Map.CanSetUserWaypointOnMap, mapID)
		if okCan and canSet == false then return false end
	end
	local okC, pt = pcall(UiMapPoint.CreateFromCoordinates, mapID, nx, ny)
	if not (okC and pt) then return false end
	local okS = pcall(C_Map.SetUserWaypoint, pt)
	if not okS then return false end
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
		pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
	end
	return true
end

function Core.clearTomTomPin()
	if ns.tomtomUid and TomTom and type(TomTom.RemoveWaypoint) == "function" then
		pcall(TomTom.RemoveWaypoint, TomTom, ns.tomtomUid)
	end
	ns.tomtomUid = nil
end

function Core.setTomTomPin(mapID, nx, ny, label)
	if not mapID or not nx or not ny or not TomTom then return false end
	local addFn = (type(TomTom.AddWaypoint) == "function" and TomTom.AddWaypoint)
		or (type(TomTom.AddMFWaypoint) == "function" and TomTom.AddMFWaypoint)
		or nil
	if not addFn then return false end
	Core.clearTomTomPin()
	local ok, uid = pcall(addFn, TomTom, mapID, nx, ny, {
		title = T(label or L("Zindan Kitabı", "Dungeon Book")),
		persistent = false, minimap = true, world = true, crazy = true,
		from = "DungeonBookForever",
	})
	if ok then
		ns.tomtomUid = uid
		return true
	end
	return false
end

-- Coordinate Blizzard native User Waypoint (shared by Leatrix Maps, Mapster, ElvUI, WaypointUI,
-- MapPinEnhanced, Questie, etc.), TomTom (plus TomTom-compatible arrow addons), and our standalone
-- World Map icon+title overlay pin together.
function Core.setMapPin(mapID, nx, ny, label, meta)
	local blizzOk = Core.setBlizzardPin(mapID, nx, ny)
	local ttOk = Core.setTomTomPin(mapID, nx, ny, label)
	ns.mapPin = {
		mapID = mapID,
		nx = nx,
		ny = ny,
		title = (meta and meta.title) or label or L("Hedef", "Target"),
		sub = meta and meta.sub or nil,
		kind = (meta and meta.kind) or "pin",
	}
	if ns.UI and ns.UI.updateMapPin then ns.UI.updateMapPin() end
	return blizzOk or ttOk or (ns.mapPin ~= nil), blizzOk, ttOk
end

function Core.getActiveTarget()
	local nav = Core.getNavAPI()
	if nav and type(nav.getActiveTarget) == "function" then
		local ok, t = pcall(nav.getActiveTarget)
		if ok then return t end
	end
	return ns.activeTarget
end

function Core.getArrivedAt()
	local nav = Core.getNavAPI()
	if nav and type(nav.getArrivedAt) == "function" then
		local ok, t = pcall(nav.getArrivedAt)
		if ok then return t end
	end
	return ns.arrivedAt
end

function Core.setWaypoint(mapID, nx, ny, label, meta)
	if not mapID or not nx or not ny then return false end
	local nav = Core.getNavAPI()
	if nav and type(nav.setWaypoint) == "function" then
		local ok = pcall(nav.setWaypoint, mapID, nx, ny, label)
		if ok then
			ns.activeTarget = Core.getActiveTarget() or { mapID = mapID, nx = nx, ny = ny, label = label }
			return true
		end
	end
	local target = { mapID = mapID, nx = nx, ny = ny, label = label }
	ns.activeTarget = target
	ns.arrivedAt = nil
	Core.setMapPin(mapID, nx, ny, label, meta)
	Core.print(string.format(
		L("Rota işaretlendi: %s — %s (%s)", "Waypoint set: %s — %s (%s)"),
		tostring(label or L("Hedef", "Target")),
		Core.getMapName(mapID),
		Util.formatCoords(nx, ny)
	))
	return true
end

function Core.clearWaypoint(silent)
	local nav = Core.getNavAPI()
	if nav and type(nav.clearWaypoint) == "function" then
		pcall(nav.clearWaypoint, silent)
	else
		Core.clearTomTomPin()
		if C_Map and C_Map.ClearUserWaypoint and C_Map.HasUserWaypoint then
			local ok, has = pcall(C_Map.HasUserWaypoint)
			if ok and has then pcall(C_Map.ClearUserWaypoint) end
		end
	end
	ns.activeTarget = nil
	ns.arrivedAt = nil
	ns.mapPin = nil
	if ns.UI and ns.UI.updateMapPin then ns.UI.updateMapPin() end
end

-- ---------------------------------------------------------------------------------------------
-- Optional Questie Runtime Interop & Blizzard Quest Log Helpers

local function getQuestieModules()
	if qMods and qMods.Journey and qMods.Journey.zoneMap then
		return qMods
	end
	if not QuestieLoader or not QuestieLoader.ImportModule then return nil end
	local ok, QDB = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
	local ok2, ZDB = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
	local ok3, QJ = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieJourney")
	if not (ok and ok2 and ok3 and QDB and ZDB and QJ and QJ.zoneMap and QDB.DoableStates) then
		return nil
	end
	local _, QC = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieCorrections")
	local _, QE = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieEvent")
	local _, QBL = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieQuestBlacklist")
	local _, QXP = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestXP")
	local _, QRep = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieReputation")
	qMods = {
		DB = QDB, ZoneDB = ZDB, Journey = QJ,
		Corrections = QC, Event = QE, Blacklist = QBL,
		XP = QXP, Rep = QRep,
	}
	return qMods
end

function Core.hasQuestie()
	return getQuestieModules() ~= nil
end

-- "missing" or "disabled" when Questie does not run; nil when it does, also while it is still starting
function Core.getQuestieProblem()
	if QuestieLoader or getQuestieModules() then return nil end
	local info = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
	if type(info) == "function" then
		local ok, name, _, _, _, reason = pcall(info, "Questie")
		if ok and name and reason ~= "MISSING" then return "disabled" end
	end
	return "missing"
end

-- Built-in MIT AllTheThings quest catalog (lazy-built once per client; powers standalone mode and supplements Questie)
function Core.getQuestCatalog()
	local src = ns.DUNGEON_QUEST_SOURCES
	local which = ns.isForever and "forever" or "era"
	if type(src) ~= "table" or type(src[which]) ~= "function" then return nil end
	local t = PerfCache.questTables[which]
	if t == nil then
		local ok, res = pcall(src[which])
		t = ok and type(res) == "table" and res or false
		PerfCache.questTables[which] = t
		if t then
			local byId = {}
			for dKey, list in pairs(t.dungeons or {}) do
				for i = 1, #list do
					local q = list[i]
					if type(q) == "table" and type(q.id) == "number" and not byId[q.id] then
						byId[q.id] = { q = q, dungeonKey = dKey }
					end
				end
			end
			PerfCache.questIndex[which] = byId
		end
	end
	return t or nil
end

function Special.getCatalogEntry(qid)
	if type(qid) ~= "number" then return nil, nil end
	local cat = Core.getQuestCatalog()
	if not cat then return nil, nil end
	local which = ns.isForever and "forever" or "era"
	local byId = PerfCache.questIndex[which]
	local hit = byId and byId[qid] or nil
	if hit then return hit.q, hit.dungeonKey end
	return nil, nil
end

function Special.getCatalogPreName(qid)
	if type(qid) ~= "number" then return nil end
	local cat = Core.getQuestCatalog()
	return cat and cat.preNames and cat.preNames[qid] or nil
end

function Special.getCatalogDungeonQuests(key)
	if type(key) ~= "string" or key == "" then return nil end
	local cat = Core.getQuestCatalog()
	if not (cat and cat.dungeons) then return nil end
	local ak = (Special.LOOT_ALIAS and Special.LOOT_ALIAS[key]) or key
	return cat.dungeons[ak] or cat.dungeons[key]
end

local function isQuestCompletedAPI(qid)
	if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
		local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, qid)
		if ok and done then return true end
	end
	return false
end

local function isQuestOnLogAPI(qid)
	if C_QuestLog and C_QuestLog.IsOnQuest then
		local ok, on = pcall(C_QuestLog.IsOnQuest, qid)
		if ok and on then return true end
	end
	return false
end

function Core.isQuestInLog(qid)
	return isQuestOnLogAPI(qid)
end

function Core.isQuestComplete(qid)
	if type(qid) ~= "number" then return false end
	if C_QuestLog and C_QuestLog.IsComplete then
		local ok, comp = pcall(C_QuestLog.IsComplete, qid)
		if ok then return (not ns.isSecret(comp)) and comp == true end
	end
	if IsQuestComplete then
		local ok, comp = pcall(IsQuestComplete, qid)
		if ok and not ns.isSecret(comp) and comp then return true end
	end
	return false
end

function Core.getQuestLogIndex(questId)
	local getIndex = C_QuestLog and C_QuestLog.GetLogIndexForQuestID or _G.GetQuestLogIndexByID
	if type(getIndex) ~= "function" then return nil end
	local ok, idx = pcall(getIndex, questId)
	return ok and type(idx) == "number" and idx > 0 and idx or nil
end

function Core.withQuestSelected(questId, fn)
	local idx = Core.getQuestLogIndex(questId)
	if not idx or type(SelectQuestLogEntry) ~= "function" then return false end
	local okP, prev
	if type(_G.GetQuestLogSelection) == "function" then okP, prev = pcall(_G.GetQuestLogSelection) end
	pcall(SelectQuestLogEntry, idx)
	local ok, res = pcall(fn)
	if okP and type(prev) == "number" and prev > 0 then pcall(SelectQuestLogEntry, prev) end
	return true, ok and res or nil
end

local function questDoableState(QDB, qid)
	local ok, _, _, state = pcall(QDB.IsDoableVerbose, qid, true, true, false)
	if ok then return state end
	return nil
end

local function questKnownByQuestie(m, qid)
	if not (m and m.DB and m.DB.QueryQuestSingle) then return false end
	if m.DB.QuestPointers and not m.DB.QuestPointers[qid] then return false end
	return true
end

local function queryBlizzQuestTitle(qid)
	if C_QuestLog and C_QuestLog.GetTitleForQuestID then
		local ok, t = pcall(C_QuestLog.GetTitleForQuestID, qid)
		if ok and type(t) == "string" and t ~= "" and not ns.isSecret(t) then return t end
	end
	if QuestUtils_GetQuestName then
		local ok, t = pcall(QuestUtils_GetQuestName, qid)
		if ok and type(t) == "string" and t ~= "" and not ns.isSecret(t) then return t end
	end
	return nil
end

local function queryQuestNameAndLevel(QDB, qid)
	local name, lvl = nil, 0
	if QDB and QDB.QueryQuestSingle and (not QDB.QuestPointers or QDB.QuestPointers[qid]) then
		local okN, n = pcall(QDB.QueryQuestSingle, qid, "name")
		local okL, l = pcall(QDB.QueryQuestSingle, qid, "questLevel")
		if okN and type(n) == "string" and n ~= "" then name = n end
		if okL and type(l) == "number" and l > 0 then lvl = l end
	end
	if not name or lvl == 0 then
		local entry = Special.getCatalogEntry(qid)
		if not name then
			name = queryBlizzQuestTitle(qid) or (entry and entry.n) or Special.getCatalogPreName(qid)
		end
		if lvl == 0 and entry then
			lvl = entry.lv or entry.rlv or 0
		end
	end
	return name or ("Quest #" .. tostring(qid)), lvl
end

local function getQuestNextID(QDB, qid)
	if not (QDB and QDB.QueryQuestSingle) then return 0 end
	local okN, nxt = pcall(QDB.QueryQuestSingle, qid, "nextQuestInChain")
	if okN and type(nxt) == "number" and nxt > 0 then return nxt end
	local okB, bc = pcall(QDB.QueryQuestSingle, qid, "breadcrumbForQuestId")
	if okB and type(bc) == "number" and bc > 0 then return bc end
	return 0
end

local function getQuestPreIDs(QDB, qid)
	if QDB and QDB.QueryQuestSingle and (not QDB.QuestPointers or QDB.QuestPointers[qid]) then
		local okS, preS = pcall(QDB.QueryQuestSingle, qid, "preQuestSingle")
		if okS and type(preS) == "table" and #preS > 0 then return preS, "one" end
		local okG, preG = pcall(QDB.QueryQuestSingle, qid, "preQuestGroup")
		if okG and type(preG) == "table" and #preG > 0 then return preG, "all" end
	end
	local entry = Special.getCatalogEntry(qid)
	if entry and type(entry.pre) == "table" and #entry.pre > 0 then
		return entry.pre, "one"
	end
	return nil, nil
end

local function queryQuestRewardsCompact(m, qid)
	if not m then return 0, 0, nil end
	local xp, money, repText = 0, 0, nil
	if m.XP then
		if m.XP.GetQuestLogRewardXP then
			local okX, v = pcall(m.XP.GetQuestLogRewardXP, m.XP, qid, true)
			if okX and type(v) == "number" and v > 0 then xp = v end
		end
		if m.XP.GetQuestRewardMoney then
			local okM, v = pcall(m.XP.GetQuestRewardMoney, qid)
			if okM and type(v) == "number" and v > 0 then money = v end
		end
	end
	if m.Rep and m.Rep.GetReputationReward and m.Rep.GetReputationRewardString then
		local okR, repTbl = pcall(m.Rep.GetReputationReward, qid)
		if okR and type(repTbl) == "table" and next(repTbl) ~= nil then
			local okS, s = pcall(m.Rep.GetReputationRewardString, repTbl)
			if okS and type(s) == "string" and s ~= "" then repText = s end
		end
	end
	return xp, money, repText
end

function Core.clearQuestCache(resetIndex)
	for k in pairs(questCache) do questCache[k] = nil end
	for k in pairs(PerfCache.questStatus) do PerfCache.questStatus[k] = nil end
	PerfCache.activeDungeons = nil
	if resetIndex then
		if not QuestieLoader then qMods = nil end
		PerfCache.dungeonList = nil
		PerfCache.dungeonBookList = nil
		for k in pairs(PerfCache.dungeonOutdoor) do PerfCache.dungeonOutdoor[k] = nil end
		for k in pairs(PerfCache.otherFaction) do PerfCache.otherFaction[k] = nil end
	end
end

local ALLIANCE_REPS = { [47] = true, [54] = true, [69] = true, [72] = true, [469] = true, [509] = true, [730] = true,
	[890] = true, [891] = true, [930] = true, [1134] = true }
local HORDE_REPS = { [67] = true, [68] = true, [76] = true, [81] = true, [510] = true, [530] = true, [729] = true,
	[889] = true, [892] = true, [911] = true, [1133] = true }

local function isOtherFactionQuest(m, qid, myFaction)
	if myFaction ~= "Alliance" and myFaction ~= "Horde" then return false end
	local fk = myFaction .. ":" .. tostring(qid)
	local cached = PerfCache.otherFaction[fk]
	if cached ~= nil then return cached end
	local QDB = m.DB
	local mineReps = (myFaction == "Alliance") and ALLIANCE_REPS or HORDE_REPS
	local otherReps = (myFaction == "Alliance") and HORDE_REPS or ALLIANCE_REPS

	local reps
	if m.Rep and m.Rep.GetReputationReward then
		local ok, r = pcall(m.Rep.GetReputationReward, qid)
		if ok then reps = r end
	end
	if type(reps) ~= "table" and QDB.QueryQuestSingle then
		local ok, r = pcall(QDB.QueryQuestSingle, qid, "reputationReward")
		if ok then reps = r end
	end
	if type(reps) == "table" then
		local gainsMine, gainsOther = false, false
		for _, e in pairs(reps) do
			if type(e) == "table" and type(e[1]) == "number" and type(e[2]) == "number" and e[2] > 0 then
				if mineReps[e[1]] then gainsMine = true end
				if otherReps[e[1]] then gainsOther = true end
			end
		end
		if gainsMine then PerfCache.otherFaction[fk] = false; return false end
		if gainsOther then PerfCache.otherFaction[fk] = true; return true end
	end

	if not QDB.QueryNPCSingle or not QDB.QueryQuestSingle then
		PerfCache.otherFaction[fk] = false
		return false
	end
	local mine = (myFaction == "Alliance") and "A" or "H"
	local other = (myFaction == "Alliance") and "H" or "A"
	local function npcSide(list)
		if type(list) ~= "table" then return nil end
		local sawOther = false
		for _, npcId in pairs(list) do
			if type(npcId) == "number" then
				local ok, f = pcall(QDB.QueryNPCSingle, npcId, "friendlyToFaction")
				if ok then
					if f == "AH" or f == mine then return "mine" end
					if f == other then sawOther = true end
				end
			end
		end
		return sawOther and "other" or nil
	end
	local okS, startedBy = pcall(QDB.QueryQuestSingle, qid, "startedBy")
	local side = (okS and type(startedBy) == "table") and npcSide(startedBy[1]) or nil
	if side then
		local res = (side == "other")
		PerfCache.otherFaction[fk] = res
		return res
	end
	local okF, finishedBy = pcall(QDB.QueryQuestSingle, qid, "finishedBy")
	side = (okF and type(finishedBy) == "table") and npcSide(finishedBy[1]) or nil
	local res = (side == "other")
	PerfCache.otherFaction[fk] = res
	return res
end

function Special.isForOthers(m, qid)
	if isQuestOnLogAPI(qid) or isQuestCompletedAPI(qid) then return false end
	local DS = m.DB.DoableStates
	local state = questDoableState(m.DB, qid)
	if state and (state == DS.WRONG_RACE or state == DS.WRONG_CLASS) then return true end
	local myFaction = UnitFactionGroup and UnitFactionGroup("player")
	if ns.isSecret(myFaction) then return false end
	return isOtherFactionQuest(m, qid, myFaction)
end

local function normDungeonName(s)
	if type(s) ~= "string" or s == "" or ns.isSecret(s) then return "" end
	local low = s:lower():gsub("^the%s+", "")
	return (low:gsub("[^%a%d]", ""))
end
Core.normDungeonName = normDungeonName

function Special.resolveParentArea(ZDB, aid)
	if type(aid) ~= "number" then return nil end
	if ZDB and ZDB.GetParentZoneId then
		local ok, pid = pcall(ZDB.GetParentZoneId, ZDB, aid)
		if ok and type(pid) == "number" and pid > 0 then return pid end
	end
	return aid
end

-- Non-dungeon areas Questie files in its dungeon table (BGs, tram, Honor halls, Darkmoon Faire)
Special.NOT_DUNGEONS = { [2597] = true, [3277] = true, [3358] = true, [2257] = true, [2917] = true, [2918] = true, [5861] = true }

-- Special non-zone sort IDs (Crafting, Camping, Professions, Class) excluded from outdoor dungeon scan
Special.SKIP_SORTS = {
	[16941] = true, [-666] = true, [-101] = true, [-304] = true, [-324] = true,
	[-121] = true, [-181] = true, [-182] = true, [-201] = true, [-264] = true,
	[-24] = true, [-371] = true, [-373] = true, [-377] = true, [-500] = true,
	[-501] = true, [-502] = true, [-61] = true, [-81] = true, [-82] = true,
	[-141] = true, [-161] = true, [-162] = true, [-261] = true, [-262] = true,
	[-263] = true, [-372] = true, [-395] = true,
}

function Special.dungeonMeta(name)
	local index = Special.dungeonMetaIndex
	if not index then
		index = {}
		local function add(alias, meta, over)
			local k = normDungeonName(alias)
			if k ~= "" and (over or not index[k]) then index[k] = meta end
		end
		for mid, list in pairs(ns.DUNGEONS or {}) do
			for _, e in ipairs(list) do
				if not e[7] or ns.isForever then
					local meta = { mapID = mid, nx = e[1], ny = e[2], minLvl = e[4], maxLvl = e[5], isRaid = e[6] == true }
					add(e[3], meta)
					add((e[3]:gsub("%s*%b()", "")), meta)
				end
			end
		end
		for _, e in ipairs(ns.EXTRA_DUNGEONS or {}) do
			add(e[1], { mapID = e[2], nx = e[3], ny = e[4], minLvl = e[5], maxLvl = e[6], isRaid = e[7] == true }, true)
		end
		Special.dungeonMetaIndex = index
	end
	return index[normDungeonName(name)]
end

local function entitySpawnsInAreaSet(ZDB, idList, queryFn, areaIdSet, maxIds)
	if type(idList) ~= "table" or not queryFn then return false end
	local limit = maxIds and math.min(#idList, maxIds) or #idList
	for i = 1, limit do
		local eid = idList[i]
		if type(eid) == "number" then
			local okSp, spawns = pcall(queryFn, eid, "spawns")
			if okSp and type(spawns) == "table" then
				for spawnArea in pairs(spawns) do
					if areaIdSet[spawnArea] then return true end
					local parent = Special.resolveParentArea(ZDB, spawnArea)
					if parent and areaIdSet[parent] then return true end
				end
			end
		end
	end
	return false
end

local function questTouchesInstanceAreas(m, qid, areaIdSet)
	if not m or not m.DB or not m.DB.QueryQuestSingle or not areaIdSet or next(areaIdSet) == nil then
		return false
	end
	local QDB, ZDB = m.DB, m.ZoneDB
	local okZ, zos = pcall(QDB.QueryQuestSingle, qid, "zoneOrSort")
	if okZ and type(zos) == "number" and zos > 0 then
		if areaIdSet[zos] then return true end
		local parent = Special.resolveParentArea(ZDB, zos)
		if parent and areaIdSet[parent] then return true end
	end
	local okO, objs = pcall(QDB.QueryQuestSingle, qid, "objectives")
	if okO and type(objs) == "table" then
		if type(objs[1]) == "table" and QDB.QueryNPCSingle then
			local ids = {}
			for _, e in pairs(objs[1]) do if type(e) == "table" and type(e[1]) == "number" then ids[#ids + 1] = e[1] end end
			if entitySpawnsInAreaSet(ZDB, ids, QDB.QueryNPCSingle, areaIdSet) then return true end
		end
		if type(objs[2]) == "table" and QDB.QueryObjectSingle then
			local ids = {}
			for _, e in pairs(objs[2]) do if type(e) == "table" and type(e[1]) == "number" then ids[#ids + 1] = e[1] end end
			if entitySpawnsInAreaSet(ZDB, ids, QDB.QueryObjectSingle, areaIdSet) then return true end
		end
		if type(objs[3]) == "table" and QDB.QueryItemSingle then
			for _, e in pairs(objs[3]) do
				if type(e) == "table" and type(e[1]) == "number" then
					local itemId = e[1]
					local okC, cls = pcall(QDB.QueryItemSingle, itemId, "class")
					local isQuestItem = okC and cls == 12
					local okN, npcDrops = pcall(QDB.QueryItemSingle, itemId, "npcDrops")
					if okN and type(npcDrops) == "table" and #npcDrops > 0 and (isQuestItem or #npcDrops <= 20) and QDB.QueryNPCSingle then
						if entitySpawnsInAreaSet(ZDB, npcDrops, QDB.QueryNPCSingle, areaIdSet, isQuestItem and 80 or 20) then return true end
					end
					local okOb, objDrops = pcall(QDB.QueryItemSingle, itemId, "objectDrops")
					if okOb and type(objDrops) == "table" and #objDrops > 0 and (isQuestItem or #objDrops <= 20) and QDB.QueryObjectSingle then
						if entitySpawnsInAreaSet(ZDB, objDrops, QDB.QueryObjectSingle, areaIdSet, isQuestItem and 80 or 20) then return true end
					end
				end
			end
		end
		if type(objs[5]) == "table" and QDB.QueryNPCSingle then
			for _, e in pairs(objs[5]) do
				if type(e) == "table" and type(e[1]) == "table" then
					if entitySpawnsInAreaSet(ZDB, e[1], QDB.QueryNPCSingle, areaIdSet) then return true end
				end
			end
		end
	end
	local okT, trig = pcall(QDB.QueryQuestSingle, qid, "triggerEnd")
	if okT and type(trig) == "table" and type(trig[2]) == "table" then
		for zAid in pairs(trig[2]) do
			if areaIdSet[zAid] then return true end
			local parent = Special.resolveParentArea(ZDB, zAid)
			if parent and areaIdSet[parent] then return true end
		end
	end
	local okF, finBy = pcall(QDB.QueryQuestSingle, qid, "finishedBy")
	if okF and type(finBy) == "table" then
		if type(finBy[1]) == "table" and QDB.QueryNPCSingle and entitySpawnsInAreaSet(ZDB, finBy[1], QDB.QueryNPCSingle, areaIdSet) then
			return true
		end
		if type(finBy[2]) == "table" and QDB.QueryObjectSingle and entitySpawnsInAreaSet(ZDB, finBy[2], QDB.QueryObjectSingle, areaIdSet) then
			return true
		end
	end
	return false
end

local function buildQuestRecord(m, qidNum, status, prio, dungeonName, logTitle, logLevel, forceRaid)
	local QDB = m and m.DB or nil
	local hidden = m and m.Corrections and m.Corrections.hiddenQuests or nil
	local qName, qLvl = queryQuestNameAndLevel(QDB, qidNum)
	if (not qName or qName == ("Quest #" .. tostring(qidNum))) and logTitle then qName = logTitle end
	if (not qLvl or qLvl == 0) and logLevel then qLvl = logLevel end

	local preList = getQuestPreIDs(QDB, qidNum)
	local nextId = QDB and getQuestNextID(QDB, qidNum) or 0
	local hasPre = preList ~= nil and #preList > 0
	local hasNext = nextId > 0 and (not hidden or not hidden[nextId])
	local xp, money, repText = 0, 0, nil
	if m then xp, money, repText = queryQuestRewardsCompact(m, qidNum) end
	local isElite, isRaid = false, forceRaid == true
	if QDB and QDB.IsGroupQuest and (not QDB.QuestPointers or QDB.QuestPointers[qidNum]) then
		local okE, e = pcall(QDB.IsGroupQuest, qidNum)
		isElite = okE and e == true
	end
	if not isRaid and QDB and QDB.IsRaidQuest and (not QDB.QuestPointers or QDB.QuestPointers[qidNum]) then
		local okR, r = pcall(QDB.IsRaidQuest, qidNum)
		isRaid = okR and r == true
	end
	return {
		id = qidNum, name = qName, level = qLvl, status = status, prio = prio,
		isChain = hasPre or hasNext, isChainStart = hasNext and not hasPre,
		hasPre = hasPre, hasNext = hasNext,
		xp = xp, money = money, repText = repText,
		dungeon = dungeonName, elite = isElite, raid = isRaid,
	}
end

-- Scan active quests from Blizzard's Quest Log grouped by dungeon header (for quests filed under a dungeon
-- in the game even when Questie doesn't list them under that instance).
local function getActiveLogQuestsByDungeon()
	if PerfCache.activeDungeons then return PerfCache.activeDungeons end
	local byKey = {}
	local curHeader = nil
	local function add(qid, title, level)
		if type(qid) ~= "number" or qid <= 0 or type(curHeader) ~= "string" or curHeader == "" then return end
		local k = normDungeonName(curHeader)
		if k == "" then return end
		local bucket = byKey[k]
		if not bucket then
			bucket = {}
			byKey[k] = bucket
		end
		bucket[#bucket + 1] = {
			id = qid,
			name = (type(title) == "string" and not ns.isSecret(title) and title ~= "") and title or nil,
			level = (type(level) == "number" and not ns.isSecret(level) and level > 0) and level or nil,
		}
	end
	if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
		local okN, n = pcall(C_QuestLog.GetNumQuestLogEntries)
		if okN and type(n) == "number" and not ns.isSecret(n) then
			for i = 1, n do
				local okI, info = pcall(C_QuestLog.GetInfo, i)
				if okI and type(info) == "table" then
					if info.isHeader then
						curHeader = (type(info.title) == "string" and not ns.isSecret(info.title)) and info.title or nil
					elseif info.questID then
						add(info.questID, info.title, info.level)
					end
				end
			end
			PerfCache.activeDungeons = byKey
			return byKey
		end
	end
	if GetNumQuestLogEntries and GetQuestLogTitle then
		local okN, n = pcall(GetNumQuestLogEntries)
		if okN and type(n) == "number" and not ns.isSecret(n) then
			for i = 1, n do
				local okT, title, level, _, isHeader, _, _, _, qid = pcall(GetQuestLogTitle, i)
				if okT then
					if isHeader then
						curHeader = (type(title) == "string" and not ns.isSecret(title)) and title or nil
					elseif qid then
						add(qid, title, level)
					end
				end
			end
		end
	end
	PerfCache.activeDungeons = byKey
	return byKey
end

-- ---------------------------------------------------------------------------------------------
-- Current Instance Detection

function Core.getCurrentInstanceInfo()
	local inInst, instType = false, nil
	if IsInInstance then
		local ok, flag, kind = pcall(IsInInstance)
		if ok and not ns.isSecret(flag) and flag then
			inInst = true
			if type(kind) == "string" and not ns.isSecret(kind) then instType = kind end
		end
	end
	if not inInst or (instType ~= "party" and instType ~= "raid") then return nil end

	local instName, instanceID = nil, nil
	if GetInstanceInfo then
		local ok, name, infoType, _, _, _, _, _, id = pcall(GetInstanceInfo)
		if ok then
			if type(name) == "string" and name ~= "" and not ns.isSecret(name) then instName = name end
			if type(infoType) == "string" and not ns.isSecret(infoType) and not instType then instType = infoType end
			if type(id) == "number" and id > 0 and not ns.isSecret(id) then instanceID = id end
		end
	end
	if not instName and GetRealZoneText then
		local ok, zn = pcall(GetRealZoneText)
		if ok and type(zn) == "string" and zn ~= "" and not ns.isSecret(zn) then instName = zn end
	end
	if not instName and GetZoneText then
		local ok, zn = pcall(GetZoneText)
		if ok and type(zn) == "string" and zn ~= "" and not ns.isSecret(zn) then instName = zn end
	end
	if not instName and not instanceID then return nil end

	local areaIds, areaIdSet = {}, {}
	local function addArea(aid)
		if type(aid) == "number" and aid > 0 and not areaIdSet[aid] then
			areaIdSet[aid] = true
			areaIds[#areaIds + 1] = aid
		end
	end
	local m = getQuestieModules()
	local ZDB = m and m.ZoneDB or nil
	if ZDB and instanceID and type(ZDB.instanceIdToAreaId) == "table" then
		local aid = ZDB.instanceIdToAreaId[instanceID]
		if type(aid) == "number" and aid > 0 then addArea(aid) end
	end
	return {
		instanceID = instanceID,
		name = instName or "",
		isRaid = (instType == "raid"),
		areaIds = areaIds,
		areaIdSet = areaIdSet,
	}
end

function Core.getDungeonKeyForInstance(inst)
	if not inst then return nil end
	if inst.instanceID and ns.INSTANCE_TO_KEY and ns.INSTANCE_TO_KEY[inst.instanceID] then
		local key = ns.INSTANCE_TO_KEY[inst.instanceID]
		local loot = Core.getLootTable()
		if not loot or loot[key] then return key end
	end
	if type(inst.name) == "string" and inst.name ~= "" then
		local k = normDungeonName(inst.name)
		if k ~= "" then return Special.LOOT_ALIAS[k] or k end
	end
	return nil
end

function Core.isPlayerInDungeon(dungeon)
	if not dungeon then return false end
	local inst = Core.getCurrentInstanceInfo()
	if not inst then return false end
	local instKey = Core.getDungeonKeyForInstance(inst)
	if instKey and (instKey == dungeon.key or Special.LOOT_ALIAS[dungeon.key] == instKey) then
		return true
	end
	for _, aid in ipairs(inst.areaIds or {}) do
		if dungeon.areaIds and dungeon.areaIds[aid] then return true end
	end
	return normDungeonName(inst.name) == dungeon.key
end

-- ---------------------------------------------------------------------------------------------
-- Dungeon Index & Loot Engine (AllTheThings MIT + Efficient Games CC BY 4.0)

Special.LOOT_ALIAS = {
	lowerblackrockspire = "blackrockspire",
	upperblackrockspire = "blackrockspire",
	stratholmemaingate = "stratholme",
	stratholmeservicegate = "stratholme",
	sunkentemple = "templeofatalhakkar",
	stormwindstockade = "stockade",
	dalaran = "cityofdalaran",
}

-- Short chat/slash aliases so "/dbf brd", "/dbf sm", "/dbf zf", "/dbf mc" jump straight in
Special.QUERY_ALIAS = {
	rfc = "ragefirechasm",
	hall = "hallofthanes",
	ruins = "ruinsoflordaeron",
	dm = "deadmines",
	vc = "deadmines",
	wc = "wailingcaverns",
	sfk = "shadowfangkeep",
	bfd = "blackfathomdeeps",
	stock = "stockade",
	stockades = "stockade",
	exca = "excavationsitewetlands",
	dalaran = "cityofdalaran",
	sm = "scarletmonastery",
	gnomer = "gnomeregan",
	rfk = "razorfenkraul",
	drowned = "drownedcity",
	rfd = "razorfendowns",
	kroldok = "kroldokstronghold",
	ulda = "uldaman",
	zf = "zulfarrak",
	mara = "maraudon",
	alcaz = "alcazprison",
	st = "templeofatalhakkar",
	sunkentemple = "templeofatalhakkar",
	brd = "blackrockdepths",
	brs = "blackrockspire",
	lbrs = "blackrockspire",
	ubrs = "blackrockspire",
	blackmaw = "blackmawhold",
	diremaul = "diremaul",
	scholo = "scholomance",
	strat = "stratholme",
	shapers = "shapersterrace",
	ony = "onyxiaslair",
	onyxia = "onyxiaslair",
	mc = "moltencore",
	bwl = "blackwinglair",
	zg = "zulgurub",
	aq20 = "ruinsofahnqiraj",
	aq40 = "templeofahnqiraj",
	naxx = "naxxramas",
	barrow = "barrowdeeps",
	hyjal = "hyjalsummit",
}

function Core.getDungeonList()
	local m = getQuestieModules()
	local hasQ = m ~= nil
	if PerfCache.dungeonList and PerfCache.dungeonList._hasQuestie == hasQ then
		return PerfCache.dungeonList
	end

	local list, byKey = {}, {}
	local ZDB = m and m.ZoneDB or nil
	if ZDB and type(ZDB.GetDungeons) == "function" then
		local okD, dungeons = pcall(ZDB.GetDungeons, ZDB)
		if okD and type(dungeons) == "table" then
			local pointers = m.DB and m.DB.QuestPointers
			local ids = {}
			for id, entry in pairs(dungeons) do
				if type(id) == "number" and not Special.NOT_DUNGEONS[id] and type(entry) == "table" and type(entry[1]) == "string" then
					ids[#ids + 1] = id
				end
			end
			table.sort(ids)

			for _, id in ipairs(ids) do
				local entry = dungeons[id]
				local rawKey = normDungeonName(entry[1])
				local key = Special.LOOT_ALIAS[rawKey] or rawKey
				if not Core.isInstanceHidden(key) then
				local areas = { id }
				if type(entry[2]) == "table" then
					for _, alt in ipairs(entry[2]) do areas[#areas + 1] = alt end
				end
				local quests = nil
				for _, aid in ipairs(areas) do
					for qid in pairs(type(m.Journey.zoneMap[aid]) == "table" and m.Journey.zoneMap[aid] or {}) do
						local n = tonumber(qid)
						if n then
							quests = quests or {}
							quests[n] = true
						end
					end
				end
				local keyEntries = ns.DUNGEON_KEY_QUESTS and ns.DUNGEON_KEY_QUESTS[key]
				if keyEntries then
					for _, ke in ipairs(keyEntries) do
						if not pointers or pointers[ke.id] then
							quests = quests or {}
							quests[ke.id] = true
						end
					end
				end
				local d = byKey[key]
				if quests and not d then
					local meta = Special.dungeonMeta(entry[1]) or {}
					local name = entry[1]
					if type(ZDB.GetLocalizedDungeonName) == "function" then
						local okN, n = pcall(ZDB.GetLocalizedDungeonName, ZDB, id)
						if okN and type(n) == "string" and n ~= "" and not ns.isSecret(n) then name = n end
					end
					d = {
						key = key, id = id, name = name, questIds = {}, keyTags = {}, areaIds = {}, maps = {}, entranceAreaIds = {},
						mapID = meta.mapID, nx = meta.nx, ny = meta.ny,
						minLvl = meta.minLvl, maxLvl = meta.maxLvl, isRaid = meta.isRaid == true,
					}
					if meta.mapID then
						d.maps[meta.mapID] = true
						if type(ZDB.GetAreaIdByUiMapId) == "function" then
							local okA, eAid = pcall(ZDB.GetAreaIdByUiMapId, ZDB, meta.mapID)
							if okA and type(eAid) == "number" and eAid > 0 then d.entranceAreaIds[eAid] = true end
						end
					end
					if keyEntries then
						for _, ke in ipairs(keyEntries) do d.keyTags[ke.id] = ke.tag end
					end
					byKey[key] = d
					list[#list + 1] = d
				end
				if d then
					for _, aid in ipairs(areas) do d.areaIds[aid] = true end
					for qid in pairs(quests or {}) do d.questIds[qid] = true end
					if type(entry[3]) == "number" and entry[3] > 0 then d.entranceAreaIds[entry[3]] = true end
					for _, loc in ipairs(type(entry[4]) == "table" and entry[4] or {}) do
						if type(loc[1]) == "number" and loc[1] > 0 then d.entranceAreaIds[loc[1]] = true end
						local okM, mid = pcall(ZDB.GetUiMapIdByAreaId, ZDB, loc[1])
						if okM and type(mid) == "number" then
							d.maps[mid] = true
							if not d.mapID then d.mapID, d.nx, d.ny = mid, (loc[2] or 0) / 100, (loc[3] or 0) / 100 end
						end
					end
				end
				end
			end
		end
	end

	-- Merge built-in MIT AllTheThings dungeon quest catalog (powers standalone mode and fills any dungeon quests missing from Questie)
	local cat = Core.getQuestCatalog()
	local lootTable = Core.getLootTable()
	if cat and type(cat.dungeons) == "table" then
		for key, qEntries in pairs(cat.dungeons) do
			if type(qEntries) == "table" and #qEntries > 0 then
				local rawLoot = lootTable and lootTable[key] or nil
				if not (rawLoot and rawLoot.foreverOnly and not ns.isForever) and not Core.isInstanceHidden(key) then
					local d = byKey[key]
					local keyEntries = ns.DUNGEON_KEY_QUESTS and ns.DUNGEON_KEY_QUESTS[key]
					if not d then
						local meta = rawLoot or Special.dungeonMeta(key) or {}
						d = {
							key = key, id = 0, name = meta.name or key,
							questIds = {}, keyTags = {}, areaIds = {},
							maps = meta.mapID and { [meta.mapID] = true } or {},
							entranceAreaIds = {},
							mapID = meta.mapID, nx = meta.nx, ny = meta.ny,
							minLvl = meta.minLvl, maxLvl = meta.maxLvl,
							isRaid = meta.isRaid == true,
						}
						byKey[key] = d
						list[#list + 1] = d
					end
					if keyEntries then
						for _, ke in ipairs(keyEntries) do
							d.keyTags[ke.id] = ke.tag
							if not hasQ then d.questIds[ke.id] = true end
						end
					end
					for i = 1, #qEntries do
						local q = qEntries[i]
						if type(q) == "table" and type(q.id) == "number" then
							d.questIds[q.id] = true
						end
					end
				end
			end
		end
	end

	for _, d in ipairs(list) do
		if not d.minLvl then
			for qid in pairs(d.questIds) do
				local _, lvl = queryQuestNameAndLevel(m and m.DB or nil, qid)
				if lvl > 0 then
					d.minLvl = math.min(d.minLvl or lvl, lvl)
					d.maxLvl = math.max(d.maxLvl or lvl, lvl)
				end
			end
		end
	end
	table.sort(list, function(a, b)
		if a.isRaid ~= b.isRaid then return b.isRaid end
		if (a.minLvl or 0) ~= (b.minLvl or 0) then return (a.minLvl or 0) < (b.minLvl or 0) end
		if (a.maxLvl or 0) ~= (b.maxLvl or 0) then return (a.maxLvl or 0) < (b.maxLvl or 0) end
		return (a.name or "") < (b.name or "")
	end)
	list._hasQuestie = hasQ
	if #list > 0 then PerfCache.dungeonList = list end
	return list
end

function Core.isInstanceHidden(key)
	if not ns.isForever or type(key) ~= "string" then return false end
	return ns.FOREVER_INACTIVE_RAIDS ~= nil and ns.FOREVER_INACTIVE_RAIDS[key] == true
end

function Core.getLootTable()
	local src = ns.DUNGEON_LOOT_SOURCES
	local which = ns.isForever and "forever" or "era"
	if type(src) ~= "table" or type(src[which]) ~= "function" then return nil end
	local t = PerfCache.lootTables[which]
	if t == nil then
		local ok, res = pcall(src[which])
		t = ok and type(res) == "table" and res or false
		PerfCache.lootTables[which] = t
	end
	return t or nil
end

function Core.getDungeonBookList()
	local qList = Core.getDungeonList()
	local lootTable = Core.getLootTable()
	if not lootTable then return qList end
	local ck = (ns.isForever and "F:" or "C:") .. (Core.hasQuestie() and "Q:" or "S:") .. tostring(#qList)
	if PerfCache.dungeonBookList and PerfCache.dungeonBookList._ck == ck and PerfCache.dungeonBookList._ref == qList then
		return PerfCache.dungeonBookList
	end
	local list, byKey = {}, {}
	for _, d in ipairs(qList) do
		list[#list + 1] = d
		byKey[d.key] = d
		byKey[Special.LOOT_ALIAS[d.key] or d.key] = d
	end
	for key, raw in pairs(lootTable) do
		if not byKey[key] and (not raw.foreverOnly or ns.isForever) and not Core.isInstanceHidden(key) then
			local d = {
				key = key, id = 0, name = raw.name or key,
				questIds = {}, keyTags = {}, areaIds = {},
				maps = raw.mapID and { [raw.mapID] = true } or {},
				entranceAreaIds = {},
				mapID = raw.mapID, nx = raw.nx, ny = raw.ny,
				minLvl = raw.minLvl, maxLvl = raw.maxLvl,
				isRaid = raw.isRaid == true,
				lootOnly = true,
			}
			byKey[key] = d
			list[#list + 1] = d
		end
	end
	table.sort(list, function(a, b)
		if a.isRaid ~= b.isRaid then return b.isRaid end
		if (a.minLvl or 0) ~= (b.minLvl or 0) then return (a.minLvl or 0) < (b.minLvl or 0) end
		if (a.maxLvl or 0) ~= (b.maxLvl or 0) then return (a.maxLvl or 0) < (b.maxLvl or 0) end
		return (a.name or "") < (b.name or "")
	end)
	list._ck = ck
	list._ref = qList
	PerfCache.dungeonBookList = list
	return list
end

function Core.findDungeonByQuery(query)
	if type(query) ~= "string" then return nil end
	local raw = query:lower():match("^%s*(.-)%s*$") or ""
	if raw == "" then return nil end
	local norm = normDungeonName(raw)
	local aliasKey = Special.QUERY_ALIAS[norm] or Special.LOOT_ALIAS[norm]
	local list = Core.getDungeonBookList()
	for _, d in ipairs(list) do
		if d.key == raw or d.key == norm or (aliasKey and d.key == aliasKey) then
			return d.key
		end
	end
	for _, d in ipairs(list) do
		if d.name and d.name:lower():find(raw, 1, true) then
			return d.key
		end
	end
	return nil
end

-- Resolve a Blizzard LFG Group Finder activity name (e.g. "Maraudon - Orange", "Lower Blackrock Spire",
-- "Blackrock Depths - Prison", "Sunken Temple") to a Dungeon Book dungeonKey, or nil for non-dungeon entries.
function Core.matchLfgDungeonKey(rawText)
	if type(rawText) ~= "string" then return nil end
	local s = rawText:lower():match("^%s*(.-)%s*$") or ""
	if s == "" then return nil end
	local norm = normDungeonName(s)
	local aliasKey = Special.LOOT_ALIAS[norm] or Special.QUERY_ALIAS[norm]
	local list = Core.getDungeonBookList()
	for _, d in ipairs(list) do
		if d.key == norm or (aliasKey and d.key == aliasKey) then return d.key end
	end
	local base = s:match("^(.-)%s+%-%s+") or s:match("^(.-)%s*%(") or s:match("^(.-)%s*:")
	if base and base ~= "" then
		local bn = normDungeonName(base)
		local bAlias = Special.LOOT_ALIAS[bn] or Special.QUERY_ALIAS[bn]
		for _, d in ipairs(list) do
			if d.key == bn or (bAlias and d.key == bAlias) then return d.key end
		end
	end
	local bestKey, bestLen = nil, 0
	for _, d in ipairs(list) do
		local dn = d.name and d.name:lower() or ""
		local dnNoThe = dn:gsub("^the%s+", "")
		if dn ~= "" and #dn >= 5 and s:find(dn, 1, true) and #dn > bestLen then
			bestKey, bestLen = d.key, #dn
		elseif dnNoThe ~= "" and #dnNoThe >= 5 and s:find(dnNoThe, 1, true) and #dnNoThe > bestLen then
			bestKey, bestLen = d.key, #dnNoThe
		end
	end
	return bestKey
end

function Special.parseLootString(str, out, seen)
	if type(str) ~= "string" or str == "" then return end
	for entry in str:gmatch("[^;]+") do
		local id, q, ilvl, slot, name, rest = entry:match("^(%d+)|(%d+)|(%d+)|([^|]*)|([^|]*)(.*)$")
		if id then
			local fo, dr = nil, nil
			if rest ~= "" then
				fo, dr = rest:match("^|(%d*)|?([%d/]*)$")
			end
			local isFo = (fo == "1")
			if (not isFo) or ns.isForever then
				local nid = tonumber(id)
				if not seen or not seen[nid] then
					if seen then seen[nid] = true end
					local seenTxt = (dr and dr ~= "") and dr or nil -- "3/6": dropped in 3 of 6 recorded lootings
					out[#out + 1] = { nid, tonumber(q) or 1, tonumber(ilvl) or 0, slot, name, isFo and 1 or nil, seenTxt }
				end
			end
		end
	end
end
Core.parseLootString = Special.parseLootString

function Special.sortLootTuples(a, b)
	if (a[2] or 0) ~= (b[2] or 0) then return (a[2] or 0) > (b[2] or 0) end
	if (a[3] or 0) ~= (b[3] or 0) then return (a[3] or 0) > (b[3] or 0) end
	return (a[5] or "") < (b[5] or "")
end

function Core.getDungeonBossCount(key)
	local loot = Core.getDungeonLoot(key)
	return loot and loot.bossCount or 0
end

function Core.getDungeonLoot(key)
	local lootTable = key and Core.getLootTable()
	if not lootTable then return nil end
	key = Special.LOOT_ALIAS[key] or key
	local raw = lootTable[key]
	if not raw or (raw.foreverOnly and not ns.isForever) then return nil end
	local ck = (ns.isForever and "F:" or "C:") .. (ns.lang or "") .. ":" .. key
	local memo = PerfCache.dungeonLoot[ck]
	if memo ~= nil then return memo or nil end

	local allBosses, allTrash, trashSeen = {}, {}, {}
	local bossItemCount = 0
	local wings = nil

	local function parseBossList(srcBosses, wingName, dst)
		local bItems = 0
		for _, b in ipairs(srcBosses or {}) do
			local items = {}
			Special.parseLootString(b.s, items)
			if #items > 0 then
				local entry = {
					n = b.n, id = b.id, d = b.d, e = b.e,
					k = b.k or "boss", lv = b.lv, wing = wingName, items = items,
				}
				dst[#dst + 1] = entry
				if dst ~= allBosses then allBosses[#allBosses + 1] = entry end
				bItems = bItems + #items
			end
		end
		return bItems
	end
	local function countBosses(list)
		local n = 0
		for _, b in ipairs(list) do
			if b.k == "boss" then n = n + 1 end
		end
		return n
	end

	if raw.wings then
		wings = {}
		bossItemCount = parseBossList(raw.bosses, nil, allBosses)
		Special.parseLootString(raw.t, allTrash, trashSeen)
		for _, w in ipairs(raw.wings) do
			local wBosses, wTrash = {}, {}
			local wName = ns.L(w.tr or w.n, w.n)
			local wBItems = parseBossList(w.bosses, wName, wBosses)
			Special.parseLootString(w.t, wTrash)
			Special.parseLootString(w.t, allTrash, trashSeen)
			bossItemCount = bossItemCount + wBItems
			if #wBosses > 0 or #wTrash > 0 then
				wings[#wings + 1] = {
					name = wName, bosses = wBosses, trash = wTrash,
					bossCount = countBosses(wBosses), bossItemCount = wBItems, trashCount = #wTrash,
				}
			end
		end
		table.sort(allTrash, Special.sortLootTuples)
	else
		bossItemCount = parseBossList(raw.bosses, nil, allBosses)
		Special.parseLootString(raw.t, allTrash, trashSeen)
	end

	if #allBosses == 0 and #allTrash == 0 then
		PerfCache.dungeonLoot[ck] = false
		return nil
	end
	local res = {
		key = key, name = raw.name, isRaid = raw.isRaid == true, instID = raw.instID,
		wings = wings, bosses = allBosses, trash = allTrash,
		bossCount = countBosses(allBosses), bossItemCount = bossItemCount, trashCount = #allTrash,
	}
	PerfCache.dungeonLoot[ck] = res
	return res
end

-- Encounters whose loot the data has only under an NPC, with a name of its own: encounter = npc
local LOOT_OF_ENCOUNTER = {
	[599] = 7275, -- Shadowpriest Sezz'ziz: "Nekrum & Sezzi'ziz"
}

-- What one boss drops: by its encounter, else by its NPC, else by the letters of its name. boss = { encounterId, npcId,
-- name }, none of them needed. The data has Baron Rivendare twice on Classic Era: he gets both lists in one.
function Core.findBossLoot(key, boss)
	local loot = type(boss) == "table" and Core.getDungeonLoot(key) or nil
	if not loot then return nil end
	local function letters(s) return (tostring(s or ""):lower():gsub("%A", "")) end
	local name = letters(boss.name)
	local function pick(field, want)
		local hits = {}
		for _, lb in ipairs(loot.bosses) do
			if (field == "n" and letters(lb.n) or lb[field]) == want then hits[#hits + 1] = lb end
		end
		if #hits < 2 then return hits[1] end
		local both, seen = setmetatable({ items = {} }, { __index = hits[1] }), {}
		for _, lb in ipairs(hits) do
			for _, it in ipairs(lb.items) do
				if not seen[it[1]] then
					seen[it[1]] = true
					both.items[#both.items + 1] = it
				end
			end
		end
		return both
	end
	local enc, npc = tonumber(boss.encounterId) or 0, tonumber(boss.npcId) or 0
	local known = LOOT_OF_ENCOUNTER[enc]
	return enc > 0 and pick("e", enc) or npc > 0 and pick("id", npc) or known and pick("id", known)
		or name ~= "" and pick("n", name) or nil
end

local function isRealItemIcon(ic)
	return ic ~= nil and ic ~= 0 and ic ~= "" and ic ~= 134400 and not ns.isSecret(ic)
end

local function resolveItemLive(id)
	local liveName, liveLink, liveQ, liveIlvl, liveEquipLoc, liveIcon
	local getInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
	if type(getInfo) == "function" then
		local ok, n, lk, q, ilvl, _, _, _, _, eq, ic = pcall(getInfo, id)
		if ok and not ns.isSecret(n) and type(n) == "string" and n ~= "" then
			liveName = n
			liveLink = (type(lk) == "string" and not ns.isSecret(lk)) and lk or nil
			if type(q) == "number" and not ns.isSecret(q) then liveQ = q end
			if type(ilvl) == "number" and not ns.isSecret(ilvl) and ilvl > 0 then liveIlvl = ilvl end
			if type(eq) == "string" and not ns.isSecret(eq) and eq ~= "" then liveEquipLoc = eq end
			if isRealItemIcon(ic) then liveIcon = ic end
		end
	end
	if not liveIcon then
		local getIcon = (C_Item and C_Item.GetItemIconByID) or _G.GetItemIcon
		if type(getIcon) == "function" then
			local okI, ic = pcall(getIcon, id)
			if okI and isRealItemIcon(ic) then liveIcon = ic end
		end
	end
	if not liveIcon then
		local getInstant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
		if type(getInstant) == "function" then
			local okIns, _, _, _, _, ic = pcall(getInstant, id)
			if okIns and isRealItemIcon(ic) then liveIcon = ic end
		end
	end
	if (not liveName or not liveIcon) and not PerfCache.requestedItems[id] then
		PerfCache.requestedItems[id] = true
		if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
			pcall(C_Item.RequestLoadItemDataByID, id)
		end
	end
	return liveName, liveLink, liveQ, liveIlvl, liveEquipLoc, liveIcon
end

function Core.getItemDisplayInfo(it, fallbackName, fallbackQ)
	if type(it) == "number" then
		local id = it
		if id <= 0 then return nil end
		local rec = PerfCache.itemCardCache[id]
		if rec and rec.cached and rec.hasRealIcon then
			return rec
		end
		local liveName, liveLink, liveQ, liveIlvl, liveEquipLoc, liveIcon = resolveItemLive(id)
		local slot = (liveEquipLoc and type(_G[liveEquipLoc]) == "string") and _G[liveEquipLoc] or ""
		if not rec then
			rec = {}
			PerfCache.itemCardCache[id] = rec
		end
		rec.id = id
		rec.name = liveName or fallbackName or rec.name or ("Item #" .. tostring(id))
		rec.quality = liveQ or fallbackQ or rec.quality or 1
		rec.ilvl = liveIlvl or rec.ilvl or 0
		rec.slot = slot
		rec.icon = liveIcon or "Interface\\Icons\\INV_Misc_QuestionMark"
		rec.link = liveLink
		rec.cached = liveName ~= nil
		rec.hasRealIcon = liveIcon ~= nil
		return rec
	end
	if type(it) ~= "table" then return nil end
	local id = it[1]
	local liveName, liveLink, liveQ, liveIlvl, liveEquipLoc, liveIcon = resolveItemLive(id)
	local slot = it[4] or ""
	if slot == "" and liveEquipLoc and type(_G[liveEquipLoc]) == "string" then
		slot = _G[liveEquipLoc]
	end
	return liveName or it[5] or ("Item #" .. tostring(id)),
		liveQ or it[2] or 1,
		liveIlvl or it[3] or 0,
		slot,
		liveIcon or "Interface\\Icons\\INV_Misc_QuestionMark",
		liveLink,
		it[6] == 1,
		it[7]
end

-- ---------------------------------------------------------------------------------------------
-- Quest Status, Chains, Givers, Finishers & Pickup Tour

function Special.isCatalogQuestForPlayer(entry, qid)
	if isQuestOnLogAPI(qid) or isQuestCompletedAPI(qid) then return true end
	if type(entry) ~= "table" then return true end
	if entry.f == "A" or entry.f == "H" then
		local myFac = UnitFactionGroup and UnitFactionGroup("player")
		if not ns.isSecret(myFac) then
			if myFac == "Alliance" and entry.f == "H" then return false end
			if myFac == "Horde" and entry.f == "A" then return false end
		end
	end
	if type(entry.cl) == "string" and entry.cl ~= "" then
		local myCls = Core.getPlayerClassToken()
		if myCls then
			local matched = false
			for tok in entry.cl:gmatch("[^,]+") do
				if tok == myCls then matched = true; break end
			end
			if not matched then return false end
		end
	end
	return true
end

function Core.hasOppositeFactionQuests(dungeon)
	if not dungeon or not dungeon.key then return false end
	local myFac = UnitFactionGroup and UnitFactionGroup("player")
	if ns.isSecret(myFac) or (myFac ~= "Alliance" and myFac ~= "Horde") then return false end
	local other = (myFac == "Alliance") and "H" or "A"
	local list = Special.getCatalogDungeonQuests(dungeon.key)
	if type(list) ~= "table" or #list == 0 then return false end
	local sawOther, sawMine = false, false
	for i = 1, #list do
		local q = list[i]
		if q.f == other then sawOther = true else sawMine = true end
	end
	return sawOther and not sawMine
end

-- How many of the dungeon's quests the book leaves out because they are the other faction's, and that faction's name
function Core.countHiddenFactionQuests(dungeon)
	if not dungeon or not dungeon.key then return 0 end
	local myFac = UnitFactionGroup and UnitFactionGroup("player")
	if ns.isSecret(myFac) or (myFac ~= "Alliance" and myFac ~= "Horde") then return 0 end
	local other = (myFac == "Alliance") and "Horde" or "Alliance"
	local m, n = getQuestieModules(), 0
	for _, q in ipairs(Special.getCatalogDungeonQuests(dungeon.key) or {}) do
		if q.f == other:sub(1, 1) and not Special.questStatus(m, q.id) then n = n + 1 end
	end
	return n, other, myFac
end

function Special.catalogQuestStatus(qid)
	if isQuestOnLogAPI(qid) then return "active" end
	if isQuestCompletedAPI(qid) then return "done" end
	local entry = Special.getCatalogEntry(qid)
	if entry then
		if not Special.isCatalogQuestForPlayer(entry, qid) then return nil end
		if type(entry.pre) == "table" and #entry.pre > 0 then
			local satisfied = false
			for i = 1, #entry.pre do
				if isQuestCompletedAPI(entry.pre[i]) then satisfied = true; break end
			end
			if not satisfied then return "locked" end
		end
		local reqLvl = entry.rlv or entry.lv
		if type(reqLvl) == "number" and reqLvl > 0 and Core.getPlayerLevel() < reqLvl then
			return "level"
		end
		return "available"
	end
	if Special.getCatalogPreName(qid) then
		return "available"
	end
	return nil
end

function Special.questStatus(m, qid)
	local memo = PerfCache.questStatus[qid]
	if memo ~= nil then return memo or nil end
	local status = nil
	if isQuestOnLogAPI(qid) then
		status = "active"
	elseif isQuestCompletedAPI(qid) then
		status = "done"
	elseif questKnownByQuestie(m, qid) then
		local QDB = m.DB
		local DS = QDB.DoableStates
		local hidden = m.Corrections and m.Corrections.hiddenQuests
		local hideOnMap = m.Blacklist and m.Blacklist.HIDE_ON_MAP
		if not (hidden and hidden[qid] and hidden[qid] ~= hideOnMap)
			and not (m.Event and m.Event.IsEventQuest and m.Event.IsEventQuest(qid))
			and not (QDB.IsRepeatable and QDB.IsRepeatable(qid))
			and not (QDB.IsDailyQuest and QDB.IsDailyQuest(qid))
			and not (QDB.IsWeeklyQuest and QDB.IsWeeklyQuest(qid))
			and not Special.isForOthers(m, qid) then
			local state = questDoableState(QDB, qid)
			if state == nil then
				status = nil
			elseif state == DS.AVAILABLE or state == DS.PARENT_ACTIVE then
				status = "available"
			elseif state == DS.COMPLETED or state == DS.NEXTQUESTINCHAIN_ACTIVE_OR_COMPLETED
				or state == DS.EXCLUSIVE_COMPLETED or state == DS.BREADCRUMB_FOLLOWUP then
				status = "done"
			elseif state == DS.NO_PREQUESTSINGLE or state == DS.NO_PREQUESTGROUP or state == DS.PARENT_INACTIVE
				or state == DS.ENABLING_QUEST_MISSING or (DS.BREADCRUMB_ACTIVE and state == DS.BREADCRUMB_ACTIVE) then
				status = "locked"
			elseif state == DS.LEVEL_TOO_LOW then
				status = "level"
			elseif state == DS.MISSING_REPUTATION then
				status = "reputation"
			end
		end
	else
		status = Special.catalogQuestStatus(qid)
	end
	PerfCache.questStatus[qid] = status or false
	return status
end

function Special.getPreGroups(QDB, qid)
	local groups = {}
	if QDB and QDB.QueryQuestSingle and (not QDB.QuestPointers or QDB.QuestPointers[qid]) then
		local okS, preS = pcall(QDB.QueryQuestSingle, qid, "preQuestSingle")
		if okS and type(preS) == "table" and #preS > 0 then
			groups[#groups + 1] = { ids = preS, mode = "one" }
		end
		local okG, preG = pcall(QDB.QueryQuestSingle, qid, "preQuestGroup")
		if okG and type(preG) == "table" and #preG > 0 then
			groups[#groups + 1] = { ids = preG, mode = "all" }
		end
		if #groups == 0 then
			for _, field in ipairs({ "parentQuest", "availableStartingWith" }) do
				local okP, p = pcall(QDB.QueryQuestSingle, qid, field)
				if okP and type(p) == "number" and p > 0 then
					groups[#groups + 1] = { ids = { p }, mode = "one" }
					break
				end
			end
		end
	end
	if #groups == 0 then
		local entry = Special.getCatalogEntry(qid)
		if entry and type(entry.pre) == "table" and #entry.pre > 0 then
			groups[#groups + 1] = { ids = entry.pre, mode = "one" }
		end
	end
	return groups
end

function Special.estimateChainDepth(m, qid, depth, memo, visiting)
	if depth > 12 then return 12 end
	if memo[qid] ~= nil then return memo[qid] end
	if visiting[qid] then return 12 end
	local st = Special.questStatus(m, qid)
	if not st then return 20 end
	if st == "done" then memo[qid] = 0; return 0 end
	if st == "active" or st == "available" then memo[qid] = 1; return 1 end
	visiting[qid] = true
	local groups = Special.getPreGroups(m and m.DB or nil, qid)
	local total = 1
	for _, g in ipairs(groups) do
		if g.mode == "one" then
			local best = nil
			for _, raw in ipairs(g.ids) do
				local p = type(raw) == "number" and math.abs(raw) or 0
				if p > 0 then
					local pst = Special.questStatus(m, p)
					if pst == "done" then best = 0; break end
					if pst then
						local d = Special.estimateChainDepth(m, p, depth + 1, memo, visiting)
						if not best or d < best then best = d end
					end
				end
			end
			total = total + (best or 0)
		else
			for _, raw in ipairs(g.ids) do
				local p = type(raw) == "number" and math.abs(raw) or 0
				if p > 0 then
					local pst = Special.questStatus(m, p)
					if pst and pst ~= "done" then
						total = total + Special.estimateChainDepth(m, p, depth + 1, memo, visiting)
					end
				end
			end
		end
	end
	visiting[qid] = nil
	memo[qid] = total
	return total
end

function Special.analyzeQuestChain(m, questId)
	local QDB = m and m.DB or nil
	local steps, completedSteps = {}, {}
	local seenStep, seenDone = { [questId] = true }, { [questId] = true }
	local depthMemo = {}

	local function walkDone(qid, depth)
		if depth > 40 then return end
		local groups = Special.getPreGroups(QDB, qid)
		for _, g in ipairs(groups) do
			for _, raw in ipairs(g.ids) do
				local p = type(raw) == "number" and math.abs(raw) or 0
				if p > 0 and not seenDone[p] and Special.questStatus(m, p) == "done" then
					seenDone[p] = true
					walkDone(p, depth + 1)
					local pn, pl = queryQuestNameAndLevel(QDB, p)
					completedSteps[#completedSteps + 1] = { id = p, name = pn, level = pl }
					if g.mode == "one" then break end
				end
			end
		end
	end

	local function rankCandidate(t)
		if t.status == "active" then return 0 end
		if t.status == "available" then
			local itemOnly = false
			if QDB and QDB.QueryQuestSingle and (not QDB.QuestPointers or QDB.QuestPointers[t.id]) then
				local okS, by = pcall(QDB.QueryQuestSingle, t.id, "startedBy")
				itemOnly = okS and type(by) == "table"
					and (type(by[1]) ~= "table" or #by[1] == 0)
					and (type(by[2]) ~= "table" or #by[2] == 0)
					and type(by[3]) == "table" and #by[3] > 0
			else
				local ce = Special.getCatalogEntry(t.id)
				itemOnly = ce ~= nil and ce.si ~= nil and ce.gid == nil
			end
			return itemOnly and 120 or 100
		end
		if t.status == "locked" then
			return 200 + Special.estimateChainDepth(m, t.id, 1, depthMemo, {}) * 5
		end
		if t.status == "level" then return 400 end
		return 500
	end

	local function visit(qid, depth)
		if depth > 40 then return end
		local groups = Special.getPreGroups(QDB, qid)
		for _, g in ipairs(groups) do
			local todo, satisfiedBy = {}, nil
			for _, raw in ipairs(g.ids) do
				local p = type(raw) == "number" and math.abs(raw) or 0
				local st = p > 0 and Special.questStatus(m, p) or nil
				if g.mode == "one" and st == "done" then
					satisfiedBy = p
					break
				end
				if st == "done" then
					if not seenDone[p] then
						seenDone[p] = true
						walkDone(p, depth + 1)
						local pn, pl = queryQuestNameAndLevel(QDB, p)
						completedSteps[#completedSteps + 1] = { id = p, name = pn, level = pl }
					end
				elseif st then
					todo[#todo + 1] = { id = p, status = st }
				end
			end
			if satisfiedBy then
				if not seenDone[satisfiedBy] then
					seenDone[satisfiedBy] = true
					walkDone(satisfiedBy, depth + 1)
					local pn, pl = queryQuestNameAndLevel(QDB, satisfiedBy)
					completedSteps[#completedSteps + 1] = { id = satisfiedBy, name = pn, level = pl }
				end
			else
				if g.mode == "one" and #todo > 1 then
					local best, bestScore = todo[1], rankCandidate(todo[1])
					for i = 2, #todo do
						local sc = rankCandidate(todo[i])
						if sc < bestScore then best, bestScore = todo[i], sc end
					end
					todo = { best }
				end
				for _, t in ipairs(todo) do
					if not seenStep[t.id] then
						seenStep[t.id] = true
						if t.status == "active" or t.status == "available" then
							walkDone(t.id, depth + 1)
						else
							visit(t.id, depth + 1)
						end
						steps[#steps + 1] = t
					end
				end
			end
		end
	end

	local selfSt = Special.questStatus(m, questId)
	if selfSt == "locked" or selfSt == "level" or selfSt == "reputation" then
		visit(questId, 1)
	else
		walkDone(questId, 1)
	end
	return {
		steps = steps, completedSteps = completedSteps,
		completedCount = #completedSteps, totalSteps = #completedSteps + #steps + 1,
	}
end

function Special.shortQuestSummary(m, questId)
	if not questId then return nil end
	if questKnownByQuestie(m, questId) then
		local ok, ot = pcall(m.DB.QueryQuestSingle, questId, "objectivesText")
		local raw = nil
		if ok and type(ot) == "table" then
			for i = 1, #ot do
				if type(ot[i]) == "string" and ot[i] ~= "" then raw = ot[i]; break end
			end
		elseif ok and type(ot) == "string" and ot ~= "" then
			raw = ot
		end
		if raw then
			local s = (raw:gsub("%s+", " "):match("^%s*(.-)%s*$")) or ""
			if s ~= "" then
				if #s > 92 then
					local cut = s:sub(1, 90):match("^(.+)%s+%S*$") or s:sub(1, 89)
					s = cut .. "..."
				end
				return s
			end
		end
	end
	local entry = Special.getCatalogEntry(questId)
	if entry and type(entry.o) == "string" and entry.o ~= "" then
		return entry.o
	end
	return nil
end

local function resolveQuestEntityLocation(questId, fieldName, preferredMapID)
	local m = getQuestieModules()
	if not m or not questId then return nil end
	local QDB, ZDB = m.DB, m.ZoneDB
	if not QDB or not ZDB or not QDB.QueryQuestSingle then return nil end
	local okS, byTbl = pcall(QDB.QueryQuestSingle, questId, fieldName)
	if not okS or type(byTbl) ~= "table" then return nil end

	local prefArea = nil
	if preferredMapID and type(ZDB.GetAreaIdByUiMapId) == "function" then
		local okP, aid = pcall(ZDB.GetAreaIdByUiMapId, ZDB, preferredMapID)
		if okP then prefArea = aid end
	end

	local function pickFromEntities(idList, queryFn, kind)
		if type(idList) ~= "table" or #idList == 0 then return nil end
		if kind == "NPC" and #idList > 1 then
			local myFaction = UnitFactionGroup and UnitFactionGroup("player")
			local other = not ns.isSecret(myFaction) and (myFaction == "Alliance" and "H" or myFaction == "Horde" and "A") or nil
			local mine, theirs = {}, {}
			for i = 1, #idList do
				local okF, friendly = pcall(queryFn, idList[i], "friendlyToFaction")
				local to = (okF and other and friendly == other) and theirs or mine
				to[#to + 1] = idList[i]
			end
			for i = 1, #theirs do mine[#mine + 1] = theirs[i] end
			idList = mine
		end
		local fallback = nil
		for i = 1, #idList do
			local eid = idList[i]
			local okSp, spawns = pcall(queryFn, eid, "spawns")
			local okNm, ename = pcall(queryFn, eid, "name")
			if okSp and type(spawns) == "table" then
				if prefArea and type(spawns[prefArea]) == "table" and spawns[prefArea][1] then
					local c = spawns[prefArea][1]
					if type(c[1]) == "number" and type(c[2]) == "number" and c[1] > 0 and c[2] > 0 then
						return {
							mapID = preferredMapID, nx = c[1] / 100, ny = c[2] / 100,
							giverName = (okNm and type(ename) == "string") and ename or nil,
							giverKind = kind, giverId = eid,
						}
					end
				end
				if not fallback then
					for zId, coords in pairs(spawns) do
						if type(coords) == "table" and coords[1] then
							local c = coords[1]
							if type(c[1]) == "number" and type(c[2]) == "number" and c[1] > 0 and c[2] > 0 then
								local okM, uMap = pcall(ZDB.GetUiMapIdByAreaId, ZDB, zId)
								if okM and uMap then
									fallback = {
										mapID = uMap, nx = c[1] / 100, ny = c[2] / 100,
										giverName = (okNm and type(ename) == "string") and ename or nil,
										giverKind = kind, giverId = eid,
									}
									break
								end
							end
						end
					end
				end
			end
		end
		return fallback
	end

	if QDB.QueryNPCSingle then
		local found = pickFromEntities(byTbl[1], QDB.QueryNPCSingle, "NPC")
		if found then return found end
	end
	if QDB.QueryObjectSingle then
		local found = pickFromEntities(byTbl[2], QDB.QueryObjectSingle, "Object")
		if found then return found end
	end
	return nil
end

function Core.resolveQuestStartLocation(questId, preferredMapID)
	return resolveQuestEntityLocation(questId, "startedBy", preferredMapID)
end

function Core.resolveQuestFinishLocation(questId, preferredMapID)
	return resolveQuestEntityLocation(questId, "finishedBy", preferredMapID)
end

function Special.resolveInsideEntityLocation(m, questId, fieldName)
	local QDB, ZDB = m.DB, m.ZoneDB
	if not QDB or not ZDB or type(ZDB.GetDungeonLocation) ~= "function" then return nil end
	local okS, by = pcall(QDB.QueryQuestSingle, questId, fieldName)
	if not okS or type(by) ~= "table" then return nil end
	for group, query in ipairs({ QDB.QueryNPCSingle or false, QDB.QueryObjectSingle or false }) do
		for _, eid in ipairs(query and type(by[group]) == "table" and by[group] or {}) do
			local okSp, spawns = pcall(query, eid, "spawns")
			for aid in pairs(okSp and type(spawns) == "table" and spawns or {}) do
				local okL, locs = pcall(ZDB.GetDungeonLocation, ZDB, aid)
				local at = okL and type(locs) == "table" and locs[1]
				local okM, mid = false, nil
				if at and type(ZDB.GetUiMapIdByAreaId) == "function" then
					okM, mid = pcall(ZDB.GetUiMapIdByAreaId, ZDB, at[1])
				end
				if at and okM and type(mid) == "number" and type(at[2]) == "number" and type(at[3]) == "number" then
					local okN, name = pcall(query, eid, "name")
					return {
						mapID = mid, nx = at[2] / 100, ny = at[3] / 100, inside = true,
						giverName = okN and type(name) == "string" and name or nil,
						giverKind = group == 1 and "NPC" or "Object", giverId = eid,
					}
				end
			end
		end
	end
	return nil
end

function Special.resolveItemSource(m, itemId, preferredMapID)
	local QDB, ZDB = m and m.DB, m and m.ZoneDB
	if not QDB or not QDB.QueryItemSingle or type(itemId) ~= "number" or itemId <= 0 then return nil, nil end
	local okN, itemName = pcall(QDB.QueryItemSingle, itemId, "name")
	itemName = (okN and type(itemName) == "string" and itemName ~= "") and itemName or nil

	local prefArea = nil
	if preferredMapID and ZDB and type(ZDB.GetAreaIdByUiMapId) == "function" then
		local okP, aid = pcall(ZDB.GetAreaIdByUiMapId, ZDB, preferredMapID)
		if okP then prefArea = aid end
	end

	local function findSource(idList, queryFn, kind)
		if type(idList) ~= "table" or #idList == 0 or not queryFn then return nil end
		local limit = math.min(#idList, 40)
		local outdoorFallback, insideFallback = nil, nil
		for i = 1, limit do
			local eid = idList[i]
			if type(eid) == "number" then
				local okSp, spawns = pcall(queryFn, eid, "spawns")
				local okNm, ename = pcall(queryFn, eid, "name")
				local srcName = (okNm and type(ename) == "string" and ename ~= "") and ename or nil
				if okSp and type(spawns) == "table" then
					if prefArea and type(spawns[prefArea]) == "table" and spawns[prefArea][1] then
						local c = spawns[prefArea][1]
						if type(c[1]) == "number" and type(c[2]) == "number" and c[1] > 0 and c[2] > 0 then
							return {
								mapID = preferredMapID, nx = c[1] / 100, ny = c[2] / 100,
								giverName = srcName, giverKind = kind, giverId = eid,
								starterItem = itemName, starterItemId = itemId,
							}
						end
					end
					for zId, coords in pairs(spawns) do
						if not outdoorFallback and type(coords) == "table" and coords[1] then
							local c = coords[1]
							if type(c[1]) == "number" and type(c[2]) == "number" and c[1] > 0 and c[2] > 0 then
								local resolved = Special.resolveParentArea(ZDB, zId)
								local okM, uMap = false, nil
								if ZDB and type(ZDB.GetUiMapIdByAreaId) == "function" then
									okM, uMap = pcall(ZDB.GetUiMapIdByAreaId, ZDB, resolved)
								end
								if okM and type(uMap) == "number" then
									outdoorFallback = {
										mapID = uMap, nx = c[1] / 100, ny = c[2] / 100,
										giverName = srcName, giverKind = kind, giverId = eid,
										starterItem = itemName, starterItemId = itemId,
									}
								end
							end
						end
						if not insideFallback and ZDB and type(ZDB.GetDungeonLocation) == "function" then
							local okL, locs = pcall(ZDB.GetDungeonLocation, ZDB, zId)
							local at = okL and type(locs) == "table" and locs[1]
							local okM, mid = false, nil
							if at and type(ZDB.GetUiMapIdByAreaId) == "function" then
								okM, mid = pcall(ZDB.GetUiMapIdByAreaId, ZDB, at[1])
							end
							if at and okM and type(mid) == "number" and type(at[2]) == "number" and type(at[3]) == "number" then
								insideFallback = {
									mapID = mid, nx = at[2] / 100, ny = at[3] / 100, inside = true,
									giverName = srcName, giverKind = kind, giverId = eid,
									starterItem = itemName, starterItemId = itemId,
								}
							end
						end
					end
				end
			end
		end
		return outdoorFallback or insideFallback
	end

	local okNd, npcDrops = pcall(QDB.QueryItemSingle, itemId, "npcDrops")
	if okNd and type(npcDrops) == "table" and #npcDrops > 0 then
		local loc = findSource(npcDrops, QDB.QueryNPCSingle, "ItemDrop")
		if loc then return loc, itemName end
	end
	local okOd, objDrops = pcall(QDB.QueryItemSingle, itemId, "objectDrops")
	if okOd and type(objDrops) == "table" and #objDrops > 0 then
		local loc = findSource(objDrops, QDB.QueryObjectSingle, "ItemObject")
		if loc then return loc, itemName end
	end
	local okV, vendors = pcall(QDB.QueryItemSingle, itemId, "vendors")
	if okV and type(vendors) == "table" and #vendors > 0 then
		local loc = findSource(vendors, QDB.QueryNPCSingle, "ItemVendor")
		if loc then return loc, itemName end
	end
	return nil, itemName
end

function Special.resolveCatalogGiver(questId)
	local entry, dKey = Special.getCatalogEntry(questId)
	if not entry then return nil, nil end
	local kind = entry.si and "ItemDrop" or "NPC"
	if entry.m and entry.x and entry.y then
		return {
			mapID = entry.m, nx = entry.x, ny = entry.y,
			giverName = entry.gn, giverKind = kind, giverId = entry.gid,
			starterItem = entry.sin, starterItemId = entry.si,
		}, entry.sin
	end
	if entry.ins then
		local lt = Core.getLootTable()
		local raw = lt and dKey and lt[dKey] or nil
		local meta = raw or (dKey and Special.dungeonMeta(dKey)) or nil
		if meta and meta.mapID and meta.nx and meta.ny then
			return {
				mapID = meta.mapID, nx = meta.nx, ny = meta.ny, inside = true,
				giverName = entry.gn, giverKind = kind, giverId = entry.gid,
				starterItem = entry.sin, starterItemId = entry.si,
			}, entry.sin
		end
	end
	if entry.sin then return nil, entry.sin end
	return nil, nil
end

function Core.getQuestGiver(questId, preferredMapID)
	local loc = Core.resolveQuestStartLocation(questId, preferredMapID)
	if loc then return loc end
	local m = getQuestieModules()
	if m and questId then
		local insideLoc = Special.resolveInsideEntityLocation(m, questId, "startedBy")
		if insideLoc then return insideLoc end
		local okS, by = pcall(m.DB.QueryQuestSingle, questId, "startedBy")
		if okS and type(by) == "table" and type(by[3]) == "table" and type(by[3][1]) == "number" then
			local itemLoc, itemName = Special.resolveItemSource(m, by[3][1], preferredMapID)
			if itemLoc or itemName then return itemLoc, itemName end
		end
	end
	return Special.resolveCatalogGiver(questId)
end

function Core.getQuestFinisher(questId, preferredMapID)
	local loc = Core.resolveQuestFinishLocation(questId, preferredMapID)
	if loc then return loc end
	local m = getQuestieModules()
	if m and questId then
		local insideLoc = Special.resolveInsideEntityLocation(m, questId, "finishedBy")
		if insideLoc then return insideLoc end
	end
	local entry = Special.getCatalogEntry(questId)
	if entry and entry.m and entry.x and entry.y and entry.gid then
		return {
			mapID = entry.m, nx = entry.x, ny = entry.y,
			giverName = entry.gn, giverKind = "NPC", giverId = entry.gid,
		}
	end
	return nil
end

function Special.getOutdoorDungeonQuests(m, dungeon)
	local cached = PerfCache.dungeonOutdoor[dungeon.key]
	if cached then return cached end
	local out = {}
	if not m or not m.Journey or type(m.Journey.zoneMap) ~= "table" or not dungeon.entranceAreaIds then
		PerfCache.dungeonOutdoor[dungeon.key] = out
		return out
	end
	local seen = {}
	for entArea in pairs(dungeon.entranceAreaIds) do
		local zq = m.Journey.zoneMap[entArea]
		if type(zq) == "table" then
			for qid in pairs(zq) do
				local n = tonumber(qid)
				if n and not seen[n] and not dungeon.questIds[n] then
					seen[n] = true
					local okZ, zos = pcall(m.DB.QueryQuestSingle, n, "zoneOrSort")
					if not (okZ and zos and Special.SKIP_SORTS[zos]) and questTouchesInstanceAreas(m, n, dungeon.areaIds) then
						out[#out + 1] = n
					end
				end
			end
		end
	end
	PerfCache.dungeonOutdoor[dungeon.key] = out
	return out
end

function Special.isQuestInDungeon(m, qid, dungeon, giverLoc)
	if giverLoc and giverLoc.inside then return true end
	if not m or not dungeon or not dungeon.areaIds then return false end
	local QDB = m.DB
	if QDB and QDB.QueryQuestSingle then
		local okO, objs = pcall(QDB.QueryQuestSingle, qid, "objectives")
		if okO and type(objs) == "table" then
			local hasObj = (type(objs[1]) == "table" and #objs[1] > 0)
				or (type(objs[2]) == "table" and #objs[2] > 0)
				or (type(objs[3]) == "table" and #objs[3] > 0)
				or (type(objs[5]) == "table" and #objs[5] > 0)
			if hasObj then
				local ZDB = m.ZoneDB
				if type(objs[1]) == "table" and QDB.QueryNPCSingle then
					local ids = {}
					for _, e in pairs(objs[1]) do if type(e) == "table" and type(e[1]) == "number" then ids[#ids + 1] = e[1] end end
					if entitySpawnsInAreaSet(ZDB, ids, QDB.QueryNPCSingle, dungeon.areaIds) then return true end
				end
				if type(objs[2]) == "table" and QDB.QueryObjectSingle then
					local ids = {}
					for _, e in pairs(objs[2]) do if type(e) == "table" and type(e[1]) == "number" then ids[#ids + 1] = e[1] end end
					if entitySpawnsInAreaSet(ZDB, ids, QDB.QueryObjectSingle, dungeon.areaIds) then return true end
				end
				if type(objs[3]) == "table" and QDB.QueryItemSingle then
					for _, e in pairs(objs[3]) do
						if type(e) == "table" and type(e[1]) == "number" then
							local okN, nd = pcall(QDB.QueryItemSingle, e[1], "npcDrops")
							if okN and type(nd) == "table" and #nd > 0 and QDB.QueryNPCSingle
								and entitySpawnsInAreaSet(ZDB, nd, QDB.QueryNPCSingle, dungeon.areaIds, 40) then
								return true
							end
							local okOb, od = pcall(QDB.QueryItemSingle, e[1], "objectDrops")
							if okOb and type(od) == "table" and #od > 0 and QDB.QueryObjectSingle
								and entitySpawnsInAreaSet(ZDB, od, QDB.QueryObjectSingle, dungeon.areaIds, 40) then
								return true
							end
						end
					end
				end
				if type(objs[5]) == "table" and QDB.QueryNPCSingle then
					for _, e in pairs(objs[5]) do
						if type(e) == "table" and type(e[1]) == "table"
							and entitySpawnsInAreaSet(ZDB, e[1], QDB.QueryNPCSingle, dungeon.areaIds) then
							return true
						end
					end
				end
				return false
			end
		end
		local okZ, zos = pcall(QDB.QueryQuestSingle, qid, "zoneOrSort")
		if okZ and type(zos) == "number" and dungeon.areaIds[zos] then return true end
	end
	return dungeon.questIds and dungeon.questIds[qid] == true or false
end

function Core.peekDungeonQuests(dungeon)
	local cached = questCache["dungeon:" .. dungeon.key]
	return cached or nil, cached ~= nil
end

function Core.getDungeonQuests(dungeon)
	if not dungeon or not dungeon.key then return nil end
	local cacheKey = "dungeon:" .. dungeon.key
	local cached = questCache[cacheKey]
	if cached ~= nil then return cached or nil end
	local m = getQuestieModules()

	local sum = {
		quests = {}, doneQuests = {},
		completed = 0, available = 0, active = 0, ready = 0, locked = 0,
		inDungeonActive = 0, outsideAvail = 0,
	}
	local own = {}
	local pLvl = Core.getPlayerLevel()
	local keyTags = dungeon.keyTags or {}

	local function enrich(rec, isOwn)
		rec.keyTag = keyTags[rec.id]
		rec.summary = Special.shortQuestSummary(m, rec.id)
		local gLoc, gItem = Core.getQuestGiver(rec.id, dungeon.mapID)
		rec.giver, rec.giverItem = gLoc or false, gItem
		if rec.status == "active" and rec.complete then
			rec.finisher = Core.getQuestFinisher(rec.id, dungeon.mapID) or false
		end
		if isOwn then
			rec.inDungeon = Special.isQuestInDungeon(m, rec.id, dungeon, gLoc)
		else
			rec.inDungeon = (gLoc and gLoc.inside == true) or Special.isQuestInDungeon(m, rec.id, dungeon, gLoc)
		end
		return rec
	end

	local function record(qid, status, title, level, isOwn)
		local shown = (status == "level" or status == "reputation") and "locked" or status
		local prio = status == "active" and 1 or (status == "available" and 2 or 3)
		local rec = buildQuestRecord(m, qid, shown, prio, isOwn and dungeon.name or nil, title, level, dungeon.isRaid)
		if shown ~= "active" then
			local need = nil
			if questKnownByQuestie(m, qid) then
				local okR, rNeed = pcall(m.DB.QueryQuestSingle, qid, "requiredLevel")
				if okR and type(rNeed) == "number" then need = rNeed end
			end
			if not need then
				local ce = Special.getCatalogEntry(qid)
				if ce then need = ce.rlv or ce.lv end
			end
			if type(need) == "number" and type(pLvl) == "number" and need > pLvl then rec.needLevel = need end
			rec.needReputation = status == "reputation"
		end
		rec.complete = shown == "active" and Core.isQuestComplete(qid) or false
		return enrich(rec, isOwn)
	end

	local function addDone(qid)
		sum.completed = sum.completed + 1
		local rec = buildQuestRecord(m, qid, "done", 9, dungeon.name, nil, nil, dungeon.isRaid)
		rec.keyTag = keyTags[qid]
		rec.summary = Special.shortQuestSummary(m, qid)
		sum.doneQuests[#sum.doneQuests + 1] = rec
	end

	local function addOwn(qid, status, title, level)
		local rec = record(qid, status, title, level, true)
		own[qid] = rec
		sum[rec.status] = sum[rec.status] + 1
		if rec.status == "active" then
			if rec.complete then sum.ready = sum.ready + 1
			elseif rec.inDungeon then sum.inDungeonActive = sum.inDungeonActive + 1 end
		elseif rec.status == "available" and not (rec.giver and rec.giver.inside) then
			sum.outsideAvail = sum.outsideAvail + 1
		end
		sum.quests[#sum.quests + 1] = rec
	end

	local allIds, seenIds = {}, {}
	for qid in pairs(dungeon.questIds or {}) do
		seenIds[qid] = true
		allIds[#allIds + 1] = qid
	end
	if m then
		for _, qid in ipairs(Special.getOutdoorDungeonQuests(m, dungeon)) do
			if not seenIds[qid] then
				seenIds[qid] = true
				allIds[#allIds + 1] = qid
			end
		end
	end
	local catList = Special.getCatalogDungeonQuests(dungeon.key)
	if type(catList) == "table" then
		for i = 1, #catList do
			local qid = catList[i] and catList[i].id
			if type(qid) == "number" and not seenIds[qid] then
				seenIds[qid] = true
				allIds[#allIds + 1] = qid
			end
		end
	end

	for _, qid in ipairs(allIds) do
		local status = Special.questStatus(m, qid)
		if status == "done" then
			addDone(qid)
		elseif status then
			addOwn(qid, status)
		end
	end

	local activeByD = getActiveLogQuestsByDungeon()
	local extra = activeByD[dungeon.key] or activeByD[normDungeonName(dungeon.name)]
	if extra then
		for _, aq in ipairs(extra) do
			if not own[aq.id] then addOwn(aq.id, "active", aq.name, aq.level) end
		end
	end
	if #sum.quests == 0 and sum.completed == 0 then
		questCache[cacheKey] = false
		return nil
	end

	local outsideStartersSeen = {}
	for _, rec in ipairs(sum.quests) do
		local chain = Special.analyzeQuestChain(m, rec.id)
		rec.steps = {}
		rec.completedSteps = chain.completedSteps
		rec.chainDone = chain.completedCount
		rec.chainTotal = chain.totalSteps
		rec.chainStep = chain.totalSteps
		local firstStarterMarked = false
		for i, t in ipairs(chain.steps) do
			local step = own[t.id]
			if not step then
				step = record(t.id, t.status, nil, nil, false)
				step.steps = {}
				own[t.id] = step
			end
			if not firstStarterMarked and (step.status == "active" or step.status == "available") then
				firstStarterMarked = true
				rec.firstActionStep = step
				rec.firstActionNo = chain.completedCount + i
				if step.status == "available" and not (step.giver and step.giver.inside) and not outsideStartersSeen[step.id] then
					outsideStartersSeen[step.id] = true
					sum.outsideAvail = sum.outsideAvail + 1
				end
			end
			rec.steps[i] = step
		end
		if not rec.firstActionStep and #rec.steps > 0 then
			rec.firstActionStep = rec.steps[1]
			rec.firstActionNo = chain.completedCount + 1
		end
	end

	table.sort(sum.quests, function(a, b)
		if a.complete ~= b.complete then return a.complete end
		if a.prio ~= b.prio then return a.prio < b.prio end
		if (a.keyTag ~= nil) ~= (b.keyTag ~= nil) then return a.keyTag ~= nil end
		if #a.steps ~= #b.steps then return #a.steps < #b.steps end
		if a.level ~= b.level then return a.level < b.level end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	table.sort(sum.doneQuests, function(a, b)
		if (a.keyTag ~= nil) ~= (b.keyTag ~= nil) then return a.keyTag ~= nil end
		if a.level ~= b.level then return a.level < b.level end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	questCache[cacheKey] = sum
	return sum
end

function Core.getQuestObjectives(qid)
	if type(qid) ~= "number" or not isQuestOnLogAPI(qid) then return nil end
	local out = {}
	local function add(text, done, have, need)
		if type(text) ~= "string" or ns.isSecret(text) or text == "" then return end
		if ns.isSecret(have) or type(have) ~= "number" then have = nil end
		if ns.isSecret(need) or type(need) ~= "number" then need = nil end
		if ns.isSecret(done) then done = nil end
		out[#out + 1] = { text = text, done = done and true or false, have = have, need = need }
	end
	if C_QuestLog and C_QuestLog.GetQuestObjectives then
		local ok, objs = pcall(C_QuestLog.GetQuestObjectives, qid)
		if ok and type(objs) == "table" then
			for _, o in ipairs(objs) do
				if type(o) == "table" then add(o.text, o.finished, o.numFulfilled, o.numRequired) end
			end
			return out
		end
	end
	if GetQuestObjectiveInfo then
		local count = 10
		if C_QuestLog and C_QuestLog.GetNumQuestObjectives then
			local okN, n = pcall(C_QuestLog.GetNumQuestObjectives, qid)
			if okN and type(n) == "number" and not ns.isSecret(n) then count = n end
		end
		for i = 1, count do
			local ok, text, _, finished, have, need = pcall(GetQuestObjectiveInfo, qid, i, false)
			if not ok or text == nil then break end
			add(text, finished, have, need)
		end
	end
	return out
end

function Core.getQuestObjectivesText(qid)
	if type(qid) ~= "number" then return nil end
	local m = getQuestieModules()
	if questKnownByQuestie(m, qid) then
		local ok, ot = pcall(m.DB.QueryQuestSingle, qid, "objectivesText")
		if ok then
			if type(ot) == "string" and ot ~= "" then return { ot } end
			if type(ot) == "table" then
				local lines = {}
				for i = 1, #ot do
					if type(ot[i]) == "string" and ot[i] ~= "" then lines[#lines + 1] = ot[i] end
				end
				if #lines > 0 then return lines end
			end
		end
	end
	local entry = Special.getCatalogEntry(qid)
	if entry and type(entry.o) == "string" and entry.o ~= "" then
		return { entry.o }
	end
	return nil
end

function Core.getQuestTitle(questId)
	if type(questId) ~= "number" or questId <= 0 then return nil end
	local blizz = queryBlizzQuestTitle(questId)
	if blizz then return blizz end
	local m = getQuestieModules()
	if m and m.DB and m.DB.QueryQuestSingle and (not m.DB.QuestPointers or m.DB.QuestPointers[questId]) then
		local ok, t = pcall(m.DB.QueryQuestSingle, questId, "name")
		if ok and type(t) == "string" and t ~= "" then return t end
	end
	local entry = Special.getCatalogEntry(questId)
	if entry and type(entry.n) == "string" and entry.n ~= "" then return entry.n end
	return Special.getCatalogPreName(questId)
end

function Core.getQuestDetails(questId, preferredMapID)
	if not questId then return nil end
	local m = getQuestieModules()
	local QDB = m and m.DB or nil
	local entry = Special.getCatalogEntry(questId)
	if not m and not entry and not Special.getCatalogPreName(questId) and not isQuestOnLogAPI(questId) and not isQuestCompletedAPI(questId) then
		return nil
	end
	local hidden = m and m.Corrections and m.Corrections.hiddenQuests or nil
	local qName, qLevel = queryQuestNameAndLevel(QDB, questId)

	local preList, preMode = getQuestPreIDs(QDB, questId)
	local preQuests = {}
	if preList then
		for i = 1, #preList do
			local pid = preList[i]
			local skip = false
			if #preList > 1 then
				if questKnownByQuestie(m, pid) then
					skip = Special.isForOthers(m, pid)
				else
					local pe = Special.getCatalogEntry(pid)
					if pe and not Special.isCatalogQuestForPlayer(pe, pid) then skip = true end
				end
			end
			if type(pid) == "number" and pid > 0 and not skip then
				local pn, pl = queryQuestNameAndLevel(QDB, pid)
				preQuests[#preQuests + 1] = {
					id = pid, name = pn, level = pl,
					done = isQuestCompletedAPI(pid), active = isQuestOnLogAPI(pid),
				}
			end
		end
	end

	local nextChain = {}
	local visited = { [questId] = true }
	local curNext = QDB and getQuestNextID(QDB, questId) or 0
	local steps = 0
	while curNext > 0 and not visited[curNext] and steps < 8 do
		if hidden and hidden[curNext] then break end
		visited[curNext] = true
		local nn, nl = queryQuestNameAndLevel(QDB, curNext)
		nextChain[#nextChain + 1] = { id = curNext, name = nn, level = nl }
		curNext = getQuestNextID(QDB, curNext)
		steps = steps + 1
	end

	local chainInfo = Special.analyzeQuestChain(m, questId)
	local chainRoot = nil
	if #preQuests > 0 or #chainInfo.steps > 0 then
		local first = chainInfo.steps[1]
		local walkId = first and first.id or questId
		if walkId ~= questId then
			local rn, rl = queryQuestNameAndLevel(QDB, walkId)
			local rLoc, rItem = nil, nil
			if first and first.status == "active" then
				rLoc = Core.resolveActiveQuestNavTarget(walkId, preferredMapID)
			else
				rLoc, rItem = Core.getQuestGiver(walkId, preferredMapID)
			end
			chainRoot = {
				id = walkId, name = rn, level = rl,
				status = first and first.status or nil,
				stepNo = chainInfo.completedCount + 1, stepTotal = chainInfo.totalSteps,
				loc = rLoc, starterItem = rItem,
			}
		end
	end

	local xp, money, repText = queryQuestRewardsCompact(m, questId)
	local startLoc, starterItem = Core.getQuestGiver(questId, preferredMapID)
	local finishLoc = Core.getQuestFinisher(questId, preferredMapID)
	return {
		id = questId, name = qName, level = qLevel,
		done = isQuestCompletedAPI(questId), active = isQuestOnLogAPI(questId),
		preMode = preMode, preQuests = preQuests, nextChain = nextChain,
		chainRoot = chainRoot, chainDone = chainInfo.completedCount, chainTotal = chainInfo.totalSteps,
		xp = xp, money = money, repText = repText,
		startLoc = startLoc, starterItem = starterItem, finishLoc = finishLoc,
	}
end

function Core.resolveActiveQuestNavTarget(questId, preferredMapID)
	if type(questId) ~= "number" or questId <= 0 then return nil end
	local title = Core.getQuestTitle(questId) or ("Quest #" .. tostring(questId))
	local pMap, px, py = Core.getPlayerMapAndPos()
	local prefMap = preferredMapID or pMap
	local isComplete = Core.isQuestComplete(questId)

	local function findLiveQuestiePin(requireMap)
		if not (QuestieLoader and QuestieLoader.ImportModule) then return nil end
		local okM, QMap = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieMap")
		if not (okM and type(QMap) == "table" and type(QMap.questIdFrames) == "table") then return nil end
		local frameMap = QMap.questIdFrames[questId]
		if type(frameMap) ~= "table" then return nil end
		local best, bestScore = nil, 1e12
		for _, ref in pairs(frameMap) do
			local f = (type(ref) == "string") and _G[ref] or ref
			local tf = type(f)
			if (tf == "table" or tf == "userdata") and not f.miniMapIcon and not f.hidden and type(f.data) == "table" then
				local fx, fy = tonumber(f.x), tonumber(f.y)
				local fMap = tonumber(f.UiMapID) or prefMap
				if fMap and (not requireMap or fMap == requireMap) and fx and fy and fx > 0 and fx <= 100 and fy > 0 and fy <= 100 then
					local typ = f.data.Type
					local want = isComplete and (typ == "complete") or (typ ~= "available")
					if want then
						local nx, ny = fx / 100, fy / 100
						local score = (preferredMapID and fMap == preferredMapID) and 0
							or (fMap == pMap) and 500 or (fMap == prefMap) and 1000 or 10000
						if not isComplete and (typ == "incomplete" or typ == "complete") then score = score + 50 end
						if fMap == pMap and px and py then
							local dx, dy = nx - px, ny - py
							score = score + (dx * dx + dy * dy)
						end
						if score < bestScore then
							bestScore = score
							local dName = (type(f.data.Name) == "string" and f.data.Name ~= "" and f.data.Name ~= title) and f.data.Name or nil
							local lbl = isComplete and (L("Teslim: ", "Turn in: ") .. title)
								or (dName and (title .. " (" .. dName .. ")") or title)
							best = { mapID = fMap, nx = nx, ny = ny, label = lbl }
						end
					end
				end
			end
		end
		return best
	end

	if preferredMapID and not isComplete then
		local onPref = findLiveQuestiePin(preferredMapID)
		if onPref then return onPref end
	end
	if C_QuestLog and C_QuestLog.GetNextWaypoint then
		local okW, wMap, wx, wy = pcall(C_QuestLog.GetNextWaypoint, questId)
		if okW and not ns.isSecret(wMap) and not ns.isSecret(wx) and not ns.isSecret(wy)
			and type(wMap) == "number" and wMap > 0 and type(wx) == "number" and type(wy) == "number"
			and wx > 0 and wx <= 1 and wy > 0 and wy <= 1 then
			return { mapID = wMap, nx = wx, ny = wy, label = isComplete and (L("Teslim: ", "Turn in: ") .. title) or title }
		end
	end
	if isComplete then
		local fin = Core.getQuestFinisher(questId, prefMap)
		if fin then
			return { mapID = fin.mapID, nx = fin.nx, ny = fin.ny, label = L("Teslim: ", "Turn in: ") .. Util.withGiver(title, fin.giverName) }
		end
	end
	local livePin = findLiveQuestiePin(nil)
	if livePin then return livePin end
	local loc = Core.getQuestFinisher(questId, prefMap) or Core.getQuestGiver(questId, prefMap)
	if loc then
		return { mapID = loc.mapID, nx = loc.nx, ny = loc.ny, label = title .. (loc.giverName and (" (" .. loc.giverName .. ")") or "") }
	end
	return nil
end

function Core.resolveObjectiveLocation(spawnList, preferredMapID)
	if type(spawnList) ~= "table" then return nil end
	local m = getQuestieModules()
	local ZDB = m and m.ZoneDB or nil
	if QuestieLoader and QuestieLoader.ImportModule then
		local okD, DU = pcall(QuestieLoader.ImportModule, QuestieLoader, "DistanceUtils")
		if okD and type(DU) == "table" and type(DU.GetNearestObjective) == "function" then
			local okN, spawn, zoneId, name = pcall(DU.GetNearestObjective, spawnList)
			if okN and type(spawn) == "table" and type(spawn[1]) == "number" and type(spawn[2]) == "number" and zoneId and ZDB and ZDB.GetUiMapIdByAreaId then
				local okM, mid = pcall(ZDB.GetUiMapIdByAreaId, ZDB, zoneId)
				if okM and type(mid) == "number" and mid > 0 then
					return { mapID = mid, nx = spawn[1] / 100, ny = spawn[2] / 100, name = (type(name) == "string" and name ~= "") and name or nil }
				end
			end
		end
	end
	local pMap = preferredMapID or select(1, Core.getPlayerMapAndPos())
	local fallback = nil
	for _, entry in pairs(spawnList) do
		if type(entry) == "table" and type(entry.Spawns) == "table" then
			local ename = (type(entry.Name) == "string" and entry.Name ~= "") and entry.Name or nil
			for zoneId, coords in pairs(entry.Spawns) do
				if type(coords) == "table" and type(coords[1]) == "table" then
					local c = coords[1]
					if type(c[1]) == "number" and type(c[2]) == "number" and c[1] > 0 and c[2] > 0 and ZDB and ZDB.GetUiMapIdByAreaId then
						local okM, mid = pcall(ZDB.GetUiMapIdByAreaId, ZDB, zoneId)
						if okM and type(mid) == "number" and mid > 0 then
							local loc = { mapID = mid, nx = c[1] / 100, ny = c[2] / 100, name = ename }
							if pMap and mid == pMap then return loc end
							if not fallback then fallback = loc end
						end
					end
				end
			end
		end
	end
	return fallback
end

function Core.getNavigableQuestObjectives(questId, preferredMapID)
	local nav = Core.getNavAPI()
	if nav and type(nav.getNavigableQuestObjectives) == "function" then
		local ok, res = pcall(nav.getNavigableQuestObjectives, questId, preferredMapID)
		if ok and type(res) == "table" then return res end
	end
	local qid = tonumber(questId)
	if not qid or qid <= 0 or not Core.isQuestInLog(qid) then return {} end
	if not (QuestieLoader and QuestieLoader.ImportModule) then return {} end
	local questObj = nil
	local okAQ, AQ = pcall(QuestieLoader.ImportModule, QuestieLoader, "ActiveQuests")
	if okAQ and type(AQ) == "table" and type(AQ.Get) == "function" then
		local okG, acc = pcall(AQ.Get, qid)
		if okG and type(acc) == "table" and type(acc.quest) == "table" then questObj = acc.quest end
	end
	if not questObj then
		local m = getQuestieModules()
		if m and m.DB and type(m.DB.GetQuest) == "function" then
			local okG, q = pcall(m.DB.GetQuest, qid)
			if okG and type(q) == "table" then questObj = q end
		end
	end
	if not questObj then return {} end
	local out, seen = {}, {}
	local function addObj(obj)
		if #out >= 8 then return end
		if type(obj) == "table" and not obj.Completed and type(obj.spawnList) == "table" and next(obj.spawnList) then
			local loc = Core.resolveObjectiveLocation(obj.spawnList, preferredMapID)
			if loc then
				local desc = (type(obj.Description) == "string" and obj.Description ~= "") and obj.Description or loc.name
				if desc and not seen[desc] then
					seen[desc] = true
					local text = desc
					if type(obj.Collected) == "number" and type(obj.Needed) == "number" and obj.Needed > 0
						and not desc:find("/", 1, true) then
						text = string.format("%d/%d %s", obj.Collected, obj.Needed, desc)
					end
					out[#out + 1] = { text = text, objective = obj, mapID = loc.mapID, nx = loc.nx, ny = loc.ny, targetName = loc.name or desc }
				end
			end
		end
	end
	local function collect(list)
		if type(list) ~= "table" then return end
		local visited = {}
		for i = 1, #list do visited[i] = true; addObj(list[i]) end
		for k, obj in pairs(list) do if not visited[k] then addObj(obj) end end
	end
	collect(questObj.Objectives)
	collect(questObj.SpecialObjectives)
	return out
end

function Core.navigateToQuestObjective(questId, objective, preferredMapID)
	local nav = Core.getNavAPI()
	if nav and type(nav.navigateToQuestObjective) == "function" then
		local ok, res = pcall(nav.navigateToQuestObjective, questId, objective, preferredMapID, false)
		if ok and res then return true end
	end
	if type(objective) == "table" then
		local sl = objective.spawnList
		if (type(sl) ~= "table" or not next(sl)) and type(objective.enrichment) == "table" then
			sl = objective.enrichment.spawnList
		end
		local loc = Core.resolveObjectiveLocation(sl, preferredMapID)
		if loc then
			local desc = (type(objective.Description) == "string" and objective.Description ~= "") and objective.Description or nil
			local label = loc.name or desc or (questId and Core.getQuestTitle(questId)) or L("Görev Hedefi", "Quest Objective")
			return Core.setWaypoint(loc.mapID, loc.nx, loc.ny, label)
		end
	end
	return false
end

function Core.getDungeonNextStep(dungeon, sum, hideLowFn)
	if not dungeon or not sum then return nil end
	local visible = {}
	for _, q in ipairs(sum.quests or {}) do
		if not (hideLowFn and hideLowFn(q)) then visible[#visible + 1] = q end
	end
	if #visible == 0 then
		return {
			mode = "done", action = "done",
			headline = (#(sum.quests or {}) > 0)
				and L("Kalan görevler düşük seviyeli (gizli)", "Remaining quests are low-level (hidden)")
				or L("Tüm zindan görevleri tamam!", "Every quest for this dungeon is done!"),
			detail = dungeon.name,
			reason = string.format(L("%d/%d görev tamamlandı", "%d/%d quests completed"), sum.completed, sum.completed + #(sum.quests or {})),
		}
	end

	local inHere = Core.isPlayerInDungeon(dungeon)
	local entLoc = (dungeon.mapID and dungeon.nx and dungeon.ny)
		and { mapID = dungeon.mapID, nx = dungeon.nx, ny = dungeon.ny, giverName = dungeon.name, isEntrance = true }
		or nil

	local function fmtLoc(loc, fallbackItem)
		if loc then
			local z = Core.getMapName(loc.mapID)
			local c = Util.formatCoords(loc.nx, loc.ny)
			local who = loc.giverName or ""
			if loc.starterItem then
				local src = who ~= "" and (who .. (loc.inside and L(" (İçeride)", " (Inside)") or "")) or ""
				return loc.starterItem .. (src ~= "" and (" - " .. src) or "") .. " | " .. z .. " (" .. c .. ")"
			end
			if loc.inside then
				return (who ~= "" and (who .. " | ") or "") .. L("Zindan İçi", "Inside Dungeon") .. " (" .. z .. ")"
			end
			return z .. " (" .. c .. ")" .. (who ~= "" and (" | " .. who) or "")
		end
		if fallbackItem then return L("Eşyadan başlar: ", "Starts from item: ") .. fallbackItem end
		return ""
	end

	local function fmtDist(yd)
		if not yd then return nil end
		return "~" .. (Util.formatDistance(yd, ns.isTr()) or (tostring(yd) .. " yd"))
	end

	if inHere then
		for _, q in ipairs(visible) do
			if q.status == "active" and q.complete then
				local fin = q.finisher or Core.getQuestFinisher(q.id, dungeon.mapID)
				if fin and fin.inside then
					return {
						mode = "inside", action = "turnin", quest = q, loc = fin,
						headline = L("Zindan İçi Teslim", "Turn In Inside Dungeon"),
						detail = "[" .. (q.level or 0) .. "] " .. q.name,
						reason = fmtLoc(fin),
					}
				end
			end
		end
		for _, q in ipairs(visible) do
			if q.status == "available" and q.giver and q.giver.inside then
				return {
					mode = "inside", action = "pickup", quest = q, loc = q.giver,
					headline = L("İçeride Alınabilir Görev", "Pickup Inside Dungeon"),
					detail = "[" .. (q.level or 0) .. "] " .. q.name,
					reason = fmtLoc(q.giver, q.giverItem),
				}
			end
		end
		local activeIn, firstObj, firstQ = 0, nil, nil
		for _, q in ipairs(visible) do
			if q.status == "active" and not q.complete then
				activeIn = activeIn + 1
				if not firstQ then
					firstQ = q
					for _, o in ipairs(Core.getQuestObjectives(q.id) or {}) do
						if not o.done then firstObj = o.text; break end
					end
				end
			end
		end
		if activeIn > 0 and firstQ then
			return {
				mode = "inside", action = "inside_active", quest = firstQ,
				headline = string.format(L("Zindan İçi (%d Aktif Görev)", "Inside Dungeon (%d Active)"), activeIn),
				detail = "[" .. (firstQ.level or 0) .. "] " .. firstQ.name,
				reason = firstObj or firstQ.summary or L("Hedefleri zindan içinde tamamla", "Complete objectives inside"),
			}
		end
		for _, q in ipairs(visible) do
			if q.status == "active" and q.complete then
				local fin = q.finisher or Core.getQuestFinisher(q.id, dungeon.mapID)
				return {
					mode = "inside", action = "turnin", quest = q, loc = fin,
					headline = L("Zindan Görevleri Hazır! Çıkışta Teslim Et", "Quests Complete! Turn In Outside"),
					detail = "[" .. (q.level or 0) .. "] " .. q.name,
					reason = fmtLoc(fin),
				}
			end
		end
	end

	local bestCand, bestRank = nil, 1e18
	local seenStep = {}
	local function consider(prioBase, action, q, rootQ, stepNo, stepTotal, loc)
		local tier, yd = Core.estimateLocDistance(loc)
		local score = prioBase + tier * 100000 + (yd or 50000)
		if score < bestRank then
			bestRank = score
			bestCand = {
				action = action, quest = q, rootQuest = rootQ,
				stepNo = stepNo, stepTotal = stepTotal, loc = loc, distYards = yd,
			}
		end
	end

	local activeInLog, insideStarters = 0, 0
	for _, q in ipairs(visible) do
		if q.status == "active" then
			activeInLog = activeInLog + 1
			if q.complete then
				local fin = q.finisher or Core.getQuestFinisher(q.id, dungeon.mapID)
				consider(1000000, "turnin", q, nil, nil, nil, fin)
			elseif not q.inDungeon then
				local nav = Core.resolveActiveQuestNavTarget(q.id, dungeon.mapID)
				consider(2000000, "objective", q, nil, nil, nil, nav)
			end
		elseif q.status == "available" then
			local gLoc = q.giver or nil
			if not (gLoc and gLoc.inside) then
				local act = (gLoc and gLoc.starterItem) and "drop" or "pickup"
				consider(3000000, act, q, nil, q.chainTotal > 1 and q.chainStep or nil, q.chainTotal > 1 and q.chainTotal or nil, gLoc)
			end
		elseif q.status == "locked" then
			for i, st in ipairs(q.steps or {}) do
				if not seenStep[st.id] then
					local stepNo = (q.chainDone or 0) + i
					if st.status == "active" then
						seenStep[st.id] = true
						if st.complete then
							local fin = st.finisher or Core.getQuestFinisher(st.id, dungeon.mapID)
							consider(500000, "turnin", st, q, stepNo, q.chainTotal, fin)
						else
							local nav = Core.resolveActiveQuestNavTarget(st.id, dungeon.mapID)
							consider(1500000, "objective", st, q, stepNo, q.chainTotal, nav)
						end
					elseif st.status == "available" then
						seenStep[st.id] = true
						local gLoc = st.giver or nil
						if not (gLoc and gLoc.inside) then
							local act = (gLoc and gLoc.starterItem) and "drop" or "starter"
							consider(3000000, act, st, q, stepNo, q.chainTotal, gLoc)
						else
							insideStarters = insideStarters + 1
						end
					end
				end
			end
		end
	end

	if bestCand then
		local q, rootQ, loc = bestCand.quest, bestCand.rootQuest, bestCand.loc
		local dStr = fmtDist(bestCand.distYards)
		local lvl = (q.level and q.level > 0) and ("[" .. q.level .. (q.elite and "+" or "") .. "] ") or ""
		local headline, reasonParts = "", {}
		if bestCand.action == "turnin" then
			headline = rootQ and L("Ön Görevi Teslim Et", "Turn In Pre-Quest") or L("Tamamlanan Görevi Teslim Et", "Turn In Completed Quest")
		elseif bestCand.action == "objective" then
			headline = rootQ and L("Aktif Ön Görevi Tamamla", "Finish Active Pre-Quest") or L("Aktif Dış Görevi Tamamla", "Finish Outdoor Quest")
			for _, o in ipairs(Core.getQuestObjectives(q.id) or {}) do
				if not o.done then reasonParts[#reasonParts + 1] = o.text; break end
			end
		elseif bestCand.action == "drop" then
			headline = rootQ and L("Zincir Başlangıcı Eşyayı Düşür", "Loot Chain Starter Item") or L("Görev Başlatan Eşyayı Düşür", "Loot Quest Starter Item")
		elseif bestCand.action == "starter" then
			headline = L("Zincir Başlangıcını Al", "Pick Up Chain Starter")
		else
			headline = L("Sıradaki Görevi Al", "Pick Up Next Quest")
		end
		if rootQ and bestCand.stepNo and bestCand.stepTotal then
			reasonParts[#reasonParts + 1] = ns.isTr()
				and string.format("%s için %d/%d. adım", rootQ.name, bestCand.stepNo, bestCand.stepTotal)
				or string.format("Step %d/%d for %s", bestCand.stepNo, bestCand.stepTotal, rootQ.name)
		end
		local where = fmtLoc(loc, q.giverItem)
		if where ~= "" then reasonParts[#reasonParts + 1] = where end
		if dStr then reasonParts[#reasonParts + 1] = dStr end
		return {
			mode = "prep", action = bestCand.action, quest = q, rootQuest = rootQ,
			stepNo = bestCand.stepNo, stepTotal = bestCand.stepTotal, loc = loc, distYards = bestCand.distYards,
			headline = headline, detail = lvl .. q.name, reason = table.concat(reasonParts, "  |  "),
		}
	end

	local insidePickups = insideStarters
	for _, q in ipairs(visible) do
		if q.status == "available" and q.giver and q.giver.inside then insidePickups = insidePickups + 1 end
	end
	local _, entYd = Core.estimateLocDistance(entLoc)
	local entWhere = entLoc and (Core.getMapName(entLoc.mapID) .. " (" .. Util.formatCoords(entLoc.nx, entLoc.ny) .. ")") or dungeon.name
	local dStr = fmtDist(entYd)
	local reason = entWhere .. (dStr and ("  |  " .. dStr) or "")
	if activeInLog > 0 then
		return {
			mode = "ready", action = "enter", loc = entLoc, distYards = entYd,
			headline = L("Zindana Hazırsın - Girişe Git!", "Ready for Dungeon - Head to Entrance!"),
			detail = string.format(L("%d aktif görev hazır", "%d active quests ready"), activeInLog)
				.. (insidePickups > 0 and string.format(L(" (+%d içeride alınacak)", " (+%d inside)"), insidePickups) or ""),
			reason = reason,
		}
	elseif insidePickups > 0 then
		return {
			mode = "ready", action = "enter", loc = entLoc, distYards = entYd,
			headline = L("Zindana Gir - Görevler İçeride", "Enter Dungeon - Quests Inside"),
			detail = string.format(L("İçeride %d alınabilir görev var", "%d quests waiting inside"), insidePickups),
			reason = reason,
		}
	end
	local needLvl
	local function lowest(x)
		if x.needLevel and (not needLvl or x.needLevel < needLvl) then needLvl = x.needLevel end
	end
	for _, q in ipairs(visible) do
		lowest(q)
		for _, st in ipairs(q.steps or {}) do lowest(st) end
	end
	return {
		mode = "prep", action = "wait",
		headline = L("Seviye veya İtibar Gerekiyor", "Level or Reputation Needed"),
		detail = dungeon.name,
		reason = needLvl and string.format(L("%d. seviyede açılır", "Opens at level %d"), needLvl) or "",
	}
end

-- ---------------------------------------------------------------------------------------------
-- Quest Actions (Open Details, Focus, Share, Abandon, Chat Links)

-- Opens a quest's details. One in the log, on Classic Era: in the game's Quest Log. Any other: in Questie's details window,
-- when there is one. On WoW Forever Core.openQuestOnMap shows the quest.
-- Never through QuestMapFrame_OpenToQuestDetails or QuestMapFrame_ShowQuestDetails: called from an addon, they leave their
-- quest number marked as the addon's. The game's quest tracker reads that number, stays marked from then on, and in combat
-- the game stops it: "Auras cannot be accessed when secret while tainted by 'DungeonBookForever'".
function Core.openQuestDetails(questId)
	if not questId then return false end
	if ns.isClassicEra and isQuestOnLogAPI(questId) then
		local idx = Core.getQuestLogIndex(questId)
		if idx and SelectQuestLogEntry then
			if ShowUIPanel and QuestLogFrame then pcall(ShowUIPanel, QuestLogFrame) end
			pcall(SelectQuestLogEntry, idx)
			if QuestLog_UpdateQuestDetails then pcall(QuestLog_UpdateQuestDetails) end
			return true
		end
	end
	if QuestieLoader and QuestieLoader.ImportModule then
		local okS, QSR = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieSearchResults")
		if okS and QSR and QSR.GetDetailFrame then
			local okD = pcall(QSR.GetDetailFrame, QSR, "quest", questId)
			if okD then return true end
		end
	end
	return false
end

function Core.resolveQuestPinLocation(questId, mapID, status)
	local qid = tonumber(questId)
	if not qid or qid <= 0 then return nil end
	local title = Core.getQuestTitle(qid) or ("Quest #" .. tostring(qid))
	if status == "active" or isQuestOnLogAPI(qid) then
		local isDone = Core.isQuestComplete(qid)
		local act = Core.resolveActiveQuestNavTarget(qid, mapID)
		if act and act.mapID and act.nx and act.ny then
			return {
				mapID = act.mapID, nx = act.nx, ny = act.ny,
				label = act.label or title,
				title = title,
				sub = isDone and L("Teslime Hazır", "Ready to Turn In") or L("Aktif Görev Hedefi", "Active Quest Target"),
				kind = isDone and "questTurnIn" or "questActive",
			}
		end
	end
	if status == "locked" then
		local det = Core.getQuestDetails(qid, mapID)
		local rl = det and det.chainRoot and det.chainRoot.loc or nil
		if rl and rl.mapID and rl.nx and rl.ny then
			local cName = (det.chainRoot and det.chainRoot.name) or title
			local npcSub = rl.giverName and (L("Zincir Başı: ", "Chain Starter: ") .. cName .. " (" .. rl.giverName .. ")")
				or (L("Zincir Başı: ", "Chain Starter: ") .. cName)
			return {
				mapID = rl.mapID, nx = rl.nx, ny = rl.ny,
				giverName = rl.giverName,
				label = Util.withGiver(cName, rl.giverName),
				title = title,
				sub = npcSub,
				kind = "questChain",
			}
		end
	end
	local loc = Core.getQuestGiver(qid, mapID) or Core.getQuestFinisher(qid, mapID)
	if loc and loc.mapID and loc.nx and loc.ny then
		local npcSub = loc.giverName and (L("Görev Veren: ", "Quest Giver: ") .. loc.giverName) or L("Görev Konumu", "Quest Location")
		return {
			mapID = loc.mapID, nx = loc.nx, ny = loc.ny,
			giverName = loc.giverName,
			label = Util.withGiver(title, loc.giverName),
			title = title,
			sub = npcSub,
			kind = "questAvail",
		}
	end
	return nil
end

-- Shows a quest: on Navigator Forever's own details page when it is there, else its place on the world map, with a pin.
-- One in the log opens in the game's Quest Log on Classic Era.
function Core.openQuestOnMap(questId, mapID, status)
	if Core.mapLocked(true) then return false end
	local nav = Core.getNavAPI()
	if isQuestOnLogAPI(questId) then status = "active" end
	if status == "active" and ns.isClassicEra then
		if not nav then
			local loc = Core.resolveQuestPinLocation(questId, mapID, "active")
			if loc then
				Core.setMapPin(loc.mapID, loc.nx, loc.ny, loc.label, { title = loc.title, sub = loc.sub, kind = loc.kind })
			end
		end
		return Core.openQuestDetails(questId)
	end
	if nav and type(nav.openQuestDetails) == "function" then
		local ok, res = pcall(nav.openQuestDetails, questId, mapID, status, true)
		if ok and res then return true end
	end
	-- Standalone (no Navigator Forever): mark quest NPC on Blizzard Pin + TomTom + custom icon overlay & open map
	local loc = Core.resolveQuestPinLocation(questId, mapID, status)
	if loc and loc.mapID and loc.nx and loc.ny then
		local pinned = Core.setMapPin(loc.mapID, loc.nx, loc.ny, loc.label, { title = loc.title, sub = loc.sub, kind = loc.kind })
		if pinned then
			ns.activeTarget = { mapID = loc.mapID, nx = loc.nx, ny = loc.ny, label = loc.label }
			Core.print(string.format(
				L("Harita işareti: %s — %s (%s)", "Map pin: %s — %s (%s)"),
				loc.giverName or loc.label or ("#" .. tostring(questId)),
				Core.getMapName(loc.mapID),
				Util.formatCoords(loc.nx, loc.ny)
			))
		end
		if Core.showMap(loc.mapID, true) then return true end
		if pinned then return true end
	end
	if mapID and Core.showMap(mapID, true) then
		return true
	end
	if Core.openQuestDetails(questId) then return true end
	if not loc and not mapID then Core.print(L("Bu görevin yeri bilinmiyor.", "The place of this quest is not known.")) end
	return false
end

function Core.showMapAtQuest(mapID, questId)
	if Core.mapLocked(true) then return false end
	local nav = Core.getNavAPI()
	if nav and type(nav.showMapAtQuest) == "function" then
		local ok = pcall(nav.showMapAtQuest, mapID, questId)
		if ok then return true end
	end
	local loc = questId and Core.resolveQuestPinLocation(questId, mapID) or nil
	local targetMap = (loc and loc.mapID) or mapID
	if loc and loc.mapID and loc.nx and loc.ny then
		Core.setMapPin(loc.mapID, loc.nx, loc.ny, loc.label, { title = loc.title, sub = loc.sub, kind = loc.kind })
	end
	return Core.showMap(targetMap, true)
end

function Core.getFocusedQuestID()
	local nav = Core.getNavAPI()
	if nav and type(nav.getFocusedQuestID) == "function" then
		local ok, id = pcall(nav.getFocusedQuestID)
		if ok then return id end
	end
	local q = _G.Questie
	if type(q) == "table" and type(q.db) == "table" and type(q.db.char) == "table" then
		local tf = q.db.char.TrackerFocus
		if not ns.isSecret(tf) and type(tf) == "number" and tf > 0 and Core.isQuestInLog(tf) then return tf end
	end
	if C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID then
		local ok, st = pcall(C_SuperTrack.GetSuperTrackedQuestID)
		if ok and not ns.isSecret(st) and type(st) == "number" and st > 0 and Core.isQuestInLog(st) then return st end
	end
	return nil
end

function Core.toggleQuestFocus(questId)
	local nav = Core.getNavAPI()
	if nav and type(nav.toggleQuestFocus) == "function" then
		local ok, res = pcall(nav.toggleQuestFocus, questId)
		if ok then return res end
	end
	local qid = tonumber(questId)
	if not qid or qid <= 0 or not Core.isQuestInLog(qid) then return false end
	local unfocus = (Core.getFocusedQuestID() == qid)
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
		pcall(C_SuperTrack.SetSuperTrackedQuestID, unfocus and 0 or qid)
	end
	return not unfocus
end

local function chatFunction(name, oldName)
	local fn = (_G.ChatFrameUtil and _G.ChatFrameUtil[name]) or _G[oldName]
	return type(fn) == "function" and fn or nil
end

function Core.isChatInputOpen()
	local getWindow = chatFunction("GetActiveWindow", "ChatEdit_GetActiveWindow")
	if not getWindow then return false end
	local ok, win = pcall(getWindow)
	return ok and win ~= nil
end

function Core.getQuestChatLink(questId)
	local qid = tonumber(questId)
	if not qid or qid <= 0 then return nil end
	local getLnk = not ns.isClassicEra and _G.GetQuestLink
	if type(getLnk) == "function" then
		local ok, lnk = pcall(getLnk, qid)
		if ok and type(lnk) == "string" and lnk ~= "" then return lnk end
	end
	local title = Core.getQuestTitle(qid)
	if title and title ~= "" then return "[" .. title .. "]" end
	return nil
end

function Core.tryLinkQuestToChat(questId)
	local linkClick = IsModifiedClick and IsModifiedClick("CHATLINK") or (IsShiftKeyDown and IsShiftKeyDown())
	if not linkClick or not Core.isChatInputOpen() then return false end
	local link = Core.getQuestChatLink(questId)
	local insert = chatFunction("InsertLink", "ChatEdit_InsertLink")
	if not link or not insert then return false end
	local ok, done = pcall(insert, link)
	return ok and done ~= false
end

function Core.tryLinkItemToChat(itemId, _, _, liveLink)
	local linkClick = IsModifiedClick and IsModifiedClick("CHATLINK") or (IsShiftKeyDown and IsShiftKeyDown())
	if not linkClick or not Core.isChatInputOpen() then return false end
	local link = liveLink
	if not link then
		local id = tonumber(itemId)
		if not id or id <= 0 then return false end
		local getInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
		local okI, _, lk = false, nil, nil
		if type(getInfo) == "function" then okI, _, lk = pcall(getInfo, id) end
		if okI and type(lk) == "string" and not ns.isSecret(lk) then
			link = lk
		else
			if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then pcall(C_Item.RequestLoadItemDataByID, id) end
			Core.print(L("Eşya bilgisi yükleniyor, birazdan tekrar deneyin.", "The item is still loading, try again in a moment."))
			return true
		end
	end
	local insert = chatFunction("InsertLink", "ChatEdit_InsertLink")
	if not insert then return false end
	local ok, done = pcall(insert, link)
	return ok and done ~= false
end

function Core.canShareQuest(questId)
	local qid = tonumber(questId)
	if not qid or qid <= 0 or not Core.isQuestInLog(qid) then return false end
	local inGroupFn = _G.IsInGroup
	if type(inGroupFn) ~= "function" then return false end
	local okG, inGrp = pcall(inGroupFn)
	if not okG or not inGrp then return false end
	if C_QuestLog and C_QuestLog.IsPushableQuest then
		local okP, push = pcall(C_QuestLog.IsPushableQuest, qid)
		return okP and push == true
	end
	if type(_G.GetQuestLogPushable) ~= "function" then return false end
	local found, push = Core.withQuestSelected(qid, _G.GetQuestLogPushable)
	return found and (push == true or push == 1)
end

function Core.shareQuest(questId)
	local qid = tonumber(questId)
	if not qid or qid <= 0 or not Core.isQuestInLog(qid) then return false end
	if InCombatLockdown and InCombatLockdown() then
		Core.print(L("Savaş sırasında görev paylaşılamaz.", "Can't share a quest while in combat."))
		return false
	end
	local pushFn = _G.QuestLogPushQuest
	if type(pushFn) ~= "function" then return false end
	if C_QuestLog and C_QuestLog.SetSelectedQuest then
		local prev = C_QuestLog.GetSelectedQuest and select(2, pcall(C_QuestLog.GetSelectedQuest)) or nil
		pcall(C_QuestLog.SetSelectedQuest, qid)
		pcall(pushFn)
		if prev and prev > 0 then pcall(C_QuestLog.SetSelectedQuest, prev) end
		return true
	end
	return (Core.withQuestSelected(qid, pushFn))
end

function Core.abandonQuest(questId)
	local qid = tonumber(questId)
	if not qid or qid <= 0 or not Core.isQuestInLog(qid) then return false end
	local hidePopup = _G.StaticPopup_Hide
	local showPopup = StaticPopup_Show
	if type(showPopup) ~= "function" then return false end

	local questName, items = nil, nil
	if C_QuestLog and C_QuestLog.SetSelectedQuest and C_QuestLog.SetAbandonQuest then
		local prev = C_QuestLog.GetSelectedQuest and select(2, pcall(C_QuestLog.GetSelectedQuest)) or nil
		pcall(C_QuestLog.SetSelectedQuest, qid)
		pcall(C_QuestLog.SetAbandonQuest)
		questName = Core.getQuestTitle(qid) or ("Quest #" .. tostring(qid))
		if C_QuestLog.GetAbandonQuestItems then
			local okI, ids = pcall(C_QuestLog.GetAbandonQuestItems)
			if okI and type(ids) == "table" and #ids > 0 then
				local names = {}
				local getItemInfo = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
				if type(getItemInfo) == "function" then
					for i = 1, #ids do
						local okN, nm = pcall(getItemInfo, ids[i])
						if okN and type(nm) == "string" and nm ~= "" then names[#names + 1] = nm end
					end
				end
				if #names > 0 then items = table.concat(names, ", ") end
			end
		end
		if prev and prev > 0 then pcall(C_QuestLog.SetSelectedQuest, prev) end
	elseif type(_G.SetAbandonQuest) == "function" then
		local _, marked = Core.withQuestSelected(qid, function()
			_G.SetAbandonQuest()
			if type(_G.GetAbandonQuestName) == "function" then
				local okN, nm = pcall(_G.GetAbandonQuestName)
				if okN and type(nm) == "string" and nm ~= "" then questName = nm end
			end
			if type(_G.GetAbandonQuestItems) == "function" then
				local okIt, itStr = pcall(_G.GetAbandonQuestItems)
				if okIt and type(itStr) == "string" and itStr ~= "" then items = itStr end
			end
			return true
		end)
		if not marked then return false end
	else
		return false
	end

	questName = questName or Core.getQuestTitle(qid) or ("Quest #" .. tostring(qid))
	if items then
		if type(hidePopup) == "function" then pcall(hidePopup, "ABANDON_QUEST") end
		pcall(showPopup, "ABANDON_QUEST_WITH_ITEMS", questName, items)
	else
		if type(hidePopup) == "function" then pcall(hidePopup, "ABANDON_QUEST_WITH_ITEMS") end
		pcall(showPopup, "ABANDON_QUEST", questName)
	end
	return true
end

-- ---------------------------------------------------------------------------------------------
-- Tarnished Undermine Reals, Tier Sets, Class Loot Filter & Item Wishlist (EndgameData.lua)

function Core.getOwnedItemCount(itemID)
	local id = tonumber(itemID)
	if not id or id <= 0 then return 0 end
	local fn = (C_Item and C_Item.GetItemCount) or _G.GetItemCount
	if type(fn) ~= "function" then return 0 end
	local ok, cnt = pcall(fn, id, true)
	if ok and type(cnt) == "number" and not ns.isSecret(cnt) then return cnt end
	return 0
end

function Core.isItemUsableByClass(itemID, slot, subClassID, restrictClass, classFile)
	local cf = classFile or Core.getPlayerClass()
	if not cf then return true end
	if type(restrictClass) == "string" and restrictClass ~= "" and restrictClass ~= cf then
		return false
	end
	local prof = ns.CLASS_PROFICIENCY and ns.CLASS_PROFICIENCY[cf]
	if not prof then return true end

	-- Back / Finger / Neck / Trinket / Crate / Misc are usable by all classes unless class-restricted
	if slot == "Back" or slot == "Finger" or slot == "Neck" or slot == "Trinket" or slot == "Crate" or slot == "Bag" or slot == "Misc" then
		return true
	end

	local cid, scid = nil, tonumber(subClassID)
	if scid and scid > 0 then
		cid = 4
	elseif itemID and C_Item and type(C_Item.GetItemInfoInstant) == "function" then
		local okI, _, _, _, _, _, cID, sID = pcall(C_Item.GetItemInfoInstant, itemID)
		if okI and type(cID) == "number" and not ns.isSecret(cID) then
			cid, scid = cID, tonumber(sID) or 0
		end
	end

	if cid == 4 and scid and scid > 0 then
		return prof.armor[scid] == true
	elseif cid == 2 and scid then
		return prof.weapon[scid] == true
	end
	return true
end

function Core.getUndermineRealInfo()
	local ur = ns.UNDERMINE_REALS
	if not ns.isForever or not ur then
		return { available = false, count = 0, maxCap = 165, icon = 133799, name = "Tarnished Undermine Real" }
	end
	local count, maxCap, icon, name = 0, ur.maxCap or 165, ur.icon or 133799, "Tarnished Undermine Real"
	local cInfo = _G and _G.C_CurrencyInfo
	if type(cInfo) == "table" and type(cInfo.GetCurrencyInfo) == "function" then
		local okC, info = pcall(cInfo.GetCurrencyInfo, ur.currencyID)
		if okC and type(info) == "table" and not ns.isSecret(info) then
			if type(info.quantity) == "number" and not ns.isSecret(info.quantity) then count = info.quantity end
			if type(info.maxQuantity) == "number" and not ns.isSecret(info.maxQuantity) and info.maxQuantity > 0 then maxCap = info.maxQuantity end
			if info.iconFileID and not ns.isSecret(info.iconFileID) and info.iconFileID ~= 0 then icon = info.iconFileID end
			if type(info.name) == "string" and info.name ~= "" and not ns.isSecret(info.name) then name = info.name end
		end
	end
	return { available = true, currencyID = ur.currencyID, count = count, maxCap = maxCap, icon = icon, name = name, vendor = ur.vendor }
end

function Core.getDailyRealsProgress()
	local ur = ns.UNDERMINE_REALS
	local res = { killedTotal = 0, bossTotal = 0, dungeons = {} }
	if not ns.isForever or not ur then return res end
	for _, dd in ipairs(ur.dailyDungeons or {}) do
		local dKilled, bosses = 0, {}
		for _, b in ipairs(dd.bosses or {}) do
			local done = isQuestCompletedAPI(b.hqt)
			if done then dKilled = dKilled + 1 end
			bosses[#bosses + 1] = { hqt = b.hqt, id = b.id, name = b.n, killed = done }
		end
		res.killedTotal = res.killedTotal + dKilled
		res.bossTotal = res.bossTotal + #bosses
		res.dungeons[#res.dungeons + 1] = {
			key = dd.key, name = dd.name, killed = dKilled, total = #bosses, bosses = bosses,
		}
	end
	return res
end

function Core.getRealWeeklyQuestsStatus()
	local ur = ns.UNDERMINE_REALS
	local out = {}
	if not ns.isForever or not ur then return out end
	for _, wq in ipairs(ur.weeklyQuests or {}) do
		local st = "available"
		if isQuestCompletedAPI(wq.id) then st = "done"
		elseif isQuestOnLogAPI(wq.id) then st = "active" end
		out[#out + 1] = { id = wq.id, name = wq.n, weekly = wq.weekly == true, objs = wq.objs or {}, status = st }
	end
	return out
end

function Core.getTierSetsForClass(classFile)
	local td = ns.TIER_SETS_DATA
	if not td then return {} end
	local cf = classFile or Core.getPlayerClass() or "MAGE"
	local pool = ns.isForever and td.forever or td.era
	return (pool and pool[cf]) or {}
end

function Core.getT05ChainProgress(classFile)
	local td = ns.TIER_SETS_DATA
	local res = { done = 0, total = 0, activeStep = nil, steps = {} }
	if not td or not td.t05Chain then return res end
	local cf = classFile or Core.getPlayerClass() or "MAGE"
	local isHorde = Core.getPlayerFaction() == "Horde"
	local raw = ns.isForever and td.t05Chain.forever or td.t05Chain.era
	for _, st in ipairs(raw or {}) do
		local qid
		if st.qC then
			qid = st.qC[cf]
		elseif st.qCA or st.qCH then
			local tbl = isHorde and st.qCH or st.qCA
			qid = tbl and tbl[cf] or nil
		else
			qid = isHorde and st.qH or st.qA
		end
		local status = "locked"
		if qid and isQuestCompletedAPI(qid) then
			status = "done"
			res.done = res.done + 1
		elseif qid and isQuestOnLogAPI(qid) then
			status = "active"
			if not res.activeStep then res.activeStep = st.s end
		end
		res.steps[#res.steps + 1] = {
			step = st.s,
			name = st.n,
			qid = qid,
			status = status,
			npc = isHorde and st.nH or st.nA,
			mapID = isHorde and st.mH or st.mA,
			nx = isHorde and st.xH or st.xA,
			ny = isHorde and st.yH or st.yA,
		}
	end
	res.total = #res.steps
	-- Mark the first incomplete step as "next" so the player sees immediately where to continue
	for _, s in ipairs(res.steps) do
		if s.status == "active" then break end
		if s.status ~= "done" then
			s.status = "next"
			if not res.activeStep then res.activeStep = s.step end
			break
		end
	end
	return res
end

function Core.getT1TokenStatus(classFile)
	local td = ns.TIER_SETS_DATA
	local t1 = td and td.t1Tokens
	if not ns.isForever or not t1 then return nil end
	local cf = classFile or Core.getPlayerClass() or "MAGE"
	local grp = (t1.classGroup and t1.classGroup[cf]) or "WARDEN"
	local slots = {}
	for _, sl in ipairs(t1.slots or {}) do
		local g = sl[grp]
		if g then
			slots[#slots + 1] = {
				slot = sl.sl,
				boss = sl.boss,
				dungeonKey = sl.dk,
				dungeonName = sl.dn,
				questId = g.q,
				questName = g.qName,
				tokenId = g.tok,
				tokenName = g.tokName,
				ownedTokens = Core.getOwnedItemCount(g.tok),
				done = isQuestCompletedAPI(g.q),
				active = isQuestOnLogAPI(g.q),
			}
		end
	end
	return {
		npcId = t1.npcId, name = t1.name, mapID = t1.mapID, nx = t1.nx, ny = t1.ny,
		group = grp, classFile = cf, slots = slots,
	}
end

-- Per-character Item Wishlist / Favourites
function Core.isItemFav(itemID)
	local id = tonumber(itemID)
	local map = ns.charDb and ns.charDb.itemFavs
	return (id and type(map) == "table" and map[id] ~= nil) and true or false
end

function Core.toggleItemFav(info)
	if not ns.charDb then return false end
	if type(ns.charDb.itemFavs) ~= "table" then ns.charDb.itemFavs = {} end
	local id = tonumber(type(info) == "table" and (info.itemID or info.id) or info)
	if not id or id <= 0 then return false end
	local map = ns.charDb.itemFavs
	if map[id] then
		local nm = map[id].n or ("Item #" .. tostring(id))
		map[id] = nil
		Core.print(string.format(L("Favori eşyalardan çıkarıldı: [%s]", "Removed from favourite items: [%s]"), nm))
		if ns.UI and ns.UI.isGuideShown and ns.UI.isGuideShown() then ns.UI.updateDungeonGuide() end
		return false
	end
	local disp = Core.getItemDisplayInfo(id, type(info) == "table" and (info.name or info.n) or nil, type(info) == "table" and (info.quality or info.q) or nil)
	map[id] = {
		id = id,
		n = (disp and disp.name) or (type(info) == "table" and (info.name or info.n)) or ("Item #" .. tostring(id)),
		q = (disp and disp.quality) or (type(info) == "table" and (info.quality or info.q)) or 3,
		sl = type(info) == "table" and (info.slot or info.sl) or "",
		src = type(info) == "table" and (info.sourceText or info.src or info.boss or info.bossName) or "",
		dk = type(info) == "table" and (info.dungeonKey or info.dk) or "",
		cost = type(info) == "table" and tonumber(info.cost) or nil,
		addedAt = (time and time()) or 0,
	}
	Core.print(string.format(L("Favori eşyalara eklendi ★: [%s]", "Added to favourite items ★: [%s]"), map[id].n))
	if ns.UI and ns.UI.isGuideShown and ns.UI.isGuideShown() then ns.UI.updateDungeonGuide() end
	return true
end

function Core.getItemFavsSorted()
	local map = ns.charDb and ns.charDb.itemFavs
	local out = {}
	if type(map) ~= "table" then return out end
	for _, rec in pairs(map) do
		if type(rec) == "table" and rec.id then out[#out + 1] = rec end
	end
	table.sort(out, function(a, b)
		local at, bt = tonumber(a.addedAt) or 0, tonumber(b.addedAt) or 0
		if at ~= bt then return at > bt end
		return (a.id or 0) < (b.id or 0)
	end)
	return out
end

-- ---------------------------------------------------------------------------------------------
-- Settings Helpers, Slash Commands, Public API & Event Frame

function Core.setLanguage(lang, silent)
	local target = (lang == "tr") and "tr" or "en"
	ns.lang = target
	if ns.db then ns.db.lang = target end
	for k in pairs(PerfCache.dungeonLoot) do PerfCache.dungeonLoot[k] = nil end
	if not silent then
		Core.print(target == "tr" and "Dil: Türkçe" or "Language: English")
	end
	if ns.UI and ns.UI.refreshAll then ns.UI.refreshAll() end
end

function Core.setRealLetters(on, silent)
	ns.realLetters = on == true
	if ns.db then ns.db.realLetters = ns.realLetters end
	if not silent then
		Core.print(ns.realLetters
			and L("Gerçek Türkçe harfler (ş ğ ı): AÇIK", "Real Turkish letters: ON")
			or L("Uyumlu Türkçe harfler (s g i): AÇIK", "Compatible Turkish letters (s g i): ON"))
	end
	if ns.UI and ns.UI.refreshAll then ns.UI.refreshAll() end
end

function Core.setMinimapButton(show)
	if not ns.db then return end
	ns.db.showMinimapButton = show == true
	if ns.UI and ns.UI.updateMinimapButton then ns.UI.updateMinimapButton() end
	if not show then
		Core.print(L("Harita düğmesi gizlendi. Geri getirmek için: /dbf icon", "Minimap button hidden. To restore it: /dbf icon"))
	else
		Core.print(L("Harita düğmesi açıldı.", "Minimap button shown."))
	end
end

local function handleSlash(rawMsg)
	local msg = type(rawMsg) == "string" and rawMsg:match("^%s*(.-)%s*$") or ""
	local cmd, rest = msg:match("^(%S+)%s*(.*)$")
	cmd = cmd and cmd:lower() or ""
	rest = rest or ""

	if cmd == "" then
		if ns.UI and ns.UI.toggleDungeonGuide then ns.UI.toggleDungeonGuide() end
	elseif cmd == "track" or cmd == "takip" then
		local arg = rest:lower():match("^%s*(.-)%s*$") or ""
		if arg == "clear" or arg == "off" or arg == "kapat" then
			if ns.UI and ns.UI.trackDungeon then ns.UI.trackDungeon(nil) end
		elseif arg ~= "" then
			local key = Core.findDungeonByQuery(arg)
			if key and ns.UI and ns.UI.trackDungeon then
				ns.UI.trackDungeon(key)
			else
				Core.print(L("Eşleşen zindan bulunamadı: ", "No matching dungeon found: ") .. arg)
			end
		elseif ns.UI and ns.UI.toggleTracker then
			ns.UI.toggleTracker()
		end
	elseif cmd == "run" or cmd == "tur" or cmd == "sayac" then
		local arg = rest:lower():match("^%s*(.-)%s*$") or ""
		if arg == "reset" or arg == "sifirla" or arg == "yeni" then
			if ns.RunTracker and ns.RunTracker.resetActiveRun then ns.RunTracker.resetActiveRun() end
		elseif arg == "auto" then
			if ns.db then
				ns.db.runHudAutoOpen = not (ns.db.runHudAutoOpen ~= false)
				Core.print(ns.db.runHudAutoOpen
					and L("Zindana girince Tur Sayacı otomatik açılacak.", "Dungeon Run HUD will auto-open on dungeon entry.")
					or L("Zindana girince Tur Sayacı otomatik açılmayacak (/dbf run ile açabilirsin).", "Dungeon Run HUD auto-open disabled (use /dbf run to open)."))
			end
		elseif ns.RunUI and ns.RunUI.toggleRunHud then
			ns.RunUI.toggleRunHud()
		end
	elseif cmd == "ninja" or cmd == "blacklist" or cmd == "karaliste" or cmd == "gecmis" or cmd == "history" then
		if ns.UI and ns.UI.openDungeonGuideView then
			ns.UI.openDungeonGuideView((cmd == "gecmis" or cmd == "history") and "runs" or "ninja")
		elseif ns.UI and ns.UI.openDungeonGuide then
			ns.UI.openDungeonGuide()
		end
	elseif cmd == "reals" or cmd == "real" or cmd == "undermine" then
		local arg = rest:lower():match("^%s*(.-)%s*$") or ""
		if not ns.isForever then
			Core.print(L("Tarnished Undermine Real yalnızca WoW Forever istemcisinde bulunur.",
				"Tarnished Undermine Real is only available on WoW Forever."))
		elseif ns.EndgameUI and ns.EndgameUI.openReals then
			ns.EndgameUI.openReals(arg == "track" or arg == "takip")
		elseif ns.UI and ns.UI.openDungeonGuideView then
			ns.UI.openDungeonGuideView("reals")
		end
	elseif cmd == "tiers" or cmd == "tier" or cmd == "sets" or cmd == "set" then
		local arg = rest:lower():match("^%s*(.-)%s*$") or ""
		if ns.EndgameUI and ns.EndgameUI.openTiers then
			ns.EndgameUI.openTiers(arg == "chain" or arg == "zincir", arg == "token" or arg == "tokens")
		elseif ns.UI and ns.UI.openDungeonGuideView then
			ns.UI.openDungeonGuideView("tiers")
		end
	elseif cmd == "bis" or cmd == "best" or cmd == "eniyi" then
		if ns.UI and ns.UI.openDungeonGuideView then ns.UI.openDungeonGuideView("bis") end
	elseif cmd == "hr" or cmd == "reserve" or cmd == "rezerve" or cmd == "rez" then
		local arg = rest:lower():match("^%s*(.-)%s*$") or ""
		local rt = ns.RunTracker
		if arg == "ask" or arg == "sor" or arg == "lider" then
			if rt and rt.askLeaderForReserve then rt.askLeaderForReserve() end
		elseif arg == "party" or arg == "raid" or arg == "duyur" or arg == "genel" then
			if rt and rt.announceReserveToParty then rt.announceReserveToParty() end
		elseif arg == "rules" or arg == "kural" then
			if rt then
				local st = rt.getGroupReserveStatus and rt.getGroupReserveStatus()
				if st and st.isLeader then
					rt.announceLootRules(true)
				else
					rt.askLootRulesInGroup(rt.getActiveReserveCount and rt.getActiveReserveCount() > 0)
				end
			end
		elseif arg == "clear" or arg == "temizle" then
			if rt and rt.clearReserves then rt.clearReserves() end
		elseif arg == "auto" or arg:match("^auto%s+") then
			local sub = arg:match("^auto%s+(%S+)") or "leader"
			if ns.db then
				if sub == "party" or sub == "raid" or sub == "genel" then
					ns.db.reserveAutoPartyAnnounce = not (ns.db.reserveAutoPartyAnnounce == true)
					Core.print(ns.db.reserveAutoPartyAnnounce
						and L("Liderken yeni katılanda Parti/Raid duyurusu AÇILDI.", "Auto Party/Raid announcement on joiner ENABLED.")
						or L("Liderken yeni katılanda Parti/Raid duyurusu KAPATILDI.", "Auto Party/Raid announcement on joiner DISABLED."))
				elseif sub == "member" or sub == "uye" or sub == "lider" then
					ns.db.reserveAutoMemberWhisper = not (ns.db.reserveAutoMemberWhisper == true)
					Core.print(ns.db.reserveAutoMemberWhisper
						and L("Gruba girince lidere otomatik fısıltı AÇILDI.", "Auto-whisper leader on group join ENABLED.")
						or L("Gruba girince lidere otomatik fısıltı KAPATILDI.", "Auto-whisper leader on group join DISABLED."))
				elseif sub == "rules" or sub == "kural" then
					ns.db.reserveAutoAskRules = not (ns.db.reserveAutoAskRules == true)
					Core.print(ns.db.reserveAutoAskRules
						and L("Gruba girince ganimet kuralı otomatik sorma AÇILDI.", "Auto-ask loot rules on group join ENABLED.")
						or L("Gruba girince ganimet kuralı otomatik sorma KAPATILDI.", "Auto-ask loot rules on group join DISABLED."))
				elseif sub == "lfg" or sub == "zindan" or sub == "dungeon" then
					ns.db.reserveAutoDungeonLfgOnly = not (ns.db.reserveAutoDungeonLfgOnly ~= false)
					Core.print(ns.db.reserveAutoDungeonLfgOnly
						and L("Otomatik fısıltı sadece Zindan veya LFG açıkken çalışacak (Şehir/Portal güvenli).",
							"Auto-whisper restricted to Dungeon or Group Finder (LFG) only (Safe in cities/portals).")
						or L("Otomatik fısıltı şehir/açık dünyada da aktif (Portal/Summon koruması sürer).",
							"Auto-whisper allowed in cities/open world too (Portal/Summon guard remains active)."))
				else
					ns.db.reserveAutoLeaderWhisper = not (ns.db.reserveAutoLeaderWhisper == true)
					Core.print(ns.db.reserveAutoLeaderWhisper
						and L("Liderken yeni katılanlara otomatik fısıltı AÇILDI.", "Auto-whisper joiners as leader ENABLED.")
						or L("Liderken yeni katılanlara otomatik fısıltı KAPATILDI.", "Auto-whisper joiners as leader DISABLED."))
				end
				if ns.UI and ns.UI.isGuideShown and ns.UI.isGuideShown() then ns.UI.updateDungeonGuide() end
			end
		elseif ns.UI and ns.UI.openDungeonGuideView then
			ns.UI.openDungeonGuideView("reserve")
		end
	elseif cmd == "rules" or cmd == "kural" or cmd == "kurallar" then
		local arg = rest:lower():match("^%s*(.-)%s*$") or ""
		local rt = ns.RunTracker
		if arg == "ms" or arg == "msos" or arg == "ms>os" then
			if ns.db then ns.db.lootRuleSpec = "ms_os" end
			Core.print(L("Ganimet kuralı: MS > OS (Main Spec > Off Spec).", "Loot rule set: MS > OS (Main Spec > Off Spec)."))
			if ns.UI and ns.UI.isGuideShown and ns.UI.isGuideShown() then ns.UI.updateDungeonGuide() end
		elseif arg == "msonly" or arg == "sadece" then
			if ns.db then ns.db.lootRuleSpec = "ms_only" end
			Core.print(L("Ganimet kuralı: Sadece Main Spec Need (OS = Greed).", "Loot rule set: Main Spec Need ONLY (OS = Greed)."))
			if ns.UI and ns.UI.isGuideShown and ns.UI.isGuideShown() then ns.UI.updateDungeonGuide() end
		elseif arg == "os" or arg == "ms+os" or arg == "both" then
			if ns.db then ns.db.lootRuleSpec = "ms_os_need" end
			Core.print(L("Ganimet kuralı: MS + OS Need serbest.", "Loot rule set: MS + OS Need allowed."))
			if ns.UI and ns.UI.isGuideShown and ns.UI.isGuideShown() then ns.UI.updateDungeonGuide() end
		elseif rt then
			local st = rt.getGroupReserveStatus and rt.getGroupReserveStatus()
			if st and st.isLeader then
				rt.announceLootRules(true)
			else
				rt.askLootRulesInGroup(rt.getActiveReserveCount and rt.getActiveReserveCount() > 0)
			end
		end
	elseif cmd == "icon" or cmd == "ikon" or cmd == "minimap" then
		Core.setMinimapButton(not (ns.db and ns.db.showMinimapButton ~= false))
	elseif cmd == "lang" or cmd == "dil" then
		local arg = rest:lower():match("^(%S+)") or ""
		if arg == "tr" or arg == "en" then
			Core.setLanguage(arg)
		else
			Core.setLanguage(ns.lang == "tr" and "en" or "tr")
		end
	elseif cmd == "letters" or cmd == "harf" then
		Core.setRealLetters(not ns.realLetters)
	elseif cmd == "reset" or cmd == "sifirla" then
		if ns.db then
			ns.db.dungeonGuidePoint = nil
			ns.db.dungeonTrackerPoint = nil
			ns.db.runHudPoint = nil
		end
		if ns.EditMode then ns.EditMode.reset() end
		if ns.UI and ns.UI.resetDungeonGuidePosition then ns.UI.resetDungeonGuidePosition(false) end
		if ns.UI and ns.UI.resetDungeonTrackerPosition then ns.UI.resetDungeonTrackerPosition(false) end
		if ns.RunUI and ns.RunUI.resetRunHudPosition then ns.RunUI.resetRunHudPosition(false) end
		Core.print(L("Zindan Kitabı, takipçi ve tur sayacı konumları sıfırlandı.", "Dungeon Book, tracker and run HUD positions reset."))
	elseif cmd == "log" or cmd == "hata" then
		local arg = rest:lower():match("^(%S+)") or ""
		local log = ns.db and ns.db.actionLog
		if arg == "clear" or arg == "temizle" then
			if ns.db then ns.db.actionLog = {} end
			Core.print(L("Engellenen işlem günlüğü temizlendi.", "Blocked action log cleared."))
		elseif type(log) ~= "table" or #log == 0 then
			Core.print(L("Kayıtlı engellenen Blizzard UI işlemi yok.", "No blocked Blizzard UI actions recorded."))
		else
			Core.print(string.format(L("Son %d engellenen işlem:", "Last %d blocked actions:"), #log))
			for i = 1, #log do
				local e = log[i]
				Core.print(string.format("  #%d [%s] %s (%s)", i, tostring(e.ev or "?"), tostring(e.fn or "?"), e.combat and "combat" or "ooc"))
			end
		end
	elseif cmd == "help" or cmd == "yardim" or cmd == "?" then
		Core.print(L(
			"Komutlar: /dbf (aç/kapat) | /dbf <zindan> | /dbf bis | /dbf tiers [chain|token] | /dbf reals [track] | /dbf hr [ask|party|rules|clear|auto [lfg]] | /dbf rules [ms|msonly|os] | /dbf run [reset|auto] | /dbf ninja | /dbf history | /dbf track <zindan|clear> | /dbf icon | /dbf lang tr|en | /dbf letters | /dbf log | /dbf reset",
			"Commands: /dbf (toggle) | /dbf <dungeon> | /dbf bis | /dbf tiers [chain|token] | /dbf reals [track] | /dbf hr [ask|party|rules|clear|auto [lfg]] | /dbf rules [ms|msonly|os] | /dbf run [reset|auto] | /dbf ninja | /dbf history | /dbf track <dungeon|clear> | /dbf icon | /dbf lang tr|en | /dbf letters | /dbf log | /dbf reset"
		))
	else
		local matchKey = Core.findDungeonByQuery(msg)
		if matchKey then
			if ns.UI and ns.UI.openDungeonGuide then ns.UI.openDungeonGuide(matchKey) end
		else
			Core.print(L(
				"Eşleşen zindan bulunamadı. Komutlar için: /dbf help",
				"No matching dungeon found. For commands: /dbf help"
			))
		end
	end
end

local function safeHandleSlash(rawMsg)
	local ok, err = pcall(handleSlash, rawMsg)
	if not ok then
		Core.print("Error (/dbf): " .. tostring(err))
	end
end

local function registerSlashCommands()
	SLASH_DUNGEONBOOKFOREVER1 = "/dbf"
	SLASH_DUNGEONBOOKFOREVER2 = "/dungeonbook"
	SlashCmdList["DUNGEONBOOKFOREVER"] = safeHandleSlash

	if not SLASH_DUNGEON1 and not SlashCmdList["DUNGEON"] then
		SLASH_DUNGEONBOOKFOREVERD1 = "/dungeon"
		SlashCmdList["DUNGEONBOOKFOREVERD"] = safeHandleSlash
	end
	if not SLASH_ZINDAN1 and not SlashCmdList["ZINDAN"] then
		SLASH_DUNGEONBOOKFOREVERZ1 = "/zindan"
		SlashCmdList["DUNGEONBOOKFOREVERZ"] = safeHandleSlash
	end
end

-- Addon Compartment button handler (WoW Forever 1.60+)
function DungeonBookForever_OnAddonCompartmentClick(_, buttonName)
	if buttonName == "RightButton" then
		if ns.UI and ns.UI.toggleTracker then ns.UI.toggleTracker() end
	elseif ns.UI and ns.UI.toggleDungeonGuide then
		ns.UI.toggleDungeonGuide()
	end
end

-- Public API for companion addons (such as Navigator Forever)
DungeonBookForeverAPI = {
	version = ns.VERSION,
	open = function(keyOrQuery)
		local key = nil
		if type(keyOrQuery) == "string" and keyOrQuery ~= "" then
			key = Core.findDungeonByQuery(keyOrQuery) or keyOrQuery
		end
		if ns.UI and ns.UI.openDungeonGuide then
			ns.UI.openDungeonGuide(key)
			return true
		end
		return false
	end,
	toggle = function(dungeonKey)
		local key = nil
		if type(dungeonKey) == "string" and dungeonKey ~= "" then
			key = Core.findDungeonByQuery(dungeonKey) or dungeonKey
		end
		if ns.UI and ns.UI.toggleDungeonGuide then
			ns.UI.toggleDungeonGuide(key)
			return true
		end
		return false
	end,
	isShown = function()
		return ns.UI ~= nil and ns.UI.isGuideShown ~= nil and ns.UI.isGuideShown() == true
	end,
	getSelectedDungeon = function()
		return ns.UI and ns.UI.getSelectedDungeon and ns.UI.getSelectedDungeon() or nil
	end,
	openTracker = function(dungeonKey)
		if ns.UI and ns.UI.trackDungeon then
			local key = type(dungeonKey) == "string" and (Core.findDungeonByQuery(dungeonKey) or dungeonKey) or nil
			ns.UI.trackDungeon(key)
			return true
		end
		return false
	end,
	setLanguage = function(lang)
		Core.setLanguage(lang, true)
	end,
	setRealLetters = function(on)
		Core.setRealLetters(on, true)
	end,
	toggleRunHud = function()
		if ns.RunUI and ns.RunUI.toggleRunHud then
			ns.RunUI.toggleRunHud()
			return true
		end
		return false
	end,
	getActiveRun = function()
		return ns.RunTracker and ns.RunTracker.getActiveRun and ns.RunTracker.getActiveRun() or nil
	end,
	-- The loot of a boss clicked on a dungeon's map, in a small window beside the mark. instanceID: the 8th return of
	-- GetInstanceInfo(); bosses: { { encounterId, npcId, name }, ... }, all that stand in that place; anchor: the mark.
	-- The same bosses again close it. False when the Book has no loot for any of them.
	showBossLoot = function(instanceID, bosses, anchor)
		return ns.RunUI ~= nil and ns.RunUI.showBossLoot(instanceID, bosses, anchor)
	end,
	hideBossLoot = function()
		if ns.RunUI then ns.RunUI.hideBossLoot() end
	end,
}

-- ---------------------------------------------------------------------------------------------
-- Event Frame (single frame, coalesced Quest Log & Item Info handlers)

local eventFrame = CreateFrame("Frame")
local handlers = {}

local function on(event, fn)
	handlers[event] = fn
	local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
	if not ok then handlers[event] = nil end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	local fn = handlers[event]
	if not fn then return end
	local ok, err = pcall(fn, ...)
	if not ok then
		Core.print("Error (" .. tostring(event) .. "): " .. tostring(err))
	end
end)

-- Refresh Dungeon Book & Tracker automatically when Questie finishes its async startup coroutine
local function onQuestieReady()
	PerfCache.questiePollActive = false
	Core.clearQuestCache(true)
	if ns.UI and ns.UI.queueDungeonTracker then ns.UI.queueDungeonTracker() end
end

local function pollQuestieReady()
	if not PerfCache.questiePollActive then return end
	if Core.hasQuestie() then
		onQuestieReady()
		return
	end
	PerfCache.questiePollTries = (PerfCache.questiePollTries or 0) + 1
	if PerfCache.questiePollTries >= 20 or not (QuestieLoader and C_Timer and C_Timer.After) then
		PerfCache.questiePollActive = false
		return
	end
	C_Timer.After(1.5, pollQuestieReady)
end

local function watchQuestieStartup()
	if Core.hasQuestie() then return end
	local q = _G and _G.Questie
	if not PerfCache.questieReadyHooked and type(q) == "table" and type(q.API) == "table"
		and type(q.API.RegisterOnReady) == "function" then
		PerfCache.questieReadyHooked = true
		pcall(q.API.RegisterOnReady, onQuestieReady)
	end
	if QuestieLoader and not PerfCache.questiePollActive and C_Timer and C_Timer.After then
		PerfCache.questiePollActive = true
		PerfCache.questiePollTries = 0
		C_Timer.After(1.5, pollQuestieReady)
	end
end

on("PLAYER_LOGIN", function()
	local freshInstall = type(DungeonBookForeverDB) ~= "table" or next(DungeonBookForeverDB) == nil
	if type(DungeonBookForeverDB) ~= "table" then DungeonBookForeverDB = {} end
	copyDefaults(DungeonBookForeverDB, ns.DEFAULTS)
	if type(DungeonBookForeverCharDB) ~= "table" then DungeonBookForeverCharDB = {} end
	copyDefaults(DungeonBookForeverCharDB, ns.CHAR_DEFAULTS)

	-- Inherit Navigator Forever's language / letter preference on first install when both are installed
	if freshInstall then
		local nav = Core.getNavAPI()
		if nav then
			if type(nav.getLang) == "function" then
				local okL, nl = pcall(nav.getLang)
				if okL and (nl == "tr" or nl == "en") then DungeonBookForeverDB.lang = nl end
			end
			if type(nav.isRealLetters) == "function" then
				local okR, nr = pcall(nav.isRealLetters)
				if okR and type(nr) == "boolean" then DungeonBookForeverDB.realLetters = nr end
			end
		end
	end

	ns.db = DungeonBookForeverDB
	ns.charDb = DungeonBookForeverCharDB
	ns.lang = ns.db.lang or ns.DEFAULTS.lang
	ns.realLetters = ns.db.realLetters == true

	registerSlashCommands()
	if ns.RunTracker and ns.RunTracker.init then ns.RunTracker.init() end
	if ns.UI and ns.UI.init then ns.UI.init() end
	if ns.RunUI and ns.RunUI.init then ns.RunUI.init() end
	if ns.EditMode then ns.EditMode.init() end
	watchQuestieStartup()
	if freshInstall and ns.lang ~= "tr" then
		Core.print("Type /dbf to open the Dungeon Book. Türkçe arayüz için: /dbf lang tr")
	end
end)

on("PLAYER_ENTERING_WORLD", function()
	Core.clearQuestCache()
	watchQuestieStartup()
	if ns.UI and ns.UI.queueDungeonTracker then ns.UI.queueDungeonTracker() end
end)

on("ZONE_CHANGED_NEW_AREA", function()
	if ns.UI and ns.UI.queueDungeonTracker then ns.UI.queueDungeonTracker() end
end)

local function computeQuestLogSignatures()
	local ids, full = {}, {}
	if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
		local okN, n = pcall(C_QuestLog.GetNumQuestLogEntries)
		if okN and type(n) == "number" and not ns.isSecret(n) then
			for i = 1, n do
				local okI, info = pcall(C_QuestLog.GetInfo, i)
				if okI and type(info) == "table" and not info.isHeader and type(info.questID) == "number" and info.questID > 0 then
					local qid = info.questID
					ids[#ids + 1] = tostring(qid)
					full[#full + 1] = tostring(qid) .. (Core.isQuestComplete(qid) and "!" or "")
				end
			end
			return table.concat(ids, ","), table.concat(full, ",")
		end
	end
	if GetNumQuestLogEntries and GetQuestLogTitle then
		local okN, n = pcall(GetNumQuestLogEntries)
		if okN and type(n) == "number" and not ns.isSecret(n) then
			for i = 1, n do
				local okT, _, _, _, isHeader, _, isComplete, _, qid = pcall(GetQuestLogTitle, i)
				if okT and not isHeader and type(qid) == "number" and qid > 0 then
					ids[#ids + 1] = tostring(qid)
					full[#full + 1] = tostring(qid) .. ((isComplete == 1) and "!" or "")
				end
			end
			return table.concat(ids, ","), table.concat(full, ",")
		end
	end
	return nil, nil
end

local function onQuestChanged()
	PerfCache.logSig = nil
	PerfCache.logIdsSig = nil
	Core.clearQuestCache()
	if ns.UI and ns.UI.queueDungeonTracker then ns.UI.queueDungeonTracker() end
end

local function onQuestLogUpdate()
	local idsSig, fullSig = computeQuestLogSignatures()
	if idsSig ~= nil then
		if PerfCache.logSig ~= nil and fullSig == PerfCache.logSig then
			if ns.UI and ns.UI.queueDungeonTracker then ns.UI.queueDungeonTracker() end
			return
		end
		PerfCache.logIdsSig = idsSig
		PerfCache.logSig = fullSig
	end
	Core.clearQuestCache()
	if ns.UI and ns.UI.queueDungeonTracker then ns.UI.queueDungeonTracker() end
end

on("QUEST_TURNED_IN", onQuestChanged)
on("QUEST_ACCEPTED", onQuestChanged)
on("QUEST_REMOVED", onQuestChanged)
on("PLAYER_LEVEL_UP", onQuestChanged)
on("CURRENCY_DISPLAY_UPDATE", function()
	if ns.UI and ns.UI.isGuideShown and ns.UI.isGuideShown() then
		ns.UI.updateDungeonGuide()
	end
end)

local logUpdatePending = false
on("QUEST_LOG_UPDATE", function()
	if not (C_Timer and C_Timer.After) then return onQuestLogUpdate() end
	if logUpdatePending then return end
	logUpdatePending = true
	C_Timer.After(0, function()
		logUpdatePending = false
		onQuestLogUpdate()
	end)
end)

on("GET_ITEM_INFO_RECEIVED", function(itemID, success)
	if success == false or not PerfCache.requestedItems[itemID] then return end
	local bookVis = ns.UI and ns.UI.isDungeonLootVisible and ns.UI.isDungeonLootVisible()
	local runVis = ns.RunUI and ns.RunUI.isBossLootVisible and ns.RunUI.isBossLootVisible()
	if not (bookVis or runVis) then return end
	if PerfCache.itemRefreshPending then return end
	if not (C_Timer and C_Timer.After) then
		if bookVis and ns.UI.onItemInfoReceived then ns.UI.onItemInfoReceived() end
		if runVis and ns.RunUI.onItemInfoReceived then ns.RunUI.onItemInfoReceived() end
		return
	end
	PerfCache.itemRefreshPending = true
	C_Timer.After(0.15, function()
		PerfCache.itemRefreshPending = false
		if ns.UI and ns.UI.onItemInfoReceived then pcall(ns.UI.onItemInfoReceived) end
		if ns.RunUI and ns.RunUI.onItemInfoReceived then pcall(ns.RunUI.onItemInfoReceived) end
	end)
end)

-- Diagnostic recorder for any Blizzard UI blocked/forbidden action attributed to this addon (/dbf log)
local lastBlockNotice = 0
local function onBlockedAction(evName, addonName, funcName)
	if addonName ~= ADDON then return end
	local inCombat = (InCombatLockdown and InCombatLockdown()) == true
	if ns.db then
		if type(ns.db.actionLog) ~= "table" then ns.db.actionLog = {} end
		table.insert(ns.db.actionLog, 1, {
			t = time and time() or 0,
			ev = evName,
			fn = tostring(funcName or "?"),
			combat = inCombat,
		})
		while #ns.db.actionLog > 10 do table.remove(ns.db.actionLog) end
	end
	local now = (GetTime and GetTime()) or 0
	if now - lastBlockNotice >= 30 then
		lastBlockNotice = now
		Core.print(string.format("[%s] %s (%s) — /dbf log", evName, tostring(funcName or "?"), inCombat and "combat" or "ooc"))
	end
end

on("ADDON_ACTION_BLOCKED", function(addonName, funcName) onBlockedAction("ADDON_ACTION_BLOCKED", addonName, funcName) end)
on("ADDON_ACTION_FORBIDDEN", function(addonName, funcName) onBlockedAction("ADDON_ACTION_FORBIDDEN", addonName, funcName) end)
