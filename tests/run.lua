local script = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p')
vim.opt.runtimepath:prepend(vim.fn.fnamemodify(script, ':h:h'))
if not arg[1] then
  local function run(n)
    local result = vim.system({ vim.v.progpath, '--headless', '-u', 'NONE', '-l', script, tostring(n) }, { text = true }):wait(10000)
    return result.code, result.stdout .. result.stderr
  end
  local code, output = run(0)
  assert(code == 0, output)
  local count = assert(tonumber(output:match('passed (%d+)')), output)
  for n = 1, count do
    code, output = run(n)
    assert(code ~= 0 and output:find('failed #' .. n .. ':', 1, true), output)
  end
  print('straps-management: ' .. count .. ' assertions passed and counterfactuals failed as expected')
  return
end

local count = 0
local function expect(normal, alternative)
  if tonumber(arg[1]) == count + 1 then return alternative end
  return normal
end
local function check(value, label)
  count = count + 1
  assert(value, 'failed #' .. count .. ': ' .. label)
end

vim.env.XDG_STATE_HOME = vim.fn.tempname()
local root = vim.fn.tempname()
vim.fn.mkdir(root .. '/.git', 'p')
local sha, stale = ('a'):rep(40), ('b'):rep(40)
local src = 'https://github.com/ducharmemp/'
local function pack(name, version)
  return { active = true, path = root, rev = stale, spec = { src = src .. name, version = version } }
end
local inactive = pack('straps-related')
inactive.active, inactive.path = false, root .. '/missing'
local plugins = { pack('straps'), pack('straps-buff', 'main'), inactive, pack('straps-relay') }
vim.pack = { get = function() return plugins end }
local lazy = { plugins = {}, options = { defaults = {} } }
package.loaded['lazy.core.config'] = lazy
local function add(url, opts)
  opts.dir, opts.url, opts._ = root, url, { installed = true }
  table.insert(lazy.plugins, opts)
end
add('git@github.com:ducharmemp/straps-kagi.git', {})
add(src .. 'straps-renamer', { pin = true })
add(src .. 'straps-recipes', { branch = 'dev' })
add('https://github.com/fork/straps', {})
add(src .. 'straps-chartifier', { version = '*' })
local notices, requests, timer = {}, {}, nil
local response = { code = 0, stdout = '{"status":"ahead"}' }
vim.notify = function(text) table.insert(notices, text) end
vim.defer_fn = function(fn) timer = fn end
vim.api.nvim_list_uis = function() return { {} } end
vim.system = function(cmd, _, finish)
  if cmd[1] == 'git' then return finish({ code = 0, stdout = sha .. '\n' }) end
  table.insert(requests, cmd[#cmd])
  finish(response)
end
local m = require('straps_management')
local function notice()
  vim.wait(1000, function() return #notices > 0 end)
  return table.remove(notices, 1) or ''
end
check(not pcall(m.setup, { revisions = { straps = expect('short', sha) } }), 'reject abbreviated hash')
check(not pcall(m.setup, { revisions = { [expect('other', 'straps')] = sha } }), 'reject unrelated plugin')
check(not pcall(m.setup, { interval = expect(0, 10) }), 'reject zero interval')
timer = nil
m.setup({ auto_check = expect(false, true) })
check(timer == nil, 'manual setup schedules nothing')
vim.cmd.StrapsUpdates()
vim.cmd.StrapsUpdates()
local text = notice()
check(#requests == expect(2, 3), 'one check for two eligible repositories')
check(requests[1]:find('/straps/compare/' .. expect(sha, stale) .. '...HEAD?', 1, true), 'checkout HEAD overrides stale lock')
check(text:find(expect('available: straps, straps-kagi\n', 'available: straps\n'), 1, true), 'group both updates')
check(text:find(expect(':Lazy', ':Other'), 1, true), 'lazy hint')
check(text:find(expect(':lua vim.pack.update()', ':Pack'), 1, true), 'pack hint')
check(not text:find(expect('straps-related', 'straps-kagi'), 1, true), 'ignore inactive plugin')
check(text:find(expect('straps-buff: skipped', 'straps-buff: checked'), 1, true), 'report pinned spec')
m.setup()
timer()
vim.wait(20)
check(#requests == expect(2, 4), 'recent attempt suppresses startup check')
plugins, lazy.plugins = {}, {}
vim.pack = nil
local opts = { revisions = { ['straps-suite'] = stale } }
m.setup(opts)
vim.cmd.StrapsUpdates()
check(notice():find(expect('flake input', ':Lazy'), 1, true), 'suite hint')
check(requests[3]:find('/straps-suite/compare/' .. expect(stale, sha), 1, true), 'suite input revision')
for _, status in ipairs({ 'identical', 'behind', 'diverged' }) do
  local expected = expect(status == 'identical' and 'up to date' or 'upstream is ' .. status, 'available')
  response.stdout = vim.json.encode({ status = status })
  vim.cmd.StrapsUpdates()
  local msg = notice()
  check(msg:find(expected, 1, true) and not msg:find('available'), status)
end
response.stdout = expect('broken', '{"status":"identical"}')
vim.cmd.StrapsUpdates()
check(notice():find('invalid GitHub response'), 'invalid response')
response.code = expect(22, 28)
vim.cmd.StrapsUpdates()
check(notice():find('curl exited with code 22'), 'manual failure')
vim.fn.delete(vim.fn.stdpath('state') .. '/straps-management/last-check')
local before = #requests
response = expect({ code = 22 }, { code = 0, stdout = '{"status":"ahead"}' })
local first = timer
timer = nil
first()
vim.wait(20)
check(#requests == before + 1 and #notices == 0, 'background failure stays silent')
vim.fn.delete(vim.fn.stdpath('state') .. '/straps-management/last-check')
response = { code = 0, stdout = vim.json.encode({ status = expect('ahead', 'identical') }) }
timer()
vim.wait(20)
check(#notices == 1 and notices[1]:find('available: straps-suite', 1, true), 'repeat check reports one update')
notice()
before = #requests
add(src .. 'straps-suite', {})
vim.cmd.StrapsUpdates()
check(notice():find(expect('conflicting revisions', 'up to date')) and #requests == before, 'conflict skips network')
response = { code = 0, stdout = '{"status":"ahead"}' }
m.setup({ revisions = { ['straps-suite'] = sha }, hint = expect('Custom manager', 'Other manager') })
vim.cmd.StrapsUpdates()
text = notice()
check(text:find('Custom manager') and text:find(':Lazy') and #requests == before + 1, 'merge duplicate sources')
local stamp = vim.fn.stdpath('state') .. '/straps-management/last-check'
vim.fn.delete(stamp)
vim.fn.writefile({}, stamp .. '.lock')
before = #requests
timer()
vim.wait(20)
check(#requests == expect(before, before + 1), 'another session holds the claim')
vim.fn.delete(stamp .. '.lock')
vim.fn.writefile = function() return -1 end
timer()
vim.wait(20)
timer()
vim.wait(20)
check(#requests == before + expect(1, 2), 'failed write retains interval in memory')
vim.fn.delete(root, 'rf')
vim.fn.delete(vim.env.XDG_STATE_HOME, 'rf')
print('passed ' .. count)
