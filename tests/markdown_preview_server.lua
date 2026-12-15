-- Run with: MKDP_DIR=<markdown-preview.nvim checkout, app built> \
--   nvim --headless -u NONE -l tests/markdown_preview_server.lua
-- Intent: Space m p previews Markdown in a browser, including relative images
-- whose names contain spaces. The browser is replaced by a URL-capturing function.
local dir = vim.env.MKDP_DIR or (vim.fn.stdpath "data" .. "/lazy/markdown-preview.nvim")
assert(vim.uv.fs_stat(dir .. "/app/node_modules"), "build the plugin first: cd app && npm install (" .. dir .. ")")
vim.cmd "filetype plugin on"
vim.opt.rtp:prepend(dir)
vim.cmd "runtime plugin/mkdp.vim"

local tmp = vim.uv.fs_realpath((function() local t = vim.fn.tempname(); vim.fn.mkdir(t .. "/my docs", "p"); return t end)())
local png = vim.base64.decode "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
local f = assert(io.open(tmp .. "/my docs/my pic.png", "wb"))
f:write(png)
f:close()
vim.fn.writefile({ "# Title", "", "![alt](my%20pic.png)" }, tmp .. "/my docs/doc.md")

vim.g.mkdp_port = "18766"
vim.g.mkdp_browserfunc = "CaptureUrl"
vim.cmd [[function! CaptureUrl(url)
  let g:captured = a:url
endfunction]]
vim.cmd("edit " .. vim.fn.fnameescape(tmp .. "/my docs/doc.md"))
vim.cmd "MarkdownPreview"
assert(vim.wait(10000, function() return vim.g.captured ~= nil end, 50), "preview did not open a URL")

-- Async: blocking nvim would stall the server, which asks nvim for buffer data.
local function get(url)
  local out
  vim.system({ "curl", "-s", "-m", "10", "-o", "/dev/null", "-w", "%{http_code} %{size_download}", "-H", "Referer: " .. vim.g.captured, url },
    { text = true }, function(r) out = r.stdout end)
  vim.wait(12000, function() return out ~= nil end, 20)
  return out
end

-- The page script rewrites a relative src to /_local_image_<src>.
local page = get(vim.g.captured)
local image = get "http://localhost:18766/_local_image_my%20pic.png"
local missing = get "http://localhost:18766/_local_image_nope.png"
vim.cmd "MarkdownPreviewStop"
vim.wait(300)
assert(page:match "^200", "page: " .. tostring(page))
assert(image == "200 " .. #png, "image: " .. tostring(image))
assert(missing:match "^404", "missing: " .. tostring(missing))
print "markdown_preview_server: ok"
os.exit(0)
