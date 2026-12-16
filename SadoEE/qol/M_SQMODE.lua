--[[
SadoQoL component #9 - Lasting modes (John 2026-10-23).

Bard song, turn undead, stealth and shaman dance stay on while the character attacks, casts, uses an item, talks or
moves: the action-bar button still toggles them, they just stop being cancelled by everything else. The engine keeps
applying their per-round effects (CGameSprite::CheckModal never looks at the current action). Everyone benefits,
enemies too (John's choice).
Find Traps (engine "detect traps" mode) is left as the game has it (v1.0.18, Discord 2026-12-15): the button starts the
engine mode for everyone, and any action other than walking or waiting ends it, as without SadoEE. The mode is also
Detect Illusions: every round it dispels illusions (opcode 220, school 5) on the non-allies in sight and destroys
illusionary creatures, with the DETECTILLUSIONS stat (136) as the chance; the shaman's Detect Illusion button, the
monk's and kits that give button type 4 all run it. Up to v1.0.17 patch 5 below sent the button to #0's passive
detection toggle instead, for every character: Detect Illusions was lost (Exhalus). Keeping the cancel for this mode
only means dispelling illusions costs the thief's actions (twicetested): it is not free and permanent in a fight.
#0's passive detection does not need the button: party thieves keep spotting traps on their own.

Engine patches (bytes checked first; another build is left untouched, SQMode.status says why):
 1. CGameSprite::SetCurrAction: a new action other than walking/waiting called SetModalState(0) at 0x1403B3AA0.
    That call now goes to a stub that cancels only the detect traps mode (byte +0x3A29 == 2) and keeps the others. Stealth's "already hidden" flag (+0x4E50, lets the re-roll ignore visible enemies) is left
    alone: clearing it on every action made the thief fail every re-roll near enemies and stay visible.
 2. CInfButtonArray / CScreenWorld: 13 calls SetModalState(0) on a button click (attack, spell, item, quick slots,
    talk, guard, thieving, special abilities, spell hotkey, picking up an item) -> the same stub.
 3. CheckModal stealth re-roll failure: no cancel, the thief rolls again 3 rounds later (0x14038DBBA).
 4. Movement-rate modal effect (opcode 363, shaman dance): no cancel when moving (0x1401BA85F je -> jmp).
 5. (up to v1.0.17) Find Traps button handler 0x140264916 -> SQMode_ToggleTraps. Gone: the button is the game's.
 5b. CheckModal's per-round feedback "Singing Bard Song" (0x14038E6AA, song and dance) and "Turning Undead"
    (0x14038D2B4) -> NOPed. In vanilla a bard stops singing as soon as he acts, so it was barely seen; with lasting
    modes it filled the log every round (Garrick, 2026-10-28). The portrait icon and the action bar still show it.
Patches apply once per game run, at engine start or when this file is first run.
--]]

SQMode = SQMode or {}
local T = SQMode

local SET_MODAL = SQ_Addr(0x140374940)
local CURR_ACTION_CALL = SQ_Addr(0x1403B3AA0)
local UI_CALLS = { SQ_Addr(0x140264113), SQ_Addr(0x140264186), SQ_Addr(0x1402641DF), SQ_Addr(0x140264219), SQ_Addr(0x140264292), SQ_Addr(0x140264373), SQ_Addr(0x1402644C8),
	SQ_Addr(0x140264657), SQ_Addr(0x140264757), SQ_Addr(0x14026480B), SQ_Addr(0x140265371), SQ_Addr(0x1402F4CDD), SQ_Addr(0x1402F3460) }
local STEALTH_FAIL = SQ_Addr(0x14038DBBA)
-- lea rdx, [rip+disp] ; mov [rsi+0x4E50], r12d -- false = any byte (the RIP displacement differs between v2.7.3 and v2.6.6)
local STEALTH_FAIL_BYTES = { 0x48, 0x8D, 0x15, false, false, false, false, 0x44, 0x89, 0xA6, 0x50, 0x4E }
-- mov dword ptr [rsi+0x4E50], r12d (r12d = 0 there, as the original failure path) ; jmp 0x14038ECCB (CheckModal end)
local STEALTH_FAIL_PATCH = { 0x44, 0x89, 0xA6, 0x50, 0x4E, 0x00, 0x00, 0xE9, 0x05, 0x11, 0x00, 0x00 }
local DANCE_JE = SQ_Addr(0x1401BA85F)
local DANCE_JE_BYTES = { 0x0F, 0x84, 0xB9, 0x00, 0x00, 0x00 }
local MODAL_OFF, MODAL_DETECTTRAPS = 0x3A29, 2                      -- CGameSprite::m_nModalState (byte)
local MODAL_FEEDBACK = SQ_Addr(0x140398B70)                           -- CGameSprite feedback (message id in edx)
local FEEDBACK_CALLS = { SQ_Addr(0x14038E6AA), SQ_Addr(0x14038D2B4) }   -- song / dance (0x39), turn undead (0x36)

local function byteAt(a) return EEex_ReadU8(a) % 256 end
local function bytesAre(addr, list)
	for i, b in ipairs(list) do if b and byteAt(addr + i - 1) ~= b then return false end end
	return true
end
local function writeBytes(addr, list)
	for i, b in ipairs(list) do EEex_WriteU8(addr + i - 1, b) end
end
local function relTarget(at)   -- target of the E8/E9 rel32 at 'at'
	local rel = byteAt(at + 1) + byteAt(at + 2) * 0x100 + byteAt(at + 3) * 0x10000 + byteAt(at + 4) * 0x1000000
	if rel >= 0x80000000 then rel = rel - 0x100000000 end
	return at + 5 + rel
end
local function writeRel(at, opcode, target)
	local rel = target - (at + 5)
	if rel < -0x80000000 or rel > 0x7FFFFFFF then error('stub out of range') end
	if rel < 0 then rel = rel + 0x100000000 end
	EEex_WriteU8(at, opcode)
	for i = 0, 3 do EEex_WriteU8(at + 1 + i, math.floor(rel / 2 ^ (8 * i)) % 256) end
end
local function isSetModalCall(at) return byteAt(at) == 0xE8 and relTarget(at) == SET_MODAL end

-- Up to v1.0.17 the Find Traps button toggled #0's passive detection per thief (creature variable SQTRAPOFF, now
-- ignored everywhere). Kept as a name only: IEX's SadoEE bridge (IEX_NativeHooks.lua, IEX 0.6.x) installs lasting
-- modes when this function exists, and adds a findTrapsButton listener calling it that answers "handled", which
-- would skip the game's own handler. That listener is taken out again below (unbridgeTrapButton).
function SQMode_ToggleTraps() return false end

