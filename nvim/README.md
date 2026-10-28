# Neovim

Config ThePrimeagena z 2023 roku przeniesiony na Neovima 0.12 i lazy.nvim. Do tego zmiany, które Primeagen
wprowadził u siebie do 2026, dodatki w stylu Typecrafta, integracje z WezTermem i Claude Code,
wsparcie Rusta i Tauri oraz tryb VS Code.

Instalacja jest w [głównym README](../README.md), a skróty w [ściądze](../CHEATSHEET.md).
Wymaga Neovima **0.12+**, przetestowane na 0.12.6. Po zmianach w configu uruchom `:Doctor`.

## Pliki

| Plik | Za co odpowiada |
|---|---|
| `init.lua` | ładuje `lua/dawid` |
| `colors/custom.lua` | własny wariant motywu zenbones (srebrny tekst) |
| `lua/dawid/init.lua` | kolejność ładowania; w VS Code kończy na skrótach, bez wtyczek |
| `lua/dawid/set.lua` | opcje edytora (twoje z 2023 + `autoread` dla zmian od Claude'a + podświetlenie skopiowanego tekstu) |
| `lua/dawid/remap.lua` | skróty niezależne od wtyczek |
| `lua/dawid/lazy.lua` | lazy.nvim, ładuje każdy plik z `plugins/` |
| `lua/dawid/lsp.lua` | ustawienia serwerów LSP, skróty LSP, wygląd błędów |
| `lua/dawid/health.lua` | `:Doctor` |
| `lua/dawid/vscode.lua` | skróty dla rozszerzenia VSCode Neovim |
| `lua/dawid/quotes.lua` | cytaty na ekranie startowym; dopisuj własne |
| `lua/dawid/sticker.lua` | `:Sticker`, zmiana naklejki w WezTermie |
| `lua/dawid/cheatsheet.lua` | `spacja ?`, ściąga (`CHEATSHEET.md`) w oknie obok |
| `lua/dawid/plugins/*.lua` | jedna wtyczka (albo grupa) na plik |
| `lazy-lock.json` | dokładne wersje wtyczek, commitowane razem z configiem |

## Wtyczki

| Plik | Wtyczki | Po co |
|---|---|---|
| `colors.lua` | zenbones + lush, własny wariant **custom** (`colors/custom.lua`, paleta w `lua/dawid/palette.lua`) | zenbones dark stark z tekstem w kolorze srebrnej folii aluminiowej, przezroczyste tło, ten sam motyw co w WezTermie; słowa kluczowe, funkcje i typy z mocniej rozsuniętymi odcieniami niż domyślnie |
| `telescope.lua` | telescope | szukanie plików i tekstu, pliki `.env*` (`spacja p e`), historia pliku z gita (`spacja g h`) |
| `harpoon.lua` | harpoon 2 | 4 przypięte pliki pod `Alt+1–4` |
| `lsp.lua` | mason, mason-lspconfig, nvim-lspconfig, SchemaStore, conform, blink.cmp | serwery językowe, formatowanie, podpowiedzi |
| `treesitter.lua` | nvim-treesitter (`main`), textobjects, context | składnia, `daf` / `cif`, przyklejony nagłówek funkcji |
| `ui.lua` | neo-tree, lualine, which-key | drzewo plików, pasek statusu (z aktywnymi serwerami LSP i znacznikiem połączenia z Claude'em) i pasek otwartych plików na górze, podpowiedzi skrótów |
| `tools.lua` | fugitive, git-conflict, undotree, trouble, cloak, refactoring | git (`spacja g B` blame całego pliku, konflikty pod `spacja m`), historia zmian, lista błędów, zasłanianie `.env` na żądanie (`spacja t c`) |
| `oil.lua` | oil.nvim | katalog jako bufor tekstowy zamiast netrw: zmiana nazwy to edycja linii, `dd` usuwa, `:w` zapisuje |
| `hardtime.lua` | hardtime.nvim | podpowiada krótsze ruchy (np. `5j` zamiast `jjjjj`, `D` zamiast `d$`); niczego nie blokuje |
| `smart-splits.lua` | smart-splits | `Ctrl+h j k l` między oknami i panelami WezTerma |
| `claude.lua` | claudecode.nvim | połączenie z Claude Code |
| `starter.lua` | mini.starter | ekran startowy po samym `nvim`: data i godzina, statystyki (git, sesje Claude Code, wtyczki i czas startu), Harpoon, ostatnie pliki, akcje, losowy cytat |
| `kickstart.lua` | gitsigns, fidget, mini.surround | zmiany z gita przy liniach, postęp LSP i wszystkie powiadomienia jako okienko w prawym górnym rogu (`:Fidget history`), nawiasy i cudzysłowy wokół tekstu (podpatrzone w kickstart.nvim) |

## LSP i formatowanie

Mason instaluje serwery z `ensure_installed` w `plugins/lsp.lua`, a mason-lspconfig sam je włącza:

| Serwer | Do czego |
|---|---|
| `vtsls` | TypeScript / JavaScript, ten sam silnik co w VS Code |
| `eslint`, `tailwindcss` | jak rozszerzenia w VS Code |
| `rust_analyzer` | Rust, ostrzeżenia z **clippy** zamiast `cargo check` |
| `jsonls` | JSON, schematy ze SchemaStore i z pola `"$schema"` (np. `tauri.conf.json`) |
| `taplo` | TOML (`Cargo.toml`) |
| `lua_ls` | Lua (ten config) |

Formatowanie przy zapisie robi conform: **prettierd** (a jeśli go nie ma, prettier z projektu, więc
respektuje `.prettierrc`) dla JS/TS/JSON/CSS/HTML/Markdown, `rustfmt` dla Rusta i `stylua` dla Lua.
Pozostałe języki formatuje LSP. `:FormatToggle` wyłącza formatowanie przy zapisie, na przykład w cudzym repo.

### Dodanie języka

1. Serwer LSP: dopisz go do `ensure_installed` w `plugins/lsp.lua`. Ustawienia, jeśli są potrzebne, dodaj w `lsp.lua`.
2. Parser składni: dopisz go do `opts.parsers` w `plugins/treesitter.lua`.
3. Formatter: dopisz go do `formatters_by_ft` w `plugins/lsp.lua`.
4. `:Doctor` sam sprawdzi nowe serwery i parsery, bo czyta te listy z configu.

## Integracje

### WezTerm

smart-splits przechodzi `Ctrl+h j k l` między oknami Neovima, a na krawędzi przełącza panel WezTerma
przez `wezterm cli`. Drugą połowę obsługuje WezTerm, patrz [README WezTerma](../wezterm/README.md#nawigacja-z-neovimem).

- smart-splits jest **przypięty do v2** (`v2.1.1-final`). W v3 obsługa WezTerma przeszła do osobnej, jeszcze
  niestabilnej wtyczki `backend-wezterm`, a bez niej `Ctrl+l` na krawędzi Neovima zawija kursor zamiast
  przejść do panelu. `:Doctor` sprawdza, czy integracja jest aktywna.
- `:Sticker` zmienia naklejkę w rogu WezTerma, patrz [README WezTerma](../wezterm/README.md#naklejka).

### Claude Code

Claude działa w panelu WezTerma obok (`Ctrl+a a`), a claudecode.nvim łączy go z Neovimem. Claude widzi
otwarty plik i zaznaczenie, a zmiany pokazuje jako diff do przyjęcia lub odrzucenia. Jeśli się nie połączy,
wpisz w nim `/ide`. Pliki zmienione przez Claude'a wczytują się same po powrocie do bufora.

## Rust i Tauri

Odpowiednik zestawu zalecanego w szablonie Tauri (VS Code + rozszerzenie Tauri + rust-analyzer):

| W VS Code | Tutaj |
|---|---|
| rust-analyzer | `rust_analyzer` z clippy |
| rozszerzenie Tauri: podpowiedzi w `tauri.conf.json` | `jsonls` ze schematem Tauri |
| Even Better TOML | `taplo` |
| formatowanie Rusta | `rustfmt` przy zapisie |
| komendy Tauri w palecie | zakładka `dev` w układzie projektu w WezTermie |
| debugger (CodeLLDB) | na razie brak: `dbg!()` i `tracing` |

rust-analyzer szuka katalogu projektu przez `cargo metadata`, więc bez `cargo` w PATH nie wystartuje,
i to bez żadnego komunikatu. `:Doctor` to wyłapie.

## :Doctor

`:Doctor` (to samo co `:checkhealth dawid`) sprawdza cały config i przy każdym problemie podpowiada naprawę:

| Sekcja | Co sprawdza |
|---|---|
| Neovim | wersja co najmniej 0.12 |
| Narzędzia | `git`, `rg`, `fd`, `tree-sitter`, `stylua`, kompilator C |
| Node i prettierd | wersja Node i czy jest z nvm, czy jest prettierd, czy formatowanie przy zapisie jest włączone |
| Rust | `rustc`, `rustfmt`, `clippy` |
| Wtyczki | czy wszystkie są zainstalowane |
| Serwery LSP | każdy serwer z `ensure_installed` |
| Parsery treesittera | każdy parser z `opts.parsers` |
| WezTerm i Claude Code | czy integracja smart-splits jest aktywna, czy `wezterm` i `claude` są w PATH, czy Claude jest połączony |

## Tryb VS Code

Z rozszerzeniem **VSCode Neovim** (`asvetliakov.vscode-neovim`) VS Code używa tego samego configu, ale ładuje
tylko `set.lua`, `remap.lua` i `vscode.lua`, bez wtyczek. Działają wtedy ruchy Vima, skróty z `remap.lua`
i poniższe skróty, które wywołują akcje VS Code. Dzięki temu można ćwiczyć w znanym edytorze.

| Skrót | Akcja VS Code |
|---|---|
| `Ctrl+p`, `spacja p f` | Quick Open |
| `spacja p g`, `spacja p s` | Find in Files |
| `spacja p v` / `Ctrl+n` | Explorer / pokaż lub ukryj pasek boczny |
| `gd`, `K` | definicja, hover (wbudowane w rozszerzenie) |
| `spacja v r r` / `spacja v r n` / `spacja v c a` | referencje / zmiana nazwy / szybka poprawka |
| `spacja v d` / `spacja v w s` | hover / symbole w projekcie |
| `spacja f` | formatowanie |
| `]d` / `[d` | następny / poprzedni błąd |
| `spacja x x` / `spacja g s` | Problems / Source Control |

Harpoon, Claude i nawigacja między panelami działają tylko w Neovimie.

## Migracja z configu z 2023

| Było | Jest | Dlaczego |
|---|---|---|
| Packer | lazy.nvim | Packer nie jest rozwijany |
| `after/plugin/*.lua` | `lua/dawid/plugins/*.lua` | jedna wtyczka = jeden plik |
| lsp-zero | wbudowane `vim.lsp.config` + Mason | Neovim 0.11+ robi to sam |
| nvim-cmp + LuaSnip | blink.cmp | prostsze i szybsze, te same skróty `Ctrl+n/p/y` |
| `tsserver` | vtsls | silnik z VS Code; Primeagen też go używa |
| formatowanie przez LSP | conform + prettier przy zapisie | respektuje `.prettierrc` projektu |
| Trouble 2 | Trouble 3 | nowe komendy |
| treesitter `master`, playground | `main` + textobjects, wbudowane `:InspectTree` | nowa gałąź pod Neovima 0.12 |
| `Ctrl+f` tmux-sessionizer | `Ctrl+a f` w WezTermie | WezTerm zastępuje tmuxa |
| vim-with-me, make_it_rain | usunięte | resztki z jego configu |

Zmienione skróty:

| Działanie | Było | Jest | Dlaczego |
|---|---|---|---|
| Harpoon: plik 1–4 | `Ctrl+h t n s` | `Alt+1–4` | tamte klawisze to układ Dvorak; tak ma teraz Primeagen |
| quickfix następny / poprzedni | `Ctrl+k` / `Ctrl+j` | `]q` / `[q`, `spacja q n` / `spacja q p` | `Ctrl+j/k` przejęła nawigacja |
| błąd następny / poprzedni | `[d` / `]d` | `]d` / `[d` | były zamienione |
| okna i panele | – | `Ctrl+h j k l` | nawigacja z WezTermem |
| rozmiar okna | – | `Alt+h j k l` | |

Historia cofania z `~/.vim/undodir` zostaje.

## Zmienione domyślne zachowania Neovima

| Skrót | Domyślnie | Tutaj |
|---|---|---|
| `Ctrl+h j k l` | ruch kursora (`h`, `j`) i odświeżenie ekranu (`Ctrl+l`) | okna i panele |
| `Ctrl+h` w trybie wpisywania | Backspace | podpowiedź sygnatury (gdy działa LSP) |
| `Ctrl+e` / `Ctrl+p` / `Ctrl+n` | przewinięcie o linię / linia w górę / w dół | Harpoon / pliki / drzewo plików |
| `Ctrl+c` w trybie wpisywania | przerwanie bez zdarzeń wyjścia z trybu | działa jak `Esc` |
| `Q` | tryb Ex | wyłączony |
| zmiana rozmiaru okna terminala | całą różnicę dostaje jedno okno Neovima | okna wyrównują się (`wincmd =`) |
| `gs` | `:sleep` | prefiks otaczania (mini.surround); natywne `s` zostaje |
| `-` | linia wyżej, na pierwszy znak | katalog bieżącego pliku (oil) |
| netrw | eksplorator po `nvim .` | wyłączony, katalogi otwiera oil |

Wyniki szukania nie są podświetlane (`hlsearch = false`, jak u Primeagena).

## Uwagi

- **TypeScript 7** (przepisany na Go) ma własny serwer językowy. vtsls działa z projektami na TS 5,
  więc przy migracji projektu na TS 7 trzeba będzie zmienić serwer.
