--[[
SadoQoL component #17 - Withers' respec (John 2026-10-23). Design notes: SadoQoL/docs/RESPEC.md.

Withers (the lich at the rest camp) recreates a party member from scratch, free: race, class (single / multi),
kit, alignment, abilities (the game's own dice, Re-roll / Store / Recall, Auto-Roll from the Auto-Roller mod),
weapon proficiencies, thief skills, spells, hated race... in the game's OWN character creation panels, opened over
the world on that member. Name, gender, portrait, voice, colours, inventory and XP are kept. Once begun it cannot
be undone (Withers warns first). At the end the member is level 1 with level-1 hit points, and gets his XP back:
the game's level-up screens take him up again.

How: CScreenCreateChar works on the sprite id at +0x770, its current step at +0x768 (3 race, 4 class, 6 kit,
7 alignment, 8 abilities, 9 / 14 skills and proficiencies, 11-13 spells, ...; 15 = appearance, where we stop).
createCharScreen:OnMenuButtonClick() opens the panel of the current step; each panel's Done
(OnDoneButtonClick) applies it (CompleteCharacterClass, CompleteCharacterAbilities, ...) and moves the step on.
The SQRESP_TICK menu opens the next panel whenever none is open; SQRESPEC (a small bar at the top) shows who
and where, with "Continue" (a panel closed with Back) and, at the end, "Finish".
Engine patch (bytes checked): CompleteCharacterSkills hands out the starting weapon and gold; while a respec runs
(flag byte), that block is skipped (the member keeps his own gear).
Before the panels: RemoveAbilities(cc, sprite, 0, 0) (what dual-classing does to the old class: its spells and
skills), then RemoveNewSpecialAbilities (its special abilities), XP 0.
--]]

SQRespec = SQRespec or {}
local T = SQRespec

-- ---- engine calls (a stub per function: Lua integers in, the return value out; as Party Stash's buildStub) ----
local function bytesLE(v, n)
	local out = {}
	for i = 1, n do out[i] = v % 256 v = math.floor(v / 256) end
	return table.unpack(out)
end

local function buildStub(name, target, nargs)
	local toint, pushint = EEex_Label('Hardcoded_lua_tointegerx'), EEex_Label('Hardcoded_lua_pushinteger')
	local code = {}
	local function emit(...) for _, b in ipairs({ ... }) do code[#code + 1] = b end end
	local function slot(i) return 0x50 + 8 * (i - 1) end
	emit(0x53, 0x56, 0x57)
	emit(0x48, 0x81, 0xEC, bytesLE(0xA0, 4))
	emit(0x48, 0x89, 0xCB)
	for i = 1, nargs do
		emit(0x48, 0x89, 0xD9)
		emit(0xBA, bytesLE(i, 4))
		emit(0x45, 0x31, 0xC0)
		emit(0x48, 0xB8, bytesLE(toint, 8))
		emit(0xFF, 0xD0)
		emit(0x48, 0x89, 0x84, 0x24, bytesLE(slot(i), 4))
	end
	for k = 0, nargs - 5 do   -- arguments 5+ on the stack (SwapItem: 9)
		emit(0x48, 0x8B, 0x84, 0x24, bytesLE(slot(5 + k), 4))
		emit(0x48, 0x89, 0x44, 0x24, 0x20 + 8 * k)
	end
	local regs = { { 0x48, 0x8B, 0x8C }, { 0x48, 0x8B, 0x94 }, { 0x4C, 0x8B, 0x84 }, { 0x4C, 0x8B, 0x8C } }
	for i = 1, math.min(nargs, 4) do
		emit(regs[i][1], regs[i][2], regs[i][3], 0x24, bytesLE(slot(i), 4))
	end
	emit(0x48, 0xB8, bytesLE(target, 8))
	emit(0xFF, 0xD0)
	emit(0x48, 0x89, 0xD9)
	emit(0x48, 0x89, 0xC2)
	emit(0x48, 0xB8, bytesLE(pushint, 8))
	emit(0xFF, 0xD0)
	emit(0xB8, 1, 0, 0, 0)
	emit(0x48, 0x81, 0xC4, bytesLE(0xA0, 4))
	emit(0x5F, 0x5E, 0x5B, 0xC3)
	local addr = EEex_AllocNear(#code)
	EEex_DisableCodeProtection()
	for i, b in ipairs(code) do EEex_WriteU8(addr + i - 1, b) end
	EEex_EnableCodeProtection()
	EEex_ExposeToLua(addr, 'SQRespec_Eng_' .. name)
end

local REMOVE_ABILITIES = SQ_Addr(0x1402AC8D0)     -- CScreenCreateChar::RemoveAbilities(this, sprite, newClass, 1)
-- CGameSprite::RemoveNewSpecialAbilities(sprite, const CDerivedStats* before): takes off the class and kit abilities
-- (CLAB tables: GA_ innates, and every effect of the AP_ spells) of the levels between `before` and now. RemoveAbilities
-- calls it too when its last argument is 1, but with no new class (0) it then GIVES the old class's abilities of all
-- levels back (AddNewSpecialAbilities, 0x1402ACA4A). The panels take the innates off again; the AP_ spells are cast a
-- moment later and nothing removed them: a Kensai recreated as a plain Fighter kept all the Kensai bonuses, and one
-- recreated as a Kensai had them twice (1.0.25.1, measured on BG2EE 2.7.3). So we call it ourselves, from level 0.
local REMOVE_CLASS_ABILITIES = SQ_Addr(0x14036A9B0)
local REMOVE_CLASS_ABILITIES_BYTES = { 0x48, 0x89, 0x5C, 0x24, 0x08, 0x48, 0x89, 0x6C, 0x24, 0x10, 0x48, 0x89, 0x74,
	0x24, 0x18, 0x48, 0x89, 0x7C, 0x24, 0x20, 0x41, 0x56, 0x48, 0x83, 0xEC, 0x20 }
local STATS_SIZE = 0x1000     -- CDerivedStats is smaller than 0xCB0 bytes; only its three levels (+0x46) are read
-- CInfGame::SwapItemPersonal(game, portrait, slot, CItem** hand, short* err, maxCount, bool, 0): the inventory screen's
-- own slot swap, any slot (SwapItemPersonalInventory, Party Stash's, takes the backpack only: "bad slot number" on
-- equipped slots, study copy 2026-10-28). Takes gear off without Party Stash.
local SWAP_ITEM = SQ_Addr(0x14028FF20)
local SWAP_ITEM_PROLOGUE = { 0x40, 0x55, 0x53, 0x56, 0x57, 0x41, 0x54 }

-- CompleteCharacterSkills, after the starting gold: "mov rdx, rdi ; mov [rsp+0xD60], r14" (11 bytes) then the
-- gold + starting weapon block, which ends at SKILLS_AFTER_GEAR (r13d = 1, r12d = 0 there).
local SKILLS_GEAR, SKILLS_GEAR_NEXT, SKILLS_AFTER_GEAR = SQ_Addr(0x1402B385D), SQ_Addr(0x1402B3868), SQ_Addr(0x1402B3AF5)
local SKILLS_GEAR_BYTES = { 0x48, 0x8B, 0xD7, 0x4C, 0x89, 0xB4, 0x24, 0x60, 0x0D, 0x00, 0x00 }

local function byteAt(a) return EEex_ReadU8(a) % 256 end

local function patch()
	if T.status then return end
	if SQ_Missing(REMOVE_ABILITIES, SKILLS_GEAR, SKILLS_GEAR_NEXT, SKILLS_AFTER_GEAR) then T.status = SQ_UNKNOWN_BUILD print('[SadoQoL] respec: ' .. T.status) return end
	for i, b in ipairs(SKILLS_GEAR_BYTES) do
		if byteAt(SKILLS_GEAR + i - 1) ~= b then T.status = 'skipped: unexpected engine code' end
	end
	if T.status then print('[SadoQoL] respec: ' .. T.status) return end
	T.flag = EEex_Malloc(8)
	EEex_WriteU8(T.flag, 0)
	local stub = EEex_JITNear({[[
		mov rdx, rdi
		mov qword ptr ss:[rsp+0xD60], r14
		mov rax, ]], T.flag, [[ #ENDL
		cmp byte ptr ds:[rax], 0
		je sqresp_gear
		mov r13d, 1
		xor r12d, r12d
		jmp ]], SKILLS_AFTER_GEAR, [[ #ENDL
		sqresp_gear:
		jmp ]], SKILLS_GEAR_NEXT, [[ #ENDL
	]]})
	local rel = stub - (SKILLS_GEAR + 5)
	if rel < -0x80000000 or rel > 0x7FFFFFFF then error('stub out of range') end
	if rel < 0 then rel = rel + 0x100000000 end
	EEex_DisableCodeProtection()
	EEex_WriteU8(SKILLS_GEAR, 0xE9)
	for i = 0, 3 do EEex_WriteU8(SKILLS_GEAR + 1 + i, math.floor(rel / 2 ^ (8 * i)) % 256) end
	for i = 5, #SKILLS_GEAR_BYTES - 1 do EEex_WriteU8(SKILLS_GEAR + i, 0x90) end
	EEex_EnableCodeProtection()
	buildStub('RemoveAbilities', REMOVE_ABILITIES, 4)
	local swapOk = SWAP_ITEM ~= nil
	for i, b in ipairs(SWAP_ITEM_PROLOGUE) do swapOk = swapOk and byteAt(SWAP_ITEM + i - 1) == b end
	if swapOk then buildStub('SwapItem', SWAP_ITEM, 8) end
	local clabOk = REMOVE_CLASS_ABILITIES ~= nil
	for i, b in ipairs(REMOVE_CLASS_ABILITIES_BYTES) do
		clabOk = clabOk and byteAt(REMOVE_CLASS_ABILITIES + i - 1) == b
	end
	if clabOk then
		T.levelZero = EEex_Malloc(STATS_SIZE)
		for i = 0, STATS_SIZE - 8, 8 do EEex_Write64(T.levelZero + i, 0) end
		buildStub('RemoveClassAbilities', REMOVE_CLASS_ABILITIES, 2)
	else
		print('[SadoQoL] respec: unexpected engine code, the old class abilities may stay')
	end
	T.status = 'patched'
end

do
	local ok, err = pcall(patch)
	if not ok then T.status = 'error: ' .. tostring(err) print('[SadoQoL] respec: ' .. T.status) end
end

-- ---- the creation panels ----
local PANELS = { 'CHARGEN_GENDER', 'CHARGEN_PORTRAIT', 'CHARGEN_RACE', 'CHARGEN_CLASS', 'CHARGEN_KIT',
	'CHARGEN_ALIGNMENT', 'CHARGEN_ABILITIES', 'CHARGEN_PROFICIENCIES', 'CHARGEN_CHOOSE_SPELLS',
	'CHARGEN_MEMORIZE_MAGE', 'CHARGEN_MEMORIZE_PRIEST', 'CHARGEN_HATEDRACE', 'CHARGEN_CUSTOMSOUNDS', 'CHARGEN_NAME',
	'CHARGEN_BIO', 'CHARGEN_DUALCLASS' }
local STEP_RACE, STEP_CLASS, STEP_ALIGNMENT, STEP_DONE = 3, 4, 7, 15   -- 15 = appearance: everything after it is kept as it is

local function cc() return EEex_UDToPtr(createCharScreen) end
-- +0x800: the screen's mode; the Dual-Class screen leaves 6 there (see M_SQRECR.lua): 0 while the panels run
local CC_MODE = 0x800
local function step() return EEex_ReadU32(cc() + 0x768) end

local function panelOpen()
	for _, m in ipairs(PANELS) do if Infinity_IsMenuOnStack(m) then return true end end
	return false
end

local function sprite()
	local o = T.id and EEex_GameObject_Get(T.id)
	return o and o.m_objectType == 49 and EEex_GameObject_CastUserType(o) or nil
end

-- The menus' own Lua state some Done buttons check (set by their list clicks, which we do not see).
local function primeLuaState()
	currentChargenAlignment = currentChargenAlignment or 1
end

-- HP at level 1: the class's HP table, row 1, at its best (SIDES x ROLLS + MODIFIER), + the Constitution bonus
-- (HPCONBON: WARRIOR column for warriors).
local CLASS_LABELS = { 'MAGE', 'FIGHTER', 'CLERIC', 'THIEF', 'BARD', 'PALADIN', 'FIGHTER_MAGE', 'FIGHTER_CLERIC',
	'FIGHTER_THIEF', 'FIGHTER_MAGE_THIEF', 'DRUID', 'RANGER', 'MAGE_THIEF', 'CLERIC_MAGE', 'CLERIC_THIEF',
	'FIGHTER_DRUID', 'FIGHTER_MAGE_CLERIC', 'CLERIC_RANGER', 'SORCERER', 'MONK', 'SHAMAN' }
local WARRIORS = { [2] = true, [6] = true, [7] = true, [8] = true, [9] = true, [10] = true, [12] = true,
	[16] = true, [17] = true, [18] = true }

local function at2DA(res, col, row)
	local ok, v = pcall(function()
		local a = EEex_Resource_Load2DA(res)
		local r = EEex_Resource_GetAt2DALabels(a, col, row)
		EEex_Resource_Free2DA(a)
		return r
	end)
	return ok and v or nil
end

-- The kit, as KIT.IDS / KITLIST's KITIDS: CRE 0x244 = (m_mageSpecUpperWord << 16) | m_mageSpecialization (as EEex
-- reads it; = the KIT stat). Kits 0x4001+ sit in the low word, specialists 0x40-0x2000 too, the wild mage (0x80000000)
-- and the barbarian (0x40000000) in the high word. Before v1.0.3 only the high word was read (0 for almost everyone):
-- no kit HP die, no kit item restrictions, no opposition school (study copy 2026-10-29).
local function kitOf(sp)
	local b = sp.m_baseStats
	return (math.floor(b.m_mageSpecUpperWord or 0) % 0x10000) * 0x10000 + math.floor(b.m_mageSpecialization or 0) % 0x10000
end

-- KITLIST row (number as a string) and ROWNAME of a kit id, nil for no kit (true class / generalist 0x4000).
local kitRows
local function kitRow(kit)
	if not kitRows then
		kitRows = {}
		pcall(function()
			local a = EEex_Resource_Load2DA('KITLIST')
			for row = 1, 500 do
				local name = EEex_Resource_GetAt2DALabels(a, 'ROWNAME', tostring(row))
				if not name or name == '' or name == '*' then break end
				local id = tonumber(EEex_Resource_GetAt2DALabels(a, 'KITIDS', tostring(row)) or '')
				if id then kitRows[id] = { tostring(row), name } end
			end
			EEex_Resource_Free2DA(a)
		end)
	end
	local r = kitRows[kit]
	if r then return r[1], r[2] end
end

local function levelOneHP(sp)
	local class = sp.m_typeAI.m_Class
	local label = CLASS_LABELS[class] or 'FIGHTER'
	local tbl
	local _, kitLabel = kitRow(kitOf(sp))
	if kitLabel then tbl = at2DA('HPCLASS', 'TABLE', kitLabel) end
	tbl = tbl or at2DA('HPCLASS', 'TABLE', label) or 'HPWAR'
	local sides = tonumber(at2DA(tbl, 'SIDES', '1')) or 8
	local rolls = tonumber(at2DA(tbl, 'ROLLS', '1')) or 1
	local mod = tonumber(at2DA(tbl, 'MODIFIER', '1')) or 0
	local con = sp.m_baseStats.m_CONBase
	local bonus = tonumber(at2DA('HPCONBON', WARRIORS[class] and 'WARRIOR' or 'OTHER', tostring(con))) or 0
	return math.max(1, sides * rolls + mod + bonus)
end

-- ---- gear the new character can no longer use (John 2026-10-23) ----
-- ITM "not usable by" bits (header 0x1E): class, race, alignment; kit bytes 0x29 / 0x2B / 0x2D / 0x2F against
-- KITLIST's UNUSABLE; plus the minimum abilities. Unusable equipped items go to the backpack, or, when it is full,
-- one backpack item makes room in the Party Stash (line in the message log); without Party Stash, the piece is dropped at
-- his feet (#14 known issue, v1.0.2).
local CLASS_BIT = { [1] = 18, [2] = 11, [3] = 7, [4] = 22, [5] = 6, [6] = 20, [7] = 13, [8] = 14, [9] = 17,
	[10] = 16, [11] = 30, [12] = 21, [13] = 19, [14] = 8, [15] = 9, [16] = 12, [17] = 15, [18] = 10, [19] = 18,
	[20] = 29, [21] = 30 }
local RACE_BIT = { [1] = 27, [2] = 23, [3] = 25, [4] = 24, [5] = 26, [6] = 28, [7] = 31 }
local LAW_BIT = { [1] = 4, [2] = 5, [3] = 0 }       -- alignment high nibble: lawful, neutral, chaotic
local GOOD_BIT = { [1] = 2, [2] = 3, [3] = 1 }      -- low nibble: good, neutral, evil
local EQUIPPED = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 35, 36, 37, 38 }

local function bit(v, b) return math.floor(v / 2 ^ b) % 2 == 1 end

local function usable(sp, res)
	local h = EEex_Resource_Demand(res, 'ITM')
	if not h then return true end
	local t, b = sp.m_typeAI, sp.m_baseStats
	local nu = h.notUsableBy
	if CLASS_BIT[t.m_Class] and bit(nu, CLASS_BIT[t.m_Class]) then return false end
	if RACE_BIT[t.m_Race] and bit(nu, RACE_BIT[t.m_Race]) then return false end
	local al = t.m_Alignment
	if LAW_BIT[math.floor(al / 16)] and bit(nu, LAW_BIT[math.floor(al / 16)]) then return false end
	if GOOD_BIT[al % 16] and bit(nu, GOOD_BIT[al % 16]) then return false end
	local row = kitRow(kitOf(sp))
	if row then
		local mask = tonumber(at2DA('KITLIST', 'UNUSABLE', row) or '0') or 0
		local bits = h.notUsableBy2a * 0x1000000 + h.notUsableBy2b * 0x10000 + h.notUsableBy2c * 0x100 + h.notUsableBy2d
		if mask > 0 and EEex_BAnd(bits, mask) ~= 0 then return false end
	end
	if b.m_STRBase < h.minSTRRequired or b.m_DEXBase < h.minDEXRequired or b.m_CONBase < h.minCONRequired
			or b.m_INTBase < h.minINTRequired or b.m_WISBase < h.minWISRequired or b.m_CHRBase < h.minCHRRequired then
		return false
	end
	return true
end

-- texts, from the .tra at install (SadoQoL.tp2)
T.TXT_STASH = "SQ_RESP_TXT_STASH"     -- "%s: %s went to the stash (backpack full)"
T.TXT_CONTINUE = "SQ_RESP_TXT_CONTINUE"
T.TXT_FINISH = "SQ_RESP_TXT_FINISH"
T.TXT_DUAL = "SQ_RESP_TXT_DUAL"       -- "Level %d before dual-classing: %d XP now, %d XP after"
T.TXT_BANK = "SQ_RESP_TXT_BANK"       -- "%s: %d XP given back after dual-classing"
T.TXT_DUAL_TITLE = "SQ_RESP_TXT_DUALTITLE"
T.TXT_DUAL_OK = "SQ_RESP_TXT_DUALOK"
T.TXT_DUAL_NONE = "SQ_RESP_TXT_DUALNONE"
T.TXT_GRIM_GOT = "SQ_RESP_TXT_GRIMGOT"        -- "%s: %d spells went into the grimoire"
T.TXT_GRIM_LEARN = "SQ_RESP_TXT_GRIMLEARN"    -- "%s learns %s"
T.TXT_GRIM_ROW = "SQ_RESP_TXT_GRIMROW"        -- "%s (level %d)"
T.TXT_GRIM_TITLE = "SQ_RESP_TXT_GRIMTITLE"    -- "Grimoire - read by %s"
T.TXT_GRIM_OPEN = "SQ_RESP_TXT_GRIMOPEN"
T.TXT_GRIM_LEARNBTN = "SQ_RESP_TXT_GRIMLBTN"
T.TXT_GRIM_CLOSE = "SQ_RESP_TXT_GRIMCLOSE"

local function freeBackpackSlot(sp)
	for i = 18, 33 do if not sp.m_equipment.m_items:get(i) then return i end end
end

-- The engine's own slot swap, as a click in the inventory screen: the item comes off into the hand (equipped effects
-- removed), then goes in a free backpack slot. Backpack full: dropped at his feet (DropItem, the engine takes it off
-- itself). Endless ammo's SQAROW is refused by the swap (stays in the quiver, harmless).
local function swap(portrait, slot)
	EEex_Write32(T.swapBuf + 8, 0)
	SQRespec_Eng_SwapItem(EEex_UDToPtr(EEex_EngineGlobal_CBaldurChitin.m_pObjectGame), portrait, slot, T.swapBuf,
		T.swapBuf + 8, 0xFFFF, 0, 0)
	return EEex_ReadU64(T.swapBuf)
end

local function takeOffAlone(sp, portrait, slot, it, res)
	local free = freeBackpackSlot(sp)
	if not free or not SQRespec_Eng_SwapItem then
		EEex_Action_QueueResponseStringOnAIBase(string.format('DropItem("%s",[%d.%d])', res, sp.m_pos.x, sp.m_pos.y), sp)
		return
	end
	T.swapBuf = T.swapBuf or EEex_Malloc(16)   -- [0] CItem* in hand, [8] error
	EEex_Write64(T.swapBuf, 0)
	if swap(portrait, slot) ~= EEex_UDToPtr(it) then return end   -- refused: still on him, nothing in hand
	-- set straight into the backpack: the swap checks the class for any slot ("cannot use item" for the new mage)
	sp.m_equipment.m_items:set(free, it)
end

-- Backpack full and Party Stash installed: one backpack item (not the stash bag) goes to the stash, with a line in
-- the message log, so the unusable piece can come down in the backpack.
local function makeRoom(sp, portrait, takenOff)
	if not PStash_Add then return end
	for i = 32, 18, -1 do
		local it = sp.m_equipment.m_items:get(i)
		local res = it and not takenOff[EEex_UDToPtr(it)] and it.pRes.resref:get()   -- not a piece just taken off
		if res and PStash_Add(portrait, i) then
			local name = Infinity_FetchString(EEex_Resource_Demand(res, 'ITM').identifiedName)
			Infinity_DisplayString(string.format(T.TXT_STASH, sp:getName(), name))
			return
		end
	end
end

-- (Through Party Stash's PStash_Add / PStash_Take before v1.0.2: PStash_Add's swap takes backpack slots only, an
-- equipped piece was copied into the stash and stayed on him.)
local function unequipUnusable(sp)
	local portrait = EEex_Sprite_GetPortraitIndex(sp)
	if not portrait or portrait < 0 then return end
	local takenOff = {}
	for _, slot in ipairs(EQUIPPED) do
		local it = sp.m_equipment.m_items:get(slot)
		if it then
			local res = it.pRes.resref:get()
			if not usable(sp, res) then
				if not freeBackpackSlot(sp) then pcall(makeRoom, sp, portrait, takenOff) end
				takenOff[EEex_UDToPtr(it)] = true
				takeOffAlone(sp, portrait, slot, it, res)
			end
		end
	end
end

-- ---- dual-class preparation (John 2026-10-23) ----
-- A human in a single class that DUALCLAS.2DA lets dual-class: a window (SQRESP_DUAL) asks the level of the first
-- class. He gets the XP of that level (XPLEVEL.2DA); the rest is kept on him (local SQRESPXP) and given back as
-- soon as he has dual-classed (CRE flags 0x8-0x100: the original class of a dual-class).
local DUAL_ORIGINAL = 0x8 + 0x10 + 0x20 + 0x40 + 0x80 + 0x100

local function dualLabel(sp)
	-- humans; and the necromancer's creatures, whatever their race (John 2026-10-25)
	if sp.m_typeAI.m_Race ~= 1 and EEex_Sprite_GetLocalInt(sp, 'SQJOINED') ~= 1 then return nil end
	local label = CLASS_LABELS[sp.m_typeAI.m_Class]
	if not label or label:find('_') then return nil end           -- multi-classes
	if EEex_BAnd(sp.m_baseStats.m_flags, DUAL_ORIGINAL) ~= 0 then return nil end
	for _, col in ipairs({ 'FIGHTER', 'CLERIC', 'MAGE', 'THIEF', 'DRUID', 'RANGER' }) do
		if at2DA('DUALCLAS', col, label) == '1' then return label end
	end
	return nil
end

local function xpFor(label, level) return tonumber(at2DA('XPLEVEL', tostring(level), label) or '') end

local function levelFor(label, xp)
	local lv = 1
	for l = 2, 50 do
		local need = xpFor(label, l)
		if not need or need > xp then break end
		lv = l
	end
	return lv
end

function SQRespec_DualOpen() return T.dual ~= nil end
function SQRespec_DualLevel() return T.dual and T.dual.level or 0 end
function SQRespec_DualText()
	if not T.dual then return '' end
	local need = xpFor(T.dual.label, T.dual.level) or 0
	return string.format(T.TXT_DUAL, T.dual.level, need, T.dual.total - need)
end
function SQRespec_DualStep(d)
	if T.dual then T.dual.level = math.max(1, math.min(T.dual.max, T.dual.level + d)) end
end

-- Base stats written by hand stay out of the derived ones (record screen, level-up) until the effect list runs
-- again: BG2EE 2.7.3 kept 0 XP and the old 75 max HP after a respec (John 2026-10-25). An instant no-op effect
-- (AC +0, duration 0) makes the engine rebuild them.
local function refreshStats(sp)
	EEex_GameObject_ApplyEffect(sp, { effectID = 0, durationType = 0, duration = 0, effectAmount = 0,
		sourceID = sp.m_id, sourceTarget = sp.m_id })
end

local function giveXP(sp, xp)
	sp.m_baseStats.m_xp = sp.m_baseStats.m_xp + xp
	pcall(refreshStats, sp)
end

-- "Confirm": the level's XP now, the rest when he has dual-classed
function SQRespec_DualConfirm()
	local d = T.dual
	T.dual = nil
	if Infinity_IsMenuOnStack('SQRESP_DUAL') then Infinity_PopMenu('SQRESP_DUAL') end
	local o = d and EEex_GameObject_Get(d.id)
	if not o then return end
	local sp = EEex_GameObject_CastUserType(o)
	local need = xpFor(d.label, d.level) or 0
	giveXP(sp, need)
	EEex_Sprite_SetLocalInt(sp, 'SQRESPXP', d.total - need)
end

-- "No dual-class": all the XP now
function SQRespec_DualNone()
	local d = T.dual
	T.dual = nil
	if Infinity_IsMenuOnStack('SQRESP_DUAL') then Infinity_PopMenu('SQRESP_DUAL') end
	local o = d and EEex_GameObject_Get(d.id)
	if o then giveXP(EEex_GameObject_CastUserType(o), d.total) end
end

-- ---- XP he no longer holds (1.0.25.2) ----
-- A member can hold less XP than his level needs: he traded some of it away (XP Exchange's wishes). Raised from that,
-- he ended the respec at a lower level. The missing part is lent to him for the level-ups (local SQRESPLN) and taken
-- back once he can't level up any more, so he ends at his old level (or the level the same XP gives the new class)
-- with the XP he had.
local function levelXP(sp)
	local label = CLASS_LABELS[sp.m_typeAI.m_Class]
	if not label then return 0 end
	local parts = {}
	for part in label:gmatch('[^_]+') do parts[#parts + 1] = part end
	local b = sp.m_baseStats
	local levels = { b.m_level1, b.m_level2, b.m_level3 }
	local original = { FIGHTER = 0x8, MAGE = 0x10, CLERIC = 0x20, THIEF = 0x40, DRUID = 0x80, RANGER = 0x100 }
	local dual = EEex_BAnd(b.m_flags, DUAL_ORIGINAL)
	local need = 0
	for i, part in ipairs(parts) do
		-- a dual-class's XP is his new class's; a multi-class's is shared by all of them
		if dual == 0 or dual ~= original[part] then
			need = math.max(need, (xpFor(part, levels[i]) or 0) * (dual == 0 and #parts or 1))
		end
	end
	return need
end

-- ---- Special abilities that are not the class's (1.0.25.3) ----
-- The engine's RemoveAbilities takes every innate ability, also those of the story: the Bhaalspawn powers of the dreams,
-- the Slayer change, the pocket plane, and those other mods add or replace (Ascension's pools, Imoen's Slayer). What he
-- holds just before is noted, and what the story, his own creature file or XP Exchange gave comes back at the end. What
-- the story gives is read from the game's scripts as installed, so another mod's powers count; one the story took away
-- is not held. Not simply "all but the class's": kit mods give class abilities by script too (Warlock, Shadow Magic).
local STORY_SCRIPTS = { 'AR0602', 'BD0120', 'AR3000', 'AR4000', 'AR4500', 'EXIT4500', 'HEXXAT', 'HEXXA25' }
-- spells that give powers from a dialogue or a new-game script: Ascension's pools (Imoen's first) and Slayer change
local STORY_SPELLS = { 'POOL1A', 'POOL2A', 'POOL3A', 'FINPLIM', 'FINSLGR', 'IMOSLAY1', 'IMOSLAY2' }
local CLAB_BASE = { FIGHTER = 'CLABFI01', MAGE = 'CLABMA01', CLERIC = 'CLABPR01', THIEF = 'CLABTH01', BARD = 'CLABBA01',
	PALADIN = 'CLABPA01', DRUID = 'CLABDR01', RANGER = 'CLABRN01', SORCERER = 'CLABSO01', MONK = 'CLABMO01',
	SHAMAN = 'CLABSH01' }

-- the GA_ and AP_ entries of a table: func(kind, RESREF, column from 0)
local function eachAbility(tbl, func)
	if not EEex_Resource_Fetch(tbl, '2DA') then return end
	local a = EEex_Resource_Load2DA(tbl)
	local w, h = EEex_Resource_Get2DADimensions(a)
	for y = 0, h - 1 do
		for x = 0, w - 1 do
			local v = EEex_Resource_GetAt2DAPoint(a, x, y)
			local kind, res = (v or ''):upper():match('^([GA][AP])_(.+)$')
			if kind then func(kind, res, x) end
		end
	end
	EEex_Resource_Free2DA(a)
end

-- adds to `out` the innate abilities a spell gives when it is cast (opcode 171), also through the spells it casts
local SUBSPELL = { [146] = true, [148] = true, [326] = true }
local function grantsOf(res, out, seen, depth)
	res = res:upper()
	if seen[res] or res == '' then return end
	seen[res] = true
	local h = EEex_Resource_Demand(res, 'SPL')
	if not h then return end
	local base = EEex_UDToPtr(h)
	local count = EEex_ReadU16(base + 0x6E) + EEex_ReadU16(base + 0x70)
	for i = 0, EEex_ReadU16(base + 0x68) - 1 do
		local ab = base + EEex_ReadU32(base + 0x64) + 0x28 * i
		count = math.max(count, EEex_ReadU16(ab + 0x20) + EEex_ReadU16(ab + 0x1E))
	end
	local effects = base + EEex_ReadU32(base + 0x6A)
	local subs = {}
	for i = 0, count - 1 do
		local e = effects + 0x30 * i
		local op = EEex_ReadU16(e)
		if op == 171 or SUBSPELL[op] then
			local name = {}
			for k = 0, 7 do
				local ch = EEex_ReadU8(e + 0x14 + k) % 256
				if ch == 0 then break end
				name[#name + 1] = string.char(ch)
			end
			name = table.concat(name):upper()
			if op == 171 then out[name] = true else subs[#subs + 1] = name end
		end
	end
	if depth < 4 then for _, n in ipairs(subs) do grantsOf(n, out, seen, depth + 1) end end
end

-- the innate abilities the story gives in this game (set): ABSTART.2DA (the dreams) and the scripts above
local function storyInnates()
	if T.story then return T.story end
	local out, seen = { SPIN822 = true, SPIN649 = true }, {}
	local function spell(res)
		out[res] = true
		grantsOf(res, out, seen, 1)
	end
	if EEex_Resource_Fetch('ABSTART', '2DA') then
		local a = EEex_Resource_Load2DA('ABSTART')
		local w, h = EEex_Resource_Get2DADimensions(a)
		for y = 0, h - 1 do
			for x = 0, w - 1 do
				local v = (EEex_Resource_GetAt2DAPoint(a, x, y) or ''):upper()
				if #v > 1 and #v <= 8 and EEex_Resource_Fetch(v, 'SPL') then out[v] = true end
			end
		end
		EEex_Resource_Free2DA(a)
	end
	for _, name in ipairs(STORY_SCRIPTS) do
		local res = EEex_Resource_Fetch(name, 'BCS')
		local data = res and res:Demand()
		if data then
			local ptr, word = EEex_UDToPtr(data), nil
			for i = 0, res.nSize - 1 do
				local ch = EEex_ReadU8(ptr + i)
				if ch == 34 then
					local v = word and #word > 1 and #word <= 8 and table.concat(word):upper()
					if v and not seen[v] and EEex_Resource_Fetch(v, 'SPL') then spell(v) end
					word = {}
				elseif word and #word <= 8 then
					word[#word + 1] = string.char(ch)
				end
			end
		end
	end
	for _, name in ipairs(STORY_SPELLS) do grantsOf(name, out, seen, 1) end
	T.story = out
	return out
end

-- The innate abilities in a companion's own creature file (set), such as Mazzy's or Minsc's. A saved game writes "*" over
-- the first letter of the file's name: then every file with the rest of the name and his script name counts.
local function text(ptr, max)
	local v = {}
	for k = 0, max - 1 do
		local ch = EEex_ReadU8(ptr + k)
		if ch == 0 then break end
		v[#v + 1] = string.char(ch)
	end
	return table.concat(v):upper()
end
local function creatureInnates(sp)
	local out = {}
	local name, script = sp.m_resref:get():upper(), sp.m_scriptName:get():upper()
	if name == '' then return out end
	local files = { name }
	if name:sub(1, 1) == '*' then
		files = {}
		for ch in ('ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_#!$%-'):gmatch('.') do files[#files + 1] = ch .. name:sub(2) end
	end
	for _, f in ipairs(files) do
		local res = EEex_Resource_Fetch(f, 'CRE')
		local data = res and res:Demand()
		local base = data and EEex_UDToPtr(data)
		if base and text(base + 0x280, 32) == script then
			local first = base + EEex_ReadU32(base + 0x2A0)
			for i = 0, EEex_ReadU32(base + 0x2A4) - 1 do
				local e = first + 12 * i
				if EEex_ReadU16(e + 10) == 2 then out[text(e, 8)] = true end
			end
		end
	end
	return out
end

-- What his class and kit gave him up to his levels: ability -> times. And the set of all abilities that never count as
-- his own: high-level abilities, and what the class's abilities and his spells give when used (a druid's "back to
-- human").
local function classInnates(sp, withSpells)
	local times, never, seen = {}, {}, {}
	local label = CLASS_LABELS[sp.m_typeAI.m_Class]
	if not label then return times, never end
	local b = sp.m_baseStats
	local levels = { b.m_level1, b.m_level2, b.m_level3 }
	local kit = kitRow(kitOf(sp))
	local kitTable = kit and at2DA('KITLIST', 'ABILITIES', kit)
	local kitClass = kit and CLASS_LABELS[tonumber(at2DA('KITLIST', 'CLASS', kit) or '') or 0]
	if kitTable == '*' or kitTable == '' then kitTable = nil end
	local tables, top, used = {}, 1, false
	for part in label:gmatch('[^_]+') do
		local lv = levels[#tables + 1] or 1
		top = math.max(top, lv)
		local own = kitTable and kitClass == part
		used = used or own
		tables[#tables + 1] = { own and kitTable or CLAB_BASE[part], lv }
	end
	if kitTable and not used then tables[#tables + 1] = { kitTable, top } end
	for _, t in ipairs(tables) do
		if t[1] then
			eachAbility(t[1], function(kind, res, column)
				if column >= t[2] then return end
				if kind == 'GA' then times[res] = (times[res] or 0) + 1 end
				grantsOf(res, never, seen, 1)
			end)
		end
	end
	if withSpells then
		if not T.hla then
			T.hla = {}
			local a, done = EEex_Resource_Load2DA('LUABBR'), {}
			local w, h = EEex_Resource_Get2DADimensions(a)
			for y = 0, h - 1 do
				local abbr = (EEex_Resource_GetAt2DAPoint(a, 0, y) or ''):upper()
				if abbr ~= '' and abbr ~= '*' and not done[abbr] then
					done[abbr] = true
					eachAbility('LU' .. abbr, function(kind, res)
						if kind == 'GA' then T.hla[res] = true end
						grantsOf(res, T.hla, {}, 1)
					end)
				end
			end
			EEex_Resource_Free2DA(a)
		end
		for res in pairs(T.hla) do never[res] = true end
		for _, _, res in EEex_Sprite_GetKnownMageSpellsIterator(sp) do grantsOf(res, never, seen, 1) end
		for _, _, res in EEex_Sprite_GetKnownPriestSpellsIterator(sp) do grantsOf(res, never, seen, 1) end
	end
	return times, never
end

-- his innate abilities: ability -> { uses, uses left today }
local function innateUses(sp)
	local out = {}
	EEex_Utility_IterateCPtrList(sp.m_memorizedSpellsInnate:getReference(0), function(m)
		local r = m.m_spellId:get():upper()
		local u = out[r] or { 0, 0 }
		out[r] = u
		u[1] = u[1] + 1
		if m.m_flags % 2 == 1 then u[2] = u[2] + 1 end
	end)
	return out
end

-- Noted before the respec: ability -> { uses, uses spent today }. Those bought with XP are his own even when the class
-- has the same one: XP Exchange 1.7.6 counts each on the buyer, in a local named like the ability.
local function ownInnates(sp)
	local out = {}
	local times, never = classInnates(sp, true)
	local story, file = storyInnates(), creatureInnates(sp)
	local bought = EEex_Sprite_GetLocalInt(sp, 'SY#XPSPT') > 0
	for res, u in pairs(innateUses(sp)) do
		local own = (story[res] or file[res]) and not never[res] and u[1] - (times[res] or 0) or 0
		if bought then own = math.max(own, math.min(u[1], EEex_Sprite_GetLocalInt(sp, res))) end
		if own > 0 then out[res] = { own, math.min(own, u[1] - u[2]) } end
	end
	return out
end

-- At the end: those that are gone, as a list for giveInnates. What the new class has at level 1 is not one of them.
local function missingInnates(sp, own)
	local list, spent = {}, {}
	local now, times = innateUses(sp), classInnates(sp, false)
	for res, o in pairs(own or {}) do
		local have = now[res] and now[res][1] or 0
		local kept = math.max(0, have - (times[res] or 0))
		for _ = 1, o[1] - kept do list[#list + 1] = res end
		-- used today: used still. The skills step ends with a rest that makes every innate ready (CompleteCharacterSkills
		-- -> CGameSprite::Rest), so those he kept are marked again too, not only those given back (#69)
		if o[2] > 0 then spent[res] = { total = have + math.max(0, o[1] - kept), spent = o[2] } end
	end
	table.sort(list)
	return list, spent
end

-- A power already used today comes back used: the effects above give fresh uses a moment later.
local function markSpent()
	local s = T.spent
	if not s then return end
	local o = EEex_GameObject_Get(s.id)
	s.tries = s.tries + 1
	if not o or s.tries > 10 then T.spent = nil return end
	local sp = EEex_GameObject_CastUserType(o)
	local now, left = innateUses(sp), false
	for res, e in pairs(s.list) do
		if now[res] and now[res][1] >= e.total then
			local n = e.spent
			EEex_Utility_IterateCPtrList(sp.m_memorizedSpellsInnate:getReference(0), function(m)
				if n > 0 and m.m_flags % 2 == 1 and m.m_spellId:get():upper() == res then
					m.m_flags = m.m_flags - 1
					n = n - 1
				end
			end)
			s.list[res] = nil
		else
			left = true
		end
	end
	if not left then T.spent = nil end
end

local function giveInnates(sp, list)
	for _, r in ipairs(list or {}) do
		EEex_GameObject_ApplyEffect(sp, { effectID = 171, durationType = 1, res = r,
			sourceID = sp.m_id, sourceTarget = sp.m_id })
	end
end

local function takeBackLoans()
	if T.id or T.dual then return end
	for p = 0, (PSXP7_LastPortrait and PSXP7_LastPortrait() or 5) do
		local sp = EEex_Sprite_GetInPortrait(p)
		local loan = sp and EEex_Sprite_GetLocalInt(sp, 'SQRESPLN') or 0
		if loan > 0 and EEex_Sprite_GetLocalInt(sp, 'SQRESPXP') == 0 then
			local b = sp.m_baseStats
			-- stat 44 = the derived XP: until it has caught up with the base one, "no level-up" means nothing yet
			-- (Infinity_CanLevelUp gives a number, and 0 is true in Lua)
			local can = Infinity_CanLevelUp(p)
			if b.m_hitPoints > 0 and EEex_Sprite_GetStat(sp, 44) == b.m_xp and (not can or can == 0) then
				local take = math.min(loan, b.m_xp)
				EEex_Sprite_SetLocalInt(sp, 'SQRESPLN', loan - take)
				if take > 0 then giveXP(sp, -take) end
			end
		end
	end
end

-- the kept XP comes back once he has dual-classed
local function checkBankedXP()
	for p = 0, (PSXP7_LastPortrait and PSXP7_LastPortrait() or 5) do
		local sp = EEex_Sprite_GetInPortrait(p)
		if sp then
			local bank = EEex_Sprite_GetLocalInt(sp, 'SQRESPXP')
			if bank > 0 and EEex_BAnd(sp.m_baseStats.m_flags, DUAL_ORIGINAL) ~= 0 then
				EEex_Sprite_SetLocalInt(sp, 'SQRESPXP', 0)
				giveXP(sp, bank)
				Infinity_DisplayString(string.format(T.TXT_BANK, sp:getName(), bank))
			end
		end
	end
end

-- ---- the grimoire of lost spells (John 2026-10-23) ----
-- The mage spells in his book are noted when the respec begins. At the end, those the new character can still
-- write in his book come back (opcode 147); the others go into the party's grimoire (item SQGRIM, a copy of the
-- game's "Spell book"): its description screen gets an "Open the grimoire" button, whose window lists the spells
-- and lets the character who reads it learn those he can (book caster, school, a level he can cast).
-- The grimoire's spells: Player1's local string SQGRIMOIRE ("RES1,RES2,...").
local BOOK_CASTERS = { [1] = 1, [5] = 1, [7] = 2, [10] = 2, [13] = 1, [14] = 2, [17] = 2 }   -- class -> level field
local OPPOSITION = { ABJURER = { 8 }, CONJURER = { 3 }, DIVINER = { 2 }, ENCHANTER = { 6 }, ILLUSIONIST = { 7 },
	INVOKER = { 4, 2 }, NECROMANCER = { 5 }, TRANSMUTER = { 1, 7 } }       -- SPL school numbers
T.GRIM_ITEM = 'SQGRIM'

local function grimList()
	local p = EEex_Sprite_GetInPortrait(0)
	local s = p and EEex_Sprite_GetLocalString(p, 'SQGRIMOIRE') or ''
	local out = {}
	for r in string.gmatch(s, '[^,]+') do out[#out + 1] = r end
	return out
end

local function grimSave(list)
	local p = EEex_Sprite_GetInPortrait(0)
	if p then EEex_Sprite_SetLocalString(p, 'SQGRIMOIRE', table.concat(list, ',')) end
end

local function knownMage(sp)
	local out = {}
	for level, _, res in EEex_Sprite_GetKnownMageSpellsIterator(sp) do
		out[#out + 1] = { res = string.upper(res), level = level + 1 }
	end
	return out
end

local function kitLabel(sp)
	local _, name = kitRow(kitOf(sp))
	return name
end

-- highest mage spell level he can cast now (0: none)
local function maxSpellLevel(sp)
	local field = BOOK_CASTERS[sp.m_typeAI.m_Class]
	if not field then return 0 end
	local b = sp.m_baseStats
	local lv = field == 2 and b.m_level2 or b.m_level1
	local tbl = sp.m_typeAI.m_Class == 5 and 'MXSPLBRD' or 'MXSPLWIZ'
	local best = 0
	for l = 1, 9 do
		if (tonumber(at2DA(tbl, tostring(l), tostring(math.max(1, lv)))) or 0) > 0 then best = l end
	end
	return best
end

-- can he ever write it in his book? (class and school; the level is checked when learning)
local function bookAllows(sp, res)
	if not BOOK_CASTERS[sp.m_typeAI.m_Class] then return false end
	local h = EEex_Resource_Demand(res, 'SPL')
	if not h then return false end
	if sp.m_typeAI.m_Class == 5 and h.spellLevel > 6 then return false end
	local opp = OPPOSITION[kitLabel(sp) or '']
	if opp then for _, school in ipairs(opp) do if h.school == school then return false end end end
	return true
end

local function knows(sp, res)
	for _, k in ipairs(knownMage(sp)) do if k.res == res then return true end end
	return false
end

-- Opcode 147 is the scroll's "write into the book": it rolls the learn chance (INTMOD.2DA) and, when the creature is
-- on the party's side, gives party XP (XPBONUS.2DA LEARN_SPELL: 10 per spell level, shared by the party). A spell the
-- character already had is given back, not learnt: no XP (only an EA past CONTROLCUTOFF gets none, so it is lifted
-- for the call: the effect is applied at once, no frame passes) and no failed roll (tried again). True once known.
local EA_NO_XP = 128   -- NEUTRAL, > CONTROLCUTOFF (30)
local function learn(sp, res)
	local ea, live = sp.m_typeAI.m_EnemyAlly, sp.m_liveTypeAI.m_EnemyAlly
	sp.m_typeAI.m_EnemyAlly, sp.m_liveTypeAI.m_EnemyAlly = EA_NO_XP, EA_NO_XP
	local ok, err = pcall(function()
		for _ = 1, 50 do
			EEex_GameObject_ApplyEffect(sp, { effectID = 147, durationType = 1, res = res,
				sourceID = sp.m_id, sourceTarget = sp.m_id })
			if knows(sp, res) then return end
		end
	end)
	sp.m_typeAI.m_EnemyAlly, sp.m_liveTypeAI.m_EnemyAlly = ea, live
	if not ok then error(err, 0) end
	return knows(sp, res)
end

local function partyHasGrimoire()
	for p = 0, (PSXP7_LastPortrait and PSXP7_LastPortrait() or 5) do
		local sp = EEex_Sprite_GetInPortrait(p)
		if sp then
			for i = 0, 38 do
				local it = sp.m_equipment.m_items:get(i)
				if it and string.upper(it.pRes.resref:get()) == T.GRIM_ITEM then return true end
			end
		end
	end
	return false
end

-- end of a respec: spells he can still write come back, the others go into the grimoire
local function settleSpells(sp)
	local old = T.spells or {}
	T.spells = nil
	if #old == 0 then return end
	local lost = {}
	for _, k in ipairs(old) do
		if bookAllows(sp, k.res) then
			if not knows(sp, k.res) and not learn(sp, k.res) then lost[#lost + 1] = k.res end
		else
			lost[#lost + 1] = k.res
		end
	end
	if #lost == 0 then return end
	local list = grimList()
	local have = {}
	for _, r in ipairs(list) do have[r] = true end
	for _, r in ipairs(lost) do if not have[r] then list[#list + 1] = r have[r] = true end end
	grimSave(list)
	if not partyHasGrimoire() then
		EEex_Action_QueueResponseStringOnAIBase('CreateItem("' .. T.GRIM_ITEM .. '",0,0,0)', sp)
	end
	Infinity_DisplayString(string.format(T.TXT_GRIM_GOT, sp:getName(), #lost))
end

-- the window (SQGRIMOIRE): rows of the grimoire, a page of ROWS, for the reader (the inventory's character)
T.ROWS = 8
T.page = T.page or 0
function SQGrim_Open(readerId)
	T.reader = readerId
	T.page = 0
	if not Infinity_IsMenuOnStack('SQGRIMOIRE') then Infinity_PushMenu('SQGRIMOIRE') end
end

local function reader()
	local o = T.reader and EEex_GameObject_Get(T.reader)
	return o and o.m_objectType == 49 and EEex_GameObject_CastUserType(o) or nil
end

local function row(i)
	return grimList()[T.page * T.ROWS + i]
end

function SQGrim_RowShown(i) return row(i) ~= nil end
function SQGrim_RowIcon(i)
	local r = row(i)
	local h = r and EEex_Resource_Demand(r, 'SPL')
	local ab = h and EEex_Resource_GetSpellAbility(h, 0)
	return ab and ab.quickSlotIcon:get() or ''
end
function SQGrim_RowText(i)
	local r = row(i)
	local h = r and EEex_Resource_Demand(r, 'SPL')
	if not h then return r or '' end
	return string.format(T.TXT_GRIM_ROW, Infinity_FetchString(h.genericName), h.spellLevel)
end
function SQGrim_CanLearn(i)
	local r, sp = row(i), reader()
	if not r or not sp then return false end
	local h = EEex_Resource_Demand(r, 'SPL')
	return h ~= nil and bookAllows(sp, r) and not knows(sp, r) and h.spellLevel <= maxSpellLevel(sp)
end
function SQGrim_Learn(i)
	if not SQGrim_CanLearn(i) then return end
	local r, sp = row(i), reader()
	if not learn(sp, r) then return end      -- kept in the grimoire
	local list = grimList()
	for k = #list, 1, -1 do if list[k] == r then table.remove(list, k) end end
	grimSave(list)
	local h = EEex_Resource_Demand(r, 'SPL')
	Infinity_DisplayString(string.format(T.TXT_GRIM_LEARN, sp:getName(), Infinity_FetchString(h.genericName)))
	if #list == 0 then
		-- empty: the grimoire crumbles
		for p = 0, (PSXP7_LastPortrait and PSXP7_LastPortrait() or 5) do
			local m = EEex_Sprite_GetInPortrait(p)
			if m then EEex_Action_ExecuteResponseStringOnAIBaseInstantly('DestroyItem("' .. T.GRIM_ITEM .. '")', m) end
		end
		if Infinity_IsMenuOnStack('SQGRIMOIRE') then Infinity_PopMenu('SQGRIMOIRE') end
	end
end
function SQGrim_Title()
	local sp = reader()
	return string.format(T.TXT_GRIM_TITLE, sp and sp:getName() or '')
end
function SQGrim_Page(d)
	local pages = math.max(1, math.ceil(#grimList() / T.ROWS))
	T.page = math.max(0, math.min(pages - 1, T.page + d))
end
function SQGrim_PageText()
	return (T.page + 1) .. ' / ' .. math.max(1, math.ceil(#grimList() / T.ROWS))
end

-- "Open the grimoire" on the item description screen (left button), for our item only
local function wrapItemDesc()
	if T.descWrapped or not itemDescLeftButtonEnabled then return end
	T.descWrapped = true
	local function ours()
		return itemDesc and itemDesc.mode == 0 and itemDesc.item
			and string.upper(itemDesc.item.res or '') == T.GRIM_ITEM
	end
	local en, tx, ac = itemDescLeftButtonEnabled, itemDescLeftButtonText, itemDescLeftButtonAction
	itemDescLeftButtonEnabled = function() if ours() then return true end return en() end
	itemDescLeftButtonText = function() if ours() then return T.TXT_GRIM_OPEN end return tx() end
	itemDescLeftButtonAction = function()
		if ours() then
			Infinity_PopMenu()
			SQGrim_Open(id)
			return
		end
		return ac()
	end
end

-- ---- flow ----
-- Everyone may be recreated (John 2026-10-25), monsters too: a monster (class outside the player classes 1-21, or
-- anything joined through the camp necromancer, local SQJOINED) starts at the class step and keeps its race (the
-- opts.necro path); Withers' dialogue has its own lines for them (dlg/SQWITHER.d; WeiDU triggers take no "==" nor
-- "not": SQRespec_IsMonster / SQRespec_IsMortal).
local function isMonster(sp)
	if not sp then return false end
	local cls = sp.m_typeAI.m_Class
	return cls < 1 or cls > 21 or EEex_Sprite_GetLocalInt(sp, 'SQJOINED') == 1
end
local function selected()
	local sel = EEex_Sprite_GetAllSelected()
	return sel and sel[1]
end
function SQRespec_IsMonster()
	local ok, yes = pcall(isMonster, selected())
	return ok and yes or false
end
function SQRespec_IsMortal() return not SQRespec_IsMonster() end

local function setRace(sp, r)
	sp.m_typeAI.m_Race = r
	sp.m_startTypeAI.m_Race = r
	pcall(function() sp.m_liveTypeAI.m_Race = r end)
end

-- the class panel of a monster: every class of the game (the union of the playable races' lists), John 2026-10-25
local function allClasses()
	if T.allClasses then return T.allClasses end
	local sp = sprite()
	local all, order = {}, {}
	T.raceFor = {}
	for r = 1, 7 do
		setRace(sp, r)
		pcall(function() createCharScreen:OnMenuButtonClick() end)
		for _, c in ipairs(chargen.class or {}) do
			if not all[c.id] then
				all[c.id] = { id = c.id, name = c.name, desc = c.desc }
				order[#order + 1] = c.id
				T.raceFor[c.id] = r          -- a playable race the engine offers this class to
			end
		end
		if Infinity_IsMenuOnStack('CHARGEN_CLASS') then Infinity_PopMenu('CHARGEN_CLASS') end
	end
	setRace(sp, 1)
	table.sort(order)
	local list = {}
	for _, id in ipairs(order) do list[#list + 1] = all[id] end
	T.allClasses = list
	return list
end

-- A monster's class pick: the engine only takes a class its own list holds, and that list is the stand-in race's
-- (human: no multi-class). A class of another race's list (fighter / mage...) left the monster in its own class, then
-- an empty alignment list (Ogrillon, 2026-10-25). So on each pick the stand-in race becomes one the engine offers
-- the class to, the panel is rebuilt by the engine for it (then shows every class again) and the pick is made.
local function watchClassPick()
	if not Infinity_IsMenuOnStack('CHARGEN_CLASS') then T.picked = nil return end
	local c = chargen.class and currentChargenClass and chargen.class[currentChargenClass]
	if not c or c.id == T.picked then return end
	T.picked = c.id
	local sp = sprite()
	local r = T.raceFor and T.raceFor[c.id] or 1
	if sp.m_startTypeAI.m_Race ~= r then
		setRace(sp, r)
		Infinity_PopMenu('CHARGEN_CLASS')
		createCharScreen:OnMenuButtonClick()
		chargen.class = T.allClasses
		for i, e in ipairs(T.allClasses) do if e.id == c.id then currentChargenClass = i end end
	end
	createCharScreen:OnClassSelectButtonClick(c.id)
end

-- The creation panels hand out STARTARE.2DA's START_XP (89000 in EET: level 7), and the proficiency / spell panels
-- count their picks from the current level: the character is held at level 1 with no XP during the panels (every
-- tick) and at the end, so the dual-class question comes before any XP and the level-up screens raise him
-- (John 2026-10-25; same rule in M_SQRECR.lua).
local function holdLevelOne(sp)
	local label = CLASS_LABELS[sp.m_typeAI.m_Class] or ''
	local _, parts = label:gsub('_', '')
	sp.m_baseStats.m_xp = 0
	sp.m_baseStats.m_level1 = 1
	sp.m_baseStats.m_level2 = parts >= 1 and 1 or 0
	sp.m_baseStats.m_level3 = parts >= 2 and 1 or 0
end

-- the derived levels = the base ones (shared with M_SQRECR.lua)
function T.derivedLevels(sp)
	local b, d = sp.m_baseStats, sp.m_derivedStats
	d.m_nLevel1, d.m_nLevel2, d.m_nLevel3 = b.m_level1, b.m_level2, b.m_level3
end

-- While the panels run: back to level 1 as soon as they gave START_XP. Every frame, and right after a panel opens:
-- "Done" on the proficiency page gives the abilities of the level he has at that moment, so a quick click gave those
-- of level 7 (EET), and the level-ups gave levels 2-7 a second time (1.0.25.1; every 200 ms before). The game reads
-- that level from the derived stats, which only follow the base ones a moment later: they are set as well.
local function holdDuringPanels()
	local sp = sprite()
	if not sp or sp.m_baseStats.m_xp <= 0 then return end
	holdLevelOne(sp)
	T.derivedLevels(sp)
	pcall(refreshStats, sp)
end

-- The skills step (9) opens its panel in one of two ways (OnMenuButtonClick, Win 2.7.3 RVA 0x2BD497): XP at least
-- the campaign's START_XP (EXPERIENCE_STARTING, or EXPERIENCE_STARTING25 in ToB) gives the creation page, the
-- class's first-level points (PROFS FIRST_LEVEL) + those of the levels up to the derived ones; less XP is taken for
-- an import to raise: OnLevelUp(START_XP), then the LEVEL-UP page (step 28), which counts only the levels gained and
-- forgets the first level's. Held at 0 XP, a member re-created in SoD (64000), BG2 (89000) or ToB got that one: a
-- Fighter with 2 points, a Sorcerer with no level-1 spells (issue #65, Summer201D 2026-12-30); BG1 (0) was fine.
-- So for that one click his XP is above any START_XP; the levels stay at 1 and the creation page counts from them
-- (it reads the derived levels, never the XP), and the XP he had comes back right after (shared with M_SQRECR.lua).
local STEP_SKILLS = 9
local ABOVE_START_XP = 0x7FFFFFFF
function T.openStep(sp, open)
	if not sp or step() ~= STEP_SKILLS then return open() end
	local xp = sp.m_baseStats.m_xp
	sp.m_baseStats.m_xp = ABOVE_START_XP
	local ok, err = pcall(open)
	sp.m_baseStats.m_xp = xp
	if T.refreshStats then pcall(T.refreshStats, sp) end    -- the derived XP follows the base one again
	if not ok then error(err, 0) end
end

-- Bhaalspawn powers (issue #69, Summer201D 2027-01-01). CompleteCharacterSkills ends with
-- CGameSprite::SetUpBaalAbilities (Win 2.7.3 RVA 0x377050, 2.6.6 0x376A10) when the screen's party slot (+0x804,
-- tested at 2.7.3 RVA 0x2B3B0F, 2.6.6 0x2B348F) is 0 and the campaign keeps the powers (CAMPAIGN.2DA KEEP_POWERS:
-- SOA and SOD in EET) or, with no campaign, in BG2EE. It wipes every innate but two powers per group, the class
-- abilities ("..CL...") and SPPR731 / SPPR732, then tops each group up to two by a roll on the alignment (SPIN101 to
-- SPIN106: six powers for a character who had none). ABSTART.2DA plays no part: the engine loads it and never reads
-- it. The protagonist's creation leaves 0 there, so a re-created companion, a recruit or a necromancer's creature got
-- six powers in SoD and BG2 and lost the innates the wipe took, and a power the protagonist had used came back
-- fresh. While our class panels run the slot holds another number: nothing else reads it before the appearance step
-- (the Biography panel does: M_SQRECR.lua puts the old value back from the appearance step on). An import runs the
-- skills step too (CScreenCreateChar::ImportCharacter, for a Shadows of Amn or later file): there the slot is the
-- one he joins, also the engine's number for his imported biography (strref 0xF0000D + slot, not the protagonist's).
local CC_SLOT = 0x804
function T.slotOff(slot)
	if T.savedSlot == nil then T.savedSlot = EEex_ReadU32(cc() + CC_SLOT) end
	EEex_WriteU32(cc() + CC_SLOT, math.max(1, slot or 1))
end
function T.slotBack()
	if T.savedSlot == nil then return end
	EEex_WriteU32(cc() + CC_SLOT, T.savedSlot)
	T.savedSlot = nil
end

-- opts.necro (monsters, and M_SQNECR.lua's joining creatures): re-created from the CLASS step (the race stays);
-- the necromancer's joining creatures also get the protagonist's XP (opts.xp1).
function SQRespec_Begin(sp, opts)
	if T.id or not sp or T.status ~= 'patched' then return false end
	local necro = opts and opts.necro or false
	local p = EEex_Sprite_GetPortraitIndex(sp)
	if not p or p < 0 then return false end
	T.id = sp.m_id
	T.xp = sp.m_baseStats.m_xp
	T.lend = 0
	if not (opts and opts.xp1) then
		local ok, need = pcall(levelXP, sp)         -- before the old class goes
		if ok then T.lend = math.max(0, need - T.xp) else T.lastError = 'level XP: ' .. tostring(need) end
		T.xp = T.xp + T.lend
	end
	T.own = nil
	if not necro then          -- a creature's own abilities go: it becomes a character
		local okInn, inn = pcall(ownInnates, sp)
		if okInn then T.own = inn else T.lastError = 'own abilities: ' .. tostring(inn) end
	end
	T.old = { id = EEex_ReadU32(cc() + 0x770), step = step(), portrait = EEex_ReadU32(cc() + 0x48),
		mode = EEex_ReadU32(cc() + CC_MODE) }
	EEex_WriteU32(cc() + CC_MODE, 0)
	EEex_WriteU8(T.flag, 1)
	T.slotOff()          -- no Bhaalspawn powers from the skills step (#69)
	T.spells = knownMage(sp)          -- the book, before it goes (grimoire of lost spells)
	-- the old class goes, as when dual-classing: its spells, skills and special abilities
	if SQRespec_Eng_RemoveClassAbilities then
		pcall(SQRespec_Eng_RemoveAbilities, cc(), EEex_UDToPtr(sp), 0, 0)
		pcall(SQRespec_Eng_RemoveClassAbilities, EEex_UDToPtr(sp), T.levelZero)
	else
		pcall(SQRespec_Eng_RemoveAbilities, cc(), EEex_UDToPtr(sp), 0, 1)
	end
	sp.m_baseStats.m_xp = 0
	-- level 1 now, in the derived stats too: the engine takes the Constitution HP of the lost levels off the base
	-- max HP when it sees the level drop (8 -> 1, CON 18: -28). Seen first at the end, it took the new level-1 HP
	-- below 0 and killed the protagonist (EET, John 2026-10-25); here it only trims the old HP, rewritten at the end.
	holdLevelOne(sp)
	pcall(refreshStats, sp)
	EEex_WriteU32(cc() + 0x770, sp.m_id)
	EEex_WriteU32(cc() + 0x48, p)
	EEex_WriteU32(cc() + 0x768, necro and STEP_CLASS or STEP_RACE)
	T.necro = necro
	if necro then
		-- a monster's race has no row in the engine's race tables (an empty class list, then a crash when the class
		-- picks a character animation for it, 2026-10-25): it is a human while the panels run; its race and its own
		-- look come back at the end
		T.monster = { race = sp.m_typeAI.m_Race, anim = sp.m_animation.m_animation.m_animationID }
		setRace(sp, 1)
	end
	if opts and opts.xp1 then
		local p1 = EEex_Sprite_GetInPortrait(0)
		T.xp = p1 and p1.m_baseStats.m_xp or T.xp
	end
	T.started = Infinity_GetClockTicks()
	T.lastStep, T.wantOpen = nil, nil       -- the race (or class) panel opens on the next tick
	if not Infinity_IsMenuOnStack('SQRESP_BACK') then Infinity_PushMenu('SQRESP_BACK') end    -- under the panels
	if not Infinity_IsMenuOnStack('SQRESPEC') then Infinity_PushMenu('SQRESPEC') end
	if not Infinity_IsMenuOnStack('SQRESP_TICK') then Infinity_PushMenu('SQRESP_TICK') end
	return true
end

function SQRespec_Active() return T.id ~= nil end

-- the stock Race / Kit / Alignment panels are the bottom of a screen (GUISMF): the backdrop draws the top
local HALF_PANELS = { 'CHARGEN_RACE', 'CHARGEN_KIT', 'CHARGEN_ALIGNMENT' }
function SQRespec_NeedBack()
	if not T.id or LeUI_uiStrings then return false end
	for _, m in ipairs(HALF_PANELS) do if Infinity_IsMenuOnStack(m) then return true end end
	return false
end
function SQRespec_AtEnd() return T.id ~= nil and step() >= STEP_DONE end

function SQRespec_Title()
	local sp = sprite()
	return sp and sp:getName() or ''
end

-- Opens the panel of the current step (also the "Continue" button, after a Back).
function SQRespec_Continue()
	if not T.id or panelOpen() then return end
	if step() >= STEP_DONE then return end
	primeLuaState()
	-- a monster never goes back to the race panel (its race stays), and never goes past the class one without a
	-- player class (an empty alignment list otherwise)
	if T.monster and step() < STEP_CLASS then EEex_WriteU32(cc() + 0x768, STEP_CLASS) end
	local sp = sprite()
	if T.monster and sp and step() > STEP_CLASS and (sp.m_startTypeAI.m_Class < 1 or sp.m_startTypeAI.m_Class > 21) then
		EEex_WriteU32(cc() + 0x768, STEP_CLASS)
	end
	-- from the alignment step on (the dice are rolled when it is done), a monster is a plain human: 3-18 with no
	-- race bonus (John 2026-10-25), whatever stand-in race its class needed
	if T.monster and sp and step() >= STEP_ALIGNMENT and sp.m_startTypeAI.m_Race ~= 1 then setRace(sp, 1) end
	local list = T.monster and step() == STEP_CLASS and allClasses() or nil
	local ok, err = pcall(T.openStep, sp, function() createCharScreen:OnMenuButtonClick() end)
	if not ok then T.lastError = tostring(err) end
	if list then chargen.class = list end
	holdDuringPanels()
end

-- The end: level-1 hit points, XP back (the game's level-up takes it from there), the screen as it was.
function SQRespec_Finish()
	local sp = sprite()
	if sp and T.monster then
		-- the monster's own race and look again (the panels gave it a human body)
		setRace(sp, T.monster.race)
		EEex_GameObject_ApplyEffect(sp, { effectID = 53, durationType = 1, effectAmount = T.monster.anim,
			sourceID = sp.m_id, sourceTarget = sp.m_id })
	end
	T.monster = nil
	if sp then
		holdLevelOne(sp)
		local hp = levelOneHP(sp)
		sp.m_baseStats.m_maxHitPointsBase = hp
		sp.m_baseStats.m_hitPoints = hp
		local ok, err = pcall(unequipUnusable, sp)
		if not ok then T.lastError = 'unequip: ' .. tostring(err) end
		ok, err = pcall(settleSpells, sp)
		if not ok then T.lastError = 'spells: ' .. tostring(err) end
		ok, err = pcall(function()
			local list, spent = missingInnates(sp, T.own)
			giveInnates(sp, list)
			if next(spent) then T.spent = { id = sp.m_id, list = spent, tries = 0 } end
		end)
		if not ok then T.lastError = 'own abilities: ' .. tostring(err) end
		if (T.lend or 0) > 0 then
			EEex_Sprite_SetLocalInt(sp, 'SQRESPLN', EEex_Sprite_GetLocalInt(sp, 'SQRESPLN') + T.lend)
		end
		-- a human in one class that can be dual-classed: choose the level of the first class first (John 2026-10-23)
		ok, err = pcall(function()
			if dualLabel(sp) and (T.xp or 0) > 0 then
				T.dual = { id = sp.m_id, total = T.xp, label = dualLabel(sp) }
				T.dual.max = levelFor(T.dual.label, T.dual.total)
				T.dual.level = T.dual.max
				sp.m_baseStats.m_xp = 0
				if not Infinity_IsMenuOnStack('SQRESP_DUAL') then Infinity_PushMenu('SQRESP_DUAL') end
			else
				sp.m_baseStats.m_xp = T.xp or 0
			end
		end)
		if not ok then T.lastError = 'unequip: ' .. tostring(err) end
		pcall(refreshStats, sp)
	end
	if T.flag then EEex_WriteU8(T.flag, 0) end
	if T.old then
		EEex_WriteU32(cc() + 0x770, T.old.id)
		EEex_WriteU32(cc() + 0x768, T.old.step)
		EEex_WriteU32(cc() + 0x48, T.old.portrait)
		if T.old.mode then EEex_WriteU32(cc() + CC_MODE, T.old.mode) end
	end
	T.slotBack()
	T.lend, T.own = nil, nil
	T.id, T.old, T.xp, T.necro, T.lastStep, T.wantOpen = nil, nil, nil, nil, nil, nil
	if Infinity_IsMenuOnStack('SQRESPEC') then Infinity_PopMenu('SQRESPEC') end
	if Infinity_IsMenuOnStack('SQRESP_BACK') then Infinity_PopMenu('SQRESP_BACK') end
end

-- Next panel as soon as the previous one closed with Done (Back leaves the step as it was: "Continue" reopens it).
-- Withers' dialogue is still closing when the respec begins: the first panel waits for it, and a panel that never
-- showed (closed in the same frames, as LeUI did on BG2EE 2.7.3, 2026-10-25) is opened again (T.wantOpen).
function SQRespec_Tick()
	local now = Infinity_GetClockTicks()
	if T.wantOpen and panelOpen() then T.wantOpen = nil end     -- every frame: a panel closed by Back was seen
	if T.id and T.monster then                                  -- every frame: before the Done button
		local ok, err = pcall(watchClassPick)
		if not ok then T.lastError = 'class pick: ' .. tostring(err) end
	end
	if T.id then holdDuringPanels() end
	if T.next and now < T.next then return false end
	T.next = now + 200
	if not T.id then
		if not T.nextBank or now >= T.nextBank then
			T.nextBank = now + 1000
			local ok, err = pcall(checkBankedXP)
			if not ok then T.lastError = 'bank: ' .. tostring(err) end
			ok, err = pcall(markSpent)
			if not ok then T.lastError = 'used abilities: ' .. tostring(err) end
			ok, err = pcall(takeBackLoans)
			if not ok then T.lastError = 'loan: ' .. tostring(err) end
		end
		return false
	end
	if not sprite() then SQRespec_Finish() return false end
	local s = step()
	if panelOpen() then return false end
	if Infinity_IsMenuOnStack('WORLD_DIALOG') then return false end
	if s >= STEP_DONE then
		-- the last panel closed: the end (the Finish button was easy to miss behind other screens, 2026-10-23)
		SQRespec_Finish()
	elseif s ~= T.lastStep or (T.wantOpen and T.wantOpen.tries < 10) then
		T.wantOpen = { tries = (s == T.lastStep and T.wantOpen) and T.wantOpen.tries + 1 or 0 }
		T.lastStep = s
		SQRespec_Continue()
	end
	return false
end

-- Withers' dialogue: the party member who talked to him (the selected one).
-- A respec already running (its panel closed, the Continue bar unseen, John 2026-10-25): talking to him resumes it.
function SQRespec_BeginSelected()
	if T.id then T.lastStep, T.wantOpen = nil, nil return end     -- the tick reopens the panel once the dialogue is gone
	local sp = selected()
	local ok, monster = pcall(isMonster, sp)
	if not SQRespec_Begin(sp, { necro = ok and monster }) then T.lastError = 'could not begin' end
end

-- shared with #19 (Withers recruits, M_SQRECR.lua)
T.usable, T.levelOneHP, T.refreshStats = usable, levelOneHP, refreshStats
T.unequipUnusable = unequipUnusable   -- test scripts (v1.0.2 #14 check)
T.kitOf, T.kitRow, T.kitLabel = kitOf, kitRow, kitLabel   -- M_SQRECR.lua, test scripts

local function pushTick()
	if not Infinity_IsMenuOnStack('SQRESP_TICK') then Infinity_PushMenu('SQRESP_TICK') end
end

if not T.listenersAdded then
	T.listenersAdded = true
	EEex_Menu_AddMainFileLoadedListener(function() EEex_Menu_LoadFile('SQRESP') wrapItemDesc() end)
	EEex_Sprite_AddLoadedListener(function() pcall(pushTick) end)
	EEex_GameState_AddInitializedListener(pushTick)
	EEex_Menu_AddAfterMainFileReloadedListener(pushTick)
end

-- Withers stands at the camp: one more resident for M_SQCAMP.lua (created when missing, old saves too)
if SQCamp and SQCamp.RESIDENTS then
	local known = false
	for _, r in ipairs(SQCamp.RESIDENTS) do if r[1] == 'SQWITHER' then known = true end end
	local w = SQCampSite and SQCampSite.WITHERS or { 205, 382, 12 }   -- (BG2EE's camp: its own spot)
	if not known then table.insert(SQCamp.RESIDENTS, { 'SQWITHER', w[1], w[2], w[3] }) end
end

pcall(wrapItemDesc)   -- loaded live: UI.MENU is already there
