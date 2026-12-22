-- Edit Mode's magnets for our own frames: what is dragged lands on the grid, on the screen's middle and edges, or
-- against the frames beside it, and a red line shows where. The game does this for its own frames only, and
-- LibEditMode leaves it out. The game's own Snap box in Edit Mode turns it on and off.
--
-- This file only READS the game's Edit Mode. Setting anything there, or calling its magnets with our frame, would taint
-- it. It knows nothing of this addon: the same file is in each of our addons.
--
--   Snap.attach(lib, frame)   after lib:AddFrame(frame, ...): the box in Edit Mode snaps
--   Snap.add(frame)           a frame with a drag of its own (Alt + drag); then
--   Snap.start(frame)         after frame:StartMoving()
--   Snap.finish(frame)        after frame:StopMovingOrSizing(), before its place is read and saved
--   Snap.box(frame)           where it is on the screen: { l, r, b, t, k } in UIParent's units, k its scale there
--   Snap.anchor(box, w, h, side)  the SetPoint for it
local _, ns = ...

local Snap = {}
ns.Snap = Snap

local RANGE = 8 -- how near it has to be, as in the game

-- Our addons' frames, for all of them: they snap to each other too
local ours = _G.ForeverSnapFrames or setmetatable({}, { __mode = "k" })
_G.ForeverSnapFrames = ours

-- ---------------------------------------------------------------------------------------------
-- The rules, without the game (unit tested)

-- One way, across or up. `lo` and `hi`: the frame's two sides; `size`: the screen's; `step`: the grid's, or nil;
-- `walls`: { at, "lo" or "hi", frame } of what is beside it.
-- Returns how far to move it, the line it lands on, and the frame it lands against; nil: nothing is near.
function Snap.axis(lo, hi, size, step, walls, range)
	local mid = (lo + hi) / 2
	local best, line, against
	local function try(to, from, frame)
		local d = to - from
		if math.abs(d) <= range and (not best or math.abs(d) < math.abs(best) - 0.001) then best, line, against = d, to, frame end
	end
	-- The middle of the screen goes before everything else in reach: that is what one aims for
	try(size / 2, mid)
	if best then return best, line end
	try(0, lo)
	try(size, hi)
	try(size / 2, lo)
	try(size / 2, hi)
	if step and step > 0 then
		local most = math.floor(size / step / 2)
		local function grid(from)
			local k = math.floor((from - size / 2) / step + 0.5)
			try(size / 2 + math.max(-most, math.min(most, k)) * step, from)
		end
		grid(mid)
		grid(lo)
		grid(hi)
	end
	for _, w in ipairs(walls) do try(w[1], w[2] == "lo" and lo or hi, w[3]) end
	return best, line, against
end

