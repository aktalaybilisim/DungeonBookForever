local ADDON, ns = ...
local L, T = ns.L, ns.T

-- The game's Edit Mode (through LibEditMode in libs\LibEditMode, its own license) for what stays on the screen: the
-- dungeon tracker and the run window. Each has a box there with its name, a place for each Edit Mode layout, the magnets of
-- Snap.lua, "when to show" and a size. Without Edit Mode, or if the library fails, both windows still work and are dragged
-- by their title. Both are plain frames: nothing here is protected in a fight.
--
-- A window hangs in a holder as big as the screen. "When to show" hides the holder, so whether the window itself is open
-- (IsShown) goes on meaning what the player asked for.
local EditMode = {}
ns.EditMode = EditMode

local lem             -- the library, once the boxes are in Edit Mode
local editing = false
local fighting = false
local waiting = false -- the dialog is to be filled again

local WINDOWS = {
	{
		pointKey = "dungeonTrackerPoint", scaleKey = "dungeonTrackerScale", whenKey = "dungeonTrackerWhen",
		default = { "TOPLEFT", 190, -200 },
		name = { "Zindan takipçisi", "Dungeon tracker" },
		when = { "always", "peace", "inside", "outside" },
		frame = function() return _G.DungeonBookForeverTracker end,
	},
	{
		pointKey = "runHudPoint", scaleKey = "runHudScale", whenKey = "runHudWhen",
		default = { "TOPRIGHT", -220, -140 },
		name = { "Tur penceresi", "Run window" },
		when = { "always", "peace" },
		frame = function() return _G.DungeonBookForeverRunFrame end,
	},
}
local BY_KEY = {}
for _, w in ipairs(WINDOWS) do BY_KEY[w.pointKey] = w end

local WHEN_NAME = {
	always = { "Her zaman", "Always" },
	peace = { "Savaş dışında", "Out of a fight" },
	inside = { "Zindan ve baskınlarda", "In dungeons and raids" },
	outside = { "Zindan ve baskın dışında", "Outside dungeons and raids" },
}

local function text(pair) return T(L(pair[1], pair[2])) end

function EditMode.isEditing() return editing end

-- ---------------------------------------------------------------------------------------------
-- Places: { point, relativePoint, x, y } in UIParent's units, whatever the window's size. The plain setting (pointKey) is
-- where the window is in a layout that has no place of its own, and on a client without Edit Mode.

local function layoutName()
	if not (lem and lem.GetActiveLayoutName) then return nil end
	local ok, name = pcall(lem.GetActiveLayoutName, lem)
	return ok and type(name) == "string" and name or nil
end

local function places()
	if type(ns.db.editPlaces) ~= "table" then ns.db.editPlaces = {} end
	return ns.db.editPlaces
end

function EditMode.savedPlace(pointKey)
	if not ns.db then return nil end
	local layout = layoutName()
	local own = layout and places()[layout]
	return own and own[pointKey] or ns.db[pointKey]
end

function EditMode.savePlace(pointKey, place)
	if not ns.db then return end
	local layout = layoutName()
	if layout then
		local all = places()
		all[layout] = all[layout] or {}
		all[layout][pointKey] = place
	end
	if not layout or not ns.db[pointKey] then ns.db[pointKey] = place end
end

function EditMode.scaleOf(pointKey)
	local w = BY_KEY[pointKey]
	local s = w and ns.db and tonumber(ns.db[w.scaleKey]) or 1
	return math.max(0.5, math.min(1.5, s))
end

-- Puts a window in its place, in its size. The library's "Reset Position" goes to the same first place.
local function place(w, first)
	local f = w.frame()
	if not f then return end
	local s = EditMode.scaleOf(w.pointKey)
	f:SetScale(s)
	if w.lemDefault then w.lemDefault.x, w.lemDefault.y = w.default[2] / s, w.default[3] / s end
	ns.UI.placeScreenWindow(f, not first, w.default[1], w.default[2], w.default[3])
end

