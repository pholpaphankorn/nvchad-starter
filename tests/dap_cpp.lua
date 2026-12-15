-- Run with: nvim --headless -u NONE -l tests/dap_cpp.lua
-- Needs Mason's codelldb, nvim-dap in lazy's data dir, cmake and a C++ compiler.
-- Intent: NVIM-11 - codelldb stops with a readable report on an assert, an
-- uncaught throw and a null crash, Space d E pauses on a caught throw, and a
-- launch configuration builds first and aborts to quickfix when the build fails.
local root = vim.fn.getcwd()
local data = vim.fn.stdpath "data"
vim.opt.rtp:prepend(data .. "/lazy/nvim-dap")
-- The installed config in the runtime path would shadow this checkout.
vim.opt.rtp:prepend(root)
package.path = root .. "/lua/?.lua;" .. root .. "/lua/?/init.lua;" .. package.path
assert(vim.uv.fs_stat(data .. "/mason/packages/codelldb"), "codelldb is not installed (run :MasonInstallAll)")

local dir = vim.uv.fs_realpath(vim.fn.tempname() .. "_fx") or vim.fn.tempname() .. "_fx"
vim.fn.mkdir(dir .. "/src", "p")
dir = vim.uv.fs_realpath(dir)
local function write(path, text)
  vim.fn.writefile(vim.split(text, "\n"), dir .. "/" .. path)
end
write(
  "CMakeLists.txt",
  [[
cmake_minimum_required(VERSION 3.22)
project(fixture LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
enable_testing()
foreach(name assert_crash throw_uncaught null_crash caught_throw vector_at)
  add_executable(${name} src/${name}.cpp)
  add_test(NAME ${name} COMMAND ${name})
endforeach()
]]
)
write(
  "src/assert_crash.cpp",
  [[
#include <cassert>
#include <cstdio>
int main()
{
  int count = 2;
  std::printf("starting\n");
  assert(count == 3);
  return 0;
}
]]
)
write(
  "src/throw_uncaught.cpp",
  [[
#include <stdexcept>
static void fail(int quantity)
{
  if (quantity == 0)
    throw std::runtime_error("quantity must not be zero");
}
int main()
{
  fail(0);
  return 0;
}
]]
)
write(
  "src/null_crash.cpp",
  [[
int main()
{
  int* pointer = nullptr;
  return *pointer;
}
]]
)
write(
  "src/caught_throw.cpp",
  [[
#include <cstdio>
#include <stdexcept>
int main()
{
  try {
    throw std::logic_error("handled");
  } catch (const std::exception&) {
    std::printf("handled\n");
  }
  return 0;
}
]]
)

write(
  "src/vector_at.cpp",
  [[
#include <vector>
int main()
{
  std::vector<int> values;
  return values.at(3);
}
]]
)

local dap = require "dap"
require "configs.dap"
local debug = require "configs.dap.debug"
debug.setup()
vim.cmd "filetype on"
vim.cmd.cd(dir)

local function fail(message)
  io.stderr:write("FAIL: " .. message .. "\n")
  vim.cmd "cquit 1"
end
local function check(ok, message)
  if not ok then
    fail(message)
  end
end
local function records()
  return debug._state().records
end
local function only_record()
  local list = vim.tbl_values(records())
  check(#list == 1, "expected one session record, got " .. vim.inspect(vim.tbl_map(function(r)
    return { r.id, r.name, r.state }
  end, list)))
  return list[1]
end
local function wait(condition, message, timeout)
  if vim.wait(timeout or 60000, condition, 50) then
    return
  end
  fail("timed out waiting for " .. message .. " " .. vim.inspect(vim.tbl_map(function(r)
    return r.state
  end, records())))
end
local function float_window()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(win).relative ~= "" then
      return win
    end
  end
end
local function float_text()
  return table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(float_window()), 0, -1, false), "\n")
end
local function reset()
  for _ in pairs(dap.sessions()) do
    dap.terminate()
  end
  vim.wait(10000, function()
    return next(dap.sessions()) == nil
  end, 50)
  vim.wait(500)
  for key in pairs(records()) do
    records()[key] = nil
  end
  debug._state().last_report = nil
  local win = float_window()
  if win then
    vim.api.nvim_win_close(win, true)
  end
end
local function program(name)
  return dir .. "/build/" .. name
end
local function run(name)
  vim.cmd("edit! " .. vim.fn.fnameescape(dir .. "/src/" .. name .. ".cpp"))
  dap.run {
    type = "codelldb",
    request = "launch",
    name = "C++: " .. name,
    program = program(name),
    cwd = dir,
    terminal = "integrated",
  }
end
local function current_line()
  local frame = dap.session() and dap.session().current_frame
  return frame and frame.line, frame and frame.source and frame.source.path
