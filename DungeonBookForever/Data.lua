local ADDON, ns = ...

ns.VERSION = "0.3.1"
ns.LOGO = "Interface\\AddOns\\DungeonBookForever\\Media\\Logo"

-- Client detection: WoW Forever (Camelot, interface 16000..20499) vs Classic Era (115xx)
local _, _, _, buildInterface = (GetBuildInfo or function() return "", "", "", 16001 end)()
ns.interfaceVersion = tonumber(buildInterface) or 16001
ns.isForever = (WOW_PROJECT_CAMELOT and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT)
	or (ns.interfaceVersion >= 16000 and ns.interfaceVersion <= 20499)
ns.isClassicEra = not ns.isForever

-- Safe secret value check (Retail 12 / Forever 1.60+)
function ns.isSecret(v)
	return type(issecretvalue) == "function" and issecretvalue(v) or false
end

-- Game fonts (Friz Quadrata) lack ş, ğ, ı, Ş, Ğ, İ; map them to s, g, i unless realLetters is on (/dbf letters).
local LETTERS = {
	["\196\177"] = "i", ["\196\176"] = "I", -- ı İ
	["\196\159"] = "g", ["\196\158"] = "G", -- ğ Ğ
	["\197\159"] = "s", ["\197\158"] = "S", -- ş Ş
}
ns.realLetters = false
function ns.T(s)
	if type(s) ~= "string" or ns.realLetters then return s end
	return (s:gsub("[\196\197][\128-\191]", LETTERS))
end

-- Interface language: Turkish on a Turkish client, English everywhere else (/dbf lang tr switches; saved).
ns.lang = (GetLocale and GetLocale() == "trTR") and "tr" or "en"
function ns.L(tr, en)
	if ns.lang == "tr" or en == nil then return tr end
	return en
end
function ns.isTr()
	return ns.lang == "tr"
end

-- SavedVariables defaults (account-wide: DungeonBookForeverDB)
ns.DEFAULTS = {
	lang = ns.lang,
	realLetters = false,
	showMinimapButton = true,
	minimapAngle = 160,
	dungeonGuidePoint = nil,
	dungeonGuideShowLow = false,
	dungeonGuideView = "cards",
	dungeonFavs = {},
	dungeonTrackerPoint = nil,
	dungeonTrackerScale = 1,
	dungeonTrackerWhen = "always",
	dungeonTrackerMinimized = false,
	dungeonTrackerShowDone = false,
	dungeonTrackerShowRewards = false,
	dungeonTrackerCollapsed = {},
	hideLowLevelQuests = false,
	runHudAutoOpen = true,
	runHudPoint = nil,
	runHudScale = 1,
	runHudWhen = "always",
	editPlaces = {},
	runHudExpanded = false,
	runHudIncludeVendor = true,
	ninjaList = {},
	ninjaAlert = true,
	reserveAutoLeaderWhisper = false,
	reserveAutoDungeonLfgOnly = true,
	reserveAutoPartyAnnounce = false,
	reserveAutoMemberWhisper = false,
	reserveAutoAskRules = false,
	lootRuleSpec = "ms_os",
	lootRuleBoe = "equip_greed",
	lootRuleChest = "roll",
	lootRuleRunStyle = "full",
	reserveLeaderTemplate = "Hi! Quick heads up: I formed this group mainly for {item} ({boss}) and have it reserved. Is that okay with you?",
	reserveMemberTemplate = "Hi! I'm joining mainly for {item} ({boss}) - would you be okay with reserving it for me?",
	reservePartyTemplate = "[Reserve] Reserved item(s) for this run: {item} ({boss}). Let me know if that works for everyone!",
	lootOnlyForMe = false,
	realsCompact = false,
	tiersCompact = false,
	bisDungeonOnly = false,
	bisMarks = true,
}

-- Per-character SavedVariables defaults (DungeonBookForeverCharDB)
ns.CHAR_DEFAULTS = {
	trackedDungeon = nil,
	activeRun = nil,
	runHistory = {},
	reserves = {},
	itemFavs = {},
	bisSpec = {}, -- [classFile] = the spec chosen on the BiS page; none: the talents decide
}

-- Pure math, coordinate & difficulty color helpers (unit-testable outside WoW)
local Util = {}
ns.Util = Util

local floor, sqrt = math.floor, math.sqrt

function Util.formatCoords(nx, ny)
	if not nx or not ny then return "--, --" end
	return string.format("%.1f, %.1f", nx * 100, ny * 100)
end

function Util.estimateYards(px, py, tx, ty, worldW, worldH)
	if not px or not py or not tx or not ty then return nil end
	local w = (worldW and worldW > 0) and worldW or 3200
	local h = (worldH and worldH > 0) and worldH or 2133
	local dx = (tx - px) * w
	local dy = (ty - py) * h
	return floor(sqrt(dx * dx + dy * dy) + 0.5)
