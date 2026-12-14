-- Regression check (#40 big party, TobiBerserk 2026-12-14): when the engine patch does not dispatch Player7..Player32
-- (OBJECT.IDS 160-185: unknown build, patch off), they must resolve to nothing, never to "Myself" (the engine's and
-- EEex's fallback for an unknown object id). Other unknown ids still go to EEex's own handler.
-- Run from the repository root:  luajit tests/p7_unknown_object.lua   (or lua5.1)
local stub
stub = setmetatable({}, { __call = function() return stub end, __index = function() return stub end,
	__newindex = function() end, __concat = function() return '' end })
setmetatable(_G, { __index = function(_, k)
	if k:match('^EEex') or k:match('^Infinity') or k:match('^C%u') then return stub end
	return nil
end })
print = function() end

-- EEex's hook, as EEex_Object.lua defines it (only the parts the wrapper uses)
EEex_Object_Hook_OnEvaluatingUnknown_ReturnType = { HANDLED_CONTINUE = 0, HANDLED_DONE = 1, UNHANDLED = 2 }
CAIObjectType = { NOONE = 'NOONE' }
local eeexCalls = 0
function EEex_Object_Hook_OnEvaluatingUnknown(decodingAIType, caller, i, curAIType)
	eeexCalls = eeexCalls + 1
	return EEex_Object_Hook_OnEvaluatingUnknown_ReturnType.UNHANDLED
end

local chunk, e = loadfile('SadoEE/M_PSXP7.lua')
if not chunk then io.write('FAIL load: ', tostring(e), '\n') os.exit(1) end
local ok, err = pcall(chunk)
if not ok then io.write('FAIL run: ', tostring(err), '\n') os.exit(1) end

local function decode(id)
	local t = { set = nil, m_SpecialCase = { get = function(_, i) return id end } }
	function t:Set(v) self.set = v end
	local r = EEex_Object_Hook_OnEvaluatingUnknown(t, nil, 0, {})
	return r, t.set
end

local failed = false
for id = 160, 185 do
	local r, set = decode(id)
	if r ~= 1 or set ~= 'NOONE' then failed = true io.write('FAIL id ', id, ': ', tostring(r), ' ', tostring(set), '\n') end
end
for _, id in ipairs({ 115, 118, 159, 186, 200 }) do
	local before = eeexCalls
	local r, set = decode(id)
	if r ~= 2 or set ~= nil or eeexCalls ~= before + 1 then failed = true io.write('FAIL id ', id, ' not left to EEex\n') end
end
-- loading the file again (the engine reloads M_ files with the UI) must not wrap twice
pcall(chunk)
local before = eeexCalls
decode(115)
if eeexCalls ~= before + 1 then failed = true io.write('FAIL wrapped twice\n') end
io.write(failed and 'FAILED\n' or 'OK: Player7..Player32 resolve to nothing when unpatched, other ids left to EEex\n')
os.exit(failed and 1 or 0)
