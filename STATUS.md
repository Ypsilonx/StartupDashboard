# Stav projektu

<!-- Přepisuje se na aktuální stav, není to deník. Max. ~30 řádků. -->

Aktualizováno: 2026-12-23

## Cíl

Osobní startup dashboard. Další milník: dokončit postranní panel a vyzkoušet v běžném provozu.

## Hotovo

- Počasí (Open-Meteo + ČHMÚ) a 7denní předpověď.
- RSS zprávy s anotací, filtrem zdrojů a lokální cache.
- Postranní pruh ikon s panely Zprávy, Aplikace, Hry a Fotky a videa (přidání přes dialog, odebrání pravým klikem, ukládání do aktivní konfigurace).
- Bezrámečkové okno, světlý/tmavý motiv podle Windows + ruční přepínač.
- Rozdělení skriptu na `modules/` a `ui/`.
- Okno Software: kontroly před upgradem, zavření běžící aplikace, běh na pozadí, česky vysvětlené chyby, log, skrytí aplikací; tlačítko Systém → `ms-settings:about`.
- Nastavení: spouštění po startu Windows, motiv, monitor, zámek polohy okna.
- Počasí a zprávy se stahují na pozadí a souběžně, okno při startu nezamrzá.
- Soukromá konfigurace přes `DashboardConfig.local.json`.
- Audit dokumentace (2026-10-17): CLAUDE.md aktualizovaný podle kódu, opravený syntax-check, README s URL repa, tento STATUS.md.

## Rozpracováno

- Postranní panel ve větvi `postranni-panel`: hotové všechny tři kroky, revize proběhla a nálezy jsou opravené, zbývá sloučení do `master`. Spuštění po skutečném přihlášení do Windows se vyzkouší, až bude aplikace hotová.

## Další krok

1. Sloučit větev `postranni-panel`.
2. Vyzkoušet spouštění po startu Windows.

## Otevřené otázky / slepé uličky

- ❌ Syntax-check přes `ParseFile(..., [ref]$null, [ref]$null)` – chyby zahodí a vždy vypíše OK. Platný příkaz je v CLAUDE.md.
- ❌ Instalace jako Scheduled Task – odstraněna, automatické spouštění řeší Nastavení přes zástupce ve složce Po spuštění.
- ❌ Průhledné okno (`Form.Opacity`) – zprůhlední i text. Obezlička se dvěma okny ztrácí kliknutí vedle textu. Průhlednost zrušena.
- ❌ Převod na exe – PS2EXE stojí na PowerShellu 5.1, skutečné exe by znamenalo přepis do C#. Není potřeba.
- Drobnosti z revize, zatím neopravené: průhledné PNG má v náhledu černé pozadí; po zavření okna čeká skrytý proces na běžící úlohu; start bez připojení se sám nezopakuje.
- Zaseknutý instalátor drží okno Software obsazené do restartu dashboardu (dotazy na winget mají limit 2 min, instalace záměrně ne). Možné řešení: tlačítko „Přestat sledovat“.
