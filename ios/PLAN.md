# Spent za iOS — plan

Nativna iOS verzija Spent-a (web PWA u ovom repou). Nativna aplikacija postaje glavna; web ostaje kakav jeste (GitHub Pages), bez izmena.

## Za Claude sesiju koja ovo radi

- Razgovaraj sa korisnikom na srpskom (latinica). Dolazi sa .NET/Angular steka i nov je u Swiftu, pa kratke analogije pomažu (Xcode ≈ Visual Studio, SwiftUI ≈ deklarativni Angular template u kodu, SwiftData ≈ Entity Framework).
- Pre većih koraka ukratko objasni plan; korisnik voli prvo da čuje mišljenje.
- Podešavanja u aplikaciji: jedan ključni unos, ostalo izvedeno (npr. plata traži samo dan isplate).
- Git: commit i push samo kad korisnik traži. Nikad ne stage-uj `README.md` (korisnikova necommitovana izmena). Commit poruke završavaju sa `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Push na `main` ponovo deployuje web, pa pre prvog iOS pusha predloži `paths-ignore: ['ios/**']` u GitHub Pages workflow-u (`.github/workflows/`).

## Okruženje

- macOS 27.2, Xcode 27.2 (`/Applications/Xcode.app`, izabran, licenca prihvaćena), iOS 27.2 SDK.
- iOS simulator se preuzimao 7. 12. 2026 — proveri `xcrun simctl runtime list`.
- Nema plaćenog Apple Developer naloga: na telefon kasnije ide besplatnim potpisivanjem (ponovno pokretanje iz Xcode-a na 7 dana), zato za sada bez mogućnosti koje traže plaćen nalog (iCloud, push). App Store možda kasnije.

## Stack i odluke

- SwiftUI, SwiftData, samo iPhone, uspravno. Projekat živi u `ios/`.
- Nativni Liquid Glass i navigacija umesto ručno pravljenog stakla iz weba: `TabView` sa `Tab` (sistemska plutajuća staklena traka; ne skuplja se pri skrolovanju, korisnik to ne želi), `NavigationStack` sa velikim naslovima, staklena dugmad u toolbaru, sheetovi, `.glassEffect` / `.buttonStyle(.glassProminent)` za posebne delove, Swift Charts, haptika (`.sensoryFeedback`).
- Deployment target: pitaj korisnika koji iOS ima na iPhone-u (minimum 26.0 zbog Liquid Glass-a).
- Xcode projekat sa sinhronizovanim folderom (objectVersion 77, `PBXFileSystemSynchronizedRootGroup`), da novi Swift fajlovi ne traže izmene pbxproj-a. XcodeGen nije instaliran (Homebrew jeste).
- Bundle id izaberi i reci korisniku da može da se promeni do prvog slanja na App Store.

## Referenca: web aplikacija (`src/`)

- `src/db.ts` — model podataka i podrazumevane kategorije. Category: name, icon (emoji ili glyph ključ), color slot, opcioni mesečni limit, order. Expense: amount (celi dinari), `categoryId`, lokalni datum `YYYY-MM-DD`, opcioni tag i note, `createdAt`.
- `src/lib/backup.ts` — JSON backup format. Nativna aplikacija mora da uveze (i izveze) baš ovaj format, da korisnik prenese prave podatke iz web aplikacije (Još → backup).
- `src/lib/settings.ts` (mesečni budžet, plata `{day, forPrevMonth}`, prikaz Mesec/Plata) i `src/lib/period.ts` (kalendarski i platni periodi, nedelja/period/godina, srpski nazivi sa padežima) — preneti verno.
- Ekrani: `src/screens/Home.tsx` (Pregled), `History.tsx` (Istorija), `Stats.tsx` (Statistika), `More.tsx` (Još). Komponente: `EntryPage`, `CategoryPage`, `CategoryEditor`, `SalaryEditor`, `TrendColumns`, `TabBar`. Tekstove na srpskom preuzeti odatle.
- Izgled: crna pozadina, limeta akcenat `#d4fb4e` (tekst na njemu `#161a02`), boje kategorija i ostali tokeni u `src/index.css`.

## Stanje (8. 12. 2026)

