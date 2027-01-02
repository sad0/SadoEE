-- Enemy strength (issue #74), M_SQFOE.lua against a small model of the engine's effect pass: who gets it, the current
-- hit points' share, changes, a save and load, combat. Run from the repository root:  lua5.1 tests/enemy_strength.lua
local globals, ticks, objects, party = {}, 0, {}, {}
local area = { m_nBattleSongCounter = 0, m_nDamageCounter = 0, m_lVertSort = {}, m_lVertSortBack = {} }
local function noop() end
function EEex_GameState_GetGlobalInt(k) return globals[k] or 0 end
function EEex_GameState_SetGlobalInt(k, v) globals[k] = v end
function EEex_Area_GetVisible() return area end
function EEex_Sprite_GetInPortrait(i) return party[i] end
function EEex_Utility_IterateCPtrList(l, f) for _, id in ipairs(l) do f(id) end end
function EEex_GameObject_Get(id) return objects[id] end
function EEex_GameObject_CastUserType(o) return o end
function EEex_BAnd(a, b) local r, p = 0, 1 while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + p end
	a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2 end return r end
function EEex_Sprite_GetLocalInt(s, k) return s.locals[k] or 0 end
function EEex_Sprite_SetLocalInt(s, k, v) assert(v == math.floor(v), 'whole ' .. k) s.locals[k] = v end
function EEex_Sprite_GetStat(s, n) return s.stats[n] end
function Infinity_GetClockTicks() return ticks end
function Infinity_IsMenuOnStack() return true end
Infinity_PushMenu, EEex_Menu_LoadFile = noop, noop
EEex_Menu_AddMainFileLoadedListener, EEex_Menu_AddAfterMainFileReloadedListener = noop, noop
EEex_Sprite_AddLoadedListener, EEex_GameState_AddInitializedListener = noop, noop
function EEex_GameObject_ApplyEffect(s, t)
	if t.effectID == 321 then
		for i = #s.effects, 1, -1 do if s.effects[i].m_sourceRes == t.res then table.remove(s.effects, i) end end
		return
	end
	assert(t.durationType == 0 and t.duration * 15 < 2 ^ 31, 'lasting, never written in the base values')
	s.effects[#s.effects + 1] = t
end
-- an effect pass: the stats again from the base, the current hit points cut to the maximum
local function pass(s)
	local st = { [1] = s.max, [2] = s.ac, [7] = s.thac0, dmg = {} }
	for _, t in ipairs(s.effects) do
		if t.effectID == 18 then assert(t.dwFlags == 3) st[1] = st[1] + t.effectAmount end
		if t.effectID == 54 then st[7] = st[7] - t.effectAmount end
		if t.effectID == 0 then st[2] = st[2] - t.effectAmount end
		if t.effectID == 332 then st.dmg[t.dwFlags] = (st.dmg[t.dwFlags] or 0) + t.effectAmount end
	end
	s.stats = st
	s.m_baseStats.m_hitPoints = math.min(s.m_baseStats.m_hitPoints, st[1])
end
local function creature(ea, hp, max, built)
	local id = #objects + 1
	local s = { m_id = id, m_objectType = 49, m_typeAI = { m_EnemyAlly = ea }, max = max, ac = 5, thac0 = 15,
		m_baseStats = { m_hitPoints = hp, m_generalState = 0 }, locals = {}, effects = {}, stats = { [1] = 0 } }
	objects[id] = s
	table.insert(area.m_lVertSort, id)
	if built ~= false then pass(s) end
	return s
end
local function step(ms) ticks = ticks + ms SQFoe_Tick() assert(not SQFoe.lastError, SQFoe.lastError) end
local function run() for _ = 1, 4 do step(600) for _, s in ipairs(objects) do pass(s) end end end

dofile('SadoEE/qol/M_SQFOE.lua')
local failed = 0
local function check(name, got, want)
	if got ~= want then failed = failed + 1 io.write('FAIL ', name, ': ', tostring(got), ', not ', tostring(want), '\n') end
end
local function hp(s) return s.m_baseStats.m_hitPoints .. '/' .. s.stats[1] end

local hero, foe, hurt, guard, pet = creature(2, 50, 50), creature(255, 40, 40), creature(255, 10, 40), creature(128, 30, 30), creature(4, 20, 20)
party[0] = hero
run()
check('default: nothing added', #foe.effects, 0)
check('default is the first level', SQFoe_Preset(), 1)

check('level 3', SQFoe_SetPreset(3), true)
run()
check('enemy at 200 %', hp(foe), '80/80')
check('a wounded one stays at a quarter', hp(hurt), '20/80')
check('THAC0', foe.stats[7], 12)
check('armor class', foe.stats[2], 2)
-- as the engine: a hit of type n takes the general slot (0), then the type's own on top
local function hit(s, n) return math.floor(math.floor(100 * (100 + (s.stats.dmg[0] or 0)) / 100) * (100 + (s.stats.dmg[n] or 0)) / 100) end
check('damage, every type', hit(foe, 1) .. ' ' .. hit(foe, 10), '120 120')
check('hero, neutral and ally untouched', #hero.effects + #guard.effects + #pet.effects, 0)
local n = #foe.effects
run()
check('given once', #foe.effects, n)

-- wounds stay wounds while nothing changes (a save and load too: locals and effects are saved with the creature)
foe.m_baseStats.m_hitPoints = 33
run()
check('no healing', hp(foe), '33/80')

-- combat: refused; after it: changed, in proportion
area.m_nBattleSongCounter = 10
check('refused in combat', SQFoe_Set('HP', 50), false)
check('level refused in combat', SQFoe_SetPreset(1), false)
check('unchanged', SQFoe_Get('HP'), 200)
-- a neutral one turned hostile and a summon, in the middle of a fight
guard.m_typeAI.m_EnemyAlly = 255
local late = creature(255, 9, 9, false)
step(600)
check('values not built yet: wait', #late.effects, 0)
run()
check('neutral turned hostile', hp(guard), '60/60')
check('summoned later', hp(late), '18/18')
area.m_nBattleSongCounter = 0
area.m_nDamageCounter = 5
check('damage counter is combat too', SQFoe_InCombat(), true)
area.m_nDamageCounter = 0
foe.m_baseStats.m_hitPoints = 40
check('set', SQFoe_Set('HP', 300), true)
check('own values', SQFoe_Preset(), 0)
run()
check('200 to 300 %', hp(foe), '60/120')

-- charmed, then hostile again; joins the party
foe.m_typeAI.m_EnemyAlly = 5
run()
check('charmed: its own values', hp(foe) .. ' ' .. #foe.effects, '20/40 0')
foe.m_typeAI.m_EnemyAlly = 255
run()
check('hostile again', hp(foe), '60/120')
party[1] = foe
run()
check('in the party: its own values', hp(foe) .. ' ' .. #foe.effects, '20/40 0')
party[1] = nil

-- a saved game stopped between the effect and the current hit points
SQFoe_Set('HP', 400)
step(600)
pass(guard)
run()
check('finished later', hp(guard), '120/120')

-- weaker, limits, the dead, a huge one
SQFoe_Set('HP', 50)
run()
check('50 %', hp(guard), '15/15')
SQFoe_Set('HP', 100000)
check('highest', SQFoe_Get('HP'), 500)
SQFoe_Set('THAC0', -50)
check('lowest', SQFoe_Get('THAC0'), -5)
SQFoe_Set('DAMAGE', 134)
check('whole steps', SQFoe_Get('DAMAGE'), 130)
local dead, huge = creature(255, 0, 40), creature(255, 9000, 9000)
dead.m_baseStats.m_generalState = 0x800
run()
check('a dead one is left alone', hp(dead) .. ' ' .. #dead.effects, '0/40 0')
check('16-bit hit points', hp(huge), '32000/32000')

SQFoe_SetPreset(1)
run()
check('back to the game', hp(guard) .. ' ' .. #guard.effects .. ' ' .. hp(huge), '30/30 0 9000/9000')

-- the options page: every item of the section written by src/build_foe_menu.py answers, and the steps are the module's
local sec, playing = 'foes', true
function SQOpt_IsFoes() return sec == 'foes' end
function SQOpt_InGame() return playing end
local menu = assert(io.open('SadoEE/qol/SQOPT.menu')):read('*a')
local part = menu:match('enemy strength: begin(.-)enemy strength: end')
local calls = 0
local function shown(name, row)
	local n, at = 0, nil
	for k in part:gmatch('"' .. name .. '%(' .. row .. ',(%d+)%)"') do
		if _G[name](row, tonumber(k)) then n, at = n + 1, tonumber(k) end
	end
	return n, at
end
for kind, code in part:gmatch('(%w+) "([^"]+)"') do
	if kind == 'enabled' or kind == 'lua' then
		calls = calls + 1
		local v = assert((loadstring or load)('return ' .. code))()
		check(code, type(v), kind == 'enabled' and 'boolean' or 'string')
	end
end
check('items found', calls > 200, true)
for row, id in ipairs(SQFoe.ORDER) do
	local r, last = SQFoe.RANGES[id], -1
	for k in part:gmatch('BarClick%(' .. row .. ',(%d+)%)') do last = math.max(last, tonumber(k)) end
	check('steps of ' .. id, last, (r[2] - r[1]) / r[3])
	SQFoe_BarClick(row, last)
	check('end of the bar ' .. id, SQFoe_Get(id), r[2])
	SQFoe_StepClick(row, 1)
	check('no further ' .. id, SQFoe_Get(id), r[2])
	local n, at = shown('SQFoe_MarkShown', row)
	check('one mark (frame and colour) ' .. id, n .. ' ' .. at, '2 ' .. last)
	check('one own value ' .. id, (shown('SQFoe_OwnShown', row)), 1)
	check('bar ' .. id, (shown('SQFoe_BarShown', row)), (r[2] - r[4]) / r[3])
	SQFoe_BarClick(row, 0)
	check('start of the bar ' .. id, SQFoe_Get(id), r[1])
end
check('worse', SQFoe_RowValue(2), '^0xff101090' .. (SQFoe.TXT.worse:gsub('#', '5')))
SQFoe_LevelClick(2)
check('level by its button', SQFoe_Preset() .. ' ' .. SQFoe_RowValue(1), '2 ^0xff101090150 %')
area.m_nBattleSongCounter = 1
SQFoe_LevelClick(4)
SQFoe_StepClick(1, 1)
check('page refused in combat', SQFoe_Preset() .. ' ' .. SQFoe_Note(), '2 ^0xff101090' .. SQFoe.TXT.combat)
area.m_nBattleSongCounter = 0
playing = false
SQFoe_LevelClick(4)
check('no game: the game\'s own values shown', SQFoe_RowValue(1) .. tostring(SQFoe_LevelShown(1)), '100 %true')
playing = true
check('no game: nothing changed', SQFoe_Preset(), 2)
sec = 'party'
check('hidden in another section', tostring(SQFoe_Shown()) .. tostring(SQFoe_MarkShown(1, 4)), 'falsefalse')

if failed > 0 then os.exit(1) end
io.write('enemy_strength: all checks passed\n')
