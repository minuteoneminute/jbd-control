## UI/UX compact și unitar — 1.3.0

Panoul folosește un grafic mai scund și rezumate scurte în locul repetării tuturor măsurătorilor. Energia sesiunii, autonomia și măsurătorile secundare se extind la cerere. Ambele tipuri de dispozitive se deschid în aceeași structură și păstrează navigarea principală. Preferințele sunt împărțite în pagini scurte. Tipografia și cardurile sunt comune inclusiv pentru istoric, monitorizare, rapoarte, configurare și Service. Criteriile de compactare, accesibilitate și dovezile sunt documentate în [UI_UX.md](UI_UX.md).

## Bateria întâi, solarul opțional — 1.2.1

Ecranul de pornire deschide direct selectorul Bluetooth al bateriei. O baterie cu date are propriul `BatteryFlowDiagram`, fără panouri sau controlere fictive. Pagina este utilizabilă fără completarea vreunui pas solar; butonul „Adaugă MPPT” rămâne opțional. Meniul Dispozitive permite în continuare controlere independente. O simplă conexiune Bluetooth nu dovedește legătura fizică: desenul comun păstrează regulile existente de asociere, alegere a portului și validare a citirilor.

Sub grafic se află carduri distincte, apăsabile, pentru baterie și fiecare controler. Bateria afișează nivelul, tensiunea, puterea/curentul net, temperatura maximă a senzorilor disponibili și alertele; pagina sa păstrează toți senzorii și funcțiile existente. Controlerul afișează puterea din panouri, ieșirea selectată, curentul și temperatura raportată; pagina de detalii include tensiunile/curenții, temperaturile controlerului și bateriei, etapa de încărcare și energiile/canalele disponibile. Câmpurile neraportate rămân „—”. Un controler independent rămâne vizibil chiar dacă există și un sistem comun valid.

Graficul bateriei arată numai fluxul net, fără a atribui încărcarea unei surse necunoscute. Citirile vechi sunt marcate explicit și opresc animația; deconectarea unei surse invalidează graficul comun și readuce prezentarea separată. Temperatura din desen folosește maximul senzorilor bateriei, respectiv maximul temperaturilor controlerelor numai când toate îl raportează. Desenele au lățime limitată pe ecrane mari și respectă mișcarea redusă. Previzualizările `readability_battery_only_*`, `readability_unified_system_*` și `readability_system_details_*` sunt interfață Flutter reală cu date sintetice.

## Interfața unitară — 1.2.0

Produsul folosește un singur Scaffold principal și o singură navigare persistentă: Sistem, Dispozitive, Istoric, Setări. Modulul bateriei furnizează conținutul integrat în structură, fără propria bară de navigare sau propriul antet. Paginile de dispozitiv și acțiunile avansate păstrează controalele, verificările, serviciile, istoricul și exporturile existente. Modul de găzduire independent al modulului bateriei este folosit doar pentru verificări ale funcțiilor existente.

`EnergyFlowDiagram` desenează vectorial panourile, controlerul/controlerele, bateria și ramura consumatorilor. Intrarea panourilor este afișată doar dacă toate sursele asociate o raportează. Ieșirea controlerului folosește portul confirmat, iar bateria arată puterea netă și sensul încărcării/descărcării. Ramura consumatorilor rămâne neutră: diferența dintre ieșirea solară și curentul net al bateriei nu devine o măsurătoare a consumului total. Apăsarea pe echipamente deschide pagina dispozitivului. Animațiile respectă preferința de mișcare redusă și TickerMode când pagina nu este vizibilă; lipsa citirilor valide elimină graficul comun.

Tipografia Lato este înregistrată în aplicație, cu licența existentă; antetul comun este compact și temele folosesc aceeași paletă. Imaginile de verificare sunt generate din interfața reală Flutter cu date de test, în `app/build/verification/readability_unified_system_*.png`.

## Panoul clientului — 1.1.7