end

-- Registration: adapters, alias, and configurations for both filetypes.
check(dap.adapters.codelldb.command:find("/mason/bin/codelldb", 1, true), "codelldb adapter path")
check(dap.adapters.lldb == dap.adapters.codelldb, "lldb alias")
check(
  dap.configurations.c == dap.configurations.cpp and #dap.configurations.cpp == 3,
  "c and cpp share three configurations"
)
check(
  dap.defaults.codelldb.exception_breakpoints and #dap.defaults.codelldb.exception_breakpoints == 0,
  "codelldb default filters are empty"
)

-- A failed build aborts the launch and leaves the compiler error in quickfix.
write("src/null_crash.cpp", "int main() { return missing_name; }")
vim.cmd.edit(dir .. "/src/assert_crash.cpp")
dap.run(dap.configurations.cpp[1])
wait(function()
  return #vim.fn.getqflist() > 0
end, "build error in quickfix", 120000)
check(next(dap.sessions()) == nil, "no session after a failed build")
check(vim.fn.getqflist()[1].text:find("missing_name", 1, true), "quickfix names the compile error")
vim.cmd "cclose"
write("src/null_crash.cpp", "int main()\n{\n  int* pointer = nullptr;\n  return *pointer;\n}")

-- Debug a CTest test: the file's own test is chosen, built first, and its assert is reported.
vim.cmd.edit(dir .. "/src/assert_crash.cpp")
dap.run(dap.configurations.cpp[1])
wait(function()
  return next(records()) and only_record().state == "exception"
end, "assert pause", 120000)
wait(float_window, "assert report")
local text = float_text()
check(text:find "^Assertion failed: .-count == 3", "assert report names the assertion: " .. text)
check(text:find("assert_crash.cpp:7", 1, true), "project frame listed: " .. text)
check(not text:find("libsystem", 1, true) and not text:find("__assert_rtn", 1, true), "no system frames: " .. text)
local line, path = current_line()
check(
  line == 7 and path:find("assert_crash.cpp", 1, true),
  "first project frame is focused: " .. tostring(line) .. " " .. tostring(path)
)
check(debug.statusline():find("exception", 1, true), "status line: " .. debug.statusline())
reset()

-- Uncaught throw: libc++abi's line gives the type and message; the throw site is a project frame.
run "throw_uncaught"
wait(function()
  return next(records()) and only_record().state == "exception"
end, "uncaught throw pause")
wait(float_window, "throw report")
text = float_text()
check(text:find "^std::runtime_error: quantity must not be zero", "throw report: " .. text)
check(text:find("throw_uncaught.cpp:5", 1, true), "throw site listed: " .. text)
line = current_line()
check(line == 5 or line == 9, "project frame focused: " .. tostring(line))
reset()

-- A throw inside the standard library: its headers exist on disk but are not project frames.
run "vector_at"
wait(function()
  return next(records()) and only_record().state == "exception"
end, "vector at pause")
wait(float_window, "vector report")
text = float_text()
check(text:find "^std::out_of_range", "library throw type: " .. text)
check(text:find("vector_at.cpp:5", 1, true), "project frame listed: " .. text)
check(not text:find("vector", 1, true) or not text:find("/v1/", 1, true), "no library header frames: " .. text)
line, path = current_line()
check(line == 5 and path:find("vector_at.cpp", 1, true), "project frame focused: " .. tostring(path))
reset()

-- Null pointer.
run "null_crash"
wait(function()
  return next(records()) and only_record().state == "exception"
end, "null crash pause")
wait(float_window, "null report")
text = float_text()
check(text:find("null_crash.cpp:4", 1, true), "null crash frame listed: " .. text)
check(text:find("EXC_BAD_ACCESS", 1, true) or text:find("SIGSEGV", 1, true), "crash description: " .. text)
reset()

-- Caught throw: runs to the end by default; with Space d E it stops at the throw.
run "caught_throw"
wait(function()
  return next(records()) and only_record().ended
end, "caught_throw to finish")
check(not float_window() and only_record().exit_code == 0, "a handled throw must not pause by default")
reset()
debug.toggle_raised()
check(debug._state().raised, "toggle on")
run "caught_throw"
wait(function()
  return next(records()) and only_record().state == "exception"
end, "pause on caught throw")
wait(float_window, "caught throw report")
text = float_text()
check(text:find("caught_throw.cpp:6", 1, true), "throw site listed: " .. text)
line = current_line()
check(line == 6, "throw site focused: " .. tostring(line))
debug.toggle_raised()
reset()

print "DAP C++ launch, build abort, exception reports and throw pausing work with real codelldb"
vim.fn.delete(dir, "rf")
vim.cmd "qa!"
