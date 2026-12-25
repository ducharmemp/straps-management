local M = {}
local discovery = require('straps_management.discovery')
local running, config
local defaults = { auto_check = true, interval = 86400, revisions = {}, hint = 'Update the flake input and rebuild.' }

local function compare(name, rev, done)
  local url = 'https://api.github.com/repos/ducharmemp/' .. name .. '/compare/' .. rev .. '...HEAD?per_page=1&page=2'
  local cmd = { 'curl', '-qfsS', '--max-time', '10', '--max-filesize', '1048576', url }
  local function finish(result)
    if result.code ~= 0 then return done('curl exited with code ' .. result.code) end
    local ok, data = pcall(vim.json.decode, result.stdout)
    local status = ok and type(data) == 'table' and data.status
    if status == 'ahead' then return done(nil, true) end
    if status == 'identical' then return done() end
    if status == 'behind' or status == 'diverged' then return done('upstream is ' .. status) end
    done('invalid GitHub response')
  end
  if not pcall(vim.system, cmd, {}, vim.schedule_wrap(finish)) then done('could not start curl') end
end

local function report(manual, count, updates, hints, problems)
  local lines = {}
  if #updates > 0 then
    table.insert(lines, 'Straps updates available: ' .. table.concat(updates, ', '))
    vim.list_extend(lines, vim.fn.sort(vim.tbl_keys(hints)))
  elseif not manual then
    return
  elseif count == 0 and #problems == 0 then
    table.insert(lines, 'No eligible Straps plugins found.')
  elseif #problems == 0 then
    table.insert(lines, 'Straps plugins are up to date.')
  else
    table.insert(lines, 'Straps update check incomplete.')
  end
  if manual then vim.list_extend(lines, problems) end
  vim.notify(table.concat(lines, '\n'), manual and #problems > 0 and vim.log.levels.WARN or vim.log.levels.INFO)
end

local fallback
local function recent(stamp, interval)
  local stat = vim.uv.fs_stat(stamp)
  local last = math.max(fallback or 0, stat and stat.mtime.sec or 0)
  local age = os.time() - last
  return age >= 0 and age < interval
end

local function claim(dir, stamp, interval, manual)
  pcall(vim.fn.mkdir, dir, 'p')
  local lock = stamp .. '.lock'
  local fd, _, err = vim.uv.fs_open(lock, 'wx', 384)
  if not fd and err == 'EEXIST' then
    if not recent(lock, 60) then vim.uv.fs_unlink(lock) end
    return manual
  end
  local due = manual or not recent(stamp, interval)
  if due then
    local ok, result = pcall(vim.fn.writefile, {}, stamp)
    if ok and result == 0 then fallback = nil else fallback = os.time() end
  end
  if fd then
    vim.uv.fs_close(fd)
    vim.uv.fs_unlink(lock)
  end
  return due
end
local function check(opts, manual)
  if running then
    if manual then running.manual = true end
    return
  end
  local dir = vim.fn.stdpath('state') .. '/straps-management'
  local stamp = dir .. '/last-check'
  if not manual and recent(stamp, opts.interval) then return end
  running = { manual = manual }
  discovery.collect(opts, function(entries, problems)
    local names, updates, hints = vim.tbl_keys(entries), {}, {}
    table.sort(names)
    if #names > 0 and not claim(dir, stamp, opts.interval, running.manual) then
      running = nil
      return
    end
    local function step(i)
      local name = names[i]
      if not name then
        local requested = running.manual
        running = nil
        return report(requested, #names, updates, hints, problems)
      end
      local entry = entries[name]
      compare(name, entry.rev, function(err, ahead)
        if err then table.insert(problems, name .. ': ' .. err) end
        if ahead then
          table.insert(updates, name)
          for hint in pairs(entry.hints) do hints[hint] = true end
        end
        step(i + 1)
      end)
    end
    step(1)
  end)
end

function M.setup(opts)
  if opts == nil then opts = {} end
  vim.validate('opts', opts, 'table')
  for key, value in pairs(opts) do
    assert(defaults[key] ~= nil, 'straps-management: unknown option ' .. tostring(key))
    vim.validate(key, value, type(defaults[key]))
  end
  local cfg = vim.tbl_extend('force', defaults, vim.deepcopy(opts))
  assert(cfg.interval > 0 and cfg.interval % 1 == 0, 'straps-management: expected a positive interval in seconds')
  discovery.validate(cfg.revisions)
  config = cfg
  vim.api.nvim_create_user_command('StrapsUpdates', function() check(cfg, true) end, { desc = 'Check for Straps updates' })
  if cfg.auto_check then
    local function tick()
      if config ~= cfg then return end
      if #vim.api.nvim_list_uis() > 0 then check(cfg, false) end
      vim.defer_fn(tick, math.min(cfg.interval, 3600) * 1000)
    end
    vim.defer_fn(tick, 1500)
  end
  return M
end

return M
