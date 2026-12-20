# Extinderea Ronic Battery Manager

Obiectiv autorizat: toate funcțiile propuse, mai puțin gruparea pe locații.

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
