-- Pure Lua unit tests for DungeonBookForever (Data.lua + DungeonLoot.lua)
local dir = "%DIR%"

local function loadAddon(isForever)
	_G.GetBuildInfo = function() return isForever and "1.60.1" or "1.15.9", "1", "Jan 1 2026", isForever and 16001 or 11509 end
	_G.GetLocale = function() return "enUS" end
	local ns = {}
	local fn1 = assert(loadfile(dir .. "/Data.lua"))
	fn1("DungeonBookForever", ns)
	local fn2 = assert(loadfile(dir .. "/DungeonLoot.lua"))
	fn2("DungeonBookForever", ns)
	local fn3 = assert(loadfile(dir .. "/DungeonQuests.lua"))
	fn3("DungeonBookForever", ns)
	local fn4 = assert(loadfile(dir .. "/EndgameData.lua"))
	fn4("DungeonBookForever", ns)
	return ns
end

local function eq(a, b, msg)
	if a ~= b then error((msg or "assert failed") .. ": got " .. tostring(a) .. ", want " .. tostring(b), 2) end
end

local function ok(cond, msg)
	if not cond then error(msg or "assertion failed", 2) end
end

-- 1. Client detection & Turkish transliteration
local nsF = loadAddon(true)
ok(nsF.isForever and not nsF.isClassicEra, "Forever client detection")
eq(nsF.T("Şehirdeki Ğüçlü Işık"), "Sehirdeki Güçlü Isik", "ASCII transliteration")
nsF.realLetters = true
eq(nsF.T("Şehirdeki Ğüçlü Işık"), "Şehirdeki Ğüçlü Işık", "realLetters preserves UTF-8")
nsF.realLetters = false

-- 2. Localization helper
nsF.lang = "en"
eq(nsF.L("Zindan", "Dungeon"), "Dungeon", "EN localization")
nsF.lang = "tr"
eq(nsF.L("Zindan", "Dungeon"), "Zindan", "TR localization")

-- 3. Util math & color helpers
eq(nsF.Util.formatCoords(0.425, 0.717), "42.5, 71.7", "formatCoords")
eq(nsF.Util.formatDistance(100, false), "100 yd", "yards formatting")
eq(nsF.Util.formatDistance(100, true), "91 m", "metric formatting")
ok(nsF.Util.isLowLevelQuest(20, 60), "low level quest true")
ok(not nsF.Util.isLowLevelQuest(55, 60), "high level quest false")
local r, g, b = nsF.Util.levelColor(13, 18, 60)
eq(r, 0.62, "trivial dungeon grey")

-- 4. Loot tables & 37 verified Blizzard LoadingScreen FileDataIDs
local fLoot = nsF.DUNGEON_LOOT_SOURCES.forever()
local fCount = 0
for key in pairs(fLoot) do
	fCount = fCount + 1
	ok(type(nsF.DUNGEON_ART[key]) == "number" and nsF.DUNGEON_ART[key] > 0, "missing art FileDataID for Forever key: " .. key)
end
eq(fCount, 37, "Forever dungeon loot count")

local nsC = loadAddon(false)
ok(nsC.isClassicEra and not nsC.isForever, "Classic Era client detection")
local cLoot = nsC.DUNGEON_LOOT_SOURCES.era()
local cCount = 0
for key, raw in pairs(cLoot) do
	cCount = cCount + 1
	ok(not raw.foreverOnly, "Era table must not contain foreverOnly: " .. key)
	ok(type(nsC.DUNGEON_ART[key]) == "number" and nsC.DUNGEON_ART[key] > 0, "missing art FileDataID for Era key: " .. key)
end
eq(cCount, 26, "Classic Era dungeon loot count")

