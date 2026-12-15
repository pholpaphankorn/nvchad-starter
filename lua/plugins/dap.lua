return {
  {
    "mfussenegger/nvim-dap",
    ft = { "python", "javascript", "javascriptreact", "typescript", "typescriptreact", "c", "cpp" },
    cmd = {
      "DapContinue",
      "DapToggleBreakpoint",
      "DapStepOver",
      "DapStepInto",
      "DapStepOut",
      "DapTerminate",
      "DapShowLog",
    },
    keys = {
      {
        "<leader>dc",
        function()
          require("dap").continue()
        end,
        desc = "Debug start or continue",
      },
      {
        "<leader>db",
        function()
          require("dap").toggle_breakpoint()
        end,
        desc = "Debug toggle breakpoint",
      },
      {
        "<leader>dB",
        function()
          vim.ui.input({ prompt = "Breakpoint condition: " }, function(condition)
            if condition and condition ~= "" then
              require("dap").set_breakpoint(condition)
            end
          end)
        end,
        desc = "Debug conditional breakpoint",
      },
      {
        "<leader>do",
        function()
          require("dap").step_over()
        end,
        desc = "Debug step over",
      },
      {
        "<leader>di",
        function()
          require("dap").step_into()
        end,
        desc = "Debug step into",
      },
      {
        "<leader>dO",
        function()
          require("dap").step_out()
        end,
        desc = "Debug step out",
      },
      {
        "<leader>dt",
        function()
          require("dap").terminate()
        end,
        desc = "Debug terminate",
      },
      {
        "<leader>de",
        function()
          require("configs.dap.debug").show_last_report()
        end,
        desc = "Debug show exception or failed output",
      },
      {
        "<leader>dE",
        function()
          require("configs.dap.debug").toggle_raised()
        end,
        desc = "Debug toggle pause on raised exceptions",
      },
      {
        "<leader>dS",
        function()
          require("configs.dap.debug").pick_session()
        end,
        desc = "Debug sessions",
      },
      {
        "<leader>dl",
        function()
          require("dap").run_last()
        end,
        desc = "Debug run last configuration",
      },
      {
        "<leader>dr",
        function()
          require("dap").repl.toggle()
        end,
        desc = "Debug toggle console",
      },
      {
        "<leader>dh",
        function()
          require("dap.ui.widgets").hover()
        end,
        desc = "Debug inspect under cursor",
      },
      {
        "<leader>dv",
        function()
          local widgets = require "dap.ui.widgets"
          widgets.centered_float(widgets.scopes)
        end,
        desc = "Debug variables and scopes",
      },
      {
        "<leader>df",
        function()
          local widgets = require "dap.ui.widgets"
          widgets.centered_float(widgets.frames)
        end,
        desc = "Debug stack frames",
      },
    },
    config = function()
      require "configs.dap"
      require("configs.dap.debug").setup()
    end,
  },
}
