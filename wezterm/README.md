# WezTerm

WezTerm zamiast tmuxa, jeden config dla macOS i Windowsa: lista projektów jak tmux-sessionizer
ThePrimeagena, gotowe układy okien dla projektów, płynna nawigacja z Neovimem i Claude Code w panelu obok.

Instalacja jest w [głównym README](../README.md), a skróty w [ściądze](../CHEATSHEET.md).

## Pliki

| Plik | Za co odpowiada |
|---|---|
| `wezterm.lua` | punkt wejścia: ustawienia globalne i składanie modułów |
| `platform.lua` | **wszystkie różnice macOS / Windows**: shell, czcionka, klawisz Alt, uruchamianie komend z pełnym PATH |
| `appearance.lua` | motyw custom: zenbones dark stark ze srebrnym tekstem (ten sam co w Neovimie), pasek zakładek na dole jak w tmuxie, nazwa projektu i wskaźnik leadera, naklejka w prawym dolnym rogu |
| `stickers/` | obrazki naklejek i `cut.py`, który robi naklejkę z grafiki na jednolitym tle, patrz [Naklejka](#naklejka) |
| `keys.lua` | leader `Ctrl+a`, skróty, nawigacja z Neovimem, devtop pod `Ctrl+a m`, btop pod `Ctrl+a M` |
| `devtop.py` | monitor tylko rzeczy deweloperskich, pogrupowanych: procesy projektów (po katalogach z `PROJECT_ROOTS`) z portami, edytory, przeglądarki, Docker, inne porty. macOS i Windows, sam Python (na Windowsie plus windows-curses) |
| `attention.lua` | powiadomienie i znacznik `●` na pasku, gdy Claude skończył albo czeka, a ty patrzysz gdzie indziej |
| `claude-notify.sh`, `claude-notify.ps1` | hook Claude Code (Stop / Notification), który to zgłasza plikiem w `~/.cache/wezterm-claude/`; `install.sh` / `install.ps1` wpisują go do `~/.claude/settings.json` |
| `projects.lua` | lista projektów (`Ctrl+a f`), wybór i budowanie układów |
| `layouts.lua` | szablony układów: `tauri`, `rust`, `node`, `default` |
| `projects/*.lua` | opcjonalne nadpisania dla pojedynczych projektów (domyślnie katalogu nie ma) |

## Projekty

`Ctrl+a f` pokazuje każdy podkatalog z `PROJECT_ROOTS` w `projects.lua`
(`~/own/Projects`, `~/projects`, `~/work`; katalogi, których nie ma na danej maszynie, są pomijane).

Projekt otwiera się jako osobny **workspace** w swoim katalogu. `●` na liście oznacza projekt już otwarty:
wybranie go przełącza, a nie otwiera drugi raz. Workspace to odpowiednik sesji tmuxa.
Przy zamkniętych projektach w nawiasie widać układ, z jakim się otworzą, np. `○ moja-aplikacja  [tauri]`.

### Układy projektów

Układ wybiera się sam po plikach w projekcie. Wygrywa pierwszy pasujący z `layouts.lua`:

| Układ | Kiedy | Zakładki |
|---|---|---|
| `tauri` | jest `src-tauri/` albo `tauri.conf.json` | **code** (Neovim + Claude obok), **dev** (`npm run tauri dev`), **shell** |
| `rust` | jest `Cargo.toml` | code, dev (`cargo run`), shell |
| `node` | jest `package.json` | code, dev (pierwszy istniejący skrypt: `dev`, `dev:*`, `dev-*`, `serve`, `start`), shell |
| `default` | wszystko inne | code, shell |

- W zakładce **dev** komenda jest **wpisana, ale nieuruchomiona**. Enter ją startuje, więc otwarcie projektu
  tylko po to, żeby coś przeczytać, nie odpala kompilacji.
- `npm` zmienia się na `pnpm`, `yarn` albo `bun`, jeśli projekt ma ich lockfile.
- Skrypt w zakładce dev pochodzi z `package.json` projektu. Skrypty deweloperskie (`dev:dc`, `dev-server`) mają
  pierwszeństwo przed `start`, bo `start` to często wersja produkcyjna. Przy kilku `dev:*` wybierany jest pierwszy
  alfabetycznie; bez żadnego pasującego skryptu zakładka dev jest pustym shellem. Inny skrypt na stałe:
  nadpisanie w `projects/<nazwa>.lua` (niżej).
- Jeśli projekt ma `.nvmrc`, panele z Neovimem, dev i shellem najpierw robią `nvm use` (poza Windowsem,
  bo nvm-windows nie czyta `.nvmrc`). Dzięki temu Vite, LSP i prettierd działają na właściwej wersji Node.

Nowy typ projektu (np. Python, Go) to nowy wpis w `layouts.lua`: nazwa, warunek `detect` i zakładki.
Komentarz na górze pliku opisuje wszystkie opcje paneli.

### Nadpisanie dla jednego projektu

Plik `projects/<nazwa-projektu>.lua` ma pierwszeństwo przed wykrywaniem. Może wskazać inny szablon,
własne zakładki albo katalog spoza `PROJECT_ROOTS`:

```lua
return {
  cwd = '~/gdzies/indziej/api', -- opcjonalne, jeśli katalog jest w PROJECT_ROOTS
  layout = 'rust',              -- inny szablon niż wykryty
  -- albo zupełnie własne zakładki:
  -- tabs = {
  --   { title = 'code', panes = { { cmd = 'nvim .' }, { cmd = 'claude', split = 'Right', size = 0.4 } } },
  --   { title = 'db', panes = { { cmd = 'docker compose up', run = false } } },
  -- },
}
```

Komendy są wpisywane do shella, a nie uruchamiane zamiast niego. Po zakończeniu komendy
(albo po `Ctrl+c`) panel zostaje otwarty z shellem w katalogu projektu.

## Nawigacja z Neovimem

`Ctrl+h j k l` działa jak [vim-tmux-navigator](https://github.com/christoomey/vim-tmux-navigator):

1. Jeśli w panelu działa **Neovim** albo **fzf**, klawisz trafia do programu. Neovim przechodzi między
   swoimi oknami, a na krawędzi sam przełącza panel WezTerma (wtyczka smart-splits, patrz
   [README Neovima](../nvim/README.md#integracje)).
2. Jeśli w tym kierunku jest **inny panel**, WezTerm na niego przechodzi.
3. Jeśli **nie ma** panelu w tym kierunku, klawisz trafia do programu.

Punkt 3 to różnica względem vim-tmux-navigatora: w shellu albo w Claudzie po prawej stronie dalej działają
`Ctrl+l` (czyszczenie ekranu), `Ctrl+k` (usunięcie do końca linii) i `Ctrl+j` (nowa linia),
a tylko `Ctrl+h` przechodzi do kodu.

## Claude Code w panelu

`Ctrl+a a` otwiera Claude Code po prawej stronie, w katalogu bieżącego panelu, i działa jak przełącznik:

| Gdzie jesteś | `Ctrl+a a` |
|---|---|
| w kodzie, Claude'a nie ma | otwiera go po prawej |
| w kodzie, Claude jest | przechodzi do niego (a jeśli był schowany, najpierw go pokazuje) |
| w Claudzie | chowa go: wraca do panelu, z którego przyszedłeś, i powiększa go na zakładkę (jak `Ctrl+a z`) |

Schowany Claude działa dalej z całą rozmową. Drugiego Claude'a w tej samej zakładce skrót nie otwiera.
Rozpoznaje go po procesie (natywny instalator uruchamia plik `.../claude/versions/<wersja>`), a fokus
zmienia akcją okna `ActivatePaneByIndex`, bo `pane:activate()` nie odświeża okna.
Komenda idzie przez `platform.shell_command`, czyli przez shell logowania (`zsh -lc` / `pwsh -Command`).
Dzięki temu Claude działa nawet w WezTermie uruchomionym z Docka, który ma tylko systemowy PATH. Taki shell czyta
`~/.zprofile` i `~/.zshenv`, ale **nie** `~/.zshrc`. Ścieżki potrzebne komendom z układów muszą więc
być w tych dwóch plikach.

## Naklejka

W prawym dolnym rogu, nad paskiem statusu Neovima, jest przygaszona naklejka jak w Doki Theme. To warstwa
tła WezTerma, a Neovim ma przezroczyste tło, więc widać ją też pod kodem.

**Obrazki nie są w repo** (`stickers/*.png` jest w `.gitignore`), bo to zwykle cudze grafiki, a repo jest
publiczne. Na nowej maszynie wrzuć własne PNG do `wezterm/stickers/`; bez nich WezTerm pokazuje samo tło.

Domyślnie **każde okno losuje własną naklejkę** spośród `stickers/*.png`, w miarę możliwości inną niż
w pozostałych otwartych oknach (przy dwóch naklejkach i trzech oknach któraś się powtórzy). Okno trzyma ją
do zamknięcia; przeładowanie configu jej nie zmienia. Działa przez nadpisanie configu okna
(`window:set_config_overrides`), które ustawia się przy pierwszym odświeżeniu statusu nowego okna.

**Zmiana naklejki** w Neovimie: `:Sticker` (albo `:sticker`) pokazuje listę: losowa, „bez naklejki” i pliki
`stickers/*.png`. `:Sticker kot` przypina konkretną we wszystkich oknach (Tab podpowiada nazwy),
`:Sticker random` wraca do losowania per okno i w oknie, z którego go wywołasz, od razu losuje inną niż obecna,
`:Sticker none` wyłącza. Neovim wysyła
nazwę do WezTerma jako zmienną użytkownika `sticker` (OSC 1337, jak `IS_NVIM` ze smart-splits), a WezTerm
zapisuje wybór w `stickers/.current` (poza gitem) i przeładowuje config. Zmiana działa od razu we wszystkich
oknach i zostaje po restarcie.

Ustawienia są w tabeli `STICKER` w `appearance.lua`:

| Pole | Znaczenie |
|---|---|
| `default` | gdy `:Sticker` jeszcze nic nie wybrał: `'random'` albo nazwa pliku, np. `'kot.png'` |
| `height` | wysokość w pikselach; szerokość wynika z proporcji obrazka |
| `opacity` | 0.2 subtelnie, 1.0 pełne kolory |
| `bottom_offset` | ile wierszy nad dołem okna (3 = nad paskiem statusu Neovima) |
| `right_offset` | ile kolumn od prawej krawędzi okna (3 = w obrębie paska statusu) |

`STICKER = nil` wyłącza naklejki całkowicie (`:Sticker` wtedy nic nie zmienia). Po zmianie `Ctrl+a R`.

Nowa naklejka musi być PNG z przezroczystym tłem. Gotowe takie pliki wystarczy wrzucić do `stickers/`,
od razu pojawią się na liście w `:Sticker`.
Grafikę na jednolitym tle (np. postać na szarym tle) zamienia w naklejkę skrypt:

```sh
python3 wezterm/stickers/cut.py obrazek.png wezterm/stickers/nowa.png    # Windows: py -3 zamiast python3
```

Skrypt sam wykrywa kolor tła, usuwa je od krawędzi (kolor tła w środku postaci zostaje), wygładza brzegi,
przycina obrazek do postaci i zmniejsza go do 450 px na dłuższym boku. Nie potrzebuje żadnych bibliotek, ale czyta tylko PNG RGB/RGBA 8 bit (JPG najpierw
przekonwertuj, np. `sips -s format png obrazek.jpg --out obrazek.png`) i nie nadaje się do zdjęć.

## Zmienione domyślne zachowania

| Co | Domyślnie | Tutaj |
|---|---|---|
| `Ctrl+a` w shellu | początek linii | leader. Do programu trafia przez `Ctrl+a Ctrl+a` |
| `Ctrl+h j k l` w shellu | Backspace, nowa linia, usuń do końca linii, czyść ekran | przejście do panelu, jeśli w tym kierunku jakiś jest |
| lewy Option na Macu | wpisuje znaki specjalne | działa jako `Alt` (skróty Neovima). Polskie znaki wpisujesz prawym |
| `Cmd` + przeciągnięcie myszą | nic | przesuwa okno z dowolnego miejsca, nie tylko za pasek tytułu (Windows: `Alt`) |
| rozmiar nowego okna | 80 x 24 znaki | 150 x 42 (`initial_cols` / `initial_rows` w `appearance.lua`) |

## Ograniczenia

- Workspace'y nie przetrwają zamknięcia WezTerma, w przeciwieństwie do sesji tmuxa.
- Wklejanie obrazków do Claude Code (`Ctrl+v`) nie zostało jeszcze sprawdzone w praktyce.
