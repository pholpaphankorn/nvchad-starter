-- Opens images in macOS Preview. Apple Terminal cannot draw images, so the
-- picture opens in its own window instead of inside the buffer.
local M = {}

-- Formats macOS Preview opens; svg is left out because Preview renders it as text.
local extensions = {
  png = true, jpg = true, jpeg = true, gif = true, tif = true, tiff = true,
  bmp = true, heic = true, webp = true, ico = true, pdf = true,
}

local function notify(message)
  vim.notify(message, vim.log.levels.WARN)
end

local function is_image(path)
  local ext = path:match "%.([^./\\]+)$"
  return ext ~= nil and extensions[ext:lower()] == true
end

-- Returns the target of a Markdown link `[text](target)` or `![alt](target)`
-- that covers the 1-based column, or nil. Handles `<target with spaces>`,
-- optional titles and percent-encoded names.
function M.link_at(line, col)
  local init = 1
  while true do
    local open = line:find("%]%(", init)
    if not open then
      return nil
    end
    local start = open + 2
    local target, stop
    if line:sub(start, start) == "<" then
      local close = line:find(">", start + 1, true)
      if close then
        target, stop = line:sub(start + 1, close - 1), close
      end
    end
    if not target then
      local close = line:find(")", start, true)
      if not close then
        return nil
      end
      target, stop = line:sub(start, close - 1):match "^(%S+)", close
      target = target or ""
    end
    -- The link begins at its opening "[" (or "![").
    local bracket = line:sub(1, open):match "()!?%[[^%[]*$" or open
    if col >= bracket and col <= stop then
      if target:match "^https?://" then
        return target
      end
      return (target:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16))
      end))
    end
    init = open + 2
  end
end

-- Chooses what to open. ctx: { filetype, name, line, col, tree_path }.
-- Returns { kind = "file" | "url", path = ... } or nil, message.
function M.resolve(ctx)
  local target
  if ctx.filetype == "NvimTree" then
    target = ctx.tree_path
    if not target then
      return nil, "No file under the cursor"
    end
  elseif ctx.filetype == "markdown" then
    local link = M.link_at(ctx.line or "", ctx.col or 1)
    if link then
      if link:match "^https?://" then
        return { kind = "url", path = link }
      end
      if link:sub(1, 1) == "/" then
        target = link
      else
        local dir = vim.fn.fnamemodify(ctx.name, ":p:h")
        target = vim.fs.normalize(dir .. "/" .. link)
      end
    end
  end
  target = target or (ctx.name ~= "" and ctx.name or nil)
  if not target then
    return nil, "No image under the cursor"
  end
  if not is_image(target) then
    return nil, "Not an image Preview can open: " .. target
  end
  if vim.fn.filereadable(target) == 0 then
    return nil, "Image not found: " .. target
  end
  return { kind = "file", path = target }
end

-- The argument list keeps names with spaces or shell characters intact.
function M.command(target)
  if target.kind == "url" then
    return { "open", target.path }
  end
  return { "open", "-a", "Preview", target.path }
end

M.launch = function(cmd)
  vim.system(cmd, { detach = true }, function(result)
    if result.code ~= 0 then
      vim.schedule(function()
        notify("open failed: " .. (result.stderr or ""))
      end)
    end
  end)
end

function M.open()
  local ctx = {
    filetype = vim.bo.filetype,
    name = vim.api.nvim_buf_get_name(0),
    line = vim.api.nvim_get_current_line(),
    col = vim.api.nvim_win_get_cursor(0)[2] + 1,
  }
  if ctx.filetype == "NvimTree" then
    local ok, api = pcall(require, "nvim-tree.api")
    local node = ok and api.tree.get_node_under_cursor() or nil
    ctx.tree_path = node and node.type == "file" and node.absolute_path or nil
  end
  local target, message = M.resolve(ctx)
  if not target then
    notify(message)
    return
  end
  M.launch(M.command(target))
end

return M
