-- clangd and neocmakelsp format with their own defaults, so conform must never
-- fall back to the LSP for these filetypes.
local NO_LSP = { c = true, cpp = true, cmake = true }
local C_FAMILY = { c = true, cpp = true }

-- clang-format runs only for projects that ship a style file: with none it
-- falls back to LLVM style and would reformat code the project never styled.
local function has_style_file(filename)
  return vim.fs.find({ ".clang-format", "_clang-format" }, { path = filename, upward = true })[1] ~= nil
end

-- Why a buffer is not formatted, or nil when it may be.
local function skip_reason(bufnr)
  local filetype = vim.bo[bufnr].filetype
  if filetype == "cmake" then
    return "CMake files are not formatted"
  end
  if C_FAMILY[filetype] and not has_style_file(vim.api.nvim_buf_get_name(bufnr)) then
    return "No .clang-format found above this file; C and C++ are not formatted"
  end
end

local function lsp_format_for(bufnr)
  return NO_LSP[vim.bo[bufnr].filetype] and "never" or "fallback"
end

local options = {
  formatters_by_ft = {
    lua = { "stylua" },
    python = { "ruff_format" },
    javascript = { "prettier" },
    javascriptreact = { "prettier" },
    typescript = { "prettier" },
    typescriptreact = { "prettier" },
    css = { "prettier" },
    html = { "prettier" },
    c = { "clang-format" },
    cpp = { "clang-format" },
  },

  formatters = {
    ["clang-format"] = {
      condition = function(_, ctx)
        return has_style_file(ctx.filename)
      end,
    },
  },

  format_on_save = function(bufnr)
    -- Skipping is the rule here, so it stays silent; a missing clang-format or a bad style file still reports.
    if skip_reason(bufnr) then
      return nil
    end
    -- These options will be passed to conform.format()
    return { timeout_ms = 500, lsp_format = lsp_format_for(bufnr) }
  end,
}

-- Space f m: same rule as format on save, with a notice when a file is skipped.
function options.format_buffer()
  local bufnr = vim.api.nvim_get_current_buf()
  local reason = skip_reason(bufnr)
  if reason then
    vim.notify(reason, vim.log.levels.INFO)
    return
  end
  require("conform").format { lsp_format = lsp_format_for(bufnr) }
end

return options
