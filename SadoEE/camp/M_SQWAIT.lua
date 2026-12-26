--[[
SadoQoL component #16 - Waiting at the rest camp (John 2026-10-23).

After any member leaves the party through the "Modify party" screen (a recruited NPC or a player-created character),
if the ex-member still stands near the party, he asks (dialogue SQKICK): "Shall I wait for you at the camp?"
 - Yes: he goes to the rest camp (SQCAMP) and waits around the fire.
 - No: he stays where he is.
An NPC's own leaving dialogue runs first; SQKICK comes once it is over and only if he is still here (an NPC sent
away for good walks off). Back in the party: a recruited NPC with his usual dialogue; a player-created character
(no dialogue of his own) gets SQKICK, whose "Join us" state brings him back (his old dialogue is restored).

How: a tick menu (SQWAIT_TICK) compares the party with the previous look; a member gone (alive, not in the party)
is pending; when no dialogue runs and he is idle near the leader, he starts SQKICK with Player1
(StartDialogOverride). Local variables on the creature: SQWAITCAMP = 1 while waiting at the camp, SQWAITDLG = his
old dialogue (player-created characters only), SQWAITSLOT = his place round the fire + 1.

Places (v1.0.18, Crack Baby on Discord: after a few sends they stood on top of each other): T.SPOTS, walkable spots
from tools/wait_spots.py (the camp's search map). The places taken are saved in the game globals SQWAITS0..3 (30 bits
each), so a reload no longer starts again at the first place (the old counter was not saved). A place is freed when
its ex-member rejoins. Once the camp is on screen, a pass (every 2 s) seats each waiting ex-member without a place
or sharing one, rebuilds the saved list from who is really there, moves apart any two idle ones that overlap and
sends back to his place an idle one that stands far from it.

Quiet while waiting (v1.0.19, GitHub issue #33): his default and override scripts are set aside, KickedOut = 1, and a
talk or leave action of his own is cleared at the camp; all given back when he rejoins (see quietScript).
--]]

SQWait = SQWait or {}
local T = SQWait

T.ENABLED = T.ENABLED ~= false
T.PERIOD = T.PERIOD or 300
T.NEAR = T.NEAR or 600                 -- px: an ex-member farther from the leader is not asked
T.CAMP = 'SQCAMP'
T.FIRE = T.FIRE or { 638, 385 }        -- camp fire (SQCAMP.ARE): waiting places in rings around it
T.KEEP_CLEAR = { { 553, 338 }, { 723, 301 }, { 560, 445 }, { 205, 382 } }   -- priest, merchant, scholar, Withers
local SITE = SQCampSite
if SITE and SITE.FIRE then   -- the camp map's spots (M_SQ0CMP.lua)
	T.FIRE = SITE.FIRE
	T.KEEP_CLEAR = { SITE.PRIEST, SITE.MERCH, SITE.CAIN, SITE.WITHERS }
end
T.created = T.created or {}            -- [id] = true: no dialogue of his own when he left (player-created)
T.pending = T.pending or {}            -- [id] = time he left the party (refreshed while a dialogue runs)
T.tries = T.tries or {}                -- [id] = questions sent that did not open yet
T.loaded = T.loaded or {}              -- [id] = true: sprites loaded since the last tick (waiting ones get quieted)

local function partyIds()
	local out = {}
	for p = 0, (PSXP7_LastPortrait and PSXP7_LastPortrait() or 5) do
		local s = EEex_Sprite_GetInPortrait(p)
		if s then out[s.m_id] = true end
	end
	return out
end

local function alive(sp)
	return EEex_BAnd(sp.m_baseStats.m_generalState, 0xFC0) == 0
end

