--[[
SadoEE - Enemy strength (John 2027-01-02, BeardyBandit's request, issue #74): hit points, THAC0, armor class and damage
of every hostile creature, set in game between "unchanged" and far above Insane, for big parties above all.

Every hostile creature of the visible area (allegiance EVILCUTOFF or more, not in the party) gets lasting effects whose
parent resource is SQFOE: 18 mode 3 (maximum hit points), 54 (THAC0), 0 (armor class), 332 type 0 (damage of every
type, weapons and spells). Its current hit points keep their share of the maximum. They are taken off (opcode 321 SQFOE) when it is no
longer hostile, joins the party, or the settings go back to the game's own. Bosses, summons and creatures that turn
hostile later are all covered. Nothing is patched in the CRE files: any mod, any install order; the game's difficulty,
Legacy of Bhaal and SCS multiply with it.

Settings: per save (globals SQFOE_*), 0 = the game's own (default), changed out of combat only.
Never timing 1 / 4 / 7 / 9 here: for 0, 18 and 54 they write the creature's base values for good, 321 takes nothing off.
Not mode 0 of opcode 18 either: the engine raises the current hit points again after each load.
Creature locals: SQFOE = key of the settings it carries (0 none), SQFOEH = hit points added to its maximum,
SQFOEP = the maximum its current hit points are still to be brought to (0 = done), SQFOEO = the one they come from,
SQFOED = 1 when they are moved already.
Console:  SQFoe_Set('HP', 200)   SQFoe_Get('HP')   SQFoe_SetPreset(3)   SQFoe_InCombat()
--]]

SQFoe = SQFoe or {}
local T = SQFoe

T.PERIOD = T.PERIOD or 500   -- ms between two scans of the visible area

-- setting -> lowest, highest, step, the game's own value. HP and DAMAGE in percent; THAC0 and AC: points in the
-- enemies' favour
T.RANGES = {
	HP     = { 50, 500, 25, 100 },
	THAC0  = { -5, 10, 1, 0 },
	AC     = { -5, 10, 1, 0 },
	DAMAGE = { 50, 300, 10, 100 },
}
T.ORDER = { 'HP', 'THAC0', 'AC', 'DAMAGE' }
-- ready-made levels: HP %, THAC0, AC, damage %
T.PRESETS = {
	{ 100, 0, 0, 100 },
	{ 150, 1, 1, 110 },
	{ 200, 3, 3, 120 },
	{ 300, 5, 5, 150 },
}

local EA_EVILCUTOFF = 200
local DEAD = 0xFC0
local TAG = 'SQFOE'
local LASTING = 50000000     -- seconds of game time (below 2^31 ticks)
local HP_CAP = 32000         -- hit points are signed 16-bit values

--------------
-- Settings --
--------------

local function getInt(name)
	local ok, v = pcall(EEex_GameState_GetGlobalInt, name)
	return ok and tonumber(v) or 0
end
local function fit(id, v)
	local r = T.RANGES[id]
	v = r[1] + math.floor((v - r[1]) / r[3] + 0.5) * r[3]
	return math.max(r[1], math.min(r[2], v))
end

-- kept as the difference from the game's own value: a save without the global has the default
function SQFoe_Get(id)
	return fit(id, T.RANGES[id][4] + getInt('SQFOE_' .. id))
end
-- a fight is going on in the visible area (the engine's own counters: battle music, damage dealt)
function SQFoe_InCombat()
	local area = EEex_Area_GetVisible()
	if not area then return false end
	for _, field in ipairs({ 'm_nBattleSongCounter', 'm_nDamageCounter' }) do
		local ok, v = pcall(function() return area[field] end)
		if ok and (tonumber(v) or 0) > 0 then return true end
	end
	return false
end
-- false when refused (combat)
function SQFoe_Set(id, v)
	if not T.RANGES[id] or not tonumber(v) or SQFoe_InCombat() then return false end
	EEex_GameState_SetGlobalInt('SQFOE_' .. id, fit(id, v) - T.RANGES[id][4])
	T.next = nil
	return true
end
-- the level the four values make, 0 when they are the player's own
function SQFoe_Preset()
	for n, p in ipairs(T.PRESETS) do
		local same = true
		for i, id in ipairs(T.ORDER) do if SQFoe_Get(id) ~= p[i] then same = false end end
		if same then return n end
	end
	return 0
end
function SQFoe_SetPreset(n)
	local p = T.PRESETS[n]
	if not p or SQFoe_InCombat() then return false end
	for i, id in ipairs(T.ORDER) do SQFoe_Set(id, p[i]) end
	return true
end

-- the settings as one number, 0 = the game's own
local function keyOf()
	if SQFoe_Preset() == 1 then return 0 end
	local key, unit = 1, 1
	for _, id in ipairs(T.ORDER) do
		local r = T.RANGES[id]
		key = key + (SQFoe_Get(id) - r[1]) / r[3] * unit
		unit = unit * 32
	end
	return key
end

---------------
-- Creatures --
---------------

local function effect(sp, op, amount, mode)
	EEex_GameObject_ApplyEffect(sp, { effectID = op, effectAmount = amount, dwFlags = mode, durationType = 0,
		duration = LASTING, m_sourceRes = TAG, sourceID = sp.m_id, sourceTarget = sp.m_id })
end

-- the same share of the new maximum
local function share(sp, from, to)
	local b = sp.m_baseStats
	b.m_hitPoints = math.max(1, math.min(to, math.floor(b.m_hitPoints * to / from + 0.5)))
end

local function change(sp, key)
	local old = EEex_Sprite_GetLocalInt(sp, 'SQFOEH')
	local max = EEex_Sprite_GetStat(sp, 1)
	local base = max - old
	if base < 1 then return end     -- its values are not built yet
	if EEex_Sprite_GetLocalInt(sp, TAG) ~= 0 then
		EEex_GameObject_ApplyEffect(sp, { effectID = 321, res = TAG, durationType = 1,
			sourceID = sp.m_id, sourceTarget = sp.m_id })
	end
	local added = 0
	if key ~= 0 then
		local hp, thac0, ac, damage = SQFoe_Get('HP'), SQFoe_Get('THAC0'), SQFoe_Get('AC'), SQFoe_Get('DAMAGE')
		local new = math.max(1, math.floor(base * hp / 100))
		if new > base then new = math.max(base, math.min(new, HP_CAP)) end
		added = new - base
		if added ~= 0 then effect(sp, 18, added, 3) end
		if thac0 ~= 0 then effect(sp, 54, thac0, 0) end
		if ac ~= 0 then effect(sp, 0, ac, 0) end
		-- type 0 counts for every damage type already: the other types' own bonus would come on top (measured +44 % for 20)
		if damage ~= 100 then effect(sp, 332, damage - 100, 0) end
	end
	EEex_Sprite_SetLocalInt(sp, TAG, key)
	EEex_Sprite_SetLocalInt(sp, 'SQFOEH', added)
	if added ~= old then
		local want = base + added
		-- a lowered maximum: the current hit points first, before the engine cuts them to it
		if want < max then share(sp, max, want) end
		EEex_Sprite_SetLocalInt(sp, 'SQFOED', want < max and 1 or 0)
		EEex_Sprite_SetLocalInt(sp, 'SQFOEO', max)
		EEex_Sprite_SetLocalInt(sp, 'SQFOEP', want)
	end
end

-- The new maximum counts from the creature's next effect pass: only then are the current hit points raised, or the
-- engine would cut them to the old maximum; until then nothing else is changed.
local function settle(sp)
	local want = EEex_Sprite_GetLocalInt(sp, 'SQFOEP')
	if want == 0 then return true end
	local from, now = EEex_Sprite_GetLocalInt(sp, 'SQFOEO'), EEex_Sprite_GetStat(sp, 1)
	-- (another effect may move the maximum in the same pass: nearer to the new one than to the old one is enough)
	if math.abs(now - want) >= math.abs(now - from) then return false end
	if EEex_Sprite_GetLocalInt(sp, 'SQFOED') ~= 1 then share(sp, from, want) end
	EEex_Sprite_SetLocalInt(sp, 'SQFOEP', 0)
	return true
end

local function scan(area)
	local party, waiting, key = {}, false, keyOf()
	local last = PSXP7_LastPortrait and PSXP7_LastPortrait() or 5
	for i = 0, last do
		local m = EEex_Sprite_GetInPortrait(i)
		if m then party[m.m_id] = true end
	end
	for _, list in ipairs({ 'm_lVertSort', 'm_lVertSortBack' }) do
		EEex_Utility_IterateCPtrList(area[list], function(id)
			local o = EEex_GameObject_Get(id)
			if not o or o.m_objectType ~= 49 then return end
			local sp = EEex_GameObject_CastUserType(o)
			if EEex_BAnd(sp.m_baseStats.m_generalState, DEAD) ~= 0 or sp.m_baseStats.m_hitPoints < 1 then return end
			if not settle(sp) then waiting = true return end
			local want = (sp.m_typeAI.m_EnemyAlly >= EA_EVILCUTOFF and not party[sp.m_id]) and key or 0
			if EEex_Sprite_GetLocalInt(sp, TAG) ~= want then
				change(sp, want)
				if not settle(sp) then waiting = true end
			end
		end)
	end
	return waiting
end

function SQFoe_Tick()
	local now = Infinity_GetClockTicks()
	if T.next and now < T.next then return false end
	T.next = now + T.PERIOD
	local area = EEex_Area_GetVisible()
	if area and EEex_Sprite_GetInPortrait(0) then
		local ok, waiting = pcall(scan, area)
		if not ok then T.lastError = tostring(waiting) elseif waiting then T.next = now + 50 end
	end
	return false
end

-----------------------
-- Options page       --
-----------------------
-- colours in the texts are ^0xAABBGGRR (blue before red)
-- (section "Enemy strength" of SQOPT.menu; rows 1 to 4 = T.ORDER, steps from 0)

T.TXT = {
	levels = { "SQ_OPT_TXT_1675", "SQ_OPT_TXT_1676", "SQ_OPT_TXT_1677", "SQ_OPT_TXT_1678" },
	rows = { "SQ_OPT_TXT_1679", "SQ_OPT_TXT_1680", "SQ_OPT_TXT_1681", "SQ_OPT_TXT_1682" },
	help = "SQ_OPT_TXT_1683", better = "SQ_OPT_TXT_1684", worse = "SQ_OPT_TXT_1685", note = "SQ_OPT_TXT_1686",
	combat = "SQ_OPT_TXT_1687", noGame = "SQ_OPT_TXT_1688",
}

local function inGame() return SQOpt_InGame ~= nil and SQOpt_InGame() == true end
-- without a game (main menu): the game's own values are shown and nothing can be changed
local function value(row) local id = T.ORDER[row] return inGame() and SQFoe_Get(id) or T.RANGES[id][4] end
local function place(row, v) local r = T.RANGES[T.ORDER[row]] return (v - r[1]) / r[3] end
local function own(row) return place(row, T.RANGES[T.ORDER[row]][4]) end

function SQFoe_Shown() return SQOpt_IsFoes ~= nil and SQOpt_IsFoes() end
function SQFoe_LevelText(n)
	return (SQFoe_LevelShown(n) and '^0xffd2eefa' or '') .. T.TXT.levels[n]
end
function SQFoe_LevelShown(n) return SQFoe_Shown() and (inGame() and SQFoe_Preset() or 1) == n end
function SQFoe_LevelClick(n) if inGame() then SQFoe_SetPreset(n) end end
function SQFoe_RowName(row) return T.TXT.rows[row] end
function SQFoe_RowValue(row)
	local v = value(row)
	local colour = v == T.RANGES[T.ORDER[row]][4] and '' or '^0xff101090'
	if T.RANGES[T.ORDER[row]][4] == 100 then return colour .. v .. ' %' end
	if v == 0 then return '0' end
	return colour .. ((v > 0 and T.TXT.better or T.TXT.worse):gsub('#', tostring(math.abs(v))))
end
-- the piece of the bar from step k to the next: between the game's own value and the chosen one
function SQFoe_BarShown(row, k)
	if not SQFoe_Shown() then return false end
	local a, b = own(row), place(row, value(row))
	return k >= math.min(a, b) and k < math.max(a, b)
end
function SQFoe_OwnShown(row, k) return SQFoe_Shown() and own(row) == k end
function SQFoe_MarkShown(row, k) return SQFoe_Shown() and place(row, value(row)) == k end
function SQFoe_BarClick(row, k)
	local id = T.ORDER[row]
	if inGame() then SQFoe_Set(id, T.RANGES[id][1] + k * T.RANGES[id][3]) end
end
function SQFoe_StepClick(row, by)
	local id = T.ORDER[row]
	if inGame() then SQFoe_Set(id, SQFoe_Get(id) + by * T.RANGES[id][3]) end
end
function SQFoe_Note()
	if not inGame() then return '^0xff101090' .. T.TXT.noGame end
	return SQFoe_InCombat() and ('^0xff101090' .. T.TXT.combat) or T.TXT.note
end

local function pushTick()
	if not Infinity_IsMenuOnStack('SQFOE_TICK') then Infinity_PushMenu('SQFOE_TICK') end
end

if not T.listenersAdded then
	T.listenersAdded = true
	EEex_Menu_AddMainFileLoadedListener(function() EEex_Menu_LoadFile('SQFOE') end)
	EEex_Sprite_AddLoadedListener(function() T.next = nil pcall(pushTick) end)
	EEex_GameState_AddInitializedListener(pushTick)
	EEex_Menu_AddAfterMainFileReloadedListener(pushTick)
end
