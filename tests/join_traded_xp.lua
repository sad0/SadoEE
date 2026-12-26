-- Join level vs XP Exchange (issue #60, from Endarire's fork 1.0.25.2): XP a member traded away (local SY#XPSPT)
-- stays out of the XP he is raised to; a member who never traded is raised as before; a respec loan (SQRESPLN) is
-- kept on top. Run from the repository root:  luajit tests/join_traded_xp.lua   (or lua5.1)
local clock, members, hero = 0, {}, nil
local function newSprite(id, xp, locals)
	local sp = { m_id = id, m_baseStats = { m_xp = xp }, locals = locals or {} }
	members[id] = sp
	return sp
end
function Infinity_GetClockTicks() return clock end
function EEex_GameObject_Get(id) return members[id] end
function EEex_GameObject_CastUserType(o) return o end
function EEex_GameObject_ApplyEffect() end
function EEex_Sprite_GetLocalInt(sp, k) return sp.locals[k] or 0 end
function EEex_Sprite_SetLocalInt(sp, k, v) sp.locals[k] = v end
function EEex_Menu_AddMainFileLoadedListener() end
function EEex_GameState_AddInitializedListener() end
function EEex_Sprite_AddLoadedListener() end
function EEex_Menu_AddAfterMainFileReloadedListener() end
local party = {}
function PSXP7_Party()
	local p = { count = #party, size = 32, portraits = {}, chars = { [0] = hero.m_id } }
	for i, id in ipairs(party) do p.portraits[i - 1] = id end
	return p
end
dofile('SadoEE/qol/M_SQJOIN.lua')
SQJoin.MODE = 1      -- 90 %

local failed = false
local function look() clock = clock + 1000 SQJoin_Tick() end
local function join(sp)
	party = { hero.m_id }
	SQJoin.known = nil
	look()                       -- the party as it was, noted
	party = { hero.m_id, sp.m_id }
	look()                       -- he joins
	return sp.m_baseStats.m_xp
end
local function check(name, got, want)
	if got ~= want then failed = true io.write('FAIL ', name, ': ', tostring(got), ' (want ', tostring(want), ')\n') end
end

hero = newSprite(1, 2000000)
check('never traded, 300,000 XP', join(newSprite(2, 300000)), 1800000)
check('traded 1,000,000, holds 1,000,000', join(newSprite(3, 1000000, { ['SY#XPSPT'] = 1000000 })), 1000000)
check('traded 1,000,000, holds 300,000', join(newSprite(4, 300000, { ['SY#XPSPT'] = 1000000 })), 800000)
check('gave all up (SY#XPRST)', join(newSprite(5, 0, { ['SY#XPRST'] = 1 })), 0)
check('respec loan kept on top', join(newSprite(6, 100000, { SQRESPLN = 50000 })), 1850000)

-- a member in the party gives all his XP up for a new class: what he held is counted as traded at the next look
local m = newSprite(7, 0)
join(m)
check('raised before giving up', m.m_baseStats.m_xp, 1800000)
m.m_baseStats.m_xp, m.locals['SY#XPRST'] = 0, 1
look()
check('given up noted as traded', m.locals['SY#XPSPT'], 1800000)
check('reset flag cleared', m.locals['SY#XPRST'], 0)

io.write(failed and 'FAILED\n' or 'OK: join level leaves traded XP out, raises the others as before\n')
os.exit(failed and 1 or 0)
