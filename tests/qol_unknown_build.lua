-- Regression check: SadoQoL's engine patches on an unknown engine build (Linux under IEX: SQ_Addr gives nil).
-- Each patch must stay off with 'skipped: unknown engine build' and never read engine memory.
-- Run from the repository root:  lua5.1 tests/qol_unknown_build.lua   (or luajit; the stubs hang under lua5.4)
local stub
stub = setmetatable({}, { __call = function() return stub end, __index = function() return stub end,
	__newindex = function() end, __concat = function() return '' end })
setmetatable(_G, { __index = function(_, k)
	if k:match('^EEex') or k:match('^Infinity') or k:match('^EA_') then return stub end
	return nil
end })
IEX_Features = { platform = 'linux64', nativeHooks = {} }
-- M_SQMODE.lua patches once the game state is initialized (since v1.0.18, #32): keep its listener and fire it below
local initListeners = {}
function EEex_GameState_AddInitializedListener(f) initListeners[#initListeners + 1] = f end
local reads = 0
function EEex_ReadU8(a) reads = reads + 1 if a == nil then error('read at nil') end return 0 end
local logs = {}
print = function(s) logs[#logs + 1] = tostring(s) end

local files = { 'qol/M_SQ0BLD', 'qol/M_SQAMMO', 'qol/M_SQCHST', 'qol/M_SQATKM', 'qol/M_SQKEEP', 'qol/M_SQFOOT',
	'qol/M_SQMODE', 'camp/M_SQCAMP', 'camp/M_SQRESP' }
local failed = false
for _, f in ipairs(files) do
	local chunk, e = loadfile('SadoEE/' .. f .. '.lua')
	local ok, err = chunk ~= nil, e
	if chunk then ok, err = pcall(chunk) end
	if not ok then failed = true io.write('FAIL load ', f, ': ', tostring(err), '\n') end
end
for _, f in ipairs(initListeners) do
	local ok, err = pcall(f)
	if not ok then failed = true io.write('FAIL init listener: ', tostring(err), '\n') end
end
local skipped = 0
for _, l in ipairs(logs) do
	if l:find('error:') then failed = true io.write('FAIL ', l, '\n') end
	if l:find('skipped: unknown engine build', 1, true) then skipped = skipped + 1 end
end
if reads > 0 then failed = true io.write('FAIL engine reads: ', reads, '\n') end
if skipped ~= 9 then failed = true io.write('FAIL expected 9 skipped patches, got ', skipped, '\n') end
io.write(failed and 'FAILED\n' or 'OK: 9 patches skipped, no engine read\n')
os.exit(failed and 1 or 0)
