-- Session tracking, exception reports and exception-pause settings for nvim-dap.
-- Sessions are tracked from nvim-dap listeners: dap.status() is only a progress
-- string and still reads "Running" after the last session has ended.
local dap = require "dap"

local M = {}

-- Adapter types and the exception filters each one offers when the user asks to
-- pause on every raised exception. js-debug defaults to no pause at all, so it
-- gets "uncaught" explicitly; debugpy already pauses on uncaught exceptions.
-- codelldb's own default is cpp_throw, which pauses on every caught throw too,
-- so it gets no filters: asserts, uncaught throws and crashes still stop.
local ADAPTERS = {
  codelldb = { raised = { "cpp_throw" }, default = {} },
  lldb = { raised = { "cpp_throw" }, default = {} },
  debugpy = { raised = { "raised", "uncaught" }, default = "default" },
  python = { raised = { "raised", "uncaught" }, default = "default" },
  ["pwa-node"] = { raised = { "all" }, default = { "uncaught" } },
  ["pwa-chrome"] = { raised = { "all" }, default = { "uncaught" } },
}

local MAX_ENDED = 10

---@type table<number, table>
local records = {}
local last_report -- latest exception report or terminal fallback; survives session end
local raised = false
local float_win

local function redraw()
  vim.schedule(function()
    pcall(vim.cmd.redrawstatus, { bang = true })
  end)
end

local function root_of(session)
  while session.parent do
    session = session.parent
  end
  return session
end

-- nvim-dap clears a child's parent link when it closes, so remember children
-- to keep their late terminated events from appearing as separate sessions.
local child_ids = {}

local function record_for(session)
  if session.parent then
    child_ids[session.id] = true
  end
  local root = root_of(session)
  local record = records[root.id]
  if not record then
    record = { id = root.id, name = root.config.name or root.config.type, state = "running", session = root }
    records[root.id] = record
    local ended = {}
    for _, r in pairs(records) do
      if r.ended then
        table.insert(ended, r)
      end
    end
    table.sort(ended, function(a, b) return a.id < b.id end)
    for i = 1, #ended - MAX_ENDED do
      records[ended[i].id] = nil
    end
  end
  return record
end

local function sorted_records()
  local list = vim.tbl_values(records)
  table.sort(list, function(a, b) return a.id < b.id end)
  return list
end

-- nvim-dap names the terminal after the configuration, or after the session id
-- when that name is taken; an earlier run of the same configuration may still
-- own a buffer, so the newest match is the one for this session.
local function terminal_buffer(record)
  local found
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(buf)
    if name:find("[dap-terminal] " .. record.name, 1, true) or name:find("[dap-terminal] dap-" .. record.id, 1, true) then
      found = buf
    end
  end
  return found
end

local function close_float()
  if float_win and vim.api.nvim_win_is_valid(float_win) then
    vim.api.nvim_win_close(float_win, true)
  end
  float_win = nil
end

local NATIVE = { codelldb = true, lldb = true }

-- Native frames come from system libraries and the C++ runtime as well as the
-- program, so only files under the project's CMake root count.
local function project_root(session)
  local config = session.config
  local anchor = config.program or config.cwd
  local cmake = require "configs.cmake"
  local root = (type(anchor) == "string" and cmake.root(anchor)) or vim.fn.getcwd()
  return vim.uv.fs_realpath(root) or root
end

local function is_user_frame(frame, root)
  local path = frame.source and frame.source.path
  if not path or path:find "^<" or frame.presentationHint == "label" then
    return false
  end
  if root then
    local real = vim.uv.fs_realpath(path)
    return real ~= nil and real:sub(1, #root + 1) == root .. "/"
  end
  if frame.source.presentationHint == "deemphasize" or path:find("/node_modules/", 1, true) then
    return false
  end
  return vim.uv.fs_stat(path) ~= nil
end

---@param report table
---@return string[]
function M.report_lines(report)
  local lines = {}
  local title = report.type_name and (report.type_name .. ": " .. (report.message or "")) or report.message
  table.insert(lines, title or "Exception")
  table.insert(lines, ("(%s)"):format(report.session_name))
  table.insert(lines, "")
  if #report.frames > 0 then
    for _, frame in ipairs(report.frames) do
      table.insert(lines, ("%s:%d  %s"):format(vim.fn.fnamemodify(frame.path, ":~:."), frame.line, frame.name))
    end
  elseif report.stack_trace then
    vim.list_extend(lines, vim.split(report.stack_trace, "\n", { trimempty = true }))
  end
  return lines
end

local function open_float(lines, title)
  close_float()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].bufhidden = "wipe"
  vim.keymap.set("n", "q", close_float, { buffer = buf, nowait = true, desc = "Close exception report" })
  local width = math.max(20, math.min(100, vim.o.columns - 8))
  local height = 0
  for _, line in ipairs(lines) do
    height = height + math.max(1, math.ceil(vim.fn.strdisplaywidth(line) / width))
  end
  height = math.max(1, math.min(height, math.floor(vim.o.lines * 0.5)))
  float_win = vim.api.nvim_open_win(buf, false, {
    relative = "editor",
    width = width,
    height = height,
    row = 1,
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "center",
    focusable = true,
    zindex = 60,
  })
  vim.wo[float_win].wrap = true
  vim.wo[float_win].linebreak = true
  vim.wo[float_win].winhighlight = "NormalFloat:DiagnosticVirtualTextError,FloatBorder:DiagnosticError"
