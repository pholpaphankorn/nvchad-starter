-- Configure, build and test a CMake project from Neovim without a plugin.
-- Commands run through vim.system, and the program for Space c r through a
-- terminal job, always with an argument list, so paths with spaces need no
-- quoting. Failures land in the quickfix list, with the raw output in a split
-- when nothing in it can be parsed.
local M = {}

local BUILD_DIR = "build"

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "CMake" })
end

local function read(path)
  local file = io.open(path, "r")
  if not file then
    return nil
  end
  local text = file:read "*a"
  file:close()
  return text
end

local function has_project(dir)
  local text = read(dir .. "/CMakeLists.txt")
  return text ~= nil and text:lower():find "project%s*%(" ~= nil
end

-- A CMake tree can hold sub-projects with their own project() call; the
-- top-most one below the git root is the one that owns the build directory.
---@param start? string file or directory; defaults to the current buffer's file, then the working directory
---@return string?
function M.root(start)
  start = start or vim.api.nvim_buf_get_name(0)
  if start == "" then
    start = vim.fn.getcwd()
  end
  local dir = vim.fn.isdirectory(start) == 1 and start or vim.fs.dirname(start)
  dir = vim.fs.normalize(vim.uv.fs_realpath(dir) or dir)
  local git_root = vim.fs.root(dir, ".git")
  local found
  for current in vim.fs.parents(dir .. "/x") do
    if has_project(current) then
      found = current
    end
    if git_root and current == git_root then
      break
    end
  end
  return found
end

local function require_root(start)
  local root = M.root(start)
  if not root then
    notify("No CMakeLists.txt with project() found above this file or the working directory", vim.log.levels.WARN)
  end
  return root
end

local function run(root, args, on_exit)
  local started = vim.uv.hrtime()
  vim.system(args, { cwd = root, text = true }, function(result)
    vim.schedule(function()
      on_exit(result, (result.stdout or "") .. (result.stderr or ""), (vim.uv.hrtime() - started) / 1e9)
    end)
  end)
end

local function resolve(root, file)
  if file:sub(1, 1) == "/" then
    return file
  end
  for _, base in ipairs { root .. "/" .. BUILD_DIR, root } do
    if vim.uv.fs_stat(base .. "/" .. file) then
      return base .. "/" .. file
    end
  end
  return root .. "/" .. file
end