local function patch()
	if T.status then return end
	if SQ_Missing(SET_MODAL, CURR_ACTION_CALL, STEALTH_FAIL, DANCE_JE, MODAL_FEEDBACK) or SQ_MissingIn(UI_CALLS, 13) or SQ_MissingIn(FEEDBACK_CALLS, 2) then T.status = SQ_UNKNOWN_BUILD print('[SadoQoL] lasting modes: ' .. T.status) return end
	local ok = isSetModalCall(CURR_ACTION_CALL) and bytesAre(STEALTH_FAIL, STEALTH_FAIL_BYTES)
		and bytesAre(DANCE_JE, DANCE_JE_BYTES)
	for _, a in ipairs(UI_CALLS) do ok = ok and isSetModalCall(a) end
	if not ok then
		T.status = 'skipped: unexpected engine code'
		print('[SadoQoL] lasting modes: ' .. T.status)
		return
	end

	-- 1. / 2. SetModalState(0) callers: rcx = the sprite, edx = 0, r8d = update the buttons. Only the detect traps
	-- mode goes on to SetModalState (a tail jump, same arguments); every other mode stays on.
	local cancelStub = EEex_JITNear({[[
		cmp byte ptr ds:[rcx+0x3A29], 2
		jne sq_keep
		jmp ]], SET_MODAL, [[ #ENDL
		sq_keep:
		ret
	]]})

	EEex_DisableCodeProtection()
	writeRel(CURR_ACTION_CALL, 0xE8, cancelStub)   -- 1. a new action keeps the modal (detect traps excepted)
	for _, a in ipairs(UI_CALLS) do writeRel(a, 0xE8, cancelStub) end
	writeBytes(STEALTH_FAIL, STEALTH_FAIL_PATCH)
	writeBytes(DANCE_JE, { 0x90, 0xE9 })
	-- 5b. no per-round "Singing Bard Song" / "Turning Undead" (checked on their own: the rest does not depend on it)
	for _, a in ipairs(FEEDBACK_CALLS) do
		if byteAt(a) == 0xE8 and relTarget(a) == MODAL_FEEDBACK then writeBytes(a, { 0x0F, 0x1F, 0x44, 0x00, 0x00 }) end
	end
	EEex_EnableCodeProtection()
	T.status = 'patched'
