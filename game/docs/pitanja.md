# Pitanja za Marka

Otvorena pitanja o pravilima i brojevima. Kad odgovoriš, stavka se briše, a odluka ide u GDD.
Pretpostavke koje je engine morao napraviti sam su u `rules.md`, odjeljak "Assumptions";
precrtaj što ne valja.

## Stage claim na energiju (varijanta na testu, 2026-11-02)

Ostale pretpostavke Marko je odlučio 2026-11-02 (u `rules.md`, odjeljak Energy claim variant). Otvoreno, za kasnije:

- **2v2:** vodi li energiju i suigračev heroj, i čini li suigračev heroj stage spornim. Engine zasad: samo vlastiti heroj, a sporan je stage tek s protivničkim timom. Marko (1. 12.): odlučujemo kad 2v2 dođe iz backloga.

Odgovori od 1. 12. (Team Bucciarati, WT 4) su u GDD-u i u igri.

## Novi coreovi (pravila u engineu od 25. 12. 2026, zadano od 27. 12., `core_rules = "spent"`)

Marko je 25. 12. odgovorio na sve osim zadnje stavke; odluke su u GDD-u 10a i u engineu.

**Potvrđeno 25. 12. (engine radi ovako):**

- Core ne padne na polje kugle ni na polje do nje (kod kugle od sedam polja dva polja od središta).
- Deaktiviran core čijeg heroja više nema na mapi igra baci kao potrošen, jer nema dometa u koji bi se vratio.
- Posebni padne na slobodno polje izvan stageova do 3 polja od sredine stola; dalje samo ako tamo nema mjesta.
- Golemu kuglu troši samo heroj koji taj turn baca; heroju koji je već WT 4 ne daje ništa.
- Udarni val i mina odboj bacaju i pratioce, svake karte. Ruka dira samo kugle na mapi, ne u startnoj zoni.
- Bez ručnog postavljanja igra sama postavi prve mine nasumce.

**Karte vezane uz coreove (26. 12.):** „Reveal a Core” gleda ispod svih coreova u dometu, vidi samo igrač koji ju je odigrao; Life Giver i mina se zbrajaju. Kartu koja diže broj coreova za ability i stage koji broji coreove Marko pregledava uz reviziju karata.

## Revizija karata (pravila u engineu od 27. 12. 2026)

Marko je 27. 12. odgovorio na sve; odluke su u GDD-u i u `rules.md`, "The card rework".

Sve je odgovoreno (zadnje: Life Giver na mealu koji kuhar posluži, 3 DMG dobije heroj koji primi meal; Marko 27. 12.).

## Bodovi (pravila u engineu od 28. 12. 2026, `win_rule = "points"`)

Sve je odgovoreno (zadnje: promašaj vrijedi samo za to bacanje, mina nakon bacanja je običan izbačaj, KO u End fazi vraća se u istoj End fazi; Marko 28. 12.). Odluke su u GDD-u i u `rules.md`, "Points".

## DQ3 (riječi u engineu od 29. 12. 2026)

- **Karta koja se „vraća u ruku kad bi otišla u graveyard” (`TO_HAND`):** vrijedi li i kad je igrač odbaci iz ruke (kao cijenu ili umjesto DMG-a)? Engine zasad: ne, vraća se samo karta koja je bila u igri. Inače bi se ista karta mogla odbacivati bez kraja.

## DQ4 (riječi u engineu od 29. 12. 2026)

Engine zasad radi kako piše; svaka stavka čeka „da” ili ispravak.

**Karte i borba**

- **„Next friendly Hero”:** drugi heroj istog igrača, ne onaj za kojeg je karta odigrana.
- **Bonus herojima koje „targeta” karta:** samo heroj kojeg igrač odabere kartom odigranom za tog heroja (i Equipment koji preda dalje), jednom po karti. Učinci na sve odjednom ne broje se.
- **„Undone” karta:** gleda se zadnja poništena karta tog igrača u toj borbi; heroj dobije dvostruko ono što je ona dala.
- **Heroj koji ne prima DMG do kraja faze:** ne može platiti ni trošak u DMG-u, pa mu je karta s takvim troškom besplatna. Treba li biti zabranjena?
- **Once Per Turn bez faze u tekstu** (makni Core, pa odigraj kartu): samo u Battle fazi.
- **Bonus po Coreovima protivnika:** broji se heroj u borbi koji ih ima najviše.
- **„Half HP”:** kod statusa nakon borbe gleda se HP nakon udaraca, kod bonusa prije udaraca.
- **Equipment iz graveyarda:** boja se ne gleda, prvi tag i limit da; računa se kao odigrana karta.
- **Traženje Evolutiona nakon KO-a:** vrijedi KO bilo kojeg protivničkog heroja taj turn, jednom.
- **Table combo** se broji i kao „activate a combo with X”.

**KO**

- **DMG koji plaća ruka:** i DMG kao trošak karte plaća se iz ruke, a igrač bira karte. Učinak koji izravno KO-a ne plaća se.
- **Karta koja spašava heroja** ne može se odigrati za samog heroja koji pada.
- **Heroj koji postane kopija** ostaje isti heroj u decku, ne dobiva Coreove, Equipment ni bonuse KO-anog heroja, a kopira samo jednom.

**Mapa**

- **Dva heroja u istom smjeru:** smjer bira igrač, idu polje po polje; tko dođe do zida, heroja ili ruba stane, nitko ne pada s mape.
- **„Empty space” za skrivenu stvar:** nema heroja, zida, Corea, stagea, pratioca ni vlastite skrivene stvari. Tuđa skrivena ne smeta, jer bi zabrana odala gdje je.
- **Skrivena oštrica** reže i vlastite i prijateljske kugle, i heroja kojeg karta stavi na nju. Ghost kugla je dira samo tamo gdje stane.
- **Skriveni znak:** heroj ide na njega umjesto bacanja samo ako je odabrao Roll, smije rollati, ništa ga ne drži i polje je slobodno.
- **Zidovi oko stagea:** polje na kojem već nešto stoji ne dobije zid.
- **Otključavanje stagea:** samo otkriven stage koji nitko nije claimao.
- **Mine i oprema koja ih gasi:** mine pod uzetim Coreom nestanu bez eksplozije.
- **„Up to n spaces away”:** mjeri se u trenutku udarca.