end

function Util.formatDistance(yards, isTr)
	if type(yards) ~= "number" or yards < 0 then return nil end
	if isTr then
		local meters = floor(yards * 0.9144 + 0.5)
		if meters >= 1000 then
			return string.format("%.1f km", meters / 1000)
		end
		return tostring(meters) .. " m"
	else
		if yards >= 1000 then
			return string.format("%.1fk yd", yards / 1000)
		end
		return tostring(floor(yards + 0.5)) .. " yd"
	end
end

function Util.questGreenRange(playerLvl)
	local pl = playerLvl or 60
	if pl <= 5 then
		return 5
	elseif pl <= 39 then
		return floor(pl / 10) + 5
	elseif pl <= 49 then
		return 9
	elseif pl <= 59 then
		return 11
	else
		return 12
	end
end

function Util.isLowLevelQuest(questLvl, playerLvl, greenRange)
	if type(questLvl) ~= "number" or questLvl <= 0 then return false end
	local pl = playerLvl or 60
	if pl <= 5 then return false end
	local gr = (type(greenRange) == "number" and greenRange > 0) and greenRange or Util.questGreenRange(pl)
	return questLvl <= (pl - gr)
end

function Util.questDifficultyColor(questLvl, playerLvl, greenRange)
	if type(questLvl) ~= "number" or questLvl <= 0 then
		return 1.00, 0.82, 0.00
	end
	local pl = playerLvl or 60
	local diff = questLvl - pl
	if diff >= 5 then
		return 1.00, 0.18, 0.18
	elseif diff >= 3 then
		return 1.00, 0.50, 0.25
	elseif diff >= -2 then
		return 1.00, 0.88, 0.10
	elseif not Util.isLowLevelQuest(questLvl, pl, greenRange) then
		return 0.25, 0.80, 0.25
	else
		return 0.62, 0.62, 0.62
	end
end

function Util.levelColor(minLvl, maxLvl, playerLvl)
	if not minLvl or not maxLvl then return 0.9, 0.85, 0.65 end
	local pl = playerLvl or 60
	if pl >= maxLvl + 5 then
		return 0.62, 0.62, 0.62 -- grey (trivial)
	elseif pl >= maxLvl then
		return 0.25, 0.85, 0.25 -- green
	elseif pl >= minLvl - 2 then
		return 1.00, 0.82, 0.15 -- yellow
	elseif pl >= minLvl - 5 then
		return 1.00, 0.50, 0.15 -- orange
	else
		return 0.95, 0.25, 0.25 -- red
	end
end

function Util.formatDuration(sec)
	local s = floor(math.max(0, tonumber(sec) or 0))
	local h = floor(s / 3600)
	local m = floor((s % 3600) / 60)
	local r = s % 60
	if h > 0 then
		return string.format("%d:%02d:%02d", h, m, r)
	end
	return string.format("%02d:%02d", m, r)
end

function Util.formatCompactNumber(n)
	local v = tonumber(n) or 0
	if v >= 1000000 then
		return string.format("%.2fM", v / 1000000)
	elseif v >= 10000 then
		return string.format("%.1fk", v / 1000)
	elseif v >= 1000 then
		return string.format("%.2fk", v / 1000)
	end
	return tostring(floor(v + 0.5))
end

function Util.formatNumberWithCommas(n)
	local v = floor(math.max(0, tonumber(n) or 0) + 0.5)
	if v >= 100000 then
		return Util.formatCompactNumber(v)
	end
	local s = tostring(v)
	if #s <= 3 then return s end
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return out
end

function Util.stripEscapes(s)
	if type(s) ~= "string" then return "" end
	local out = s
	out = out:gsub("|c%x%x%x%x%x%x%x%x", "")
	out = out:gsub("|r", "")
	out = out:gsub("|H[^|]*|h([^|]*)|h", "%1")
	out = out:gsub("|T[^|]*|t", "")
	out = out:gsub("|A[^|]*|a", "")
	return out
end

-- A realm the way chat writes it behind a name: no spaces, no hyphens.
function Util.realmWord(realm)
	return type(realm) == "string" and (realm:gsub("[%s%-]", "")) or ""
end

local function ownRealmWord()
	local fn = _G.GetRealmName
	return Util.realmWord(type(fn) == "function" and fn() or "")
end

-- The name as chat and /ignore want it, from UnitName's two values. The second one is a surname on WoW Forever
-- ("First Surname") and a realm on Classic Era ("Name-Realm", our own realm left out).
function Util.joinUnitName(first, second)
	if type(first) ~= "string" or first == "" then return nil end
	if type(second) ~= "string" or second == "" then return first end
	local own = ownRealmWord()
	if own ~= "" and Util.realmWord(second) == own then return first end
	if ns.isForever then
		return second:find("-", 1, true) and first or (first .. " " .. second)
	end
	return first .. "-" .. Util.realmWord(second)
