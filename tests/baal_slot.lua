-- Bhaalspawn powers for companions and recruits (issue #69, Summer201D 2027-01-01). The engine's skills step hands them
-- out when the creation screen's party slot (+0x804) is 0, the protagonist's. SQRespec.slotOff holds another number
-- there while our class panels run and slotBack puts the old value back. Only the slot is checked here, not the game.
-- Run from the repository root:  luajit tests/baal_slot.lua
local failed = false
local function check(name, got, want)
	if got ~= want then failed = true io.write('FAIL ', name, ': ', tostring(got), ' (want ', tostring(want), ')\n') end
end

-- ---- the engine, as far as this goes ----
local mem = {}
local CC = 0x1000
function EEex_UDToPtr() return CC end
function EEex_ReadU32(a) return mem[a] or 0 end
function EEex_WriteU32(a, v) mem[a] = v end
function EEex_WriteU8() end
function EEex_GameObject_Get(id) return nil end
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


local SLOT = CC + 0x804
for _, old in ipairs({ 0, 3 }) do
	mem[SLOT] = old
	T.slotOff()
	check('a respec or a created recruit is not in slot 0', mem[SLOT], 1)
	T.slotOff()          -- every tick of the recruit's panels
	T.slotBack()
	check('the first value comes back after several calls', mem[SLOT], old)
	mem[SLOT] = 5        -- the game's own creation wrote it since
	T.slotBack()
	check('slotBack alone changes nothing', mem[SLOT], 5)
end
mem[SLOT] = 0
T.slotOff(4)
check('an import holds the slot it joins', mem[SLOT], 4)
T.slotBack()
T.slotOff(0)
check('never 0, even with an empty party', mem[SLOT], 1)
T.slotBack()
check('back to 0', mem[SLOT], 0)

io.write(failed and 'FAILED\n' or 'OK: the creation screen slot is held away from 0, then restored\n')
os.exit(failed and 1 or 0)