Ecranul principal folosește etichete simple pentru baterie și controler solar. Familiile Bluetooth, producătorii și modelul intern nu sunt afișate în fluxul uzual. Identificarea rămâne automată și detaliile tehnice sunt păstrate în diagnosticul exportabil. Modelele instalate anterior rămân salvate, inclusiv restricțiile ieșirii pentru consumatori.

Un sistem comun cere asocierea explicită cu bateria cablată fizic. Toate sursele asociate trebuie să fie reale, proaspete și la maximum 15 secunde de citirea bateriei, cu tensiuni compatibile. Pentru ieșirile duale este obligatoriu portul confirmat. Se însumează doar ieșirile selectate ale controlerelor distincte, iar curentul net al bateriei este afișat o singură dată. Lipsa unei surse valide dezactivează agregarea, fără totaluri parțiale prezentate ca întregul sistem.

Energia sesiunii este estimată prin integrarea puterii și curentului, separând partea pozitivă la trecerea din încărcare în descărcare. Bilanțul bateriei nu este atribuit exclusiv solarului. Duplicatele, deconectările și intervalele mai mari decât fereastra de citire plus toleranța programată nu produc energie suplimentară. La schimbarea bateriei/asocierii sau redeschiderea aplicației începe o estimare nouă; istoricul brut al fiecărui dispozitiv rămâne separat și persistent. Citirile indisponibile sunt afișate cu liniuță. SafeArea protejează panoul și paginile solare de bara de navigare Android.

# Ronic Smart Manager

Proiectul activ este `D:/Projects/Ronic Smart Control`. Baza este istoricul Git al aplicației din `xiaoxiang`; pachetul Android, semnarea, baza de date BMS și preferințele existente se păstrează pentru actualizare. Resursele RONIC sunt refolosite. APK-urile producătorilor și analiza lor rămân locale, excluse din Git.

## Cerințe și implementare

| Cerință | Implementare / verificare |
| --- | --- |
| Baterie fără MPPT | Pagina Baterie cu toate cele patru meniuri existente; testele de regresie ale acestei pagini folosesc explicit `initialBatteryPage` |
| MPPT fără baterie conectată la aplicație | Panoul poate salva, conecta și monitoriza MPPT fără sesiune BMS |
| Ambele surse | BMS și fiecare MPPT au conexiune, coadă de cereri și istoric propriu |
| Trei familii | SolarLifeBT/Lumiax, ChargerConnect/OLYS, ChargePro/Helios; profilurile GATT și cadrele sunt validate separat |
| Identificare | Numele și reclamele BLE sunt indicii; GATT + citirea validă confirmă familia. FF00 și FFE0 singure nu identifică un MPPT |
| Corelare | Asociere fizică confirmată de utilizator, fără demo, surse recente, diferență de timp maxim 15 s; tensiunile și curenții rămân etichetați cu sursa |
| Istoric | SQLite MPPT separat, până la 30 zile și 100.000 de citiri, CSV; curba PV nu completează golurile dintre conexiuni |
| Comenzi | SolarLife: ieșire consumatori DC, confirmare, ACK valid și recitirea stării. Alte comenzi/configurări MPPT necesită dovezi suplimentare |
| Parametri citiți | Pagină comună, la cerere, fără scrieri: SolarLife 0x9021..0x9029, ChargePro 0x0201..0x0211; OLYS indisponibil explicit |
| GitHub | Același depozit și același canal de actualizare; modificarea este pregătită pentru revizuire, fără schimbarea identității Android |

Compatibilitatea fizică a dispozitivelor utilizatorului nu este încă verificată. Numele aplicațiilor nu dovedesc că toate modelele sau firmware-urile folosesc exact același profil. Familiile și modelele cunoscute sunt documentate mai jos; este necesar un test real pentru fiecare familie.

## Analiza aplicațiilor și surselor

Analiză începută la 22 decembrie 2026. APK-uri disponibile: SolarLifeBT 1.1.7 (Google Play, extras de pe telefonul utilizatorului), ChargerConnect 1.6 și ChargePro 2.0 cu versiune internă 1.0.0 (arhive oficiale, mai vechi). Nu se afirmă că ultimele două reprezintă versiunile actuale Google Play. Inventarul local este în `aplicatii bt/download-manifest.json`, cu dimensiuni și SHA-256.

