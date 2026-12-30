-- The best items ("BiS") of a class and spec: reads BisData.lua, finds the player's spec, and answers which items come
-- first in a slot, where they come from and where an item stands. EndgameUI.lua paints the page, UI.lua the marks on the
-- loot rows and the tooltip's lines.
local _, ns = ...

local Bis = {}
ns.Bis = Bis

local Core = ns.Core
local L = ns.L

local MAX_LEVEL = 60
local MARKED = 3 -- a loot row is marked when the item is this good or better

Bis.RANGES = { "level", "pre", "raid" }

-- How many places of a slot are true: BisData.lua holds this many of the best for every level and both factions
local SHOWN = { level = 3, pre = 5, raid = 5 }
local SHOWN_DUNGEON = { level = 2, pre = 4, raid = 4 }

local ART = "Interface\\PaperDoll\\UI-PaperDoll-Slot-"
Bis.SLOTS = {
	{ key = "HEAD", tr = "Baş", en = "Head", icon = ART .. "Head" },
	{ key = "NECK", tr = "Boyun", en = "Neck", icon = ART .. "Neck" },
	{ key = "SHOULDER", tr = "Omuz", en = "Shoulder", icon = ART .. "Shoulder" },
	{ key = "BACK", tr = "Sırt", en = "Back", icon = ART .. "Chest" },
	{ key = "CHEST", tr = "Göğüs", en = "Chest", icon = ART .. "Chest" },
	{ key = "WRIST", tr = "Bilek", en = "Wrist", icon = ART .. "Wrists" },
	{ key = "HANDS", tr = "El", en = "Hands", icon = ART .. "Hands" },
	{ key = "WAIST", tr = "Bel", en = "Waist", icon = ART .. "Waist" },
	{ key = "LEGS", tr = "Bacak", en = "Legs", icon = ART .. "Legs" },
	{ key = "FEET", tr = "Ayak", en = "Feet", icon = ART .. "Feet" },
	{ key = "FINGER", tr = "Yüzük", en = "Finger", icon = ART .. "Finger", worn = 2 },
	{ key = "TRINKET", tr = "Tılsım", en = "Trinket", icon = ART .. "Trinket", worn = 2 },
	{ key = "2H", tr = "Çift El Silah", en = "Two-Hand Weapon", icon = ART .. "MainHand" },
	{ key = "MH", tr = "Ana El", en = "Main Hand", icon = ART .. "MainHand" },
	{ key = "OH", tr = "Yan El", en = "Off Hand", icon = ART .. "SecondaryHand" },
	{ key = "RANGED", tr = "Menzilli", en = "Ranged", icon = ART .. "Ranged" },
}
local RELIC = { PALADIN = true, SHAMAN = true, DRUID = true }

function Bis.slotLabel(slot, classFile)
	if slot.key == "RANGED" and RELIC[classFile] then return L("Kalıntı", "Relic") end
	return L(slot.tr, slot.en)
end

function Bis.rangeLabel(range)
	if range == "level" then
		return string.format(L("Seviyen için (%d)", "For your level (%d)"), Core.getPlayerLevel())
	elseif range == "raid" then
		return L("Baskınlarla", "With raids")
	end
	return L("Baskın öncesi", "Before raids")
end

-- ---------------------------------------------------------------------------------------------
-- The data. An item stays a line of text until it is asked for.

local loaded = {}

local function getData()
	local which = ns.isForever and "forever" or "era"
	local data = loaded[which]
	if data == nil then
		data = false
		local make = type(ns.BIS_SOURCES) == "table" and ns.BIS_SOURCES[which]
		local ok, raw = pcall(make or function() end)
		if ok and type(raw) == "table" and type(raw.items) == "string" and type(raw.classes) == "table" then
			data = { items = {}, classes = raw.classes }
			for id, rest in raw.items:gmatch("(%d+)|([^;]*)") do data.items[tonumber(id)] = rest end
		end
		loaded[which] = data
	end
	return data or nil
end

function Bis.isAvailable()
	return getData() ~= nil
end

