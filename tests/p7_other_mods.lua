-- Regression check (#40 big party vs other mods, issue #38, Endarire 2026-12-16): the helpers lib/party.tpa points
-- other mods' Lua at (PSXP7_LastPortrait / PSXP7_LastCharacter / PSXP7_CharacterID) and Spirit of Power's grant
-- (OlvynSpells / High Power MEPR765: at least 6 clerics, every cleric gets it, `from` = first portrait index).
-- Run from the repository root:  luajit tests/p7_other_mods.lua   (or lua5.1)
local stub
stub = setmetatable({}, { __call = function() return stub end, __index = function() return stub end,
	__newindex = function() end, __concat = function() return '' end })
setmetatable(_G, { __index = function(_, k)
	if k:match('^EEex') or k:match('^Infinity') or k:match('^C%u') then return stub end
	return nil
end })
print = function() end

-- a fake memory (EEex_Read32) and fake sprites (EEex_GameObject_Get), before the file wraps the EEex getters
local mem, sprites, queued = {}, {}, {}
function EEex_Read32(a) return mem[a] or -1 end
function EEex_GameObject_Get(id) return sprites[id] end
function EEex_Sprite_GetInPortrait(i) return nil end -- EEex's own (6 entries): replaced by the wrapper when enabled
function EEex_Sprite_GetInPortraitID(i) return -1 end
function EEex_Sprite_GetPortraitIndex(s) return -1 end
function EEex_Sprite_GetCharacterIndex(s) return -1 end
local KITS = {}
function EEex_Sprite_GetStat(sp, stat) return stat == 152 and (KITS[sp.m_id] or 0) or 0 end
function EEex_Action_QueueResponseStringOnAIBase(text, sp) queued[#queued + 1] = { text = text, id = sp.m_id } end
local numChars = 6
function Infinity_GetNumCharacters() return numChars end
EngineGlobals = { g_pBaldurChitin = { m_pObjectGame = 'game' } }
function EEex_UDToPtr() return 0x100000 end

local chunk, e = loadfile('SadoEE/M_PSXP7.lua')
if not chunk then io.write('FAIL load: ', tostring(e), '\n') os.exit(1) end
local ok, err = pcall(chunk)
if not ok then io.write('FAIL run: ', tostring(err), '\n') os.exit(1) end

local failed = false
local function check(cond, what) if not cond then failed = true io.write('FAIL ', what, '\n') end end

-- engine patch off: 6 members, the game's arrays (game + 0x6600)
for i = 0, 5 do mem[0x100000 + 0x6600 + i * 4] = 1000 + i end
check(PSXP7_LastPortrait() == 5 and PSXP7_LastCharacter() == 5, 'off: last index must be 5')
check(PSXP7_CharacterID(2) == 1002 and PSXP7_CharacterID(6) == -1, 'off: CharacterID reads the game array, 0-5 only')

-- engine patch on, 10 members: join order = portrait order = ids 2000..2009 in Z.mem
local Z = PSXP7
Z.enabled, Z.n, Z.mem = true, 32, 0x200000
numChars = 10
local CLASSES = { 3, 2, 8, 3, 1, 14, 3, 15, 18, 5 } -- clerics: portraits 0, 2, 3, 5, 6, 7, 8 (7 of 10)
for i = 0, Z.n - 1 do
	local id = i < numChars and 2000 + i or -1
	mem[Z.mem + i * 4] = id
	mem[Z.mem + Z.n * 4 + i * 4] = id
	if id ~= -1 then sprites[id] = { m_id = id, m_typeAI = { m_Class = CLASSES[i + 1] } } end
end
check(PSXP7_LastPortrait() == 9, 'on: LastPortrait must be 9, got ' .. tostring(PSXP7_LastPortrait()))
check(PSXP7_LastCharacter() == 31, 'on: LastCharacter must cover the whole join-order array')
check(PSXP7_CharacterID(8) == 2008 and PSXP7_CharacterID(12) == -1 and PSXP7_CharacterID(40) == -1, 'on: CharacterID')
check(EEex_Sprite_GetInPortrait(9) == sprites[2009], 'on: wrapped GetInPortrait must reach member 10')

check(PSXP7_MESpipolReady() == true, 'Spirit of Power: 7 clerics must be ready')
PSXP7_MESpipolGrant(6)
check(#queued == 3, 'Grant(6): clerics 7+ only (3), got ' .. #queued)
for _, q in ipairs(queued) do
	check(q.text == 'AddSpecialAbility("MEPR765")', 'Grant: action text')
	check(q.id >= 2006, 'Grant(6): a member of the first 6 was given it')
end
queued = {}
PSXP7_MESpipolGrant(0)
check(#queued == 7, 'Grant(0): every cleric (7), got ' .. #queued)
for _, q in ipairs(queued) do
	local c = CLASSES[q.id - 2000 + 1]
	check(c ~= 1 and c ~= 2 and c ~= 5, 'Grant(0): a non-cleric was given it')
end

-- kits (Endarire 2026-12-16): one deity = unkitted (0 / 0x4000) + one kit
KITS[2000], KITS[2002], KITS[2003] = 0x4000, 0x4001, 0x4001  -- 0x4000 = unkitted
KITS[2005], KITS[2006], KITS[2007], KITS[2008] = 0x4001, 0x4002, 0x4002, 0x4002
-- unkitted 1 + kit 4001 x3 = 4, + kit 4002 x3 = 4: no group of 6
check(PSXP7_MESpipolReady() == false, 'kits: two deities of 4 must not be ready')
KITS[2006], KITS[2007] = 0x4001, 0
-- unkitted 2000, 2007 + kit 4001: 2002, 2003, 2005, 2006 = 6; 2008 (kit 4002) left out
check(PSXP7_MESpipolReady() == true, 'kits: unkitted + one kit = 6 must be ready')
queued = {}
PSXP7_MESpipolGrant(0)
check(#queued == 6, 'kits: Grant(0) gives the 6 of one deity, got ' .. #queued)
for _, q in ipairs(queued) do check(q.id ~= 2008, 'kits: the cleric of another deity got it') end
queued = {}
PSXP7_MESpipolGrant(6)
check(#queued == 2, 'kits: Grant(6) gives clerics 7+ of the deity only (2006, 2007), got ' .. #queued)
for k in pairs(KITS) do KITS[k] = nil end

-- teleports: members 7+ follow (portraits 6..9)
queued = {}
PSXP7_LeaveAreaRest('AR0602', 100, 200)
check(#queued == 4, 'teleport: 4 members 7+ must leave, got ' .. #queued)
for _, q in ipairs(queued) do
	check(q.text == 'LeaveAreaLUA("AR0602","",[100.200],0)', 'teleport: action ' .. q.text)
	check(q.id >= 2006, 'teleport: a member of the first 6 was moved twice')
end
queued = {}
PSXP7_LeaveAreaRest('AR0602', 100, 200, 50, 40)
for _, q in ipairs(queued) do
	local x, y = q.text:match('%[(%d+)%.(%d+)%]')
	check(tonumber(x) < 50 and tonumber(y) < 40, 'teleport scatter: point outside the area')
end
queued = {}
PSXP7_LeaveAreaRest('', 1, 1)
check(#queued == 0, 'teleport: no area, nothing')
-- Effect Menu: stat 659 on member 9
function EEex_Sprite_GetExtendedStat(sp, stat) return (sp.m_id == 2008 and stat == 659) and 1 or 0 end
check(PSXP7_AnyExtStat(659) == true and PSXP7_AnyExtStat(660) == false, 'AnyExtStat')

-- only 5 clerics: not ready
sprites[2006].m_typeAI.m_Class = 2
sprites[2007].m_typeAI.m_Class = 2
check(PSXP7_MESpipolReady() == false, 'Spirit of Power: 5 clerics must not be ready')

io.write(failed and 'FAILED\n' or 'OK: other mods see members 7+, Spirit of Power counts every cleric\n')
os.exit(failed and 1 or 0)
