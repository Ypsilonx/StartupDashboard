# Stav projektu

<!-- Přepisuje se na aktuální stav, není to deník. Max. ~30 řádků. -->

Aktualizováno: 2026-12-24

## Cíl

Osobní startup dashboard. Další milník: vyzkoušet v běžném provozu.

## Hotovo

- Počasí (Open-Meteo + ČHMÚ) a 7denní předpověď.
- RSS zprávy s anotací, filtrem zdrojů a lokální cache.
- Postranní pruh ikon s panely Zprávy, Aplikace, Hry a Fotky a videa (přidání přes dialog, odebrání pravým klikem, ukládání do aktivní konfigurace).
- Bezrámečkové okno, světlý/tmavý motiv podle Windows + ruční přepínač.
- Rozdělení skriptu na `modules/` a `ui/`.
- Tlačítko Aktualizace → terminál s předepsaným `winget upgrade --all`; tlačítko Systém → `ms-settings:about`.
- Nastavení: spouštění po startu Windows, motiv, monitor, zámek polohy okna, zdroje zpráv (zapnout, přidat, odebrat).
- Počasí a zprávy se stahují na pozadí a souběžně, okno při startu nezamrzá.
- Soukromá konfigurace přes `DashboardConfig.local.json`.
- Audit dokumentace (2026-10-17): CLAUDE.md aktualizovaný podle kódu, opravený syntax-check, README s URL repa, tento STATUS.md.

## Rozpracováno

Nic. Spuštění po skutečném přihlášení do Windows se vyzkouší, až bude aplikace hotová.

## Další krok

1. Vyzkoušet spouštění po startu Windows.

## Otevřené otázky / slepé uličky

- ❌ Syntax-check přes `ParseFile(..., [ref]$null, [ref]$null)` – chyby zahodí a vždy vypíše OK. Platný příkaz je v CLAUDE.md.
- ❌ Instalace jako Scheduled Task – odstraněna, automatické spouštění řeší Nastavení přes zástupce ve složce Po spuštění.
- ❌ Průhledné okno (`Form.Opacity`) – zprůhlední i text. Obezlička se dvěma okny ztrácí kliknutí vedle textu. Průhlednost zrušena.
- ❌ Převod na exe – PS2EXE stojí na PowerShellu 5.1, skutečné exe by znamenalo přepis do C#. Není potřeba.
- Drobnosti z revize, zatím neopravené: průhledné PNG má v náhledu černé pozadí; po zavření okna čeká skrytý proces na běžící úlohu; start bez připojení se sám nezopakuje.
- ❌ Vlastní okno pro winget (kontroly, zavírání aplikací, překlad chyb, skrývání) – odstraněno. Chyby vznikají ve wingetu a v instalátorech, dashboard je uměl jen vysvětlit. Poslední verze je v commitu `e088ec8`.
- Po spuštění přes F5 ve VS Code terminál z tlačítka Aktualizace nenašel `winget`, příčina neznámá (PATH konzole rozšíření je v pořádku). Ze `Spustit dashboard.cmd` funguje.
