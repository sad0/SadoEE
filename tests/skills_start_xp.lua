-- Skills step vs the campaign's START_XP (issue #65, Summer201D 2026-12-30). The engine's skills step
-- (OnMenuButtonClick case 9) opens the creation page when the character's XP is at least START_XP, else it takes him
-- for an import to raise and opens the level-up page, which forgets the first level's points. A respec / camp recruit
-- is held at level 1 with 0 XP: in SoD (64000), BG2 (89000) and ToB (2500000) that gave a Fighter 2 points and a
-- Sorcerer no level-1 spells. Here the engine's choice is modelled; the XP must be back as it was after the click,
-- and every other step must see the XP untouched. Run from the repository root:  luajit tests/skills_start_xp.lua
local failed = false
local function check(name, got, want)
	if got ~= want then failed = true io.write('FAIL ', name, ': ', tostring(got), ' (want ', tostring(want), ')\n') end
end

-- ---- the engine, as far as this goes ----
local mem = {}
local CC = 0x1000
local START_XP = 0
local page, xpSeen
local hero = { m_id = 7, m_objectType = 49, m_baseStats = { m_xp = 0, m_level1 = 1 }, m_derivedStats = {} }
createCharScreen = {}
function createCharScreen:OnMenuButtonClick()
	xpSeen = hero.m_baseStats.m_xp
	if mem[CC + 0x768] == 9 then
		-- cmp r8d (START_XP), r9d (sprite XP) ; ja -> OnLevelUp (unsigned)
		page = (START_XP > hero.m_baseStats.m_xp) and 'level-up' or 'creation'
	else
		page = 'other'
	end
end
function EEex_UDToPtr() return CC end
function EEex_ReadU32(a) return mem[a] or 0 end
function EEex_WriteU32(a, v) mem[a] = v end
function EEex_WriteU8() end
function EEex_GameObject_Get(id) return id == hero.m_id and hero or nil end
function EEex_GameObject_CastUserType(o) return o end
function EEex_GameObject_ApplyEffect() end
function Infinity_IsMenuOnStack() return false end
function Infinity_GetClockTicks() return 0 end
function EEex_Menu_AddMainFileLoadedListener() end
function EEex_Sprite_AddLoadedListener() end
function EEex_GameState_AddInitializedListener() end
function EEex_Menu_AddAfterMainFileReloadedListener() end
function SQ_Addr() return nil end
function SQ_Missing() return true end
SQ_UNKNOWN_BUILD = 'skipped: unknown engine build'
local realPrint = print
print = function() end
dofile('SadoEE/camp/M_SQRESP.lua')
print = realPrint
local T = SQRespec
T.refreshStats = function() end

local function openAt(stepNo, startXP, xp)
	mem[CC + 0x768], START_XP, hero.m_baseStats.m_xp, page, xpSeen = stepNo, startXP, xp, nil, nil
	T.openStep(hero, function() createCharScreen:OnMenuButtonClick() end)
	return page
end

for _, c in ipairs({ { 'BG1', 0 }, { 'SoD', 64000 }, { 'BG2', 89000 }, { 'ToB', 2500000 }, { 'mod', 8000000 } }) do
	check(c[1] .. ': skills page', openAt(9, c[2], 0), 'creation')
	check(c[1] .. ': XP back after the click', hero.m_baseStats.m_xp, 0)
end
-- a camp recruit made in "create" mode holds 0 too; one that kept some XP gets it back exactly
openAt(9, 89000, 1234)
check('XP held before the click comes back', hero.m_baseStats.m_xp, 1234)
-- other steps: nothing changes
check('race step page', openAt(3, 64000, 0), 'other')
check('race step sees the XP as it is', xpSeen, 0)
check('spells step sees the XP as it is', (openAt(11, 64000, 0) and xpSeen), 0)
-- an error in the click still gives the XP back
mem[CC + 0x768], hero.m_baseStats.m_xp = 9, 0
local ok = pcall(T.openStep, hero, function() error('boom') end)
check('error passed on', ok, false)
check('XP back after an error', hero.m_baseStats.m_xp, 0)

-- the fix itself is needed: without it (plain click) SoD gives the level-up page
mem[CC + 0x768], START_XP, hero.m_baseStats.m_xp = 9, 64000, 0
createCharScreen:OnMenuButtonClick()
check('control: plain click in SoD', page, 'level-up')

io.write(failed and 'FAILED\n' or 'OK: the skills step opens the creation page whatever the campaign START_XP\n')
os.exit(failed and 1 or 0)
