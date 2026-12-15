-- Run with: nvim --headless -u NONE -l tests/cpp_format.lua
-- Needs Mason's clangd and clang-format, plus conform.nvim, nvim-lspconfig and NvChad in lazy's data dir.
-- Intent: NVIM-11 - C and C++ are formatted on save only when a .clang-format
-- is found above the file; clangd's fallback style never reformats them.
local root = vim.fn.getcwd()
local data = vim.fn.stdpath "data"
vim.opt.rtp:prepend(root)
for _, plugin in ipairs { "conform.nvim", "nvim-lspconfig", "NvChad", "base46", "ui", "volt" } do
  vim.opt.rtp:append(data .. "/lazy/" .. plugin)
end
package.path = root .. "/lua/?.lua;" .. root .. "/lua/?/init.lua;" .. package.path
vim.env.PATH = data .. "/mason/bin:" .. vim.env.PATH
vim.g.base46_cache = data .. "/base46/"
vim.cmd "filetype on"

local function fail(message)
  io.stderr:write("FAIL: " .. message .. "\n")
  vim.cmd "cquit 1"
end
local function check(ok, message)
  if not ok then
    fail(message)
  end
end

-- The first run of a freshly installed clang-format can exceed the 500 ms save timeout; warm it so the test measures the rule.
vim.fn.system { "clang-format", "--version" }
require("conform").setup(require "configs.conform")
require "configs.lspconfig"
local clangd = vim.lsp.config.clangd
check(
  vim.tbl_contains(clangd.cmd, "--fallback-style=none") and vim.tbl_contains(clangd.cmd, "--background-index"),
  "clangd flags: " .. vim.inspect(clangd.cmd)
)

local messy = { "int main( ){int  x=1;", "return x;}" }
local function saved(dir, name)
  vim.fn.mkdir(vim.fs.dirname(dir .. "/" .. name), "p")
  local file = dir .. "/" .. name
  vim.fn.writefile(messy, file)
  vim.cmd("edit! " .. vim.fn.fnameescape(file))
  vim.wait(10000, function()
    return #vim.lsp.get_clients { bufnr = 0, name = "clangd" } > 0
  end, 50)
  check(
    #vim.lsp.get_clients { bufnr = 0, name = "clangd" } == 1,
    "clangd must be attached so its fallback could format"
  )
  vim.api.nvim_buf_set_lines(0, 0, -1, false, messy)
  vim.cmd "silent write"
  return vim.fn.readfile(file)
end

local base = vim.uv.fs_realpath(vim.fn.tempname() .. "_fmt") or vim.fn.tempname() .. "_fmt"
vim.fn.mkdir(base, "p")
base = vim.uv.fs_realpath(base)

-- No style file: a .cpp and a .c file stay exactly as written, with clangd attached.
check(vim.deep_equal(saved(base .. "/plain", "a.cpp"), messy), "cpp without .clang-format must not change")
check(vim.deep_equal(saved(base .. "/plain", "a.c"), messy), "c without .clang-format must not change")

-- Space f m follows the same rule and says why it skipped.
local notices = {}
local original = vim.notify
vim.notify = function(message)
  table.insert(notices, message)
end
vim.cmd("edit! " .. vim.fn.fnameescape(base .. "/plain/a.cpp"))
require("configs.conform").format_buffer()
vim.notify = original
check(notices[1] and notices[1]:find("No .clang-format", 1, true), "skip notice: " .. vim.inspect(notices))
check(vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), messy), "Space f m must not change the buffer")

-- A style file in a parent folder turns clang-format on, with that file's style.
local formatted = saved(base .. "/styled", "src/a.cpp")
check(vim.deep_equal(formatted, messy), "no style yet in styled/src")
vim.fn.writefile({ "BasedOnStyle: LLVM", "IndentWidth: 4" }, base .. "/styled/.clang-format")
formatted = saved(base .. "/styled", "src/a.cpp")
check(
  vim.deep_equal(formatted, { "int main() {", "    int x = 1;", "    return x;", "}" }),
  "formatted with the parent .clang-format: " .. vim.inspect(formatted)
)

-- CMake files are never formatted, even with neocmakelsp attached and offering to format.
-- neocmakelsp indents the body of an if(); an unformatted body is what its edit would change.
local cmake_messy = { "project(demo)", "if(A)", "message(hi)", "endif()" }
local cmake_file = base .. "/styled/CMakeLists.txt"
vim.fn.writefile(cmake_messy, cmake_file)
vim.cmd("edit! " .. vim.fn.fnameescape(cmake_file))
vim.wait(10000, function()
  return #vim.lsp.get_clients { bufnr = 0, name = "neocmake" } > 0
end, 50)
check(
  #vim.lsp.get_clients { bufnr = 0, name = "neocmake" } == 1,
  "neocmake must be attached so its formatting could run"
)
vim.api.nvim_buf_set_lines(0, 0, -1, false, cmake_messy)
vim.cmd "silent write"
check(
  vim.deep_equal(vim.fn.readfile(cmake_file), cmake_messy),
  "CMakeLists.txt must not change: " .. vim.inspect(vim.fn.readfile(cmake_file))
)

print "C and C++ format only with a .clang-format and never through clangd"
vim.fn.delete(base, "rf")
vim.cmd "qa!"
