-- The pending comments in the quickfix list, and editing or deleting the
-- comment under the cursor.
local comments = require("rex.comments")

local M = {}

--- Fills the quickfix list with the pending comments, where they are now, and
--- opens it.
function M.open()
  local list = comments.list()
  if #list == 0 then
    vim.notify("rex: no comments")
    return
  end
  vim.fn.setqflist({}, " ", {
    title = "Rex comments",
    items = vim.tbl_map(function(c)
      return {
        bufnr = c.bufnr,
        lnum = c.start_line,
        end_lnum = c.end_line,
        text = comments.style[c.kind].mark .. c.text,
      }
    end, list),
  })
  vim.cmd("copen")
end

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
