# CLAUDE.md

## Co je to za projekt

Startup dashboard pro Windows napsaný čistě v PowerShell + WinForms (žádné externí knihovny, žádný package manager). Po spuštění zobrazí počasí a předpověď pro nakonfigurovanou lokalitu, agregované RSS zprávy, rychlé spuštění vybraných aplikací a nabízí přístup k systémovým informacím Windows a k aktualizacím aplikací přes winget (jen otevře terminál).

Doména: [[powershell-workflow]]. Cílí výhradně na **PowerShell 7+** (`pwsh.exe`), kompatibilita s 5.1 se neřeší.

## Spouštění a ověření

```powershell
# spuštění
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\StartupInfo.ps1

# kontrola syntaxe všech souborů (vypíše chyby, jinak OK)
pwsh -NoProfile -Command '$bad = 0; Get-ChildItem scripts, tests -Recurse -Include *.ps1, *.psm1 | ForEach-Object { $e = $null; [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$e) | Out-Null; if ($e) { $bad++; $_.Name; $e } }; if (-not $bad) { "OK" }'

# testy čtení RSS a Atom (bez sítě)
pwsh -NoProfile -File .\tests\News.Tests.ps1

# test čtení knihovny Steamu (vlastní vymyšlená knihovna v dočasné složce)
pwsh -NoProfile -File .\tests\SteamLibrary.Tests.ps1
```

Lint není, testy pokrývají jen čtení zpráv a knihovny Steamu (bez Pesteru). Ověření = syntax-check + testy při zásahu do `News.psm1` nebo `SteamLibrary.psm1` + spuštění a vizuální kontrola UI.

## Architektura

Vstupní wrapper → hlavní skript → UI soubory (`ui/`) → datové moduly (`modules/`):

- `Spustit dashboard.cmd` — spuštění dvojklikem přes `pwsh` bez okna konzole.
- `scripts/StartupInfo.ps1` — stabilní vstupní cesta, jen deleguje na `dashboard/StartupDashboard.ps1`.
- `scripts/dashboard/StartupDashboard.ps1` — načte moduly a UI, vytvoří formulář a spodní lištu.
- `scripts/dashboard/modules/*.psm1` — datová logika bez WinForms: `Config`, `Autostart` (zástupce ve složce Po spuštění), `Weather`, `News`, `SteamLibrary` (hry a obaly), `MediaLibrary` (fotky a videa, náhledy).
- `scripts/dashboard/ui/*.ps1` — WinForms UI. Na síť nesahá přímo (výjimka: `Start-Process` pro odkazy, nastavení a terminál).
  - `Theme`, `Header`, `WeatherPanel`, `SideBar` (pruh ikon, `Add-SidePanel`, `Show-SidePanel`), `DashboardRefresh` (stažení počasí a zpráv na pozadí), `SettingsWindow` (Nastavení), `NewsSourcesEditor` (zdroje zpráv v Nastavení), `WindowPosition` (monitor), `UpdatesTerminal` (terminál s předepsaným příkazem wingetu).
  - `panels/` — obsah pravé části, jeden panel = jeden soubor: `NewsPanel` (rozložení) + `NewsActions` (chování), `AppsPanel`, `GamesPanel`, `MediaPanel`. Dlaždice s obrázkem dělá společný `ImageTiles`. Nový panel se zaregistruje v `StartupDashboard.ps1` (`-Load` = načtení až při prvním otevření a při „Obnovit dashboard“) a barvy dostane v `$applyDashboardTheme`.
- `scripts/dashboard/DashboardConfig.json` — veřejná výchozí konfigurace (`location`, `newsFeeds` s volitelným `enabled`, `quickApps`, volitelně `settings` a `mediaFolders`), jen neutrální lokalita.
- `scripts/dashboard/DashboardConfig.local.json` — soukromá konfigurace (gitignore). Pokud existuje, má přednost; UI si aktivní cestu drží v `$script:ActiveConfigPath` a `Save-DashboardConfig` (přidání/odebrání aplikace) zapisuje **tam**, nikdy do veřejného souboru, pokud local existuje.
- `scripts/dashboard/NewsCache.json` — generovaná cache zpráv (gitignore); při startu se zobrazí, pak proběhne online refresh.

