# Postranní panel

Stav: schváleno 2026-12-23, hotové kroky 1 a 2

## Cíl

Pravá polovina dashboardu přestane patřit jen zprávám. Svislý pruh ikon u pravého okraje v ní přepíná čtyři panely: Zprávy, Aplikace, Hry a Fotky a videa.

**Hotovo znamená:** klik na ikonu vymění obsah pravé části, velikost okna se nezmění, vždy je otevřený právě jeden panel a okno při přepínání nezamrzne.

## Vzhled

```text
┌──────────────────────────────────────────────── ⚙ ☾ – ✕ ┐
│ Můj startup dashboard                                   │
├───────────────────────┬────────────────────────────┬────┤
│ Počasí                │ Hry                        │ 📰 │
│                       │ ┌────┐ ┌────┐ ┌────┐ ┌────┐│ ▦  │
│ Předpověď             │ │obal│ │obal│ │obal│ │obal││▌🎮 │
│ (všech 7 dní bez      │ └────┘ └────┘ └────┘ └────┘│ 🖼 │
│  posouvání)           │ ┌────┐ ┌────┐ ┌────┐ ┌────┐│    │
│                       │ │obal│ │obal│ │obal│ │obal││    │
├───────────────────────┴────────────────────────────┴────┤
│ Systém  Software  Obnovit dashboard              Zavřít │
└─────────────────────────────────────────────────────────┘
```

- Pruh je široký 52 px a ubere je pravé části. Aktivní ikona má zvýrazněné pozadí a proužek, název panelu se ukáže po najetí myší.
- Klik na aktivní ikonu nic neudělá. Po startu se vždy otevřou Zprávy.

## Panely

| Panel | Obsah | Klik | Zdroj dat |
|---|---|---|---|
| **Zprávy** | dnešní panel beze změny chování | jako dnes | RSS |
| **Aplikace** | dnešní rychlé spuštění jako větší dlaždice s názvem, „+ Přidat“, odebrání pravým tlačítkem | spustí aplikaci | `quickApps` v konfiguraci |
| **Hry** | nainstalované hry ze Steamu s obalem, naposledy hrané nahoře | spustí hru přes Steam | soubory Steamu v PC |
| **Fotky a videa** | náhledy souborů z vybraných složek, nejnovější nahoře | otevře ve výchozí aplikaci Windows | nové `mediaFolders` v konfiguraci |

Rychlé spuštění z levé části zmizí a uvolněné místo dostane předpověď, které je dnes poslední den useknutý.

## Klíčová rozhodnutí

- **Panely se skládají jednou a pak se jen ukazují a schovávají.** Přepnutí je okamžité a zůstane výběr i posunutí seznamu. Cena je o něco víc paměti.
- **Obsah Her a Fotek se načte až při prvním otevření a na pozadí,** aby nezdržoval start. „Obnovit dashboard“ ho načte znovu, pokud už byl otevřený.
- **Hry jen z lokálních souborů Steamu,** bez přihlášení a internetu. Ověřeno na tomto PC: 43 položek, 42 má obal uložený v PC. Hra bez obalu dostane dlaždici s názvem. Jiné obchody (Epic, GOG) teď ne.
- **Co není hra** (Steamworks Common Redistributables, Blender) skryje seznam `$script:HiddenSteamApps`, protože typ položky v těchto souborech není.
- **Fotky: nejvýš 60 nejnovějších souborů,** i z podsložek. Náhledy dělá Windows, takže fungují i u videí. Dashboard soubory jen čte, nic nemaže ani nepřesouvá.

## Struktura

- `ui/SideBar.ps1` – pruh ikon, `Add-SidePanel -Id -Title -Icon -Control [-Load]`, `Show-SidePanel -Id`
- `ui/panels/` – `NewsPanel.ps1`, `NewsActions.ps1` (přesun), `AppsPanel.ps1` (z `QuickApps.ps1`), `GamesPanel.ps1`, `MediaPanel.ps1`
- `ui/BackgroundJob.ps1` – `Start-BackgroundJob -ScriptBlock -ArgumentList -OnComplete`, načítání obsahu panelů
- `modules/SteamLibrary.psm1` – `Get-SteamCoverImage -Path -Size`, `Get-SteamGames` → Id, Name, LastPlayed, CoverPath
- `modules/MediaLibrary.psm1` – `Get-MediaFiles -Folders -Limit`, `Get-MediaThumbnail -Path -Size`

## Body napojení

- **Steam:** cesta z `HKCU:\Software\Valve\Steam` (`SteamPath`), knihovny z `steamapps\libraryfolders.vdf`, hry z `steamapps\appmanifest_*.acf` (`appid`, `name`, `LastPlayed` jako unixový čas), obaly z `appcache\librarycache\<appid>\`. Spuštění: `steam://rungameid/<appid>`. Pozor: formát není oficiálně dokumentovaný, obaly mají různé názvy a podsložky, odpojený disk s knihovnou nesmí shodit celý seznam.
- **Náhledy Windows:** `IShellItemImageFactory.GetImage` přes `Add-Type`. Pozor: vrácený bitmapový handle se musí uvolnit, soubor z OneDrive uložený jen v cloudu se nesmí kvůli náhledu stáhnout, video bez kodeku náhled mít nemusí.

## Postup

Každý krok je samostatně použitelný a po každém ukážu výsledek:

1. Pruh ikon + Zprávy + Aplikace, větší předpověď.
2. Hry.
3. Fotky a videa, výběr složek tlačítkem „+ Přidat složku“ přímo v panelu.

## Otevřené otázky

1. Které složky s fotkami a videi chceš v panelu? Pro krok 1 a 2 to není potřeba.