function EditMode.placeAll()
	for _, w in ipairs(WINDOWS) do place(w) end
end

-- /dbf reset: the first places, in every layout
function EditMode.reset()
	if ns.db then ns.db.editPlaces = {} end
	for _, w in ipairs(WINDOWS) do
		if ns.db then ns.db[w.pointKey] = nil end
		place(w, true)
	end
end

-- ---------------------------------------------------------------------------------------------
-- When to show

local function insideInstance()
	if not IsInInstance then return false end
	local ok, inside, kind = pcall(IsInInstance)
	return ok and inside == true and (kind == "party" or kind == "raid")
end

function EditMode.wanted(when)
	if editing then return true end
	if when == "peace" then return not fighting end
	if when == "inside" then return insideInstance() end
	if when == "outside" then return not insideInstance() end
	return true
end

function EditMode.updateShown()
	for _, w in ipairs(WINDOWS) do
		local f = w.frame()
		if f and f._holder then f._holder:SetShown(EditMode.wanted(ns.db and ns.db[w.whenKey])) end
	end
end

-- ---------------------------------------------------------------------------------------------
-- Edit Mode

-- The dialog reads the window again: not while the mouse is down, or the slider is built anew under the player's hand
local function refreshDialog(f)
	if waiting then return end
	waiting = true
	local function try()
		if IsMouseButtonDown and IsMouseButtonDown("LeftButton") then return C_Timer.After(0.1, try) end
		waiting = false
		pcall(lem.RefreshFrameSettings, lem, f)
	end
	C_Timer.After(0, try)
end

-- The texts are written again when the language changes: the library reads these tables each time
local function writeTexts(w)
	w.frame().editModeName = "Dungeon Book: " .. text(w.name)
	w.whenSetting.name = T(L("Ne zaman görünsün", "When to show"))
	w.whenSetting.desc = T(L("Açık olan pencere yalnızca bu zamanlarda görünür. Düzen Modu'nda her zaman görünür.",
		"An open window shows only at these times. In Edit Mode it always shows."))
	for i, when in ipairs(w.when) do w.whenSetting.values[i] = { text = text(WHEN_NAME[when]), value = when } end
	w.sizeSetting.name = T(L("Boyut", "Size"))
	w.button.text = T(L("Zindan Kitabını aç", "Open the Dungeon Book"))
end

local function addWindow(w)
	local f = w.frame()
	w.lemDefault = { point = w.default[1], x = w.default[2], y = w.default[3] }
	w.whenSetting = {
		kind = lem.SettingType.Dropdown,
		default = "always",
		values = {},
		get = function() return ns.db[w.whenKey] or "always" end,
		set = function(_, v)
			ns.db[w.whenKey] = v
			EditMode.updateShown()
		end,
	}
	w.sizeSetting = {
		kind = lem.SettingType.Slider,
		default = 100,
		minValue = 50,
		maxValue = 150,
		valueStep = 5,
		formatter = function(v)
			v = math.floor((tonumber(v) or 0) + 0.5)
			return L("%" .. v, v .. "%")
		end,
		get = function() return math.floor(EditMode.scaleOf(w.pointKey) * 100 + 0.5) end,
		set = function(_, v)
			ns.db[w.scaleKey] = (tonumber(v) or 100) / 100
			place(w)
			refreshDialog(f)
		end,
	}
	w.button = { click = function() ns.UI.openDungeonGuide() end }
	writeTexts(w)
	-- The library has put the window somewhere: keep it, hung by its top side so that it grows downwards
	lem:AddFrame(f, function() ns.UI.saveScreenPlace(f) end, w.lemDefault)
	ns.Snap.attach(lem, f)
	lem:AddFrameSettings(f, { w.whenSetting, w.sizeSetting })
	lem:AddFrameSettingsButtons(f, { w.button })
end

function EditMode.refreshTexts()
	if not lem then return end
	for _, w in ipairs(WINDOWS) do
		if w.button then writeTexts(w) end
	end
end