- Faza 1 je gotova na branchu `ios/faza-1` (pushovano). Proverena u simulatoru iPhone 17: uvoz/izvoz backupa (i kroz Fajlove), novi trošak, izmena, brisanje, čuvanje posle ponovnog pokretanja.
- Korisnikov telefon: iPhone 17, iOS 27.2.1. Deployment target 26.0, bundle id `io.github.stefan-developer.spent`.
- `Tab(role: .search)` na iOS 27 ulazi u traku umesto da stoji odvojeno, pa je „+“ plutajuće `.glassProminent` dugme iznad trake (`RootView.swift`).
- Datum troška ostaje string `YYYY-MM-DD` kao na webu; `Logic/Period.swift` je verni prevod `period.ts` (i platni periodi).
- Debug launch argumenti za simulator: `-importBackup <putanja>` i `-exportBackup <putanja>` (`Debug/DebugLaunch.swift`).
- Faza 2 je gotova na branchu `ios/faza-2` (od `ios/faza-1`). Istorija ima Apple-ovu pretragu (`.searchable`, uvek vidljiva) i čipove; mesec deli sa Pregledom. Grafikoni su Swift Charts (`UI/TrendChart.swift`), dodir na stub pokazuje iznos. Stranica kategorije se gura u NavigationStack taba (iz Pregleda i Statistike); „+“ tada dodaje u tu kategoriju preko `AddTarget` (stranica ga zauzme na pojavljivanju, pusti pri odlasku ili promeni taba).
- Faza 3 je gotova na branchu `ios/faza-3` (od `ios/faza-2`). Još je `List` sa sekcijama Kategorije, Budžet, Podaci; editori su sheetovi sa zajedničkim okvirom `EditorSheet` (× i ✓ u toolbaru, `Screens/More/Editors.swift`). Kategorija: 64 emojija ili svoj, 9 boja, limit; brisanje pita i briše i njene unose. Plata traži samo dan, naziv plate (prethodni/ovaj mesec) se sam predloži; prvo čuvanje uključi prikaz Plata, a prekidač Mesec/Plata (`UI/PeriodToggle.swift`) stoji levo u toolbaru Pregleda kad je plata podešena. CSV izvoz je isti kao na webu (BOM, `;`).

- Faza 4 je gotova na branchu `ios/faza-4` (od `ios/faza-3`, 8. 12. 2026):
  - Baza (`Spent.store`) i podešavanja su u App Group-u `group.io.github.stefan-developer.spent` (`Model/SharedStore.swift`); stari podaci se sami prebace pri prvom pokretanju (provereno u simulatoru). Bez App Group-a aplikacija radi kao ranije, widget samo nema podatke.
  - Target `SpentWidgetExtension` (`SpentWidget/`, entitlements i Info.plist u `Config/`); deljeni fajlovi iz `Spent/` ulaze u widget preko exception seta u pbxproj-u.
  - Widget „Potrošnja“ (mali, srednji, zaključani ekran), „+“ u widgetu i dugme u Kontrolnom centru preko `OpenNewExpenseIntent` (otvara unos kroz `IntentRouter`). Widget je uvek taman (`.environment(\.colorScheme, .dark)`), kao aplikacija.
  - App Intents u `Spent/Intents/SpentIntents.swift`: Dodaj trošak, Koliko sam potrošio, Novi trošak, kao App Shortcuts (srpske i engleske fraze; Siri ne zna srpski, ali rade u Prečicama i Spotlightu). Id kategorije je kodiran `PersistentIdentifier`; porede se dekodirani id-jevi, ne stringovi (JSON ne garantuje redosled ključeva).
  - Provereno u simulatoru: sve tri prečice iz Spotlighta (upis se vidi u Pregledu), widget u galeriji. Korisniku widget nije prioritet, pa widget na početnom ekranu i dugme u Kontrolnom centru nisu dalje proveravani.
  - Na telefonu (besplatan nalog) nije probano da li Xcode prihvata App Groups; ako odbije, ukloniti `CODE_SIGN_ENTITLEMENTS` iz oba targeta.

## Faze

1. **Osnova** (prva, gotova):
   - Xcode projekat u `ios/` koji se builda iz komandne linije (`xcodebuild … -sdk iphonesimulator`).
   - SwiftData modeli, podrazumevane kategorije pri prvom pokretanju, uvoz i izvoz JSON backupa.
   - `TabView` sa Pregled, Istorija, Statistika, Još. Za sada je popunjen samo Pregled: zbir perioda, promena u odnosu na prethodni, mesečni budžet, potrošnja po kategorijama, nedavni troškovi, promena meseca (kalendarski periodi; plata dolazi u fazi 3).
   - Novi trošak i izmena iz istaknutog staklenog „+“: iznos na numeričkoj tastaturi, mreža kategorija, datum (Danas / Juče / izbor, dozvoljeni i budući datumi), predlozi oznaka po kategoriji, beleška; brisanje pri izmeni.
2. **(gotova)** Istorija (pretraga, filteri, po danima), Statistika (6 perioda, pločice, top kategorije, oznake), stranica kategorije (Nedelja/Mesec/Godina, grafikon, „+“ koji unapred bira kategoriju).
3. **(gotova)** Još: uređivanje kategorija (emoji, 9 boja, limit), mesečni budžet, period od plate do plate sa prekidačem Mesec/Plata, backup.
4. **(gotova)** Widgeti, App Intents/Siri, Kontrolni centar.

## Provera

- Kad je simulator spreman: pokreni aplikaciju u simulatoru (prvo otvori panel uživo, da korisnik gleda), uvezi backup ili ubaci probne podatke, dodaj i izmeni trošak, ponovo pokreni da proveriš da je sačuvano, pokaži snimke ekrana.
- Dok simulator nije spreman: neka se builda bez grešaka i reci to korisniku.
- Faza je gotova kad radi u simulatoru i korisnik dobije kratak rezime sa slikama i šta sledi.
