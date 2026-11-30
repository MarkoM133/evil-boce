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

Mehanike su ugrađene po odlukama od 30. 11. Navečer isti dan Marko je odlučio: swap kad jedan padne (drugi se vraća u svoje brojke), kuglica koja izađe iz Zippera progura onu koja tamo stoji, kick usporava cijeli stol i troši se samim držanjem, dva oblaka bole 2 + 2, Infected boli i u startnoj zoni, novi Arrow Core makne stari i padne na novo polje, ogledalo zaustavlja samo kuglicu u pokretu (pomak po poljima, teleport i Rewind prolaze), kuglica bačena s polja Zippera uvijek izađe iz drugog, pomak po poljima ide kroz Zipper, knockback koji završi u oblaku boli i kad heroj ostane na istom polju, zamka na specijalnom Coreu okine nakon što Core napravi svoje, vjetar i brdo guraju usporenu kuglicu kao i svaku, a kick se nakon 3 sekunde pusti kamo miš pokazuje. Ostalo nije bilo dogovoreno, pa engine zasad radi ovako; precrtaj što ne valja.

- **Infected i pratilac:** heroj skriven u pratiocu ne prima štetu od infekcije.
- **Virus Cloud:**
  - sredina oblaka ne smije na polje s Coreom.
- **Rewind kad je na početnom polju u međuvremenu zid:** heroj ide na najbliže slobodno polje.
- **Zipper:**
  - heroj koji stoji na Zipperu i radi pomak po poljima kreće sa svog polja, ne iz drugog Zippera (kuglica bačena ili udarena s tog polja izađe iz drugog);
  - nišan (praćka i botov pregled) crta bacanje s polja na kojem kuglica stoji, i kad je to Zipper;
  - grid knockback (bez fizike) stane prije Zippera ako na drugom kraju netko stoji;
- **Pola brzine:** kuglica ide upola sporije i upola sporije koči, pa prijeđe pola puta u otprilike isto vrijeme.
- **Otkrivanje nišana:** igrač koji vidi nišani zadnji; njegov timer ne teče dok čeka protivnika.
- **Kick:**
  - (odlučeno 30. 11.: kick vrijedi samo za kuglicu koju je igrač bacio, ne za knockback.)

Nijedna karta ovo još ne zove: fx riječi dolaze s fx-om JO1 karata.
