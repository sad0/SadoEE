--[[
SadoEE - NPCs catch up when they join (John 2026-12-02, SiriusVI87's request, GitHub issue #4).

When a creature joins the party (or joins it again), its XP is raised to the protagonist's (100 %) or to 90 % of it.
Never lowered, and nothing else is touched: the game's level-up screens then raise it, so the player still makes
every level-up choice. The protagonist = the first party member (m_characters[0], join order), not the first
portrait, so reordering the portraits changes nothing.

Setting: the SadoEE options page, section Party, Join level (Off / 90 % / 100 %, Off by default: Baldur.lua
[SadoQoL] 'Join Level'). The page writes it into SQJoin.MODE; read again on each join.

XP a member traded away stays traded (1.0.25.2): XP Exchange 1.7.6 counts it on the member (local SY#XPSPT; all of
his XP given up for a new class: local SY#XPRST), and it is left out of the XP he is raised to.

Members already in the party when a game is loaded (or an area is read) are only noted: an NPC is raised when he
joins, not on load.
EEex only (no engine patch). Tuning live from the EEex console, e.g.  SQJoin.MODE = 2   SQJoin.EVERY = 250
--]]

SQJoin = SQJoin or {}
local T = SQJoin

T.MODE = T.MODE or 0            -- 0 off, 1 = 90 %, 2 = 100 % (SQOPT_JoinLevel)
T.EVERY = T.EVERY or 500        -- ms between two looks at the party
T.SHARE = { [1] = 0.9, [2] = 1.0 }
T.known = T.known or nil        -- ids of the members seen at the last look (nil = not looked yet since the load)
T.last = T.last or 0
T.xp = T.xp or {}               -- id -> XP at the last look (what a member held before he gave it all up)

local function sprite(id)
	if not id or id == -1 then return nil end
	local o = EEex_GameObject_Get(id)
	return o and EEex_GameObject_CastUserType(o) or nil
end

-- The party's ids: join order (m_characters) and portraits. Big party (#40, PSXP7) moves both arrays; without it the
-- game's own 6 entries.
local function party()
	if PSXP7_Party then
		local ok, p = pcall(PSXP7_Party)
		if ok and p then
			local ids = {}
			for i = 0, math.min(p.count, p.size) - 1 do
				if p.portraits[i] and p.portraits[i] ~= -1 then ids[#ids + 1] = p.portraits[i] end
			end
			return ids, sprite(p.chars[0])
		end
	end
	local ids, first = {}, nil
	for i = 0, 5 do
		local sp = EEex_Sprite_GetInPortrait(i)
		if sp then ids[#ids + 1] = sp.m_id end
	end
	local ok, id = pcall(function() return EEex_EngineGlobal_CBaldurChitin.m_pObjectGame.m_characters:get(0) end)
	if ok then first = sprite(id) end
	return ids, first or EEex_Sprite_GetInPortrait(0)
end

local function mode()
	if SQOpt_Value and EEex_Options_Get and EEex_Options_Get('SQOPT_JoinLevel') then
		local ok, v = pcall(SQOpt_Value, 'JoinLevel')
		if ok and tonumber(v) then return tonumber(v) end
	end
	return T.MODE
end

-- Base stats written by hand stay out of the derived ones (record screen, level-up button) until the effect list runs
-- again (the same as the respec, M_SQRESP.lua): an instant no-op effect makes the engine rebuild them.
local function refreshStats(sp)
	EEex_GameObject_ApplyEffect(sp, { effectID = 0, durationType = 0, duration = 0, effectAmount = 0,
		sourceID = sp.m_id, sourceTarget = sp.m_id })
end

local function traded(sp) return math.max(0, EEex_Sprite_GetLocalInt(sp, 'SY#XPSPT')) end

-- All XP given up for a new class: the amount is what he held at the last look.
local function noteGivenUp(sp)
	if EEex_Sprite_GetLocalInt(sp, 'SY#XPRST') ~= 1 or not T.xp[sp.m_id] then return end
	EEex_Sprite_SetLocalInt(sp, 'SY#XPSPT', traded(sp) + math.max(0, T.xp[sp.m_id] - sp.m_baseStats.m_xp))
	EEex_Sprite_SetLocalInt(sp, 'SY#XPRST', 0)
end

local function catchUp(sp, hero, share)
	if not sp or not hero or sp.m_id == hero.m_id then return end
	if EEex_Sprite_GetLocalInt(sp, 'SY#XPRST') == 1 then return end     -- gave up an unknown amount: stays as he is
	local xp = hero.m_baseStats.m_xp
	-- the share of all the protagonist earned, less what this member traded; never above the share of what he holds
	local target = math.floor(math.min(xp * share, (xp + traded(hero)) * share - traded(sp)))
	local loan = EEex_Sprite_GetLocalInt(sp, 'SQRESPLN')     -- lent by the respec, taken back later (M_SQRESP.lua)
	if sp.m_baseStats.m_xp - loan >= target then return end
	sp.m_baseStats.m_xp = target + loan
	pcall(refreshStats, sp)
end

-- Runs every frame (the menu's enabled check); looks at the party twice a second.
function SQJoin_Tick()
	local now = Infinity_GetClockTicks()
	if now - T.last < T.EVERY then return false end
	T.last = now
	local ok, ids, hero = pcall(party)
	if not ok then return false end
	local seen = {}
	for _, id in ipairs(ids) do seen[id] = true end
	local share = T.SHARE[mode()]
	if T.known and share and hero then
		for _, id in ipairs(ids) do
			if not T.known[id] then pcall(catchUp, sprite(id), hero, share) end
		end
	end
	local xp = {}
	for _, id in ipairs(ids) do
		local sp = sprite(id)
		if sp then
			if T.known and T.known[id] then pcall(noteGivenUp, sp) end
			xp[id] = sp.m_baseStats.m_xp
		end
	end
	T.xp = xp
	T.known = seen
	return false
end

local function pushTick()
	if not Infinity_IsMenuOnStack('SQJOIN_TICK') then Infinity_PushMenu('SQJOIN_TICK') end
end

if not T.listenersAdded then
	T.listenersAdded = true
	EEex_Menu_AddMainFileLoadedListener(function() EEex_Menu_LoadFile('SQJOIN') end)
	-- a loaded game: its members are noted at the next look, not raised
	EEex_GameState_AddInitializedListener(function() T.known = nil pcall(pushTick) end)
	-- a creature read from a save or an area file (a game loaded, an area entered): the party is noted again at the
	-- next look, so a whole loaded party does not count as joining (an NPC that joins later is still raised)
	EEex_Sprite_AddLoadedListener(function() T.known = nil pcall(pushTick) end)
	EEex_Menu_AddAfterMainFileReloadedListener(pushTick)
end
