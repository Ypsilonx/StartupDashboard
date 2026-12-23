# Stav projektu

<!-- Přepisuje se na aktuální stav, není to deník. Max. ~30 řádků. -->

Aktualizováno: 2026-12-23

## Cíl

Osobní startup dashboard. Další milník: postranní panel.

## Hotovo

- Počasí (Open-Meteo + ČHMÚ) a 7denní předpověď.
- RSS zprávy s anotací, filtrem zdrojů a lokální cache.
- Rychlé spuštění aplikací (přidání přes dialog, odebrání pravým klikem, ukládání do aktivní konfigurace).
- Bezrámečkové okno, světlý/tmavý motiv podle Windows + ruční přepínač.
- Rozdělení skriptu na `modules/` a `ui/`.
- Okno Software: kontroly před upgradem, zavření běžící aplikace, běh na pozadí, česky vysvětlené chyby, log; tlačítko Systém → `ms-settings:about`.
- Nastavení: spouštění po startu Windows, motiv, monitor, zámek polohy okna.
- Počasí a zprávy se stahují na pozadí a souběžně, okno při startu nezamrzá.
- Soukromá konfigurace přes `DashboardConfig.local.json`.
- Audit dokumentace (2026-10-17): CLAUDE.md aktualizovaný podle kódu, opravený syntax-check, README s URL repa, tento STATUS.md.

## Rozpracováno

- Nic. Nastavení je hotové ve větvi `nastaveni`. Spuštění po skutečném přihlášení do Windows se vyzkouší, až bude aplikace hotová.

## Další krok

1. **Postranní panel** (vlastní spec): stálý pruh ikon vpravo, funguje jako záložky. Vždy je otevřený právě jeden panel, klik na jinou ikonu ho vymění, klik na stejnou ho nezavře. Velikost okna se **nemění**. Každý panel vlastní soubor v `ui/panels/`. Pořadí: Zprávy → Aplikace (převezme rychlé spuštění) → Hry (Steam) → Fotky a videa ze složky.

## Otevřené otázky / slepé uličky

- ❌ Syntax-check přes `ParseFile(..., [ref]$null, [ref]$null)` – chyby zahodí a vždy vypíše OK. Platný příkaz je v CLAUDE.md.
- ❌ Instalace jako Scheduled Task – odstraněna, automatické spouštění řeší Nastavení přes zástupce ve složce Po spuštění.
- ❌ Průhledné okno (`Form.Opacity`) – zprůhlední i text. Obezlička se dvěma okny ztrácí kliknutí vedle textu. Průhlednost zrušena.
- ❌ Převod na exe – PS2EXE stojí na PowerShellu 5.1, skutečné exe by znamenalo přepis do C#. Není potřeba.
- Zaseknutý instalátor drží okno Software obsazené do restartu dashboardu (dotazy na winget mají limit 2 min, instalace záměrně ne). Možné řešení: tlačítko „Přestat sledovat“.
