-- Run with: nvim --headless -u NONE -l tests/dap_exceptions.lua
-- Needs Mason's debugpy and js-debug-adapter plus nvim-dap in lazy's data dir.
-- Intent: NVIM-3 - an exception pause shows the error, the session state is
-- tracked, and Space d e / Space d t keep the report available.
local root = vim.fn.getcwd()
local data = vim.fn.stdpath "data"
vim.opt.rtp:prepend(data .. "/lazy/nvim-dap")
package.path = root .. "/lua/?.lua;" .. root .. "/lua/?/init.lua;" .. package.path
for _, tool in ipairs { "debugpy", "js-debug-adapter" } do
  assert(vim.uv.fs_stat(data .. "/mason/packages/" .. tool), tool .. " is not installed (run :MasonInstallAll)")
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local function write(name, text)
  local path = dir .. "/" .. name
  vim.fn.writefile(vim.split(text, "\n"), path)
  return path
end
local crash_py = write("crash.py", [[
def total_price(price, quantity):
    return price / quantity


print("starting")
result = total_price(12, 0)
]])
local caught_py = write("caught.py", [[
try:
    1 / 0
except ZeroDivisionError:
    print("handled")
]])
local exit_py = write("exit.py", [[
import os
print("about to fail")
os._exit(3)
]])
local crash_js = write("crash.js", [[
function totalPrice(price, quantity) {
  if (quantity === 0) throw new Error("quantity must not be zero");
  return price / quantity;
}
console.log("starting");
console.log(totalPrice(12, 0));
]])

local dap = require "dap"
require "configs.dap"
local debug = require "configs.dap.debug"
debug.setup()
vim.cmd "filetype on"

local function fail(message)
  io.stderr:write("FAIL: " .. message .. "\n")
  vim.cmd "cquit 1"
end
local function check(ok, message)
  if not ok then fail(message) end
end

local function records() return debug._state().records end
local function only_record()
  local list = vim.tbl_values(records())
  check(#list == 1, "expected one session record, got " .. vim.inspect(vim.tbl_map(function(r) return { r.id, r.name, r.state } end, list)))
  return list[1]
end
local function wait(condition, message, timeout)
  if vim.wait(timeout or 20000, condition, 50) then return end
  local states = vim.tbl_map(function(r) return r.id .. ":" .. r.state .. ":" .. tostring(r.exit_code) end, records())
  fail("timed out waiting for " .. message .. " " .. vim.inspect(states) .. " sessions=" .. vim.tbl_count(dap.sessions()))
end
local function run(file, ft)
  vim.cmd.edit(vim.fn.fnameescape(file))
  local config = vim.deepcopy(dap.configurations[ft][1])
  config.program, config.cwd = file, dir
  dap.run(config)
end
local function float_window()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then return win end
  end
end
local function float_text(win)
  return table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n")
end
local function reset()
  for _, session in pairs(dap.sessions()) do dap.terminate() end
  vim.wait(10000, function() return next(dap.sessions()) == nil end, 50)
  vim.wait(500)
  for key in pairs(records()) do records()[key] = nil end
  debug._state().last_report = nil
  local win = float_window()
  if win then vim.api.nvim_win_close(win, true) end
end

-- Python: uncaught exception pauses; float shows type, message, user frames only.
local editing = vim.api.nvim_get_current_win()
run(crash_py, "python")
wait(function() return next(records()) and only_record().state == "exception" end, "python exception pause")
wait(float_window, "python exception float")
local win = float_window()
local text = float_text(win)
check(vim.api.nvim_get_current_win() == editing, "float must not take the cursor")
check(text:find("^ZeroDivisionError: division by zero"), "type and message first: " .. text)
check(text:find("crash.py:2", 1, true) and text:find("crash.py:6", 1, true), "user frames listed: " .. text)
check(not text:find("runpy", 1, true), "no library frames: " .. text)
check(debug.statusline():find("exception", 1, true), "status line shows exception: " .. debug.statusline())
vim.api.nvim_set_current_win(win)
vim.api.nvim_feedkeys("q", "x", false)
check(not float_window(), "q closes the float")

-- Space d t ends the session, keeps the report, and Space d e reopens it.
dap.terminate()
wait(function() return only_record().ended end, "python session end")
check(debug.statusline():find("ended", 1, true), "status line shows ended: " .. debug.statusline())
check(next(dap.sessions()) == nil, "dap has no live session")
debug.show_last_report()
check(float_window() and float_text(float_window()):find("division by zero", 1, true), "report reopens after end")
reset()

-- Python: caught exceptions do not pause until Space d E turns raised-exception pausing on.
run(caught_py, "python")
wait(function() return next(records()) and only_record().ended end, "caught.py to finish")
check(only_record().exit_code == 0 and not float_window(), "caught exception must not pause by default")
check(debug.statusline():find("ended (exit 0)", 1, true), "clean exit shown: " .. debug.statusline())
reset()
debug.toggle_raised()
run(caught_py, "python")
wait(function() return next(records()) and only_record().state == "exception" end, "raised exception pause")
debug.toggle_raised()
reset()

-- Python: non-zero exit without a pause opens the terminal output.
run(exit_py, "python")
wait(function() return next(records()) and only_record().ended end, "exit.py to finish")
wait(function() return debug._state().last_report end, "terminal fallback")
check(only_record().exit_code == 3, "exit code recorded: " .. tostring(only_record().exit_code))
check(debug.statusline():find("exit 3", 1, true), "exit code shown: " .. debug.statusline())
vim.cmd "only"
debug.show_last_report()
check(vim.api.nvim_buf_get_name(0):find("dap-terminal", 1, true), "terminal output opened")
vim.api.nvim_buf_call(0, function() vim.wait(1000) end)
check(table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"):find("about to fail", 1, true), "terminal has program output")
vim.cmd "only"
reset()

-- JavaScript: pauses on the uncaught exception by default.
run(crash_js, "javascript")
wait(function() return next(records()) and only_record().state == "exception" end, "javascript exception pause", 30000)
wait(float_window, "javascript exception float")
text = float_text(float_window())
check(text:find("quantity must not be zero", 1, true), "js message: " .. text)
check(text:find("crash.js:2", 1, true), "js user frame: " .. text)
check(not text:find("node_internals", 1, true), "js internals hidden: " .. text)
dap.terminate()
wait(function() return only_record().ended end, "js session end")
check(#vim.tbl_keys(records()) == 1, "js child sessions must not add records")
debug.show_last_report()
check(float_window(), "js report reopens after end")

print "DAP exception reports and session status work with real debugpy and js-debug"
vim.cmd "qa!"
