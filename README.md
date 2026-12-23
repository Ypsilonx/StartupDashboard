# Startup Dashboard (PowerShell)

![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)
![Platform](https://img.shields.io/badge/platform-Windows-blue.svg)
![PowerShell](https://img.shields.io/badge/PowerShell-7%2B-5391FE.svg)

Jednoduchý startup dashboard pro Windows, který po spuštění zobrazí:
- počasí a 7denní předpověď pro vybranou lokalitu,
- agregované zprávy z RSS s krátkou anotací,
- rychlý přístup k vybraným aplikacím,
- rychlý přístup k systémovým informacím a aktualizacím software.

Projekt je psaný v PowerShell + WinForms, bez externích knihoven.

![Ukázka dashboardu v tmavém motivu](docs/dashboard-screenshot.png)

## Co to umí

- Bezrámečkové okno s vlastní hlavičkou — přesun tažením za hlavičku, tlačítka minimalizovat/zavřít.
- Světlý/tmavý motiv — při startu se odvodí ze systémového nastavení Windows (pokud máš nastavené automatické přepínání motivu Windows v určitou hodinu, dashboard to zohlední při každém spuštění), dočasně jde přepnout tlačítkem ☀/☾ v hlavičce.
- Nastavení (⚙ v hlavičce) — spouštění po startu Windows, motiv (podle Windows / světlý / tmavý), monitor, na kterém se okno otevře, a zámek polohy okna.
- Panel počasí s vizuální ikonou podle aktuálního počasí a 7denní předpovědí (scrollovatelná tabulka).
- Panel zpráv z více RSS zdrojů (ČT24, Seznam Zprávy, České noviny/ČTK, Lupa, Root) s krátkou anotací článku v náhledovém panelu (klik vybere a zobrazí anotaci, dvojklik otevře článek v prohlížeči).
- Filtrování zpráv podle zdroje (checkboxy + ALL jako výchozí).
- Postranní pruh ikon vpravo — přepíná panely Zprávy, Aplikace, Hry a Fotky a videa, velikost okna se nemění.
- Panel Hry — nainstalované hry ze Steamu s obaly, naposledy hrané nahoře, kliknutí hru spustí. Čte jen soubory Steamu v počítači, bez přihlášení.
- Panel Fotky a videa — náhledy 60 nejnovějších souborů z vybraných složek a jejich podsložek, kliknutí soubor otevře ve Windows. Soubory jen čte, ty z OneDrive kvůli náhledu nestahuje.
- Panel Aplikace — dlaždice jedním klikem spustí aplikaci, tlačítko "+ Přidat" přidá novou (ikona se vytáhne přímo z `.exe`/`.lnk`), pravým klikem jde aplikaci odebrat.
- Tlačítko "Systém" otevře systémové nastavení Windows (`ms-settings:about`) s HW/SW přehledem počítače.
- Okno "Software" se seznamem aplikací s dostupnou novou verzí a upgradem přes winget:
  - předem upozorní, že aplikace běží, je nainstalovaná dvakrát nebo ji nejde ověřit, a nabídne její zavření,
  - aktualizuje na pozadí, takže jde dál pracovat; ukazuje fázi, čas a na konci oznámení Windows,
  - aplikaci, kterou přes winget aktualizovat nejde nebo se aktualizuje sama, jde tlačítkem "Skrýt" vyřadit ze seznamu a přes "Skryté" zase vrátit,
  - neúspěch vysvětlí česky i s dalším krokem a uloží log,
  - po každé aktualizaci, i neúspěšné, smaže stažený instalátor.

## Struktura projektu

```text
docs/
  dashboard-screenshot.png           # ukázkový screenshot pro README
scripts/
  StartupInfo.ps1                    # vstupní skript (wrapper)
  dashboard/
    StartupDashboard.ps1             # hlavní skript: načte moduly a UI, sestaví okno
    modules/                         # datová logika bez UI
      Config.psm1                    # načtení a uložení konfigurace
      Autostart.psm1                 # spouštění po startu Windows
      Weather.psm1                   # počasí (Open-Meteo, ČHMÚ)
      News.psm1                      # RSS/Atom zprávy
      SteamLibrary.psm1              # nainstalované hry a obaly ze Steamu
      MediaLibrary.psm1              # nejnovější fotky a videa, náhledy z Windows
      Winget.psm1                    # seznam aktualizací, upgrade, překlad chyb
      WingetChecks.psm1              # kontroly před upgradem, zavírání aplikací
    ui/                              # WinForms okna a panely
      Theme.ps1, Header.ps1, WeatherPanel.ps1, SideBar.ps1
      DashboardRefresh.ps1, BackgroundJob.ps1, ImageTiles.ps1
      SettingsWindow.ps1, WindowPosition.ps1
      SoftwareWindow.ps1, SoftwareJobs.ps1, SoftwareUpgradeFlow.ps1
      SoftwareHidden.ps1
      panels/                        # panely přepínané postranním pruhem
        NewsPanel.ps1, NewsActions.ps1, AppsPanel.ps1, GamesPanel.ps1
        MediaPanel.ps1
    DashboardConfig.json             # konfigurace lokality, RSS feedů a rychlého spuštění
    DashboardConfig.local.json       # volitelná soukromá konfigurace (není v gitu, má přednost)
    NewsCache.json                   # automaticky generovaná lokální cache zpráv
    logs/                            # výstupy wingetu z upgradů (posledních 20, není v gitu)
tests/
  Winget.Tests.ps1                   # testy parsování a překladu chyb wingetu
  News.Tests.ps1                     # testy čtení RSS a Atom
  SteamLibrary.Tests.ps1             # test čtení knihovny Steamu
```

## Požadavky

- Windows 10/11
- PowerShell 7+ (spouští se přes `pwsh.exe`, https://aka.ms/powershell)
- Internetové připojení pro počasí a RSS
- Winget (pro sekci aktualizací software)

## Instalace

1. Nainstaluj [PowerShell 7+](https://aka.ms/powershell) (`pwsh.exe`), pokud ho ještě nemáš.
2. Stáhni si projekt (naklonuj repozitář nebo na GitHubu stáhni ZIP a rozbal):

   ```powershell
   git clone https://github.com/Ypsilonx/StartupDashboard.git
   ```

3. Uprav si podle potřeby `scripts/dashboard/DashboardConfig.json` (viz sekce [Konfigurace](#konfigurace)).

Žádná další instalace, package manager ani administrátorská práva nejsou potřeba.

## Rychlý start (manuální spuštění)

Spusť dashboard přímo z rootu projektu:

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\StartupInfo.ps1
```

## Konfigurace

Konfigurační soubor: `scripts/dashboard/DashboardConfig.json`

### Lokalita pro počasí

```json
"location": {
  "name": "Praha",
  "latitude": 50.0755,
  "longitude": 14.4378
}
```

### Zdroje zpráv (RSS)

```json
"newsFeeds": [
  { "name": "ČT24 Domácí", "url": "https://ct24.ceskatelevize.cz/rss/domaci" },
  { "name": "Seznam Zprávy", "url": "https://www.seznamzpravy.cz/rss" }
]
```

Doporučení pro přidání nového feedu:
- URL musí vracet validní RSS/Atom.
- Každý zdroj musí mít unikátní `name` (používá se ve filtru zdrojů).
- Změna konfigurace se projeví po novém otevření dashboardu.

### Rychlé spuštění aplikací

```json
"quickApps": [
  { "name": "Poznámkový blok", "path": "C:\\Windows\\notepad.exe" }
]
```

Nemusíš to editovat ručně — pohodlnější je tlačítko "+ Přidat" v panelu "Aplikace" (vybereš `.exe`/`.lnk` přes dialog), které si nastavení samo uloží zpátky do konfiguračního souboru. Odebrání jde přes pravý klik na dlaždici aplikace.

### Složky s fotkami a videi

```json
"mediaFolders": ["D:\\Fotky"]
```

Složky přidáš a odebereš tlačítky přímo v panelu "Fotky a videa".

### Vzhled a poloha okna

```json
"settings": { "theme": "System", "monitor": "Primary", "lockPosition": false }
```

Nemusíš to editovat ručně, ukládá to okno Nastavení. `theme` je `System`, `Light` nebo `Dark`. `monitor` je `Primary` nebo název zařízení Windows (např. `\\\\.\\DISPLAY2`); když není připojený, použije se hlavní monitor. `lockPosition` vypne přetahování okna.

### Lokální konfigurace (soukromá lokalita)

`DashboardConfig.json` je součástí repozitáře a obsahuje jen neutrální výchozí lokalitu (Praha) — nehodí se do něj ukládat vlastní bydliště, protože soubor je veřejný.

Pro vlastní nastavení vytvoř vedle něj soubor `scripts/dashboard/DashboardConfig.local.json` se stejnou strukturou (viz výše). Pokud existuje, dashboard ho automaticky použije místo `DashboardConfig.json`. Tento soubor je v `.gitignore`, takže zůstane jen lokálně a nedostane se do gitu.

## Poznámky k implementaci

- Zprávy jsou řazené od nejnovějších po nejstarší.
- Při startu se nejdřív zobrazí obsah `NewsCache.json` (pokud existuje) a následně proběhne online aktualizace na pozadí, okno jde mezitím používat.
- Filtrování zpráv pracuje pouze nad lokálně načtenými daty (bez síťového volání).
- Síťové načítání RSS probíhá jen při startu dashboardu a po kliknutí na "Obnovit zprávy" nebo "Obnovit dashboard".
- Pokud winget není dostupný, sekce aktualizací software zobrazí informativní stav.
- V okně "Software" se zobrazují jen aplikace s dostupnou novou verzí, každý řádek má vlastní tlačítko "Upgradovat". Najednou běží nejvýš jeden upgrade. Winget na pozadí nehlásí procenta, proto se ukazuje fáze (stahuji, ověřuji, instaluji) a uplynulý čas.
- Aplikace se zavírá jen po potvrzení a slušně (jako křížkem), násilné ukončení vyžaduje další potvrzení. U nástrojů na příkazové řádce, služeb a terminálů se zavření nenabízí.
- Velikost okna "Software" a šířky sloupců jsou na začátku `scripts/dashboard/ui/SoftwareWindow.ps1`.
- Motiv (světlý/tmavý) se čte z registru Windows (`AppsUseLightTheme`) při každém startu — žádný vlastní časovač na přepínání.
- Spouštění po startu Windows zajišťuje zástupce `Startup dashboard.lnk` ve složce Po spuštění. Po přesunutí projektu volbu v Nastavení znovu zapni, zástupce vede na původní cestu.

## Typický provozní postup

1. Uprav `DashboardConfig.json` (lokalita + feedy).
2. Otestuj manuální spuštění `StartupInfo.ps1`.
3. Při změně URL feedu nebo layoutu zkontroluj, že odkazy jdou otevřít tlačítkem "Otevřít článek".

## Troubleshooting

- Dashboard se neotevře:
  - ověř, že existuje `scripts/dashboard/StartupDashboard.ps1`.
  - spusť skript ručně v PowerShellu a zkontroluj chybový výstup.

- Nejsou data počasí/zpráv:
  - zkontroluj internetové připojení.
  - ověř funkčnost URL v `DashboardConfig.json`.

- Upgrade aplikace selhal:
  - příčina a další krok jsou ve sloupci "Výsledek", celý výstup otevře tlačítko "Log".
  - pokud upgrade dlouho stojí ve fázi "Instaluji", hledej na hlavním panelu blikající žádost o oprávnění správce (UAC).

## Licence

Projekt je dostupný pod licencí [MIT](./LICENSE) — je možné jej svobodně stahovat, používat, upravovat i dále šířit, včetně komerčního využití, při zachování copyright poznámky.

## Poděkování

Tento projekt vznikl ve spolupráci s AI asistentem [Claude](https://claude.com/claude-code) (Anthropic), který pomáhal s návrhem, laděním a dokumentací kódu.
