-- Run with: nvim --headless -u NONE -l tests/cmake_runner.lua
-- Needs cmake, ctest, a C++ compiler and Boost (brew install cmake boost).
-- Intent: NVIM-11 - Space c c/b/t/T configure, build and test a CMake project,
-- send compiler errors and failed asserts to quickfix, map a file to its test,
-- and do nothing outside a CMake project.
local root = vim.fn.getcwd()
-- The installed config in the runtime path would shadow this checkout.
vim.opt.rtp:prepend(root)
package.path = root .. "/lua/?.lua;" .. root .. "/lua/?/init.lua;" .. package.path
local cmake = require "configs.cmake"

local function fail(message)
  io.stderr:write("FAIL: " .. message .. "\n")
  vim.cmd "cquit 1"
end
local function check(ok, message)
  if not ok then
    fail(message)
  end
end

local notices = {}
vim.notify = function(message)
  table.insert(notices, message)
end
local function noticed(text)
  for _, message in ipairs(notices) do
    if message:find(text, 1, true) then
      return true
    end
  end
  return false
end
local function wait_for(text, action, timeout)
  notices = {}
  action()
  check(
    vim.wait(timeout or 120000, function()
      return noticed(text)
    end, 50),
    "no notice '" .. text .. "'; got " .. vim.inspect(notices)
  )
end

local dir = vim.uv.fs_realpath(vim.fn.tempname() .. "_fx") or vim.fn.tempname() .. "_fx"
vim.fn.mkdir(dir .. "/src", "p")
vim.fn.mkdir(dir .. "/sub", "p")
-- Apple's make compares modification times in whole seconds, so each rewrite
-- gets a strictly later one or the next build would skip the changed file.
local clock = os.time()
local function write(path, text)
  vim.fn.writefile(vim.split(text, "\n"), dir .. "/" .. path)
  clock = clock + 2
  vim.uv.fs_utime(dir .. "/" .. path, clock, clock)
