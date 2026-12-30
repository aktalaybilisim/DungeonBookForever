local ADDON, ns = ...

local RT = {}
ns.RunTracker = RT

local Core = ns.Core
local Util = ns.Util
local L, T = ns.L, ns.T

local floor, max, min = math.floor, math.max, math.min

local P = {
	inDungeon = false,
	rosterCache = {},       -- [normName] = { name, fullName, guid, classFile, unit }
	rosterByGuid = {},      -- [guid] = same record
	warnedBlacklist = {},   -- [normName] = true (once per session/group)
	activeRollIds = {},     -- [rollID] = rollEntry
	patternsBuilt = false,
	lootPatterns = {},
	moneyPatterns = {},
	coinPatterns = {},
	ticker = nil,
	uiPending = false,
	resetHooked = false,
	tipHooked = false,
	combatRegistered = false,
	cleuRegistered = false,
	scanTip = nil,
	classScanCache = {},    -- [itemID] = { [CLASSFILE] = true } or false
	nextRollSeq = 1,
	rosterSnapshotted = false,
	wasInGroup = false,
	pendingAutoAsk = false,
	leaderRec = nil,
	playerIsLeader = false,
	knownMembers = {},
	notifiedMembers = {},
	askedLeaders = {},
	whisperedTargets = {},
	whisperQueue = {},
	whisperTimerActive = false,
	lastWhisperSentAt = 0,
	lastPartyAnnounceAt = 0,
	partyAnnouncePending = false,
	askedRulesInGroup = false,
	hintedLeaderNorm = nil,
	hrTold = {}, -- who was told about which reserved item in this group: ["*"] = everyone, else a player's key
	snapshotPending = false,
	staleEraRolls = {},
	lastServiceCastAt = 0,
}

-- Mage city portals & Warlock Ritual of Summoning: casting any of these outside a dungeon
-- activates a 3-minute service cooldown so ANY portal/summon addon or manual seller never auto-whispers HR.
local PORTAL_SUMMON_SPELLS = {
	[698]   = "Summon", -- Ritual of Summoning (Warlock)
	[10059] = "Portal", -- Portal: Stormwind
	[11416] = "Portal", -- Portal: Ironforge
	[11417] = "Portal", -- Portal: Orgrimmar
	[11418] = "Portal", -- Portal: Undercity
	[11419] = "Portal", -- Portal: Darnassus
	[11420] = "Portal", -- Portal: Thunder Bluff
	[32266] = "Portal", -- Portal: Exodar
	[32267] = "Portal", -- Portal: Silvermoon
	[33691] = "Portal", -- Portal: Shattrath (Alliance)
	[35717] = "Portal", -- Portal: Shattrath (Horde)
	[49360] = "Portal", -- Portal: Theramore
	[49361] = "Portal", -- Portal: Stonard
	[53142] = "Portal", -- Portal: Dalaran
}
local SERVICE_CAST_COOLDOWN = 180

-- ---------------------------------------------------------------------------------------------
-- Safe API Wrappers (WoW Forever 1.60.1 & Classic Era 1.15.9)

local function nowEpoch()
	return (time and time()) or 0
end

local function nowMono()
	return (GetTime and GetTime()) or 0
end

local function hasSecret(...)
	if type(issecretvalue) ~= "function" then return false end
	for i = 1, select("#", ...) do
		if issecretvalue(select(i, ...)) then return true end
	end
	return false
end

local function safeItemInfo(linkOrId)
	local fn = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
	if type(fn) ~= "function" then return nil end
	local ok, name, link, q, ilvl, reqLvl, iType, iSubType, stack, eqLoc, icon, sellPrice, classID, subClassID, bindType = pcall(fn, linkOrId)
	if not ok or not name or ns.isSecret(name) then return nil end
	return {
		name = name, link = link, quality = q or 1, ilvl = ilvl or 0, reqLvl = reqLvl or 0,
		itemType = iType, itemSubType = iSubType, equipLoc = eqLoc or "", icon = icon,
		sellPrice = tonumber(sellPrice) or 0, classID = classID, subClassID = subClassID, bindType = bindType or 0,
	}
end

local function safeItemStats(link)
	local fn = (C_Item and C_Item.GetItemStats) or _G.GetItemStats
	if type(fn) ~= "function" or type(link) ~= "string" then return nil end
	local ok, st = pcall(fn, link)
	if ok and type(st) == "table" then return st end
	return nil
end

local function getItemIdFromLink(link)
	if type(link) ~= "string" then return nil end
	local id = link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

function RT.parseNpcIdFromGUID(guid)
	if type(guid) ~= "string" or ns.isSecret(guid) then return nil end
	local kind, npcId = guid:match("^(%a+)%-[^%-]+%-[^%-]+%-[^%-]+%-[^%-]+%-(%d+)%-")
	if kind == "Creature" or kind == "Vehicle" then
		return tonumber(npcId)
	end
	return nil
end

-- A unit's full name ("First Surname" on WoW Forever, "Name-Realm" for another realm on Classic Era), or nil.
local function unitFullName(unit)
	if not UnitName then return nil end
	local ok, first, second = pcall(UnitName, unit)
	if not ok or ns.isSecret(first) or type(first) ~= "string" or first == "" then return nil end
	if ns.isSecret(second) then second = nil end
	return Util.joinUnitName(first, second)
end

local function getPlayerSelfName()
	return unitFullName("player") or "Player"
end

local function getPlayerSelfClass()
	if not UnitClass then return nil end
	local ok, _, cls = pcall(UnitClass, "player")
	if ok and type(cls) == "string" and not ns.isSecret(cls) then return cls end
	return nil
end

local function getPlayerSelfGUID()
	if not UnitGUID then return nil end
	local ok, g = pcall(UnitGUID, "player")
	if ok and type(g) == "string" and not ns.isSecret(g) then return g end
	return nil
end

local function formatDateStamp()
	if type(date) == "function" then
		local ok, s = pcall(date, "%Y-%m-%d %H:%M")
		if ok and type(s) == "string" then return s end
	end
	return tostring(nowEpoch())
end

-- ---------------------------------------------------------------------------------------------
-- Localized Class Name -> Class File Lookup (for tooltip "Classes: Warrior, Paladin" parsing)

local CLASS_NAME_TO_FILE = {
	warrior = "WARRIOR", paladin = "PALADIN", hunter = "HUNTER", rogue = "ROGUE",
	priest = "PRIEST", shaman = "SHAMAN", mage = "MAGE", warlock = "WARLOCK", druid = "DRUID",
}

local function populateLocalizedClassNames()
	for _, tbl in ipairs({ _G.LOCALIZED_CLASS_NAMES_MALE, _G.LOCALIZED_CLASS_NAMES_FEMALE }) do
		if type(tbl) == "table" then
			for file, locName in pairs(tbl) do
				if type(file) == "string" and type(locName) == "string" and locName ~= "" then
					CLASS_NAME_TO_FILE[locName:lower()] = file
				end
			end
		end
	end
end

local function scanAllowedClassesFromTooltip(itemLink, itemID)
	if itemID and P.classScanCache[itemID] ~= nil then
		return P.classScanCache[itemID] or nil
	end
	if type(itemLink) ~= "string" then return nil end
	local classesPrefix = type(_G.ITEM_CLASSES_ALLOWED) == "string"
		and (_G.ITEM_CLASSES_ALLOWED:gsub("%%s", ""):match("^%s*(.-)%s*$"))
		or "Classes:"
	local found = nil

	if C_TooltipInfo and type(C_TooltipInfo.GetHyperlink) == "function" then
		local ok, data = pcall(C_TooltipInfo.GetHyperlink, itemLink)
		if ok and type(data) == "table" and type(data.lines) == "table" then
			if #data.lines < 2 then return nil end -- not loaded yet: ask again next time
			for _, ln in ipairs(data.lines) do
				local txt = type(ln) == "table" and ln.leftText or nil
				if type(txt) == "string" and not ns.isSecret(txt) and txt:find(classesPrefix, 1, true) then
					local rest = txt:sub(select(2, txt:find(classesPrefix, 1, true)) + 1)
					for part in rest:gmatch("[^,]+") do
						local cls = CLASS_NAME_TO_FILE[(part:match("^%s*(.-)%s*$") or ""):lower()]
						if cls then
							found = found or {}
							found[cls] = true
						end
					end
					break
				end
			end
		end
	elseif CreateFrame and UIParent then
		if not P.scanTip then
			local ok, tip = pcall(CreateFrame, "GameTooltip", "DungeonBookForeverScanTooltip", UIParent, "GameTooltipTemplate")
			if ok and tip then
				tip:SetOwner(UIParent, "ANCHOR_NONE")
				P.scanTip = tip
			end
		end
		local tip = P.scanTip
		if tip and tip.SetHyperlink and tip.NumLines then
			tip:ClearLines()
			local okS = pcall(tip.SetHyperlink, tip, itemLink)
			if okS then
				local n = tip:NumLines() or 0
				if n < 2 then return nil end
				for i = 1, n do
					local fs = _G["DungeonBookForeverScanTooltipTextLeft" .. tostring(i)]
					local txt = fs and fs.GetText and fs:GetText()
					if type(txt) == "string" and txt:find(classesPrefix, 1, true) then
						local rest = txt:sub(select(2, txt:find(classesPrefix, 1, true)) + 1)
						for part in rest:gmatch("[^,]+") do
							local cls = CLASS_NAME_TO_FILE[(part:match("^%s*(.-)%s*$") or ""):lower()]
							if cls then
								found = found or {}
								found[cls] = true
							end
						end
						break
					end
				end
			end
		end
	end

	if itemID then P.classScanCache[itemID] = found or false end
	return found
end

-- ---------------------------------------------------------------------------------------------
-- Roster Cache, Group Leader Detection & Blacklist Lookup

local function isUnitGroupLeader(unit, isSelf)
	if type(UnitIsGroupLeader) == "function" then
		local ok, res = pcall(UnitIsGroupLeader, unit)
		if ok and not ns.isSecret(res) then return res == true end
	end
	if isSelf and type(IsPartyLeader) == "function" then
		local ok, res = pcall(IsPartyLeader)
		if ok and not ns.isSecret(res) then return res == true end
	end
	return false
end

local function isUnknownUnitName(nm)
	if type(nm) ~= "string" or nm == "" then return true end
	if nm == "Unknown" then return true end
	if type(_G.UNKNOWNOBJECT) == "string" and nm == _G.UNKNOWNOBJECT then return true end
	return false
end

local onRosterUpdatedForReserve -- defined below in Item Reserve section

function RT.refreshRoster(isInit)
	local cache, byGuid = {}, {}
	local selfNorm = Util.normalizePlayerName(getPlayerSelfName())
	local leaderRec = nil
	local playerIsLeader = false
	local currentOthers = {}
	local hasOthers = false
	local selfGuid = getPlayerSelfGUID()
	local sharedFirst = {}

	local function addUnit(unit)
		if not (UnitExists and UnitExists(unit)) then return end
		local nm = unitFullName(unit)
		if isUnknownUnitName(nm) then return end
		local norm = Util.normalizePlayerName(nm)
		if norm == "" then return end
		local cls = nil
		if UnitClass then
			local okC, _, c = pcall(UnitClass, unit)
			if okC and type(c) == "string" and not ns.isSecret(c) then cls = c end
		end
		local guid = UnitGUID and UnitGUID(unit)
		if ns.isSecret(guid) then guid = nil end
		local isSelf = (unit == "player") or (norm == selfNorm) or (guid ~= nil and guid == selfGuid)
		local isLdr = isUnitGroupLeader(unit, isSelf)
		local rec = {
			name = nm, fullName = nm, normName = norm, guid = guid,
			classFile = cls, unit = unit, isSelf = isSelf, isLeader = isLdr,
		}
		if isLdr then
			leaderRec = rec
			if isSelf then playerIsLeader = true end
		end
		cache[norm] = rec
		-- WoW Forever: the first name alone also finds the player, unless two in the group share it
		local firstWord = norm:match("^(%S+)")
		if firstWord and firstWord ~= norm then
			local other = cache[firstWord]
			if sharedFirst[firstWord] or (other and other.normName ~= norm) then
				sharedFirst[firstWord] = true
				if other and other.normName ~= firstWord then cache[firstWord] = nil end
			else
				cache[firstWord] = rec
			end
		end
		if guid then byGuid[guid] = rec end
		if not isSelf then
			currentOthers[norm] = rec
			hasOthers = true
		end
	end

	addUnit("player")
	local inRaid = IsInRaid and IsInRaid()
	local n = GetNumGroupMembers and GetNumGroupMembers() or 0
	if inRaid then
		for i = 1, n do addUnit("raid" .. tostring(i)) end
	elseif n > 0 then
		for i = 1, n - 1 do addUnit("party" .. tostring(i)) end
	end

	P.rosterCache = cache
	P.rosterByGuid = byGuid
	P.leaderRec = hasOthers and leaderRec or nil
	P.playerIsLeader = hasOthers and playerIsLeader or false
	RT.checkGroupForBlacklisted()
	if onRosterUpdatedForReserve then
		local count = 0
		for _ in pairs(currentOthers) do count = count + 1 end
		-- Names can be missing for a moment after login: until all are there, nobody counts as a new member
		local snapshot = isInit == true or P.snapshotPending
		P.snapshotPending = snapshot and n > 0 and count < n - 1
		onRosterUpdatedForReserve(snapshot, hasOthers, currentOthers, n > 0)
	end
end

function RT.lookupRoster(name, guid)
	if guid and P.rosterByGuid[guid] then return P.rosterByGuid[guid] end
	if type(name) ~= "string" or name == "" then return nil end
	local norm = Util.normalizePlayerName(name)
	if P.rosterCache[norm] then return P.rosterCache[norm] end
	-- "First Surname" while the group list still has only "First"
	local firstWord = norm:match("^(%S+)")
	local rec = firstWord and P.rosterCache[firstWord]
	if rec and rec.normName == firstWord then return rec end
	return nil
end

function RT.isBlacklisted(name, guid)
	local bl = ns.db and ns.db.ninjaList
	if type(bl) ~= "table" then return nil end
	local hasGuid = type(guid) == "string" and guid ~= ""
	if hasGuid then
		for k, entry in pairs(bl) do
			if type(entry) == "table" and entry.guid == guid then
				return entry, k
			end
		end
	end
	if type(name) == "string" and name ~= "" then
		local key = Util.playerListKey(name)
		local entry = bl[key]
		-- Both GUIDs known and different: another player with the same name
		if type(entry) == "table" and not (hasGuid and entry.guid and entry.guid ~= guid) then return entry, key end
	end
	return nil
end

function RT.checkGroupForBlacklisted()
	local run = RT.getActiveRun()
	local foundMap = {}
	local selfNorm = Util.normalizePlayerName(getPlayerSelfName())
	for norm, rec in pairs(P.rosterCache) do
		if norm == rec.normName and norm ~= selfNorm then
			local bl = RT.isBlacklisted(rec.name, rec.guid)
			if bl then
				foundMap[norm] = bl
				if not P.warnedBlacklist[norm] then
					P.warnedBlacklist[norm] = true
					Core.print(string.format(
						"|cffff4040[%s]|r %s — %s (%s)",
						L("KARA LİSTE UYARISI", "BLACKLIST WARNING"),
						rec.name,
						bl.reason or L("Ninja Need", "Ninja Need"),
						bl.itemName or bl.dungeon or ""
					))
				end
			end
		end
	end
	if run then
		run.blacklistedInGroup = foundMap
		RT.queueUIUpdate()
	end
end

-- ---------------------------------------------------------------------------------------------
-- GlobalString Pattern Compiler (Money & Loot Rolls — Works in Every Client Locale)