-- Compiler, Boost.Test and assert() failures; everything else in the output is ignored.
---@param text string
---@param root string
---@return table[]
function M.parse(text, root)
  local items = {}
  local function add(file, lnum, col, kind, message)
    table.insert(items, {
      filename = resolve(root, file),
      lnum = tonumber(lnum),
      col = tonumber(col) or 0,
      type = kind,
      text = message,
    })
  end
  -- Boost.Test colors its report even when piped.
  text = text:gsub("\27%[[%d;]*m", "")
  for line in text:gmatch "[^\r\n]+" do
    local file, lnum, col, kind, message = line:match "^(%S+):(%d+):(%d+): (%a+ ?%a*): (.*)$"
    if not file then
      -- Boost.Test: file:line: error: message
      file, lnum, kind, message = line:match "^(%S+):(%d+): (%a+ ?%a*): (.*)$"
    end
    if file and (kind == "error" or kind == "warning" or kind == "fatal error") then
      add(file, lnum, col, kind == "warning" and "W" or "E", message)
    else
      -- Boost.Test with compilers that report locations as file(line): error: message
      file, lnum, message = line:match "^(%S+)%((%d+)%): error: (.*)$"
      if file then
        add(file, lnum, 0, "E", message)
      else
        -- macOS: Assertion failed: (expr), function f, file x.cpp, line 12.
        message, file, lnum = line:match "Assertion failed: (.-), function .-, file (.-), line (%d+)%."
        if not file then
          message, file, lnum = line:match "Assertion failed: (.-), file (.-), line (%d+)%."
        end
        if file then
          add(file, lnum, 0, "E", "Assertion failed: " .. message)
        else
          -- glibc: prog: x.cpp:12: int main(): Assertion `expr' failed.
          file, lnum, message = line:match "^[^:]+: ([^:]+):(%d+): .-Assertion (.-) failed"
          if file then
            add(file, lnum, 0, "E", "Assertion failed: " .. message)
          end
        end
      end
    end
  end
  return items
end

local function set_quickfix(root, text, title)
  local items = M.parse(text, root)
  vim.fn.setqflist({}, " ", { title = title, items = items })
  if #items > 0 then
    vim.cmd "botright copen"
  end
  return #items
end

-- Buffer names must be unique, so an earlier split with the same title goes first.
local function scratch(lines, title)
  for _, existing in ipairs(vim.api.nvim_list_bufs()) do
    if vim.fs.basename(vim.api.nvim_buf_get_name(existing)) == title then
      vim.api.nvim_buf_delete(existing, { force = true })
    end
  end
  vim.cmd "botright new"
  local buf = vim.api.nvim_get_current_buf()
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].swapfile = false
  vim.api.nvim_buf_set_name(buf, title)
  vim.keymap.set("n", "q", "<cmd>close<CR>", { buffer = buf, nowait = true, desc = "Close output" })
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
end

-- Disabling and re-enabling the server only stops it: Neovim 0.12 does not
-- reattach it to buffers that are already open, whereas :lsp restart does.
local function restart_clangd()
  if #vim.lsp.get_clients { name = "clangd" } > 0 then
    vim.cmd "lsp restart clangd"
  end
end

---@param root string
---@param on_done? fun(ok: boolean)
function M.configure(root, on_done)
  local first = vim.uv.fs_stat(root .. "/" .. BUILD_DIR .. "/CMakeCache.txt") == nil
  notify("Configuring " .. vim.fn.fnamemodify(root, ":t") .. " (Debug)")
  run(root, {
    "cmake",
    "-S",
    root,
    "-B",
    root .. "/" .. BUILD_DIR,
    "-DCMAKE_BUILD_TYPE=Debug",
    "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON",
  }, function(result, output, seconds)
    local ok = result.code == 0
    if ok then
      notify(
        ("Configured a Debug build in %s/%s (compile_commands.json at %s) in %.1fs"):format(
          vim.fn.fnamemodify(root, ":t"),
          BUILD_DIR,
          root .. "/" .. BUILD_DIR .. "/compile_commands.json",
          seconds
        )
      )
      if first then
        -- clangd reads compile_commands.json at start and the file did not exist then.
        restart_clangd()
      end
    else
      local count = set_quickfix(root, output, "cmake configure")
      if count == 0 then
        scratch(vim.split(output, "\n"), "cmake configure output")
      end
      notify("Configure failed", vim.log.levels.ERROR)
    end
    if on_done then
      on_done(ok)
    end
  end)
end

---@param root string
---@param on_done? fun(ok: boolean)
function M.build(root, on_done)
  local function build()
    notify "Building"
    run(root, { "cmake", "--build", root .. "/" .. BUILD_DIR, "--parallel" }, function(result, output, seconds)
      local ok = result.code == 0
      if ok then
        vim.fn.setqflist({}, " ", { title = "cmake build", items = {} })
        notify(("Build succeeded in %.1fs"):format(seconds))
      else
        local count = set_quickfix(root, output, "cmake build")
        if count == 0 then
          -- A linker error or a CMake regeneration error has no file and line to parse.
          scratch(vim.split(output, "\n"), "cmake build output")
        end
        notify(
          ("Build failed in %.1fs (%d errors or warnings in quickfix)"):format(seconds, count),
          vim.log.levels.ERROR
        )
      end
      if on_done then
        on_done(ok)
      end
    end)
  end
  if vim.uv.fs_stat(root .. "/" .. BUILD_DIR .. "/CMakeCache.txt") then
    build()
  else
    M.configure(root, function(ok)
      if ok then
        build()
      elseif on_done then
        on_done(false)
      end
    end)
  end
end

local function ctest(root, extra, on_done)
  local args = { "ctest", "--test-dir", root .. "/" .. BUILD_DIR, "--output-on-failure" }
  vim.list_extend(args, extra or {})
  run(root, args, function(result, output, seconds)
    -- ctest 4 prints "100% tests passed out of N" when nothing failed, and
    -- "P% tests passed, F tests failed out of N" otherwise.
    local failed, total = output:match "(%d+) tests failed out of (%d+)"
    local pct = output:match "(%d+)%% tests passed"
    if not failed then
      total = output:match "100%% tests passed out of (%d+)"
      failed = total and "0"
    end
    if failed and total then
      local passed = tonumber(total) - tonumber(failed)
      local message = ("%d of %d tests passed in %.1fs"):format(passed, total, seconds)
      if tonumber(failed) > 0 then
        local count = set_quickfix(root, output, "ctest")
        scratch(vim.split(output, "\n"), "ctest output")
        notify(("%s (%d failures in quickfix)"):format(message, count), vim.log.levels.ERROR)
      else
        vim.fn.setqflist({}, " ", { title = "ctest", items = {} })
        notify(message)
      end
    else
      scratch(vim.split(output, "\n"), "ctest output")
      notify(pct and "Tests finished" or "ctest did not run any tests", vim.log.levels.WARN)
    end
    if on_done then
      on_done(result.code == 0, output)
    end
  end)
end

---@param root string
---@param on_done? fun(ok: boolean, output: string)
function M.test(root, on_done)
  M.build(root, function(ok)
    if ok then
      ctest(root, nil, on_done)
    elseif on_done then
      on_done(false, "")
    end
  end)
end

---@param root string
---@param names string[] candidate test names
---@param on_done? fun(ok: boolean, output: string)
function M.test_named(root, names, on_done)
  M.build(root, function(ok)
    if not ok then
      if on_done then
        on_done(false, "")
      end
      return
    end
    run(root, { "ctest", "--test-dir", root .. "/" .. BUILD_DIR, "--show-only=json-v1" }, function(result)
      local decoded = result.code == 0 and select(2, pcall(vim.json.decode, result.stdout or "")) or nil
      local known = {}
      for _, test in ipairs(type(decoded) == "table" and decoded.tests or {}) do
        known[test.name] = true
      end
      for _, name in ipairs(names) do
        if known[name] then
          -- ctest -R takes a regular expression, where a backslash escapes (Lua's % does not).
          ctest(root, { "-R", "^" .. name:gsub("[%^%$%.%[%]%|%(%)%*%+%?%{%}\\]", "\\%0") .. "$" }, on_done)
          return
        end
      end
      notify("No CTest test named " .. table.concat(names, " or "), vim.log.levels.WARN)
      if on_done then
        on_done(false, "")
      end
    end)
  end)
end

---@param file? string
---@return string[]
function M.test_names(file)
  local stem = vim.fn.fnamemodify(file or vim.api.nvim_buf_get_name(0), ":t:r")
  return { stem, stem .. "_test" }
end

local NOT_PROGRAM = { so = true, dylib = true, a = true, o = true, cmake = true, json = true, txt = true }

---@param root string
---@return string[]
function M.programs(root)
  -- CMake keeps compiler probes and generated scripts below these folders.
  local ignored = { "/CMakeFiles/", "/_deps/", "/Testing/" }
  local found = vim.fs.find(function(name, path)
    if NOT_PROGRAM[name:match "%.(%w+)$" or ""] then
      return false
    end
    local full = path .. "/" .. name
    for _, part in ipairs(ignored) do
      if full:find(part, 1, true) then
        return false
      end
    end
    local stat = vim.uv.fs_stat(full)
    return stat ~= nil and stat.type == "file" and bit.band(stat.mode, 73) ~= 0
  end, { path = root .. "/" .. BUILD_DIR, type = "file", limit = math.huge })
  table.sort(found)
  return found
end

-- Arguments are split on spaces, without shell quoting.
---@param text? string
---@return string[]
function M.split_args(text)
  return text and vim.split(vim.trim(text), "%s+", { trimempty = true }) or {}
end

function M.run_program(root, program, args)
  vim.cmd "botright new"
  vim.fn.jobstart(vim.list_extend({ program }, M.split_args(args)), { term = true, cwd = root })
  vim.cmd "startinsert"
end

-- Keymap entry points: each one acts on the current buffer's CMake project.
function M.cmd_configure()
  local root = require_root()
  if root then
    M.configure(root)
  end
end

function M.cmd_build()
  local root = require_root()
  if root then
    M.build(root)
  end
end

function M.cmd_test()
  local root = require_root()
  if root then
    M.test(root)
  end
end

function M.cmd_test_file()
  local root = require_root()
  if root then
    M.test_named(root, M.test_names())
  end
end

function M.cmd_run()
  local root = require_root()
  if not root then
    return
  end
  local programs = M.programs(root)
  if #programs == 0 then
    notify("No built program in " .. BUILD_DIR .. "/; build first with Space c b", vim.log.levels.WARN)
    return
  end
  vim.ui.select(programs, {
    prompt = "Run program",
    format_item = function(path)
      return path:sub(#root + 2)
    end,
  }, function(program)
    if not program then
      return
    end
    vim.ui.input({ prompt = "Arguments: " }, function(args)
      if args ~= nil then
        M.run_program(root, program, args)
      end
    end)
  end)
end

function M.cmd_switch()
  if vim.fn.exists ":LspClangdSwitchSourceHeader" == 2 then
    vim.cmd.LspClangdSwitchSourceHeader()
  else
    notify("clangd is not attached to this buffer", vim.log.levels.WARN)
  end
end

return M
