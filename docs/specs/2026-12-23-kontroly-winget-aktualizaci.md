# Kontroly a řešení chyb při aktualizacích přes winget

Stav: schváleno 2026-12-23, varianta A, rozšířeno o rozdělení celého skriptu

## Cíl

Okno Software před upgradem varuje, že něco nejspíš selže, a po neúspěchu řekne česky proč a co s tím.

**Hotovo znamená:** u běžící aplikace (např. TickTick) přijde varování před upgradem a každý neúspěch ukáže českou příčinu a další krok.

## Přístupy

- **A) Kontroly předem + vysvětlení chyb + běh na pozadí (doporučeno).** Prevence i náprava; zásah do modulu i okna Software.
- **B) Jen vysvětlení chyb.** Malá změna, ale selhání nepředejde.
- **Zamítnuto: modul `Microsoft.WinGet.Client`.** Při měření vynechal WinRAR a webOS Dev Manager a byl pomalejší (6,4 s oproti 2,3 s).

## Chování

### 1. Sloupec „Kontrola“

| Hodnota | Kdy |
|---|---|
| Běží (3×) | proces běží z instalační složky aplikace |
| Dvě instalace | stejná aplikace je nainstalovaná i ze Store |
| Neznámá verze | winget neumí určit nainstalovanou verzi |
| Nelze ověřit | složku ani proces neznáme; nesmí se tvářit jako „OK“ |
| OK | složku známe a nic z ní neběží |

Složka se hledá v pořadí: `InstallLocation` v registru → složka z `DisplayIcon` → balíček MSIX → malá mapa výjimek. Symlinky se rozbalují (uv běží přes `WinGet\Links`).

Měření na 32 aktualizacích: 23 složek nalezeno, 9 ne (např. Node.js, GitHub CLI, Teams). U dvou VC++ Redistributable jde navíc jen o cache instalátoru, ta se počítá jako „Nelze ověřit“. Mapa výjimek (`Id` → názvy procesů) proto pokryje hlavně Node.js a Teams.

### 2. Upgrade běžící aplikace

- Stav se ověří znovu těsně před spuštěním, seznam může být starý.
- Volby: **Zavřít a aktualizovat / Přesto zkusit / Přeskočit**.
- Zavření přes `CloseMainWindow` s limitem 10 s. Násilné ukončení jen po druhém potvrzení s varováním na neuloženou práci.
- Nástroje na příkazové řádce (Node.js, uv, Git…): jen varování a výpis procesů, zavření se nenabízí.
- Aplikaci po upgradu znovu nespouštíme.

### 3. Výsledek

Kód wingetu se převede na příčinu a další krok; neznámý kód doplní text z `winget error`.

| Kód | Příčina → další krok |
|---|---|
| `0x8A150101`, `0103`, `0111` | aplikace nebo soubor se používá → zavřít a zkusit znovu |
| `0x8A150102` | běží jiná instalace → počkat |
| `0x8A150109` | dokončí se po restartu → restartovat PC |
| `0x8A15010C` | zrušeno uživatelem (např. UAC) → zkusit znovu |
| `0x8A15002B` | žádná použitelná aktualizace → aktualizovat přímo v aplikaci |
| `0x8A150011` | nesouhlasí kontrolní součet → počkat na opravu katalogu; kontrolu neobcházíme |

Po kódu 0 se znovu ověří verze. Když se nezměnila, stav je „Dokončeno, ale verze se nezměnila“. Výsledek zůstane v řádku i po obnovení seznamu a tlačítko **Log** otevře výstup wingetu.

### 4. Běh na pozadí

Načítání i upgrade běží mimo UI vlákno, tiše (`--silent`), takže jde dál pracovat na PC i s dashboardem. Řádek ukazuje fázi (stahuji / ověřuji / instaluji) a uplynulý čas, po dokončení přijde oznámení Windows. Procenta winget na pozadí nehlásí (ověřeno). Vyrušit může výzva UAC a instalátor, který tichý režim nerespektuje. Současně běží jen jeden upgrade, ostatní tlačítka jsou mezitím vypnutá. Zavření okna během upgradu se zeptá; instalaci nepřerušuje.

## Struktura

Celý dashboard se rozdělí podle funkce: datová logika do `modules/*.psm1`, UI do `ui/*.ps1`, hlavní skript jen vše spojí. `Dashboard.Core.psm1` zanikne. Přehled souborů je v `docs/plans/2026-12-23-rozdeleni-a-kontroly-winget.md`.

Výstupy wingetu jdou do `logs/` (gitignore), drží se posledních 20.

## Body napojení

- **`winget upgrade --id <Id> --exact --disable-interactivity`:** výstup do logu, návratový kód z procesu. Kód je záporný Int32, převádí se na hex. UAC vyvolává instalátor, dashboard sám jako admin neběží.
- **Výpis wingetu:** textová tabulka s anglickou hlavičkou. Neznámá hlavička = chyba „výstup nelze přečíst“, ne „žádné aktualizace“.
- **WinForms:** ovládací prvky se mění jen z UI vlákna; dokončení úlohy hlídá `Timer`.
- **Procesy:** u procesů jiného uživatele nebo správce nemusí být cesta čitelná; hledá se pak podle názvu.

## Ověření

Test jen na překlad kódů a parsování tabulky. Zbytek jedním ručním průchodem: TickTick za běhu, zrušené UAC, úspěšný upgrade.

## Mimo rozsah

„Aktualizovat vše“, ignorování aplikací, načítání počasí a zpráv na pozadí.