end
vim.fn.mkdir(dir, "p")
dir = vim.uv.fs_realpath(dir)
write(
  "CMakeLists.txt",
  [[
cmake_minimum_required(VERSION 3.22)
project(fixture LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
find_package(Boost REQUIRED)
include_directories(${Boost_INCLUDE_DIRS})
enable_testing()
add_executable(app src/main.cpp)
add_executable(widget_test src/widget_test.cpp)
add_test(NAME widget_test COMMAND widget_test)
add_executable(bad src/bad.cpp)
add_test(NAME bad COMMAND bad)
add_test(NAME my-test.v2 COMMAND widget_test)
add_subdirectory(sub)
]]
)
write(
  "sub/CMakeLists.txt",
  [[
project(inner LANGUAGES CXX)
add_executable(suite suite.cpp)
add_test(NAME suite COMMAND suite)
]]
)
write(
  "sub/suite.cpp",
  [[
#define BOOST_TEST_MODULE suite
#include <boost/test/included/unit_test.hpp>

BOOST_AUTO_TEST_CASE(adds)
{
  BOOST_CHECK_EQUAL(1 + 1, 3);
}
]]
)
local good_main = [[
#include <iostream>
int main(int argc, char** argv)
{
  std::cout << "args " << argc - 1 << "\n";
  return 0;
}
]]
write("src/main.cpp", good_main)
write(
  "src/widget_test.cpp",
  [[
#include <cassert>
int main()
{
  assert(1 + 1 == 2);
  return 0;
}
]]
)
write(
  "src/bad.cpp",
  [[
#include <cassert>
int main()
{
  int count = 2;
  assert(count == 3);
  return 0;
}
]]
)

-- Outside a CMake project nothing is built and the user is told why.
local empty = vim.fn.tempname() .. "_empty"
vim.fn.mkdir(empty, "p")
vim.cmd.cd(empty)
vim.cmd "enew"
cmake.cmd_build()
check(noticed "No CMakeLists.txt", "non-CMake directory must notify: " .. vim.inspect(notices))
check(vim.fn.isdirectory(empty .. "/build") == 0, "non-CMake directory must stay untouched")

-- The root is the top-most CMakeLists.txt with project(, not the nearest one.
check(
  cmake.root(dir .. "/sub/suite.cpp") == dir,
  "root of nested file: " .. tostring(cmake.root(dir .. "/sub/suite.cpp"))
)
vim.cmd.cd(dir)
vim.cmd.edit(dir .. "/src/bad.cpp")

-- Space c b configures first (no cache yet), then builds.
write("src/main.cpp", "int main() { return missing_name; }")
wait_for("Build failed", cmake.cmd_build)
check(vim.uv.fs_stat(dir .. "/build/compile_commands.json"), "configure exports compile_commands.json")
local cache = table.concat(vim.fn.readfile(dir .. "/build/CMakeCache.txt"), "\n")
check(cache:find("CMAKE_BUILD_TYPE:STRING=Debug", 1, true), "configure uses Debug")
check(
  noticed "Configured a Debug build" and noticed "build/compile_commands.json",
  "configure notice: " .. vim.inspect(notices)
)
check(noticed "Build failed in", "build failure notice has a duration: " .. vim.inspect(notices))
local qf = vim.fn.getqflist()
check(
  #qf >= 1
    and qf[1].lnum == 1
    and qf[1].type == "E"
    and vim.fn.bufname(qf[1].bufnr):find("src/main.cpp", 1, true)
    and qf[1].text:find("missing_name", 1, true),
  "compile error in quickfix: " .. vim.inspect(qf)
)

-- A linker error has no file and line to parse, so its output goes to a split instead.
local function buffer_named(name)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.fs.basename(vim.api.nvim_buf_get_name(buf)) == name then
      return buf
    end
  end
end
write("src/main.cpp", "int missing();\nint main() { return missing(); }")
wait_for("Build failed", cmake.cmd_build)
local linker = buffer_named "cmake build output"
check(
  linker and table.concat(vim.api.nvim_buf_get_lines(linker, 0, -1, false), "\n"):lower():find("undefined", 1, true),
  "linker output split"
)
vim.cmd "silent! only"

-- Space c t: a failed assert and a failed Boost.Test check reach quickfix; the passing test does not.
write("src/main.cpp", good_main)
wait_for("tests passed", cmake.cmd_test)
check(noticed "2 of 4 tests passed", "summary: " .. vim.inspect(notices))
check(noticed "Build succeeded in", "success notice: " .. vim.inspect(notices))
qf = vim.fn.getqflist()
local seen = {}
for _, item in ipairs(qf) do
  seen[vim.fn.fnamemodify(vim.fn.bufname(item.bufnr), ":t") .. ":" .. item.lnum] = item.text
end
check(
  seen["bad.cpp:5"] and seen["bad.cpp:5"]:find("count == 3", 1, true),
  "assert failure in quickfix: " .. vim.inspect(qf)
)
check(
  seen["suite.cpp:6"] and seen["suite.cpp:6"]:find("1 + 1 == 3", 1, true),
  "Boost.Test failure in quickfix: " .. vim.inspect(qf)
)
check(not seen["widget_test.cpp:5"], "passing test adds no entries")

-- A second failing run while the first output split is still open replaces it (no E95) and q closes it.
wait_for("2 of 4 tests passed", cmake.cmd_test)
local outputs = 0
for _, buf in ipairs(vim.api.nvim_list_bufs()) do
  if vim.fs.basename(vim.api.nvim_buf_get_name(buf)) == "ctest output" then
    outputs = outputs + 1
  end
end
check(outputs == 1, "one ctest output buffer after two runs, got " .. outputs)
local windows = #vim.api.nvim_list_wins()
vim.cmd.normal "q"
check(#vim.api.nvim_list_wins() == windows - 1, "q closes the output split")
vim.cmd "silent! only"

-- Space c T: stem or stem_test names the test; unknown names notify.
vim.cmd.edit(dir .. "/src/widget.cpp")
wait_for("1 of 1 tests passed", cmake.cmd_test_file)
vim.cmd.edit(dir .. "/src/my-test.v2.cpp")
wait_for("1 of 1 tests passed", cmake.cmd_test_file)
vim.cmd.edit(dir .. "/src/bad.cpp")
wait_for("0 of 1 tests passed", cmake.cmd_test_file)
vim.cmd.edit(dir .. "/src/nothing.cpp")
wait_for("No CTest test named nothing or nothing_test", cmake.cmd_test_file)

-- Space c r lists built programs without CMake's own files.
local programs = vim.tbl_map(function(path)
  return path:sub(#dir + 2)
end, cmake.programs(dir))
table.sort(programs)
check(
  vim.deep_equal(programs, { "build/app", "build/bad", "build/sub/suite", "build/widget_test" }),
  "programs: " .. vim.inspect(programs)
)

-- Space c r starts the program with split arguments, no shell involved.
vim.cmd "only"
-- A shell would read the quotes as one argument; the documented rule splits on spaces, so the program sees two.
cmake.run_program(dir, dir .. "/build/app", "'one two'")
check(
  vim.wait(10000, function()
    return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n"):find("args 2", 1, true) ~= nil
  end, 50),
  "program received two arguments"
)
vim.cmd "stopinsert | only!"

-- Output formats from real tools: Apple clang assert and glibc assert.
local parsed = cmake.parse(
  "Assertion failed: (x == 1), function main, file a.cpp, line 7.\nprog: a.cpp:9: int main(): Assertion `y' failed.",
  dir
)
check(
  #parsed == 2 and parsed[1].lnum == 7 and parsed[2].lnum == 9 and parsed[2].text:find("`y'", 1, true),
  "assert parse: " .. vim.inspect(parsed)
)

-- Boost.Test's fatal error line, as ctest prints it with colors on.
local boost =
  '/p/transport_test.cpp:72: \27[4;31;49mfatal error: in "a": critical check n == 2u has failed [1 != 2]\27[0;39;49m'
parsed = cmake.parse(boost, dir)
check(
  #parsed == 1 and parsed[1].lnum == 72 and parsed[1].text:find("critical check n == 2u", 1, true),
  "fatal error parse: " .. vim.inspect(parsed)
)

vim.fn.delete(dir, "rf")
vim.fn.delete(empty, "rf")
print "CMake runner configures, builds and tests a fixture project"
vim.cmd "qa!"
