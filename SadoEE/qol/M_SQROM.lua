--[[
SadoEE - Romances: any gender or race, several at once (John 2026-12-05, Kalros's request on G3).
Spec: SadoEE repo, docs/SPEC_MULTI_ROMANCE.md. Install side: romance/sq_romance.tpa.

The switch is kept in the save: the global SQ_ROM_VANILLA (0 = free romances, the default; 1 = the game's rules).
The patched scripts test it directly (gender / race). With "no conflicts" (#29), the romanced NPCs' tests on the
other romances go through SQRom_Cmp, and ending another romance through SQRom_End.
Options page: section Party, line Free romances (per save, like Big Party XP).
EEex only (no engine patch). From the EEex console:  SQRom_SetMode(0)  SQRom_Mode()
--]]

SQRom = SQRom or {}
local T = SQRom

T.VAR = 'SQ_ROM_VANILLA'

local function getInt(name)
	local ok, v = pcall(EEex_GameState_GetGlobalInt, string.upper(name))
	return ok and tonumber(v) or 0
end

-- 1 = free romances (any gender or race; with #29, no conflicts), 0 = the game's rules
function SQRom_Mode()
	return getInt(T.VAR) == 1 and 0 or 1
end
function SQRom_SetMode(m)
	pcall(EEex_GameState_SetGlobalInt, T.VAR, m == 0 and 1 or 0)
end
function SQRom_Free() return SQRom_Mode() == 1 end

-- SQRomV.Name == 'Name': lets the dialogue chunks name a variable without quotes (the game drops quotes ', spaces
-- and "=" from dialogue triggers and actions before compiling them, SadoEE #58).
SQRomV = SQRomV or setmetatable({}, { __index = function(_, k) return k end })

-- A romanced NPC's test on another romance (#29): while free romances are on, a romance in progress (1 or 2)
-- reads as not started (0), so no rivalry talk starts and no "the other one" branch is taken.
function SQRom_Cmp(name, op, n)
	local v = getInt(name)
	if SQRom_Free() and (v == 1 or v == 2) then v = 0 end
	if op == 'GT' then return v > n end
	if op == 'LT' then return v < n end
	return v == n
end

-- A dialogue that ends another romance (#29): only with the switch off.
function SQRom_End(name)
	if not SQRom_Free() then pcall(EEex_GameState_SetGlobalInt, string.upper(name), 3) end
end
