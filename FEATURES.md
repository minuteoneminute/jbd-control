# Extinderea Ronic Battery Manager

Obiectiv autorizat: toate funcțiile propuse, mai puțin gruparea pe locații.

Reorganizare solicitată la 20.12.2026: mesaj de conectare RONIC ENERGY, Istoric în Celule, Config în bara de jos și meniuri Control separate pentru comenzi, monitorizare, rapoarte/date și setările aplicației. Config păstrează citirea fără parolă și deblocarea Service obligatorie pentru modificare/restaurare. Back revine din istoric la celule înainte de a părăsi secțiunea. Verificare: analiză statică fără erori și 69 de teste Flutter trecute, incluzând navigarea Back, cele patru meniuri Control, actualizarea comenzilor la deconectare, citirea fără PIN și blocarea/deblocarea câmpurilor parametrilor. Butonul de conectare este verificat deasupra barei de navigare pe ecran de 320×568.

Extindere solicitată la 20.12.2026: estimări separate pentru timpul de încărcare și descărcare, plus culorile RONIC în interiorul aplicației. Sunt afișate în pagina bateriei, panoul cu mai multe baterii și vizualizarea la distanță; estimările folosesc capacitatea Ah și curentul recent pentru regimul activ. Verdele `#3ca500` și portocaliul `#ed5d18` provin din favicon, cu accente luminoase pentru text pe fundal închis.

Verificare a acestei extinderi: analiza statică fără erori și 65 de teste Flutter trecute, incluzând calculele de timp, date neactuale/invalide, repaus, rotunjirea minutelor și afișarea la text mărit pe ecran de 320×568. Interfața de încărcare și descărcare a fost randată și verificată vizual; contrastul butoanelor și accentelor depășește 4,5:1 pe fundalurile folosite.

Clarificare din 20.12.2026: utilizatorul nu are încă echipament dedicat și a ales pregătirea serviciului pentru găzduire proprie, urmând să alegem ulterior unde îl instalăm. În această etapă livrăm pachetul de instalare; activarea pe un server public și verificarea pe echipamentele reale rămân pentru etapa următoare.

- [x] Software alerte Android locale: SOC, temperatură, diferență celule, pierderea conexiunii; praguri separate de protecțiile BMS.
- [x] Raport PDF RONIC offline, cu momentul ultimei citiri, alarme, celule, temperaturi, statistici și intervenții.
- [x] Fișă Service persistentă: motiv, înainte/cerut/recitit, rezultat, copie restaurată; salvare obligatorie înainte de scriere.
- [x] Statistici zilnice: Wh/Ah estimate, extreme, timp acoperit; fără interpolarea întreruperilor.
- [x] Software panou comparativ și monitorizare simultană cu sesiuni BLE separate și transferul conexiunii către control.
- [x] Software pentru monitorizare la distanță: gateway Android, API, configurație Docker/HTTPS și vizualizare Android.
- [x] Pachet de instalare separat pentru server, cu exemplu de domeniu, identificarea versiunii și publicare automată în Releases; fără chei sau baze de date incluse.

Verificări locale: 53 teste Flutter, inclusiv migrare SQLite v2→v3, alerte, energie, scrieri parțiale, separarea sesiunilor, transferul MAC-ului și testul complet cu server real pornit local; 5 teste API pentru roluri, date neactuale, limite și persistență. PDF de 5 pagini verificat prin parser și randare; paginile noi verificate la 320×568. Containerul API a fost compilat, pornit local fără privilegii root și verificat pentru publicare/citire și scriere SQLite. Compilarea Android semnată a reușit.

Pregătire pentru găzduire proprie, 20.12.2026: încă 3 teste pentru generatorul configurației și 3 pentru arhiva de instalare. Arhiva a fost dezarhivată și folosită pentru compilarea/pornirea containerului; rolurile și păstrarea instantaneului într-un volum SQLite după repornire au fost verificate. Generatorul funcționează și cu ieșire redirecționată pe Windows; configurațiile existente nu sunt suprascrise.

Etapa ulterioară, după alegerea echipamentului și a găzduirii:

- [ ] Verificarea notificărilor și a reconectării cu ecranul închis pe telefonul utilizatorului.
- [ ] Validarea conexiunilor simultane pe minimum două baterii reale, cu MAC-uri diferite.
- [ ] Alegerea/configurarea telefonului gateway și a serverului/domeniului utilizatorului.
- [ ] Instalarea publică HTTPS și verificarea monitorizării din altă rețea, inclusiv pierderea internetului/Bluetooth.

Pentru finalizare sunt necesare atât testele software, cât și verificarea conexiunilor simultane pe baterii reale și instalarea gateway-ului/serverului ales. Funcțiile de monitorizare la distanță nu vor trimite comenzi de scriere către BMS.
