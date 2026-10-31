-- Claude Code integration, like the VS Code extension:
-- Claude sees the open file and the selection, and shows its changes as a diff in Neovim.
--
-- Claude runs in a WezTerm pane next to Neovim (Leader a in WezTerm), hence
-- provider = "none". If Claude does not connect on its own, type /ide in it.
return {
    "coder/claudecode.nvim",
    lazy = false,
    opts = {
        terminal = { provider = "none" },
    },
    keys = {
        { "<leader>cs", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Claude: send selection" },
        { "<leader>cb", "<cmd>ClaudeCodeAdd %<cr>", desc = "Claude: add current file" },
        { "<leader>ca", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Claude: accept diff" },
        { "<leader>cd", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Claude: reject diff" },
    },
}
