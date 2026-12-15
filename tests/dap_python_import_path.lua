-- Run with: nvim --headless -u NONE -l tests/dap_python_import_path.lua
-- Intent: "Python: current file" (Space d c) runs a script that imports a
-- sibling-folder package from the project root, e.g. `import binary_tree.tree`.
package.path = "./lua/?.lua;./lua/?/init.lua;" .. package.path
local dap = { adapters = {}, configurations = {} }
package.loaded.dap = dap
dofile "lua/configs/dap/python.lua"
local config = dap.configurations.python[1]
assert(config.name == "Python: current file")

local root = vim.fn.tempname()
vim.fn.mkdir(root .. "/binary_tree", "p")
vim.fn.writefile({ "class TreeNode: pass" }, root .. "/binary_tree/tree.py")
vim.fn.writefile({ "from binary_tree.tree import TreeNode", "print(TreeNode.__name__)" }, root .. "/binary_tree/script.py")

-- nvim-dap expands ${workspaceFolder} itself; do the same for the entry's env.
local env = { PATH = vim.env.PATH }
for key, value in pairs(config.env or {}) do
  env[key] = (value:gsub("%${workspaceFolder}", root))
end
local result = vim.system({ "python3", root .. "/binary_tree/script.py" }, { cwd = root, env = env, clear_env = true, text = true }):wait()
vim.fn.delete(root, "rf")
assert(result.code == 0, "script failed: " .. result.stderr)
assert(result.stdout == "TreeNode\n", result.stdout)
print "Python debug entry puts the project root on the import path"
