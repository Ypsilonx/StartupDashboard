# Stav projektu

<!-- Přepisuje se na aktuální stav, není to deník. Max. ~30 řádků. -->

Aktualizováno: 2026-12-23

## Cíl

Osobní startup dashboard. Aktuální milník: spolehlivé aktualizace přes winget (kontroly předem, česky vysvětlené chyby, běh na pozadí).

## Hotovo

- Počasí (Open-Meteo + ČHMÚ) a 7denní předpověď.
- RSS zprávy s anotací, filtrem zdrojů a lokální cache.
- Rychlé spuštění aplikací (přidání přes dialog, odebrání pravým klikem, ukládání do aktivní konfigurace).
- Bezrámečkové okno, světlý/tmavý motiv podle Windows + ruční přepínač.
- Okno Software s upgradem přes winget; tlačítko Systém → `ms-settings:about`.
- Soukromá konfigurace přes `DashboardConfig.local.json`.
- Audit dokumentace (2026-10-17): CLAUDE.md aktualizovaný podle kódu, opravený syntax-check, README s URL repa, tento STATUS.md.

## Rozpracováno

- Větev `rozdeleni-a-kontroly-winget`, plán `docs/plans/2026-12-23-rozdeleni-a-kontroly-winget.md`. Hotové tasky 1–6 (rozdělení na `modules/` a `ui/`, modul Winget s testy, kontroly WingetChecks, okno Software na pozadí, dialog u běžící aplikace). Zbývá vyzkoušet zavření a aktualizaci TickTicku a task 7.

## Další krok

1. Dokončit winget (tasky 3–7).
2. **Nastavení** (⚙ v hlavičce): spouštění po startu Windows přes zástupce ve složce Po spuštění, průhlednost (min. 50 %), motiv Podle Windows / Světlý / Tmavý s uložením.
3. **Postranní panel** (vlastní spec): stálý pruh ikon vpravo, funguje jako záložky. Vždy je otevřený právě jeden panel, klik na jinou ikonu ho vymění, klik na stejnou ho nezavře. Velikost okna se **nemění**. Každý panel vlastní soubor v `ui/panels/`. Pořadí: Zprávy → Aplikace (převezme rychlé spuštění) → Hry (Steam) → Fotky a videa ze složky.

## Otevřené otázky / slepé uličky

- ❌ Syntax-check přes `ParseFile(..., [ref]$null, [ref]$null)` – chyby zahodí a vždy vypíše OK. Platný příkaz je v CLAUDE.md.
- ❌ Instalace jako Scheduled Task – odstraněna, dashboard se spouští ručně. Automatické spouštění se vrátí v Nastavení, ale jen přes zástupce ve složce Po spuštění.
