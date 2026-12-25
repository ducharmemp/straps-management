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
vim.o.runtimepath = vim.env.VIMRUNTIME
vim.o.packpath = vim.env.VIMRUNTIME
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
check(text:find(expect('\nstraps-relay: not checked', '\nstraps-relay: skipped'), 1, true), 'name an installed plugin that is not known')
check(text:find(expect('\nstraps: not checked', '\nstraps: skipped'), 1, true), 'name a fork')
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
lazy.plugins, notices = {}, {}
for _, name in ipairs({ 'straps-tables', 'straps-everything', 'straps-precedent', 'straps-render.nvim' }) do add(src .. name, {}) end
response = { code = 0, stdout = '{"status":"ahead"}' }
m.setup({ auto_check = false })
vim.cmd.StrapsUpdates()
text = notice()
check(text:find(expect('available: straps-everything, straps-precedent, straps-render.nvim, straps-tables\n', 'available: straps-tables'), 1, true),
  'check the four added repositories')
check(vim.iter(requests):any(function(url)
  return url:find('/ducharmemp/' .. expect('straps-render.nvim', 'straps-render') .. '/compare/' .. sha, 1, true) ~= nil
end), 'request a repository with a dot in its name')
lazy.plugins = {}
add(nil, {})
lazy.plugins[1].dir = root .. '/straps-local'
vim.fn.mkdir(lazy.plugins[1].dir, 'p')
add(src .. 'straps-absent', {})
lazy.plugins[2].dir = root .. '/missing'
add(src .. 'unrelated', {})
add('https://token@example.com/fork/strapscli', {})
vim.cmd.StrapsUpdates()
text = notice()
check(text == expect('Straps update check incomplete.\nstraps-local: not checked; its source is not the HTTPS or SSH URL of a known repository',
  'No eligible Straps plugins found.'), 'name a local plugin and omit uninstalled and unrelated ones')
m.setup({ auto_check = false, revisions = { ['straps-suite'] = sha } })
lazy.plugins = {}
add('https://github.com/fork/straps-suite', {})
vim.cmd.StrapsUpdates()
text = notice()
check(text:find(expect('available: straps-suite', 'not checked'), 1, true) and not text:find('not checked', 1, true),
  'accept a revision for a fork')
lazy.plugins = {}
add('http://github.com/ducharmemp/straps-kagi', {})
vim.cmd.StrapsUpdates()
check(notice():find('\nstraps-kagi: not checked; its source is not the ' .. expect('HTTPS or SSH', 'HTTP') .. ' URL of a known repository', 1, true),
  'say why an http source is not checked')
local site = root .. '/site'
for _, name in ipairs({ 'straps-tables', 'straps-native', 'straps.dotted', 'strapscli', 'other', 'straps-suite', 'straps-managed' }) do
  vim.fn.mkdir(site .. '/pack/nix/start/' .. name .. '/after', 'p')
end
vim.uv.fs_symlink(site .. '/pack/nix/start/straps-managed', root .. '/link')
vim.o.runtimepath = site .. ',' .. vim.env.VIMRUNTIME
vim.o.packpath = vim.o.runtimepath
lazy.plugins = {}
add('https://github.com/fork/unrelated', {})
lazy.plugins[1].dir = root .. '/link'
m.setup({ auto_check = false, revisions = { ['straps-suite'] = sha } })
before = #requests
vim.cmd.StrapsUpdates()
text = notice()
local advice = '\nAdd their commits to `revisions`: see :help straps-management-revisions'
check(text:find(expect('\nNot checked, commit unknown: straps-tables' .. advice, 'commit unknown: straps-suite'), 1, true),
  'name an unmanaged known plugin and the next step')
check(text:find(expect('\nNot checked, not a known repository: straps-native, straps.dotted', 'straps-managed'), 1, true),
  'name unmanaged unknown plugins on one line')
