# Pitanja za Marka

Otvorena pitanja o pravilima i brojevima. Kad odgovoriš, stavka se briše, a odluka ide u GDD.
Pretpostavke koje je engine morao napraviti sam su u `rules.md`, odjeljak "Assumptions";
precrtaj što ne valja.

## Stage claim na energiju (varijanta na testu, 2026-11-02)

Ostale pretpostavke Marko je odlučio 2026-11-02 (u `rules.md`, odjeljak Energy claim variant). Otvoreno, za kasnije:

- **2v2:** vodi li energiju i suigračev heroj, i čini li suigračev heroj stage spornim. Engine zasad: samo vlastiti heroj, a sporan je stage tek s protivničkim timom. Marko (1. 12.): odlučujemo kad 2v2 dođe iz backloga.

Odgovori od 1. 12. (Team Bucciarati, WT 4) su u GDD-u i u igri.

## Novi coreovi (pravila u engineu od 25. 12. 2026, opcija `core_rules = "spent"`)

GDD 10a je ugrađen kako piše. Gdje GDD šuti, engine je morao nešto uzeti; to je ovdje, svako s onim što sad radi.

- **Male mape.** Na 23×23 i većima osam coreova uvijek stane uz pune razmake. Na 17×17 i 15×15 ne stane ni šest: 4 prazna reda i razmak 2 od stagea ne ostave mjesta (stageovi tamo drže cijelu srednju trećinu). Engine sad na malim mapama smanji oba razmaka za jedan dok ne stane, pa na 15×15 core zna ležati uz sam stage. Izmjereno na 40 stolova: 17×17 uvijek primi svih osam s 3 prazna reda i razmakom 1 od stagea; 15×15 s 2 prazna reda i razmakom 1. Moj prijedlog je to, a ne šest coreova. Što želiš?
- **Koliko traje +3000 Power, +3 DMG, +3 KB.** Sad: do kraja faze, kao karta bez trajanja; u bitci je to ta bitka.
- **Smije li se core sa statom potrošiti izvan bitke.** Sad smije, u svakom krugu karata (Preroll, Postroll, bitka), iako izvan bitke Power i KB ne rade ništa. Energy core ima smisla svugdje.
- **Tko troši.** Sad: heroj kojem idu karte (aktivirani; u bitci tvoj heroj koji je u njoj). Igrač kojem je aktivirani heroj izletio taj turn ne može potrošiti core, kao što ne može ni kartu.
- **+2 energije i prsten stagea.** Energija iz corea koju ne potrošiš na kraju turna ode u stage kao i svaka druga. Core je tako i 2 mjesta u prstenu. Sad je tako; reci ako ne smije.
- **Koji core pobjednik smije izbiti.** Sad: bilo koji core bilo kojeg gubitnika te bitke, i onoga kojeg nijedan pobjednik ne doseže i onoga koji je odustao od bitke. Dovoljno je da jedan pobjednik doseže jednog gubitnika.
- **Jedan core kod gubitnika.** Sad ispadne bez pitanja, jer nema izbora.
- **Let izbijenog corea.** Sad: ravno u jednom od šest smjerova, 2 do 4 polja. Zid ga ne zaustavlja. Heroj s dva corea ga zaustavi i core padne polje ispred njega. Ako bi pao na stage, zid ili drugi core, legne na najbliže slobodno polje.
- **„Ne dotiče kuglu".** Sad: core ne padne na polje kugle ni na polje do nje (kod kugle od sedam polja dva polja od središta).
- **Pun heroj stane na core.** Sad ga engine gurne na slobodno polje do kugle. Pravo guranje po stolu dolazi sa simulacijom.
- **Deaktiviran core čijeg heroja više nema na mapi.** Sad ga igra baci kao potrošen, jer nema dometa u koji bi se vratio.
- **Karte koje govore o coreovima.** „Activate a Core" sad znači da ga heroj uzme (nosi), zamka Life Givera okida pri uzimanju, a „for each activated Core" broji nošene. Core karte iz deckova u ovim pravilima ne ulaze u partiju. Karte ionako revidiramo kasnije; ovo je samo da znaš što sad rade.
- **Dva ring-outa.** Pitanja za ring-out sad uvijek idu redom inicijative, i u starim pravilima.
