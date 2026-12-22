# BMS Monitoring: driver de monitorizare experimental

## Utilizare

Bateria se selectează din lista Bluetooth sau prin MAC/QR, la fel ca JBD. Driverul verifică serviciile descoperite, apoi cere date de monitorizare. Nu identifică producătorul după prefixul numelui. Serviciul FFE0 singur nu dovedește compatibilitatea; este obligatoriu un răspuns de telemetrie valid.

În Config și Comenzi baterie este explicat modul de monitorizare. Redenumirea, chimia locală, istoricul, graficele, estimările de timp și alertele rămân disponibile. Scrierea MOS și a parametrilor JBD este blocată în controller și transport. Nu există comenzi de configurare pentru acest protocol.

Nu a fost disponibilă o baterie fizică pentru validare. Suportul poate necesita adaptări după primul raport real. Nu este declarată compatibilitatea tuturor bateriilor care au nume asemănătoare.

## Proveniență și limite

Interoperabilitatea a fost pregătită din APK-ul furnizat de utilizator:

- pachet `bluetooth.BMS`, versiunea 1.0, cod 1;
- SHA256 `ae0c0f0d8b8fdf8ccbcedd03ade8c80a07540d3a0d6450d21df65d5f899dff16`;
- serviciul BLE `FFE0`, caracteristica `FFE1` pentru scriere și notificări;
- cele două decodoare de monitorizare și cererile lor de citire;
- analiză limitată la transport și citirea telemetriei.

APK-ul și codul dezasamblat nu sunt distribuite în depozit. Nu au fost implementate autentificări, parole ale BMS-ului, comenzi de scriere sau mecanisme de ocolire a protecțiilor.

## Format de citire

Cererile exacte de monitorizare sunt `7f1002061257` și `7f1002061059`. Prima variantă este încercată inițial; un răspuns cu comandă zero sau lipsa răspunsului permite o singură încercare a celeilalte. După o citire validă se păstrează varianta pentru acea conexiune. La timeout ulterior se închide legătura. Modurile de scriere GATT cu/fără răspuns sunt alese după proprietățile caracteristicii, cu reconectarea alternativă deja folosită de aplicație.

Răspunsurile sunt reasamblate indiferent de fragmentarea BLE. Prefixul de șase octeți al punții Bluetooth este omis din decodarea cadrului care începe cu `7f`. Lungimea cadrului este în octetul 3 și comanda în octetul 4. Verificarea aditivă pe 8 biți este dedusă din cele două cereri de citire; aplicarea aceleiași reguli răspunsurilor **rămâne de confirmat pe hardware**. Nu este o verificare criptografică. Cadrele care nu trec verificările nu produc valori și nu confirmă conectarea.

Offseturile de mai jos exclud prefixul punții:

| Câmp | Offset / reprezentare |
| --- | --- |
| Stări și protecții | 5, 6, 7: biți mapați din decodoarele de monitorizare |
| Curent | 9: int16 little endian, 0,1 A; sens normalizat din starea de încărcare/descărcare când este raportată |
| Număr celule | 11: 1–32 |
| Tensiuni celule | 12: uint16 little endian, mV |
| Tensiune baterie | Suma tensiunilor celulelor |
| Bloc temperaturi | După celule și `ceil(celule/8)` octeți intermediari |
| Temperatură baterie | Număr de senzori urmat de valori int8, °C |
| Varianta 0x12 | Include încă un grup distinct de temperaturi MOS |
| Cicluri și capacități | După temperaturi: uint16 LE cicluri, rămasă și nominală în 0,1 Ah |
| Stare MOS | După capacități: bit 6 încărcare, bit 7 descărcare |
| Procent | Calculat din valorile întregi ale capacității rămase / nominale, evitând erorile de rotunjire la pragul de alertă |

Nu se raportează un model sau firmware inventat. Balansarea și încălzirea sunt marcate indisponibile. Temperaturile MOS nu sunt amestecate cu senzorii bateriei. Codurile de temperatură neplauzibile sunt omise și produc o alarmă de senzor indisponibil, evitând interpretarea lor ca temperaturi reale pentru alerte.

Datele sunt normalizate în `BatterySample`, cu `sourceProtocol: bmsMonitoring`. Protecțiile cunoscute au semantica comună a aplicației, iar alarmele fără echivalent se păstrează în `additionalAlarms`. Salvările JBD anterioare se citesc în continuare. Serverul propriu are câmpuri opționale pentru metadatele noi; o instalare mai veche trebuie actualizată înainte de publicarea lor.

## Verificare și următoarea probă reală

Testele folosesc exclusiv cadre sintetice. Verifică unități, semn, temperaturi separate, protecții, invalidări, fragmentare în toate punctele, prefixe, cadre concatenate, resincronizare, negociere și timeout. Simulatorul canalului nativ verifică descoperirea GATT, notificările, conectarea prin controller, blocarea scrierilor, citirea de raport și regresia JBD cu verificarea MOS. Sunt verificate și sesiunile de monitorizare separate, interfața și persistența serverului.

Când există din nou o baterie din această generație, se verifică întâi numai citirea, în comparație cu BMS Monitoring. La eșec: Control → Rapoarte și date → raport BMS. Diagnosticul include serviciile, varianta, erorile și fragmentele recente pentru verificarea formatului, fără explorarea registrelor sau scrieri de configurare.
