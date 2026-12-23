# Plán: rozdělení skriptu a kontroly aktualizací přes winget

**Cíl:** rozdělit dashboard na soubory podle funkce a přidat kontroly a vysvětlení chyb do okna Software.

**Spec:** `docs/specs/2026-12-23-kontroly-winget-aktualizaci.md`

**Provádění:** v hlavní session, po každém tasku ukázka výsledku a stop. Commit jen na pokyn.

## Cílová struktura (`scripts/dashboard/`)

| Soubor | Obsah | Řádků cca |
|---|---|---|
| `StartupDashboard.ps1` | načtení modulů a UI, konfigurace, formulář, spodní lišta, celkové obnovení, start | 250 |
| `modules/Config.psm1` | `Get-DashboardConfig`, `Save-DashboardConfig` | 80 |
| `modules/Weather.psm1` | `Get-WeatherSnapshot` + interní funkce počasí a ČHMÚ | 270 |
| `modules/News.psm1` | `Get-NewsFeedItems` | 170 |
| `modules/Winget.psm1` | seznam, spuštění upgradu, překlad kódů | 250 |
| `modules/WingetChecks.psm1` | hledání složky a procesů, zavírání aplikací | 200 |
| `ui/Theme.ps1` | detekce motivu, paleta, aplikace barev | 150 |
| `ui/Header.ps1` | hlavička, přepínač motivu, tažení okna | 160 |
| `ui/WeatherPanel.ps1` | panel počasí a jeho naplnění | 220 |
| `ui/QuickApps.ps1` | dialog, panel a akce rychlého spuštění | 230 |
| `ui/NewsPanel.ps1` | rozložení panelu zpráv | 160 |
| `ui/NewsActions.ps1` | cache, filtr, vykreslení, události zpráv | 240 |
| `ui/SoftwareWindow.ps1` | okno Software | 350 |

`Dashboard.Core.psm1` zanikne. `StartupInfo.ps1`, konfigurační soubory a `NewsCache.json` zůstanou, kde jsou.

**Proč je logika v `.psm1` a UI v `.ps1`:** obsluha událostí sdílí proměnné (`$form`, `$statusLabel`, `$script:Palette`). UI soubory se proto načítají přes `. soubor.ps1` do společného prostoru. Modul by proměnné oddělil a vyžádal by si přepis UI.

## Pravidla pro všechny tasky

- PowerShell 7+, bez externích knihoven, texty česky, u každé funkce comment-based help.
- Moduly nepoužívají WinForms. Ovládací prvky se mění jen z UI vlákna.
- Tasky 1 a 2 kód **jen přesouvají**, chování ani texty se nemění.

## Body napojení

| Kde | Vstup → výstup | Na co si dát pozor |
|---|---|---|
| Dot-sourcing UI | `. ui/X.ps1` → proměnné a funkce ve scope hlavního skriptu | záleží na pořadí; `$PSScriptRoot` uvnitř ukazuje do `ui/`, cesty proto předává hlavní skript |
| `winget upgrade` | `--id <Id> --exact --disable-interactivity` + souhlasy → exit code, text | kód je záporný Int32; UAC vyvolává instalátor; výstup je UTF-8 |
| Průběh wingetu | průběžně čtený log → fáze | při přesměrování winget **nehlásí procenta ani MB** (ověřeno 2026-12-23), jen řádky `Downloading`, `Successfully verified`, `Starting package install`; log se čte sdíleně, winget do něj ještě píše |
| Nemodální okno | `Show()` místo `ShowDialog()` | funkce skončí hned, události by přišly o její lokální proměnné → stav okna držet v `$script:SoftwareState` |
| `winget error <kód>` | hex → symbol a anglický text | jen záloha pro neznámé kódy |
| `Start-ThreadJob` | skript + argumenty → job | nevidí moduly ani proměnné hlavního vlákna, modul se importuje uvnitř jobu |
| WinForms `Timer` | tik po 300 ms → kontrola stavu jobu | po dokončení i zavření okna zastavit a uvolnit |
| Registr Uninstall | `DisplayName` = název z wingetu → `InstallLocation` / `DisplayIcon` | hodnoty často chybí; ignorovat obecné složky (`Program Files`), `C:\Windows` a `Package Cache` |

## Tasky

### Task 1: Rozdělit datový modul

- **Soubory:** nové `modules/Config.psm1`, `Weather.psm1`, `News.psm1`, `Winget.psm1`; zrušit `Dashboard.Core.psm1`; importy v `StartupDashboard.ps1`.
- **Změna:** přesun funkcí beze změny signatur. Výchozí `ConfigPath` míří o složku výš (`$PSScriptRoot/..`).
- **Ověření:** syntax-check nových souborů a spuštění dashboardu: načte se počasí, zprávy i seznam aktualizací.

### Task 2: Rozdělit UI

- **Soubory:** nových 7 souborů v `ui/`, zkrácený `StartupDashboard.ps1`.
- **Změna:** pořadí načítání: Theme → SoftwareWindow → formulář → Header → QuickApps → WeatherPanel → NewsPanel → spodní lišta → NewsActions. Funkce pro barvy se zavolá až po vytvoření všech prvků.
- **Ověření:** porovnání řádků před a po (nic nechybí ani nepřibylo kromě načítání) a jeden průchod UI: vzhled proti screenshotu z doby před změnou, motiv, tažení okna, filtr zpráv, přidání a odebrání aplikace.