end

-- Trims a name and drops our own realm (on WoW Forever, any realm). Another realm stays: that is another player.
function Util.displayPlayerName(name)
	if type(name) ~= "string" then return "" end
	local clean = name:match("^%s*(.-)%s*$") or ""
	local first, realm = clean:match("^([^%-]+)%-(.+)$")
	if first then
		local own = ownRealmWord()
		if ns.isForever or own == "" or Util.realmWord(realm) == own then
			clean = first:match("^%s*(.-)%s*$") or first
		end
	end
	return clean
end

-- The key of an account-wide player list: on Classic Era the same name on another realm is another player.
function Util.playerListKey(name)
	local norm = Util.normalizePlayerName(name)
	if norm == "" or ns.isForever or norm:find("-", 1, true) then return norm end
	local own = ownRealmWord()
	return own ~= "" and (norm .. "-" .. own:lower()) or norm
end

-- "Quest (NPC)"; some quests carry the name of their NPC, and that name is written once
function Util.withGiver(title, giver)
	if not giver or giver == "" or giver == title then return title end
	return title .. " (" .. giver .. ")"
end

-- A lone "|" makes the game refuse a chat line; links and colours keep theirs.
function Util.chatSafe(msg)
	if type(msg) ~= "string" then return "" end
	return (msg:gsub("|(%s)", "/%1"):gsub("|$", "/"))
end

function Util.normalizePlayerName(name)
	local clean = Util.displayPlayerName(name)
	return clean:lower()
end