end

--[[
Stealth: only hostile acts reveal (John 2026-10-23). Every reveal goes through CGameSprite::ForceVisible (opcode 136
-> removes opcode 20 invisibility), each call followed by RemoveSanctuary. Patches:
 6. ForceVisible entry: when the modal is stealth, clear +0x4E50 ("already hidden") so re-hiding after a reveal is a
    real roll in front of enemies.
 7. Talking (PlayerDialog x2), opening a container (UseContainer), taking a ground item: no reveal (calls NOPed).
 8. Spell (x2), UseItem, ForceSpell: the engine reveals when the SPL / ability is flagged hostile (0x600), whatever
    the target. Now no reveal when the target is the caster or an ally (EA both <= 30 or both >= 200); creatures
    only, a null target reveals. Attacks (Swing) and point / area casts are unchanged: they reveal.
--]]
local FORCE_VISIBLE, REMOVE_SANCTUARY = SQ_Addr(0x14039C510), SQ_Addr(0x1403B0480)
local FV_PROLOGUE = { 0x40, 0x53, 0x48, 0x83, 0xEC, 0x70 }   -- push rbx ; sub rsp, 0x70
local QUIET_CALLS = { SQ_Addr(0x1403A93C5), SQ_Addr(0x1403A98A0), SQ_Addr(0x1403BAA9A), SQ_Addr(0x1402F3450) }
local CAST_SITES = { { SQ_Addr(0x1403B48AE), 'r15' }, { SQ_Addr(0x1403B4AF0), 'r15' }, { SQ_Addr(0x1403BB905), 'r12' }, { SQ_Addr(0x14016CAC7), 'r12' } }
local MOV_RCX_RBX = { 0x48, 0x8B, 0xCB }

local function isCallTo(at, target) return byteAt(at) == 0xE8 and relTarget(at) == target end
local function castSiteOk(a)   -- mov rcx,rbx ; call ForceVisible ; mov rcx,rbx ; call RemoveSanctuary
	return bytesAre(a, MOV_RCX_RBX) and isCallTo(a + 3, FORCE_VISIBLE)
		and bytesAre(a + 8, MOV_RCX_RBX) and isCallTo(a + 11, REMOVE_SANCTUARY)
end

local function castStub(site, tgt)
	return EEex_JITNear({[[
		test ]], tgt, [[, ]], tgt, [[ #ENDL
		jz sq_reveal
		cmp ]], tgt, [[, rbx #ENDL
		je sq_skip
		cmp byte ptr ds:[]], tgt, [[+8], 0x31 #ENDL
		jne sq_reveal
		movzx eax, byte ptr ds:[rbx+0x38]
		movzx ecx, byte ptr ds:[]], tgt, [[+0x38] #ENDL
		cmp eax, 30
		ja sq_not_good
		cmp ecx, 30
		jbe sq_skip
		jmp sq_reveal
		sq_not_good:
		cmp eax, 200
		jb sq_reveal
		cmp ecx, 200
		jae sq_skip
		sq_reveal:
		mov rcx, rbx
		call ]], FORCE_VISIBLE, [[ #ENDL
		mov rcx, rbx
		call ]], REMOVE_SANCTUARY, [[ #ENDL
		sq_skip:
		jmp ]], site + 16, [[ #ENDL
	]]})
end