### SolarLifeBT

- Ecranele din aplicație și manual separă PV, Battery și Load, apoi istoricul și parametrii. Panoul comun păstrează această separare, dar identifică explicit valorile estimate de MPPT și cele BMS.
- GATT FF00 / notificări FF01 / scriere FF02, confirmate în APK. Cereri Modbus RTU; registrul 0x3030 începe blocul de telemetrie. Driverul solicită 41 registre, acoperite de o captură publică fizică.
- Testele au detectat un CRC nevalid în exemplul demonstrativ al APK-ului. Exemplul este păstrat ca dovadă negativă; driverul nu acceptă cadre cu CRC greșit. Protocolul oficial și capturile au prioritate față de șirurile demonstrative.
- Recenziile Google Play includ probleme de reconectare, diagrame/istoric și export. Sunt relatări individuale, nu defecte reproduse pe toate dispozitivele. Ronic folosește reconectare cu temporizare, indicarea citirilor vechi, unități explicite și export local.
- Surse: [Google Play](https://play.google.com/store/apps/details?id=com.ble.solarlife), [manual oficial Android](https://lumiax.com/kindeditor/attached/file/User%20Manuals/Accessories/Bluetooth%20App%20Instructions%20V1.1.1%20%28Android%29.pdf), [protocol oficial V4.3](https://www.lumiax.cn/kindeditor/attached/file/User%20Manuals/Accessories/Lumiax%20Modbus%20Communication%20Protocol%20%20V4.3.pdf), [captură și implementare comunitară](https://github.com/subDesTagesMitExtraKaese/solarlife-mppt-ble-client), [captură mai veche](https://github.com/majki09/lumiax_solar_bt).

### ChargerConnect

- Aplicația oficială identifică tipul controlerului, afișează măsurători, alarme și istoric. Există și dispozitive OLYS DC-DC/AC, deci un modul BT10 nu confirmă singur un MPPT.
- GATT 18F0 / notificări 2AF0 / scriere 2AF1. Identificare FF E1, telemetrie FF E2 cu lungime 40 octeți și sumă de control. Identificatorul de tip este validat înaintea citirilor MPPT.
- Cadrul demonstrativ oficial validează scalările; nu înlocuiește testul pe hardware.
- APK-ul 1.6 analizat folosește comenzi pentru identificare, telemetrie, menținerea conexiunii, istoric și ștergerea istoricului. Nu a fost identificată în această versiune o comandă de citire/scriere a parametrilor de încărcare; aceasta nu dovedește că toate versiunile sau firmware-urile au aceleași funcții. Nu sunt introduse comenzi de configurare prin presupunere.
- Tipul 7 este `TYPE_DUAL_BATTERY` în `MainActivity.receiveDataSuccess`. În `BaseDataBean.parseData`, ieșirea principală folosește octeții 2–5, iar cea secundară 6–9 (curent /10 A, tensiune /100 V); energia cumulată folosește 25–27 și 31–33, în Wh. Aceste contoare sunt energie încărcată la ieșiri, nu producție PV totală. Transportul transmite tipul validat către decodor. Pentru tipurile 1, 7 și 16, câmpurile LOAD ascunse și în aplicația originală nu sunt prezentate ca telemetrie aplicabilă; valorile brute rămân în diagnostic. Tipurile 5/17 sunt citite separat ca DC-DC, fără câmpuri PV/LOAD; tipurile 4 și 6 rămân neacceptate pentru telemetrie.
- Recenziile Google Play descriu blocaje și reconectări dificile, inclusiv resetarea adaptorului. Manualul BT10 precizează un singur telefon conectat simultan. Ronic oferă deconectare explicită, diagnostic și sesiuni separate.
- Surse: [Google Play](https://play.google.com/store/apps/details?id=com.olys.olysble), [pagina oficială și arhiva APK](https://www.olyssolar.com/product_Info-31-53.html), [manual BT10](https://device.report/m/0e50f0e308369ad2afdc6640a9785ee7a5bd1da8b4a36d9a8a10f6c15422e291).

### ChargePro 2.0

- Rularea APK-ului vechi în emulator a arătat un procent de 100% în lipsa conexiunii. Ronic afișează „—” pentru informații necomunicate și nu deduce SoC pentru acest profil. Această observație privește versiunea analizată, nu certifică comportamentul versiunilor mai noi.
- Materialele oficiale arată trei pagini: date actuale, istoric, parametri. Funcțiile includ tipul bateriei, praguri și moduri de consumatori, dar existența lor în interfața producătorului nu documentează automat comenzile BLE pentru fiecare model.
- Familia Helios/HQST folosește FFE0 / FFE1 și cereri Modbus 01 03. Blocul 0x0101 de 19 registre include telemetrie și contoare. Răspunsurile sunt fragmentate în mai multe notificări.
- Validarea are o captură publică HQST, cu valorile așteptate publicate independent. Nu se inventează SoC sau curent PV când nu sunt raportate.
- Surse: [Google Play](https://play.google.com/store/apps/details?id=com.paoding.heli_solar_app), [pagina producătorului cu capturi și APK](https://www.helios-ne.com/bluetooth-app.html), [capturi HQST](https://github.com/ddrown/ble-solar), [documentarea protocolului și verificare live HP-2430N](https://github.com/jbff/ha-chargepro/blob/main/PROTOCOL.md).

### Reddit și alte discuții

Au fost căutate separat cele trei denumiri pe Reddit. Nu s-au găsit rezultate relevante suficient de clare pentru a fundamenta implementarea; nu sunt atribuite Reddit concluzii inexistente. Sursele tehnice sunt documente de producător, observații din APK și capturi publice ale autorilor care au testat hardware. Discuțiile și recenziile sunt indicii de utilizare, nu probe de compatibilitate.

## Conectare și pierderea legăturii

Butonul de conectare a bateriei din panoul comun deschide direct selectorul existent Bluetooth/QR/MAC. Anularea păstrează panoul; o eroare de conectare este afișată și în sumarul bateriei. Pagina completă a bateriei rămâne accesibilă separat.

Dispariția unei legături BLE MPPT marchează imediat sursa ca deconectată și dezactivează comenzile/corelarea, fără a aștepta următoarea citire programată. Ultima măsurătoare se păstrează ca neactuală. Reconectarea așteaptă închiderea transportului vechi și respectă temporizarea de reluare; un interval de citire de 180 s nu amână o reluare deja programată.

## Modelele utilizatorului și identificarea automată

Verificare în catalogul Ronic Energy, 22 decembrie 2026:

| Model | Aplicație indicată | Dovadă și limită |
| --- | --- | --- |
| RONIC WIN2075-K | SolarLife BT | [Pagina produsului](https://www.ronicenergy.com/cumpara/controler-regulator-incarcare-solara-ronic-win2075-k-bluetooth-inclus-464) confirmă aplicația și Bluetooth integrat. |
| RONIC WIN40100-K | SolarLife BT | [Pagina produsului](https://www.ronicenergy.com/cumpara/controler-regulator-incarcare-solara-ronic-win40100-k-bluetooth-inclus-595) precizează că nu există ieșire LOAD. |
| RONIC WIN60100-K | SolarLife BT | [Pagina produsului](https://www.ronicenergy.com/cumpara/controler-regulator-incarcare-solara-ronic-win60100-k-bluetooth-inclus-596) precizează că nu există ieșire LOAD. |
| RONIC MS2420N | ChargePro 2.0 | [Pagina produsului](https://www.ronicenergy.com/cumpara/controler-incarcare-solara-mppt-ms2420n-bluetooth-inclus-100v-20a-12-411) confirmă aplicația; subtitlul specificațiilor menționează MS2440N, deși titlul și curentul sunt MS2420N/20 A. Nu se deduc limite de configurare din acel subtitlu. |
| RONIC MPPT5025A-DUO-BT și MPPT5030-DUO | ChargerConnect | [Pagina modulului BT-10](https://www.ronicenergy.com/cumpara/modul-conectare-bluetooth-bt-10-448) enumeră aceste regulatoare. Modelul exact deținut nu este încă confirmat. |

Linkul OLYS furnizat deschide în indexul de căutare categoria de controlere, cu mai multe modele, nu identifică un singur aparat. [Pagina BT-10](https://www.ronicenergy.com/cumpara/modul-conectare-bluetooth-bt-10-448) enumeră și B2B121230, B2B1260 și hibridul BS126030: aplicația ChargerConnect și adaptorul comun nu fac din toate dispozitivele MPPT-uri. Aceste tipuri necesită tratare separată; driverul validează tipul raportat, distinge canalele DC-DC documentate 5/17 și nu acceptă arbitrar orice încărcător ca MPPT. SRNE este exclus din extinderea curentă.

Aceste asocieri confirmă aplicația de referință, nu încă interoperabilitatea pe hardware cu Ronic. În special, un registru LOAD prezent în protocol nu dovedește existența bornelor fizice. În meniul MPPT, „Modelul de pe etichetă” permite alegerea manuală a variantei exacte din familia curentă; aceasta se păstrează la repornire, redenumire și asocierea bateriei. Nu se deduce modelul din simpla existență a unui profil Bluetooth. Modelele nespecificate rămân necunoscute, iar schimbarea familiei elimină un model incompatibil.

Pentru WIN40100-K și WIN60100-K, alegerea modelului ascunde măsurătorile și comenzile LOAD. Sesiunea refuză comenzile LOAD și în afara interfeței, chiar dacă telemetria include registrul comun. Datele brute rămân disponibile pentru diagnostic. Pentru celelalte modele nu se declară o capabilitate LOAD fără dovadă; confirmarea existentă cere verificarea bornelor fizice. Configurările specifice nu sunt considerate finalizate.

Selectorul MPPT pornește în modul automat. După conectare, identificarea cere un singur profil GATT cunoscut complet, cu serviciu și caracteristici de notificare/scriere în același serviciu. Numele anunțat rămâne un indiciu. Familia este salvată numai după o citire validă; profilurile necunoscute sau ambigue cer alegere manuală. Profilurile explicite salvate în versiunile precedente se păstrează. Eșecul salvării profilului este afișat separat și reîncercat, fără a pierde măsurătoarea curentă.

## Citirea parametrilor MPPT

Pagina „Parametri” este disponibilă din cardul fiecărui MPPT. Nu pornește cereri la deschidere și nu scrie valori; butonul de citire necesită o sesiune conectată, identificată și cu telemetrie recentă. Cererea folosește aceeași coadă ca telemetria și comenzile, fără intercalarea tranzacțiilor. Ultima citire validă și ora ei rămân vizibile după eșec sau deconectare; nu se declară actualizare automată a parametrilor.

- SolarLife: funcția Modbus 03, nouă registre de la 0x9021, conform protocolului oficial Lumiax V4.3, secțiunea 8 (paginile numerotate 22–23). Tipurile cunoscute sunt litiu, electrolit lichid, GEL și AGM. Pragurile pentru litiu și cele pentru plumb sunt afișate separat; tipul litiu nu este echivalat automat cu LiFePO₄. Pentru plumb, valorile rămân explicit referințe pentru 12 V. Când protecția este raportată ca nivel SoC 1–5, nu se inventează procent sau tensiune. Tipurile necunoscute nu primesc etichete de parametri specifice unei chimii.
- ChargePro: funcția 03, 17 registre de la 0x0201. Captura fizică publică HQST run3 group2 verifică 12 V nominal, trei praguri de 14,0 V, două reveniri de 12,6 V și protecție la 11,1 V. Rolul individual al celor trei praguri boost/egalizare rămâne dependent de firmware, precizat în pagină. Câmpurile cu semnificație/scalare neconfirmată rămân numai în registrele brute din diagnostic.
- OLYS: lipsesc încă dovezi suficiente pentru o cerere și o interpretare de parametri pe modelele utilizatorului. Interfața declară această citire indisponibilă; structura altor familii nu este reutilizată.

Lungimea așteptată, funcția, adresa și CRC-ul sunt specifice fiecărei tranzacții. Un răspuns Modbus de excepție valid este o tranzacție încheiată: eroarea rămâne pe pagina de parametri, iar monitorizarea poate continua. La timeout, cadru invalid sau pierderea legăturii, conexiunea incertă se închide înainte de reluare; datele anterioare se păstrează ca neactuale. O citire încheiată după oprirea/deconectarea sesiunii nu este publicată. Parametrii nu schimbă data telemetriei și nu introduc citiri fictive în istoric.

Testele includ captura HQST, un cadru SolarLife explicit sintetic construit din documentație, fragmentarea la fiecare octet, răspunsuri cu lungime/adresă/CRC greșite, coada sesiunii și paginile reale. O simulare a canalului nativ FlutterBluePlus exercită transportul BLE folosit în producție: descoperire GATT, telemetrie, excepție validă, parametri fragmentați și revenire la telemetrie. Aceste verificări nu înlocuiesc proba radio pe controlerele utilizatorului.

## Reguli de corelare

BMS raportează curentul net la baterie. MPPT raportează curentul de la controler la magistrala bateriei. Puterea PV este la intrarea controlerului și nu este adunată încă o dată cu ieșirea spre baterie. Procentul BMS are sursă distinctă de procentul estimat de MPPT. Nu se calculează SoC din tensiune.

Pentru OLYS cu profil dual, asocierea include explicit portul principal sau secundar. Comparația utilizează tensiunea și curentul acelui port, fără însumarea ieșirilor către baterii diferite. O asociere veche fără port rămâne salvată, dar bilanțul unui profil dual este oprit până la reconfirmare, chiar dacă ambele tensiuni sunt apropiate de BMS. Dacă portul ales nu mai este raportat, nu se folosește automat celălalt port. Pentru un profil cu o singură ieșire, asocierile vechi continuă să folosească portul principal. Istoricul JSON și CSV păstrează valorile secundare și contoarele de ieșire; absența unui câmp în citirile vechi rămâne absență, nu zero. Înregistrările OLYS din versiunile anterioare care conțin numai vechiul `solarTotalWh` nu sunt reinterpretate retroactiv ca energie PV confirmată.

Diferența ieșire MPPT minus putere netă BMS este etichetată bilanț orientativ al acelei surse: poate include consumatori, pierderi și alte surse. Nu este consumul total măsurat. Dacă tensiunile diferă cu peste max(0,5 V, 3%), bilanțul nu este afișat și se cere verificarea asocierii/cablării. Pentru mai multe MPPT-uri, fiecare comparație rămâne identificată separat.

## Verificare și lucrări rămase

- Teste pentru cadre de referință, fiecare punct de fragmentare, CRC/sumă de control, date corupte, semn/scalare, sesiuni independente, stocare, asociere și interfață pe telefon mic.
- Suita existentă de baterii este păstrată. Identitatea și schema bazei BMS nu sunt modificate.
- Verificat în emulator: instalare peste aplicația existentă, panou orizontal și vertical, pagina bateriei, revenire la panou și selector MPPT. Verificarea GitHub Actions pentru prima versiune a trecut. În curs: completarea comenzilor/configurării MPPT din dovezi și testele fizice. Monitorizarea MPPT este în prezent destinată aplicației active; modul de fundal existent pentru baterii rămâne disponibil.
- Pentru verificarea fizică rămân identificarea fiecărui aparat în scanare și comparația valorilor cu aplicația producătorului. Familiile WIN și MS2420N sunt documentate mai sus; varianta exactă OLYS trebuie confirmată. Confirmarea compatibilității nu poate fi dedusă numai din teste de protocol sau din emulator.

### Proba pe dispozitivele reale

La 22 decembrie 2026, utilizatorul a confirmat că nu are momentan niciun controler alimentat în raza telefonului. Starea probelor fizice rămâne **neefectuat**, pentru toate cele trei familii.

1. Notează modelul exact de pe etichetă și aplicația originală. În aplicația originală, notează ora și valorile PV, tensiune baterie, curent de încărcare, temperatură și alarme disponibile. Închide apoi conexiunea acelei aplicații, pentru a elibera Bluetooth.
2. Instalează APK-ul Ronic ca actualizare, fără dezinstalarea aplicației existente. În panoul Energie, adaugă numai MPPT-ul, folosind identificarea automată. Notează numele din scanare, familia identificată și eventualul mesaj de eroare. Alege modelul de pe etichetă din meniul MPPT dacă este în listă.
3. Compară unitățile, sensurile curenților și ordinul de mărime cu aplicația originală. Citirile succesive nu sunt simultane: curentul și puterea pot varia odată cu soarele și consumatorii. Notează timpul fiecărei citiri; o diferență între două momente nu dovedește singură o eroare de protocol. O informație neraportată trebuie să rămână „—”.
4. Verifică separat bateria fără MPPT și MPPT-ul fără sesiune BMS. Apoi conectează ambele surse și asociază numai bateria cablată fizic la acel controler. Bilanțul trebuie să apară numai cu citiri recente, la maximum 15 s distanță, și tensiuni compatibile. Pentru WIN40100-K / WIN60100-K alese explicit, nu trebuie să apară comandă sau măsurătoare LOAD.
5. Deconectează și reconectează din interfață, apoi verifică revenirea citirilor și istoricul. Opțional, oprirea Bluetooth din setările telefonului permite verificarea stării neactuale și a reconectării; nu este necesară modificarea cablurilor instalației.
6. Exportă diagnosticul MPPT din meniul său și istoricul CSV. Notează versiunea Ronic, modelul, firmware-ul dacă este raportat, aplicația originală, rezultatele și orele observațiilor. Nu se declară familia verificată fizic doar pentru că dispozitivul apare în scanare sau acceptă conexiunea.

Comenzile și configurările necesită probe distincte de citire. Un răspuns ACK nu confirmă schimbarea fizică; sunt necesare recitirea și observarea stării efective, pe un model care are funcția respectivă.

Nu se ocolește autentificarea dispozitivelor, nu se introduc credențiale ascunse și nu se folosesc comenzi ghicite. Implementarea Ronic este proprie; codul și grafica producătorilor nu sunt redistribuite.


### Controller scan presentation (1.7.1)

The controller picker groups connectable advertisements as possible controllers or other Bluetooth devices; it never labels every radio advertisement as a numbered controller. Known battery addresses are excluded before grouping. Previously validated, non-manual saved controllers and advertising hints qualify for the first group; shared FF00/FFE0 services alone remain ambiguous. The other group stays collapsed but can be opened to reach a controller with generic advertising. No advertisement confirms model, protocol or compatibility: the existing GATT and valid-telemetry checks still gate model selection. No automatic connection or probing of all nearby devices is introduced.

Scan entries use stable address suffixes (full addresses on a suffix collision), deduplicate by address using the newest observation, and keep an address-based order independent of signal changes. A short signal indicator helps selection. OEM/protocol names remain out of ordinary scan labels. Inactive scanner events and results timestamped before the current scan are ignored, including cached results from other scan flows. Failed, unconfirmed connection attempts do not count as known validated controllers.

## Reconectare rapidă a bateriei

Când bateria salvată este deconectată, prima pagină arată numele și butonul **Reconectează bateria**. Butonul, numele și desenul reutilizează MAC-ul și profilul salvat, fără scanare; **Vezi ultima citire și detaliile** deschide istoricul fără reconectare. O singură baterie salvată este selectată și fără cheia ultimei selecții. Operațiile în curs și sesiunile demo izolate blochează reconectarea reală. Desenul bateriei independente folosește aceeași carcasă ca sistemul/demo și valori native care se adaptează la text mărit; datele vechi rămân neutre și etichetate.