### Task 3: Seznam aktualizací a překlad chyb

- **Soubory:** `modules/Winget.psm1`, nový `tests/Winget.Tests.ps1`.
- **Rozhraní:**
  - `ConvertFrom-WingetUpgradeTable -Text <string>` → objekty `Name, Id, CurrentVersion, AvailableVersion, Source`; bez hlavičky vyhodí výjimku, prázdný seznam vrátí jen u hlášky, že aktualizace nejsou.
  - `Get-AvailableSoftwareUpdates` → `Status, Updates, RawOutput` jako dosud, nově s `--include-unknown`.
  - `Resolve-WingetExitCode -ExitCode <int>` → `Hex, Success, Cause, NextStep` podle tabulky ve specu.
  - `Get-WingetPhase -LogText <string>` → `Starting`, `Downloading`, `Verifying`, `Installing`, `Finished`.
  - `Invoke-WingetUpgrade -Id <string> -LogPath <string>` (běží s `--silent`, výstup průběžně do logu) → `ExitCode, Hex, Success, Cause, NextStep, VersionChanged, LogPath`; log do `logs/`, drží posledních 20.
- **Testy:** parsování uloženého výpisu, nečitelný výpis, překlad kódů (známý, neznámý, záporný), rozpoznání fáze. Obyčejný skript bez závislosti, protože na stroji je jen Pester 3.4.
- **Ověření:** `pwsh -NoProfile -File tests/Winget.Tests.ps1` projde a skutečný seznam se načte. Žádný upgrade se nespouští.

### Task 4: Kontroly před upgradem

- **Soubory:** `modules/WingetChecks.psm1`.
- **Rozhraní:**
  - `Get-UpgradeCheck -Updates <object[]>` → pro každé `Id`: `State` (`Running`, `Duplicate`, `UnknownVersion`, `Unverified`, `Ok`), `Text`, `Processes`, `CanClose`. Registr, balíčky a procesy se čtou jednou pro celý seznam. Při více nálezech rozhoduje uvedené pořadí a `Text` vypíše všechny.
  - `Stop-UpgradeBlocker -ProcessId <int[]> -TimeoutSeconds 10 [-Force]` → procesy, které stále běží. Bez `-Force` jen slušné zavření.
- **Mapa výjimek:** Node.js → `node`, GitHub CLI → `gh`, Python Launcher → `py`, Rustup → `rustup`/`cargo`/`rustc`, ILSpy → `ILSpy`; balíčky Teams → `MSTeams`, Terminal Preview → `Microsoft.WindowsTerminalPreview`.
- **`CanClose = $false`:** nástroje na příkazové řádce, služby a všechno, z čeho běží sám dashboard (terminál, `pwsh`).
- **Ověření:** nad skutečným seznamem hlásí běžící TickTick, uv a Node.js; aplikace bez známé složky mají „Nelze ověřit“, ne „OK“.

### Task 5: Běh na pozadí a výsledek v okně

- **Soubory:** `ui/SoftwareWindow.ps1`, `.gitignore` (`logs/`).
- **Změna:** seznam i upgrade přes `Start-ThreadJob` + `Timer`; nové sloupce Kontrola a Výsledek, tlačítko Log. Během práce jsou tlačítka vypnutá, výsledek přežije obnovení seznamu, zavření okna během upgradu se zeptá.
- **Průběh:** řádek ukazuje fázi a uplynulý čas, např. „2/3 Instaluji… 0:42“, a pruh se plynule hýbe. Okno Software je nemodální, takže jde dál používat i dashboard a obojí minimalizovat. Po dokončení přijde oznámení Windows s výsledkem.
- **Ověření:** při načítání i upgradu jde okno posouvat a dashboard používat; jeden skutečný upgrade malé aplikace, **kterou předem odsouhlasíš**, ukáže střídání fází, oznámení, výsledek a otevře log.

### Task 6: Dialog u běžící aplikace

- **Soubory:** `ui/SoftwareWindow.ps1`.
- **Změna:** těsně před spuštěním nová kontrola. Podle `CanClose` dialog Zavřít a aktualizovat / Přesto zkusit / Přeskočit, nebo jen varování s výpisem procesů. Vynucené ukončení po druhém potvrzení.
- **Ověření:** TickTick za běhu: projít Přeskočit, pak Zavřít a aktualizovat; u Node.js se zavření nenabízí.

### Task 7: Dokumentace a revize

- **Soubory:** `README.md`, `CLAUDE.md` (architektura, syntax-check všech souborů, umístění `$dashboardOpacity`), `STATUS.md`.
- **Změna:** popis nové struktury a kontrol; jedna nezávislá revize kódu a oprava nálezů.
- **Ověření:** příkazy z dokumentace fungují a definice hotovo ze specu je splněná.

## Na co se zaměřit při revizi

- Aplikace zavřená křížkem se jen schová do lišty → po 10 s se pozná, že stále běží.
- Upgrade terminálu, ze kterého dashboard běží → varování, žádné zavření.
- Zavření celého dashboardu během upgradu → dotaz, instalace se nepřeruší.
- Dvě aplikace se stejným názvem → výsledek se páruje podle `Id`.
