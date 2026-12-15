local dap = require "dap"
local cmake = require "configs.cmake"

-- codelldb is Mason's LLDB adapter; "lldb" is the name older launch.json files use.
dap.adapters.codelldb = {
  type = "executable",
  command = vim.fn.stdpath "data" .. "/mason/bin/codelldb",
}
dap.adapters.lldb = dap.adapters.codelldb

-- A launch configuration that has to build first cannot be a plain table: the
-- build is asynchronous. nvim-dap calls a configuration's metatable __call
-- inside a coroutine before it starts the session, so __call can wait for the
-- build and for pickers, then return the finished table. Returning dap.ABORT
-- as program stops the run; the compiler errors are already in the quickfix list.
local function await(start)
  local co = coroutine.running()
  start(function(...)
    local results = { n = select("#", ...), ... }
    -- Resume after the yield below even when start calls back immediately.
    vim.schedule(function()
      coroutine.resume(co, unpack(results, 1, results.n))
    end)
  end)
  return coroutine.yield()
end

local function aborted(message)
  if message then
    vim.notify(message, vim.log.levels.WARN, { title = "Debug" })
  end
  return { type = "codelldb", request = "launch", name = "aborted", program = dap.ABORT }
end

local function choose(items, opts)
  return await(function(done)
    vim.ui.select(items, opts, done)
  end)
end

local function build_root()
  local root = cmake.root()
  if not root then
    vim.notify("No CMakeLists.txt with project() found above this file", vim.log.levels.WARN, { title = "Debug" })
    return nil
  end
  local ok = await(function(done)
    cmake.build(root, done)
  end)
  return ok and root or nil
end

local function launch(name, resolve)
  return setmetatable({ type = "codelldb", request = "launch", name = name }, {
    __call = function(config)
      local root = build_root()
      if not root then
        return aborted()
      end
      local resolved = resolve(root)
      if not resolved then
        return aborted()
      end
      return vim.tbl_extend("force", config, resolved, { terminal = "integrated" })
    end,
  })
end

local function split_args(text)
  return text and vim.split(vim.trim(text), "%s+", { trimempty = true }) or {}
end

local function pick_test(root)
  local result = await(function(done)
    vim.system({ "ctest", "--test-dir", root .. "/build", "--show-only=json-v1" }, { text = true }, function(res)
      done(res)
    end)
  end)
  local ok, decoded = pcall(vim.json.decode, result.stdout or "")
  local tests = ok and type(decoded) == "table" and decoded.tests or {}
  if #tests == 0 then
    vim.notify("CTest lists no tests for this project", vim.log.levels.WARN, { title = "Debug" })
    return nil
  end
  local chosen
  for _, name in ipairs(cmake.test_names()) do
    for _, test in ipairs(tests) do
      if test.name == name then
        chosen = chosen or test
      end
    end
  end
  chosen = chosen
    or choose(tests, {
      prompt = "Debug test",
      format_item = function(test)
        return test.name
      end,
    })
  if not chosen then
    return nil
  end
  local command = chosen.command
  local cwd = root .. "/build"
  for _, property in ipairs(chosen.properties or {}) do
    if property.name == "WORKING_DIRECTORY" then
      cwd = property.value
    end
  end
  return { program = command[1], args = vim.list_slice(command, 2), cwd = cwd }
end

local function pick_program(root)
  local programs = cmake.programs(root)
  if #programs == 0 then
    vim.notify("No built program in build/", vim.log.levels.WARN, { title = "Debug" })
    return nil
  end
  local program = choose(programs, {
    prompt = "Debug program",
    format_item = function(path)
      return path:sub(#root + 2)
    end,
  })
  if not program then
    return nil
  end
  local args = await(function(done)
    vim.ui.input({ prompt = "Arguments: " }, done)
  end)
  if args == nil then
    return nil
  end
  return { program = program, args = split_args(args), cwd = root }
end

dap.configurations.cpp = {
  launch("C++: debug a CTest test", pick_test),
  launch("C++: debug a program in build/", pick_program),
  {
    type = "codelldb",
    request = "attach",
    name = "C++: attach to process",
    pid = function()
      return require("dap.utils").pick_process()
    end,
  },
}
dap.configurations.c = dap.configurations.cpp