local function patchStealth()
	if T.stealthStatus then return end
	if SQ_Missing(FORCE_VISIBLE, REMOVE_SANCTUARY) or SQ_MissingIn(QUIET_CALLS, 4) or SQ_MissingIn(CAST_SITES, 4) then T.stealthStatus = SQ_UNKNOWN_BUILD print('[SadoQoL] lasting modes, stealth: ' .. T.stealthStatus) return end
	local ok = bytesAre(FORCE_VISIBLE, FV_PROLOGUE)
	for _, a in ipairs(QUIET_CALLS) do ok = ok and isCallTo(a, FORCE_VISIBLE) end
	for _, s in ipairs(CAST_SITES) do ok = ok and castSiteOk(s[1]) end
	if not ok then
		T.stealthStatus = 'skipped: unexpected engine code'
		print('[SadoQoL] lasting modes, stealth: ' .. T.stealthStatus)
		return
	end
	local fvStub = EEex_JITNear({[[
		cmp byte ptr ds:[rcx+0x3A29], 3
		jne sq_fv
		mov dword ptr ds:[rcx+0x4E50], 0
		sq_fv:
		push rbx
		sub rsp, 0x70
		jmp ]], FORCE_VISIBLE + #FV_PROLOGUE, [[ #ENDL
	]]})
	local stubs = {}
	for i, s in ipairs(CAST_SITES) do stubs[i] = castStub(s[1], s[2]) end
	EEex_DisableCodeProtection()
	writeRel(FORCE_VISIBLE, 0xE9, fvStub)
	EEex_WriteU8(FORCE_VISIBLE + 5, 0x90)
	for _, a in ipairs(QUIET_CALLS) do writeBytes(a, { 0x0F, 0x1F, 0x44, 0x00, 0x00 }) end
	for i, s in ipairs(CAST_SITES) do
		writeRel(s[1], 0xE9, stubs[i])
		for k = 5, 15 do EEex_WriteU8(s[1] + k, 0x90) end
	end
	EEex_EnableCodeProtection()
	T.stealthStatus = 'patched'
end

local function run()
	local ok, err = pcall(patch)
	if not ok then T.status = 'error: ' .. tostring(err) print('[SadoQoL] lasting modes: ' .. T.status) end
	ok, err = pcall(patchStealth)
	if not ok then T.stealthStatus = 'error: ' .. tostring(err) print('[SadoQoL] lasting modes, stealth: ' .. T.stealthStatus) end
end

-- IEX: take out the findTrapsButton listener its SadoEE bridge added (see SQMode_ToggleTraps): the button runs the
-- game's own handler again. Only listeners defined in IEX_NativeHooks.lua are removed (another mod's stay). Run on
-- every action bar update (cheap once the list is empty): the bridge runs at GameStateInitialized, in IEX's order.
local function unbridgeTrapButton()
	local H = rawget(_G, 'IEX_NativeHooks')
	local list = type(H) == 'table' and type(H.listeners) == 'table' and H.listeners.findTrapsButton
	if type(list) ~= 'table' or #list == 0 or type(IEX_NativeHook_RemoveListener) ~= 'function' then return end
	for i = #list, 1, -1 do
		local info = debug and debug.getinfo and debug.getinfo(list[i], 'S')
		if info and tostring(info.source):find('IEX_NativeHooks', 1, true) then
			IEX_NativeHook_RemoveListener('findTrapsButton', list[i])
			T.unbridged = (T.unbridged or 0) + 1
			print('[SadoQoL] lasting modes: IEX Find Traps button listener removed (the game handles the button)')
		end
	end
end
-- registered once; a reload of this file swaps the function it calls (hot reload while testing). The v1.0.17 orange
-- frame listener (T.frameListener) is replaced by this one.
local function onButtonsUpdated() pcall(unbridgeTrapButton) end
local list = EEex_Actionbar_Private_ButtonsUpdatedListeners
local replaced = false
for i, f in ipairs(list or {}) do
	if f == T.frameListener then list[i] = onButtonsUpdated replaced = true end
end
if not replaced then EEex_Actionbar_AddButtonsUpdatedListener(onButtonsUpdated) end
T.frameListener = onButtonsUpdated

-- patched once the game state is initialized, as before (v1.0.17 also waited there for M_SQTRAP.lua, which patch 5
-- needed; a hot reload of this file after that patches nothing twice: T.status is set)
if T.status then run()
elseif not T.listenerAdded then
	T.listenerAdded = true
	EEex_GameState_AddInitializedListener(run)
end

-- No chat spam (John 2026-10-25): with the modes lasting, the party AI scripts keep queuing BattleSong() / Turn()
-- while the mode is already on, and the action prints its feedback line ("Singing Bard Song") every time. Such an
-- action is dropped when the sprite is already in that modal state (byte +0x3A29: 1 song, 4 turn undead, 5 dance).
local A_BATTLESONG, A_TURN = 296, 33
T.SPAM = T.SPAM ~= false -- the filter on (SadoEE options panel: SQMode.SPAM)
function SQMode_OnStartedAction(sp, a)
	if not T.SPAM then return end
	local id = a.m_actionID
	if id ~= A_BATTLESONG and id ~= A_TURN then return end
	local m = EEex_ReadU8(EEex_UDToPtr(sp) + MODAL_OFF)
	if (id == A_BATTLESONG and (m == 1 or m == 5)) or (id == A_TURN and m == 4) then a.m_actionID = 0 end
