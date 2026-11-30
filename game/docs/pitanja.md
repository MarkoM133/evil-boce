# Pitanja za Marka

Otvorena pitanja o pravilima i brojevima. Kad odgovoriš, stavka se briše, a odluka ide u GDD.
Pretpostavke koje je engine morao napraviti sam su u `rules.md`, odjeljak "Assumptions";
precrtaj što ne valja.

## Stage claim na energiju (varijanta na testu, 2026-11-02)

Ostale pretpostavke Marko je odlučio 2026-11-02 (u `rules.md`, odjeljak Energy claim variant). Otvoreno, za kasnije:

- **2v2:** vodi li energiju i suigračev heroj, i čini li suigračev heroj stage spornim. Engine zasad: samo vlastiti heroj, a sporan je stage tek s protivničkim timom.

## Evolucija koja naraste na WT 4 (2026-11-29)

Odlučeno 29. 11.: uz zid ili rub stola pomakne se sam heroj; heroje koji mu smetaju odgurne pravim knockbackom (1 heks, mogu izletjeti sa stola); rast ne skuplja coreove. Ostalo otvoreno, engine zasad radi ovako:

- **Pratilac u prstenu:** premjesti ga na najbliži slobodan heks, bez udarca (ne može izletjeti).
- **Heroj imun na Knockback, ili onaj kojeg je nešto zaustavilo** (zid iza njega, druga boća): premjesti ga na najbliži slobodan heks, da onaj koji raste ima svojih sedam heksa.
- **Čiji je to potez za energiju na stageu:** knockback se računa timu heroja koji je narastao, i kad odgurne vlastitog heroja.

Nijedna karta to još ne radi: nema evolucije s WT 4.

## Team Bucciarati: što je engine pretpostavio (2026-11-30)

Mehanike su ugrađene po odlukama od 30. 11. Ovo nije bilo dogovoreno, pa engine zasad radi ovako; precrtaj što ne valja.

- **Swap bodies kad jedan od dvojice padne:** drugi se vraća u svoje brojke i zadrži štetu koju je nosio u tuđem tijelu (najmanje 1 HP). Zipperi palog heroja nestaju.
- **Arrow Core:** na stolu je najviše jedan. Nova karta dok jedan već leži ne stavlja drugi.
- **Zamka na specijalnom Coreu** (Life Giver): okine kao na običnom Coreu, nakon što Core napravi svoje.
- **Infected u startnoj zoni:** heroj i tamo prima štetu u End fazi. Heroj skriven u pratiocu ne prima.
- **Virus Cloud:**
  - dva oblaka koja se preklapaju bole svaki za sebe (2 + 2);
  - heroj kojeg knockback nije pomaknuo s polja (zid iza njega) ne prima štetu;
  - sredina oblaka ne smije na polje s Coreom.
- **Rewind kad je na početnom polju u međuvremenu zid:** heroj ide na najbliže slobodno polje.
- **Mirror i pomak po poljima:** dobrovoljni pomak ("move up to 2 spaces"), teleport i Rewind ne gledaju ogledalo; zaustavlja samo kuglicu koja se kotrlja ili leti od knockbacka.
- **Zipper:**
  - kuglica koja krene s polja na kojem je Zipper ne prolazi kroz njega (samo ona koja se dokotrlja);
  - ako na drugom kraju stoji kuglica, Zipper ne propušta i kuglica prijeđe preko njega kao preko običnog polja;
  - dobrovoljni pomak po poljima ne ide kroz Zipper.
- **Pola brzine:** kuglica ide upola sporije i upola sporije koči, pa prijeđe pola puta u otprilike isto vrijeme. Vjetar i brdo guraju je kao i inače.
- **Otkrivanje nišana:** igrač koji vidi nišani zadnji; njegov timer ne teče dok čeka protivnika.
- **Kick:**
  - držanje traje najviše 3 sekunde, onda se kuglica sama pusti u smjeru u kojem je miš;
  - samo držanje troši kick, i kad je kut 0;
  - dok igrač drži, usporen je cijeli stol na svim ekranima (host vrti fiziku);
  - kick vrijedi za kuglicu koju je igrač bacio, ne za knockback.

Nijedna karta ovo još ne zove: fx riječi dolaze s fx-om JO1 karata.
