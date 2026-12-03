-- The comment list in quickfix, and editing or deleting the comment under the
-- cursor.
local comments = require("rex.comments")

local function answer(text)
  vim.ui.input = function(_, cb)
    cb(text)
  end
end

local function pick(n)
  vim.ui.select = function(items, _, cb)
    cb(items[n])
  end
end

local function eq(expected, actual)
  assert(vim.deep_equal(expected, actual), vim.inspect({ expected = expected, actual = actual }))
end

-- A code buffer with a comment on line 2, a question on lines 4-5 and a
-- comment on line 5.
local function setup()
  comments.clear()
  vim.cmd("silent only | enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a", "b", "c", "d", "e", "f" })
  vim.api.nvim_buf_set_name(0, vim.fn.getcwd() .. ("/tests/tmp_%d.lua"):format(vim.fn.bufnr()))
  answer("first")
  vim.cmd("2Rex comment")
  answer("second")
  vim.cmd("4,5Rex question")
  answer("third")
  vim.cmd("5Rex comment")
  return vim.api.nvim_get_current_buf()
end

local function state()
  return vim.tbl_map(function(c)
    return { c.start_line, c.end_line, c.kind, c.text }
  end, comments.list())
end

return {
  ["list puts each comment into quickfix, where it is now"] = function()
    local buf = setup()
    vim.api.nvim_buf_set_lines(buf, 0, 0, false, { "new" })
    vim.cmd("Rex list")
    local qf = vim.fn.getqflist({ title = 1, items = 1 })
    eq("Rex comments", qf.title)
    eq({ { buf, 3, 3, "first" }, { buf, 5, 6, "? second" }, { buf, 6, 6, "third" } }, vim.tbl_map(function(i)
      return { i.bufnr, i.lnum, i.end_lnum, i.text }
    end, qf.items))
    eq("qf", vim.bo.filetype)
    vim.cmd("cclose")
  end,

  ["the quickfix list follows added, edited and deleted comments"] = function()
    local buf = setup()
    vim.cmd("Rex list")
    vim.cmd("wincmd p")
    local function texts()
      return vim.tbl_map(function(i)
        return i.text
      end, vim.fn.getqflist())
    end
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    answer("changed")
    vim.cmd("Rex edit")
    vim.cmd("Rex delete")
    answer("new")
    vim.cmd("6Rex comment")
    eq({ "? second", "third", "new" }, texts())
    -- Another list on top: ours is updated in place, not made current.
    vim.fn.setqflist({}, " ", { title = "other", items = {} })
    comments.add(buf, 1, 1, "first line")
    eq({}, texts())
    vim.cmd("Rex list")
    eq({ "first line", "? second", "third", "new" }, texts())
    local count = vim.fn.getqflist({ nr = "$" }).nr
    vim.cmd("Rex list")
    eq(count, vim.fn.getqflist({ nr = "$" }).nr)
    vim.cmd("cclose")
  end,

  ["edit changes the comment on the cursor line"] = function()
    setup()
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    answer("changed")
    vim.cmd("Rex edit")
    eq({ { 2, 2, "comment", "changed" }, { 4, 5, "question", "second" }, { 5, 5, "comment", "third" } }, state())
  end,

  ["edit asks which comment when several cover the line"] = function()
    setup()
    vim.api.nvim_win_set_cursor(0, { 5, 0 })
    pick(2)
    answer("changed")
    vim.cmd("Rex edit")
    eq({ { 2, 2, "comment", "first" }, { 4, 5, "question", "second" }, { 5, 5, "comment", "changed" } }, state())
  end,

  ["edit inside a range finds the comment on it"] = function()
    setup()
    vim.api.nvim_win_set_cursor(0, { 4, 0 })
    answer("changed")
    vim.cmd("Rex edit")
    eq({ 4, 5, "question", "changed" }, state()[2])
  end,

  ["cancelling or emptying the edit keeps the text"] = function()
    setup()
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    answer(nil)
    vim.cmd("Rex edit")
    answer("")
    vim.cmd("Rex edit")
    eq("first", state()[1][4])
  end,

  ["delete removes the comment on the cursor line"] = function()
    setup()
    vim.api.nvim_win_set_cursor(0, { 5, 0 })
    pick(1)
    vim.cmd("Rex delete")
    eq({ { 2, 2, "comment", "first" }, { 5, 5, "comment", "third" } }, state())
  end,

  ["a line without comments changes nothing"] = function()
    setup()
    vim.api.nvim_win_set_cursor(0, { 6, 0 })
    vim.cmd("Rex delete")
    eq(3, #state())
  end,
}