check(not text:find(expect('straps-managed', 'straps-native'), 1, true), 'omit a directory that a manager lists')
check(#requests == before + expect(1, 4) and requests[#requests]:find('/straps-suite/', 1, true), 'request nothing for them')
lazy.plugins = {}
m.setup({ auto_check = false })
vim.cmd.StrapsUpdates()
text = notice()
check(vim.startswith(text, expect('Straps update check incomplete.\nNot checked, commit unknown: straps-suite, straps-tables' .. advice, 'No eligible')),
  'report an incomplete check when no manager lists a plugin')
for _, name in ipairs({ 'straps.nvim', 'straps-render' }) do vim.fn.mkdir(site .. '/packages/' .. name, 'p') end
vim.o.packpath = vim.env.VIMRUNTIME
vim.o.runtimepath = site .. '/packages/straps.nvim,' .. site .. '/packages/straps-render,' .. vim.env.VIMRUNTIME
vim.cmd.StrapsUpdates()
check(notice():find(expect('commit unknown: straps, straps-render.nvim\n', 'commit unknown: straps.nvim'), 1, true),
  'list Nix packages by repository name')
response = { code = 0, stdout = '{"status":"identical"}' }
for _, revisions in ipairs({ { straps = sha, ['straps-render.nvim'] = sha }, { ['straps.nvim'] = sha, ['straps-render'] = sha } }) do
  m.setup({ auto_check = false, revisions = revisions })
  before = #requests
  vim.cmd.StrapsUpdates()
  check(notice() == expect('Straps plugins are up to date.', 'Straps update check incomplete.'), 'accept both names of a Nix package')
  check(requests[before + 1]:find('/ducharmemp/' .. expect('straps/', 'straps.nvim/'), 1, true)
    and requests[before + 2]:find('/ducharmemp/' .. expect('straps-render.nvim/', 'straps-render/'), 1, true), 'request the repository names')
end
local copy = '\nNot checked, second copy on runtimepath: straps (' .. vim.fn.fnamemodify(site, ':~') .. '/packages/straps.nvim)'
for _, manager in ipairs({ 'lazy.nvim', 'vim.pack' }) do
  if manager == 'lazy.nvim' then
    add(src .. 'straps', {})
  else
    lazy.plugins = {}
    vim.pack = { get = function() return { pack('straps') } end }
  end
  response = { code = 0, stdout = '{"status":"ahead"}' }
  for _, revisions in ipairs({ {}, { ['straps-render'] = sha, straps = sha } }) do
    m.setup({ auto_check = false, revisions = revisions })
    vim.cmd.StrapsUpdates()
    text = notice()
    check(text:find('available: straps', 1, true) and text:find(copy .. expect('', 'x'), 1, true), 'name a second copy beside ' .. manager)
    check(not text:find(expect('commit unknown: straps\n', 'available'), 1, true) and not text:find('unknown: straps,', 1, true),
      'give no revisions advice for a second copy beside ' .. manager)
  end
end
vim.pack = nil
for _, entry in ipairs({ { src .. 'straps', { pin = true } }, { 'https://github.com/fork/straps', {} } }) do
  lazy.plugins = {}
  add(entry[1], vim.deepcopy(entry[2]))
  m.setup({ auto_check = false, revisions = { ['straps-render'] = sha } })
  vim.cmd.StrapsUpdates()
  check(notice():find(copy .. expect('', 'x'), 1, true), 'name a second copy beside an entry without a commit')
  m.setup({ auto_check = false, revisions = { ['straps-render'] = sha, straps = sha } })
  vim.cmd.StrapsUpdates()
  text = notice()
  check(text:find('available: straps', 1, true) and not text:find(expect('second copy', 'available'), 1, true),
    'omit the second-copy line when revisions checks that copy')
end
lazy.plugins = {}
m.setup({ auto_check = false, revisions = { straps = sha, ['straps.nvim'] = expect(stale, sha) } })
vim.cmd.StrapsUpdates()
check(notice():find('straps: conflicting revisions', 1, true), 'report different commits under the two names')
vim.o.runtimepath = vim.env.VIMRUNTIME
m.setup({ auto_check = false, revisions = expect({}, { straps = sha }) })
vim.cmd.StrapsUpdates()
check(notice() == 'No eligible Straps plugins found.', 'say so when nothing is installed')
vim.fn.delete(root, 'rf')
vim.fn.delete(vim.env.XDG_STATE_HOME, 'rf')
print('passed ' .. count)