-- The dialogue window is up. (worldScreen:GetInControlOfDialog() answers true with no dialogue at all on BGEE 2.7.3:
-- used here, nobody was ever asked; John's test 2026-10-28.)
local function inDialog()
	-- (1 or nil; the menu flag can lag right after another NPC's dialogue: the replies shown count too)
	return (Infinity_IsMenuOnStack('WORLD_DIALOG') or Infinity_IsMenuOnStack('WORLD_DIALOG_CONFIRM')
		or #(worldPlayerDialogChoices or {}) > 0) and true or false
end

local function dialogOf(sp)
	local ok, d = pcall(function() return sp.m_dialog:get() end)
	return ok and d or ''
end

-- SPOTS BEGIN (tools/wait_spots.py: 120 walkable places round the fire 1392,971, from the fire outwards)
T.SPOTS_FIRE = { 1392, 971 }
T.SPOTS = {
	{ 1432, 1048 }, { 1392, 880 }, { 1520, 944 }, { 1328, 880 }, { 1272, 920 }, { 1456, 872 }, { 1536, 1008 }, { 1496, 1056 },
	{ 1512, 896 }, { 1224, 952 }, { 1440, 1096 }, { 1360, 840 }, { 1264, 872 }, { 1576, 968 }, { 1208, 1000 }, { 1272, 1080 },
	{ 1576, 920 }, { 1384, 1120 }, { 1560, 1056 }, { 1512, 848 }, { 1208, 904 }, { 1504, 1104 }, { 1208, 1048 }, { 1320, 1120 },
	{ 1600, 1016 }, { 1568, 872 }, { 1160, 968 }, { 1440, 1144 }, { 1256, 824 }, { 1632, 944 }, { 1200, 856 }, { 1208, 1096 },
	{ 1256, 1128 }, { 1568, 1104 }, { 1152, 1024 }, { 1352, 1160 }, { 1144, 920 }, { 1632, 896 }, { 1568, 824 }, { 1656, 992 },
	{ 1504, 1152 }, { 1152, 1072 }, { 1648, 1048 }, { 1288, 776 }, { 1288, 1168 }, { 1624, 848 }, { 1408, 1184 }, { 1136, 872 },
	{ 1104, 992 }, { 1192, 808 }, { 1568, 1152 }, { 1192, 1144 }, { 1472, 1192 }, { 1088, 944 }, { 1336, 744 }, { 1096, 1048 },
	{ 1568, 776 }, { 1352, 1208 }, { 1224, 768 }, { 1704, 1024 }, { 1688, 872 }, { 1624, 800 }, { 1080, 896 }, { 1536, 1192 },
	{ 1720, 976 }, { 1128, 824 }, { 1224, 1184 }, { 1696, 1080 }, { 1288, 1216 }, { 1272, 728 }, { 1408, 1232 }, { 1048, 1016 },
	{ 1160, 768 }, { 1368, 704 }, { 1072, 848 }, { 1032, 968 }, { 1600, 1192 }, { 1064, 1088 }, { 1504, 1232 }, { 1160, 1184 },
	{ 1568, 728 }, { 1624, 752 }, { 1752, 1056 }, { 1768, 1008 }, { 1192, 728 }, { 1352, 1256 }, { 1688, 784 }, { 1304, 688 },
	{ 1568, 1232 }, { 1016, 1056 }, { 1080, 792 }, { 1736, 1120 }, { 1288, 1264 }, { 1240, 688 }, { 1800, 968 }, { 1176, 1232 },
	{ 984, 1000 }, { 1368, 656 }, { 1624, 704 }, { 1568, 680 }, { 1008, 1112 }, { 1688, 736 }, { 1384, 1296 }, { 952, 960 },
	{ 1160, 688 }, { 1272, 648 }, { 952, 1040 }, { 1320, 1304 }, { 1616, 1264 }, { 1016, 784 }, { 1424, 632 }, { 1112, 1240 },
	{ 1488, 632 }, { 1752, 752 }, { 952, 1088 }, { 920, 1000 }, { 1336, 616 }, { 1688, 688 }, { 1144, 1280 }, { 1264, 1328 },
}
-- SPOTS END

-- the n-th place (0-based): a T.SPOTS entry when they were made for this camp map, else rings round the fire
-- (120 px, then every 70 px, 8 more each ring), away from the camp's people
local function place(n)
	local sp = T.SPOTS
	if sp and #sp > 0 and T.SPOTS_FIRE and T.SPOTS_FIRE[1] == T.FIRE[1] and T.SPOTS_FIRE[2] == T.FIRE[2] then
		local q = sp[n % #sp + 1]
		return q[1], q[2]
	end
	local k = 0
	for ring = 1, 6 do
		local r = 50 + 70 * ring
		local count = 8 * ring
		for i = 0, count - 1 do
			local a = 2 * math.pi * (i + 0.5 * ring) / count
			local x, y = math.floor(T.FIRE[1] + r * math.cos(a)), math.floor(T.FIRE[2] + r * math.sin(a) * 0.75)
			local clear = true
			for _, c in ipairs(T.KEEP_CLEAR) do
				if (c[1] - x) ^ 2 + (c[2] - y) ^ 2 < 60 * 60 then clear = false end
			end
			if clear then
				if k == n then return x, y end
				k = k + 1
			end
		end
	end
	return T.FIRE[1], T.FIRE[2] + 140
end
T.place = place   -- (the camp's old-save migration, M_SQCAMP.lua, seats waiting ex-members with it)
local function placeCount()
	if T.SPOTS and T.SPOTS_FIRE and T.SPOTS_FIRE[1] == T.FIRE[1] and T.SPOTS_FIRE[2] == T.FIRE[2] then return #T.SPOTS end
	return 120
end

-- Places taken, saved in the game: SQWAITS0..3, bit b of SQWAITS<i> = place 30 i + b.
local SLOT_VARS, SLOT_BITS = 4, 30
local function slotVar(n) return 'SQWAITS' .. math.floor(n / SLOT_BITS) end
local function slotTaken(n)
	local v = EEex_GameState_GetGlobalInt(slotVar(n))
	return math.floor(v / 2 ^ (n % SLOT_BITS)) % 2 == 1
end
local function setSlot(n, on)
	if n < 0 or n >= SLOT_VARS * SLOT_BITS then return end
	local v, bit = EEex_GameState_GetGlobalInt(slotVar(n)), 2 ^ (n % SLOT_BITS)
	local was = math.floor(v / bit) % 2 == 1
	if on and not was then v = v + bit elseif not on and was then v = v - bit end
	EEex_GameState_SetGlobalInt(slotVar(n), math.floor(v))
end
-- the first free place (all taken: places are shared, from the first one again)
local function takeSlot()
	local count = math.min(placeCount(), SLOT_VARS * SLOT_BITS)
	for n = 0, count - 1 do
		if not slotTaken(n) then setSlot(n, true) return n end
	end
	T.overflow = (T.overflow or -1) + 1
	return T.overflow % count
end
local function slotOf(sp)
	local s = EEex_Sprite_GetLocalInt(sp, 'SQWAITSLOT')
	return s > 0 and s - 1 or nil
end
local function freeSlotOf(sp)
	local s = slotOf(sp)
	if s then setSlot(s, false) end
	EEex_Sprite_SetLocalInt(sp, 'SQWAITSLOT', 0)
end
T.takeSlot, T.slotTaken = takeSlot, slotTaken   -- (tests)

-- A player-created character has no dialogue: SQKICK becomes his (the old one is kept to be restored).
local function keepDialog(sp)
	if not T.created[sp.m_id] then return end
	local cur = dialogOf(sp)
	if string.upper(cur) ~= 'SQKICK' then EEex_Sprite_SetLocalString(sp, 'SQWAITDLG', cur) end
	EEex_Action_QueueResponseStringOnAIBase('SetDialog("SQKICK")', sp)
end

-- Nothing of his own makes a waiting ex-member talk to the party or walk away (v1.0.19, GitHub issue #33, Summer201D:
-- back at the camp, Dorn and Neera opened their "You want me to leave?" and, confirmed, went back to the Friendly Arm
-- Inn; a separated pair's partner asked to rejoin). Cause: leaving the party (CGameSprite::LeaveParty) only sets the
-- leaving dialogue (PDIALOG.2DA) and empties the area/specifics/class/race scripts; the one who opens that dialogue is
-- the party AI script he keeps in his default slot: DPLAYER2 ("!InParty(Myself) -> Dialog(Player1)"; EET's BG1 part:
-- by name for Neera, Dorn, Rasaad and Baeloth, an unhappy one EscapeArea()) or DPLAYER3. When the camp question came
-- first he went away with it, and it fired once his area was active again: on the party's arrival at the camp.
-- His own override script can do the same out of the party (EET's NEERA_: EscapeArea() when NEERAPARTY = 0; RASAAD_:
-- EscapeAreaMove() when RASAAD_IN_PARTY = 0). So, while he waits:
--  - his default script (SQWAITDEF) and override script (SQWAITOVR) are set aside, given back when he rejoins (only
--    into an empty slot: JoinParty() gives the party script, a rejoin dialogue may give its own override script);
--  - KickedOut = 1 (SQWAITKO = 1 when set here, back to 0 when he rejoins), as his own "wait here" answer does: talking
--    to him opens his "do you want me back?" state, not "you want me to leave?"; with no such state (EET's BG1 Dorn,
--    Neera...), the leaving one, whose "no, stay" brings him back;
--  - at the camp, a talk or leave action of his own that started anyway is cleared (not one a dialogue just gave him).
-- Saves with ex-members already waiting: done as soon as they are loaded (sprite loaded listener, then the tick).
-- Other scripts pull him back too (v1.0.23, issue #33, Summer201D: Baeloth sent to the camp was found again outside
-- the Friendly Arm Inn; dismissed there again, he blinked away and back): EET's BG2300 area script MoveGlobal()s him
-- to his spot whenever the party is there and he is not. At install, a script block that checks a creature out of the
-- party (!InParty / !InPartyAllowDead "X") and only moves him also needs !Global("SQWAIT_X","GLOBAL",1): this global
-- is 1 while X waits (SQWAIT_ + his script name). Story blocks still run (SoD's chapter moves, Neera's and Rasaad's
-- quest creatures fetching them, a plot exit): a waiting ex-member found in another area than the camp (not just sent
-- there) is no longer waiting: his place and SQWAIT_X freed at once, his scripts given back a few seconds later, into
-- the slots the story left empty.
local function waitVar(sp)
	local ok, n = pcall(function() return sp.m_scriptName:get() end)
	n = ok and string.upper(n or '') or ''
	if n == '' or n == 'NONE' or #n > 25 or not string.find(n, '^[%w_#]+$') then return nil end
	return 'SQWAIT_' .. n
end
local function setWaitVar(sp, v)
	local n = waitVar(sp)
	-- with the game's own SetGlobal action, as KickedOut (from the tick, never while a save is loading)
	if n then pcall(EEex_Action_ExecuteResponseStringOnAIBaseInstantly, string.format('SetGlobal("%s","GLOBAL",%d)', n, v), sp) end
end
local function scriptOf(sp, field)
	local ok, r = pcall(function() local sc = sp[field] return sc and sc.cResRef:get() or '' end)
	r = ok and string.upper(r or '') or ''
	return r == 'NONE' and '' or r
end
local function defaultScript(sp) return scriptOf(sp, 'm_defaultScript') end
local function clearScript(sp, level)
	-- at once (a queued action runs after his scripts on the area's next AI pass: too late), the queue as well
	local s = 'ChangeAIScript("",' .. level .. ')'
	pcall(EEex_Action_ExecuteResponseStringOnAIBaseInstantly, s, sp)
	EEex_Action_QueueResponseStringOnAIBase(s, sp)
end
local function kickedOut(sp)
	local ok, v = pcall(EEex_Sprite_GetLocalInt, sp, 'KickedOut')
	return ok and v or 0
end
-- actions that make him talk to someone or leave the area (ACTION.IDS)
T.TALK_OR_LEAVE = T.TALK_OR_LEAVE or { [8] = true, [137] = true, [139] = true, [168] = true, [198] = true, [265] = true,
	[266] = true, [267] = true, [293] = true, [294] = true, [334] = true,   -- Dialog .. StartDialogNoName
	[91] = true, [108] = true, [110] = true, [176] = true, [189] = true, [276] = true, [277] = true, [350] = true,
	[351] = true }   -- LeaveArea, EscapeArea(Move), LeaveAreaLUA(Panic)(Entry), EscapeAreaDestroy / NoSee / Object(Move)
local function quietScript(sp, stopTalk)
	local def = defaultScript(sp)
	if def ~= '' then
		if EEex_Sprite_GetLocalString(sp, 'SQWAITDEF') == '' then EEex_Sprite_SetLocalString(sp, 'SQWAITDEF', def) end
		clearScript(sp, 'DEFAULT')
	end
	local ovr = scriptOf(sp, 'm_overrideScript')
	if ovr ~= '' then
		if EEex_Sprite_GetLocalString(sp, 'SQWAITOVR') == '' then EEex_Sprite_SetLocalString(sp, 'SQWAITOVR', ovr) end
		clearScript(sp, 'OVERRIDE')
	end
	if not T.created[sp.m_id] and string.upper(dialogOf(sp)) ~= 'SQKICK' and kickedOut(sp) == 0 then
		pcall(EEex_Action_ExecuteResponseStringOnAIBaseInstantly, 'SetGlobal("KickedOut","LOCALS",1)', sp)
		EEex_Sprite_SetLocalInt(sp, 'SQWAITKO', 1)
	end
	-- a walk to Player1 or a leave already started stops
	if stopTalk and T.TALK_OR_LEAVE[sp.m_curAction.m_actionID] then
		EEex_Action_ExecuteResponseStringOnAIBaseInstantly('ClearActions(Myself)', sp)
	end
	EEex_Sprite_SetLocalInt(sp, 'SQWAITQ', 1)
	setWaitVar(sp, 1)
end
local function restoreScript(sp)
	setWaitVar(sp, 0)
	local def, ovr = EEex_Sprite_GetLocalString(sp, 'SQWAITDEF'), EEex_Sprite_GetLocalString(sp, 'SQWAITOVR')
	local ko = EEex_Sprite_GetLocalInt(sp, 'SQWAITKO') == 1
	if def == '' and ovr == '' and not ko and EEex_Sprite_GetLocalInt(sp, 'SQWAITQ') == 0 then return end
	EEex_Sprite_SetLocalString(sp, 'SQWAITDEF', '')
	EEex_Sprite_SetLocalString(sp, 'SQWAITOVR', '')
	EEex_Sprite_SetLocalInt(sp, 'SQWAITQ', 0)
	EEex_Sprite_SetLocalInt(sp, 'SQWAITKO', 0)
	if def ~= '' and defaultScript(sp) == '' then
		EEex_Action_QueueResponseStringOnAIBase('ChangeAIScript("' .. def .. '",DEFAULT)', sp)
	end
	if ovr ~= '' and scriptOf(sp, 'm_overrideScript') == '' then
		EEex_Action_QueueResponseStringOnAIBase('ChangeAIScript("' .. ovr .. '",OVERRIDE)', sp)
	end
	if ko and kickedOut(sp) == 1 then
		pcall(EEex_Action_ExecuteResponseStringOnAIBaseInstantly, 'SetGlobal("KickedOut","LOCALS",0)', sp)
	end
end
T.defaultScript, T.scriptOf, T.quietScript, T.waitVar = defaultScript, scriptOf, quietScript, waitVar   -- (tests)

-- dialogue SQKICK (EEex_LuaTrigger / EEex_LuaAction run with the ex-member as their object)
function SQWait_Asking()
	local yes = T.asking ~= nil and EEex_LuaTrigger_Object ~= nil and T.asking == EEex_LuaTrigger_Object.m_id
	if yes then T.pending[T.asking] = nil end   -- the question is open: no more tries
	return yes
end

function SQWait_ToCamp()
	local sp = EEex_LuaAction_Object
	T.asking = nil
	if not sp then return end
	T.pending[sp.m_id], T.tries[sp.m_id] = nil, nil   -- sent already: never asked again (when the party reaches the camp)
	if slotOf(sp) then freeSlotOf(sp) end
	local n = takeSlot()
	local x, y = place(n)
	EEex_Sprite_SetLocalInt(sp, 'SQWAITSLOT', n + 1)
	EEex_Sprite_SetLocalInt(sp, 'SQWAITCAMP', 1)
	T.waiting[sp.m_id], T.sentAt[sp.m_id] = true, Infinity_GetClockTicks()
	keepDialog(sp)
	quietScript(sp)
	EEex_Action_QueueResponseStringOnAIBase(string.format('MoveGlobal("%s",Myself,[%d.%d])', T.CAMP, x, y), sp)
end

function SQWait_Stay()
	local sp = EEex_LuaAction_Object
	T.asking = nil
	if sp then keepDialog(sp) end
end

-- Back in the party (the "Join us" state): the old dialogue back, the camp mark gone.
function SQWait_Join()
	local sp = EEex_LuaAction_Object
	if not sp then return end
	EEex_Sprite_SetLocalInt(sp, 'SQWAITCAMP', 0)
	freeSlotOf(sp)
	local old = EEex_Sprite_GetLocalString(sp, 'SQWAITDLG')
	EEex_Action_QueueResponseStringOnAIBase('SetDialog("' .. (old ~= '' and old or 'NONE') .. '")', sp)
	restoreScript(sp)
	EEex_Action_QueueResponseStringOnAIBase('JoinParty()', sp)
end

-- The camp on screen: seat the waiting ex-members (see the header). Every RESPACE_MS; at the first pass after the camp
-- was loaded, the saved list of places is rebuilt from who is there (deaths, old saves, places never freed).
T.RESPACE_MS = T.RESPACE_MS or 2000
T.AFTER_DIALOG_MS = T.AFTER_DIALOG_MS or 3000   -- after a dialogue, the actions it gave are left alone this long
T.MIN_GAP = T.MIN_GAP or 34   -- px (vertical distances 4/3): closer than this, two waiting ex-members overlap
T.FAR_GAP = T.FAR_GAP or 64   -- px (vertical 4/3): an idle one farther than this from his place goes back to it
local function jumpTo(sp, x, y)
	EEex_Action_ExecuteResponseStringOnAIBaseInstantly('ClearActions(Myself)', sp)
	EEex_Action_ExecuteResponseStringOnAIBaseInstantly(string.format('JumpToPoint([%d.%d])', x, y), sp)
end
function T.respace(party, now)
	local area = EEex_Area_GetVisible()
	if not area or string.upper(area.m_resref:get()) ~= T.CAMP then T.campSeen = nil return end
	if T.campSeen and now - T.campSeen < T.RESPACE_MS then return end
	local first = T.campSeen == nil
	T.campSeen = now
	local list = {}
	EEex_Utility_IterateCPtrList(area.m_lVertSort, function(id)
		local o = EEex_GameObject_Get(id)
		if o and o.m_objectType == 49 and not party[id] then
			local sp = EEex_GameObject_CastUserType(o)
			if alive(sp) and EEex_Sprite_GetLocalInt(sp, 'SQWAITCAMP') == 1 then list[#list + 1] = sp end
		end
	end)
	table.sort(list, function(a, b) return a.m_id < b.m_id end)
	-- waiting since before v1.0.19 (old saves; the loaded listener missed him): quieted now. A talk or leave action of
	-- his own is cleared, but not one a dialogue gave him (he was told to go, or to wait elsewhere) nor during one.
	local talkOk = inDialog() or now - (T.lastDialog or -1e9) < T.AFTER_DIALOG_MS
	for _, sp in ipairs(list) do
		if EEex_Sprite_GetLocalInt(sp, 'SQWAITQ') == 0 then quietScript(sp, not talkOk)
		elseif not talkOk and T.TALK_OR_LEAVE[sp.m_curAction.m_actionID] then
			EEex_Action_ExecuteResponseStringOnAIBaseInstantly('ClearActions(Myself)', sp)
			T.cleared = (T.cleared or 0) + 1
		end
	end
	local need = {}
	if first then
		for i = 0, SLOT_VARS - 1 do EEex_GameState_SetGlobalInt('SQWAITS' .. i, 0) end
		local owner = {}
		for _, sp in ipairs(list) do
			local s = slotOf(sp)
			if s and s < placeCount() and not owner[s] then owner[s] = sp setSlot(s, true)
			else need[#need + 1] = sp end
		end
	else
		for _, sp in ipairs(list) do if not slotOf(sp) then need[#need + 1] = sp end end
	end
	local moved = {}
	for _, sp in ipairs(need) do   -- no place, or one shared after a reload: a free one
		local n = takeSlot()
		EEex_Sprite_SetLocalInt(sp, 'SQWAITSLOT', n + 1)
		local x, y = place(n)
		jumpTo(sp, x, y)
		moved[sp.m_id] = true
	end
	-- two idle waiting ex-members on top of each other: the one farther from his place goes back to it
	local gap2 = T.MIN_GAP * T.MIN_GAP
	for i = 1, #list do
		local a = list[i]
		for j = i + 1, #list do
			local b = list[j]
			local dx, dy = a.m_pos.x - b.m_pos.x, (a.m_pos.y - b.m_pos.y) * 4 / 3
			if dx * dx + dy * dy < gap2 and not moved[a.m_id] and not moved[b.m_id] then
				local function off(sp)
					local x, y = place(slotOf(sp) or 0)
					return (sp.m_pos.x - x) ^ 2 + (sp.m_pos.y - y) ^ 2, x, y
				end
				local da, ax, ay = off(a)
				local db, bx, by = off(b)
				local sp, x, y = b, bx, by
				if da > db then sp, x, y = a, ax, ay end
				if sp.m_curAction.m_actionID == 0 then
					jumpTo(sp, x, y)   -- (JumpToPoint takes the nearest free square when the place is taken)
					moved[sp.m_id] = true
				end
			end
		end
	end
	-- an idle waiting ex-member far from his place (pushed away, walked off): back to it (not during a dialogue: he
	-- may be the one talking)
	local far2 = T.FAR_GAP * T.FAR_GAP
	for _, sp in ipairs(inDialog() and {} or list) do
		local s = slotOf(sp)
		if s and not moved[sp.m_id] and sp.m_curAction.m_actionID == 0 then
			local x, y = place(s)
			if (sp.m_pos.x - x) ^ 2 + ((sp.m_pos.y - y) * 4 / 3) ^ 2 > far2 then
				jumpTo(sp, x, y)
				moved[sp.m_id] = true
			end
		end
	end
	T.lastRespace = { waiting = #list, seated = #need, moved = 0 }
	for _ in pairs(moved) do T.lastRespace.moved = T.lastRespace.moved + 1 end
end

-- Moved out of the camp by a story script (see the header): no longer waiting there.
T.waiting, T.sentAt, T.restoreAt = T.waiting or {}, T.sentAt or {}, T.restoreAt or {}
T.SENT_MS = T.SENT_MS or 5000      -- just sent: his MoveGlobal() to the camp may not have run yet
T.RESTORE_MS = T.RESTORE_MS or 3000   -- the story block's own ChangeAIScript() actions run first
local function areaName(sp)
	local ok, a = pcall(function() return sp.m_pArea and sp.m_pArea.m_resref:get() end)
	return ok and a and string.upper(a) or nil   -- nil: his area is not in memory
end
local function spriteOf(id)
	local o = EEex_GameObject_Get(id)
	return o and o.m_objectType == 49 and EEex_GameObject_CastUserType(o) or nil
end
local function leftCamp(sp, now)
	EEex_Sprite_SetLocalInt(sp, 'SQWAITCAMP', 0)
	freeSlotOf(sp)
	setWaitVar(sp, 0)
	if string.upper(dialogOf(sp)) == 'SQKICK' then
		local old = EEex_Sprite_GetLocalString(sp, 'SQWAITDLG')
		EEex_Action_QueueResponseStringOnAIBase('SetDialog("' .. (old ~= '' and old or 'NONE') .. '")', sp)
	end
	T.restoreAt[sp.m_id] = now + T.RESTORE_MS
	T.leftCount = (T.leftCount or 0) + 1
end
local function watchWaiting(party, now)
	for id in pairs(T.waiting) do
		local sp = spriteOf(id)
		if not sp or party[id] or EEex_Sprite_GetLocalInt(sp, 'SQWAITCAMP') ~= 1 then T.waiting[id] = nil
		else
			local a = areaName(sp)
			if a and a ~= T.CAMP and now - (T.sentAt[id] or -1e9) > T.SENT_MS then
				T.waiting[id], T.sentAt[id] = nil, nil
				leftCamp(sp, now)
			end
		end
	end
	for id, at in pairs(T.restoreAt) do
		local sp = spriteOf(id)
		if not sp or party[id] or EEex_Sprite_GetLocalInt(sp, 'SQWAITCAMP') == 1 then T.restoreAt[id] = nil
		elseif now >= at then T.restoreAt[id] = nil pcall(restoreScript, sp) end
	end
end
T.leftCamp = leftCamp   -- (tests)

local function tick()
	if e:GetActiveEngine() ~= worldScreen then return end
	local now = Infinity_GetClockTicks()
	local party = partyIds()
	if T.last then
		for id in pairs(T.last) do
			if not party[id] then
				local o = EEex_GameObject_Get(id)
				if o and o.m_objectType == 49 then
					local sp = EEex_GameObject_CastUserType(o)
					if alive(sp) then
						T.pending[id] = now
						local dlg = string.upper(dialogOf(sp))
						-- player-created: no dialogue, or SoD's MULTIG (area-bound, no rejoin at the camp)
						if dlg == '' or dlg == 'NONE' or dlg == 'MULTIG' then T.created[id] = true end
					end
				end
			end
		end
	end
	-- a waiting ex-member back in the party (a recruited NPC rejoins through his own dialogue): his place is free
	for id in pairs(party) do
		if not (T.last and T.last[id]) then
			local o = EEex_GameObject_Get(id)
			local sp = o and o.m_objectType == 49 and EEex_GameObject_CastUserType(o)
			if sp and EEex_Sprite_GetLocalInt(sp, 'SQWAITCAMP') == 1 then
				EEex_Sprite_SetLocalInt(sp, 'SQWAITCAMP', 0)
				freeSlotOf(sp)
			end
			if sp then restoreScript(sp) end
		end
	end
	T.last = party
	if inDialog() then T.lastDialog = now end
	-- loaded sprites (a save, an area): an ex-member waiting at the camp, wherever the party is, quieted before his
	-- area runs his scripts (old saves: nothing was set aside, or only the party script)
	if next(T.loaded) then
		local ids = T.loaded
		T.loaded = {}
		for id in pairs(ids) do
			local o = not party[id] and EEex_GameObject_Get(id)
			local sp = o and o.m_objectType == 49 and EEex_GameObject_CastUserType(o)
			if sp and EEex_Sprite_GetLocalInt(sp, 'SQWAITCAMP') == 1 and alive(sp) then
				T.waiting[id] = true
				if EEex_Sprite_GetLocalInt(sp, 'SQWAITQ') == 0 then pcall(quietScript, sp, false)
				else pcall(setWaitVar, sp, 1) end   -- saves of v1.0.21-22: his scripts were set aside, not this global
			end
		end
	end
	local okw, ew = pcall(watchWaiting, party, now)
	if not okw then T.lastError = tostring(ew) end
	pcall(T.respace, party, now)
	-- While a dialogue runs (the ex-members' own leaving dialogues, another one being asked) the 60 s don't count:
	-- with two members sent away together (Tweaks Anthology's separate NPC pairs: Jaheira and Khalid), the second one
	-- waited through both dialogues and was forgotten before his turn (Jarno, G3, 2026-10-27).
	if inDialog() or T.asking then
		for id in pairs(T.pending) do T.pending[id] = now end
		return
	end
	local leader = EEex_Sprite_GetInPortrait(0)
	if not leader then return end
	for id, since in pairs(T.pending) do
		local o = EEex_GameObject_Get(id)
		local sp = o and o.m_objectType == 49 and EEex_GameObject_CastUserType(o)
		if not sp or party[id] or now - since > 60000 then
			T.pending[id] = nil
		elseif now - since > 800 and sp.m_curAction.m_actionID == 0 then
			local dx, dy = sp.m_pos.x - leader.m_pos.x, sp.m_pos.y - leader.m_pos.y
			T.tries[id] = (T.tries[id] or 0) + 1
			if not EEex_UDEqual(sp.m_pArea, leader.m_pArea) or dx * dx + dy * dy > T.NEAR * T.NEAR or T.tries[id] > 5 then
				T.pending[id], T.tries[id] = nil, nil
			else
				-- he stays pending until the question really opens (SQWait_Asking): a leaving dialogue's last
				-- actions (ChangeAIScript("",DEFAULT) in Khalid's and Jaheira's) can clear his queue right after
				-- (Jarno, G3, 2026-10-27: both sent away, neither asked)
				T.asking, T.askedAt = id, now
				EEex_Action_QueueResponseStringOnAIBase('StartDialogOverride("SQKICK",Player1)', sp)
				return
			end
		end
	end
end

function SQWait_Tick()
	if not T.ENABLED then return false end
	local now = Infinity_GetClockTicks()
	if T.next and now < T.next then return false end
	T.next = now + T.PERIOD
	-- a question that never opened (its queue cleared, blocked): asked again 4 s later (5 tries, then forgotten)
	if T.asking and not inDialog() and now - (T.askedAt or now) > 4000 then T.asking = nil end
	local ok, err = pcall(tick)
	if not ok then T.lastError = tostring(err) end
	return false
end

local function pushTick()
	if not Infinity_IsMenuOnStack('SQWAIT_TICK') then Infinity_PushMenu('SQWAIT_TICK') end
end

if not T.listenersAdded then
	T.listenersAdded = true
	EEex_Menu_AddMainFileLoadedListener(function() EEex_Menu_LoadFile('SQWAIT') end)
	EEex_Sprite_AddLoadedListener(function() pcall(pushTick) end)
	EEex_GameState_AddInitializedListener(pushTick)
	EEex_Menu_AddAfterMainFileReloadedListener(pushTick)
	-- a reload: the party seen last belongs to the old session
	EEex_Sprite_AddLoadedListener(function() T.last, T.pending, T.tries, T.asking, T.campSeen = nil, {}, {}, nil, nil end)
	-- (each loaded sprite: the tick quiets the waiting ex-members among them)
	EEex_Sprite_AddLoadedListener(function(sp) pcall(function() T.loaded[sp.m_id] = true end) end)
end
