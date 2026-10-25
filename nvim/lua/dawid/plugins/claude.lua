-- Integracja z Claude Code, jak rozszerzenie w VS Code:
-- Claude widzi otwarty plik i zaznaczenie, a zmiany pokazuje jako diff w Neovimie.
--
-- Claude działa w panelu WezTerma obok (Leader a w WezTermie), dlatego
-- provider = "none". Jeśli Claude nie połączy się sam, wpisz w nim /ide.
return {
    "coder/claudecode.nvim",
    lazy = false,
    opts = {
        terminal = { provider = "none" },
    },
    keys = {
        { "<leader>cs", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Claude: wyślij zaznaczenie" },
        { "<leader>cb", "<cmd>ClaudeCodeAdd %<cr>", desc = "Claude: dodaj bieżący plik" },
        { "<leader>ca", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Claude: zaakceptuj diff" },
        { "<leader>cd", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Claude: odrzuć diff" },
    },
}
