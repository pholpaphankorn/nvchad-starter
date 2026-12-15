require("nvchad.configs.lspconfig").defaults()

-- Conform handles formatting; ESLint supplies diagnostics and code actions.
vim.lsp.config("eslint", { settings = { format = false } })

-- --fallback-style=none: without a .clang-format clangd must not invent a style
-- (its LLVM fallback would rewrite most of a project that has no style file).
-- --query-driver lets clangd ask Apple's compilers for their system include paths.
vim.lsp.config("clangd", {
  cmd = {
    "clangd",
    "--background-index",
    "--fallback-style=none",
    "--query-driver=/usr/bin/c++,/usr/bin/clang++,/Library/Developer/CommandLineTools/usr/bin/clang++",
  },
})

local servers = { "html", "cssls", "basedpyright", "tsc", "eslint", "clangd", "neocmake" }
vim.lsp.enable(servers)

-- read :h vim.lsp.config for changing options of lsp servers