end
-- Under IEX its own lastingModes hook keeps every mode (it does not run the stub above): the detect traps mode is
-- ended here when an action other than walking / waiting starts, the engine's SetCurrAction list (ee-decomp
-- CGameSprite11.cpp) plus FindTraps() itself.
local KEEPS_MODAL = { [0] = true, [13] = true, [18] = true, [22] = true, [23] = true, [63] = true, [83] = true,
	[84] = true, [89] = true, [90] = true, [93] = true, [99] = true, [215] = true }
function SQMode_DetectTrapsAction(sp, a)
	if not (IEX_Features and IEX_Features.sadoModes) or KEEPS_MODAL[a.m_actionID] then return end
	if sp.m_nModalState ~= MODAL_DETECTTRAPS then return end
	sp.m_nModalState = 0
	T.iexCancels = (T.iexCancels or 0) + 1
	-- the button's frame follows at the next action bar update (the leader's bar is rebuilt on every selection)
	if EEex_Actionbar_GetArray and EEex_UDEqual(sp, EEex_Sprite_GetSelected() or sp) then
		pcall(function() EEex_Actionbar_GetArray():UpdateButtons() end)
	end
end
-- A mode that ends itself (issue #36, TobiBerserk 2026-12-15, Bardic Wonders "Bard Song Mechanics Tweak"): the song
-- spell the engine fires every round (CheckModal: the kit's song resource, else BARDSONG.SPL) holds an opcode 146 with
-- parameter 2 = 0, which inserts a ForceSpell action on the singer itself (ee-decomp opcodes_e01.cpp). In the game
-- that action ends the song (SetCurrAction -> SetModalState(0)): the song is a one-shot buff, and the same spell
-- disables the Bard Song button (opcode 144) for a cooldown. With lasting modes the song never ended: the spell was
-- fired again every round ("Singing Bard Song" spam) and the disabled button could not stop it. A player's click or a
-- party script's Spell() is never such an action, so ending the mode on a forced cast at oneself gives back the
-- game's own behaviour for mods that end their song this way, and keeps lasting modes for everything else. Song and
-- shaman dance only (byte 1 / 5): they are the modes that fire a spell of their own each round (the kit's song
-- resource serves both). Turn undead and stealth fire none, so their mode cannot end itself this way; stealth keeps
-- SadoEE's own rule (a potion or a buff on oneself does not end hiding).
local SELF_ENDING = { [1] = true, [5] = true }
local A_FORCESPELL, A_REALLYFORCESPELL = 113, 181
local function modalOf(sp)
	local ok, m = pcall(function() return sp.m_nModalState end)
	if ok and type(m) == 'number' then return m end
	if T.status == 'patched' then return EEex_ReadU8(EEex_UDToPtr(sp) + MODAL_OFF) % 256 end
	return nil
end
local function endModal(sp)
	local ok = pcall(function() sp.m_nModalState = 0 end)
	if not ok or modalOf(sp) ~= 0 then
		if T.status ~= 'patched' then return false end
		EEex_WriteU8(EEex_UDToPtr(sp) + MODAL_OFF, 0)
	end
	if EEex_Actionbar_GetArray and EEex_UDEqual(sp, EEex_Sprite_GetSelected() or sp) then
		pcall(function() EEex_Actionbar_GetArray():UpdateButtons() end)
	end
	return true
end
T.SELF_END = T.SELF_END ~= false
function SQMode_SelfEndAction(sp, a)
	if not T.SELF_END then return end
	if not (T.status == 'patched' or (IEX_Features and IEX_Features.sadoModes)) then return end   -- modes are the game's
	local id = a.m_actionID
	if id ~= A_FORCESPELL and id ~= A_REALLYFORCESPELL then return end
	if a.m_acteeID.m_Instance ~= sp.m_id then return end   -- a forced cast at someone else keeps the mode
	local m = modalOf(sp)
	if not (m and SELF_ENDING[m]) then return end
	if endModal(sp) then T.selfEnds = (T.selfEnds or 0) + 1 end
end
if not T.spamListener then
	T.spamListener = true
	EEex_Action_AddSpriteStartedActionListener(function(sp, a)
		pcall(SQMode_OnStartedAction, sp, a)
		pcall(SQMode_DetectTrapsAction, sp, a)
		pcall(SQMode_SelfEndAction, sp, a)
	end)
end
