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

Mehanike su ugrađene po odlukama od 30. 11. Navečer isti dan Marko je odlučio: swap kad jedan padne (drugi se vraća u svoje brojke), kuglica koja izađe iz Zippera progura onu koja tamo stoji, kick usporava cijeli stol i troši se samim držanjem, dva oblaka bole 2 + 2, Infected boli i u startnoj zoni, novi Arrow Core makne stari i padne na novo polje, ogledalo zaustavlja samo kuglicu u pokretu (pomak po poljima, teleport i Rewind prolaze), kuglica bačena s polja Zippera uvijek izađe iz drugog, pomak po poljima ide kroz Zipper, knockback koji završi u oblaku boli i kad heroj ostane na istom polju, zamka na specijalnom Coreu okine nakon što Core napravi svoje, vjetar i brdo guraju usporenu kuglicu kao i svaku, a kick se nakon 3 sekunde pusti kamo miš pokazuje; pomak po poljima heroja koji stoji na Zipperu kreće s njegova polja; sredina oblaka ne smije na polje s Coreom; Rewind na zazidano početno polje stavlja heroja na najbliže slobodno; kick vrijedi samo za bačenu kuglicu. Ostalo nije bilo dogovoreno, pa engine zasad radi ovako; precrtaj što ne valja.

- **Infected i pratilac:** heroj skriven u pratiocu ne prima štetu od infekcije.
- **Zipper:**
  - nišan (praćka i botov pregled) crta bacanje s polja na kojem kuglica stoji, i kad je to Zipper;
  - grid knockback (bez fizike) stane prije Zippera ako na drugom kraju netko stoji;
- **Pola brzine:** kuglica ide upola sporije i upola sporije koči, pa prijeđe pola puta u otprilike isto vrijeme.
- **Otkrivanje nišana:** igrač koji vidi nišani zadnji; njegov timer ne teče dok čeka protivnika.

Nijedna karta ovo još ne zove: fx riječi dolaze s fx-om JO1 karata.

## Team Bucciarati: fx karata, što je engine pretpostavio (2026-11-30, navečer)

fx riječi su ugrađene i prijedlozi upisani na nacrte (čekaju Confirm fx). Ovo nije bilo dogovoreno:

- **Restrained Rage (JO1-025) je Postroll karta, a Fugova sposobnost opali na početku Postrolla**, prije kruga karata. Karta zato dođe prekasno za taj turn. Riječ radi (štedi prijatelje), ali karta bi trebala biti Preroll, ili sposobnost mora opaliti nakon kruga karata.
- **YEE-HAW!:** inače gubitnikov igrač bira kojeg heroja pogodi jedan pobjednikov udarac. S kartom svaki gubitnik kojeg Mista doseže primi svoj udarac (svaki može dio platiti kartama, kao i inače).
- **WAAAAANNABEEEE!:** smjer se bira iz popisa (uobičajeni smjer ili jedan od šest: Right, Down-right, Down-left, Left, Up-left, Up-right, gledano s bliže strane stola). Strelice na stolu su posao za izgled.
- **Zipper Hideout:** heroj ne započinje bitku i ne ulazi ni u jednu, pa ga protivnik taj turn ne može napasti. Stage na kojem stoji i dalje je sporan ako na njemu stoji i protivnik.
- **"Can't Roll next turn":** vrijedi i ostatak ovog turna (nakon bitke više nema rolla, pa se ne vidi). Heroj kojem je to stavljeno, a ispadne u startnu zonu, idući turn se ne može aktivirati.
- **Soft Body:** gubitnikov igrač smije udarac staviti na heroja sa Soft Body, i tada udarac propadne. Šteta s karata u toj bitci (npr. Volare Via) mu isto ne radi ništa.
- **Imitation:** kopira sve što karta radi, i dio "If you win this Battle". Bez protivnikove Battle karte u toj bitci ne može se odigrati.
- **Moody Blues Replay:** uzima brojke kakve su u trenutku igranja; ako se onaj drugi heroj kasnije promijeni, Abbacchio ostaje na uzetima.
- **Reakcija na KO:** pita se samo ako igrač ima kartu koju može platiti; nudi se jedna po jedna. Death Mask ne spašava heroja. Borrowed Time se smije odigrati i izvan reakcije, kao obična evolucija (nema smisla, ali nije zabranjeno).
- **Borrowed Time:** dok traje, na Bucciaratija ne ide nijedna druga Evolution.
- **Sunlight:** bad effects su Infected, can't Roll, can't claim, can't put Energy, can't be in a Battle, Stun, "KO'd during the End Phase" i pola brzine, i to samo ako ih je stavio protivnik. Yellow bonus gleda heroja za kojeg je karta odigrana, a liječi onoga kojeg je očistila.
- **Combo (Team) sa statom:** stat dobiju svi tvoji heroji u toj bitci (kao Conquest of the Sea), ne samo dvojica koja su odigrala karte.
- **Pompeii:** u bitci ne rade sposobnosti heroja koji stoje na stageu (i njihovih evolucija); oprema i Assisti rade. Heroj iz iste bitke koji ne stoji na stageu ima svoju sposobnost.
- **Venice:** +1 Knockback kad gubitnik ili pobjednik koji ga udara stoji na stageu.
- **Naples:** bonus ima samo aktivirani heroj koji je odabrao Stay.
- **I'll Go Too!:** +1000 dobiju kad bitka počne, ako su oba u njoj.
- **Ladybug Brooch:** "ability heals 1 additional HP" vrijedi samo za liječenje Giornove vlastite karte (ili evolucije), ne za druge karte odigrane za njega.
- **I, Giorno Giovanna, Have a Dream:** "All friendly Heroes in Range" ne uključuje heroja za kojeg je karta odigrana (tako igra čita i ostale karte).