-- Convert a Blizzard GlobalString (e.g. "Need Roll - %d for %s by %s" or "%1$s won: %2$s")
-- into a Lua pattern and capture-argument index order. Pure Lua, unit-testable.
function Util.formatToPattern(fmt)
	if type(fmt) ~= "string" or fmt == "" then return nil, nil end
	local order = {}
	local seq = 0
	local parts = {}
	local pos = 1
	local len = #fmt
	local function escapeLiteral(s)
		return (s:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
	end
	while pos <= len do
		local a, b, idxStr, spec = fmt:find("%%(%d*)%$?([sd])", pos)
		if not a then
			parts[#parts + 1] = escapeLiteral(fmt:sub(pos))
			break
		end
		if a > pos then
			parts[#parts + 1] = escapeLiteral(fmt:sub(pos, a - 1))
		end
		seq = seq + 1
		local idx = (idxStr ~= "" and tonumber(idxStr)) or seq
		order[#order + 1] = idx
		if spec == "d" then
			parts[#parts + 1] = "(%d+)"
		else
			parts[#parts + 1] = "(.+)"
		end
		pos = b + 1
	end
	return "^" .. table.concat(parts) .. "$", order
end

function Util.matchGlobalFormat(msg, pat, order)
	if not msg or not pat then return nil end
	local caps = { msg:match(pat) }
	if #caps == 0 then return nil end
	if not order or #order == 0 then return caps end
	local out = {}
	for i = 1, #order do
		out[order[i]] = caps[i]
	end
	return out
end

-- Format an item-reserve whisper/party template cleanly without slicing inside Blizzard hyperlinks.
function Util.formatReserveTemplate(tpl, itemText, bossText, dungeonText, plainFallbackItem)
	local base = (type(tpl) == "string" and tpl ~= "") and tpl
		or "Hi! Quick heads up: I formed this group mainly for {item} ({boss}) and have it reserved. Is that okay with you?"
	local boss = (type(bossText) == "string") and (bossText:match("^%s*(.-)%s*$") or "") or ""
	local dung = (type(dungeonText) == "string") and (dungeonText:match("^%s*(.-)%s*$") or "") or ""

	local function render(iTxt)
		local s = base
		if boss == "" then
			s = s:gsub("%s*%(%s*{boss}%s*%)", "")
			s = s:gsub("%s*%-%s*{boss}", "")
			s = s:gsub("{boss}", "")
		else
			s = s:gsub("{boss}", function() return boss end)
		end
		if dung == "" then
			s = s:gsub("%s*%(%s*{dungeon}%s*%)", "")
			s = s:gsub("%s*%-%s*{dungeon}", "")
			s = s:gsub("{dungeon}", "")
		else
			s = s:gsub("{dungeon}", function() return dung end)
		end
		s = s:gsub("{item}", function() return iTxt end)
		s = s:gsub("%s%s+", " ")
		s = s:match("^%s*(.-)%s*$") or ""
		return s
	end

	local itemStr = (type(itemText) == "string" and itemText ~= "") and itemText or "[Item]"
	local out = render(itemStr)
	if #out > 250 and type(plainFallbackItem) == "string" and plainFallbackItem ~= "" and plainFallbackItem ~= itemStr then
		out = render(plainFallbackItem)
	end
	if #out > 250 then
		out = Util.stripEscapes(out):sub(1, 247) .. "..."
	end
	return out
end

local RESERVE_DECLINE_PATS = {
	"%sno%s", "%snope%s", "%snah%s", "%ssorry%s", "%ssry%s", "%scant%s", "%scan't%s",
	"%si need%s", "%sneed it%s", "%sneed that%s", "%sneed too%s", "%srolling need%s",
	"%salready reserved%s", "%salready hr%s", "%snot ok%s", "%snot okay%s", "%snot fine%s",
	"%snf%s", "%solmaz%s", "%shayir%s", "%slazim%s",
}

local RESERVE_OK_PATS = {
	"%sok%s", "%sokay%s", "%sokk%s", "%ssure%s", "%syes%s", "%syep%s", "%syeah%s", "%sya%s",
	"%snp%s", "%sno problem%s", "%sno worries%s", "%snw%s", "%sfine%s", "%sgood%s",
	"%sall good%s", "%scool%s", "%sworks%s", "%sdeal%s", "%sgo ahead%s", "%sall yours%s",
	"%syours%s", "%syou got it%s", "%stmm%s", "%stamam%s", "%suyar%s", "%solur%s",
}

-- Classify an incoming whisper reply to a reserve message: "declined", "ok", or "replied".
function Util.classifyReserveReply(msg)
	if type(msg) ~= "string" then return "replied" end
	local clean = Util.stripEscapes(msg):lower()
	-- Normalize Turkish UTF-8 characters before punctuation stripping
	clean = clean:gsub("\196\177", "i"):gsub("\196\159", "g"):gsub("\197\159", "s")
	clean = clean:gsub("[^%w'%s]", " ")
	clean = " " .. clean:gsub("%s+", " ") .. " "
	-- "no problem" is a yes: take these out before the bare "no" is looked for
	for _, yes in ipairs({ "no problems?", "no prob", "no worries", "no worry", "no issues?" }) do
		clean = clean:gsub("%s" .. yes .. "%s", " np ")
	end
	for i = 1, #RESERVE_DECLINE_PATS do
		if clean:find(RESERVE_DECLINE_PATS[i]) then return "declined" end
	end
	for i = 1, #RESERVE_OK_PATS do
		if clean:find(RESERVE_OK_PATS[i]) then return "ok" end
	end
	return "replied"
end

local LOOT_RULE_SPEC_LONG = {
	ms_os = "MS > OS (Main Spec = current role, ask before OS)",
	ms_only = "Main Spec Need ONLY (OS = Greed)",
	ms_os_need = "MS + OS Need allowed",
}
local LOOT_RULE_SPEC_SHORT = {
	ms_os = "MS > OS (current role)",
	ms_only = "MS Need ONLY (OS=Greed)",
	ms_os_need = "MS + OS Need",
}
local LOOT_RULE_BOE_LONG = {
	equip_greed = "BoEs: Need only if equipping now, else Greed",
	all_need = "BoE Blues/Epics: All Need",
	all_greed = "BoEs & recipes: All Greed",
}
local LOOT_RULE_BOE_SHORT = {
	equip_greed = "BoEs: equip=Need else Greed",
	all_need = "BoEs: All Need",
	all_greed = "BoEs: All Greed",
}
local LOOT_RULE_CHEST = {
	roll = "Chests: /roll",
	rogue_locked = "Chests: /roll (locked=Rogue)",
}
local LOOT_RULE_STYLE = {
	full = "Full clear + quests",
	boss_rush = "Fast boss run",
}

-- Build a link-safe, <=250-byte English Loot Rules announcement (leader) or question (member) for Party/Raid.
function Util.formatLootRulesMessage(role, opts)
	opts = opts or {}
	local hrLinked = (type(opts.hrItemLinked) == "string" and opts.hrItemLinked ~= "") and opts.hrItemLinked or nil
	local hrPlain = (type(opts.hrItemPlain) == "string" and opts.hrItemPlain ~= "") and opts.hrItemPlain or hrLinked
	local hrBoss = (type(opts.hrBoss) == "string" and opts.hrBoss ~= "") and opts.hrBoss or nil

	if role == "member" then
		local function buildAsk(iTxt)
			if iTxt then
				local bPart = hrBoss and (" (" .. hrBoss .. ")") or ""
				return "Hi everyone! Quick check: is loot MS > OS or MS + OS Need, and is " .. iTxt .. bPart .. " free / okay to reserve?"
			end
			return "Hi everyone! Quick check on loot rules: is it MS > OS (Main Spec only) or MS + OS Need? Any HR items, and how are we doing BoEs & chests?"
		end
		local out = buildAsk(hrLinked)
		if #out > 250 and hrPlain and hrPlain ~= hrLinked then out = buildAsk(hrPlain) end
		if #out > 250 then out = Util.stripEscapes(out):sub(1, 247) .. "..." end
		return out
	end

	local specKey = opts.spec or "ms_os"
	local boeKey = opts.boe or "equip_greed"
	local chestKey = opts.chest or "roll"
	local styleKey = opts.style or "full"

	local function buildLeader(compact, iTxt)
		local parts = {}
		local sp = (compact and LOOT_RULE_SPEC_SHORT[specKey] or LOOT_RULE_SPEC_LONG[specKey]) or LOOT_RULE_SPEC_LONG.ms_os
		parts[#parts + 1] = sp
		if boeKey ~= "none" then
			local bp = compact and LOOT_RULE_BOE_SHORT[boeKey] or LOOT_RULE_BOE_LONG[boeKey]
			if bp then parts[#parts + 1] = bp end
		end
		if chestKey ~= "none" and LOOT_RULE_CHEST[chestKey] then
			parts[#parts + 1] = LOOT_RULE_CHEST[chestKey]
		end
		if not compact and styleKey ~= "none" and LOOT_RULE_STYLE[styleKey] then
			parts[#parts + 1] = LOOT_RULE_STYLE[styleKey]
		end
		if iTxt then
			local bPart = hrBoss and (" (" .. hrBoss .. ")") or ""
			parts[#parts + 1] = "HR: " .. iTxt .. bPart
		end
		return "[Loot Rules] " .. table.concat(parts, "; ")
	end

	local out = buildLeader(false, hrLinked)
	if #out > 250 then out = buildLeader(true, hrLinked) end
	if #out > 250 and hrPlain and hrPlain ~= hrLinked then out = buildLeader(true, hrPlain) end
	if #out > 250 then out = Util.stripEscapes(out):sub(1, 247) .. "..." end
	return out
end

-- Official Map.db2 instance MapID -> Dungeon Book key (all 37 Classic Era & WoW Forever instances)
ns.INSTANCE_TO_KEY = {
	[389]  = "ragefirechasm",
	[3065] = "hallofthanes",
	[2999] = "ruinsoflordaeron",
	[36]   = "deadmines",
	[43]   = "wailingcaverns",
	[33]   = "shadowfangkeep",
	[48]   = "blackfathomdeeps",
	[34]   = "stockade",
	[2998] = "excavationsitewetlands",
	[2959] = "cityofdalaran",
	[189]  = "scarletmonastery",
	[90]   = "gnomeregan",
	[47]   = "razorfenkraul",
	[2970] = "drownedcity",
	[129]  = "razorfendowns",
	[3039] = "kroldokstronghold",
	[70]   = "uldaman",
	[209]  = "zulfarrak",
	[349]  = "maraudon",
	[2994] = "alcazprison",
	[109]  = "templeofatalhakkar",
	[230]  = "blackrockdepths",
	[229]  = "blackrockspire",
	[2974] = "blackmawhold",
	[429]  = "diremaul",
	[289]  = "scholomance",
	[329]  = "stratholme",
	[3001] = "shapersterrace",
	[249]  = "onyxiaslair",
	[409]  = "moltencore",
	[469]  = "blackwinglair",
	[309]  = "zulgurub",
	[509]  = "ruinsofahnqiraj",
	[531]  = "templeofahnqiraj",
	[533]  = "naxxramas",
	[3052] = "barrowdeeps",
	[2981] = "hyjalsummit",
}

-- Classic / WoW Forever class equipment proficiencies (for Ninja-Need detection, false-positive safe)
-- Armor subClassID: 1=Cloth, 2=Leather, 3=Mail, 4=Plate, 6=Shield, 7=Libram, 8=Idol, 9=Totem
-- Weapon subClassID: 0=1HAxe, 1=2HAxe, 2=Bow, 3=Gun, 4=1HMace, 5=2HMace, 6=Polearm, 7=1HSword, 8=2HSword,
--                    10=Staff, 13=Fist, 15=Dagger, 16=Thrown, 18=Crossbow, 19=Wand, 20=FishingPole
ns.CLASS_PROFICIENCY = {
	WARRIOR = {
		armor = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [6] = true },
		weapon = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [10] = true, [13] = true, [15] = true, [16] = true, [18] = true, [20] = true },
		role = "physical",
	},
	PALADIN = {
		armor = { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [6] = true, [7] = true },
		weapon = { [0] = true, [1] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true, [20] = true },
		role = "hybrid",
	},
	HUNTER = {
		armor = { [0] = true, [1] = true, [2] = true, [3] = true },
		weapon = { [0] = true, [1] = true, [2] = true, [3] = true, [6] = true, [7] = true, [8] = true, [10] = true, [13] = true, [15] = true, [16] = true, [18] = true, [20] = true },
		role = "hunter",
	},
	ROGUE = {
		armor = { [0] = true, [1] = true, [2] = true },
		weapon = { [2] = true, [3] = true, [4] = true, [7] = true, [13] = true, [15] = true, [16] = true, [18] = true, [20] = true },
		role = "physical",
	},
	PRIEST = {
		armor = { [0] = true, [1] = true },
		weapon = { [4] = true, [10] = true, [15] = true, [19] = true, [20] = true },
		role = "caster",
	},
	SHAMAN = {
		armor = { [0] = true, [1] = true, [2] = true, [3] = true, [6] = true, [9] = true },
		weapon = { [0] = true, [1] = true, [4] = true, [5] = true, [10] = true, [13] = true, [15] = true, [20] = true },
		role = "hybrid",
	},
	MAGE = {
		armor = { [0] = true, [1] = true },
		weapon = { [7] = true, [10] = true, [15] = true, [19] = true, [20] = true },
		role = "caster",
	},
	WARLOCK = {
		armor = { [0] = true, [1] = true },
		weapon = { [7] = true, [10] = true, [15] = true, [19] = true, [20] = true },
		role = "caster",
	},
	DRUID = {
		armor = { [0] = true, [1] = true, [2] = true, [8] = true },
		weapon = { [4] = true, [5] = true, [6] = true, [10] = true, [13] = true, [15] = true, [20] = true },
		role = "hybrid",
	},
}

ns.CLASS_RGB = {
	WARRIOR = { 0.78, 0.61, 0.43 },
	PALADIN = { 0.96, 0.55, 0.73 },
	HUNTER  = { 0.67, 0.83, 0.45 },
	ROGUE   = { 1.00, 0.96, 0.41 },
	PRIEST  = { 1.00, 1.00, 1.00 },
	SHAMAN  = { 0.00, 0.44, 0.87 },
	MAGE    = { 0.41, 0.80, 0.94 },
	WARLOCK = { 0.58, 0.51, 0.79 },
	DRUID   = { 1.00, 0.49, 0.04 },
}

-- Official Blizzard client LoadingScreen artwork FileDataIDs per dungeon/raid key
-- (26 Classic Era NarrowScreenFileDataIDs + 11 WoW Forever MainImageFileDataIDs; zero bundled image files).
ns.DUNGEON_ART = {
	ragefirechasm          = 131862,
	hallofthanes           = 7963781,
	ruinsoflordaeron       = 7963782,
	deadmines              = 131833,
	wailingcaverns         = 131882,
	shadowfangkeep         = 131869,
	blackfathomdeeps       = 131823,
	stockade               = 131870,
	excavationsitewetlands = 7963777,
	cityofdalaran          = 7963775,
	scarletmonastery       = 131852,
	gnomeregan             = 131841,
	razorfenkraul          = 131865,
	drownedcity            = 7963741,
	razorfendowns          = 131864,
	kroldokstronghold      = 7963780,
	uldaman                = 131876,
	zulfarrak              = 131885,
	maraudon               = 131850,
	alcazprison            = 7963734,
	templeofatalhakkar     = 131872,
	blackrockdepths        = 131824,
	blackrockspire         = 131825,
	blackmawhold           = 7963784,
	diremaul               = 131835,
	scholomance            = 131868,
	stratholme             = 131871,
	shapersterrace         = 7963783,
	onyxiaslair            = 131863,
	moltencore             = 131851,
	blackwinglair          = 131827,
	zulgurub               = 131886,
	ruinsofahnqiraj        = 131818,
	templeofahnqiraj       = 131819,
	naxxramas              = 131854,
	barrowdeeps            = 7963774,
	hyjalsummit            = 7963778,
}

-- Raids not yet released on WoW Forever (Phase 1 active raids: Barrow Deeps, Hyjal Summit & Onyxia's Lair).
-- Classic Era (1.15.x) keeps every classic raid visible; remove a key here as soon as it launches on Forever.
ns.FOREVER_INACTIVE_RAIDS = {
	moltencore = true,
	blackwinglair = true,
	zulgurub = true,
	ruinsofahnqiraj = true,
	templeofahnqiraj = true,
	naxxramas = true,
}

-- Dungeon & Raid entrances: [uiMapID] = { { x, y, name, minLvl, maxLvl, isRaid [, foreverOnly] }, ... }
ns.DUNGEONS = {
	[1413] = { -- The Barrens
		{ 0.462, 0.362, "Wailing Caverns", 17, 24, false },
		{ 0.429, 0.902, "Razorfen Kraul", 29, 38, false },
		{ 0.491, 0.941, "Razorfen Downs", 37, 46, false },
	},
	[1416] = { -- Alterac Mountains
		{ 0.085, 0.593, "City of Dalaran", 28, 35, false, true },
	},
	[1418] = { -- Badlands
		{ 0.428, 0.134, "Uldaman", 41, 51, false },
	},
	[1420] = { -- Tirisfal Glades
		{ 0.854, 0.322, "Scarlet Monastery", 26, 45, false },
	},
	[1421] = { -- Silverpine Forest
		{ 0.448, 0.678, "Shadowfang Keep", 22, 30, false },
	},
	[1422] = { -- Western Plaguelands
		{ 0.697, 0.732, "Scholomance", 58, 60, false },
	},
	[1423] = { -- Eastern Plaguelands
		{ 0.308, 0.144, "Stratholme (Main Gate)", 58, 60, false },
		{ 0.479, 0.239, "Stratholme (Service Gate)", 58, 60, false },
		{ 0.398, 0.258, "Naxxramas", 60, 60, true },
	},
	[1426] = { -- Dun Morogh
		{ 0.243, 0.398, "Gnomeregan", 29, 38, false },
	},
	[1427] = { -- Searing Gorge
		{ 0.348, 0.853, "Blackrock Mountain (BRD / BRS / MC / BWL)", 52, 60, false },
	},
	[1428] = { -- Burning Steppes
		{ 0.294, 0.383, "Blackrock Mountain (BRD / BRS / MC / BWL)", 52, 60, false },
	},
	[1434] = { -- Stranglethorn Vale
		{ 0.213, 0.278, "The Drowned City", 35, 42, false, true },
		{ 0.539, 0.176, "Zul'Gurub", 60, 60, true },
	},
	[1435] = { -- Swamp of Sorrows
		{ 0.699, 0.536, "Temple of Atal'Hakkar (Sunken Temple)", 50, 56, false },
	},
	[1436] = { -- Westfall
		{ 0.425, 0.717, "The Deadmines", 17, 26, false },
	},
	[1437] = { -- Wetlands
		{ 0.478, 0.562, "Excavation Site: Wetlands", 26, 33, false, true },
	},
	[1440] = { -- Ashenvale
		{ 0.145, 0.142, "Blackfathom Deeps", 24, 32, false },
	},
	[1443] = { -- Desolace
		{ 0.291, 0.625, "Maraudon", 46, 55, false },
	},
	[1444] = { -- Feralas
		{ 0.589, 0.415, "Dire Maul", 55, 60, false },
	},
	[1445] = { -- Dustwallow Marsh
		{ 0.753, 0.141, "Alcaz Prison", 48, 55, false, true },
		{ 0.526, 0.768, "Onyxia's Lair", 60, 60, true },
	},
	[1446] = { -- Tanaris
		{ 0.387, 0.200, "Zul'Farrak", 44, 54, false },
	},
	[1447] = { -- Azshara
		{ 0.386, 0.332, "Blackmaw Hold", 55, 60, false, true },
	},
	[1449] = { -- Un'Goro Crater
		{ 0.481, 0.061, "The Shaper's Terrace", 58, 60, false, true },
	},
	[1451] = { -- Silithus
		{ 0.286, 0.924, "Ruins & Temple of Ahn'Qiraj", 60, 60, true },
	},
	[1453] = { -- Stormwind City
		{ 0.423, 0.590, "The Stockade", 24, 32, false },
	},
	[1454] = { -- Orgrimmar
		{ 0.526, 0.490, "Ragefire Chasm", 13, 18, false },
	},
	[1455] = { -- Ironforge
		{ 0.277, 0.479, "The Hall of Thanes", 13, 20, false, true },
	},
	[1458] = { -- Undercity
		{ 0.725, 0.114, "Ruins of Lordaeron", 15, 22, false, true },
	},
	[2482] = { -- Mount Hyjal (WoW Forever)
		{ 0.460, 0.560, "Barrow Deeps", 60, 60, true, true },
		{ 0.630, 0.240, "Hyjal Summit", 60, 60, true, true },
	},
	[2548] = { -- Riverglades (WoW Forever)
		{ 0.375, 0.373, "Krol'dok Stronghold", 40, 47, false, true },
	},
}

-- Standard multi-wing instance aliases (Blackrock Mountain, Ahn'Qiraj, Sunken Temple, Stratholme)
ns.EXTRA_DUNGEONS = {
	{ "Blackrock Depths",          1427, 0.348, 0.853, 52, 60, false },
	{ "Blackrock Spire",           1428, 0.294, 0.383, 55, 60, false },
	{ "Lower Blackrock Spire",     1428, 0.294, 0.383, 55, 60, false },
	{ "Upper Blackrock Spire",     1428, 0.294, 0.383, 58, 60, false },
	{ "Molten Core",               1427, 0.348, 0.853, 60, 60, true  },
	{ "Blackwing Lair",            1428, 0.294, 0.383, 60, 60, true  },
	{ "Sunken Temple",             1435, 0.699, 0.536, 50, 56, false },
	{ "Temple of Atal'Hakkar",     1435, 0.699, 0.536, 50, 56, false },
	{ "The Temple of Atal'Hakkar", 1435, 0.699, 0.536, 50, 56, false },
	{ "Stratholme",                1423, 0.308, 0.144, 58, 60, false },
	{ "Ruins of Ahn'Qiraj",        1451, 0.286, 0.924, 60, 60, true  },
	{ "Temple of Ahn'Qiraj",       1451, 0.286, 0.924, 60, 60, true  },
	{ "Ahn'Qiraj",                 1451, 0.286, 0.924, 60, 60, true  },
	{ "Stormwind Stockade",        1453, 0.423, 0.590, 24, 32, false },
}

-- Iconic Classic dungeon keys & raid attunement culmination quests (verified against Questie DB at runtime so
-- faction/server-inapplicable IDs are silently ignored). Pulling the culmination quest automatically reveals its
-- full prerequisite chain even when Questie files those quests under an outdoor zone instead of the instance.
ns.DUNGEON_KEY_QUESTS = {
	blackrockdepths = { { id = 3802, tag = "key" } }, -- Dark Iron Legacy (Shadowforge Key)
	blackrockspire  = { { id = 4743, tag = "key" } }, -- Seal of Ascension (UBRS Key)
	scholomance     = { { id = 5505, tag = "key" }, { id = 5511, tag = "key" } }, -- Skeleton Key (Alliance / Horde)
	maraudon        = { { id = 7046, tag = "key" } }, -- The Scepter of Celebras
	onyxiaslair     = { { id = 6502, tag = "attune" }, { id = 6602, tag = "attune" } }, -- Drakefire Amulet (A / H)
	moltencore      = { { id = 7848, tag = "attune" } }, -- Attunement to the Core
	blackwinglair   = { { id = 7761, tag = "attune" } }, -- Blackhand's Command
	naxxramas       = { { id = 9121, tag = "attune" }, { id = 9122, tag = "attune" }, { id = 9123, tag = "attune" } },
}

-- Zone -> continent (1414 = Kalimdor, 1415 = Eastern Kingdoms) for nearest-giver distance tier sorting
ns.ZONE_CONTINENT = {
	-- Kalimdor (1414)
	[1411] = 1414, [1412] = 1414, [1413] = 1414, [1438] = 1414, [1439] = 1414,
	[1440] = 1414, [1441] = 1414, [1442] = 1414, [1443] = 1414, [1444] = 1414,
	[1445] = 1414, [1446] = 1414, [1447] = 1414, [1448] = 1414, [1449] = 1414,
	[1450] = 1414, [1451] = 1414, [1452] = 1414, [1454] = 1414, [1456] = 1414,
	[1457] = 1414, [2482] = 1414, [2652] = 1414,
	-- Eastern Kingdoms (1415)
	[1416] = 1415, [1417] = 1415, [1418] = 1415, [1419] = 1415, [1420] = 1415,
	[1421] = 1415, [1422] = 1415, [1423] = 1415, [1424] = 1415, [1425] = 1415,
	[1426] = 1415, [1427] = 1415, [1428] = 1415, [1429] = 1415, [1430] = 1415,
	[1431] = 1415, [1432] = 1415, [1433] = 1415, [1434] = 1415, [1435] = 1415,
	[1436] = 1415, [1437] = 1415, [1453] = 1415, [1455] = 1415, [1458] = 1415,
	[2548] = 1415,
}

-- Ordered Classic / WoW Forever classes + display labels for Tier Sets selector
ns.CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
ns.CLASS_LABEL = {
	WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue",
	PRIEST = "Priest", SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}
ns.CLASS_ICON = {
	WARRIOR = "Interface\\Icons\\INV_Sword_27",
	PALADIN = "Interface\\Icons\\INV_Hammer_01",
	HUNTER  = "Interface\\Icons\\INV_Weapon_Bow_07",
	ROGUE   = "Interface\\Icons\\INV_ThrowingKnife_04",
	PRIEST  = "Interface\\Icons\\INV_Staff_30",
	SHAMAN  = "Interface\\Icons\\Spell_Nature_BloodLust",
	MAGE    = "Interface\\Icons\\INV_Staff_13",
	WARLOCK = "Interface\\Icons\\Spell_Nature_FaerieFire",
	DRUID   = "Interface\\Icons\\INV_Misc_MonsterClaw_04",
}
ns.ARMOR_SUB_LABEL = {
	[1] = { "Kumaş", "Cloth" },
	[2] = { "Deri", "Leather" },
	[3] = { "Zincir", "Mail" },
	[4] = { "Plaka", "Plate" },
	[6] = { "Kalkan", "Shield" },
	[7] = { "Libram", "Libram" },
	[8] = { "Idol", "Idol" },
	[9] = { "Totem", "Totem" },
}