-- What is beside it: boxes { l, r, b, t } that it is level with. Across: left and right of it; up: under and over it.
local function walls(box, boxes, lo, hi, from, to)
	local out = {}
	for _, f in ipairs(boxes) do
		if box[from] < f[to] and box[to] > f[from] then
			local mid = (box[lo] + box[hi]) / 2
			if mid > f[hi] then out[#out + 1] = { f[hi], "lo", f } elseif mid < f[lo] then out[#out + 1] = { f[lo], "hi", f } end
		end
	end
	return out
end

-- Against a frame in one way: in the other way it lines up with that frame's sides and middle
local function align(lo, hi, f, from, to, range)
	local best, line
	for _, p in ipairs({ { (f[from] + f[to]) / 2, (lo + hi) / 2 }, { f[from], lo }, { f[to], hi } }) do
		local d = p[1] - p[2]
		if math.abs(d) <= range and (not best or math.abs(d) < math.abs(best) - 0.001) then best, line = d, p[1] end
	end
	return best, line
end

-- `box`: { l, r, b, t }. `scene`: { w, h, step, boxes, range }.
-- Returns how far to move it across and up (0: not at all) and the lines it lands on (nil: none).
function Snap.find(box, scene)
	local range = scene.range or RANGE
	local dx, x, byX = Snap.axis(box.l, box.r, scene.w, scene.step, walls(box, scene.boxes, "l", "r", "b", "t"), range)
	local dy, y, byY = Snap.axis(box.b, box.t, scene.h, scene.step, walls(box, scene.boxes, "b", "t", "l", "r"), range)
	if byY and not dx then dx, x = align(box.l, box.r, byY, "l", "r", range) end
	if byX and not dy then dy, y = align(box.b, box.t, byX, "b", "t", range) end
	return dx or 0, dy or 0, x, y
end

-- Where a box { l, r, b, t } hangs on a screen of w by h: the nearest corner, side or middle. `side` ("LEFT", "RIGHT",
-- "" the middle): by that part of it instead, which then stays where it is when the frame gets wider.
function Snap.anchor(box, w, h, side)
	local function one(lo, hi, size, low, high, by)
		local mid = (lo + hi) / 2 - size / 2
		if by == low or not by and lo < size - hi and lo < math.abs(mid) then return low, lo end
		if by == high or not by and size - hi < math.abs(mid) then return high, hi - size end
		return "", mid
	end
	local px, x = one(box.l, box.r, w, "LEFT", "RIGHT", side)
	local py, y = one(box.b, box.t, h, "BOTTOM", "TOP")
	local point = py .. px
	return point == "" and "CENTER" or point, x, y
end

-- ---------------------------------------------------------------------------------------------
-- The game

local function plain(v) return type(v) == "number" and not (issecretvalue and issecretvalue(v)) end

-- A frame's box on the screen, in UIParent's units; nil when the game does not say
function Snap.box(frame)
	local of = type(frame.Selection) == "table" and frame.Selection.GetRect and frame.Selection or frame
	local ok, l, b, w, h, k = pcall(function()
		local l, b, w, h = of:GetRect()
		return l, b, w, h, of:GetEffectiveScale() / UIParent:GetEffectiveScale()
	end)
	if not (ok and plain(l) and plain(b) and plain(w) and plain(h) and plain(k)) or w <= 0 or h <= 0 then return nil end
	local ul, ub = UIParent:GetRect()
	ul, ub = ul or 0, ub or 0
	return { l = l * k - ul, r = (l + w) * k - ul, b = b * k - ub, t = (b + h) * k - ub, k = k }
end

-- The Snap box of the game's Edit Mode (on where there is none)
function Snap.enabled()
	local em = EditModeManagerFrame
	if not (em and em.IsSnapEnabled) then return true end
	local ok, on = pcall(em.IsSnapEnabled, em)
	return not ok or on ~= false
end

-- The screen, the grid when it shows, and the frames it can land against: they stay where they are while one is dragged
local function look(frame)
	local w, h = UIParent:GetSize()
	local scene = { w = w, h = h, boxes = {}, range = RANGE / UIParent:GetEffectiveScale() }
	local grid = EditModeManagerFrame and EditModeManagerFrame.Grid
	if grid and grid.IsVisible and grid:IsVisible() and plain(grid.gridSpacing) then scene.step = grid.gridSpacing end
	local function add(f)
		if f == frame then return end
		local ok, seen = pcall(f.IsVisible, f)
		local box = ok and seen and Snap.box(f)
		if box then scene.boxes[#scene.boxes + 1] = box end
	end
	for f in pairs(ours) do add(f) end
	local game = EditModeMagnetismManager and EditModeMagnetismManager.magneticFrames -- (the game fills it in Edit Mode only)
	if type(game) == "table" then
		for f in pairs(game) do add(f) end
	end
	return scene
end

-- The red lines
local lines, active, scene

local function showLines()
	if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then return lines:Hide() end -- (let go: its end comes, or never did)
	local box = active and Snap.box(active)
	local x, y
	if box then x, y = select(3, Snap.find(box, scene)) end
	lines.x:SetShown(x and true or false)
	lines.y:SetShown(y and true or false)
	if x then lines.x:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x, 0) end
	if y then lines.y:SetPoint("LEFT", UIParent, "BOTTOMLEFT", 0, y) end
end

local function build()
	lines = CreateFrame("Frame", nil, UIParent)
	lines:SetAllPoints(UIParent)
	lines:SetFrameStrata("HIGH")
	lines:Hide()
	for _, way in ipairs({ "x", "y" }) do
		local t = lines:CreateTexture(nil, "OVERLAY")
		t:SetColorTexture(1, 0, 0, 1)
		t:Hide()
		lines[way] = t
	end
	lines:SetScript("OnUpdate", showLines)
	lines.fit = function()
		local w, h = UIParent:GetSize()
		local thick = 1.5 / UIParent:GetEffectiveScale() -- (pixels, as the game's)
		lines.x:ClearAllPoints()
		lines.x:SetSize(thick, h)
		lines.y:ClearAllPoints()
		lines.y:SetSize(w, thick)
	end
end

function Snap.cancel()
	active, scene = nil, nil
	if lines then lines:Hide() end
end

function Snap.start(frame)
	Snap.cancel()
	if not Snap.enabled() then return end
	if not lines then build() end
	active, scene = frame, look(frame)
	lines.fit()
	showLines()
	lines:Show()
end

-- Dropped: to where the lines were. True when it went somewhere.
function Snap.finish(frame)
	local now = scene
	local mine = active == frame
	Snap.cancel()
	if not mine or InCombatLockdown() then return false end
	local box = Snap.box(frame)
	if not box then return false end
	local dx, dy, x, y = Snap.find(box, now)
	if not x and not y then return false end
	box.l, box.r, box.b, box.t = box.l + dx, box.r + dx, box.b + dy, box.t + dy
	local point, px, py = Snap.anchor(box, now.w, now.h)
	frame:ClearAllPoints()
	frame:SetPoint(point, UIParent, point, px / box.k, py / box.k)
	return true
end

function Snap.add(frame) ours[frame] = true end

-- LibEditMode's box over the frame: its own drag goes on as it is, ours goes around it. The library reads the frame's
-- place when the drag ends, so it has to be at the line before that.
function Snap.attach(lib, frame)
	Snap.add(frame)
	local box = lib and lib.frameSelections and lib.frameSelections[frame]
	if not box then return false end
	local start, stop = box:GetScript("OnDragStart"), box:GetScript("OnDragStop")
	if not (start and stop) then return false end
	local from -- its place before the drag; nil: none
	box:SetScript("OnDragStart", function(...)
		local locked = InCombatLockdown()
		from = not locked and { frame:GetPoint() } or nil
		start(...)
		if not locked then Snap.start(frame) end
	end)
	box:SetScript("OnDragStop", function(...)
		from = nil
		if not InCombatLockdown() then
			frame:StopMovingOrSizing()
			Snap.finish(frame)
		end
		stop(...)
	end)
	box:HookScript("OnEvent", function() -- (a fight starts: the library ended the drag)
		from = nil
		Snap.cancel()
	end)
	-- Edit Mode closed in the middle of a drag (Esc): the library leaves the frame on the mouse. Back to where it was.
	box:HookScript("OnHide", function()
		Snap.cancel()
		local at = from
		from = nil
		if not at or InCombatLockdown() then return end
		frame:StopMovingOrSizing()
		box:UnregisterEvent("PLAYER_REGEN_DISABLED")
		if at[1] then
			frame:ClearAllPoints()
			frame:SetPoint(at[1], at[2] or UIParent, at[3] or at[1], at[4] or 0, at[5] or 0)
		end
	end)
	return true
end
