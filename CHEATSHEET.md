# Ściąga

Dwa leadery:
- **`Ctrl+a`** to leader WezTerma (panele, zakładki, projekty). Wciśnij i puść, potem drugi klawisz.
- **`spacja`** to leader Neovima. Wciśnij spację i poczekaj sekundę, a which-key pokaże wszystkie skróty.
  To samo działa po `g`, `z`, `[`, `]`, `Ctrl+w` oraz po `d` / `y` / `c` (podpowiada ruchy, np. `iw`, `i"`).
- **`spacja ?`** otwiera tę ściągę w Neovimie po prawej, na sekcji o Neovimie. `q` albo znowu `spacja ?` zamyka.

`Alt` to **lewy** Option na Macu. Prawy dalej wpisuje polskie znaki.

---

## Kod ↔ Claude: codzienny przepływ

```
┌──────────── zakładka "code" ────────────┐
│  Neovim               │  Claude Code    │
│                       │                 │
│      Ctrl+h  ◄────────┼────────► Ctrl+l │
└─────────────────────────────────────────┘
```

| Chcę… | Skrót |
|---|---|
| otworzyć Claude'a obok kodu | `Ctrl+a a` (pierwszy raz w sesji wpisz w nim `/ide`) |
| schować Claude'a i pokazać z powrotem | `Ctrl+a a` w Claudzie chowa go (kod na cały ekran, rozmowa trwa w tle), `Ctrl+a a` w kodzie pokazuje |
| **przejść z kodu do Claude'a** | `Esc`, potem `Ctrl+l` |
| **wrócić z Claude'a do kodu** | `Ctrl+h` |
| powiększyć bieżący panel na cały ekran i z powrotem | `Ctrl+a z` |
| wysłać Claude'owi zaznaczony kod | `V` (zaznacz linie), potem `spacja c s` |
| dodać cały plik do rozmowy | `spacja c b` |
| przyjąć / odrzucić zmianę od Claude'a (diff w Neovimie) | `spacja c a` / `spacja c d` |
| zamknąć panel Claude'a | w Claudzie `/exit` albo `Ctrl+a x` |

> **Dlaczego `Ctrl+l` nie działa?** W trybie wpisywania (`-- INSERT --` na dole) Neovim przejmuje
> `Ctrl+h` (podpowiedź sygnatury). Najpierw `Esc`, potem `Ctrl+h/j/k/l`.

### W samym Claude Code

| Skrót | Co robi |
|---|---|
| `@nazwa-pliku` | wskazuje plik w wiadomości |
| `Esc` | przerywa Claude'a w trakcie odpowiedzi |
| `Esc` `Esc` | cofa się do wcześniejszej wiadomości |
| `Shift+Tab` | przełącza tryb (zwykły / akceptuj zmiany / plan) |
| `Shift+Enter` | nowa linia bez wysyłania |
| `Ctrl+v` | wkleja obrazek (zrzut ekranu) |
| `!komenda` | uruchamia komendę w shellu |
| `/ide`, `/clear`, `/help` | łączy z Neovimem, czyści rozmowę, pokazuje pomoc |

---

## WezTerm (`Ctrl+a`, potem…)

### Projekty