-- Something to see in the boxes: a window that is not open shows an example while Edit Mode is open
local function setEditing(on)
	editing = on
	if ns.UI.updateDungeonTracker then ns.UI.updateDungeonTracker() end
	if ns.RunUI and ns.RunUI.setPreview then ns.RunUI.setPreview(on) end
	EditMode.updateShown()
end

local function copyPlaces(name, source)
	local all = places()
	if type(name) ~= "string" or all[name] then return end -- (another character's layout can have this name)
	local from = all[source or layoutName() or ""]
	if not from then return end
	all[name] = {}
	for key, p in pairs(from) do all[name][key] = { p[1], p[2], p[3], p[4] } end
end

-- What the library says of a new layout is not enough. It names the last one of the list, but the game puts an account's
-- layout before the characters' own; and it has English names for the game's own layouts, which the game names in the
-- client's language. While its callbacks run it still holds the list from before (layoutCache).
local function onNewLayout(name, _, source)
	local was, fresh, count = {}, nil, 0
	for _, l in ipairs(lem.layoutCache or {}) do was[l.layoutName] = true end
	for _, l in ipairs(C_EditMode.GetLayouts().layouts) do
		if not was[l.layoutName] then fresh, count = l.layoutName, count + 1 end
	end
	if source and not was[source] then -- not the player's own: one of the game's
		source = source == LAYOUT_STYLE_MODERN and "Modern" or source == LAYOUT_STYLE_CLASSIC and "Classic"
			or source == LAYOUT_STYLE_GAMEPAD and "Gamepad" or source
	end
	copyPlaces(count == 1 and fresh or name, source)
end

local function tenths(v) return math.floor((tonumber(v) or 0) * 10 + 0.5) / 10 end

local function hookEditMode()
	local lib = ns.LibEditMode
	if not (lib and lib.AddFrame and lib.SettingType and EditModeManagerFrame and ns.Snap) then return end
	lem = lib
	for _, w in ipairs(WINDOWS) do addWindow(w) end
	lem:RegisterCallback("enter", function() setEditing(true) end)
	lem:RegisterCallback("exit", function() setEditing(false) end)
	lem:RegisterCallback("layout", EditMode.placeAll)
	lem:RegisterCallback("create", onNewLayout)
	lem:RegisterCallback("rename", function(old, new)
		local all = places()
		all[new], all[old] = all[old], nil
	end)
	lem:RegisterCallback("delete", function(name) places()[name] = nil end)
	-- The library looks at the number of the layout in use only: a new one may take the number of the last one
	EventRegistry:RegisterFrameEventAndCallback("EDIT_MODE_LAYOUTS_UPDATED", function() C_Timer.After(0, EditMode.placeAll) end, EditMode)
	-- A number typed in its X or Y box in a fight moves the window but is not saved: back to its place
	hooksecurefunc(lem.internal, "MoveParentToPoint", function(_, box)
		if not InCombatLockdown() then return end
		for _, w in ipairs(WINDOWS) do
			if w.frame() == box.parent then place(w) end
		end
	end)
	-- Its X and Y boxes show raw numbers (-3.0517578125e-05)
	if lem.internal.dialog and lem.internal.dialog.Coords then
		hooksecurefunc(lem.internal.dialog.Coords, "Update", function(coords)
			for _, box in ipairs({ coords.XEditBox, coords.YEditBox }) do
				box.value = tenths(box.value)
				box:SetText(box.value)
			end
		end)
	end
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_REGEN_DISABLED" then fighting = true
	elseif event == "PLAYER_REGEN_ENABLED" then fighting = false
	else fighting = InCombatLockdown() == true end
	EditMode.updateShown()
end)

-- At login, after both windows are built
function EditMode.init()
	fighting = InCombatLockdown() == true
	local ok, err = pcall(hookEditMode)
	if not ok then
		lem = nil
		ns.Core.print("Error (Edit Mode): " .. tostring(err))
	end
	EditMode.placeAll()
	EditMode.updateShown()
	for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }) do
		pcall(events.RegisterEvent, events, event)
	end
end
