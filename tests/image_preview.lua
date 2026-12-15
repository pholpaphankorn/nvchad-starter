-- Run with: nvim --headless -u NONE -l tests/image_preview.lua
-- Intent: Space i p / :ImagePreview open images in macOS Preview through an
-- argument list, with Markdown links resolved against the document's folder.
local root = vim.fn.getcwd()
vim.opt.rtp:prepend(root)
package.path = root .. "/lua/?.lua;" .. package.path
local preview = require "configs.image_preview"

local tmp = vim.fn.tempname()
vim.fn.mkdir(tmp, "p")
tmp = vim.uv.fs_realpath(tmp)
local docs = tmp .. "/my docs"
vim.fn.mkdir(docs .. "/img dir", "p")
local png = vim.base64.decode "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
for _, name in ipairs { "my pic.png", "img dir/a$b;c.PNG" } do
  local f = assert(io.open(docs .. "/" .. name, "wb"))
  f:write(png)
  f:close()
end
local f = assert(io.open(docs .. "/notes.txt", "w"))
f:write "text"
f:close()
local doc = docs .. "/doc.md"

local function eq(actual, expected, label)
  assert(vim.deep_equal(actual, expected), label .. ": " .. vim.inspect(actual) .. " ~= " .. vim.inspect(expected))
end

-- Launcher argument list keeps a name with spaces as one argument.
eq(preview.command { kind = "file", path = "/a b/my pic.png" }, { "open", "-a", "Preview", "/a b/my pic.png" }, "file command")
eq(preview.command { kind = "url", path = "https://x.test/a.png" }, { "open", "https://x.test/a.png" }, "url command")

-- Links under the cursor.
local line = "see ![alt text](my%20pic.png) and [site](https://x.test/a.png \"title\") and ![b](<img dir/a$b;c.PNG>)"
eq(preview.link_at(line, line:find "alt"), "my pic.png", "encoded name")
eq(preview.link_at(line, line:find("%(my") + 3), "my pic.png", "inside parentheses")
eq(preview.link_at(line, line:find "site"), "https://x.test/a.png", "url with title")
eq(preview.link_at(line, line:find "img dir"), "img dir/a$b;c.PNG", "angle brackets")
eq(preview.link_at(line, 1), nil, "cursor outside any link")

-- Relative links resolve against the document's folder, not the working directory.
local elsewhere = tmp .. "/elsewhere"
vim.fn.mkdir(elsewhere, "p")
vim.cmd("cd " .. vim.fn.fnameescape(elsewhere))
local ctx = { filetype = "markdown", name = doc, line = "![a](my%20pic.png)", col = 3 }
eq(preview.resolve(ctx), { kind = "file", path = docs .. "/my pic.png" }, "relative link from another cwd")
ctx.line = "![a](img%20dir/a$b;c.PNG)"
eq(preview.resolve(ctx), { kind = "file", path = docs .. "/img dir/a$b;c.PNG" }, "uppercase extension and shell characters")
ctx.line = "![a](https://x.test/a.png)"
eq(preview.resolve(ctx), { kind = "url", path = "https://x.test/a.png" }, "http link")

-- Other sources: image buffer, nvim-tree entry.
eq(preview.resolve { filetype = "", name = docs .. "/my pic.png", line = "", col = 1 }, { kind = "file", path = docs .. "/my pic.png" }, "image buffer")
eq(preview.resolve { filetype = "NvimTree", name = "NvimTree_1", tree_path = docs .. "/my pic.png" }, { kind = "file", path = docs .. "/my pic.png" }, "tree entry")

-- Missing and unsupported files give a message and no target.
local _, missing = preview.resolve { filetype = "markdown", name = doc, line = "![a](nope.png)", col = 3 }
assert(missing:find "not found", missing)
local _, unsupported = preview.resolve { filetype = "", name = docs .. "/notes.txt", line = "", col = 1 }
assert(unsupported:find "Not an image", unsupported)
local _, nothing = preview.resolve { filetype = "NvimTree", name = "NvimTree_1" }
assert(nothing:find "No file", nothing)

-- End to end through :ImagePreview with a recording stand-in for `open`.
local bin = tmp .. "/bin"
vim.fn.mkdir(bin, "p")
local log = tmp .. "/argv.log"
vim.fn.writefile({ "#!/bin/sh", 'for a in "$@"; do printf "[%s]" "$a" >> "' .. log .. '"; done', 'printf "\\n" >> "' .. log .. '"' }, bin .. "/open")
vim.uv.fs_chmod(bin .. "/open", tonumber("755", 8))
vim.env.PATH = bin .. ":" .. vim.env.PATH
vim.cmd "runtime! plugin/*.lua"
vim.api.nvim_create_user_command("ImagePreview", function() preview.open() end, {})

local notified = {}
vim.notify = function(message) table.insert(notified, message) end

local function run_and_wait(expect_launch)
  local before = vim.fn.filereadable(log) == 1 and #vim.fn.readfile(log) or 0
  vim.cmd "ImagePreview"
  if expect_launch then
    assert(vim.wait(5000, function() return vim.fn.filereadable(log) == 1 and #vim.fn.readfile(log) > before end, 20), "open was not launched")
  else
    vim.wait(300)
    assert((vim.fn.filereadable(log) == 1 and #vim.fn.readfile(log) or 0) == before, "open launched unexpectedly")
  end
  return vim.fn.filereadable(log) == 1 and vim.fn.readfile(log)[before + 1] or nil
end

vim.cmd("edit " .. vim.fn.fnameescape(doc))
vim.bo.filetype = "markdown"
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "![a](my%20pic.png)", "![b](missing.png)" })
vim.api.nvim_win_set_cursor(0, { 1, 3 })
eq(run_and_wait(true), "[-a][Preview][" .. docs .. "/my pic.png]", "launched argv")
vim.api.nvim_win_set_cursor(0, { 2, 3 })
run_and_wait(false)
assert(notified[#notified]:find "not found", "missing file message")

print "image_preview: ok"
os.exit(0)