-- A file of AllTheThings the build tool cannot read must not leave a dungeon empty without a word
local function emptyOnes(loot)
	local out = {}
	for key, raw in pairs(loot) do
		local n = #(raw.bosses or {})
		for _, w in ipairs(raw.wings or {}) do n = n + #(w.bosses or {}) end
		if n == 0 then out[#out + 1] = key end
	end
	table.sort(out)
	return table.concat(out, ", ")
end
eq(emptyOnes(fLoot), "", "Forever dungeons without a boss")
eq(emptyOnes(cLoot), "", "Classic Era dungeons without a boss")

-- The two raids of WoW Forever, as full as AllTheThings has them since its commit db47e08eae
local function drops(list, itemID)
	return (";" .. (list or "")):find(";" .. itemID .. "|", 1, true) ~= nil
end
local function bossDrops(key, boss, itemID)
	for _, b in ipairs(fLoot[key].bosses) do
		if b.n == boss then return drops(b.s, itemID) end
	end
	error("no boss " .. boss .. " in " .. key)
end
ok(bossDrops("hyjalsummit", "Nythus the Dreambound", 278441), "Dreamless Sky Epaulets drop from Nythus")
ok(not bossDrops("hyjalsummit", "Gharalis the Abyssal", 278441), "Dreamless Sky Epaulets do not drop from Gharalis")
ok(bossDrops("hyjalsummit", "The Wild King", 278478), "Temerabor drops from The Wild King")
ok(drops(fLoot.barrowdeeps.t, 279310) and drops(fLoot.hyjalsummit.t, 279310), "Plans: Greenhammer drop in both raids")

-- 5. Pure RunTracker utility helpers (duration, compact numbers, escapes, names, GlobalString patterns)
eq(nsF.Util.formatDuration(0), "00:00", "formatDuration 0")
eq(nsF.Util.formatDuration(75), "01:15", "formatDuration 75s")
eq(nsF.Util.formatDuration(3661), "1:01:01", "formatDuration >1h")
eq(nsF.Util.formatCompactNumber(850), "850", "compact <1k")
eq(nsF.Util.formatCompactNumber(14240), "14.2k", "compact 10k+")
eq(nsF.Util.formatCompactNumber(1250000), "1.25M", "compact 1M+")
eq(nsF.Util.stripEscapes("|cff0070dd|Hitem:5191|h[Cruel Barb]|h|r"), "[Cruel Barb]", "stripEscapes")
eq(nsF.Util.normalizePlayerName("Grom-Firemaw"), "grom", "normalizePlayerName strips realm")
eq(nsF.Util.classifyReserveReply("no problem!"), "ok", "'no problem' is a yes")
eq(nsF.Util.classifyReserveReply("no worries"), "ok", "'no worries' is a yes")
eq(nsF.Util.classifyReserveReply("no"), "declined", "'no' is a no")
ok(nsF.Util.classifyReserveReply("i reserved that already") ~= "ok", "'i reserved that already' is no yes")
ok(not nsF.Util.formatLootRulesMessage("leader", {}):find("|", 1, true), "Loot rules have no lone '|'")
eq(nsF.Util.normalizePlayerName("Elara Moonblade"), "elara moonblade", "normalizePlayerName keeps Forever surname")

local pat1, ord1 = nsF.Util.formatToPattern("Need Roll - %d for %s by %s")
local m1 = nsF.Util.matchGlobalFormat("Need Roll - 87 for [Cruel Barb] by SneakyMage", pat1, ord1)
ok(m1 ~= nil, "matchGlobalFormat sequential")
eq(m1[1], "87", "roll number")
eq(m1[2], "[Cruel Barb]", "item link")
eq(m1[3], "SneakyMage", "player name")

local pat2, ord2 = nsF.Util.formatToPattern("%2$s won: %1$s (%3$d)")
local m2 = nsF.Util.matchGlobalFormat("Hero won: [Helm] (95)", pat2, ord2)
ok(m2 ~= nil, "matchGlobalFormat positional")
eq(m2[1], "[Helm]", "positional arg 1")
eq(m2[2], "Hero", "positional arg 2")
eq(m2[3], "95", "positional arg 3")

-- 6. Verified boss 2D portrait displayIDs, encounterIDs, and instance MapIDs
local fDisp, fEnc, fInst = 0, 0, 0
for key, raw in pairs(fLoot) do
	if raw.instID then
		fInst = fInst + 1
		eq(nsF.INSTANCE_TO_KEY[raw.instID], key, "INSTANCE_TO_KEY mismatch for " .. key)
	end
	local function countBosses(blist)
		for _, b in ipairs(blist or {}) do
			if type(b.d) == "number" and b.d > 0 then fDisp = fDisp + 1 end
			if type(b.e) == "number" and b.e > 0 then fEnc = fEnc + 1 end
		end
	end
	countBosses(raw.bosses)
	for _, w in ipairs(raw.wings or {}) do countBosses(w.bosses) end
end
eq(fInst, 37, "All 37 Forever dungeons have verified instID")
ok(fDisp >= 340, "Forever boss portrait displayIDs populated (" .. tostring(fDisp) .. ")")
ok(fEnc >= 280, "Forever DungeonEncounter IDs populated (" .. tostring(fEnc) .. ")")

local cDisp, cEnc = 0, 0
for _, raw in pairs(cLoot) do
	local function countBosses(blist)
		for _, b in ipairs(blist or {}) do
			if type(b.d) == "number" and b.d > 0 then cDisp = cDisp + 1 end
			if type(b.e) == "number" and b.e > 0 then cEnc = cEnc + 1 end
		end
	end
	countBosses(raw.bosses)
	for _, w in ipairs(raw.wings or {}) do countBosses(w.bosses) end
end
ok(cDisp >= 240, "Classic Era boss portrait displayIDs populated (" .. tostring(cDisp) .. ")")
ok(cEnc >= 190, "Classic Era DungeonEncounter IDs populated (" .. tostring(cEnc) .. ")")

-- 7. Built-in MIT DungeonQuests catalog verification (Forever + Classic Era)
local function verifyQuestCatalog(cat, label, minDungeons, minQuests)
	ok(type(cat) == "table" and type(cat.dungeons) == "table", label .. " catalog table present")
	local dCount, qCount = 0, 0
	for dKey, list in pairs(cat.dungeons) do
		ok(type(list) == "table" and #list > 0, label .. " non-empty dungeon: " .. dKey)
		dCount = dCount + 1
		for _, q in ipairs(list) do
			ok(type(q.id) == "number" and q.id > 0, label .. " valid quest id in " .. dKey)
			ok(type(q.n) == "string" and q.n ~= "", label .. " valid quest name in " .. dKey)
			ok(q.f == nil or q.f == "A" or q.f == "H", label .. " valid faction in " .. dKey)
			if q.m ~= nil then
				ok(type(q.x) == "number" and q.x > 0 and q.x <= 1 and type(q.y) == "number" and q.y > 0 and q.y <= 1,
					label .. " valid outdoor coords for quest " .. tostring(q.id))
			end
			qCount = qCount + 1
		end
	end
	ok(dCount >= minDungeons, label .. " dungeon quest coverage (" .. tostring(dCount) .. ")")
	ok(qCount >= minQuests, label .. " total quests (" .. tostring(qCount) .. ")")
	return dCount, qCount
end

local fCat = nsF.DUNGEON_QUEST_SOURCES.forever()
local fQD, fQ = verifyQuestCatalog(fCat, "Forever", 36, 600)
ok(fCat.dungeons.ragefirechasm and #fCat.dungeons.ragefirechasm >= 8, "Forever Ragefire Chasm has >= 8 built-in quests")
ok(fCat.dungeons.hallofthanes and #fCat.dungeons.hallofthanes >= 5, "Forever Hall of Thanes has >= 5 built-in quests")
ok(fCat.dungeons.ruinsoflordaeron and #fCat.dungeons.ruinsoflordaeron >= 10, "Forever Ruins of Lordaeron has >= 10 built-in quests")

local cCat = nsC.DUNGEON_QUEST_SOURCES.era()
local cQD, cQ = verifyQuestCatalog(cCat, "Classic Era", 26, 480)
ok(cCat.dungeons.ragefirechasm and #cCat.dungeons.ragefirechasm >= 8, "Era Ragefire Chasm has >= 8 built-in quests")
ok(cCat.dungeons.scholomance and #cCat.dungeons.scholomance >= 20, "Era Scholomance has >= 20 built-in quests")
for label, cat in pairs({ Forever = fCat, Era = cCat }) do
	local summaries, maxwell = 0, nil
	for _, list in pairs(cat.dungeons) do
		for _, q in ipairs(list) do
			if q.o then
				summaries = summaries + 1
				ok(#q.o <= 92 and not q.o:find(",...", 1, true), label .. ": a summary fits its line: " .. q.o)
			end
			if q.id == 5081 then maxwell = q.o end
		end
	end
	ok(summaries >= 300, label .. " quests that say what to do: " .. summaries)
	eq(maxwell, "War Master Voone slain, Highlord Omokk slain, Overlord Wyrmthalak slain", label .. ": a summary names every objective, not only two")
end

-- 8. Observed boss item drops (Efficient Games CC BY 4.0) & non-SoD DungeonEncounter IDs
local function countDropRates(tbl)
	local hits = 0
	local function scan(blist)
		for _, b in ipairs(blist or {}) do
			for ent in (b.s or ""):gmatch("[^;]+") do
				local _, _, _, _, _, rest = ent:match("^(%d+)|(%d+)|(%d+)|([^|]*)|([^|]*)(.*)$")
				if rest and rest ~= "" then
					local _, d, n = rest:match("^|(%d*)|(%d+)/(%d+)$")
					if d then
						ok(tonumber(d) > 0 and tonumber(d) <= tonumber(n) and tonumber(n) >= 3, "Recorded drops make sense: " .. ent)
						hits = hits + 1
					end
				end
			end
		end
	end
	for _, raw in pairs(tbl) do
		scan(raw.bosses)
		for _, w in ipairs(raw.wings or {}) do scan(w.bosses) end
	end
	return hits
end
local fRates = countDropRates(fLoot)
local cRates = countDropRates(cLoot)
ok(fRates >= 750, "Forever observed boss drop rates populated (" .. tostring(fRates) .. ")")
eq(cRates, 0, "Classic Era has none: they were recorded on Forever")
ok(fLoot.ragefirechasm.bosses[2].s:find("14145|2|18|Main Hand|Cursed Felblade||", 1, true) ~= nil, "RFC Cursed Felblade has observed drop rate")

-- 9. Item Reserve templates, reply classification, and Party/Raid Loot Rules formatting
local Util = nsF.Util
local fakeLink = "|cff0070dd|Hitem:11815::::::::60:::::::|h[Hand of Justice]|h|r"
local msgWithBoss = Util.formatReserveTemplate(
	nsF.DEFAULTS.reserveLeaderTemplate, fakeLink, "Emperor Dagran Thaurissan", "Blackrock Depths", "[Hand of Justice]"
)
ok(msgWithBoss:find(fakeLink, 1, true) ~= nil, "Reserve template preserves real Blizzard item link")
ok(msgWithBoss:find("(Emperor Dagran Thaurissan)", 1, true) ~= nil, "Reserve template includes boss name")
ok(#msgWithBoss <= 250, "Reserve template stays under 250 bytes")

local msgNoBoss = Util.formatReserveTemplate(
	nsF.DEFAULTS.reserveLeaderTemplate, "[Hand of Justice]", "", "", "[Hand of Justice]"
)
ok(msgNoBoss:find("()", 1, true) == nil, "Empty boss cleanly removes empty parentheses")
ok(msgNoBoss:find("[Hand of Justice]", 1, true) ~= nil, "Empty boss still keeps item text")

local hugeLinks = string.rep(fakeLink .. ", ", 5)
local msgSafe = Util.formatReserveTemplate(
	nsF.DEFAULTS.reserveLeaderTemplate, hugeLinks, "Boss A / Boss B", "", "[Hand of Justice], [Savage Gladiator Chain]"
)
ok(#msgSafe <= 250, "Oversized linked message falls back cleanly under 250 bytes")
ok(msgSafe:find("|Hitem:", 1, true) == nil, "Fallback uses plain names instead of slicing inside hyperlink")

eq(Util.classifyReserveReply("sure np, all good!"), "ok", "Positive English reply classified as ok")
eq(Util.classifyReserveReply("Tamam uyar bana"), "ok", "Positive Turkish reply classified as ok")
eq(Util.classifyReserveReply("sorry no, I need it too"), "declined", "Conflict reply classified as declined")
eq(Util.classifyReserveReply("olmaz bana lazım"), "declined", "Turkish conflict reply classified as declined")
eq(Util.classifyReserveReply("which boss drops that?"), "replied", "Neutral question classified as replied")

local rulesLeader = Util.formatLootRulesMessage("leader", {
	spec = "ms_os", boe = "equip_greed", chest = "roll", style = "full",
	hrItemLinked = fakeLink, hrItemPlain = "[Hand of Justice]", hrBoss = "Emperor Dagran Thaurissan",
})
ok(rulesLeader:find("MS > OS", 1, true) ~= nil, "Leader rules include MS > OS")
ok(rulesLeader:find("BoEs:", 1, true) ~= nil, "Leader rules include BoE policy")
ok(rulesLeader:find("Chests: /roll", 1, true) ~= nil, "Leader rules include chest policy")
ok(rulesLeader:find(fakeLink, 1, true) ~= nil, "Leader rules preserve real item link via compact fallback")
ok(#rulesLeader <= 250, "Leader rules stay under 250 bytes")

local rulesMsOs = Util.formatLootRulesMessage("leader", { spec = "ms_os_need", boe = "all_need", chest = "rogue_locked", style = "boss_rush" })
ok(rulesMsOs:find("MS + OS Need", 1, true) ~= nil, "MS + OS Need preset formatted")
ok(rulesMsOs:find("All Need", 1, true) ~= nil, "BoE All Need preset formatted")

local askNoHr = Util.formatLootRulesMessage("member", {})
ok(askNoHr:find("MS > OS", 1, true) ~= nil and askNoHr:find("MS + OS", 1, true) ~= nil, "Member ask covers MS > OS vs MS + OS")
local askWithHr = Util.formatLootRulesMessage("member", { hrItemLinked = fakeLink, hrItemPlain = "[Hand of Justice]", hrBoss = "Emperor Dagran Thaurissan" })
ok(askWithHr:find(fakeLink, 1, true) ~= nil and askWithHr:find("reserve", 1, true) ~= nil, "Member ask with HR includes item link and reserve ask")
ok(#askWithHr <= 250, "Member ask stays under 250 bytes")

-- 9. EndgameData.lua verification (Tarnished Undermine Real + Tier Sets + 29-step T0.5 Chain + T1 Tokens)
local ur = nsF.UNDERMINE_REALS
ok(type(ur) == "table" and ur.currencyID == 3469, "UNDERMINE_REALS has verified currencyID 3469")
eq(#ur.vendorItems, 36, "Pix Xizzix has all 36 Undermine Real items")
eq(#ur.dailyDungeons, 8, "Daily Reals covers all 8 high-level dungeons")
local dailyBosses = 0
for _, dd in ipairs(ur.dailyDungeons) do dailyBosses = dailyBosses + #dd.bosses end
eq(dailyBosses, 74, "Daily Reals tracks all 74 daily boss lockouts")
eq(#ur.weeklyQuests, 5, "Weekly + intro Reals quests present")

local td = nsF.TIER_SETS_DATA
eq(#td.t05Chain.forever, 29, "Forever Tier 0.5 quest chain has all 29 steps")
eq(#td.t05Chain.era, 29, "Classic Era Tier 0.5 quest chain has all 29 steps")
eq(#td.t1Tokens.slots, 6, "Forever Tier 1 tokens cover all 6 armor slots")
for _, cls in ipairs(nsF.CLASS_ORDER) do
	local fSets = td.forever[cls]
	local eSets = td.era[cls]
	ok(type(fSets) == "table" and #fSets >= 3, "Forever has Tier 0 + 0.5 + 1 for " .. cls)
	ok(type(eSets) == "table" and #eSets >= 4, "Era has Tier 0 + 0.5 + 1 + 2 for " .. cls)
	eq(#fSets[1].items, 8, "Tier 0 has 8 pieces for " .. cls)
	ok(fSets[1].items[1].dk ~= nil, "Tier 0 Head has cross-referenced dungeon source for " .. cls)
end

-- 10. "Quest (NPC)" writes a shared name once
eq(nsF.Util.withGiver("Yuka Screwspigot", "Yuka Screwspigot"), "Yuka Screwspigot", "A quest named after its NPC has the name once")
eq(nsF.Util.withGiver("Dark Iron Legacy", "Franclorn Forgewright"), "Dark Iron Legacy (Franclorn Forgewright)", "Other quests name their NPC")
eq(nsF.Util.withGiver("Dark Iron Legacy", nil), "Dark Iron Legacy", "No NPC, no brackets")

-- 11. Edit Mode's magnets (Snap.lua) & minimal Run HUD number formatting
eq(nsF.Util.formatNumberWithCommas(0), "0", "formatNumberWithCommas(0)")
eq(nsF.Util.formatNumberWithCommas(1597), "1,597", "formatNumberWithCommas(1597)")
eq(nsF.Util.formatNumberWithCommas(24650), "24,650", "formatNumberWithCommas(24650)")
eq(nsF.Util.formatNumberWithCommas(125000), "125.0k", "formatNumberWithCommas(125000) compacts huge values")
do
	local nsS = {}
	assert(loadfile(dir .. "/Snap.lua"))("DungeonBookForever", nsS)
	local d, line = nsS.Snap.axis(803, 1127, 1920, nil, {}, 8)
	ok(d == -5 and line == 960, "The middle of the screen draws a window 5 px beside it")
	eq(nsS.Snap.axis(700, 1000, 1920, nil, {}, 8), nil, "Nothing near: it stays")
	d = nsS.Snap.find({ l = 505, r = 805, b = 400, t = 600 }, { w = 1920, h = 1080, boxes = { { l = 200, r = 500, b = 300, t = 700 } } })
	eq(d, -5, "It lands against the window beside it")
end

print("UNIT OK (" .. fCount .. " Forever / " .. cCount .. " Era dungeons; " .. fDisp .. "/" .. cDisp .. " 2D boss portraits; " .. fRates .. "/" .. cRates .. " recorded drops; " .. fQ .. "/" .. cQ .. " built-in quests across " .. fQD .. "/" .. cQD .. " dungeons; " .. #ur.vendorItems .. " Real items / " .. dailyBosses .. " daily bosses / 29 T0.5 steps)")