local function split(text, sep)
	local out = {}
	for part in (text .. sep):gmatch("([^" .. sep .. "]*)" .. "%" .. sep) do out[#out + 1] = part end
	return out
end

local function parseSource(text)
	if not text or text == "" then return nil end
	local p = split(text, "^")
	return { kind = p[1], name = p[2] ~= "" and p[2] or nil, place = p[3] ~= "" and p[3] or nil }
end

-- { id, q, ilvl, lvl, name, side = "A" | "H" | nil, raid, src, srcH }
function Bis.getItem(id)
	local data = getData()
	local rec = data and data.items[id]
	if type(rec) == "string" then
		local f = split(rec, "|")
		local fac = f[5] or ""
		rec = {
			id = id, q = tonumber(f[1]) or 3, ilvl = tonumber(f[2]) or 0, lvl = tonumber(f[3]) or 1, name = f[4],
			side = fac:match("[AH]"), raid = fac:find("R", 1, true) ~= nil,
			src = parseSource(f[6]), srcH = parseSource(f[7]),
		}
		data.items[id] = rec
	end
	return rec or nil
end

function Bis.sourceOf(item)
	return (Core.getPlayerFaction() == "Horde" and item.srcH) or item.src
end

local function dungeonOf(src)
	if not src or (src.kind ~= "d" and src.kind ~= "t") then return nil end
	return src.place
end

-- Where an item comes from, in words; and for a dungeon's drop its key, its name and the boss
function Bis.describeSource(item)
	local src = Bis.sourceOf(item)
	if not src then return L("Kaynağı henüz bilinmiyor", "Source not known yet") end
	local kind, name, place = src.kind, src.name, src.place
	local where = place and (" (" .. place .. ")") or ""
	if kind == "d" or kind == "t" then
		local loot = place and Core.getDungeonLoot(place)
		local dungeon = (loot and loot.name) or place or ""
		local from = kind == "d" and name or L("Boss dışı", "Trash")
		return from and (from .. " — " .. dungeon) or dungeon, loot and place or nil, dungeon, kind == "d" and name or nil
	elseif kind == "q" then
		return L("Görev: ", "Quest: ") .. (name or "?") .. where
	elseif kind == "r" then
		return L("İtibar: ", "Reputation: ") .. (name or place or "?")
	elseif kind == "u" then
		return L("Undermine Real satıcısı", "Undermine Real vendor")
	elseif kind == "v" then
		return L("Satıcı: ", "Vendor: ") .. (name or place or "?") .. (name and where or "")
	elseif kind == "c" then
		return L("Meslek: ", "Crafted: ") .. (name or "?")
	elseif kind == "n" then
		return L("Yaratık: ", "Creature: ") .. (name or "?") .. where
	elseif kind == "b" then
		return L("Dünya boss'u: ", "World boss: ") .. (name or place or "?")
	elseif kind == "p" then
		return L("PvP ödülü", "PvP reward") .. where
	elseif kind == "z" then
		return L("Bölge: ", "Zone: ") .. (place or name or "?")
	elseif kind == "e" then
		return L("Etkinlik: ", "Event: ") .. (name or place or "?")
	end
	return L("Dünyanın her yerinden düşer", "World drop")
end

-- ---------------------------------------------------------------------------------------------
-- Class, spec and range: what the player chose, else what the talents say

-- The specs a talent tree can mean, the likely one first (Classic Era's list has fewer)
local TREES = {
	WARRIOR = { { "arms" }, { "fury" }, { "prot" } },
	PALADIN = { { "holy" }, { "prot" }, { "ret" } },
	HUNTER = { { "ranged" }, { "ranged" }, { "melee", "ranged" } },
	ROGUE = { { "mutilate", "sinister" }, { "sinister" }, { "hemo", "backstab" } },
	PRIEST = { { "disc", "heal" }, { "holy", "heal" }, { "shadow" } },
	SHAMAN = { { "ele" }, { "enh" }, { "resto" } },
	MAGE = { { "arcane", "frost" }, { "fire" }, { "frost" } },
	WARLOCK = { { "aff", "shadow" }, { "demo", "shadow" }, { "destro", "shadow" } },
	DRUID = { { "balance" }, { "cat" }, { "resto" } },
}

local function number(v)
	return type(v) == "number" and not ns.isSecret(v) and v or nil
end

local function biggest(points)
	local best
	for i, p in ipairs(points) do
		if p > 0 and (not best or p > points[best]) then best = i end
	end
	return best
end

-- The three ways the clients have to tell in which tree most talent points are; each may be missing
local function treeFromTabs()
	local count, info = _G.GetNumTalentTabs, _G.GetTalentTabInfo
	if type(count) ~= "function" or type(info) ~= "function" then return nil end
	local points = {}
	for i = 1, number(count()) or 0 do
		local a, _, c, _, e = info(i) -- name, icon, points; newer: id, name, description, icon, points
		points[i] = number(type(a) == "string" and c or e) or 0
	end
	return biggest(points)
end

local function treeFromTraits()
	local ct, tr = _G.C_ClassTalents, _G.C_Traits
	if not (ct and tr and ct.GetActiveConfigID and tr.GetGroupDisplayInfoByTreeID) then return nil end
	local config = number(ct.GetActiveConfigID())
	local info = config and tr.GetConfigInfo(config)
	local tree = info and info.treeIDs and number(info.treeIDs[1])
	local shown = tree and tr.GetGroupDisplayInfoByTreeID(tree)
	if type(shown) ~= "table" then return nil end
	local groups = {}
	for i, d in ipairs(shown) do groups[i] = { id = d.groupID, order = number(d.orderIndex) or i, points = 0 } end
	if #groups ~= 3 then return nil end
	table.sort(groups, function(a, b) return a.order < b.order end)
	for _, nodeID in ipairs(tr.GetTreeNodes(tree) or {}) do
		local node = tr.GetNodeInfo(config, nodeID)
		local rank = node and number(node.activeRank) or 0
		if rank > 0 then
			for _, id in ipairs(node.groupIDs or {}) do
				for _, g in ipairs(groups) do
					if g.id == id then g.points = g.points + rank end
				end
			end
		end
	end
	return biggest({ groups[1].points, groups[2].points, groups[3].points })
end

local function treeFromSpec()
	local si = _G.C_SpecializationInfo
	local i = si and si.GetSpecialization and number(si.GetSpecialization())
	return i and i >= 1 and i <= 3 and i or nil
end

local function findTree()
	for _, ask in ipairs({ treeFromTabs, treeFromTraits, treeFromSpec }) do
		local ok, tree = pcall(ask)
		if ok and tree then return tree end
	end
end

local tree, treeAt
local function getTree()
	local now = GetTime and number(GetTime()) or 0
	if not treeAt or now - treeAt > 3 or now < treeAt then
		tree, treeAt = findTree(), now
	end
	return tree
end

function Bis.getSpecs(classFile)
	local data = getData()
	return data and data.classes[classFile] or {}
end

function Bis.getSpec(classFile, key)
	for _, sp in ipairs(Bis.getSpecs(classFile)) do
		if sp.key == key then return sp end
	end
end

function Bis.specLabel(spec)
	return spec and L(spec.tr, spec.en) or ""
end

local function specFromTalents(classFile)
	if classFile ~= Core.getPlayerClass() then return nil end
	local t = getTree()
	for _, key in ipairs(t and TREES[classFile] and TREES[classFile][t] or {}) do
		if Bis.getSpec(classFile, key) then return key end
	end
end

function Bis.getSpecKey(classFile)
	local saved = ns.charDb and type(ns.charDb.bisSpec) == "table" and ns.charDb.bisSpec[classFile]
	if saved and Bis.getSpec(classFile, saved) then return saved end
	local first = Bis.getSpecs(classFile)[1]
	return specFromTalents(classFile) or (first and first.key)
end

-- Choosing what the talents say anyway saves nothing, so the page still follows them after a respec
function Bis.setSpecKey(classFile, key)
	if not ns.charDb or not Bis.getSpec(classFile, key) then return end
	if type(ns.charDb.bisSpec) ~= "table" then ns.charDb.bisSpec = {} end
	ns.charDb.bisSpec[classFile] = key ~= specFromTalents(classFile) and key or nil
end

function Bis.hasRange(range)
	return range == "pre" or range == "raid" or (range == "level" and Core.getPlayerLevel() < MAX_LEVEL)
end

function Bis.getRange()
	local saved = ns.charDb and ns.charDb.bisRange
	if Bis.hasRange(saved) then return saved end
	return Bis.hasRange("level") and "level" or "pre"
end

function Bis.setRange(range)
	if ns.charDb and Bis.hasRange(range) then ns.charDb.bisRange = range end
end

-- ---------------------------------------------------------------------------------------------
-- The lists

local FLAG = { pre = "P", raid = "R" } -- worn in one of WoWSims' own gear sets of that range

-- The best items of a slot, best first: { { id, item, pick }, ... }
function Bis.getSlotItems(spec, slotKey, range, dungeonOnly)
	local line = spec and spec.slots[slotKey]
	if not line then return {} end
	local mySide = Core.getPlayerFaction() == "Alliance" and "A" or "H"
	local level = Core.getPlayerLevel()
	local limit = (dungeonOnly and SHOWN_DUNGEON or SHOWN)[range]
	local flag = FLAG[range]
	local out, rest = {}, {}
	for id, flags in line:gmatch("(%d+)(%a*)") do
		id = tonumber(id)
		local item = Bis.getItem(id)
		if item and (not item.side or item.side == mySide) then
			local pick = flag ~= nil and flags:find(flag, 1, true) ~= nil
			local dungeon = dungeonOf(Bis.sourceOf(item))
			local fits = range == "raid" or pick or not item.raid
			if range == "level" and item.lvl > level then fits = false end
			if dungeonOnly and not dungeon then fits = false end
			if dungeon and Core.isInstanceHidden(dungeon) then fits = false end
			if fits then
				local list = pick and out or rest
				list[#list + 1] = { id = id, item = item, pick = pick }
			end
		end
	end
	for _, e in ipairs(rest) do out[#out + 1] = e end
	for i = #out, limit + 1, -1 do out[i] = nil end
	return out
end

-- Where the items stand for the player's own class and spec: marks[itemID] = { { range, rank, best, pick }, ... }
local marks, marksFor
local function getAllMarks()
	local cf = Core.getPlayerClass()
	local key = cf and Bis.getSpecKey(cf)
	local spec = key and Bis.getSpec(cf, key)
	if not spec then return nil end
	local stamp = table.concat({ ns.isForever and "F" or "C", cf, key, Core.getPlayerLevel(), Core.getPlayerFaction() }, ":")
	if marksFor ~= stamp then
		marks, marksFor = {}, stamp
		for _, range in ipairs(Bis.RANGES) do
			if Bis.hasRange(range) then
				for _, slot in ipairs(Bis.SLOTS) do
					for rank, e in ipairs(Bis.getSlotItems(spec, slot.key, range)) do
						local list = marks[e.id] or {}
						marks[e.id] = list
						local last = list[#list]
						if not last or last.range ~= range then
							list[#list + 1] = { range = range, rank = rank, best = rank <= (slot.worn or 1), pick = e.pick }
						elseif rank < last.rank then -- a one-hand weapon stands in both hands' lists: the better place counts
							last.rank, last.best, last.pick = rank, rank <= (slot.worn or 1), e.pick
						end
					end
				end
			end
		end
	end
	return marks, spec
end

function Bis.getMarks(itemID)
	local all, spec = getAllMarks()
	return all and all[itemID], spec
end

-- "[BiS]" for the best, "[BiS 2]" and "[BiS 3]" after it; nil for the rest and when the player switched the marks off
function Bis.rowTag(itemID)
	if ns.db and ns.db.bisMarks == false then return nil end
	local top
	for _, m in ipairs(Bis.getMarks(itemID) or {}) do
		if not top or m.rank < top.rank then top = m end
	end
	if not top or top.rank > MARKED then return nil end
	if top.best then return "|cffffd700[BiS]|r" end
	return "|cffd2a45c[BiS " .. top.rank .. "]|r"
end

function Bis.tipLines(itemID)
	if ns.db and ns.db.bisMarks == false then return {} end
	local list, spec = Bis.getMarks(itemID)
	local out = {}
	for _, m in ipairs(list or {}) do
		local line = string.format(L("BiS, %s: %s %d. sırada", "BiS, %s: %s #%d"), Bis.specLabel(spec), Bis.rangeLabel(m.range), m.rank)
		out[#out + 1] = m.pick and (line .. L(" (WoWSims seti)", " (WoWSims set)")) or line
	end
	return out
end
