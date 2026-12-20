require "nvchad.mappings"

-- add yours here

local map = vim.keymap.set

map("n", ";", ":", { desc = "CMD enter command mode" })
map("i", "jk", "<ESC>")

map("n", "]c", function()
  if vim.wo.diff then
    vim.cmd.normal { vim.v.count1 .. "]c", bang = true }
  else
    require("gitsigns").nav_hunk("next", { count = vim.v.count1 })
  end
end, { desc = "Git next changed hunk" })

map("n", "[c", function()
  if vim.wo.diff then
    vim.cmd.normal { vim.v.count1 .. "[c", bang = true }
  else
    require("gitsigns").nav_hunk("prev", { count = vim.v.count1 })
  end
end, { desc = "Git previous changed hunk" })

map("n", "<leader>hp", "<cmd>Gitsigns preview_hunk<CR>", { desc = "Git preview hunk" })
map("n", "<leader>hi", "<cmd>Gitsigns preview_hunk_inline<CR>", { desc = "Git preview hunk inline" })
map("n", "<leader>hs", "<cmd>Gitsigns stage_hunk<CR>", { desc = "Git stage or unstage hunk" })
map("x", "<leader>hs", ":Gitsigns stage_hunk<CR>", { desc = "Git stage or unstage selected lines" })
map("n", "<leader>tw", "<cmd>Gitsigns toggle_word_diff<CR>", { desc = "Git toggle word differences" })
map({ "o", "x" }, "ih", "<cmd>Gitsigns select_hunk<CR>", { desc = "Git select hunk" })
map("n", "<leader>hd", "<cmd>Gitsigns diffthis<CR>", { desc = "Git diff current file" })
map("n", "<leader>gd", "<cmd>Gitsigns diff<CR>", { desc = "Git repository diff" })
map("n", "<leader>gc", ":Gitsigns diff ", { desc = "Git compare branches or commits" })
map(
  "n",
  "<leader>gg",
  "<cmd>tabnew<CR><cmd>terminal git log --oneline --graph --decorate --all<CR>",
  { desc = "Git graph" }
)
map("n", "<leader>gl", "<cmd>Gitsigns diff HEAD~1..HEAD<CR>", { desc = "Git diff latest commit" })
map("n", "<leader>gp", "<cmd>Gitsigns diff origin/main...HEAD<CR>", { desc = "Git PR diff against origin/main" })

map("n", "<leader>ua", function()
  vim.g.autosave_enabled = vim.g.autosave_enabled == false
  vim.notify("Autosave " .. (vim.g.autosave_enabled and "enabled" or "disabled"), vim.log.levels.INFO)
end, { desc = "Toggle autosave" })

map("n", "<leader>um", function()
  local messages = vim.fn.execute "messages"
  vim.cmd.enew()
  vim.bo.buftype = "nofile"
  vim.bo.bufhidden = "wipe"
  vim.bo.swapfile = false
  vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(messages, "\n", { trimempty = true }))
  vim.bo.modified = false
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
end, { desc = "Show messages in a new buffer" })

map("n", "<leader>ip", function()
  require("configs.image_preview").open()
end, { desc = "Open image under cursor in Preview" })
vim.api.nvim_create_user_command("ImagePreview", function()
  require("configs.image_preview").open()
end, { desc = "Open the image under the cursor in macOS Preview" })

map("n", "<leader>oh", function()
  if vim.bo.filetype ~= "html" or vim.bo.buftype ~= "" then
    vim.notify("Open an HTML file first", vim.log.levels.WARN)
    return
  end

  local path = vim.api.nvim_buf_get_name(0)
  if vim.fn.filereadable(path) == 0 then
    vim.notify("Save the HTML file before opening it in the browser", vim.log.levels.WARN)
    return
  end

  vim.system({ "open", path }, { text = true }, vim.schedule_wrap(function(result)
    if result.code ~= 0 then
      vim.notify("Could not open HTML file in browser: " .. vim.trim(result.stderr or ""), vim.log.levels.ERROR)
    end
  end))
end, { desc = "Open current HTML file in browser" })

map({ "n", "x" }, "<leader>fm", function()
  require("configs.conform").format_buffer()
end, { desc = "Format file (C and C++ only with a .clang-format)" })

-- C and C++ with CMake; NvChad's <leader>ch and <leader>cm stay.
map("n", "<leader>cc", function()
  require("configs.cmake").cmd_configure()
end, { desc = "CMake configure (Debug)" })
map("n", "<leader>cb", function()
  require("configs.cmake").cmd_build()
end, { desc = "CMake build" })
map("n", "<leader>ct", function()
  require("configs.cmake").cmd_test()
end, { desc = "CMake build and run all tests" })
map("n", "<leader>cT", function()
  require("configs.cmake").cmd_test_file()
end, { desc = "CMake build and run this file's test" })
map("n", "<leader>cr", function()
  require("configs.cmake").cmd_run()
end, { desc = "CMake run a built program" })
map("n", "<leader>co", function()
  require("configs.cmake").cmd_switch()
end, { desc = "Switch header and source" })

-- map({ "n", "i", "v" }, "<C-s>", "<cmd> w <cr>")