### Pravidla UI

- UI soubory se načítají přes dot-sourcing do společného scope, **ne jako moduly** — obsluha událostí sdílí `$form`, `$statusLabel`, `$script:Palette`. Na pořadí načítání záleží, závislosti má každý soubor v úvodním komentáři.
- `$PSScriptRoot` uvnitř `ui/*.ps1` ukazuje do `ui/`; cesty k datům předává hlavní skript.
- Proměnná nastavená uvnitř `& $scriptblock` je lokální. Co má vidět obsluha událostí, musí být `$script:`.
- **Síť ani pomalé příkazy nikdy v hlavním vlákně**, okno by zamrzlo. Vzor: `Start-DashboardRefresh` (počasí, zprávy) a `Start-BackgroundJob` (panely), obojí `Start-ThreadJob` + `Timer`. Úloha nevidí moduly ani proměnné hlavního vlákna, moduly si importuje sama; ovládací prvky mění jen UI vlákno.

### Datové zdroje

- **Počasí**: Open-Meteo (`api.open-meteo.com`) pro aktuální stav a 7denní předpověď + ČHMÚ (`data-provider.chmi.cz`) pro reálnou teplotu z nejbližší stanice (název stanice vs. `location.name` bez diakritiky přes `Normalize-TextForMatch`). Veřejná IP přes `api.ipify.org`.
- **Zprávy**: RSS/Atom z konfigurace, parsované přes `[xml]` a XPath (RSS `<item>` i Atom `<entry>`; přímé čtení chybějícího prvku by ve StrictMode skončilo chybou). Zdroj, který selže, si nechá dosavadní zprávy.
- **Hry**: `libraryfolders.vdf` a `appmanifest_*.acf` ze složky Steamu, obaly z `appcache\librarycache\<appid>` (formát není oficiálně popsaný). Co není hra, skrývá `$script:HiddenSteamApps` v `SteamLibrary.psm1`. Spuštění přes `steam://rungameid/<appid>`.
- **Fotky a videa**: náhledy přes `IShellItemImageFactory` (stejné jako v Průzkumníku). U souborů jen v cloudu (OneDrive) první dotaz vrací `0x8004B205` (náhled se chystá), proto se panel ptá opakovaně; soubor se tím nestáhne. Soubory se nikdy nemění.

### Designová rozhodnutí

- Tlačítko **„Systém“** záměrně otevírá `ms-settings:about`, ne vlastní okno se souhrnem HW/SW.
- Instalace jako Scheduled Task byla odstraněna a nevrací se. Automatické spouštění řeší Nastavení přes zástupce ve složce Po spuštění; spouští se přes `conhost --headless`, protože `pwsh -WindowStyle Hidden` blikne konzolí.
- Vlastní okno pro aktualizace přes winget bylo odstraněno a nevrací se (důvod ve STATUS.md). Tlačítko „Aktualizace“ jen otevře terminál, příkaz spouští uživatel Enterem.
- Zůstává se u PowerShellu + WinForms, bez exe. Okno je neprůhledné: `Form.Opacity` zprůhlední i text a průsvitné jen pozadí WinForms neumí.
- Velikost hlavního okna je pevná (1260×780), nové funkce ji nemění.
- Monitor z Nastavení platí při každém startu, okno se vystředí. Zámek jen vypíná přetahování, polohu neukládá.
- Motiv, monitor a zámek polohy se ukládají v Nastavení (`settings` v aktivní konfiguraci, výchozí hodnoty v `Get-DashboardSettings`). Tlačítko ☀/☾ v hlavičce přepíná jen dočasně.

### Zkouška UI bez zásahu do uživatelových dat

Zkouší se na kopii `scripts/` v `.tmp/` (konfigurace a cache se při běhu přepisují). Zkušební skript kopii načte přes dot-sourcing a vlastním `Timer`em kliká (`PerformClick`) a ukládá snímky (`DrawToBitmap`). Skutečné aktualizace a zápis do složky Po spuštění jen se souhlasem uživatele.

## Jazyk

UI texty a chybové hlášky v češtině s plnou diakritikou. JSON s českým textem (konfigurace, cache) vždy čti/zapisuj s `-Encoding UTF8`.
