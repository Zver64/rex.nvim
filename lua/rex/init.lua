local comments = require("rex.comments")
local agents = require("rex.agents")

local M = {}

local function session()
  return vim.env.REX_SESSION
end

local function rex(args)
  local r = vim.system(vim.list_extend({ "rex" }, args), { text = true }):wait()
  if r.code ~= 0 then
    vim.notify("rex: " .. vim.trim(r.stderr ~= "" and r.stderr or ("exit " .. r.code)), vim.log.levels.ERROR)
    return nil
  end
  return r.stdout
end

local function call(block, method)
  local out = rex({ "block", "call", "-s", session(), "-b", block, method })
  return out and vim.json.decode(out)
end

-- Resolve once for both comments and bare references.
local function with_target(on_choice)
  if not session() then
    vim.notify("rex: not running inside Rex", vim.log.levels.ERROR)
    return
  end
  local out = rex({ "block", "ls", "-s", session(), "--json" })
  if not out then
    return
  end
  local list = agents.list(vim.json.decode(out).blocks, vim.env.REX_BLOCK, call)
  if #list == 0 then
    vim.notify("rex: no agents found in this session", vim.log.levels.WARN)
    return
  end
  if #list == 1 then
    return on_choice(list[1].block_id)
  end
  vim.ui.select(list, {
    prompt = "Send to agent",
    format_item = function(a)
      return string.format("%s (%s)  %s", a.title, a.status, a.cwd)
    end,
  }, function(a)
    if a then
      on_choice(a.block_id)
    end
  end)
end

--- Pastes text into the agent pane as a bracketed paste, so newlines don't
--- submit the agent's prompt. With submit, presses Enter after it.
function M.paste(text, submit, on_sent)
  with_target(function(block)
    if not rex({ "send", "-s", session(), "-b", block, "\27[200~" .. text .. "\27[201~" }) then
      return
    end
    if submit and not rex({ "send-key", "-s", session(), "-b", block, "enter" }) then
      return
    end
    if on_sent then
      on_sent()
    end
  end)
end

-- The columns of a characterwise selection of part of lines line1..line2, as
-- { start_col, end_col } (0-indexed bytes, the end exclusive), when the command
-- was given the range of that selection ('<,'>, range 2); nil otherwise.
local function selection(line1, line2, range)
  if range ~= 2 or vim.fn.visualmode() ~= "v" then
    return nil
  end
  local s = vim.api.nvim_buf_get_mark(0, "<")
  local e = vim.api.nvim_buf_get_mark(0, ">")
  if s[1] ~= line1 or e[1] ~= line2 then
    return nil
  end
  local last = vim.api.nvim_buf_get_lines(0, line2 - 1, line2, false)[1]
  -- After v$ the end column is past the line; otherwise it is the start of the
  -- last selected character, which may be several bytes long.
  local end_col = e[2] >= #last and #last or e[2] + 1 + vim.str_utf_end(last, e[2] + 1)
  if s[2] == 0 and end_col == #last then
    return nil -- whole lines
  end
  return { s[2], end_col }
end

--- line1, line2, range: the range the command got.
local function add(kind, line1, line2, range)
  local bufnr = vim.api.nvim_get_current_buf()
  local cols = selection(line1, line2, range)
  -- Without a range, the comment also points at the cursor column.
  local col = range == 0 and vim.api.nvim_win_get_cursor(0)[2] or nil
  local where = comments.location({
    file = vim.api.nvim_buf_get_name(bufnr),
    start_line = line1,
    end_line = line2,
    start_col = cols and cols[1],
    end_col = cols and cols[2],
    col = col,
  })
  vim.ui.input({ prompt = where .. " " .. kind .. ": " }, function(text)
    if text and text ~= "" then
      comments.add(bufnr, line1, line2, text, kind, cols, col)
      vim.notify(string.format("rex: %d pending comment(s)", #comments.list()))
    end
  end)
end

--- Asks for a review comment on lines line1..line2 of the current buffer: the
--- agent is expected to act on it. With range 2 (the command's <range>) and a
--- characterwise selection of part of those lines, on the selected text.
function M.comment(line1, line2, range)
  add("comment", line1, line2, range)
end

--- Asks for a question on lines line1..line2 of the current buffer: the agent
--- is expected to answer it and change nothing. range as for comment().
function M.question(line1, line2, range)
  add("question", line1, line2, range)
end

-- Questions always come first.
local sections = {
  {
    kind = "question",
    header = "Questions about the code:",
    label = "Question",
    footer = "Please answer each question. Don't change any code because of them.",
  },
  {
    kind = "comment",
    header = "Code review comments:",
    label = "Comment",
    footer = "Please address each comment. Reply with what you changed per item.",
  },
}

--- The message comments are sent as; each item is { loc, lines, text, kind? },
--- kind "comment" (the default) or "question". Questions and comments go into
--- sections of their own, questions first, numbered through.
function M.format(items)
  local out, n = {}, 0
  for _, s in ipairs(sections) do
    local of_kind = vim.tbl_filter(function(c)
      return (c.kind or "comment") == s.kind
    end, items)
    if #of_kind > 0 then
      if #out > 0 then
        table.insert(out, "")
      end
      vim.list_extend(out, { s.header, "" })
      for _, c in ipairs(of_kind) do
        n = n + 1
        table.insert(out, string.format("%d. %s", n, c.loc))
        for j = 1, math.min(3, #c.lines) do
          table.insert(out, "   > " .. c.lines[j])
        end
        table.insert(out, "   " .. s.label .. ": " .. c.text)
        table.insert(out, "")
      end
      table.insert(out, s.footer)
    end
  end
  return table.concat(out, "\n")
end

--- Comments as format() items, with their lines where they are now, or just
--- the commented text of a comment on part of the lines.
function M.items(list)
  return vim.tbl_map(function(c)
    return {
      loc = comments.location(c),
      lines = comments.selected(c) or comments.snippet(c),
      text = c.text,
      kind = c.kind,
    }
  end, list)
end

--- Sends all pending comments as one message, where their marks are now, and
--- removes them.
---@param submit boolean press Enter after pasting
function M.send(submit)
  local list = comments.list()
  if #list == 0 then
    vim.notify("rex: no comments to send")
    return
  end
  M.paste(M.format(M.items(list)), submit, function()
    for _, c in ipairs(list) do
      comments.delete(c.id)
    end
    vim.notify(string.format("rex: sent %d comment(s)", #list))
  end)
end

--- Copies the message the pending comments would be sent as into a register
--- (v:register by default, so "ay and 'clipboard' work as with y). The
--- comments stay pending.
---@param register string?
function M.yank(register)
  local list = comments.list()
  if #list == 0 then
    vim.notify("rex: no comments to copy")
    return
  end
  register = register or vim.v.register
  vim.fn.setreg(register, M.format(M.items(list)))
  vim.notify(string.format('rex: copied %d comment(s) to "%s', #list, register))
end

function M.clear()
  comments.clear()
  vim.notify("rex: comments cleared")
end

--- The pending comments in the quickfix list.
function M.list()
  require("rex.list").open()
end

--- Edits the comment under the cursor.
function M.edit()
  require("rex.list").edit()
end

--- Deletes the comment under the cursor.
function M.delete()
  require("rex.list").delete()
end

--- Pastes a bare "path:12-20 " reference, to carry on typing after it.
function M.ref(line1, line2)
  local c = { file = vim.api.nvim_buf_get_name(0), start_line = line1, end_line = line2 }
  M.paste(comments.location(c) .. " ")
end

return M
