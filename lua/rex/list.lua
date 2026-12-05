-- The pending comments in the quickfix list, and editing or deleting the
-- comment under the cursor.
local comments = require("rex.comments")

local M = {}

local TITLE = "Rex comments"

-- The quickfix list :Rex list made, found by its title as vim.diagnostic does.
local function qf_id()
  for nr = 1, vim.fn.getqflist({ nr = "$" }).nr do
    local qf = vim.fn.getqflist({ nr = nr, id = 0, title = 0 })
    if qf.title == TITLE then
      return qf.id
    end
  end
end

local function items()
  return vim.tbl_map(function(c)
    return {
      bufnr = c.bufnr,
      lnum = c.start_line,
      end_lnum = c.end_line,
      col = (c.start_col or c.col) and (c.start_col or c.col) + 1,
      end_col = c.end_col and c.end_col + 1,
      text = comments.style[c.kind].mark .. c.text,
    }
  end, comments.list())
end

--- Fills the quickfix list with the pending comments and opens it. The list is
--- reused if it exists, and kept current as comments change.
function M.open()
  if #comments.list() == 0 then
    vim.notify("rex: no comments")
    return
  end
  local id = qf_id()
  vim.fn.setqflist({}, id and "u" or " ", { title = TITLE, items = items(), id = id })
  local nr = vim.fn.getqflist({ id = id or 0, nr = 0 }).nr
  vim.cmd(("silent %dchistory"):format(nr))
  vim.cmd("botright copen")
end

vim.api.nvim_create_autocmd("User", {
  pattern = "RexCommentsChanged",
  callback = function()
    local id = qf_id()
    if id then
      vim.fn.setqflist({}, "u", { id = id, items = items() })
    end
  end,
})

-- The comment on the cursor line; asks which one when several cover it.
local function at_cursor(on_choice)
  local line = vim.api.nvim_win_get_cursor(0)[1]
  local here = vim.tbl_filter(function(c)
    return c.start_line <= line and line <= c.end_line
  end, comments.list(vim.api.nvim_get_current_buf()))
  if #here == 0 then
    vim.notify("rex: no comment on this line")
    return
  end
  if #here == 1 then
    return on_choice(here[1])
  end
  vim.ui.select(here, {
    prompt = "Comment",
    format_item = function(c)
      return comments.location(c) .. " " .. comments.style[c.kind].mark .. c.text
    end,
  }, function(c)
    if c then
      on_choice(c)
    end
  end)
end

--- Asks for a new text of the comment under the cursor.
function M.edit()
  at_cursor(function(c)
    vim.ui.input({ prompt = comments.location(c) .. " " .. c.kind .. ": ", default = c.text }, function(text)
      if text and text ~= "" then
        comments.edit(c.id, text)
      end
    end)
  end)
end

--- Deletes the comment under the cursor.
function M.delete()
  at_cursor(function(c)
    comments.delete(c.id)
  end)
end

return M