| Klawisz | Co robi |
|---|---|
| `f` | **lista projektów**: pisz nazwę, Enter. `●` to projekt już otwarty, w nawiasie układ |
| | otwarty projekt ma zakładki **code** (Neovim + Claude), **dev** (komenda wpisana, Enter ją startuje) i **shell** |
| `s` | lista otwartych projektów (workspace'ów) |
| `Tab` | następny otwarty projekt |

### Panele

| Klawisz | Co robi |
|---|---|
| `Ctrl+h j k l` (bez leadera) | przejście do panelu w lewo / dół / górę / prawo. Gdy w tym kierunku nie ma panelu, klawisz trafia do programu, więc w shellu i w Claudzie po prawej działają `Ctrl+l` (czyść ekran), `Ctrl+k` (usuń do końca linii) i `Ctrl+j` (nowa linia) |
| `\` / `-` | podział pionowy (panel obok) / poziomy (panel pod spodem) |
| `z` | zoom panelu |
| `r`, potem `h j k l`, na koniec `Esc` | zmiana rozmiaru |
| `{` / `}` | zamiana paneli miejscami |
| `x` | zamknięcie panelu |
| `a` | Claude Code w panelu po prawej: otwiera, przechodzi do niego, a w nim chowa (działa dalej w tle). Gdy skończy albo czeka, a ty jesteś gdzie indziej: powiadomienie macOS i `● Claude …` na pasku. Na dole Claude'a: model, koszt sesji / dnia / 5-godzinnego okna limitu, czas do jego końca, zapełnienie kontekstu (ccusage) |

### Zakładki

| Klawisz | Co robi |
|---|---|
| `c` | nowa zakładka |
| `1`…`9` | zakładka o tym numerze |
| `n` / `p` | następna / poprzednia |
| `,` | zmiana nazwy |
| `&` | zamknięcie |

### Tekst na ekranie

| Klawisz | Co robi |
|---|---|
| `[` | tryb kopiowania: ruchy Vima, `v` zaznacz, `y` kopiuj, `/` szukaj, `Esc` wyjście |
| `]` | wklej ze schowka |
| `/` | szukaj w historii terminala |
| `q` | quick select: ścieżki, hashe i liczby z ekranu dostają literki, wciśnięcie literki kopiuje |
| `u` | wybierz URL z ekranu i otwórz go w przeglądarce |

### Inne

| Klawisz | Co robi |
|---|---|
| `m` | **devtop**: co z rzeczy deweloperskich działa i ile zjada. Projekty (npm run dev, tauri dev z portami, Neovim + LSP, Claude), edytory, przeglądarki, Docker. ⚠ = proces bez terminala (zapomniany serwer); `x` zamyka wybrany, `q` wychodzi |
| `M` | pełny monitor zasobów (btop; na Windowsie Menedżer zadań); `q` zamyka |
| `:` | paleta komend |
| `R` | przeładuj config |
| `Cmd` + przeciągnij myszą (bez `Ctrl+a`) | przesuń okno WezTerma (Windows: `Alt`) |
| `Ctrl+a` | wyślij `Ctrl+a` do programu |

---

## Neovim

### Pliki i szukanie

| Skrót | Co robi | VS Code |
|---|---|---|
| `Ctrl+p` | pliki w gicie | `Cmd+P` |
| `spacja p f` | wszystkie pliki (bez ukrytych i tych z .gitignore) | |
| `spacja p e` | pliki `.env*` (także ukryte i z .gitignore) | |
| `spacja p g` | szukanie tekstu na żywo | `Cmd+Shift+F` |
| `spacja p s` | szukanie podanego słowa | |
| `spacja p w` | szukanie słowa pod kursorem w całym projekcie | |
| `spacja p r` | powrót do ostatniego wyszukiwania (ten sam tekst i pozycja) | |
| `spacja p o` | ostatnio otwierane pliki | Open Recent |
| `spacja p b` | otwarte pliki (bufory) | |
| `spacja p d` | wszystkie błędy i ostrzeżenia, z podglądem | |
| `spacja p k` | **szukanie skrótów** po opisie, np. „harpoon”, „git” | `Cmd+K Cmd+S` |
| `Ctrl+n` | drzewo plików (pokaż / ukryj) | Explorer |
| `spacja e` | przejście do drzewa | |
| `-` / `spacja p v` | katalog bieżącego pliku w oil (to samo otwiera `nvim .`), szczegóły niżej | |
| `spacja b f` | otwarte pliki (bufory) | |
| `spacja g t` | pliki zmienione w gicie | |

W oknie wyszukiwania: `Ctrl+n` / `Ctrl+p` następny / poprzedni wynik, `Enter` otwórz,
`Ctrl+v` / `Ctrl+x` otwórz obok / pod spodem, `Ctrl+u` / `Ctrl+d` przewijanie podglądu,
**`Ctrl+q` wszystkie wyniki do listy quickfix** (potem `]q` / `[q`), `Esc` tryb normalny, drugi `Esc` zamyka.

### Harpoon: 4 pliki pod ręką

| Skrót | Co robi |
|---|---|
| `spacja a` / `spacja A` | przypnij bieżący plik na koniec / na początek |
| `Alt+1` … `Alt+4` | skocz do przypiętego pliku |
| `Ctrl+e` | lista przypiętych (można edytować jak tekst, `dd` usuwa) |

### oil: pliki edytowane jak tekst

Otwiera się po `nvim .`, `-` i `spacja p v`. Zmieniasz tekst, a `:w` wykonuje zmiany na dysku
(najpierw pokazuje ich listę do potwierdzenia, do tego czasu `u` cofa).

| Chcę… | W oil |
|---|---|
| otworzyć plik / wejść do katalogu | `Enter` |
| katalog wyżej | `-` |
| zmienić nazwę | edytuj linię, np. `ciw` nowa-nazwa, potem `:w` |
| usunąć | `dd`, potem `:w` |
| nowy plik / katalog | `o` nazwa (z `/` na końcu to katalog), potem `:w` |
| przenieść | `dd`, wejdź do innego katalogu, `p`, potem `:w` |
| otworzyć obok | `Ctrl+s` |
| podgląd bez otwierania / odśwież | `gp` / `gr` |
| pokaż / ukryj ukryte pliki | `g.` |
| wszystkie klawisze | `g?` |

### Kod (LSP)

| Skrót | Co robi | VS Code |
|---|---|---|
| `gd` | definicja | F12 |
| `Ctrl+o` / `Ctrl+i` | wstecz / naprzód po skokach | `Ctrl+-` |
| `K` | dokumentacja pod kursorem | hover |
| `spacja v r r` | gdzie użyte | Shift+F12 |
| `spacja v r n` | zmiana nazwy | F2 |
| `spacja v c a` | szybka poprawka | `Cmd+.` |
| `spacja v d` | pokaż błąd pod kursorem | |
| `]d` / `[d` | następny / poprzedni błąd, od razu z okienkiem pełnego komunikatu | F8 |
| `spacja x x` | lista wszystkich błędów | Problems |
| `spacja f` | formatuj (i tak formatuje się przy zapisie) | |
| `Ctrl+h` (w trybie wpisywania) | podpowiedź sygnatury | |
| `Ctrl+Space`, `Ctrl+n/p`, `Ctrl+y` | podpowiedzi: otwórz, wybierz, zatwierdź | |

### Edycja

| Skrót | Co robi |
|---|---|
| `daf` / `dif` | usuń funkcję / wnętrze funkcji (`c` zmienia, `v` zaznacza, `y` kopiuje) |
| `dac` / `dic` | to samo dla klasy |
| `daa` / `dia` | argument funkcji z przecinkiem / bez |
| `J` / `K` w zaznaczeniu | przesuń zaznaczone linie w dół / górę |
| `spacja y` | kopiuj do schowka systemowego |
| `spacja p` w zaznaczeniu | wklej, nie tracąc tego, co było w schowku |
| `spacja d` | usuń bez nadpisywania schowka |
| `spacja s` | zamień słowo pod kursorem w całym pliku |
| `gsaiw"` | otocz słowo cudzysłowem (`gsa` + obiekt + znak, np. `gsaiw)`, w zaznaczeniu `gsa"`) |
| `gsd"` / `gsr"'` | usuń cudzysłowy wokół / zamień `"` na `'` (działa też z `)`, `]`, `}`, `t` dla tagów) |
| `spacja u` | drzewo historii zmian (undotree) |
| `Ctrl+c` | wyjście z trybu wpisywania (jak `Esc`) |

### Otwarte pliki (karty) i okna

Każdy otwarty plik zostaje w tle i widać go na pasku na górze (`●` = niezapisane zmiany).

| Skrót | Co robi | VS Code |
|---|---|---|
| `Ctrl+6` | poprzedni plik i z powrotem (`:b#`, jeśli `Ctrl+6` nie działa) | `Ctrl+Tab` |
| `]b` / `[b` | następny / poprzedni plik na pasku | |
| `spacja p b` | lista otwartych plików z wyszukiwaniem | |
| `spacja b d` | zamknij plik (z niezapisanymi zmianami odmawia) | `Cmd+W` |
| `Ctrl+w v` / `:vsplit plik` | podział: drugi plik obok (w telescope `Ctrl+v`, w oil `Ctrl+s`) | Split Editor |
| `Ctrl+w q` | zamknij okno (plik zostaje otwarty w tle) | |