end

-- The adapter reports only "signal SIGABRT" for an assert or an uncaught throw;
-- the program's own message is in the terminal output.
---@param record table
---@return string? type_name, string? message
local function program_failure(record)
  local buf = terminal_buffer(record)
  if not buf then
    return nil
  end
  local raw = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  -- A terminal splits a long line at its width; rejoin rows that fill the whole width.
  local width = 0
  for _, line in ipairs(raw) do
    width = math.max(width, #line)
  end
  local lines = {}
  local carry = false
  for _, line in ipairs(raw) do
    if carry then
      lines[#lines] = lines[#lines] .. line
    else
      table.insert(lines, line)
    end
    carry = #line == width and width > 0
  end
  for i = #lines, 1, -1 do
    local line = lines[i]
    local type_name, message = line:match "libc%+%+abi: terminating due to uncaught exception of type (.-): (.*)$"
    if not type_name then
      type_name = line:match "libc%+%+abi: terminating due to uncaught exception of type (%S+)"
      message = type_name and ""
    end
    if not type_name then
      -- libstdc++: terminate called after throwing an instance of 'T' / what():  msg
      type_name = line:match "terminate called after throwing an instance of '([^']+)'"
      if type_name then
        message = (lines[i + 1] or ""):match "what%(%):%s*(.*)$" or ""
      end
    end
    if type_name then
      return type_name, vim.trim(message)
    end
    message = line:match "Assertion failed: (.*)$" or line:match "Assertion (`.-) failed"
    if message then
      return "Assertion failed", vim.trim(message)
    end
  end
end

local function show_report(report)
  open_float(M.report_lines(report), "Exception  (q closes)")
end

local function on_exception(session, body)
  local record = record_for(session)
  local thread_id = body.threadId
  local native = NATIVE[session.config.type]
  session:request("exceptionInfo", { threadId = thread_id }, function(err, info)
    if err or not info then
      -- A stop at __cxa_throw is a breakpoint, not an exception event, so the
      -- adapter may have no exception to describe.
      if not native then
        return
      end
      info = { description = body.description or "C++ exception thrown" }
    end
    local details = info.details or {}
    local report = {
      session_id = record.id,
      session_name = record.name,
      type_name = details.typeName,
      -- js-debug puts "Error: message" in exceptionId and only a generic
      -- "Paused on exception" in the stopped event, so that text comes last.
      message = info.description or info.exceptionId or details.message or body.description,
      stack_trace = details.stackTrace,
      frames = {},
    }
    local root = native and project_root(session) or nil
    session:request("stackTrace", { threadId = thread_id, levels = 30 }, function(_, trace)
      for _, frame in ipairs(trace and trace.stackFrames or {}) do
        if is_user_frame(frame, root) then
          table.insert(report.frames, { path = frame.source.path, line = frame.line, name = frame.name, frame = frame })
        end
      end
      local function publish()
        last_report = { kind = "exception", report = report, session_id = record.id }
        record.has_report = true
        -- Land on the first project frame rather than inside the runtime (native sessions only).
        local first = report.frames[1]
        if native and first and session.current_frame and session.current_frame.id ~= first.frame.id then
          session:_frame_set(first.frame)
        end
        show_report(report)
      end
      if native then
        -- The terminal receives the program's last words a moment after the stop.
        vim.defer_fn(function()
          local type_name, message = program_failure(record)
          if type_name then
            report.type_name, report.message = type_name, message
          end
          publish()
        end, 300)
      else
        vim.schedule(publish)
      end
    end)
  end)
end

local function finish(record)
  if record.finished then
    return
  end
  record.finished = true
  -- The exit code may arrive after the terminated event; decide once both are in.
  vim.defer_fn(function()
    local buf = terminal_buffer(record)
    record.terminal_buf = buf
    if (record.exit_code or 0) ~= 0 and not record.has_report then
      last_report = { kind = "terminal", session_id = record.id, buf = buf }
    end
    redraw()
  end, 300)
end

local function mark_ended(session)
  if session.parent or child_ids[session.id] then
    return
  end
  local record = record_for(session)
  record.state = "ended"
  record.ended = true
  finish(record)
  redraw()
end

local function set_state(session, state)
  local record = record_for(session)
  if record.ended then
    return
  end
  record.state = state
  if state == "running" then
    close_float()
  end
  redraw()
end

function M.setup()
  local after = dap.listeners.after
  local key = "configs.dap.debug"
  after.event_initialized[key] = function(session)
    set_state(session, "running")
  end
  after.event_continued[key] = function(session)
    set_state(session, "running")
  end
  after.event_stopped[key] = function(session, body)
    local state = body.reason == "exception" and "exception" or "paused"
    set_state(session, state)
    if state == "exception" then
      on_exception(session, body)
    elseif NATIVE[session.config.type] and body.reason == "breakpoint" and body.threadId then
      -- With the cpp_throw filter on, codelldb stops at __cxa_throw as a plain breakpoint.
      session:request("stackTrace", { threadId = body.threadId, levels = 1 }, function(_, trace)
        local top = trace and trace.stackFrames and trace.stackFrames[1]
        if top and top.name:find("__cxa_throw", 1, true) then
          set_state(session, "exception")
          on_exception(session, body)
        end
      end)
    end
  end
  after.event_exited[key] = function(session, body)
    if child_ids[session.id] and not session.parent then
      return
    end
    local record = record_for(session)
    if not session.parent or record.exit_code == nil then
      record.exit_code = body and body.exitCode
    end
    redraw()
  end
  after.event_terminated[key] = mark_ended
  after.disconnect[key] = function(session)
    if session.closed then
      mark_ended(session)
    end
  end

  for type_name, adapter in pairs(ADAPTERS) do
    dap.defaults[type_name].exception_breakpoints = adapter.default
  end
end

---@return string
function M.statusline()
  local list = sorted_records()
  if #list == 0 then
    return ""
  end
  local live = vim.tbl_filter(function(r) return not r.ended end, list)
  local text
  if #live == 0 then
    local record = list[#list]
    local code = record.exit_code and (" (exit " .. record.exit_code .. ")") or ""
    text = (" ■ %s ended%s"):format(record.name, code)
  elseif #live == 1 then
    local record = live[1]
    local icons = { starting = "…", running = "▶", paused = "⏸", exception = "⚠" }
    text = (" %s %s %s"):format(icons[record.state] or "▶", record.name, record.state)
  else
    local counts = {}
    for _, record in ipairs(live) do
      counts[record.state] = (counts[record.state] or 0) + 1
    end
    local parts = {}
    for _, state in ipairs { "running", "paused", "exception" } do
      if counts[state] then
        table.insert(parts, counts[state] .. " " .. state)
      end
    end
    text = (" ▶ %d sessions: %s"):format(#live, table.concat(parts, ", "))
  end
  local group = (#live == 0 and "St_lspMsg") or "St_lspWarning"
  if #live > 0 then
    for _, record in ipairs(live) do
      if record.state == "exception" then
        group = "St_lspError"
      end
    end
  end
  return "%#" .. group .. "#" .. text .. " "
end

function M.show_last_report()
  if float_win and vim.api.nvim_win_is_valid(float_win) then
    vim.api.nvim_set_current_win(float_win)
    return
  end
  if not last_report then
    vim.notify("No exception report or failed program output yet", vim.log.levels.INFO)
  elseif last_report.kind == "exception" then
    show_report(last_report.report)
  else
    local buf = last_report.buf
    if not buf or not vim.api.nvim_buf_is_valid(buf) then
      vim.notify("The program exited with an error but its terminal output is gone", vim.log.levels.WARN)
      return
    end
    local win = vim.fn.bufwinid(buf)
    if win == -1 then
      vim.cmd("belowright sbuffer " .. buf)
    else
      vim.api.nvim_set_current_win(win)
    end
  end
end

function M.toggle_raised()
  raised = not raised
  for type_name, adapter in pairs(ADAPTERS) do
    dap.defaults[type_name].exception_breakpoints = raised and adapter.raised or adapter.default
  end
  for _, record in ipairs(sorted_records()) do
    if not record.ended then
      local targets = { record.session }
      vim.list_extend(targets, vim.tbl_values(record.session.children))
      for _, target in ipairs(targets) do
        local adapter = ADAPTERS[target.config.type]
        if adapter and target.capabilities and target.capabilities.exceptionBreakpointFilters then
          target:set_exception_breakpoints(raised and adapter.raised or adapter.default)
        end
      end
    end
  end
  vim.notify(raised and "Debugger pauses on every raised exception" or "Debugger pauses on uncaught exceptions only")
end

function M.pick_session()
  local list = sorted_records()
  if #list == 0 then
    vim.notify("No debug sessions in this Neovim session", vim.log.levels.INFO)
    return
  end
  vim.ui.select(list, {
    prompt = "Debug sessions",
    format_item = function(record)
      local code = record.ended and record.exit_code and (" exit " .. record.exit_code) or ""
      return ("%s [%d] %s: %s%s"):format(record.ended and "■" or "▶", record.id, record.name, record.state, code)
    end,
  }, function(record)
    if not record then
      return
    end
    if record.ended then
      vim.notify(("Session %d has ended"):format(record.id), vim.log.levels.INFO)
    else
      dap.set_session(record.session)
    end
  end)
end

function M._state()
  return { records = records, last_report = last_report, raised = raised }
end

return M