local function buildPatterns()
	if P.patternsBuilt then return end
	P.patternsBuilt = true
	populateLocalizedClassNames()

	local function addCoin(kind, gName, fallback)
		local fmt = (type(_G[gName]) == "string" and _G[gName]) or fallback
		local pat = Util.formatToPattern(fmt)
		if pat then P.coinPatterns[#P.coinPatterns + 1] = { kind = kind, pat = pat:gsub("^%^", ""):gsub("%$$", "") } end
	end
	addCoin("g", "GOLD_AMOUNT", "%d Gold")
	addCoin("s", "SILVER_AMOUNT", "%d Silver")
	addCoin("c", "COPPER_AMOUNT", "%d Copper")

	local moneyGlobals = {
		{ "YOU_LOOT_MONEY", "You loot %s" },
		{ "YOU_LOOT_MONEY_MOD", "You loot %s (+%s)" },
		{ "YOU_LOOT_MONEY_GUILD", "You loot %s (%s deposited to guild bank)" },
		{ "LOOT_MONEY_SPLIT", "Your share of the loot is %s." },
		{ "LOOT_MONEY_SPLIT_MOD", "Your share of the loot is %s (+%s)" },
		{ "LOOT_MONEY_SPLIT_GUILD", "Your share of the loot is %s. (%s deposited to guild bank)" },
	}
	for _, pair in ipairs(moneyGlobals) do
		local fmt = (type(_G[pair[1]]) == "string" and _G[pair[1]]) or pair[2]
		local pat, ord = Util.formatToPattern(fmt)
		if pat then P.moneyPatterns[#P.moneyPatterns + 1] = { pat = pat, ord = ord } end
	end

	-- Strip leading "|HlootHistory:%d|h[Loot]|h: " from GlobalStrings before compiling so both
	-- prefixed and unprefixed CHAT_MSG_LOOT lines match cleanly.
	local function addLoot(kind, gName, fallback, mapFn)
		local raw = (type(_G[gName]) == "string" and _G[gName]) or fallback
		if type(raw) ~= "string" or raw == "" then return end
		local clean = raw:gsub("^|HlootHistory:%%d|h%[[^%]]+%]|h:%s*", "")
		local pat, ord = Util.formatToPattern(clean)
		if pat then
			P.lootPatterns[#P.lootPatterns + 1] = { kind = kind, pat = pat, ord = ord, map = mapFn }
		end
	end

	-- Order matters: more specific strings (with roll numbers / NO_SPAM / SELF) BEFORE generic ones!
	addLoot("won_roll_self", "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", "You won: %s |cff818181(Need - %d)|r", function(c)
		if tonumber(c[1]) then return { isSelf = true, roll = tonumber(c[1]), itemLink = c[2], rollType = "need" } end
		return { isSelf = true, itemLink = c[1], roll = tonumber(c[2]), rollType = "need" }
	end)
	addLoot("won_roll_self", "LOOT_ROLL_YOU_WON_NO_SPAM_NEED_OFF_SPEC", "You (Need - %d, Off-Spec) Won: %s", function(c)
		if tonumber(c[1]) then return { isSelf = true, roll = tonumber(c[1]), itemLink = c[2], rollType = "need" } end
		return { isSelf = true, itemLink = c[1], roll = tonumber(c[2]), rollType = "need" }
	end)
	addLoot("won_roll_self", "LOOT_ROLL_YOU_WON_NO_SPAM_GREED", "You won: %s |cff818181(Greed - %d)|r", function(c)
		if tonumber(c[1]) then return { isSelf = true, roll = tonumber(c[1]), itemLink = c[2], rollType = "greed" } end
		return { isSelf = true, itemLink = c[1], roll = tonumber(c[2]), rollType = "greed" }
	end)
	addLoot("won_roll_self", "LOOT_ROLL_YOU_WON_NO_SPAM_DE", "You (Disenchant - %d) Won: %s", function(c)
		if tonumber(c[1]) then return { isSelf = true, roll = tonumber(c[1]), itemLink = c[2], rollType = "de" } end
		return { isSelf = true, itemLink = c[1], roll = tonumber(c[2]), rollType = "de" }
	end)
	addLoot("won_roll_self", "LOOT_ROLL_YOU_WON_NO_SPAM_TRANSMOG", "You (Transmogrification - %d) Won: %s", function(c)
		if tonumber(c[1]) then return { isSelf = true, roll = tonumber(c[1]), itemLink = c[2], rollType = "greed" } end
		return { isSelf = true, itemLink = c[1], roll = tonumber(c[2]), rollType = "greed" }
	end)

	addLoot("won_roll", "LOOT_ROLL_WON_NO_SPAM_NEED", "%s won: %s |cff818181(Need - %d)|r", function(c)
		if tonumber(c[2]) then return { player = c[1], roll = tonumber(c[2]), itemLink = c[3], rollType = "need" } end
		return { player = c[1], itemLink = c[2], roll = tonumber(c[3]), rollType = "need" }
	end)
	addLoot("won_roll", "LOOT_ROLL_WON_NO_SPAM_NEED_OFF_SPEC", "%s (Need - %d, Off-Spec) Won: %s", function(c)
		if tonumber(c[2]) then return { player = c[1], roll = tonumber(c[2]), itemLink = c[3], rollType = "need" } end
		return { player = c[1], itemLink = c[2], roll = tonumber(c[3]), rollType = "need" }
	end)
	addLoot("won_roll", "LOOT_ROLL_WON_NO_SPAM_GREED", "%s won: %s |cff818181(Greed - %d)|r", function(c)
		if tonumber(c[2]) then return { player = c[1], roll = tonumber(c[2]), itemLink = c[3], rollType = "greed" } end
		return { player = c[1], itemLink = c[2], roll = tonumber(c[3]), rollType = "greed" }
	end)
	addLoot("won_roll", "LOOT_ROLL_WON_NO_SPAM_DE", "%s (Disenchant - %d) Won: %s", function(c)
		if tonumber(c[2]) then return { player = c[1], roll = tonumber(c[2]), itemLink = c[3], rollType = "de" } end
		return { player = c[1], itemLink = c[2], roll = tonumber(c[3]), rollType = "de" }
	end)
	addLoot("won_roll", "LOOT_ROLL_WON_NO_SPAM_TRANSMOGRIFICATION", "%s (Transmogrification - %d) Won: %s", function(c)
		if tonumber(c[2]) then return { player = c[1], roll = tonumber(c[2]), itemLink = c[3], rollType = "greed" } end
		return { player = c[1], itemLink = c[2], roll = tonumber(c[3]), rollType = "greed" }
	end)

	addLoot("won_self", "LOOT_ROLL_YOU_WON", "You won: %s", function(c)
		return { isSelf = true, itemLink = c[1] }
	end)
	addLoot("won", "LOOT_ROLL_WON", "%s won: %s", function(c)
		return { player = c[1], itemLink = c[2] }
	end)
	addLoot("all_passed", "LOOT_ROLL_ALL_PASSED", "Everyone passed on: %s", function(c)
		return { itemLink = c[1] }
	end)

	addLoot("roll_need", "LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "Need Roll - %d for %s by %s + Role Bonus", function(c)
		return { roll = tonumber(c[1]), itemLink = c[2], player = c[3], rollType = "need" }
	end)
	addLoot("roll_need", "LOOT_ROLL_ROLLED_NEED", "Need Roll - %d for %s by %s", function(c)
		return { roll = tonumber(c[1]), itemLink = c[2], player = c[3], rollType = "need" }
	end)
	addLoot("roll_greed", "LOOT_ROLL_ROLLED_GREED", "Greed Roll - %d for %s by %s", function(c)
		return { roll = tonumber(c[1]), itemLink = c[2], player = c[3], rollType = "greed" }
	end)
	addLoot("roll_de", "LOOT_ROLL_ROLLED_DE", "Disenchant Roll - %d for %s by %s", function(c)
		return { roll = tonumber(c[1]), itemLink = c[2], player = c[3], rollType = "de" }
	end)
	addLoot("roll_greed", "LOOT_ROLL_ROLLED_TRANSMOG", "Transmog Roll - %d for %s by %s", function(c)
		return { roll = tonumber(c[1]), itemLink = c[2], player = c[3], rollType = "greed" }
	end)

	addLoot("choice_self", "LOOT_ROLL_NEED_SELF_OFF_SPEC", "You have selected Need (Off-Spec) for: %s", function(c)
		return { isSelf = true, itemLink = c[1], rollType = "need" }
	end)
	addLoot("choice_self", "LOOT_ROLL_NEED_SELF", "You have selected Need for: %s", function(c)
		return { isSelf = true, itemLink = c[1], rollType = "need" }
	end)
	addLoot("choice", "LOOT_ROLL_NEED", "%s has selected Need for: %s", function(c)
		return { player = c[1], itemLink = c[2], rollType = "need" }
	end)
	addLoot("choice_self", "LOOT_ROLL_GREED_SELF", "You have selected Greed for: %s", function(c)
		return { isSelf = true, itemLink = c[1], rollType = "greed" }
	end)
	addLoot("choice", "LOOT_ROLL_GREED", "%s has selected Greed for: %s", function(c)
		return { player = c[1], itemLink = c[2], rollType = "greed" }
	end)
	addLoot("choice_self", "LOOT_ROLL_DISENCHANT_SELF", "You have selected Disenchant for: %s", function(c)
		return { isSelf = true, itemLink = c[1], rollType = "de" }
	end)
	addLoot("choice", "LOOT_ROLL_DISENCHANT", "%s has selected Disenchant for: %s", function(c)
		return { player = c[1], itemLink = c[2], rollType = "de" }
	end)
	addLoot("choice_self", "LOOT_ROLL_PASSED_SELF_AUTO", "You automatically passed on: %s because you cannot loot that item.", function(c)
		return { isSelf = true, itemLink = c[1], rollType = "pass" }
	end)
	addLoot("choice_self", "LOOT_ROLL_PASSED_SELF", "You passed on: %s", function(c)
		return { isSelf = true, itemLink = c[1], rollType = "pass" }
	end)
	addLoot("choice", "LOOT_ROLL_PASSED_AUTO", "%s automatically passed on: %s because he cannot loot that item.", function(c)
		return { player = c[1], itemLink = c[2], rollType = "pass" }
	end)
	addLoot("choice", "LOOT_ROLL_PASSED_AUTO_FEMALE", "%s automatically passed on: %s because she cannot loot that item.", function(c)
		return { player = c[1], itemLink = c[2], rollType = "pass" }
	end)
	addLoot("choice", "LOOT_ROLL_PASSED", "%s passed on: %s", function(c)
		return { player = c[1], itemLink = c[2], rollType = "pass" }
	end)

	-- Personal bag loot (for estimated vendor sell value inside the dungeon)
	addLoot("loot_self_multi", "LOOT_ITEM_SELF_MULTIPLE", "You receive loot: %sx%d.", function(c)
		return { isSelf = true, itemLink = c[1], count = tonumber(c[2]) or 1 }
	end)
	addLoot("loot_self", "LOOT_ITEM_SELF", "You receive loot: %s.", function(c)
		return { isSelf = true, itemLink = c[1], count = 1 }
	end)
	addLoot("loot_self_multi", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "You receive item: %sx%d.", function(c)
		return { isSelf = true, itemLink = c[1], count = tonumber(c[2]) or 1 }
	end)
	addLoot("loot_self", "LOOT_ITEM_PUSHED_SELF", "You receive item: %s.", function(c)
		return { isSelf = true, itemLink = c[1], count = 1 }
	end)
end

function RT.parseMoneyString(text)
	buildPatterns()
	if type(text) ~= "string" or text == "" then return 0 end
	local clean = Util.stripEscapes(text)
	local total = 0
	for _, cp in ipairs(P.coinPatterns) do
		local n = clean:match(cp.pat)
		if n then
			local v = tonumber(n) or 0
			if cp.kind == "g" then total = total + v * 10000
			elseif cp.kind == "s" then total = total + v * 100
			else total = total + v end
		end
	end
	return total
end

function RT.parseLootChatMessage(msg)
	buildPatterns()
	if type(msg) ~= "string" or msg == "" then return nil end
	local historyId = msg:match("^|HlootHistory:(%d+)|h")
	local body = msg:gsub("^|HlootHistory:%d+|h%[[^%]]+%]|h:%s*", "")
	for _, lp in ipairs(P.lootPatterns) do
		local caps = Util.matchGlobalFormat(body, lp.pat, lp.ord)
		if caps then
			local res = lp.map(caps)
			if res then
				res.kind = lp.kind
				res.historyId = historyId and tonumber(historyId) or nil
				if res.isSelf then
					res.player = getPlayerSelfName()
				end
				return res
			end
		end
	end
	return nil
end

-- ---------------------------------------------------------------------------------------------
-- Smart 3-Tier Ninja-Need Detector (False-Positive Safe for Classic Era & WoW Forever)

local ARMOR_SUB_NAMES = {
	[1] = { "Kumaş", "Cloth" }, [2] = { "Deri", "Leather" }, [3] = { "Zincir", "Mail" },
	[4] = { "Plaka", "Plate" }, [6] = { "Kalkan", "Shield" },
	[7] = { "Libram", "Libram" }, [8] = { "İdol", "Idol" }, [9] = { "Totem", "Totem" },
}
local WEAPON_SUB_NAMES = {
	[0] = { "Tek El Balta", "1H Axe" }, [1] = { "Çift El Balta", "2H Axe" },
	[2] = { "Yay", "Bow" }, [3] = { "Tüfek", "Gun" },
	[4] = { "Tek El Gürz", "1H Mace" }, [5] = { "Çift El Gürz", "2H Mace" },
	[6] = { "Mızrak", "Polearm" }, [7] = { "Tek El Kılıç", "1H Sword" },
	[8] = { "Çift El Kılıç", "2H Sword" }, [10] = { "Asa", "Staff" },
	[13] = { "Yumruk Silahı", "Fist Weapon" }, [15] = { "Hançer", "Dagger" },
	[16] = { "Fırlatma", "Thrown" }, [18] = { "Arbalet", "Crossbow" },
	[19] = { "Değnek", "Wand" },
}

-- Returns: level (0=clean, 1=suspicious, 2=hard unusable), reasonKey, reasonText
function RT.evaluateNinja(itemLink, rollerClass, choice, itemMeta, statsOverride)
	if choice ~= "need" then return 0, nil, nil end
	local meta = itemMeta or (itemLink and safeItemInfo(itemLink)) or nil
	if not meta then return 0, nil, nil end
	local cls = type(rollerClass) == "string" and rollerClass:upper() or nil
	local prof = cls and ns.CLASS_PROFICIENCY and ns.CLASS_PROFICIENCY[cls] or nil

	-- 0. The group agreed that everyone rolls Need on Bind-on-Equip items: nothing to mark, whatever the class
	local boeRule = ns.db and ns.db.lootRuleBoe
	local isBoe = meta.bindType == 2 and (meta.quality or 1) >= 2
	if isBoe and boeRule == "all_need" then return 0, nil, nil end

	-- 1. Explicit "Classes: X" restriction on item tooltip
	local itemID = meta.itemID or getItemIdFromLink(itemLink)
	local allowed = meta.allowedClasses
	if allowed == nil and itemLink then
		allowed = scanAllowedClassesFromTooltip(itemLink, itemID)
	end
	if type(allowed) == "table" and cls and not allowed[cls] then
		return 2, "wrong_class", L("Sınıf kısıtlı eşyaya Need (" .. cls .. ")", "Need on class-restricted item (" .. cls .. ")")
	end

	-- 2. Hard armor / shield / relic proficiency check (NEVER flag cloaks INVTYPE_CLOAK as Cloth-only!)
	if prof and meta.classID == 4 and meta.equipLoc ~= "INVTYPE_CLOAK" then
		local sub = meta.subClassID
		local lbl = sub and ARMOR_SUB_NAMES[sub] -- a kind we do not know is never called unusable
		if lbl and not prof.armor[sub] then
			local subTxt = L(lbl[1], lbl[2])
			return 2, "unusable_armor", string.format(L("Giyemez: %s (%s)", "Cannot equip: %s (%s)"), subTxt, cls)
		end
	end

	-- 3. Hard weapon / wand proficiency check
	if prof and meta.classID == 2 then
		local sub = meta.subClassID
		local lbl = sub ~= nil and WEAPON_SUB_NAMES[sub]
		if lbl and not prof.weapon[sub] then
			local subTxt = L(lbl[1], lbl[2])
			return 2, "unusable_weapon", string.format(L("Kullanamaz: %s (%s)", "Cannot use: %s (%s)"), subTxt, cls)
		end
	end

	-- 4. Soft warning: Need on a Bind-on-Equip item, only when the player's own rule is that everyone rolls Greed on those.
	-- Else a Need on something the class can wear and use is fair: nobody can see whether it is for wearing or for selling.
	if isBoe and boeRule == "all_greed" then
		return 1, "boe_need", L("BoE'ye Need (kuralın: Greed)", "Need on BoE (your rule: Greed)")
	end

	-- 5. Soft warning: Blatant pure off-stat mismatch on non-hybrid classes (never false-flag Pala/Shaman/Druid/Hunter!)
	if prof and (prof.role == "physical" or prof.role == "caster") and (meta.classID == 2 or meta.classID == 4) then
		local st = statsOverride or (itemLink and safeItemStats(itemLink)) or nil
		if type(st) == "table" then
			local hasPhys = ((st.ITEM_MOD_STRENGTH_SHORT or 0) > 0)
				or ((st.ITEM_MOD_AGILITY_SHORT or 0) > 0)
				or ((st.ITEM_MOD_ATTACK_POWER_SHORT or 0) > 0)
				or ((st.ITEM_MOD_DEFENSE_SKILL_RATING_SHORT or 0) > 0)
				or ((st.ITEM_MOD_BLOCK_RATING_SHORT or 0) > 0)
				or ((st.ITEM_MOD_BLOCK_VALUE_SHORT or 0) > 0)
				or ((st.ITEM_MOD_DODGE_RATING_SHORT or 0) > 0)
				or ((st.ITEM_MOD_PARRY_RATING_SHORT or 0) > 0)
			local hasCast = ((st.ITEM_MOD_INTELLECT_SHORT or 0) > 0)
				or ((st.ITEM_MOD_SPIRIT_SHORT or 0) > 0)
				or ((st.ITEM_MOD_SPELL_POWER_SHORT or 0) > 0)
				or ((st.ITEM_MOD_SPELL_HEALING_DONE_SHORT or 0) > 0)
				or ((st.ITEM_MOD_SPELL_DAMAGE_DONE_SHORT or 0) > 0)
				or ((st.ITEM_MOD_POWER_REGEN0_SHORT or 0) > 0)
			if prof.role == "physical" and hasCast and not hasPhys then
				return 1, "offstat_caster", string.format(L("Büyücü statına Need (%s)", "Need on caster stats (%s)"), cls)
			elseif prof.role == "caster" and hasPhys and not hasCast then
				return 1, "offstat_melee", string.format(L("Fiziksel stata Need (%s)", "Need on melee/physical stats (%s)"), cls)
			end
		end
	end

	return 0, nil, nil
end

-- ---------------------------------------------------------------------------------------------
-- Active Run Session Management

function RT.getActiveRun()
	return ns.charDb and ns.charDb.activeRun or nil
end

function RT.isInDungeon()
	return P.inDungeon == true
end

function RT.getElapsedSeconds(run)
	run = run or RT.getActiveRun()
	if not run then return 0 end
	local base = tonumber(run.elapsed) or 0
	if run.paused or not run.resumedAt then
		return floor(base)
	end
	return floor(base + max(0, nowMono() - run.resumedAt))
end

local function buildBossRoster(dungeonKey)
	local loot = dungeonKey and Core.getDungeonLoot(dungeonKey) or nil
	local bosses = {}
	local wings = {}
	if not loot then return bosses, wings end
	if loot.wings and #loot.wings > 1 then
		for i, w in ipairs(loot.wings) do
			wings[i] = w.name
		end
	end
	for _, b in ipairs(loot.bosses or {}) do
		if b.k == "boss" then
			bosses[#bosses + 1] = {
				name = b.n,
				npcId = b.id,
				displayId = b.d,
				encounterId = b.e,
				level = b.lv,
				wing = b.wing,
				kind = "boss",
				killed = false,
				killedAt = nil,
			}
		end
	end
	return bosses, wings
end

-- Bosses that are part of another boss's fight. The game names only the encounter when it is won, never them.
local FIGHTS_WITH = { -- npc = the npc whose encounter it is
	[14349] = 14327, -- Pimgib: Lethtendris
	[642] = 643,     -- Sneed's Shredder: Sneed
	[3976] = 3977,   -- Scarlet Commander Mograine: High Inquisitor Whitemane
	[5711] = 5710,   -- Ogom the Wretched: Jammal'an the Prophet
	[7797] = 7267,   -- Ruuzlu: Chief Ukorz Sandscalp
	[10339] = 10429, -- Gyth: Warchief Rend Blackhand
}
local PART_OF_ENCOUNTER = { -- npc = encounter
	[14834] = 793,                               -- Hakkar the Soulflayer
	[15511] = 710, [15543] = 710, [15544] = 710, -- Lord Kri, Princess Yauj, Vem
	[15276] = 715, [15275] = 715,                -- the Twin Emperors
}

-- Also mends a run that was saved before these pairs were known.
local function markFightPartners(run)
	local byNpc = {}
	for _, b in ipairs(run.bosses or {}) do
		if b.npcId then byNpc[b.npcId] = b end
	end
	for npcId, mainId in pairs(FIGHTS_WITH) do
		local b, main = byNpc[npcId], byNpc[mainId]
		if b and main and main.killed and not b.killed then
			b.killed = true
			b.killedAt = main.killedAt
		end
	end
end

local function recalcBossCounts(run)
	if not run then return end
	local wingFilter = nil
	if run.wings and run.selectedWing and run.selectedWing > 0 then
		wingFilter = run.wings[run.selectedWing]
	end
	local killed, total = 0, 0
	for _, b in ipairs(run.bosses or {}) do
		if b.kind == "boss" and (not wingFilter or b.wing == wingFilter) then
			total = total + 1
			if b.killed then killed = killed + 1 end
		end
	end
	run.killedCount = killed
	run.totalBosses = total
end

function RT.getVisibleBosses(run)
	run = run or RT.getActiveRun()
	if not run then return {} end
	local wingFilter = nil
	if run.wings and run.selectedWing and run.selectedWing > 0 then
		wingFilter = run.wings[run.selectedWing]
	end
	local out = {}
	for _, b in ipairs(run.bosses or {}) do
		if not wingFilter or b.wing == wingFilter or (b.kind == "rare" and b.killed) then
			out[#out + 1] = b
		end
	end
	return out
end

function RT.setSelectedWing(wingIdx)
	local run = RT.getActiveRun()
	if not run then return end
	run.selectedWing = tonumber(wingIdx) or 0
	recalcBossCounts(run)
	RT.queueUIUpdate()
end

local function detectWingFromSubZone(run)
	if not run or not run.wings or #run.wings <= 1 then return end
	if not GetSubZoneText then return end
	local ok, sz = pcall(GetSubZoneText)
	if not ok or type(sz) ~= "string" or sz == "" or ns.isSecret(sz) then return end
	local low = sz:lower()
	local hints = {
		graveyard = { "graveyard", "forlorn cloister", "chamber of atonement" },
		library   = { "library", "athenaeum", "gallery of treasures", "huntmaster" },
		armory    = { "armory", "training grounds", "hall of champions", "footman" },
		cathedral = { "cathedral", "chapel gardens", "crusader's chapel" },
		east      = { "warpwood", "shrine of eldretharr" },
		west      = { "capital gardens", "highborne", "court of the highborne" },
		north     = { "gordok", "commons", "broken commons" },
		main      = { "festival lane", "market row", "crusaders' square", "elders' square" },
		service   = { "gauntlet", "slaughter square", "service entrance", "baron" },
	}
	for idx, wName in ipairs(run.wings) do
		local wl = wName:lower()
		if low:find(wl, 1, true) then
			run.selectedWing = idx
			recalcBossCounts(run)
			return
		end
		for key, words in pairs(hints) do
			if wl:find(key, 1, true) then
				for _, hw in ipairs(words) do
					if low:find(hw, 1, true) then
						run.selectedWing = idx
						recalcBossCounts(run)
						return
					end
				end
			end
		end
	end
end

function RT.archiveCurrentRun(clearActive)
	local run = RT.getActiveRun()
	if not run then return false end
	-- Freeze elapsed time before saving
	run.elapsed = RT.getElapsedSeconds(run)
	run.paused = true
	run.resumedAt = nil

	local meaningful = (run.elapsed >= 15)
		or (run.killedCount and run.killedCount > 0)
		or (run.rolls and #run.rolls > 0)
		or ((run.lootedCopper or 0) + (run.questCopper or 0) > 0)
		or ((run.xpGained or 0) > 0)

	if meaningful and ns.charDb then
		if type(ns.charDb.runHistory) ~= "table" then ns.charDb.runHistory = {} end
		-- Replace existing archived entry with same run id if already saved, else prepend
		local summary = {
			id = run.id,
			dungeonKey = run.dungeonKey,
			dungeonName = run.dungeonName,
			isRaid = run.isRaid == true,
			date = run.date or formatDateStamp(),
			duration = run.elapsed,
			killedCount = run.killedCount or 0,
			totalBosses = run.totalBosses or 0,
			lootedCopper = run.lootedCopper or 0,
			questCopper = run.questCopper or 0,
			vendorCopper = run.vendorCopper or 0,
			xpGained = run.xpGained or 0,
			levelsGained = run.levelsGained or 0,
			rollCount = #(run.rolls or {}),
			ninjaCount = run.ninjaCount or 0,
			suspectCount = run.suspectCount or 0,
			charName = getPlayerSelfName(),
			rolls = {},
		}
		-- Store up to 40 notable rolls per archived run so SavedVariables stay lean
		local srcRolls = run.rolls or {}
		local startIdx = max(1, #srcRolls - 39)
		for i = startIdx, #srcRolls do
			local r = srcRolls[i]
			summary.rolls[#summary.rolls + 1] = {
				itemID = r.itemID, itemLink = r.itemLink, itemName = r.itemName, quality = r.quality, icon = r.icon,
				myChoice = r.myChoice, myRoll = r.myRoll,
				winner = r.winner, winnerClass = r.winnerClass, winnerRoll = r.winnerRoll, winnerType = r.winnerType,
				allPassed = r.allPassed, ninjaLevel = r.ninjaLevel, ninjaManual = r.ninjaManual,
				ninjaPlayer = r.ninjaPlayer, ninjaReason = r.ninjaReason,
				rolls = r.rolls,
			}
		end
		local replaced = false
		for i, old in ipairs(ns.charDb.runHistory) do
			if old.id == summary.id then
				ns.charDb.runHistory[i] = summary
				replaced = true
				break
			end
		end
		if not replaced then
			table.insert(ns.charDb.runHistory, 1, summary)
			while #ns.charDb.runHistory > 30 do
				table.remove(ns.charDb.runHistory)
			end
		end
	end

	if clearActive and ns.charDb then
		ns.charDb.activeRun = nil
		P.activeRollIds = {}
	end
	return true
end

local function stopTicker()
	if P.ticker then
		if P.ticker.Cancel then pcall(P.ticker.Cancel, P.ticker) end
		P.ticker = nil
	end
end

local function startTicker()
	stopTicker()
	if not (C_Timer and C_Timer.NewTicker) then return end
	P.ticker = C_Timer.NewTicker(1, function()
		local run = RT.getActiveRun()
		if not run or run.paused or not P.inDungeon then
			stopTicker()
			return
		end
		if ns.RunUI and ns.RunUI.updateTimerText then
			ns.RunUI.updateTimerText()
		end
	end)
end

-- For bosses without an encounter of their own. On WoW Forever the creature may be secret: then the event is dropped.
local DEATH_EVENTS = { "UNIT_DIED", "UNIT_LOOT", "PLAYER_REGEN_ENABLED" }

local function setDungeonEventsActive(on)
	if P.combatRegistered == on or not P.eventFrame then return end
	P.combatRegistered = on
	if on then
		pcall(P.eventFrame.RegisterEvent, P.eventFrame, "LOOT_OPENED")
		pcall(P.eventFrame.RegisterEvent, P.eventFrame, "PLAYER_TARGET_CHANGED")
		for _, ev in ipairs(DEATH_EVENTS) do pcall(P.eventFrame.RegisterEvent, P.eventFrame, ev) end
		if P.eventFrame.RegisterUnitEvent then
			pcall(P.eventFrame.RegisterUnitEvent, P.eventFrame, "UNIT_HEALTH", "target")
		end
		-- Never touch COMBAT_LOG_EVENT_UNFILTERED on WoW Forever 1.60+ (HasRestrictions = true -> ADDON_ACTION_BLOCKED even inside pcall)
		if not ns.isForever then
			local hasCL = (C_CombatLog and type(C_CombatLog.GetCurrentEventInfo) == "function")
				or type(_G.CombatLogGetCurrentEventInfo) == "function"
			if hasCL then
				local ok = pcall(P.eventFrame.RegisterEvent, P.eventFrame, "COMBAT_LOG_EVENT_UNFILTERED")
				P.cleuRegistered = ok == true
			end
		end
	else
		pcall(P.eventFrame.UnregisterEvent, P.eventFrame, "LOOT_OPENED")
		pcall(P.eventFrame.UnregisterEvent, P.eventFrame, "PLAYER_TARGET_CHANGED")
		for _, ev in ipairs(DEATH_EVENTS) do pcall(P.eventFrame.UnregisterEvent, P.eventFrame, ev) end
		pcall(P.eventFrame.UnregisterEvent, P.eventFrame, "UNIT_HEALTH")
		if P.cleuRegistered then
			pcall(P.eventFrame.UnregisterEvent, P.eventFrame, "COMBAT_LOG_EVENT_UNFILTERED")
			P.cleuRegistered = false
		end
	end
end

local function startOrResumeRun(inst)
	if not ns.charDb then return end
	local key = Core.getDungeonKeyForInstance(inst)
	local dName = inst.name
	if key then
		local loot = Core.getDungeonLoot(key)
		if loot and loot.name then dName = loot.name end
	end

	local existing = ns.charDb.activeRun
	local sameInstance = existing ~= nil and (
		(existing.instanceID and inst.instanceID and existing.instanceID == inst.instanceID)
		or (existing.dungeonKey and key and existing.dungeonKey == key)
	)
	local leftAt = existing and (existing.pausedAt or existing.loggedOutAt)
	local pausedAge = leftAt and (nowEpoch() - leftAt) or 0
	-- Already live in this exact instance (e.g. ZONE_CHANGED_NEW_AREA between subzones): never reset resumedAt!
	if sameInstance and not existing.paused and P.inDungeon then
		detectWingFromSubZone(existing)
		recalcBossCounts(existing)
		RT.queueUIUpdate()
		return
	end
	-- Resume if same instance and either /reload (not paused) or returned within 30 minutes (ghost run back / repair)
	if sameInstance and pausedAge <= 1800 then
		if not existing.paused and existing.resumedAt then
			existing.elapsed = RT.getElapsedSeconds(existing)
		end
		existing.paused = false
		existing.pausedAt = nil
		existing.loggedOutAt = nil
		existing.resumedAt = nowMono()
		existing.lastXP = UnitXP and UnitXP("player") or (existing.lastXP or 0)
		existing.lastMaxXP = UnitXPMax and UnitXPMax("player") or (existing.lastMaxXP or 0)
		existing.lastLevel = Core.getPlayerLevel()
		detectWingFromSubZone(existing)
		markFightPartners(existing)
		recalcBossCounts(existing)
	else
		if existing then RT.archiveCurrentRun(true) end
		local bosses, wings = buildBossRoster(key)
		local curMoney = GetMoney and GetMoney() or 0
		local curXP = UnitXP and UnitXP("player") or 0
		local curMaxXP = UnitXPMax and UnitXPMax("player") or 0
		local run = {
			id = tostring(nowEpoch()) .. ":" .. tostring(inst.instanceID or 0),
			dungeonKey = key,
			dungeonName = dName ~= "" and dName or L("Zindan", "Dungeon"),
			instanceID = inst.instanceID or 0,
			isRaid = inst.isRaid == true,
			date = formatDateStamp(),
			startedAt = nowEpoch(),
			resumedAt = nowMono(),
			elapsed = 0,
			paused = false,
			pausedAt = nil,
			bosses = bosses,
			wings = wings,
			selectedWing = 0,
			killedCount = 0,
			totalBosses = #bosses,
			lootedCopper = 0,
			questCopper = 0,
			vendorCopper = 0,
			startMoney = curMoney,
			netCopper = 0,
			xpGained = 0,
			levelsGained = 0,
			lastXP = curXP,
			lastMaxXP = curMaxXP,
			lastLevel = Core.getPlayerLevel(),
			rolls = {},
			ninjaCount = 0,
			blacklistedInGroup = {},
		}
		ns.charDb.activeRun = run
		P.activeRollIds = {}
		-- Classic Era keeps the rolls of the whole session: those of an earlier run do not belong to this one
		P.staleEraRolls = {}
		if C_LootHistory and type(C_LootHistory.GetItem) == "function" and type(C_LootHistory.GetNumItems) == "function" then
			local okH, n = pcall(C_LootHistory.GetNumItems)
			for i = 1, (okH and type(n) == "number") and n or 0 do
				local okI, rollID = pcall(C_LootHistory.GetItem, i)
				if okI and rollID then P.staleEraRolls[rollID] = true end
			end
		end
		detectWingFromSubZone(run)
		recalcBossCounts(run)
	end

	P.inDungeon = true
	P.lastServiceCastAt = 0
	setDungeonEventsActive(true)
	startTicker()
	RT.refreshRoster()
	if ns.RunUI and ns.RunUI.onEnterDungeon then
		ns.RunUI.onEnterDungeon(ns.charDb.activeRun)
	end
end

local function pauseRunOnExit()
	P.inDungeon = false
	setDungeonEventsActive(false)
	stopTicker()
	local run = RT.getActiveRun()
	if run and not run.paused then
		run.elapsed = RT.getElapsedSeconds(run)
		run.paused = true
		run.pausedAt = run.loggedOutAt or nowEpoch()
		run.loggedOutAt = nil
		run.resumedAt = nil
		RT.archiveCurrentRun(false) -- checkpoint to history without clearing paused active run
	end
	if ns.RunUI and ns.RunUI.onLeaveDungeon then
		ns.RunUI.onLeaveDungeon()
	end
end

function RT.checkInstanceState()
	local inst = Core.getCurrentInstanceInfo()
	if inst then
		startOrResumeRun(inst)
	else
		pauseRunOnExit()
	end
end

function RT.resetActiveRun()
	local inst = Core.getCurrentInstanceInfo()
	RT.archiveCurrentRun(true)
	if inst then
		startOrResumeRun(inst)
		Core.print(L("Zindan tur sayacı sıfırlandı ve yeniden başladı.", "Dungeon run timer reset and restarted."))
	else
		stopTicker()
		RT.queueUIUpdate()
		Core.print(L("Aktif zindan turu kaydedilip temizlendi.", "Active dungeon run archived and cleared."))
	end
end

function RT.queueUIUpdate()
	if P.uiPending then return end
	if not (C_Timer and C_Timer.After) then
		if ns.RunUI and ns.RunUI.updateRunHud then ns.RunUI.updateRunHud() end
		return
	end
	P.uiPending = true
	C_Timer.After(0.08, function()
		P.uiPending = false
		if ns.RunUI and ns.RunUI.updateRunHud then ns.RunUI.updateRunHud() end
	end)
end

-- ---------------------------------------------------------------------------------------------
-- Boss Kill Tracking (BOSS_KILL + ENCOUNTER_END + LOOT_OPENED + Target + Era CombatLog)

function RT.markBossKilled(encounterId, npcId, bossName)
	local run = RT.getActiveRun()
	if not run or not P.inDungeon then return false end
	local normTarget = type(bossName) == "string" and Core.normDungeonName(bossName) or ""
	local matched = nil

	if encounterId then
		for _, b in ipairs(run.bosses or {}) do
			if not b.killed and b.npcId and PART_OF_ENCOUNTER[b.npcId] == encounterId then
				RT.markBossKilled(nil, b.npcId, nil)
			end
		end
	end

	for _, b in ipairs(run.bosses or {}) do
		if (encounterId and b.encounterId and b.encounterId == encounterId)
			or (npcId and b.npcId and b.npcId == npcId)
			or (normTarget ~= "" and Core.normDungeonName(b.name) == normTarget) then
			matched = b
			break
		end
	end

	-- If not in main boss list, check if it's a known rare in this dungeon's loot table
	if not matched and run.dungeonKey and (npcId or normTarget ~= "") then
		local loot = Core.getDungeonLoot(run.dungeonKey)
		for _, lb in ipairs(loot and loot.bosses or {}) do
			if lb.k == "rare" and ((npcId and lb.id == npcId) or (normTarget ~= "" and Core.normDungeonName(lb.n) == normTarget)) then
				matched = {
					name = lb.n, npcId = lb.id, displayId = lb.d, encounterId = lb.e,
					level = lb.lv, wing = lb.wing, kind = "rare", killed = false, killedAt = nil,
				}
				run.bosses[#run.bosses + 1] = matched
				break
			end
		end
	end

	if not matched then return false end
	if matched.killed then return false end

	matched.killed = true
	matched.killedAt = RT.getElapsedSeconds(run)
	markFightPartners(run)
	-- Auto-narrow wing if boss belongs to a specific wing and player is on "All"
	if matched.wing and run.wings and #run.wings > 1 and (run.selectedWing or 0) == 0 then
		for idx, wName in ipairs(run.wings) do
			if wName == matched.wing then
				run.selectedWing = idx
				break
			end
		end
	end
	recalcBossCounts(run)
	RT.queueUIUpdate()
	return true
end

-- Every copy of a dungeon has its own number in its creatures' GUIDs. Only the leader's game hears about a reset, so this
-- is how the others learn that they are in a fresh copy: a new run starts.
local function checkInstanceCopy(guid)
	local run = RT.getActiveRun()
	if not run or type(guid) ~= "string" or ns.isSecret(guid) then return end
	local instID, copy = guid:match("^Creature%-[^%-]+%-[^%-]+%-(%d+)%-(%d+)%-")
	if not copy or tonumber(instID) ~= tonumber(run.instanceID) then return end
	if run.instanceCopy and run.instanceCopy ~= copy then
		local inst = Core.getCurrentInstanceInfo()
		if not inst then return end
		RT.archiveCurrentRun(true)
		startOrResumeRun(inst)
		run = RT.getActiveRun()
	end
	if run then run.instanceCopy = copy end
end

local function checkTargetForBoss()
	if not P.inDungeon then return end
	if not (UnitExists and UnitExists("target")) then return end
	local guid = UnitGUID and UnitGUID("target")
	checkInstanceCopy(guid)
	local npcId = RT.parseNpcIdFromGUID(guid)
	local tName = UnitName and UnitName("target")
	if ns.isSecret(tName) then tName = nil end
	if UnitIsDead and UnitIsDead("target") then
		RT.markBossKilled(nil, npcId, tName)
	end
end

local function checkLootSourcesForBoss()
	if not P.inDungeon then return end
	if type(GetNumLootItems) ~= "function" or type(GetLootSourceInfo) ~= "function" then return end
	local okN, n = pcall(GetNumLootItems)
	if not okN or type(n) ~= "number" or n <= 0 then return end
	local seen = {}
	for slot = 1, n do
		local okS, src1, _, src2, _, src3 = pcall(GetLootSourceInfo, slot)
		if okS then
			for _, guid in ipairs({ src1, src2, src3 }) do
				local npcId = RT.parseNpcIdFromGUID(guid)
				if npcId and not seen[npcId] then
					seen[npcId] = true
					RT.markBossKilled(nil, npcId, nil)
				end
			end
		end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Gold & XP Tracking

local function onMoneyChat(msg)
	local run = RT.getActiveRun()
	if not run or not P.inDungeon or type(msg) ~= "string" then return end
	buildPatterns()
	local copper = 0
	for _, mp in ipairs(P.moneyPatterns) do
		local caps = Util.matchGlobalFormat(msg, mp.pat, mp.ord)
		if caps and caps[1] then
			copper = RT.parseMoneyString(caps[1])
			break
		end
	end
	if copper <= 0 then
		copper = RT.parseMoneyString(msg)
	end
	if copper > 0 then
		run.lootedCopper = (run.lootedCopper or 0) + copper
		RT.queueUIUpdate()
	end
end

local function onPlayerMoney()
	local run = RT.getActiveRun()
	if not run or not P.inDungeon then return end
	local cur = GetMoney and GetMoney() or 0
	if not run.startMoney then run.startMoney = cur end
	run.netCopper = cur - run.startMoney
	RT.queueUIUpdate()
end

local function onQuestTurnedIn(_, xpReward, moneyReward)
	local run = RT.getActiveRun()
	if not run or not P.inDungeon then return end
	local m = tonumber(moneyReward) or 0
	if m > 0 then
		run.questCopper = (run.questCopper or 0) + m
		RT.queueUIUpdate()
	end
end

local function onPlayerXPUpdate()
	local run = RT.getActiveRun()
	if not run or not P.inDungeon then return end
	if not (UnitXP and UnitXPMax) then return end
	local curXP = UnitXP("player")
	local curMax = UnitXPMax("player")
	local curLvl = Core.getPlayerLevel()
	if ns.isSecret(curXP) or ns.isSecret(curMax) or type(curXP) ~= "number" or type(curMax) ~= "number" then return end

	local prevXP = run.lastXP or curXP
	local prevMax = run.lastMaxXP or curMax
	local prevLvl = run.lastLevel or curLvl
	local delta = 0
	-- UnitLevel and UnitXP may change one after the other: a level is gained when the bar itself is another one
	if curMax ~= prevMax or curXP < prevXP then
		delta = max(0, prevMax - prevXP) + curXP
		curLvl = max(curLvl, prevLvl + 1)
		run.levelsGained = (run.levelsGained or 0) + (curLvl - prevLvl)
	elseif curLvl > prevLvl then
		return -- the bar follows in a moment
	elseif curXP > prevXP then
		delta = curXP - prevXP
	end
	run.lastXP = curXP
	run.lastMaxXP = curMax
	run.lastLevel = curLvl
	if delta > 0 then
		run.xpGained = (run.xpGained or 0) + delta
		RT.queueUIUpdate()
	end
end

-- ---------------------------------------------------------------------------------------------
-- Loot Rolls, Roll Numbers, Winner & Ninja Flagging

-- Was this player told that the item is reserved (a whisper, or a line in party chat)?
local function wasToldAboutReserve(norm, itemID)
	local all, one = P.hrTold["*"], P.hrTold[norm]
	return (all and all[itemID]) or (one and one[itemID]) or false
end

local function markReserveTold(who, items)
	if type(items) ~= "table" then return end
	local t = P.hrTold[who] or {}
	P.hrTold[who] = t
	for i = 1, min(#items, 4) do -- a message names four at most
		local id = tonumber(items[i].itemID)
		if id then t[id] = true end
	end
end

local function recalcRollNinja(entry)
	if not entry then return end
	local bestLevel, bestPlayer, bestReason = 0, nil, nil
	local meta = entry.itemLink and safeItemInfo(entry.itemLink) or nil
	if meta then
		meta.itemID = entry.itemID or getItemIdFromLink(entry.itemLink)
	end
	for _, pr in ipairs(entry.rolls or {}) do
		local lvl, _, reason = RT.evaluateNinja(entry.itemLink, pr.classFile, pr.choice, meta)
		if pr.isSelf then
			lvl, reason = 0, nil
		elseif pr.choice == "need" and entry.itemID and RT.isItemReserved(entry.itemID, true)
			and wasToldAboutReserve(pr.normName, entry.itemID) then
			lvl = 2
			reason = L("Rezerveli Eşyaya Need (HR)", "Need on Reserved Item (HR)")
		end
		pr.ninjaLevel = lvl
		pr.ninjaReason = reason
		-- Prioritize winner or highest severity ninja
		local score = lvl * 10 + (pr.isWinner and 2 or 0)
		local curBestScore = bestLevel * 10 + (bestPlayer and bestPlayer == entry.winner and 2 or 0)
		if lvl > 0 and score > curBestScore then
			bestLevel, bestPlayer, bestReason = lvl, pr.name, reason
		end
	end
	if entry.ninjaManual then
		entry.ninjaLevel = 2
		if not entry.ninjaPlayer then entry.ninjaPlayer = entry.winner or bestPlayer end
		if not entry.ninjaReason then entry.ninjaReason = L("Manuel Ninja İşareti", "Manually Flagged Ninja") end
	else
		entry.ninjaLevel = bestLevel
		entry.ninjaPlayer = bestPlayer
		entry.ninjaReason = bestReason
	end
end

-- Sure cases and mere doubts, counted apart: only the first are called a ninja
function RT.countFlagged(rolls)
	local ninjas, suspects = 0, 0
	for _, r in ipairs(rolls or {}) do
		local lvl = r.ninjaLevel or 0
		if lvl >= 2 then ninjas = ninjas + 1 elseif lvl == 1 then suspects = suspects + 1 end
	end
	return ninjas, suspects
end

local function recalcRunNinjaCount(run)
	if not run then return end
	run.ninjaCount, run.suspectCount = RT.countFlagged(run.rolls)
end

-- A line in the middle of the player's own screen, with a sound. Nobody else sees it.
local function showNinjaAlert(entry, pr)
	local text = T(L("NİNJA ZARI: ", "NINJA ROLL: ") .. tostring(pr.name) .. " - " .. tostring(entry.itemName)
		.. (pr.ninjaReason and (" (" .. pr.ninjaReason .. ")") or ""))
	local shown = false
	if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo.RAID_WARNING then
		shown = pcall(RaidNotice_AddMessage, RaidWarningFrame, text, ChatTypeInfo.RAID_WARNING)
	end
	if not shown and UIErrorsFrame then UIErrorsFrame:AddMessage(text, 1, 0.25, 0.22) end
	if PlaySound then pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959) end
	Core.print("|cffff4040" .. L("NİNJA ZARI: ", "NINJA ROLL: ") .. tostring(pr.name) .. "|r - " .. tostring(entry.itemLink or entry.itemName)
		.. (pr.ninjaReason and (" (" .. pr.ninjaReason .. ")") or ""))
end

-- After every change of a roll: the marks, the counts, and the alert, once for each player and item. Only while the roll is
-- fresh: after a /reload the game tells of the old ones again.
local function afterRollChange(run, entry)
	recalcRollNinja(entry)
	recalcRunNinjaCount(run)
	if RT.getElapsedSeconds(run) - (entry.timestamp or 0) <= 180 and not (ns.db and ns.db.ninjaAlert == false) then
		for _, pr in ipairs(entry.rolls) do
			if (pr.ninjaLevel or 0) >= 2 and not pr.alerted then
				pr.alerted = true
				showNinjaAlert(entry, pr)
			end
		end
	end
	RT.queueUIUpdate()
end

local function ensureRollEntry(run, itemLink, opts)
	opts = opts or {}
	local rolls = run.rolls
	if type(rolls) ~= "table" then
		rolls = {}
		run.rolls = rolls
	end

	-- 1. Match by explicit rollID or historyKey
	if opts.rollID and P.activeRollIds[opts.rollID] then
		return P.activeRollIds[opts.rollID]
	end
	if opts.historyKey then
		for i = #rolls, 1, -1 do
			if rolls[i].historyKey == opts.historyKey then return rolls[i] end
		end
	end

	-- 2. Match most recent unresolved entry for the same itemLink (or itemID)
	local targetId = opts.itemID or getItemIdFromLink(itemLink)
	for i = #rolls, max(1, #rolls - 12), -1 do
		local r = rolls[i]
		local sameItem = (itemLink and r.itemLink == itemLink) or (targetId and r.itemID == targetId)
		-- Two copies of one item are two rolls: another number of the same kind is another drop
		if opts.rollID and r.rollID and r.rollID ~= opts.rollID then sameItem = false end
		if opts.historyKey and r.historyKey and r.historyKey ~= opts.historyKey
			and r.historyKey:match("^%a+") == opts.historyKey:match("^%a+") then sameItem = false end
		if sameItem then
			-- Reuse if still open, or if attaching a late roll/winner to a very recent entry (<= 15s)
			local age = math.abs(RT.getElapsedSeconds(run) - (r.timestamp or 0))
			if (not r.resolved) or (opts.allowResolved and age <= 15) then
				if opts.historyKey and not r.historyKey then r.historyKey = opts.historyKey end
				if opts.rollID and not r.rollID then
					r.rollID = opts.rollID
					P.activeRollIds[opts.rollID] = r
				end
				return r
			end
		end
	end

	-- 3. Create new roll entry
	local meta = itemLink and safeItemInfo(itemLink) or nil
	local itemName = (meta and meta.name) or (type(itemLink) == "string" and itemLink:match("%[(.-)%]")) or ("Item #" .. tostring(targetId or 0))
	local entry = {
		id = P.nextRollSeq,
		rollID = opts.rollID,
		historyKey = opts.historyKey,
		itemID = targetId,
		itemLink = itemLink,
		itemName = itemName,
		quality = (meta and meta.quality) or opts.quality or 1,
		icon = (meta and meta.icon) or opts.icon or "Interface\\Icons\\INV_Misc_QuestionMark",
		bindType = meta and meta.bindType or 0,
		timestamp = RT.getElapsedSeconds(run),
		myChoice = nil,
		myRoll = nil,
		winner = nil,
		winnerClass = nil,
		winnerRoll = nil,
		winnerType = nil,
		allPassed = false,
		resolved = false,
		rolls = {},
		ninjaLevel = 0,
		ninjaManual = false,
		ninjaPlayer = nil,
		ninjaReason = nil,
	}
	P.nextRollSeq = P.nextRollSeq + 1
	rolls[#rolls + 1] = entry
	if #rolls > 200 then table.remove(rolls, 1) end
	if opts.rollID then P.activeRollIds[opts.rollID] = entry end
	return entry
end

local function upsertPlayerRoll(entry, playerName, choice, rollVal, isSelf, isWinner, classFile, guid, chatLineID)
	if not entry or type(playerName) ~= "string" or playerName == "" then return end
	local roster = RT.lookupRoster(playerName, guid)
	local norm = roster and roster.normName or Util.normalizePlayerName(playerName)
	local cls = classFile or (isSelf and getPlayerSelfClass()) or (roster and roster.classFile) or nil
	local pGuid = guid or (isSelf and getPlayerSelfGUID()) or (roster and roster.guid) or nil
	local dispName = (roster and roster.name) or Util.displayPlayerName(playerName)

	local found = nil
	for _, pr in ipairs(entry.rolls) do
		if pr.normName == norm then found = pr; break end
	end
	if not found then
		found = { name = dispName, normName = norm }
		entry.rolls[#entry.rolls + 1] = found
	end
	if choice then found.choice = choice end
	if rollVal then found.roll = rollVal end
	if isSelf then found.isSelf = true end
	if isWinner then found.isWinner = true end
	if cls then found.classFile = cls end
	if pGuid then found.guid = pGuid end
	if chatLineID then found.chatLineID = chatLineID end

	if isSelf or norm == Util.normalizePlayerName(getPlayerSelfName()) then
		found.isSelf = true
		if choice then entry.myChoice = choice end
		if rollVal then entry.myRoll = rollVal end
	end
	if isWinner then
		entry.winner = dispName
		entry.winnerClass = cls or found.classFile
		entry.winnerRoll = rollVal or found.roll
		entry.winnerType = choice or found.choice
		entry.resolved = true
	end
end

local function onStartLootRoll(rollID)
	local run = RT.getActiveRun()
	if not run or not P.inDungeon or not rollID then return end
	local icon, name, _, quality
	if type(GetLootRollItemInfo) == "function" then
		local ok, tex, nm, _, q = pcall(GetLootRollItemInfo, rollID)
		if ok and not ns.isSecret(nm) then icon, name, quality = tex, nm, q end
	end
	local link
	if type(GetLootRollItemLink) == "function" then
		local okL, lk = pcall(GetLootRollItemLink, rollID)
		if okL and type(lk) == "string" and not ns.isSecret(lk) then link = lk end
	end
	if not link and not name then return end
	local entry = ensureRollEntry(run, link, { rollID = rollID, icon = icon, quality = quality })
	if name and (not entry.itemName or entry.itemName:find("^Item #")) then entry.itemName = name end
	RT.queueUIUpdate()
end

local function onChatMsgLoot(msg, _, _, _, _, _, _, _, _, _, lineID)
	local run = RT.getActiveRun()
	if not run or not P.inDungeon or type(msg) ~= "string" then return end
	local parsed = RT.parseLootChatMessage(msg)
	if not parsed then return end

	-- Track personal bag loot vendor value
	if parsed.kind == "loot_self" or parsed.kind == "loot_self_multi" then
		local meta = parsed.itemLink and safeItemInfo(parsed.itemLink) or nil
		if meta and (meta.sellPrice or 0) > 0 then
			run.vendorCopper = (run.vendorCopper or 0) + meta.sellPrice * (parsed.count or 1)
			RT.queueUIUpdate()
		end
		return
	end

	local hKey = parsed.historyId and ("lh:" .. tostring(parsed.historyId)) or nil
	local allowRes = (parsed.kind == "won" or parsed.kind == "won_self" or parsed.kind == "won_roll" or parsed.kind == "won_roll_self"
		or parsed.kind == "roll_need" or parsed.kind == "roll_greed" or parsed.kind == "roll_de")
	local entry = ensureRollEntry(run, parsed.itemLink, { historyKey = hKey, allowResolved = allowRes })

	if parsed.kind == "all_passed" then
		entry.allPassed = true
		entry.resolved = true
	elseif parsed.kind == "won" or parsed.kind == "won_self" or parsed.kind == "won_roll" or parsed.kind == "won_roll_self" then
		upsertPlayerRoll(entry, parsed.player, parsed.rollType, parsed.roll, parsed.isSelf, true, nil, nil, lineID)
	elseif parsed.kind == "roll_need" or parsed.kind == "roll_greed" or parsed.kind == "roll_de" then
		local isSelf = parsed.isSelf or (Util.normalizePlayerName(parsed.player) == Util.normalizePlayerName(getPlayerSelfName()))
		upsertPlayerRoll(entry, parsed.player, parsed.rollType, parsed.roll, isSelf, false, nil, nil, lineID)
	elseif parsed.kind == "choice" or parsed.kind == "choice_self" then
		upsertPlayerRoll(entry, parsed.player, parsed.rollType, nil, parsed.isSelf, false, nil, nil, lineID)
	end

	afterRollChange(run, entry)
end

-- Modern WoW Forever (1.60.1) C_LootHistory sync
local FOREVER_STATE_MAP = { [0] = "need", [1] = "need", [2] = "greed", [3] = "greed", [4] = nil, [5] = "pass" }

local function syncModernLootDrop(encounterID, lootListKey)
	local run = RT.getActiveRun()
	if not run or not P.inDungeon then return end
	if not (C_LootHistory and type(C_LootHistory.GetSortedInfoForDrop) == "function") then return end
	local ok, drop = pcall(C_LootHistory.GetSortedInfoForDrop, encounterID, lootListKey)
	if not ok or type(drop) ~= "table" or type(drop.itemHyperlink) ~= "string" or ns.isSecret(drop.itemHyperlink) then return end

	local hKey = "enc:" .. tostring(encounterID) .. ":" .. tostring(lootListKey)
	local entry = ensureRollEntry(run, drop.itemHyperlink, { historyKey = hKey, allowResolved = true })
	if drop.allPassed then
		entry.allPassed = true
		entry.resolved = true
	end
	for _, ri in ipairs(drop.rollInfos or {}) do
		if type(ri) == "table" and type(ri.playerName) == "string" and not ns.isSecret(ri.playerName) then
			local ch = FOREVER_STATE_MAP[ri.state]
			upsertPlayerRoll(entry, ri.playerName, ch, ri.roll, ri.isSelf == true, ri.isWinner == true, ri.playerClass, ri.playerGUID, nil)
		end
	end
	if type(drop.winner) == "table" and type(drop.winner.playerName) == "string" and not ns.isSecret(drop.winner.playerName) then
		local w = drop.winner
		upsertPlayerRoll(entry, w.playerName, FOREVER_STATE_MAP[w.state], w.roll, w.isSelf == true, true, w.playerClass, w.playerGUID, nil)
	end
	afterRollChange(run, entry)
end

-- Classic Era (1.15.9) C_LootHistory sync
local ERA_STATE_MAP = { [0] = "pass", [1] = "need", [2] = "greed", [3] = "de" }

local function syncClassicLootItem(itemIdx)
	local run = RT.getActiveRun()
	if not run or not P.inDungeon then return end
	if not (C_LootHistory and type(C_LootHistory.GetItem) == "function" and type(C_LootHistory.GetPlayerInfo) == "function") then return end
	local ok, rollID, itemLink, numPlayers, isDone = pcall(C_LootHistory.GetItem, itemIdx)
	if not ok or type(itemLink) ~= "string" or ns.isSecret(itemLink) then return end
	if rollID and P.staleEraRolls[rollID] then return end

	local hKey = rollID and ("era:" .. tostring(rollID)) or nil
	local entry = ensureRollEntry(run, itemLink, { rollID = rollID, historyKey = hKey, allowResolved = true })
	if isDone then entry.resolved = true end
	for pIdx = 1, (numPlayers or 0) do
		local okP, name, cls, rollType, rollVal, isWinner, isMe = pcall(C_LootHistory.GetPlayerInfo, itemIdx, pIdx)
		if okP and type(name) == "string" and not ns.isSecret(name) then
			upsertPlayerRoll(entry, name, ERA_STATE_MAP[rollType], rollVal, isMe == true, isWinner == true, cls, nil, nil)
		end
	end
	afterRollChange(run, entry)
end

-- ---------------------------------------------------------------------------------------------
-- Manual Ninja Flagging, Blacklist, Ignore, Chat Proof & Blizzard Report

function RT.toggleManualNinja(rollEntry, playerName, reason)
	if not rollEntry then return false end
	if rollEntry.ninjaManual then
		rollEntry.ninjaManual = false
		rollEntry.ninjaPlayer = nil
		rollEntry.ninjaReason = nil
		recalcRollNinja(rollEntry)
	else
		local target = playerName or rollEntry.winner
		if not target then return false end
		rollEntry.ninjaManual = true
		rollEntry.ninjaLevel = 2
		rollEntry.ninjaPlayer = target
		rollEntry.ninjaReason = reason or L("Ninja Need (Manuel)", "Ninja Need (Manual)")
	end
	recalcRunNinjaCount(RT.getActiveRun())
	RT.queueUIUpdate()
	return rollEntry.ninjaManual
end

function RT.addToBlacklist(info)
	if not ns.db or type(info) ~= "table" or type(info.name) ~= "string" or info.name == "" then return false end
	if type(ns.db.ninjaList) ~= "table" then ns.db.ninjaList = {} end
	local roster = RT.lookupRoster(info.name, info.guid)
	local name = (roster and roster.name) or Util.displayPlayerName(info.name)
	local norm = Util.playerListKey(name)
	if norm == "" then return false end
	local rec = {
		name = name,
		normName = norm,
		guid = info.guid or (roster and roster.guid) or nil,
		classFile = info.classFile or (roster and roster.classFile) or nil,
		dungeon = info.dungeon or (RT.getActiveRun() and RT.getActiveRun().dungeonName) or "",
		itemID = info.itemID,
		itemLink = info.itemLink,
		itemName = info.itemName or (info.itemLink and Util.stripEscapes(info.itemLink)) or "",
		rollVal = info.rollVal,
		rollType = info.rollType,
		isWinner = info.isWinner or nil,
		ninjaLevel = info.ninjaLevel,
		reason = info.reason or L("Ninja Need", "Ninja Need"),
		note = info.note or "",
		date = info.date or formatDateStamp(),
	}
	ns.db.ninjaList[norm] = rec
	RT.checkGroupForBlacklisted()
	if ns.UI and ns.UI.refreshAll then ns.UI.refreshAll() end
	RT.queueUIUpdate()
	return true
end

function RT.removeFromBlacklist(nameOrNorm)
	if not ns.db or type(ns.db.ninjaList) ~= "table" or type(nameOrNorm) ~= "string" then return false end
	local norm = ns.db.ninjaList[nameOrNorm] and nameOrNorm or Util.playerListKey(nameOrNorm)
	if ns.db.ninjaList[norm] then
		P.warnedBlacklist[Util.normalizePlayerName(ns.db.ninjaList[norm].name or "")] = nil
		ns.db.ninjaList[norm] = nil
		RT.checkGroupForBlacklisted()
		if ns.UI and ns.UI.refreshAll then ns.UI.refreshAll() end
		RT.queueUIUpdate()
		return true
	end
	return false
end

function RT.getBlacklistSorted()
	local list = {}
	local bl = ns.db and ns.db.ninjaList
	if type(bl) ~= "table" then return list end
	for _, rec in pairs(bl) do
		if type(rec) == "table" and rec.name then list[#list + 1] = rec end
	end
	table.sort(list, function(a, b)
		if (a.date or "") ~= (b.date or "") then return (a.date or "") > (b.date or "") end
		return (a.name or "") < (b.name or "")
	end)
	return list
end

function RT.getRunHistory()
	return (ns.charDb and type(ns.charDb.runHistory) == "table") and ns.charDb.runHistory or {}
end

function RT.clearRunHistory()
	if ns.charDb then ns.charDb.runHistory = {} end
	if ns.UI and ns.UI.refreshAll then ns.UI.refreshAll() end
end

local function migrateLegacyRunHistory()
	if not ns.charDb or ns.charDb.runHistoryMigrated then return end
	ns.charDb.runHistoryMigrated = true
	if type(ns.charDb.runHistory) ~= "table" then ns.charDb.runHistory = {} end
	local legacy = ns.db and ns.db.runHistory
	if type(legacy) ~= "table" or #legacy == 0 then return end
	local myNorm = Util.normalizePlayerName(getPlayerSelfName())
	if myNorm == "" then return end
	local seen = {}
	for _, cur in ipairs(ns.charDb.runHistory) do
		if cur and cur.id then seen[cur.id] = true end
	end
	for _, entry in ipairs(legacy) do
		if type(entry) == "table" and entry.id and not seen[entry.id]
			and Util.normalizePlayerName(entry.charName or "") == myNorm then
			ns.charDb.runHistory[#ns.charDb.runHistory + 1] = entry
			seen[entry.id] = true
			if #ns.charDb.runHistory >= 30 then break end
		end
	end
end

local function choiceShort(ch)
	if ch == "need" then return "Need"
	elseif ch == "greed" then return "Greed"
	elseif ch == "de" then return "DE"
	elseif ch == "pass" then return "Pass" end
	return "?"
end

function RT.buildProofMessage(rollEntry, ninjaName, withLinks)
	if not rollEntry then return "" end
	local itemTxt = (withLinks and type(rollEntry.itemLink) == "string" and rollEntry.itemLink ~= "")
		and rollEntry.itemLink
		or ("[" .. tostring(rollEntry.itemName or "Item") .. "]")
	local target = ninjaName or rollEntry.ninjaPlayer or rollEntry.winner or "?"
	local run = RT.getActiveRun()
	local dName = (rollEntry.dungeonName) or (run and run.dungeonName) or ""

	-- Build compact participant roll summary (highest/need rolls first)
	local parts = {}
	local sorted = {}
	for _, pr in ipairs(rollEntry.rolls or {}) do sorted[#sorted + 1] = pr end
	table.sort(sorted, function(a, b)
		local aw = a.isWinner and 1 or 0
		local bw = b.isWinner and 1 or 0
		if aw ~= bw then return aw > bw end
		local an = (a.choice == "need") and 1 or 0
		local bn = (b.choice == "need") and 1 or 0
		if an ~= bn then return an > bn end
		return (a.roll or 0) > (b.roll or 0)
	end)
	for i = 1, min(#sorted, 4) do
		local pr = sorted[i]
		local clsTag = pr.classFile and ("(" .. pr.classFile:sub(1, 1) .. pr.classFile:sub(2):lower() .. ")") or ""
		local rVal = pr.roll and (" " .. tostring(pr.roll)) or ""
		parts[#parts + 1] = pr.name .. clsTag .. " " .. choiceShort(pr.choice) .. rVal
	end

	local reason = rollEntry.ninjaReason
	local msg
	-- Only a sure case is called a ninja in chat; a mere suspicion goes out as the plain roll result
	local accused = (rollEntry.ninjaLevel or 0) >= 2
	if accused then
		if ns.isTr() then
			msg = string.format("[DBF] Ninja Need: %s - %s%s - %s",
				target, itemTxt,
				reason and (" (" .. T(reason) .. ")") or "",
				#parts > 0 and table.concat(parts, ", ") or (dName ~= "" and dName or ""))
		else
			msg = string.format("[DBF] Ninja Need: %s - %s%s - %s",
				target, itemTxt,
				reason and (" (" .. reason .. ")") or "",
				#parts > 0 and table.concat(parts, ", ") or (dName ~= "" and dName or ""))
		end
	else
		local winTxt = rollEntry.winner
			and string.format(L("Kazanan: %s", "Winner: %s"), rollEntry.winner)
			or (rollEntry.allPassed and L("Herkes Pas", "All Passed") or L("Zar sürüyor", "Still rolling"))
		msg = string.format("[DBF] %s - %s - %s", itemTxt, #parts > 0 and table.concat(parts, ", ") or "-", T(winTxt))
	end

	-- Strict 255-byte safety for WoW chat without ever slicing inside an item hyperlink!
	if #msg > 250 then
		if withLinks and type(rollEntry.itemLink) == "string" then
			-- Drop extra roll participants first instead of slicing item link
			msg = string.format("[DBF] %s: %s - %s",
				accused and "Ninja Need" or "Loot",
				target, rollEntry.itemLink)
			if #msg > 250 then
				msg = Util.stripEscapes(msg):sub(1, 248)
			end
		else
			msg = msg:sub(1, 248)
		end
	end
	return msg
end

-- While the game locks chat, a line from an addon is refused without an error.
local function isChatLocked()
	local fn = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
	if type(fn) ~= "function" then return false end
	local ok, locked = pcall(fn)
	return ok and not ns.isSecret(locked) and locked == true
end

function RT.sendChatProof(msg, channelType, channelTarget)
	if type(msg) ~= "string" or msg == "" then return false end
	if isChatLocked() then
		Core.print(L("Oyun şu anda sohbeti kilitledi; mesaj gönderilmedi. Biraz sonra tekrar dene.",
			"The game has locked chat right now; message not sent. Try again in a moment."))
		return false
	end
	msg = Util.chatSafe(msg)
	local sendFn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or _G.SendChatMessage
	if type(sendFn) ~= "function" then
		Core.print(L("Sohbet gönderme API'si bulunamadı.", "Chat send API is unavailable."))
		return false
	end
	local ch = channelType or "PARTY"
	if ch == "PARTY" then
		if IsInRaid and IsInRaid() then
			ch = "RAID"
		elseif not (IsInGroup and IsInGroup()) then
			Core.print(L("Bir grupta değilsin; mesaj gönderilmedi.", "You are not in a group; message not sent."))
			return false
		end
	elseif ch == "GUILD" then
		if IsInGuild and not IsInGuild() then
			Core.print(L("Bir loncada (Guild) değilsin.", "You are not in a guild."))
			return false
		end
	end
	local safeMsg = (#msg > 255) and Util.stripEscapes(msg):sub(1, 252) or msg
	local ok, err = pcall(sendFn, safeMsg, ch, nil, channelTarget)
	if not ok then
		Core.print(L("Mesaj gönderilemedi: ", "Could not send message: ") .. tostring(err))
		return false
	end
	return true
end

function RT.prepareChatBox(msg, slashPrefix)
	if type(msg) ~= "string" or msg == "" then return false end
	msg = Util.chatSafe(msg)
	local text = (type(slashPrefix) == "string" and slashPrefix ~= "") and (slashPrefix .. " " .. msg) or msg
	local openChat = (ChatFrameUtil and ChatFrameUtil.OpenChat) or _G.ChatFrame_OpenChat
	if type(openChat) == "function" then
		local ok = pcall(openChat, text)
		if ok then return true end
	end
	-- Fallback: insert into active edit box
	local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or _G.ChatEdit_InsertLink
	if type(insert) == "function" then
		local ok = pcall(insert, msg)
		if ok then return true end
	end
	return false
end

function RT.ignorePlayer(playerName)
	if type(playerName) ~= "string" or playerName == "" then return false end
	local fn = (C_FriendList and C_FriendList.AddIgnore) or _G.AddIgnore
	if type(fn) ~= "function" then
		Core.print(L("Susturma (Ignore) API'si bulunamadı.", "Ignore API unavailable."))
		return false
	end
	local ok = pcall(fn, playerName)
	if ok then
		Core.print(string.format(L("%s susturma listene (Ignore) eklendi.", "%s added to your Ignore list."), playerName))
		return true
	end
	return false
end

function RT.openBlizzardReport(playerName, guid, chatLineID)
	if InCombatLockdown and InCombatLockdown() then
		Core.print(L("Savaş sırasında Blizzard Rapor penceresi açılamaz. Savaş bitince tekrar dene.", "Cannot open Blizzard Report dialog while in combat. Try again out of combat."))
		return false
	end
	if not (ReportFrame and type(ReportFrame.InitiateReport) == "function" and ReportInfo and type(ReportInfo.CreateReportInfoFromType) == "function") then
		Core.print(L("Blizzard Rapor penceresi bu istemcide doğrudan açılamadı. Sohbette oyuncunun adına sağ tıklayıp 'Report' seçebilirsin.",
			"Blizzard Report dialog could not be opened directly. Right-click the player's name in chat and choose Report."))
		return false
	end

	-- The player first (GUID, then group unit); the loot line in chat only when neither is known
	local loc, fromChat = nil, false
	local PL = _G.PlayerLocation
	if type(PL) == "table" then
		if not loc and guid and type(PL.CreateFromGUID) == "function" then
			local okL, l = pcall(PL.CreateFromGUID, PL, guid)
			if okL and l then loc = l end
		end
		if not loc and playerName then
			local roster = RT.lookupRoster(playerName, guid)
			if roster and roster.unit and type(PL.CreateFromUnit) == "function" then
				local okL, l = pcall(PL.CreateFromUnit, PL, roster.unit)
				if okL and l then loc = l end
			end
		end
		if not loc and chatLineID and type(PL.CreateFromChatLineID) == "function" then
			local okL, l = pcall(PL.CreateFromChatLineID, PL, chatLineID)
			if okL and l then loc, fromChat = l, true end
		end
	end

	local canReport = true
	if loc and C_ReportSystem and type(C_ReportSystem.CanReportPlayer) == "function" then
		local okC, res = pcall(C_ReportSystem.CanReportPlayer, loc)
		if okC and res == false then canReport = false end
	end
	if not loc or not canReport then
		Core.print(L("Bu oyuncu için canlı rapor konumu bulunamadı (gruptan ayrılmış olabilir). Sohbetten adına sağ tıklayıp raporlayabilir veya Kara Listeye ekleyebilirsin.",
			"No active Blizzard report location for this player (they may have left). Right-click their name in chat to report, or add them to your Blacklist."))
		return false
	end

	local rType = (Enum and Enum.ReportType and (fromChat and Enum.ReportType.Chat or Enum.ReportType.InWorld)) or 0
	local okI, rInfo = pcall(ReportInfo.CreateReportInfoFromType, ReportInfo, rType)
	if not okI or not rInfo then return false end
	local okR = pcall(ReportFrame.InitiateReport, ReportFrame, rInfo, playerName, loc)
	if not okR then
		Core.print(L("Blizzard Rapor penceresi açılamadı. Sohbette oyuncuya sağ tıklayarak raporlayabilirsin.",
			"Could not open Blizzard Report dialog. Right-click the player in chat to report."))
		return false
	end
	return true
end

-- ---------------------------------------------------------------------------------------------
-- Item Reserve (HR / SR) Engine, Rate-Limited Whisper Queue & Reply Listener

local WHISPER_INTERVAL = 0.65
local enqueueWhisper -- forward declaration for single-item & group whisper helpers

local function getReserveMap()
	if not ns.charDb then return nil end
	if type(ns.charDb.reserves) ~= "table" then ns.charDb.reserves = {} end
	return ns.charDb.reserves
end

local function notifyReserveChanged()
	RT.queueUIUpdate()
	if ns.RunUI then ns.RunUI.updateBossPopup() end
	if ns.UI and ns.UI.isGuideShown and ns.UI.isGuideShown() and ns.UI.updateDungeonGuide then
		ns.UI.updateDungeonGuide()
	end
end

local function clearReserveGroupSession()
	P.wasInGroup = false
	P.pendingAutoAsk = false
	P.knownMembers = {}
	P.notifiedMembers = {}
	P.askedLeaders = {}
	P.whisperedTargets = {}
	P.whisperQueue = {}
	P.hrTold = {}
	P.lastPartyAnnounceAt = 0
	P.partyAnnouncePending = false
	P.askedRulesInGroup = false
	P.hintedLeaderNorm = nil
end

local function getGroupChannel()
	if IsInRaid and IsInRaid() then return "RAID" end
	if (IsInGroup and IsInGroup()) or P.wasInGroup then return "PARTY" end
	return nil
end

function RT.getGroupChannel()
	return getGroupChannel()
end

local function buildReserveTokenStrings(list, withLinks)
	local linkedItems, plainItems = {}, {}
	local bosses, seenBoss = {}, {}
	local dungeons, seenDung = {}, {}
	local maxShow = min(#list, 4)

	for i = 1, maxShow do
		local rec = list[i]
		local plain = "[" .. tostring(rec.name or ("Item #" .. tostring(rec.itemID))) .. "]"
		plainItems[#plainItems + 1] = plain
		if withLinks ~= false then
			local meta = rec.itemID and safeItemInfo(rec.itemID) or nil
			local liveLink = (meta and type(meta.link) == "string" and meta.link ~= "") and meta.link
				or (type(rec.link) == "string" and rec.link ~= "" and rec.link) or nil
			linkedItems[#linkedItems + 1] = liveLink or plain
		else
			linkedItems[#linkedItems + 1] = plain
		end
		if type(rec.boss) == "string" and rec.boss ~= "" and not seenBoss[rec.boss] and #bosses < 3 then
			seenBoss[rec.boss] = true
			bosses[#bosses + 1] = rec.boss
		end
		if type(rec.dungeonName) == "string" and rec.dungeonName ~= "" and not seenDung[rec.dungeonName] and #dungeons < 2 then
			seenDung[rec.dungeonName] = true
			dungeons[#dungeons + 1] = rec.dungeonName
		end
	end

	local function joinItems(arr)
		if #arr == 1 then return arr[1] end
		if #arr == 2 and #list == 2 then return arr[1] .. " & " .. arr[2] end
		local out = table.concat(arr, ", ")
		if #list > maxShow then
			out = out .. " (+" .. tostring(#list - maxShow) .. " more)"
		end
		return out
	end

	return joinItems(linkedItems), joinItems(plainItems), table.concat(bosses, " / "), table.concat(dungeons, " / ")
end

function RT.isItemReserved(itemID, activeOnly)
	local id = tonumber(itemID)
	if not id then return false, nil end
	local map = ns.charDb and ns.charDb.reserves
	if type(map) ~= "table" then return false, nil end
	local rec = map[id]
	if type(rec) ~= "table" then return false, nil end
	if activeOnly and rec.enabled == false then return false, rec end
	return true, rec
end

function RT.getReservesSorted()
	local list = {}
	local map = ns.charDb and ns.charDb.reserves
	if type(map) ~= "table" then return list end
	for _, rec in pairs(map) do
		if type(rec) == "table" and rec.itemID then
			list[#list + 1] = rec
		end
	end
	table.sort(list, function(a, b)
		local ae = (a.enabled ~= false) and 1 or 0
		local be = (b.enabled ~= false) and 1 or 0
		if ae ~= be then return ae > be end
		local at = tonumber(a.addedAt) or 0
		local bt = tonumber(b.addedAt) or 0
		if at ~= bt then return at < bt end
		return (tonumber(a.itemID) or 0) < (tonumber(b.itemID) or 0)
	end)
	return list
end

-- Resolve active Blizzard Group Finder (LFG) dungeon listing(s).
-- Returns: lfgActive (bool), dungeonKeys (ordered array), dungeonKeySet (map), hasUnresolvedQueue (bool)
function RT.getActiveLfgDungeons()
	local keys, keySet = {}, {}
	local function addMatch(txt)
		if type(txt) ~= "string" or txt == "" or ns.isSecret(txt) then return false end
		local dk = Core.matchLfgDungeonKey and Core.matchLfgDungeonKey(txt) or nil
		if dk and not keySet[dk] then
			keySet[dk] = true
			keys[#keys + 1] = dk
			return true
		end
		return false
	end

	local lfg = _G and _G.C_LFGList
	if type(lfg) == "table" then
		local hasEntry = false
		if type(lfg.HasActiveEntryInfo) == "function" then
			local okH, h = pcall(lfg.HasActiveEntryInfo)
			if okH and not ns.isSecret(h) and h == true then hasEntry = true end
		end
		local entry = nil
		if type(lfg.GetActiveEntryInfo) == "function" then
			local okE, info = pcall(lfg.GetActiveEntryInfo)
			if okE and not ns.isSecret(info) and type(info) == "table" then
				entry = info
				hasEntry = true
			end
		end
		if hasEntry then
			local actIds = {}
			if type(entry) == "table" then
				if type(entry.activityIDs) == "table" then
					for _, aid in ipairs(entry.activityIDs) do
						local n = tonumber(aid)
						if n and n > 0 then actIds[#actIds + 1] = n end
					end
				end
				if #actIds == 0 and tonumber(entry.activityID) and tonumber(entry.activityID) > 0 then
					actIds[1] = tonumber(entry.activityID)
				end
			end
			for _, aid in ipairs(actIds) do
				local matched = false
				if type(lfg.GetActivityInfoTable) == "function" then
					local okT, tbl = pcall(lfg.GetActivityInfoTable, aid)
					if okT and type(tbl) == "table" and not ns.isSecret(tbl) then
						matched = addMatch(tbl.fullName) or addMatch(tbl.shortName)
						if not matched and tbl.groupFinderActivityGroupID and type(lfg.GetActivityGroupInfo) == "function" then
							local okG, gName = pcall(lfg.GetActivityGroupInfo, tbl.groupFinderActivityGroupID)
							if okG then matched = addMatch(gName) end
						end
					end
				end
				if not matched and type(lfg.GetActivityInfo) == "function" then
					local okA, fullName, shortName, _, groupID = pcall(lfg.GetActivityInfo, aid)
					if okA then
						matched = addMatch(fullName) or addMatch(shortName)
						if not matched and groupID and type(lfg.GetActivityGroupInfo) == "function" then
							local okG, gName = pcall(lfg.GetActivityGroupInfo, groupID)
							if okG then matched = addMatch(gName) end
						end
					end
				end
			end
			if #keys == 0 and type(entry) == "table" and type(entry.name) == "string" then
				addMatch(entry.name)
			end
			-- Note: if entry is nil (e.g. only HasActiveEntryInfo existed on client), treat as unresolved LFG
			local unresolved = (entry == nil) or (#actIds == 0 and #keys == 0 and not (type(entry.name) == "string" and entry.name ~= ""))
			return true, keys, keySet, unresolved
		end
	end

	local getMode = _G and _G.GetLFGMode
	if type(getMode) == "function" then
		for _, cat in ipairs({ 1, 3, 4 }) do
			local ok, mode = pcall(getMode, cat)
			if ok and not ns.isSecret(mode) and type(mode) == "string" and mode ~= "" then
				return true, keys, keySet, true
			end
		end
	end
	return false, keys, keySet, false
end

function RT.isLfgListingActive()
	local active = RT.getActiveLfgDungeons()
	return active == true
end

function RT.getEffectiveReserves(dungeonKey, strictDungeon)
	local all = RT.getReservesSorted()
	local active = {}
	for _, rec in ipairs(all) do
		if rec.enabled ~= false then
			active[#active + 1] = rec
		end
	end
	if #active == 0 then return active, false end

	-- 1. Explicit dungeonKey (string) or set (table)
	if type(dungeonKey) == "table" then
		local scoped = {}
		for _, rec in ipairs(active) do
			if (rec.dungeonKey and dungeonKey[rec.dungeonKey]) or (rec.dungeonKey == nil or rec.dungeonKey == "") then
				scoped[#scoped + 1] = rec
			end
		end
		if strictDungeon or #scoped > 0 then return scoped, false end
		return active, false
	end

	local scopeKey = (type(dungeonKey) == "string" and dungeonKey ~= "") and dungeonKey or nil
	if not scopeKey and P.inDungeon then
		local run = RT.getActiveRun()
		scopeKey = run and run.dungeonKey or nil
	end
	if scopeKey then
		local scoped = {}
		for _, rec in ipairs(active) do
			if rec.dungeonKey == scopeKey or (rec.dungeonKey == nil or rec.dungeonKey == "") then
				scoped[#scoped + 1] = rec
			end
		end
		if strictDungeon or #scoped > 0 then return scoped, false end
		return active, false
	end

	-- 2. Outside a dungeon: narrow to active Group Finder (LFG) dungeon(s) when listed
	local lfgActive, lfgKeys, lfgSet, unresolved = RT.getActiveLfgDungeons()
	if lfgActive and not unresolved then
		if #lfgKeys == 0 then
			return strictDungeon and {} or active, false
		end
		local scoped = {}
		for _, rec in ipairs(active) do
			if (rec.dungeonKey and lfgSet[rec.dungeonKey]) or (rec.dungeonKey == nil or rec.dungeonKey == "") then
				scoped[#scoped + 1] = rec
			end
		end
		local isMulti = (#lfgKeys > 1)
		if strictDungeon or #scoped > 0 then return scoped, isMulti end
	end
	return active, false
end

-- Service addon & outdoor portal/summon guard (protects Portal Forever, Summon Forever,
-- and ANY third-party or manual portal/summon service from accidental HR auto-whispers).
function RT.isServiceAddonActive()
	if P.inDungeon then return false, nil end
	local pf = _G and _G.PortalForeverDB
	if type(pf) == "table" and pf.enabled == true then
		return true, "Portal Forever"
	end
	local sf = _G and _G.SummonForeverDB
	if type(sf) == "table" and sf.enabled == true then
		return true, "Summon Forever"
	end
	if P.lastServiceCastAt and P.lastServiceCastAt > 0 then
		local age = nowMono() - P.lastServiceCastAt
		if age >= 0 and age < SERVICE_CAST_COOLDOWN then
			return true, L("Portal / Summon", "Portal / Summon")
		end
	end
	return false, nil
end

function RT.canAutoReserveNow()
	local svcOn, svcName = RT.isServiceAddonActive()
	if svcOn then
		return false, "service", svcName
	end
	if P.inDungeon then
		return true, "dungeon", nil
	end
	local lfgActive, lfgKeys, _, unresolved = RT.getActiveLfgDungeons()
	if lfgActive then
		if #lfgKeys > 0 or unresolved then
			return true, "lfg", lfgKeys
		end
		-- Listed in LFG for a non-dungeon activity (Questing / PvP / Custom)
		if not ns.db or ns.db.reserveAutoDungeonLfgOnly ~= false then
			return false, "lfg_nondungeon", nil
		end
	end
	if not ns.db or ns.db.reserveAutoDungeonLfgOnly ~= false then
		return false, "city", nil
	end
	return true, "always", nil
end

function RT.getActiveReserveCount()
	local map = ns.charDb and ns.charDb.reserves
	if type(map) ~= "table" then return 0 end
	local n = 0
	for _, rec in pairs(map) do
		if type(rec) == "table" and rec.itemID and rec.enabled ~= false then
			n = n + 1
		end
	end
	return n
end

function RT.toggleReserve(info)
	local map = getReserveMap()
	if not map or type(info) ~= "table" then return false end
	local id = tonumber(info.itemID)
	if not id or id <= 0 then return false end

	local existing = map[id]
	if existing then
		local nm = existing.name or ("Item #" .. tostring(id))
		map[id] = nil
		Core.print(string.format(L("Rezerve kaldırıldı: [%s]", "Reserve removed: [%s]"), nm))
		notifyReserveChanged()
		return false
	end

	local meta = safeItemInfo(id)
	local nm = (meta and meta.name) or info.name or ("Item #" .. tostring(id))
	local q = (meta and meta.quality) or tonumber(info.quality) or 3
	local icon = (meta and meta.icon) or info.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
	map[id] = {
		itemID = id,
		name = nm,
		quality = q,
		icon = icon,
		boss = (type(info.boss) == "string") and info.boss or "",
		dungeonKey = (type(info.dungeonKey) == "string") and info.dungeonKey or "",
		dungeonName = (type(info.dungeonName) == "string") and info.dungeonName or "",
		enabled = true,
		addedAt = nowEpoch(),
	}
	if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then
		pcall(C_Item.RequestLoadItemDataByID, id)
	end
	local bossSuffix = (map[id].boss ~= "") and (" (" .. map[id].boss .. ")") or ""
	Core.print(string.format(L("Rezerve edildi [HR]: [%s]%s", "Reserved [HR]: [%s]%s"), nm, bossSuffix))
	notifyReserveChanged()
	return true
end

function RT.setReserveEnabled(itemID, on)
	local id = tonumber(itemID)
	local map = getReserveMap()
	if not (id and map and map[id]) then return false end
	map[id].enabled = on and true or false
	notifyReserveChanged()
	return true
end

function RT.removeReserve(itemID)
	local id = tonumber(itemID)
	local map = getReserveMap()
	if not (id and map and map[id]) then return false end
	map[id] = nil
	notifyReserveChanged()
	return true
end

function RT.clearReserves()
	if ns.charDb then ns.charDb.reserves = {} end
	Core.print(L("Tüm eşya rezerveleri temizlendi.", "All item reserves cleared."))
	notifyReserveChanged()
end

function RT.resetReserveTemplates()
	if not ns.db then return end
	ns.db.reserveLeaderTemplate = ns.DEFAULTS.reserveLeaderTemplate
	ns.db.reserveMemberTemplate = ns.DEFAULTS.reserveMemberTemplate
	ns.db.reservePartyTemplate = ns.DEFAULTS.reservePartyTemplate
	Core.print(L("Rezerve fısıltı şablonları varsayılana sıfırlandı.", "Reserve whisper templates reset to defaults."))
	notifyReserveChanged()
end

local function buildMultiDungeonReserveMessage(kind, list, withLinks)
	-- Group reserved items by dungeon while keeping deterministic order
	local groups, byKey = {}, {}
	for _, rec in ipairs(list) do
		local dk = (type(rec.dungeonKey) == "string" and rec.dungeonKey ~= "") and rec.dungeonKey or "_any"
		local g = byKey[dk]
		if not g then
			local dn = (type(rec.dungeonName) == "string" and rec.dungeonName ~= "") and rec.dungeonName or "Dungeon"
			g = { key = dk, name = dn, items = {} }
			byKey[dk] = g
			groups[#groups + 1] = g
		end
		g.items[#g.items + 1] = rec
	end

	local function compose(useLinks, includeBoss)
		if #groups == 1 then
			local g = groups[1]
			local linked, plain, boss = buildReserveTokenStrings(g.items, useLinks)
			local itStr = useLinks and linked or plain
			local bPart = (includeBoss and boss ~= "") and (" (" .. boss .. ")") or ""
			if kind == "member" then
				return "Hi! If we run " .. g.name .. ", would you be okay reserving " .. itStr .. bPart .. " for me?"
			elseif kind == "party" then
				return "[Reserve] If we run " .. g.name .. ": " .. itStr .. bPart .. " is reserved. Let me know if that works!"
			end
			return "Hi! Quick heads up: if we run " .. g.name .. ", I have " .. itStr .. bPart .. " reserved. Is that okay with you?"
		end
		local clauses = {}
		for _, g in ipairs(groups) do
			local linked, plain, boss = buildReserveTokenStrings(g.items, useLinks)
			local itStr = useLinks and linked or plain
			local bPart = (includeBoss and boss ~= "") and (" (" .. boss .. ")") or ""
			clauses[#clauses + 1] = g.name .. ": " .. itStr .. bPart
		end
		local joined = table.concat(clauses, "; ")
		if kind == "member" then
			return "Hi! Depending on the dungeon, would you be okay reserving " .. joined .. " for me?"
		elseif kind == "party" then
			return "[Reserve] Depending on the dungeon: " .. joined .. ". Let me know if that works!"
		end
		return "Hi! Quick heads up (depends on dungeon): " .. joined .. " reserved. Is that okay?"
	end

	local msg = compose(withLinks ~= false, true)
	if #msg > 255 then msg = compose(withLinks ~= false, false) end
	if #msg > 255 then msg = compose(false, false) end
	if #msg > 255 then msg = msg:sub(1, 252) .. "..." end
	return msg
end

function RT.formatReserveMessage(kind, dungeonKey, withLinks, strictDungeon)
	local list, isMultiLfg = RT.getEffectiveReserves(dungeonKey, strictDungeon)
	if #list == 0 then return nil, 0 end

	-- When listed for multiple dungeons in LFG, explicitly label each reserve with its dungeon name!
	if isMultiLfg then
		return buildMultiDungeonReserveMessage(kind, list, withLinks), #list, list
	end

	local linkedStr, plainStr, bossStr, dungStr = buildReserveTokenStrings(list, withLinks)
	local tpl
	if kind == "member" then
		tpl = (ns.db and ns.db.reserveMemberTemplate) or ns.DEFAULTS.reserveMemberTemplate
	elseif kind == "party" then
		tpl = (ns.db and ns.db.reservePartyTemplate) or ns.DEFAULTS.reservePartyTemplate
	else
		tpl = (ns.db and ns.db.reserveLeaderTemplate) or ns.DEFAULTS.reserveLeaderTemplate
	end

	local msg = Util.formatReserveTemplate(tpl, linkedStr, bossStr, dungStr, plainStr)
	return msg, #list, list
end

function RT.formatSingleItemReserveMessage(itemInfo, kind, withLinks)
	if type(itemInfo) ~= "table" then return nil end
	local linkedStr, plainStr, bossStr, dungStr = buildReserveTokenStrings({ itemInfo }, withLinks)
	local tpl
	if kind == "member" then
		tpl = (ns.db and ns.db.reserveMemberTemplate) or ns.DEFAULTS.reserveMemberTemplate
	elseif kind == "party" then
		tpl = (ns.db and ns.db.reservePartyTemplate) or ns.DEFAULTS.reservePartyTemplate
	else
		tpl = (ns.db and ns.db.reserveLeaderTemplate) or ns.DEFAULTS.reserveLeaderTemplate
	end
	return Util.formatReserveTemplate(tpl, linkedStr, bossStr, dungStr, plainStr)
end

function RT.formatLootRulesMessage(role, includeHR, dungeonKey, withLinks, strictDungeon)
	local effRole = role
	if effRole ~= "leader" and effRole ~= "member" then
		effRole = P.playerIsLeader and "leader" or "member"
	end
	local hrLinked, hrPlain, hrBoss = nil, nil, nil
	if includeHR ~= false then
		local useStrict = strictDungeon
		if useStrict == nil then
			local lfgOn, lfgKeys = RT.getActiveLfgDungeons()
			useStrict = (P.inDungeon == true) or (lfgOn and #(lfgKeys or {}) > 0)
		end
		local list = RT.getEffectiveReserves(dungeonKey, useStrict)
		if #list > 0 then
			hrLinked, hrPlain, hrBoss = buildReserveTokenStrings(list, withLinks)
		end
	end
	return Util.formatLootRulesMessage(effRole, {
		spec = (ns.db and ns.db.lootRuleSpec) or ns.DEFAULTS.lootRuleSpec,
		boe = (ns.db and ns.db.lootRuleBoe) or ns.DEFAULTS.lootRuleBoe,
		chest = (ns.db and ns.db.lootRuleChest) or ns.DEFAULTS.lootRuleChest,
		style = (ns.db and ns.db.lootRuleRunStyle) or ns.DEFAULTS.lootRuleRunStyle,
		hrItemLinked = hrLinked,
		hrItemPlain = hrPlain,
		hrBoss = hrBoss,
	})
end

function RT.announceLootRules(includeHR)
	local ch = getGroupChannel()
	if not ch then
		Core.print(L("Bir partide veya baskında değilsin; mesaj gönderilmedi.", "You are not in a party or raid; message not sent."))
		return false
	end
	local msg = RT.formatLootRulesMessage("leader", includeHR ~= false, nil, true)
	local ok = RT.sendChatProof(msg, ch)
	if ok then
		P.lastPartyAnnounceAt = nowMono()
		if includeHR ~= false then markReserveTold("*", (RT.getEffectiveReserves(nil, P.inDungeon == true))) end
		Core.print(string.format(L("|cffffd700[Ganimet Kuralı]|r %s kanalına duyuruldu.", "|cffffd700[Loot Rules]|r Announced to %s."), ch))
	end
	return ok
end

function RT.askLootRulesInGroup(includeHR)
	local ch = getGroupChannel()
	if not ch then
		Core.print(L("Bir partide veya baskında değilsin; mesaj gönderilmedi.", "You are not in a party or raid; message not sent."))
		return false
	end
	local msg = RT.formatLootRulesMessage("member", includeHR ~= false, nil, true)
	local ok = RT.sendChatProof(msg, ch)
	if ok then
		P.askedRulesInGroup = true
		Core.print(string.format(L("|cffffd700[Ganimet Kuralı]|r %s kanalına soruldu.", "|cffffd700[Loot Rules]|r Asked in %s."), ch))
		notifyReserveChanged()
	end
	return ok
end

function RT.announceSingleItemReserve(itemInfo)
	local ch = getGroupChannel()
	if not ch then
		Core.print(L("Bir partide veya baskında değilsin; sohbet kutusuna hazırlanıyor.", "Not in a party or raid; preparing in chat box instead."))
		local msg = RT.formatSingleItemReserveMessage(itemInfo, "party", true)
		return msg and RT.prepareChatBox(msg) or false
	end
	local msg = RT.formatSingleItemReserveMessage(itemInfo, "party", true)
	if not msg then return false end
	local ok = RT.sendChatProof(msg, ch)
	if ok then
		markReserveTold("*", { itemInfo })
		Core.print(string.format(L("|cffffd700[Rezerve]|r %s kanalına duyuruldu.", "|cffffd700[Reserve]|r Announced to %s."), ch))
	end
	return ok
end

function RT.askLeaderForSingleItem(itemInfo)
	if not P.wasInGroup or not P.leaderRec then
		Core.print(L("Bir partide veya baskında değilsin (ya da parti lideri henüz okunamadı).",
			"You are not in a party or raid (or the group leader is not resolved yet)."))
		return false
	end
	if P.playerIsLeader then
		Core.print(L("Parti lideri zaten sensin. Parti/Baskına Duyur veya Gruba Fısılda seçeneğini kullan.",
			"You are already the group leader. Use Announce to Party/Raid or Whisper Group instead."))
		return false
	end
	local msg = RT.formatSingleItemReserveMessage(itemInfo, "member", true)
	if not msg then return false end
	local ldr = P.leaderRec
	local lNorm = ldr.normName
	P.hintedLeaderNorm = lNorm
	P.askedLeaders[lNorm] = {
		name = ldr.name, fullName = ldr.fullName, normName = lNorm,
		classFile = ldr.classFile, sentAt = nowEpoch(), status = "queued", reply = nil,
	}
	P.whisperedTargets[lNorm] = "leader"
	return enqueueWhisper(ldr.fullName or ldr.name, msg, {
		normName = lNorm, kind = "leader", items = { itemInfo },
		displayName = ldr.name, classFile = ldr.classFile,
	})
end

-- The targeted player's full name, or nil when the target is no other player.
function RT.getWhisperTarget()
	if not (UnitExists and UnitExists("target") and UnitIsPlayer) then return nil end
	local isPlayer = UnitIsPlayer("target")
	if ns.isSecret(isPlayer) or not isPlayer then return nil end
	local nm = unitFullName("target")
	if isUnknownUnitName(nm) or Util.normalizePlayerName(nm) == Util.normalizePlayerName(getPlayerSelfName()) then return nil end
	return nm
end

function RT.whisperTargetSingleItem(itemInfo, name)
	name = name or RT.getWhisperTarget()
	if not name then
		Core.print(L("Seçili oyuncu hedefi bulunamadı.", "No player target selected."))
		return false
	end
	local msg = RT.formatSingleItemReserveMessage(itemInfo, P.playerIsLeader and "leader" or "member", true)
	if not msg then return false end
	local norm = Util.normalizePlayerName(name)
	P.notifiedMembers[norm] = {
		name = name, fullName = name, normName = norm,
		sentAt = nowEpoch(), status = "queued", reply = nil,
	}
	P.whisperedTargets[norm] = "member"
	return enqueueWhisper(name, msg, { normName = norm, kind = "member", displayName = name, items = { itemInfo } })
end

function RT.whisperGroupSingleItem(itemInfo)
	-- Only the leader writes to everyone; anyone else means the player they have targeted
	if not P.playerIsLeader then return RT.whisperTargetSingleItem(itemInfo) end
	local msg = RT.formatSingleItemReserveMessage(itemInfo, "leader", true)
	if not msg then return false end
	local st = RT.getGroupReserveStatus()
	if #st.members == 0 then return false end
	local sent = 0
	for _, m in ipairs(st.members) do
		P.notifiedMembers[m.normName] = {
			name = m.name, fullName = m.fullName, normName = m.normName,
			classFile = m.classFile, sentAt = nowEpoch(), status = "queued", reply = nil,
		}
		P.whisperedTargets[m.normName] = "member"
		enqueueWhisper(m.fullName or m.name, msg, {
			normName = m.normName, kind = "member", items = { itemInfo },
			displayName = m.name, classFile = m.classFile,
		})
		sent = sent + 1
	end
	return sent > 0
end

local function scheduleLeaderPartyAnnounce()
	if P.partyAnnouncePending then return end
	if not P.playerIsLeader or not P.wasInGroup then return end
	if not RT.canAutoReserveNow() then return end
	if P.lastPartyAnnounceAt > 0 and (nowMono() - P.lastPartyAnnounceAt) < 15 then return end
	local function fire()
		P.partyAnnouncePending = false
		if not P.playerIsLeader or not P.wasInGroup then return end
		if not RT.canAutoReserveNow() then return end
		if P.lastPartyAnnounceAt > 0 and (nowMono() - P.lastPartyAnnounceAt) < 15 then return end
		RT.announceLootRules(true)
	end
	if C_Timer and C_Timer.After then
		P.partyAnnouncePending = true
		C_Timer.After(1.0, fire)
	else
		fire()
	end
end

local function pumpWhisperQueue(fromTimer)
	if fromTimer then P.whisperTimerActive = false end
	if #P.whisperQueue == 0 then return end
	if P.whisperTimerActive then return end
	if isChatLocked() then -- they wait until the game lets chat through again
		if C_Timer and C_Timer.After then
			P.whisperTimerActive = true
			C_Timer.After(5, function() pumpWhisperQueue(true) end)
		end
		return
	end

	local now = nowMono()
	local elapsed = now - (P.lastWhisperSentAt or 0)
	if not fromTimer and P.lastWhisperSentAt > 0 and elapsed < WHISPER_INTERVAL and C_Timer and C_Timer.After then
		P.whisperTimerActive = true
		C_Timer.After(WHISPER_INTERVAL - elapsed, function()
			pumpWhisperQueue(true)
		end)
		return
	end

	local job = table.remove(P.whisperQueue, 1)
	local sendFn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or _G.SendChatMessage
	if type(sendFn) == "function" and job and type(job.target) == "string" and job.target ~= "" and type(job.msg) == "string" and job.msg ~= "" then
		local safeMsg = Util.chatSafe((#job.msg > 255) and Util.stripEscapes(job.msg):sub(1, 252) or job.msg)
		local ok = pcall(sendFn, safeMsg, "WHISPER", nil, job.target)
		P.lastWhisperSentAt = nowMono()
		if ok then
			markReserveTold(job.normName, job.items)
			local store = (job.kind == "leader") and P.askedLeaders or P.notifiedMembers
			local rec = store[job.normName] or {
				name = job.displayName or job.target,
				fullName = job.target,
				normName = job.normName,
				classFile = job.classFile,
			}
			rec.sentAt = nowEpoch()
			if rec.status ~= "ok" and rec.status ~= "declined" then
				rec.status = "sent"
			end
			store[job.normName] = rec
			P.whisperedTargets[job.normName] = job.kind
			Core.print(string.format(
				"|cffffd700[%s]|r %s -> %s",
				L("Rezerve Fısıltı", "Reserve Whisper"),
				job.kind == "leader" and L("Lidere soruldu", "Asked leader") or L("Oyuncuya bildirildi", "Notified joiner"),
				job.displayName or job.target
			))
			notifyReserveChanged()
		end
	end

	if #P.whisperQueue > 0 then
		if C_Timer and C_Timer.After then
			P.whisperTimerActive = true
			C_Timer.After(WHISPER_INTERVAL, function()
				pumpWhisperQueue(true)
			end)
		else
			pumpWhisperQueue(true)
		end
	end
end

enqueueWhisper = function(target, msg, meta)
	if type(target) ~= "string" or target == "" or type(msg) ~= "string" or msg == "" then return false end
	local norm = (meta and meta.normName) or Util.normalizePlayerName(target)
	if norm == "" then return false end
	for i = 1, #P.whisperQueue do
		if P.whisperQueue[i].normName == norm and P.whisperQueue[i].kind == (meta and meta.kind or "member") then
			P.whisperQueue[i].msg = msg
			P.whisperQueue[i].items = meta and meta.items or nil
			return true
		end
	end
	P.whisperQueue[#P.whisperQueue + 1] = {
		target = target,
		msg = msg,
		normName = norm,
		kind = meta and meta.kind or "member",
		displayName = (meta and meta.displayName) or target,
		classFile = meta and meta.classFile or nil,
		items = meta and meta.items or nil,
	}
	pumpWhisperQueue(false)
	return true
end

onRosterUpdatedForReserve = function(isInit, hasOthers, currentOthers, inGroup)
	if isInit then
		P.rosterSnapshotted = true
		P.wasInGroup = hasOthers
		P.pendingAutoAsk = false
		P.knownMembers = {}
		for norm in pairs(currentOthers) do
			P.knownMembers[norm] = true
		end
		if hasOthers and not P.playerIsLeader and P.leaderRec then
			P.hintedLeaderNorm = P.leaderRec.normName
		end
		return
	end

	if not hasOthers then
		if inGroup then return end -- still in the group, only the names are missing for now
		if P.wasInGroup or next(P.knownMembers) ~= nil or next(P.whisperedTargets) ~= nil then
			clearReserveGroupSession()
			notifyReserveChanged()
		end
		return
	end

	local justJoinedGroup = not P.wasInGroup
	P.wasInGroup = true
	if justJoinedGroup and not P.playerIsLeader then
		P.pendingAutoAsk = true
	elseif P.playerIsLeader then
		P.pendingAutoAsk = false
	end

	local newMembers = {}
	for norm, rec in pairs(currentOthers) do
		if not P.knownMembers[norm] then
			P.knownMembers[norm] = true
			newMembers[#newMembers + 1] = rec
		end
	end

	local autoAllowed, autoReason = RT.canAutoReserveNow()
	if not autoAllowed then
		P.pendingAutoAsk = false
		notifyReserveChanged()
		return
	end

	-- Strictly match current dungeon (when inside) OR listed LFG dungeon(s) (when in LFG)
	local strictDungeon = (P.inDungeon == true) or (autoReason == "lfg")

	-- 1. Player is Party/Raid Leader: auto-whisper joiner(s) and/or announce in Party/Raid
	if P.playerIsLeader and #newMembers > 0 then
		if ns.db and ns.db.reserveAutoLeaderWhisper == true then
			local msg, _, items = RT.formatReserveMessage("leader", nil, true, strictDungeon)
			if msg then
				table.sort(newMembers, function(a, b) return (a.name or "") < (b.name or "") end)
				for _, rec in ipairs(newMembers) do
					if not P.notifiedMembers[rec.normName] then
						P.notifiedMembers[rec.normName] = {
							name = rec.name, fullName = rec.fullName, normName = rec.normName,
							classFile = rec.classFile, sentAt = nowEpoch(), status = "queued", reply = nil,
						}
						P.whisperedTargets[rec.normName] = "member"
						enqueueWhisper(rec.fullName or rec.name, msg, {
							normName = rec.normName, kind = "member", items = items,
							displayName = rec.name, classFile = rec.classFile,
						})
					end
				end
			end
		end
		if ns.db and ns.db.reserveAutoPartyAnnounce == true then
			scheduleLeaderPartyAnnounce()
		end
	-- 2. Player joined someone else's Party/Raid: auto-ask leader / auto-ask rules / print helpful 1-line hint
	elseif (not P.playerIsLeader) and P.leaderRec then
		local ldr = P.leaderRec
		local lNorm = ldr.normName
		local effList = RT.getEffectiveReserves(nil, strictDungeon)
		local hasRes = #effList > 0
		if P.pendingAutoAsk and ns.db and ns.db.reserveAutoAskRules == true and not P.askedRulesInGroup then
			RT.askLootRulesInGroup(hasRes)
		end
		if hasRes then
			if P.pendingAutoAsk and ns.db and ns.db.reserveAutoMemberWhisper == true and not P.askedLeaders[lNorm] then
				P.pendingAutoAsk = false
				P.hintedLeaderNorm = lNorm
				local msg, _, items = RT.formatReserveMessage("member", nil, true, strictDungeon)
				if msg then
					P.askedLeaders[lNorm] = {
						name = ldr.name, fullName = ldr.fullName, normName = lNorm,
						classFile = ldr.classFile, sentAt = nowEpoch(), status = "queued", reply = nil,
					}
					P.whisperedTargets[lNorm] = "leader"
					enqueueWhisper(ldr.fullName or ldr.name, msg, {
						normName = lNorm, kind = "leader", items = items,
						displayName = ldr.name, classFile = ldr.classFile,
					})
				end
			elseif P.hintedLeaderNorm ~= lNorm and not P.askedLeaders[lNorm] then
				P.pendingAutoAsk = false
				P.hintedLeaderNorm = lNorm
				local firstName = effList[1] and effList[1].name or "Item"
				local extra = (#effList > 1) and (" +" .. tostring(#effList - 1)) or ""
				Core.print(string.format(
					L("Aktif rezerven var: [%s]%s. Lider %s'e fısılda: /dbf hr ask  |  Grup kuralı sor: /dbf hr rules",
						"Active reserve: [%s]%s. Whisper leader %s: /dbf hr ask  |  Ask loot rules: /dbf hr rules"),
					firstName, extra, ldr.name
				))
			end
		else
			P.pendingAutoAsk = false
		end
	end

	notifyReserveChanged()
end

function RT.whisperMemberReserve(targetName)
	if type(targetName) ~= "string" or targetName == "" then return false end
	local msg, _, items = RT.formatReserveMessage(P.playerIsLeader and "leader" or "member", nil, true)
	if not msg then
		Core.print(L("Aktif rezerveli eşyan yok. Boss & Ganimet listesinde bir eşyaya sağ tıkla.",
			"No active reserved items. Right-click any item in Bosses & Loot to reserve it."))
		return false
	end
	local roster = RT.lookupRoster(targetName)
	local target = (roster and roster.fullName) or targetName
	local disp = (roster and roster.name) or Util.displayPlayerName(targetName)
	local norm = Util.normalizePlayerName(disp)
	P.notifiedMembers[norm] = {
		name = disp, fullName = target, normName = norm,
		classFile = roster and roster.classFile or nil,
		sentAt = nowEpoch(), status = "queued", reply = nil,
	}
	P.whisperedTargets[norm] = "member"
	return enqueueWhisper(target, msg, {
		normName = norm, kind = "member", items = items,
		displayName = disp, classFile = roster and roster.classFile or nil,
	})
end

function RT.askLeaderForReserve()
	if not P.wasInGroup or not P.leaderRec then
		Core.print(L("Bir partide veya baskında değilsin (ya da parti lideri henüz okunamadı).",
			"You are not in a party or raid (or the group leader is not resolved yet)."))
		return false
	end
	if P.playerIsLeader then
		Core.print(L("Parti lideri zaten sensin. Gruba Duyur veya oyuncu yanındaki Fısılda düğmesini kullan.",
			"You are already the group leader. Use Announce Party or whisper members individually."))
		return false
	end
	local msg, _, items = RT.formatReserveMessage("member", nil, true)
	if not msg then
		Core.print(L("Aktif rezerveli eşyan yok. Boss & Ganimet listesinde bir eşyaya sağ tıkla.",
			"No active reserved items. Right-click any item in Bosses & Loot to reserve it."))
		return false
	end
	local ldr = P.leaderRec
	local lNorm = ldr.normName
	P.hintedLeaderNorm = lNorm
	P.askedLeaders[lNorm] = {
		name = ldr.name, fullName = ldr.fullName, normName = lNorm,
		classFile = ldr.classFile, sentAt = nowEpoch(), status = "queued", reply = nil,
	}
	P.whisperedTargets[lNorm] = "leader"
	return enqueueWhisper(ldr.fullName or ldr.name, msg, {
		normName = lNorm, kind = "leader", items = items,
		displayName = ldr.name, classFile = ldr.classFile,
	})
end

function RT.announceReserveToParty()
	local ch = getGroupChannel()
	if not ch then
		Core.print(L("Bir partide veya baskında değilsin; mesaj gönderilmedi.", "You are not in a party or raid; message not sent."))
		return false
	end
	local msg, _, items = RT.formatReserveMessage("party", nil, true)
	if not msg then
		Core.print(L("Aktif rezerveli eşyan yok. Boss & Ganimet listesinde bir eşyaya sağ tıkla.",
			"No active reserved items. Right-click any item in Bosses & Loot to reserve it."))
		return false
	end
	local ok = RT.sendChatProof(msg, ch)
	if ok then markReserveTold("*", items) end
	return ok
end

function RT.getGroupReserveStatus()
	local members = {}
	local selfNorm = Util.normalizePlayerName(getPlayerSelfName())
	for norm, rec in pairs(P.rosterCache) do
		if norm == rec.normName and norm ~= selfNorm then
			local info = P.notifiedMembers[norm] or P.askedLeaders[norm]
			members[#members + 1] = {
				name = rec.name,
				fullName = rec.fullName,
				normName = norm,
				classFile = rec.classFile,
				isLeader = rec.isLeader == true,
				status = info and info.status or nil,
				reply = info and info.reply or nil,
			}
		end
	end
	table.sort(members, function(a, b)
		if a.isLeader ~= b.isLeader then return a.isLeader end
		return (a.name or "") < (b.name or "")
	end)
	local ldr = P.leaderRec
	local autoAllowed, autoReason, autoDetail = RT.canAutoReserveNow()
	local lfgActive, lfgKeys = RT.getActiveLfgDungeons()
	local matchedList = nil
	if autoReason == "dungeon" or autoReason == "lfg" then
		matchedList = RT.getEffectiveReserves(nil, true)
	end
	return {
		inGroup = P.wasInGroup == true,
		isRaid = (IsInRaid and IsInRaid() == true) or false,
		channel = getGroupChannel(),
		isLeader = P.playerIsLeader == true,
		leader = ldr,
		askedLeader = (ldr and P.askedLeaders[ldr.normName]) or nil,
		askedRules = P.askedRulesInGroup == true,
		members = members,
		autoAllowed = autoAllowed,
		autoReason = autoReason,
		autoDetail = autoDetail,
		lfgActive = lfgActive == true,
		lfgKeys = lfgKeys or {},
		matchedReserveCount = matchedList and #matchedList or RT.getActiveReserveCount(),
	}
end

local function onChatMsgWhisper(msg, sender)
	-- O(1) fast bail when no reserve whispers have been sent in this group session
	if next(P.whisperedTargets) == nil then return end
	if type(msg) ~= "string" or type(sender) ~= "string" or sender == "" then return end
	local norm = Util.normalizePlayerName(sender)
	local role = P.whisperedTargets[norm]
	if not role then
		local known = RT.lookupRoster(sender)
		if known then norm, role = known.normName, P.whisperedTargets[known.normName] end
	end
	if not role then return end

	local status = Util.classifyReserveReply(msg)
	local snippet = Util.stripEscapes(msg):match("^%s*(.-)%s*$") or ""
	if #snippet > 72 then snippet = snippet:sub(1, 69) .. "..." end

	local store = (role == "leader") and P.askedLeaders or P.notifiedMembers
	local rec = store[norm]
	if not rec then
		local roster = RT.lookupRoster(sender)
		rec = {
			name = (roster and roster.name) or Util.displayPlayerName(sender),
			fullName = (roster and roster.fullName) or sender,
			normName = norm,
			classFile = roster and roster.classFile or nil,
			sentAt = nowEpoch(),
		}
		store[norm] = rec
	end
	rec.status = status
	rec.reply = snippet

	local tag
	if status == "ok" then
		tag = "|cff47e66b[" .. L("Rezerve ONAY", "Reserve OK") .. "]|r"
	elseif status == "declined" then
		tag = "|cffff4040[" .. L("Rezerve ÇAKIŞMA", "Reserve CONFLICT") .. "]|r"
	else
		tag = "|cff68d8ff[" .. L("Rezerve Yanıt", "Reserve Reply") .. "]|r"
	end
	Core.print(string.format("%s %s: %s", tag, rec.name, snippet))
	notifyReserveChanged()
end

-- ---------------------------------------------------------------------------------------------
-- Tooltip Blacklist Warning Hook (Unit Hover)

local function appendBlacklistToTooltip(tooltip)
	if not tooltip or (tooltip.IsForbidden and tooltip:IsForbidden()) or not tooltip.AddLine or not tooltip.GetUnit then return end
	local okU, _, unit = pcall(tooltip.GetUnit, tooltip)
	if not okU or type(unit) ~= "string" or ns.isSecret(unit) then return end
	if UnitIsPlayer then
		local okP, isPl = pcall(UnitIsPlayer, unit)
		if not okP or ns.isSecret(isPl) or not isPl then return end
	end
	local nm = unitFullName(unit)
	if not nm then return end
	local guid = nil
	if UnitGUID then
		local okG, g = pcall(UnitGUID, unit)
		if okG and type(g) == "string" and not ns.isSecret(g) then guid = g end
	end
	local bl = RT.isBlacklisted(nm, guid)
	if not bl then return end
	local extra = (bl.itemName and bl.itemName ~= "") and (" — " .. bl.itemName) or ""
	tooltip:AddLine(
		"|cffff4040[Dungeon Book] " .. T(L("KARA LİSTE: ", "BLACKLIST: ")) .. "|r"
			.. T(tostring(bl.reason or "Ninja Need")) .. T(extra),
		1.0, 0.32, 0.32, true
	)
end

local function installTooltipHook()
	if P.tipHooked then return end
	P.tipHooked = true
	if TooltipDataProcessor and type(TooltipDataProcessor.AddTooltipPostCall) == "function"
		and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
		pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, function(tooltip)
			if tooltip == GameTooltip then appendBlacklistToTooltip(tooltip) end
		end)
	elseif GameTooltip and GameTooltip.HookScript then
		pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", appendBlacklistToTooltip)
	end
end

-- ---------------------------------------------------------------------------------------------
-- Event Frame & Initialization

local function initEvents()
	if P.eventFrame then return end
	local ef = CreateFrame("Frame")
	P.eventFrame = ef
	local handlers = {}

	local function on(ev, fn)
		handlers[ev] = fn
		local ok = pcall(ef.RegisterEvent, ef, ev)
		if not ok then handlers[ev] = nil end
	end

	ef:SetScript("OnEvent", function(_, event, ...)
		local fn = handlers[event]
		if not fn then return end
		if event ~= "COMBAT_LOG_EVENT_UNFILTERED" and hasSecret(...) then return end
		local ok, err = pcall(fn, ...)
		if not ok then
			Core.print("RunTracker (" .. tostring(event) .. "): " .. tostring(err))
		end
	end)

	on("PLAYER_ENTERING_WORLD", function(isLogin, isReload)
		if isLogin or isReload then RT.refreshRoster(true) end -- who is here now was here before
		RT.checkInstanceState()
	end)
	on("ZONE_CHANGED_NEW_AREA", function()
		RT.checkInstanceState()
	end)
	on("ZONE_CHANGED", function()
		if P.inDungeon then
			local run = RT.getActiveRun()
			if run and run.wings and #run.wings > 1 and (run.selectedWing or 0) == 0 then
				detectWingFromSubZone(run)
				RT.queueUIUpdate()
			end
		end
	end)
	on("PLAYER_LOGOUT", function()
		local run = RT.getActiveRun()
		if run and not run.paused then
			run.elapsed = RT.getElapsedSeconds(run)
			run.resumedAt = nil
			run.loggedOutAt = nowEpoch()
		end
		stopTicker()
	end)
	on("GROUP_ROSTER_UPDATE", function()
		RT.refreshRoster(false)
	end)
	on("CHAT_MSG_WHISPER", onChatMsgWhisper)
	on("LFG_LIST_ACTIVE_ENTRY_UPDATE", notifyReserveChanged)

	-- Detect outdoor Mage Portal / Warlock Ritual of Summoning casts (unit-filtered to "player" only, O(1))
	handlers["UNIT_SPELLCAST_SUCCEEDED"] = function(unit, arg2, arg3, _, arg5)
		if unit ~= "player" or P.inDungeon then return end
		local sid = tonumber(arg3) or tonumber(arg5) or tonumber(arg2)
		if sid and PORTAL_SUMMON_SPELLS[sid] then
			P.lastServiceCastAt = nowMono()
			notifyReserveChanged()
		end
	end
	if ef.RegisterUnitEvent then
		pcall(ef.RegisterUnitEvent, ef, "UNIT_SPELLCAST_SUCCEEDED", "player")
	else
		pcall(ef.RegisterEvent, ef, "UNIT_SPELLCAST_SUCCEEDED")
	end

	-- Boss kill events (both WoW Forever 1.60.1 and Classic Era 1.15.9)
	on("BOSS_KILL", function(encounterID, encounterName)
		RT.markBossKilled(tonumber(encounterID), nil, encounterName)
	end)
	on("ENCOUNTER_END", function(encounterID, encounterName, _, _, success)
		if success == 1 or success == true then
			RT.markBossKilled(tonumber(encounterID), nil, encounterName)
		end
	end)

	-- Handlers registered dynamically only while inside an instance
	handlers["LOOT_OPENED"] = checkLootSourcesForBoss
	handlers["PLAYER_TARGET_CHANGED"] = checkTargetForBoss
	handlers["UNIT_HEALTH"] = checkTargetForBoss
	handlers["PLAYER_REGEN_ENABLED"] = checkTargetForBoss -- the target can be read again once combat is over
	handlers["UNIT_DIED"] = function(guid)
		local npcId = RT.parseNpcIdFromGUID(guid)
		if npcId then RT.markBossKilled(nil, npcId, nil) end
	end
	handlers["UNIT_LOOT"] = function(guid, hasLoot)
		local npcId = hasLoot and RT.parseNpcIdFromGUID(guid)
		if npcId then RT.markBossKilled(nil, npcId, nil) end
	end
	handlers["COMBAT_LOG_EVENT_UNFILTERED"] = function()
		local fn = (C_CombatLog and C_CombatLog.GetCurrentEventInfo) or _G.CombatLogGetCurrentEventInfo
		if type(fn) ~= "function" then return end
		local ok, _, subEvent, _, _, _, _, _, destGUID, destName = pcall(fn)
		if ok and subEvent == "UNIT_DIED" and not ns.isSecret(destGUID) then
			local npcId = RT.parseNpcIdFromGUID(destGUID)
			if npcId then RT.markBossKilled(nil, npcId, not ns.isSecret(destName) and destName or nil) end
		end
	end

	-- Money & XP
	on("CHAT_MSG_MONEY", onMoneyChat)
	on("PLAYER_MONEY", onPlayerMoney)
	on("QUEST_TURNED_IN", onQuestTurnedIn)
	on("PLAYER_XP_UPDATE", onPlayerXPUpdate)
	on("PLAYER_LEVEL_UP", onPlayerXPUpdate)

	-- Loot Rolls (universal + Forever modern C_LootHistory + Era classic C_LootHistory)
	on("START_LOOT_ROLL", onStartLootRoll)
	on("CHAT_MSG_LOOT", onChatMsgLoot)
	if C_LootHistory and type(C_LootHistory.GetSortedInfoForDrop) == "function" then
		on("LOOT_HISTORY_UPDATE_DROP", function(encounterID, lootListKey)
			syncModernLootDrop(encounterID, lootListKey)
		end)
		on("LOOT_HISTORY_UPDATE_ENCOUNTER", function(encounterID)
			if type(C_LootHistory.GetSortedDropsForEncounter) ~= "function" then return end
			local ok, drops = pcall(C_LootHistory.GetSortedDropsForEncounter, encounterID)
			if ok and type(drops) == "table" then
				for _, d in ipairs(drops) do
					if type(d) == "table" and d.lootListKey then
						syncModernLootDrop(encounterID, d.lootListKey)
					end
				end
			end
		end)
	elseif C_LootHistory and type(C_LootHistory.GetItem) == "function" then
		on("LOOT_HISTORY_ROLL_CHANGED", function(itemIdx)
			syncClassicLootItem(itemIdx)
		end)
		on("LOOT_HISTORY_ROLL_COMPLETE", function()
			if type(C_LootHistory.GetNumItems) ~= "function" then return end
			local ok, n = pcall(C_LootHistory.GetNumItems)
			if ok and type(n) == "number" then
				for i = 1, min(n, 30) do syncClassicLootItem(i) end
			end
		end)
	end

	-- Hook ResetInstances so resetting a dungeon starts a fresh run next time you enter
	if not P.resetHooked and type(hooksecurefunc) == "function" and type(_G.ResetInstances) == "function" then
		P.resetHooked = true
		pcall(hooksecurefunc, "ResetInstances", function()
			if not P.inDungeon and RT.getActiveRun() then
				RT.archiveCurrentRun(true)
				RT.queueUIUpdate()
			end
		end)
	end
end

-- Up to 0.2.0 every Need on a Bind-on-Equip item was marked when someone else rolled Greed, and doubts counted as ninjas.
-- Those marks are looked at again; one whose item the game does not know yet is dropped, so that nobody stays accused.
local function migrateBoeMarks()
	local runs = { RT.getActiveRun() }
	for _, r in ipairs(ns.charDb and ns.charDb.runHistory or {}) do runs[#runs + 1] = r end
	for _, run in ipairs(runs) do
		if not run.suspectCount then
			for _, entry in ipairs(run.rolls or {}) do
				if entry.ninjaLevel == 1 and not entry.ninjaManual and type(entry.rolls) == "table" then recalcRollNinja(entry) end
			end
			recalcRunNinjaCount(run)
		end
	end
end

function RT.init()
	buildPatterns()
	migrateLegacyRunHistory()
	migrateBoeMarks()
	initEvents()
	installTooltipHook()
	RT.refreshRoster(true)
	RT.checkInstanceState()
end
