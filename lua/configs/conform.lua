-- read :h vim.lsp.config for changing options of lsp servers
local C_FAMILY = { c = true, cpp = true }

-- clang-format runs only for projects that ship a style file: with none it
-- falls back to LLVM style and would reformat code the project never styled.
local function has_style_file(filename)
  return vim.fs.find({ ".clang-format", "_clang-format" }, { path = filename, upward = true })[1] ~= nil
end

local function lsp_format_for(bufnr)
  -- clangd would format with its fallback style, so C and C++ never use the LSP.
  return C_FAMILY[vim.bo[bufnr].filetype] and "never" or "fallback"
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
    -- These options will be passed to conform.format()
    -- quiet: skipping a project without a style file is the rule, not a problem to announce on every save.
    return { timeout_ms = 500, lsp_format = lsp_format_for(bufnr), quiet = C_FAMILY[vim.bo[bufnr].filetype] }
  end,
}

-- Space f m: same rule as format on save, with a notice when C or C++ is skipped.
function options.format_buffer()
  local bufnr = vim.api.nvim_get_current_buf()
  if C_FAMILY[vim.bo[bufnr].filetype] and not has_style_file(vim.api.nvim_buf_get_name(bufnr)) then
    vim.notify("No .clang-format found above this file; C and C++ are not formatted", vim.log.levels.INFO)
    return
  end
  require("conform").format { lsp_format = lsp_format_for(bufnr) }
end

return options