### Okna i reszta

| Skrót | Co robi |
|---|---|
| `Ctrl+h j k l` | między oknami Neovima i panelami WezTerma |
| `Alt+h j k l` | zmiana rozmiaru okna |
| `spacja g s` | git status (fugitive): `s` dodaje do commita, `cc` robi commit |
| `]h` / `[h` | następna / poprzednia zmiana w pliku (znaczniki przy numerach linii) |
| `spacja g p` / `spacja g r` | podgląd / cofnięcie zmiany pod kursorem |
| `spacja g a` | dodaj zmianę pod kursorem do commita (drugi raz: wycofaj) |
| `spacja g b` | kto i kiedy zmienił tę linię (blame) |
| `spacja g B` | blame całego pliku: kolumna z autorem i datą przy każdej linii; Enter pokazuje commit, `q` zamyka |
| `spacja g h` | historia pliku: commity po lewej (na dole ten, który go stworzył), po prawej zmienione linie; Enter otwiera tę wersję obok w porównaniu |
| `spacja g h` w trybie `v` | historia tylko zaznaczonych linii |
| `spacja g R` | cofnij wszystkie zmiany w pliku do ostatniego commita (tylko w buforze: `u` przywraca, `:w` zapisuje) |
| `spacja g q` | lista wszystkich zmian w repo, także w nieotwartych plikach; Enter skacze, `]q` / `[q` dalej |
| `]x` / `[x` | następny / poprzedni konflikt po merge albo rebase (górna wersja i dolna podświetlone) |
| `spacja m o` / `spacja m t` | konflikt: zostaw naszą (górną) / weź ich (dolną). Przy rebase „nasza” to `main`, „ich” to twoje commity |
| `spacja m b` / `spacja m 0` | konflikt: zostaw obie / usuń obie |
| `spacja m l` | wszystkie konflikty w repo na liście (quickfix); po rozwiązaniu `:w` i `git add` |
| `]q` / `[q` | następny / poprzedni wynik w quickfix |
| `spacja t c` | zasłoń / odsłoń wartości w `.env` (domyślnie widoczne; zasłoń przed udostępnianiem ekranu) |
| `nvim` (bez pliku) | ekran startowy: wpisz kilka liter albo cyfrę z Harpoona, Enter otwiera |
| `:Fidget history` | wcześniejsze powiadomienia (okienka w prawym górnym rogu znikają po kilku sekundach) |
| `:Hardtime toggle` | wyłącz / włącz podpowiedzi krótszych ruchów (np. „Use D instead of d$”) |
| `:Doctor` | sprawdzenie całego configu |
| `:Sticker` | zmiana naklejki w prawym dolnym rogu WezTerma (domyślnie losowa, osobna w każdym oknie); `:Sticker kot` przypina we wszystkich oknach (Tab podpowiada), `:Sticker random` losuje inną w tym oknie, `:Sticker none` wyłącza |
| `:FormatToggle` | wyłącz / włącz formatowanie przy zapisie |
| `:Mason`, `:Lazy` | serwery LSP, wtyczki |
