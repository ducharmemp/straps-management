local M = {}
local known = { straps = true }
for _, suffix in ipairs({
  'buff', 'chartifier', 'classifier', 'diagrams', 'divergent', 'everything', 'exoskeleton', 'eyecandy', 'kagi',
  'management', 'messaging', 'precedent', 'recipes', 'related', 'renamer', 'render.nvim', 'suite', 'tables',
}) do
  known['straps-' .. suffix] = true
end
local package_names = { ['straps.nvim'] = 'straps', ['straps-render'] = 'straps-render.nvim' }

local function repository_name(name)
  return package_names[name] or name
end

local function trim(url)
  return (url:lower():gsub('/$', ''):gsub('%.git$', ''))
end

local function repository(url)
  if type(url) ~= 'string' then return end
  url = trim(url)
  local name = url:match('^https://github%.com/ducharmemp/([%w%-%.]+)$') or url:match('^git@github%.com:ducharmemp/([%w%-%.]+)$')
    or url:match('^ssh://git@github%.com/ducharmemp/([%w%-%.]+)$')
  if known[name] then return name end
end

local function unknown_plugin(url, path)
  local name = trim(url or path or ''):match('([^/:]+)$')
  if name and (name == 'straps' or name:find('^straps[%-%.]')) then return repository_name(name) end
end

local function valid(rev)
  return type(rev) == 'string' and #rev == 40 and rev:match('^%x+$')
end

function M.validate(revisions)
  for name, rev in pairs(revisions) do
    assert(known[repository_name(name)], 'straps-management: unknown plugin ' .. tostring(name))
    assert(valid(rev), 'straps-management: expected a full commit hash for ' .. name)
  end
end

function M.collect(opts, done)
  local entries, problems, jobs, listed, managed = {}, {}, {}, {}, {}
  local function add(name, rev, hint)
    local entry = entries[name] or { rev = rev, hints = {} }
    entries[name] = entry
    if entry.rev ~= rev then entry.conflict = true end
    entry.hints[hint] = true
  end
  for name, rev in pairs(opts.revisions) do add(repository_name(name), rev:lower(), opts.hint) end
  local configured = vim.tbl_extend('error', {}, entries)

  local function checkout(url, path, hint, skip)
    local name = repository(url)
    local real = path and vim.uv.fs_realpath(path)
    if real then
      listed[real] = true
      local listed_name = name or unknown_plugin(url, path) or ''
      managed[listed_name] = managed[listed_name] or 'listed'
    end
    if not name then
      name = unknown_plugin(url, path)
      if name and path and vim.uv.fs_stat(path) and not configured[name] then
        table.insert(problems, name .. ': not checked; its source is not the HTTPS or SSH URL of a known repository')
      end
      return
    end
    if skip then
      table.insert(problems, name .. ': skipped by manager settings')
    elseif not path or not vim.uv.fs_stat(path .. '/.git') then
      table.insert(problems, name .. ': missing checkout')
    else
      managed[name] = 'checked'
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

  local unmanaged, copies = { known = {}, unknown = {} }, {}
  for _, path in ipairs(vim.api.nvim_list_runtime_paths()) do
    local real, name = vim.uv.fs_realpath(path), unknown_plugin(nil, path)
    if name and real and not listed[real] and (managed[name] == 'checked' or managed[name] and not configured[name]) then
      copies[name .. ' (' .. vim.fn.fnamemodify(path, ':~') .. ')'] = true
    elseif name and real and not listed[real] and not configured[name] then
      unmanaged[known[name] and 'known' or 'unknown'][name] = true
    end
  end
  local function names(set) return table.concat(vim.fn.sort(vim.tbl_keys(set)), ', ') end
  if next(copies) then
    table.insert(problems, 'Not checked, second copy on runtimepath: ' .. names(copies))
  end
  if next(unmanaged.known) then
    table.insert(problems, 'Not checked, commit unknown: ' .. names(unmanaged.known))
    table.insert(problems, 'Add their commits to `revisions`: see :help straps-management-revisions')
  end
  if next(unmanaged.unknown) then
    table.insert(problems, 'Not checked, not a known repository: ' .. names(unmanaged.unknown))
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
