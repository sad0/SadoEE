-- Regression check for issue #36 (Bard Song that never ends with Bardic Wonders' song tweak): a forced cast at oneself
-- (opcode 146 mode 0 in the song spell) ends the song / shaman dance under lasting modes, as in the game; nothing
-- else changes. Run from the repository root:  lua5.1 tests/mode_self_end.lua   (or luajit)
local stub
stub = setmetatable({}, { __call = function() return stub end, __index = function() return stub end,
	__newindex = function() end, __concat = function() return '' end })
local listeners = {}
setmetatable(_G, { __index = function(_, k)
	if k:match('^EEex') or k:match('^Infinity') or k:match('^EA_') or k:match('^SQ_') then return stub end
	return nil
end })
function EEex_Action_AddSpriteStartedActionListener(f) listeners[#listeners + 1] = f end
function EEex_UDEqual(a, b) return a == b end
print = function() end
assert(pcall(loadfile('SadoEE/qol/M_SQMODE.lua')))
assert(#listeners == 1, 'one started-action listener')
local fire = listeners[1]

local failed = false
local function check(name, cond) if not cond then failed = true io.write('FAIL ', name, '\n') end end
local function sprite(id, modal) return { m_id = id, m_nModalState = modal } end
local function action(id, target) return { m_actionID = id, m_acteeID = { m_Instance = target } } end

-- lasting modes off (unknown build, no IEX): the game handles modes, nothing touched
SQMode.status = 'skipped: unknown engine build'
IEX_Features = nil
local s = sprite(7, 1) fire(s, action(113, 7)) check('no lasting modes: untouched', s.m_nModalState == 1)

for _, path in ipairs({ 'patched', 'iex' }) do
	if path == 'patched' then SQMode.status = 'patched' IEX_Features = nil
	else SQMode.status = 'skipped: unknown engine build' IEX_Features = { sadoModes = true } end
	s = sprite(7, 1) fire(s, action(113, 7)) check(path .. ': song + ForceSpell self ends', s.m_nModalState == 0)
	s = sprite(7, 5) fire(s, action(181, 7)) check(path .. ': dance + ReallyForceSpell self ends', s.m_nModalState == 0)
	s = sprite(7, 1) fire(s, action(113, 9)) check(path .. ': ForceSpell at another keeps', s.m_nModalState == 1)
	s = sprite(7, 1) fire(s, action(31, 7)) check(path .. ': Spell() self keeps', s.m_nModalState == 1)
	s = sprite(7, 1) fire(s, action(3, 9)) check(path .. ': attack keeps', s.m_nModalState == 1)
	s = sprite(7, 3) fire(s, action(113, 7)) check(path .. ': stealth keeps', s.m_nModalState == 3)
	s = sprite(7, 4) fire(s, action(113, 7)) check(path .. ': turn undead keeps', s.m_nModalState == 4)
	SQMode.SELF_END = false
	s = sprite(7, 1) fire(s, action(113, 7)) check(path .. ': switch off keeps', s.m_nModalState == 1)
	SQMode.SELF_END = true
end
io.write(failed and 'FAILED\n' or 'OK: forced casts at oneself end song / dance only\n')
os.exit(failed and 1 or 0)
