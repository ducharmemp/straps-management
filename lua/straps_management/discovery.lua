local M = {}
local known = { straps = true }
for _, suffix in ipairs({
  'buff', 'chartifier', 'classifier', 'diagrams', 'divergent', 'exoskeleton', 'eyecandy', 'kagi', 'management',
  'messaging', 'recipes', 'related', 'renamer', 'suite',
}) do
  known['straps-' .. suffix] = true
end

local function repository(url)
  if type(url) ~= 'string' then return end
  url = url:lower():gsub('/$', ''):gsub('%.git$', '')
  local name = url:match('^https://github%.com/ducharmemp/([%w%-]+)$') or url:match('^git@github%.com:ducharmemp/([%w%-]+)$')
    or url:match('^ssh://git@github%.com/ducharmemp/([%w%-]+)$')
  if known[name] then return name end
end

local function valid(rev)
  return type(rev) == 'string' and #rev == 40 and rev:match('^%x+$')
end

function M.validate(revisions)
  for name, rev in pairs(revisions) do
    assert(known[name], 'straps-management: unknown plugin ' .. tostring(name))
    assert(valid(rev), 'straps-management: expected a full commit hash for ' .. name)
  end
end

function M.collect(opts, done)
  local entries, problems, jobs = {}, {}, {}
  local function add(name, rev, hint)
    local entry = entries[name] or { rev = rev, hints = {} }
    entries[name] = entry
    if entry.rev ~= rev then entry.conflict = true end
    entry.hints[hint] = true
  end
  for name, rev in pairs(opts.revisions) do add(name, rev:lower(), opts.hint) end

  local function checkout(url, path, hint, skip)
    local name = repository(url)
    if not name then return end
    if skip then
      table.insert(problems, name .. ': skipped by manager settings')
    elseif not path or not vim.uv.fs_stat(path .. '/.git') then
      table.insert(problems, name .. ': missing checkout')
    else
      table.insert(jobs, { name = name, path = path, hint = hint })
    end
  end
  if vim.pack and vim.pack.get then
    local ok, plugins = pcall(vim.pack.get, nil, { info = false })
    if not ok then table.insert(problems, 'vim.pack: discovery failed') end
    for _, p in ipairs(ok and plugins or {}) do
      if p.active then checkout(p.spec.src, p.path, ':lua vim.pack.update()', p.spec.version) end
    end
  end
  local lazy = package.loaded['lazy.core.config']
  if lazy then
    local defaults = lazy.options.defaults
    for _, p in pairs(lazy.plugins) do
      local version = p.version == nil and defaults.version or p.version
      checkout(p.url, p.dir, ':Lazy', p.pin or p.branch or p.tag or p.commit or version or p.dev or p._.is_local or not p._.installed)
    end
  end

  local function next_job()
    local job = table.remove(jobs)
    if not job then
      for name, entry in pairs(entries) do
        if entry.conflict then
          entries[name] = nil
          table.insert(problems, name .. ': conflicting revisions')
        end
      end
      return done(entries, problems)
    end
    local function finish(result)
      local rev = vim.trim(result.stdout or '')
      if result.code == 0 and valid(rev) then
        add(job.name, rev:lower(), job.hint)
      else
        table.insert(problems, job.name .. ': Git could not read HEAD')
      end
      next_job()
    end
    local cmd = { 'git', '--git-dir=' .. job.path .. '/.git', 'rev-parse', '--verify', 'HEAD' }
    if not pcall(vim.system, cmd, { timeout = 3000 }, vim.schedule_wrap(finish)) then finish({}) end
  end
  next_job()
end

return M
