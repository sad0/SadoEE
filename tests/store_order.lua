-- Regression check for issue #63 (store items reordered as soon as #40 Big party is installed: armor first, bolts
-- last, Cassius Jonus 2026-12-26). M_PSXENG.lua keeps the game's own store order by default; wishlisted items
-- (Ctrl + click) still come first, a row clicked still reaches the right engine row, and PSXEng.SORT set from the
-- console still sorts. Run from the repository root:  lua5.1 tests/store_order.lua   (or luajit)
local ITM = { BOLT01 = { 31, 1 }, SW1H01 = { 20, 15 }, ARROW01 = { 5, 1 }, LEAT01 = { 2, 6 }, POTN08 = { 9, 50 },
	SHLD01 = { 12, 1 }, HELM01 = { 7, 12 } } -- resref -> { ITM type, price }
local ids, nextId, globals, selected = {}, 0, {}, {}
function EEex_GameState_GetGlobalInt(k) return globals[k] or 0 end
function EEex_GameState_SetGlobalInt(k, v) globals[k] = v end
function EEex_Key_IsDown() return false end
function EEex_Key_GetFromName() return 0 end
function EEex_Resource_Demand(res) return ITM[res] and res or nil end
function EEex_UDToPtr(p) nextId = nextId + 1000 ids[nextId] = p return nextId end
function EEex_ReadU16(p) return ITM[ids[p - 0x1C]][1] end
function EEex_ReadU32(p) return ITM[ids[p - 0x34]][2] end
local function noop() end
EEex_Menu_AddMainFileLoadedListener, EEex_Menu_AddAfterMainFileReloadedListener = noop, noop
EEex_Sprite_AddLoadedListener, EEex_GameState_AddInitializedListener = noop, noop
Infinity_PushMenu, Infinity_IsMenuOnStack = noop, function() return true end
print = noop
store = {}
local cls = {}
cls.__index = cls
cls.SelectStoreItem = function(self, i) selected[#selected + 1] = i end
cls.SetStoreItemCount = noop
cls.UpdateBuySellPanel = noop
storeScreen = setmetatable({}, cls)

assert(pcall(loadfile('SadoEE/M_PSXENG.lua')))
assert(PSXEng_HookStore(), 'store hooked')

local failed = false
local function check(name, cond) if not cond then failed = true io.write('FAIL ', name, '\n') end end
local GAME = { 'BOLT01', 'SW1H01', 'ARROW01', 'LEAT01', 'POTN08', 'SHLD01', 'HELM01' } -- the store's own order
local function engineWrite() -- what CScreenStore::UpdateBuySellPanel does: a fresh list in store.storeItems
	local t = {}
	for i, r in ipairs(GAME) do t[i] = { item = { res = r }, label = r } end
	store.storeItems = t
	local out = {}
	for i = 1, #GAME do out[i] = store.storeItems[i].item.res end
	return table.concat(out, ' ')
end
local function click(row) selected = {} storeScreen:SelectStoreItem(row, true) return selected[1] end

check('default: the game order', engineWrite() == table.concat(GAME, ' '))
check('default: row 2 is engine row 2', click(2) == 2)
PSXEng_ToggleWish('HELM01')
check('wishlist first, the rest in the game order',
	engineWrite() == 'HELM01 BOLT01 SW1H01 ARROW01 LEAT01 POTN08 SHLD01')
check('wishlist: row 0 is engine row 6', click(0) == 6)
check('wishlist: row 1 is engine row 0', click(1) == 0)
PSXEng_ToggleWish('HELM01')
PSXEng.SORT = 'type'
check("console PSXEng.SORT = 'type' sorts", engineWrite() == 'LEAT01 ARROW01 HELM01 POTN08 SHLD01 SW1H01 BOLT01')

if failed then os.exit(1) end
io.write('store_order: all checks passed\n')
