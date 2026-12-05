# rex.nvim

Leave review comments and questions on code in Neovim, then send them all at
once to a coding agent in another pane of your Rex session.

Inspired by [herdr-nvim](https://github.com/ChmaraX/herdr-nvim), and kept
deliberately small: it only takes comments from Neovim to the agent. Opening
Neovim from the agent's side is left to Rex.

There are two kinds: a review comment asks the agent to change something, a
question only asks for an answer. Both stay on their lines while you edit, and
go out together as one message, questions first:

```
Questions about the code:

1. lua/rex/init.lua:47
   > local function with_target(on_choice)
   Question: why look the pane up on every send?

Please answer each question. Don't change any code because of them.

Code review comments:

2. lua/rex/init.lua:10-12
   > local function rex(args)
   >   local r = vim.system(vim.list_extend({ "rex" }, args), { text = true }):wait()
   >   if r.code ~= 0 then
   Comment: name this better

```

With only questions or only comments, the message has just that section.

## Requirements

- Neovim 0.11+
- Neovim running inside Rex (`REX_SESSION` set), with `rex` in `PATH`
- An agent that understands bracketed paste (Claude Code, Codex and the like),
  so a multi-line message is pasted as a whole instead of being submitted at the
  first newline

## Installation

With the built-in `vim.pack` (Neovim 0.12+):

```lua
vim.pack.add({ "https://github.com/Zver64/rex.nvim" })
```

No `setup()` call is needed.

## Usage

```vim
:Rex comment   " add a review comment on the line or range: the agent acts on it
:Rex question  " add a question on the line or range: the agent only answers it
:Rex send      " paste all pending comments into the agent's prompt
:Rex submit    " paste them and press Enter
:Rex yank      " copy that message to a register instead (v:register, as with y)
:Rex list      " put the pending comments into the quickfix list
:Rex edit      " edit the comment on the cursor line
:Rex delete    " delete the comment on the cursor line
:Rex clear     " drop the pending comments
:Rex ref       " paste a bare path:12-20 reference for the line or range
```

On every send the plugin finds panes whose foreground program has a known
agent name or reports a root status to Rex (Program Status Protocol, OSC 7501).
With one agent in the session it sends directly; with several it always asks
which agent to use, regardless of their tabs. With no candidates it warns and
leaves comments pending; other panes are never fallback targets.

With a characterwise selection (`v`) of part of a line, `:'<,'>Rex comment`
and `:'<,'>Rex question` comment on just the selected text: only it is
highlighted, the location has columns (`path:12:5-7`, byte columns as in Vim),
and the message quotes just it. A linewise selection, or one of
whole lines, comments on the lines. Without a range they comment on the cursor
line, and the location also has the cursor column (`path:12:5`).

`:Rex edit` and `:Rex delete` ask which comment to use when several cover the
cursor line. The quickfix list follows the comments as they are added, edited
and deleted.

The decorations use the highlight groups `RexCommentSign`, `RexCommentLine` and
`RexCommentText`, and `RexQuestionSign`, `RexQuestionLine` and `RexQuestionText`
for questions.

Paths are relative to Neovim's current directory, so the agent should run in
the same directory.

The plugin sets no keymaps. Here is an example of how it could be mapped:

```lua
vim.keymap.set("n", "<leader>ac", "<cmd>Rex comment<cr>", { desc = "Rex: add comment" })
vim.keymap.set("x", "<leader>ac", ":Rex comment<cr>", { desc = "Rex: add comment" })
vim.keymap.set("n", "<leader>aq", "<cmd>Rex question<cr>", { desc = "Rex: add question" })
vim.keymap.set("x", "<leader>aq", ":Rex question<cr>", { desc = "Rex: add question" })
vim.keymap.set("n", "<leader>as", "<cmd>Rex send<cr>", { desc = "Rex: paste comments to agent" })
vim.keymap.set("n", "<leader>aS", "<cmd>Rex submit<cr>", { desc = "Rex: send comments to agent" })
vim.keymap.set("n", "<leader>ay", "<cmd>Rex yank<cr>", { desc = "Rex: copy comments message" })
vim.keymap.set("n", "<leader>al", "<cmd>Rex list<cr>", { desc = "Rex: list comments" })
vim.keymap.set("n", "<leader>ae", "<cmd>Rex edit<cr>", { desc = "Rex: edit comment" })
vim.keymap.set("n", "<leader>ad", "<cmd>Rex delete<cr>", { desc = "Rex: delete comment" })
vim.keymap.set("n", "<leader>ax", "<cmd>Rex clear<cr>", { desc = "Rex: clear comments" })
vim.keymap.set("n", "<leader>ar", "<cmd>Rex ref<cr>", { desc = "Rex: reference to agent" })
vim.keymap.set("x", "<leader>ar", ":Rex ref<cr>", { desc = "Rex: reference to agent" })
```

## Tests

```sh
nvim --clean -l tests/run.lua
```

The end-to-end tests start a throwaway Rex session and are skipped without `rex`.
