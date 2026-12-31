--[[
SadoEE engine crash guards (requires EEex; Windows x64 BG2:EE / EET Baldur.exe v2.6.6.0 and v2.7.3.0).
Loaded by EEex at startup for any SadoEE component, independent of the party patch (#40).

Rest crash with a null spell effect (SadoEE #43, TobiBerserk 2026-12-16, crash 0xC0000005 at 0x140364209 on 2.6.6.0):
CGameSprite::PartyHeal (resting with someone wounded) and CGameSprite::CalculateHealingPotential (multiplayer
host rest) look at every effect of the caster's spells for an opcode-17 heal. When no ability of a spell is usable
at the caster's level (an innate whose only ability needs level 2, like BuffBot's old F12 innates BFBTxx), the
ability index is 255 and CSpell::GetAbilityEffect returns NULL; the inlined test then reads [NULL + 0x10]
(cmp dword [rax+0x10], 0x11 / jne notHeal) and the game crashes, on every rest of that save.
Two guards per spell loop (5 loops per function, 20 sites):
- index: a spell whose ability index is 255 leaves its effects loop at once, like a spell without effects. The
  binary never resets pAbility, so without this the effect count is read from the previous spell's ability or
  from stack garbage;
- effect: the opcode-17 test becomes "test rax, rax / jz next / cmp dword [rax+0x10], 0x11 / jne notHeal", where
  "next" is the instruction after the "not a heal" branch's delete (it deletes without a NULL test too): any NULL
  effect is skipped like an effect that does not heal.
Every site and every "not a heal" branch is checked byte for byte first: another build, or code patched by
someone else, = nothing written and one [PSXP7] line in the log.
--]]

SADOFX = SADOFX or {}
local Z = SADOFX

-- { site, length, original bytes, "not a heal" branch, next instruction after its delete, that branch's bytes }
Z.HEAL_SITES = {
	['2.7.3.0'] = {
		{ 0x140364849, 10, '837810110f858b000000', 0x1403648DE, 0x1403648EC, '4c8b00ba01000000488bc841ff10' }, -- PartyHeal (innates)
		{ 0x140364CD5, 6, '83781011752a', 0x140364D05, 0x140364D12, '488b03ba01000000488bcbff10' }, -- PartyHeal
		{ 0x140364FA6, 10, '837810110f85a0000000', 0x140365050, 0x14036505D, '488b03ba01000000488bcbff10' }, -- PartyHeal
		{ 0x140365428, 6, '83781011752a', 0x140365458, 0x140365465, '488b03ba01000000488bcbff10' }, -- PartyHeal
		{ 0x1403656E5, 10, '837810110f85a0000000', 0x14036578F, 0x14036579C, '488b03ba01000000488bcbff10' }, -- PartyHeal
		{ 0x14034B187, 6, '837810117524', 0x14034B1B1, 0x14034B1BE, '488b03ba01000000488bcbff10' }, -- CalculateHealingPotential
		{ 0x14034B436, 6, '837810117516', 0x14034B452, 0x14034B45F, '488b03ba01000000488bcbff10' }, -- CalculateHealingPotential
		{ 0x14034B6B6, 6, '837810117524', 0x14034B6E0, 0x14034B6ED, '488b03ba01000000488bcbff10' }, -- CalculateHealingPotential
		{ 0x14034B965, 6, '837810117516', 0x14034B981, 0x14034B98E, '488b03ba01000000488bcbff10' }, -- CalculateHealingPotential
		{ 0x14034BBC5, 6, '837810117525', 0x14034BBF0, 0x14034BBFB, '488b03418bd4488bcbff10' }, -- CalculateHealingPotential
	},
	['2.6.6.0'] = {
		{ 0x140364209, 10, '837810110f858b000000', 0x14036429E, 0x1403642AC, '4c8b00ba01000000488bc841ff10' }, -- PartyHeal (innates)
		{ 0x140364695, 6, '83781011752a', 0x1403646C5, 0x1403646D2, '488b03ba01000000488bcbff10' }, -- PartyHeal
		{ 0x140364966, 10, '837810110f85a0000000', 0x140364A10, 0x140364A1D, '488b03ba01000000488bcbff10' }, -- PartyHeal
		{ 0x140364DE8, 6, '83781011752a', 0x140364E18, 0x140364E25, '488b03ba01000000488bcbff10' }, -- PartyHeal
		{ 0x1403650A5, 10, '837810110f85a0000000', 0x14036514F, 0x14036515C, '488b03ba01000000488bcbff10' }, -- PartyHeal
		{ 0x14034AB47, 6, '837810117524', 0x14034AB71, 0x14034AB7E, '488b03ba01000000488bcbff10' }, -- CalculateHealingPotential
		{ 0x14034ADF6, 6, '837810117516', 0x14034AE12, 0x14034AE1F, '488b03ba01000000488bcbff10' }, -- CalculateHealingPotential
		{ 0x14034B076, 6, '837810117524', 0x14034B0A0, 0x14034B0AD, '488b03ba01000000488bcbff10' }, -- CalculateHealingPotential
		{ 0x14034B325, 6, '837810117516', 0x14034B341, 0x14034B34E, '488b03ba01000000488bcbff10' }, -- CalculateHealingPotential
		{ 0x14034B585, 6, '837810117525', 0x14034B5B0, 0x14034B5BB, '488b03418bd4488bcbff10' }, -- CalculateHealingPotential
	},
}

-- { site (add idx, 0xff / xor j, j), length, original bytes, index register, the loop's exit (= no effects),
--   bytes from the site's end to the exit jump (cmp count, [pAbility + 0x1e] / jae exit) }
Z.INDEX_SITES = {
	['2.7.3.0'] = {
		{ 0x14036481C, 6, '4080c7ff32db', 'dil', 0x140364977, '33c9663b481e0f8349010000' }, -- PartyHeal
		{ 0x140364CA3, 7, '4080c7ff4032f6', 'dil', 0x140364E9E, '663b581e0f83ea010000' }, -- PartyHeal
		{ 0x140364F71, 7, '4080c7ff4032f6', 'dil', 0x1403650F4, '663b581e0f8372010000' }, -- PartyHeal
		{ 0x1403653FE, 7, '4080c7ff4032f6', 'dil', 0x1403655ED, '663b581e0f83de010000' }, -- PartyHeal
		{ 0x1403656B0, 7, '4080c7ff4032f6', 'dil', 0x14036583A, '663b581e0f8379010000' }, -- PartyHeal
		{ 0x14034B15A, 7, '4080c6ff4032ff', 'sil', 0x14034B1D8, '66413b5d1e7370' }, -- CalculateHealingPotential
		{ 0x14034B40B, 7, '4080c6ff4032ff', 'sil', 0x14034B48F, '66413b5d1e7376' }, -- CalculateHealingPotential
		{ 0x14034B688, 7, '4080c6ff4032ff', 'sil', 0x14034B706, '66453b7d1e7370' }, -- CalculateHealingPotential
		{ 0x14034B939, 7, '4080c6ff4032ff', 'sil', 0x14034B9BE, '66413b5d1e0f8373000000' }, -- CalculateHealingPotential
		{ 0x14034BB99, 7, '4080c6ff4032ff', 'sil', 0x14034BC14, '66453b7d1e736d' }, -- CalculateHealingPotential
	},
	['2.6.6.0'] = {
		{ 0x1403641DC, 6, '4080c7ff32db', 'dil', 0x140364337, '33c9663b481e0f8349010000' }, -- PartyHeal
		{ 0x140364663, 7, '4080c7ff4032f6', 'dil', 0x14036485E, '663b581e0f83ea010000' }, -- PartyHeal
		{ 0x140364931, 7, '4080c7ff4032f6', 'dil', 0x140364AB4, '663b581e0f8372010000' }, -- PartyHeal
		{ 0x140364DBE, 7, '4080c7ff4032f6', 'dil', 0x140364FAD, '663b581e0f83de010000' }, -- PartyHeal
		{ 0x140365070, 7, '4080c7ff4032f6', 'dil', 0x1403651FA, '663b581e0f8379010000' }, -- PartyHeal
		{ 0x14034AB1A, 7, '4080c6ff4032ff', 'sil', 0x14034AB98, '66413b5d1e7370' }, -- CalculateHealingPotential
		{ 0x14034ADCB, 7, '4080c6ff4032ff', 'sil', 0x14034AE4F, '66413b5d1e7376' }, -- CalculateHealingPotential
		{ 0x14034B048, 7, '4080c6ff4032ff', 'sil', 0x14034B0C6, '66453b7d1e7370' }, -- CalculateHealingPotential
		{ 0x14034B2F9, 7, '4080c6ff4032ff', 'sil', 0x14034B37E, '66413b5d1e0f8373000000' }, -- CalculateHealingPotential
		{ 0x14034B559, 7, '4080c6ff4032ff', 'sil', 0x14034B5D4, '66453b7d1e736d' }, -- CalculateHealingPotential
	},
}

local function hexBytes(s)
	local out = {}
	for i = 1, #s, 2 do out[#out + 1] = tonumber(s:sub(i, i + 1), 16) end
	return out
end

local function bytesAt(addr, hex)
	for i, b in ipairs(hexBytes(hex)) do
		if EEex_ReadU8(addr + i - 1) ~= b then return false end
	end
	return true
end

local function le32(v)
	if v < 0 then v = v + 2 ^ 32 end
	local out = {}
	for i = 1, 4 do out[i] = v % 256 v = math.floor(v / 256) end
	return out
end

local function append(t, bytes) for _, b in ipairs(bytes) do t[#t + 1] = b end end

-- The build whose every site, "not a heal" branch and index site matches the running code, or nil.
local function healBuild()
	for build, sites in pairs(Z.HEAL_SITES) do
		local idx, ok = Z.INDEX_SITES[build], true
		for _, s in ipairs(sites) do
			if not bytesAt(s[1], s[3]) or not bytesAt(s[4], s[6]) then ok = false break end
		end
		for _, s in ipairs(ok and idx or {}) do
			if not bytesAt(s[1], s[3]) or not bytesAt(s[1] + s[2], s[6]) then ok = false break end
		end
		if ok then return build, sites, idx end
	end
end

local function jumpTo(site, len, stub)
	local jump = { 0xE9 }
	append(jump, le32(stub - (site + 5)))
	for _ = 6, len do jump[#jump + 1] = 0x90 end
	return jump
end

-- test rax, rax / jz next / cmp dword [rax+0x10], 0x11 / jne notHeal / jmp back
local function healStub(s)
	local site, len, target, nextAddr = s[1], s[2], s[4], s[5]
	local stub = EEex_AllocNear(32)
	local code = { 0x48, 0x85, 0xC0 }
	append(code, { 0x0F, 0x84 }) append(code, le32(nextAddr - (stub + #code + 4)))
	append(code, { 0x83, 0x78, 0x10, 0x11 })
	append(code, { 0x0F, 0x85 }) append(code, le32(target - (stub + #code + 4)))
	append(code, { 0xE9 }) append(code, le32(site + len - (stub + #code + 4)))
	for i, b in ipairs(code) do EEex_WriteU8(stub + i - 1, b) end
	return jumpTo(site, len, stub)
end

-- add idx, 0xff / xor j, j (the original bytes) / cmp idx, 0xff / je exit / jmp back: a spell with no usable ability
-- leaves its effects loop before the effect count is read from pAbility (a stale or never-set pointer then).
local function indexStub(s)
	local site, len, orig, reg, exit = s[1], s[2], s[3], s[4], s[5]
	local stub = EEex_AllocNear(32)
	local code = hexBytes(orig)
	append(code, { 0x40, 0x80, reg == 'dil' and 0xFF or 0xFE, 0xFF })
	append(code, { 0x0F, 0x84 }) append(code, le32(exit - (stub + #code + 4)))
	append(code, { 0xE9 }) append(code, le32(site + len - (stub + #code + 4)))
	for i, b in ipairs(code) do EEex_WriteU8(stub + i - 1, b) end
	return jumpTo(site, len, stub)
end

function SADOFX_HealGuard()
	if Z.healDone then return true, Z.healDone end
	if type(EEex_AllocNear) ~= 'function' or type(EEex_ReadU8) ~= 'function' then return false, 'EEex functions missing' end
	local build, sites, idx = healBuild()
	if not build then
		print('[PSXP7] heal guard (SadoEE #43): unknown build or code already patched, nothing written')
		return false, 'unknown build'
	end
	EEex_DisableCodeProtection()
	local todo = {} -- stubs first, unreachable until the jumps exist
	for _, s in ipairs(sites) do todo[#todo + 1] = { s[1], healStub(s) } end
	for _, s in ipairs(idx) do todo[#todo + 1] = { s[1], indexStub(s) } end
	for _, t in ipairs(todo) do
		for k, b in ipairs(t[2]) do EEex_WriteU8(t[1] + k - 1, b) end
	end
	EEex_EnableCodeProtection()
	Z.healDone = build
	print('[PSXP7] heal guard (SadoEE #43): ' .. #todo .. ' sites patched on ' .. build)
	return true, build
end

local ok, err = pcall(SADOFX_HealGuard)
if not ok then print('[PSXP7] heal guard (SadoEE #43) error: ' .. tostring(err)) end
