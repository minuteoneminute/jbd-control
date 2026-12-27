# Ronic Smart Manager

Versiunea **1.7.12** simplifică lista pentru o singură baterie: căutarea apare de la două baterii, iar filtrul de locație apare numai dacă există grupuri diferite, inclusiv baterii fără locație. Căutarea și filtrul ascunse nu elimină bateria rămasă din listă. La text mărit, butoanele de adăugare se așază pe un rând fiecare, iar bara de navigare primește spațiu suplimentar.

Din notificare, **Vezi bateria** deschide ecranul complet al bateriei respective. Fără conexiune, sunt disponibile valorile salvate. Înlocuirea unei conexiuni active cere confirmare, iar navigarea continuă după conectarea reușită. Dacă există ecrane deschise, revenirea la baterie cere confirmarea închiderii lor și avertizează despre modificările nesalvate; renunțarea păstrează formularul. Protecția Service la schimbarea bateriei se păstrează.

Versiunea **1.7.11** deschide din notificare bateria și mesajul corespunzător, fără să schimbe automat conexiunea sau să închidă un formular nesalvat. În **Dispozitive → Detalii → Locație și preferată** poți organiza bateriile; lista permite căutare după nume, locație sau MAC și filtrare după locație. Preferata apare prima. Organizarea nu modifică BMS-ul.

**Setări → Asistență → Ajutor pentru conectare** explică pașii pentru Bluetooth, permisiuni, scanare și reîncercare. **Verificare în teren** păstrează o listă de probe confirmate de utilizator și observații automate separate, fără să trimită comenzi suplimentare bateriei. Raportul JSON se salvează și se exportă la cerere; sunt păstrate ultimele 20 de verificări și 100 de observații per verificare. Rezultatele rămân „În așteptare” până la confirmarea utilizatorului. Sunt necesare probe fizice lângă baterii pentru validarea QR-ului, reconectării, funcționării în fundal, notificărilor, încălzirii și modelelor vechi. Fișa Service PDF pentru client rămâne pentru o versiune viitoare.

Interfața **1.7.10** folosește reguli comune pentru toate ecranele: Lato, text obișnuit de 14 sp, explicații de minimum 12 sp, titluri de 16/20 sp și valori importante de 24/28 sp. Culorile semantice și componentele se adaptează ambelor teme; butoanele păstrează zone de atingere de minimum 48 dp. Mesajele descriu rezultatul și pasul următor, iar detaliile de diagnostic rămân separate. Instrucțiunile mai lungi sunt în Ajutor. Nu sunt schimbate protocoalele, pragurile sau protecțiile Service.

Organizare: **Configurare → Mod Service** grupează parametrii pe categorii și afișează reperul **Inițial**, din prima configurație salvată pe acest telefon pentru bateria respectivă. Reperul rămâne păstrat după modificări; revenirea individuală sau încărcarea întregii configurații pregătește formularul pentru revizuire, fără scriere automată. Parola, copiile înainte de scriere și verificarea prin recitire se păstrează. Editările sunt protejate la Înapoi și Recitire, iar confirmarea compară valorile actuale și noi. Citirea fără parolă este disponibilă separat. **Dispozitive** afișează toate bateriile salvate, cu conectare directă și MAC în Detalii. **Setări → Alerte baterie** folosește rânduri compacte cu bifă, prag și configurare la cerere. **Istoric → Rapoarte și export**, **Setări → Asistență** pentru diagnostic și teste; fișele Service sunt în configurarea bateriei.

Interfața 1.7.3: pagina Sistem folosește un card unic pentru baterie, cu conexiunea explicită și acțiune de deschidere/reconectare. Preferințele graficelor (baterie: interval și mărime; controler: interval) și secțiunile de informații deschise se păstrează local la repornire; poziția în pagină se păstrează la revenirea din detalii. Demo-ul are preferințe separate, temporare. Etichetele secundare din zonele revizuite au minimum 12 sp, iar valorile folosesc cifre aliniate și unități discrete.

**Energia ta, sub control.** Bateria și energia solară, într-o singură aplicație. Urmărește fluxurile de energie, starea bateriei și evoluția măsurătorilor, acasă, în autorulotă sau în sistemul tău independent.

La prima pornire, ghidul în șase pași te conduce spre aplicație sau demo. Îl poți relua din **Setări → ?** ori din **Despre aplicație → Descoperă aplicația**. Meniul **Setări → Demo** deschide un sistem simulat complet.

Integrare Android în română pentru baterii JBD/BMS Monitoring și controlere solare Bluetooth SolarLifeBT/Lumiax, ChargerConnect/OLYS și ChargePro/Helios.

Panoul **Energie** permite folosirea bateriei, a unuia sau mai multor MPPT-uri ori a ambelor. Pagina **Baterie** păstrează funcțiile existente. Dispozitivele sunt asociate explicit după cablarea fizică; sursele și citirile vechi sunt etichetate separat. Compatibilitatea cu MPPT-urile fizice ale utilizatorului este încă în verificare.

La **Dispozitive → Controler**, scanezi și conectezi echipamentul, apoi alegi modelul de pe etichetă din cele **12 modele cu Bluetooth** inclus sau opțional. Poți închide selecția și alege ulterior din opțiunile controlerului. Există și **Alt model / model personalizat** cu parametrii proprii și tip MPPT, DC-DC sau hibrid. Identificarea Bluetooth rămâne independentă de modelul ales; WIN40100-K și WIN60100-K rămân fără ieșire LOAD. Configurațiile vechi fără Bluetooth se păstrează la actualizare.

DC-DC și hibrid folosesc aceeași zonă, cu o etichetă discretă. Tipurile raportate prin Bluetooth sunt recunoscute acolo unde protocolul permite; un tip a cărui citire nu este suportată rămâne explicit indisponibil. Tipurile DC-DC documentate 5/17 au citire implementată fără comenzi de scriere; confirmarea cu aparatele fizice rămâne necesară. Alegerea unui model nu activează alte protocoale sau comenzi.

Când bateria primește mai mult curent decât ieșirile monitorizate și asociate, graficul poate adăuga **Altă sursă · aport suplimentar estimat**. Diferența trebuie să depășească o marjă de variație și să se mențină în citiri apropiate în timp. Se afișează amperi și wați estimați, fără a identifica automat un încărcător AC-DC și fără a inventa consumul sistemului. În demo, scenariul **Altă sursă** arată acest caz.

Atinge panourile din grafică sau intră în detaliile controlerului pentru a configura modelul panoului, puterea, Vmp, Imp, Voc, Isc și legarea serie/paralel. Puterea instalată (Wp) rămâne separată de producția măsurată. Demo-ul și exemplele din ghid sunt pe **12 V**, cu baterie LiFePO4 de **4 celule**. Catalogul poate fi explorat și din scenariile demo, fără acces Bluetooth sau modificarea datelor reale.

Butonul **Parametri** de pe cardul MPPT deschide citirea la cerere a setărilor documentate SolarLife și ChargePro. Valorile au data citirii și rămân separate de telemetria actualizată periodic. Pagina nu scrie setări; pentru OLYS citirea parametrilor este încă indisponibilă.

La un OLYS care raportează profilul cu două baterii, panoul afișează separat ieșirea principală și secundară. În **Asociază cu bateria**, alegi bateria și portul cablate fizic între ele; bilanțul folosește exclusiv portul ales. O asociere veche cu un controler dual cere reconfirmarea portului. Energia cumulată la cele două ieșiri este păstrată separat de producția PV, inclusiv în exportul CSV.

Arhitectura, analiza aplicațiilor, sursele și lucrările rămase sunt în [documentația Ronic Smart Manager](docs/SMART_MANAGER.md).

Numele aplicației și cel de pe telefon este **Ronic Smart Manager**. Sigla RONIC este afișată în antetul tuturor paginilor și al meniurilor de baterii și copii de siguranță. Pictograma Android folosește fișierul [`favicon.png`](favicon.png) furnizat, inclusiv în format adaptiv pentru telefoanele moderne. Sigla din antet provine de pe [ronicenergy.com](https://www.ronicenergy.com/).

Interfața folosește verdele și portocaliul din favicon pentru butoane, navigare, grafice și indicatori. În **Control → Setări aplicație → Temă** poți alege **Întunecat**, **Luminos** sau **Automat · după telefon**. Alegerea se salvează local și nu schimbă bateria sau meniul deschis. Textul urmărește setarea telefonului, iar comenzile au zone de atingere de cel puțin 48 dp.

Pagina bateriei are un sumar compact cu procentul și capacitatea, **Temperatura Baterie lângă procent** și stările MOS **Încărcare / Descărcare** imediat sub bara de nivel. Temperatura folosește cel mai cald senzor raportat de BMS, precizat în explicația indicatorului. MOS-urile apar cu bifă verde și „Permisă” când sunt active, respectiv simbol de oprire roșu și „Oprită” când sunt dezactivate. Acestea arată permisiunea raportată de BMS, independent de curentul care circulă efectiv; sunt indicatori, iar comenzile rămân în Control. Dacă lipsesc senzorii, temperatura este „— °C”. Temperatura și stările neactualizate sunt gri și marcate ca ultime citiri. Cardul mare de temperatură și afișarea separată a MOS-urilor au fost eliminate; tensiunea ocupă un rând mic, iar protecțiile rămân vizibile mai jos.

Antetul afișează starea conexiunii pe un singur rând, fără contorul „actualizat acum… secunde” și fără spațiul rezervat celui de-al doilea rând. Actualizările păstrează poziția de derulare, iar intervalul de citire se păstrează.

În **Config → Încălzire baterie** alegi **Automat / Cu încălzire / Fără încălzire**, separat pentru fiecare MAC. Setarea este locală telefonului și nu modifică BMS-ul. **Fără încălzire** elimină complet indicatorul din sumar și Panou baterii, fără spațiu rezervat. **Automat**, implicit și pentru bateriile deja salvate, afișează indicatorul numai după prima activare raportată de BMS într-o citire recentă, conectată; ulterior păstrează confirmarea raportării și poate arăta și starea oprită. **Cu încălzire** afișează indicatorul imediat, cu **Stare indisponibilă** până la prima activare raportată. Un bit zero, temperatura sau numele modelului nu confirmă singure dotarea ori suportul raportării.

Indicatorul de încălzire este compact, în sumarul de sus și în cardurile Panou baterii: portocaliu când este activă, gri când este oprită ori starea nu este disponibilă; datele neactuale sunt marcate ca ultima citire. Se folosește **bitul 3 din FET status** al citirii standard `0x03`, documentat în [protocolul JBD V12, pagina 5](https://cdn-files.myshopline.com/file/store/1720492677212/JBD-Smart-BMS-RS485-RS232-UART-Protocl-New-pdf-WiFi.pdf#page=5). Acesta reprezintă starea declarată de BMS și nu măsoară curentul rezistenței. Nu se trimit comenzi de pornire/opriere a încălzirii și nu se schimbă ritmul citirilor. Diagnosticarea include alegerea locală, observarea raportării și indicatorul brut. Nu s-a confirmat încă funcționarea pe o baterie fizică cu încălzire activă.

**Curent încărcare / Putere încărcare** sunt verzi, iar **Curent descărcare / Putere descărcare** sunt roșii. Cele două măsurători sunt alăturate pe telefon, inclusiv cu text moderat mărit; la text foarte mare sau pe ecrane foarte înguste se așază vertical. Valorile sunt afișate ca mărimi pozitive, cu sensul indicat explicit în etichetă. Curentul are două zecimale, iar puterea, calculată din tensiune × curent, una. În banda de repaus de ±0,1 A, etichetele și valorile sunt neutre. Estimările de timp sunt două rânduri compacte, păstrând ambele durate și motivele indisponibilității.

Bara de navigare este **Baterie · Celule · Config · Control**. În **Celule → Istoric** sunt disponibile graficele și jurnalul; Back revine întâi la celule. **Config** reunește parametrii bateriei, profilul chimic și accesul Service. **Control** are patru meniuri: Comenzi baterie, Monitorizare, Rapoarte și date, Setări aplicație. Pagina de pornire invită la conectarea bateriei RONIC ENERGY și adaptează afișarea pe ecrane mici pentru a păstra butonul de conectare vizibil.

În **Control → Setări aplicație → Interval de citire** sunt disponibile **10, 30, 60 și 180 s**. **10 s** este valoarea minimă și implicită. La actualizare, intervalele vechi sub 10 s devin 10 s; 10 și 30 s se păstrează. Citirile la conectare, la cererea utilizatorului și verificările comenzilor sunt imediate. Intervalul se aplică și bateriilor din panoul de monitorizare. Alertele de temperatură și procent pot observa schimbările abia la următoarea citire. Alerta de lipsă citiri așteaptă cel puțin intervalul programat plus o marjă, pentru a evita alarmele false la 60/180 s.

**Redenumește bateria** este disponibil într-un singur loc: la începutul paginii **Config**, pentru bateria selectată. Pentru altă baterie salvată o selectezi întâi din **Bateriile mele**, prin conectare sau **⋮ → Vezi istoricul local**. Denumirea este locală telefonului și se păstrează după repornire. Redenumirea nu cere parola Service, nu întrerupe conexiunea și se aplică bateriei alese la deschiderea dialogului, chiar dacă ulterior se schimbă bateria selectată. Numele gol este respins.

În **Control → Comenzi baterie**, eticheta indică acțiunea disponibilă: **Oprește încărcarea / Oprește descărcarea** când funcția este activă, respectiv **Pornește încărcarea / Pornește descărcarea** când este oprită. Starea vine din BMS și este recitită după confirmarea comenzii. Fără o citire recentă, comenzile sunt dezactivate.

La **Oprește descărcarea**, dacă ultima citire recentă arată curent de încărcare peste 0,1 A, apare mesajul: **„Oprirea descărcării nu este permisă în timp ce bateria se încarcă. Pentru a opri descărcarea, oprește mai întâi încărcarea.”** Comanda nu este trimisă și comutatoarele își păstrează starea. Încărcarea se oprește separat, prin comanda și confirmarea utilizatorului. La repaus, în banda de ±0,1 A, sau în descărcare nu apare avertizarea, chiar dacă MOS-ul de încărcare este activ. Condiția se verifică din nou la confirmare, folosind ultima citire disponibilă.

O confirmare pozitivă a comenzii MOS nu dovedește schimbarea stării fizice. Dacă recitirea diferă, mesajul precizează stările efective și curentul; bitul 12 este afișat ca **Blocare MOS prin software**, fără a deduce care MOS este oprit. Raportul include ultima cerere, acceptarea și recitirea, separat de confirmarea stării. Aplicația trimite o singură comandă E1 și nu oprește automat celălalt MOS pentru a obține rezultatul.

Aplicația păstrează identificatorul și cheia de semnare JBD Control, deci actualizarea se instalează peste versiunile existente și păstrează datele și parola Service.

## Test conectare baterie

Din **Control → Test conectare baterie** poți testa și o baterie care nu s-a conectat încă în aplicație. Alege bateria prin Bluetooth, QR sau MAC, apoi apasă **Pornește testul**, cu bateria în apropiere și aplicația producătorului deconectată. Testul închide conexiunea principală existentă; celelalte baterii din Panou pot continua monitorizarea.

Aplicația descoperă profilurile Bluetooth cunoscute și încearcă citirile JBD și BMS Monitoring `0x10`/`0x12`, numai pe serviciile și în modurile GATT oferite de dispozitiv. Descoperirea inițială poate fi reluată o dată după eșec. Urmează cel mult 12 încercări de citire, în două runde; un buget de două minute verificat între încercări limitează reluările, iar operația Bluetooth începută are propriul timeout. Prima telemetrie validă oprește căutarea. Nu se ghicesc UUID-uri, nu se scanează registre necunoscute și nu se testează autentificarea, scrierile sau comenzile MOS.

Rezultatul arată tensiunea, curentul, procentul, capacitățile, ciclurile, celulele, temperaturile și stările raportate. Pentru JBD, opțiunea **Citește și configurația, dacă este acceptată** solicită blocul V12 cunoscut de 32 de registre și afișează cele 21 de valori pe care aplicația le poate decoda. Modelul și informațiile standard ale modulului Bluetooth sunt incluse dacă sunt raportate. Identitatea modulului Bluetooth nu confirmă singură modelul plăcii BMS. Un eșec al configurației nu șterge telemetria validată și nu confirmă dacă parametrii pot fi modificați.

**Exportă raportul testului** creează un JSON cu rezultatele, serviciile, proprietățile GATT, variantele încercate, erorile și fragmentele brute de răspuns, limitate ca dimensiune. Îl poți atașa în conversație, inclusiv dacă testul nu a reușit. Raportul include numele și MAC-ul bateriei; nu este trimis automat unui server. Ultimele 20 de rapoarte sunt păstrate local, separat de istoricul bateriei, și pot fi redeschise fără Bluetooth. Oprirea, Back sau trecerea în fundal păstrează raportul parțial; un test întrerupt prin oprirea procesului este recunoscut la redeschidere.

După succes, **Conectează cu setările găsite** pornește conectarea normală folosind profilul validat. Numai după confirmarea unei noi citiri normale profilul este salvat pentru acel MAC și reutilizat la conectările ulterioare și în Panoul baterii. În timpul testului, aplicația rezervă bateria astfel încât monitorizarea să nu deschidă aceeași conexiune în paralel. Suportul pentru hardware necunoscut rămâne de confirmat cu raportul obținut pe bateria reală.

### Diagnostic complet pentru o singură vizită

Bifează **Diagnostic complet** înainte de **Pornește testul**. Modul rapid rămâne disponibil. Diagnosticul durează orientativ 3–6 minute și continuă după prima citire validă: verifică celelalte variante cunoscute oferite de GATT, păstrează primul profil validat și încearcă reconectarea cu el. După reconectare face 12 citiri repetate, la minimum 10 secunde între ele; după o eroare închide legătura și reîncearcă pe una nouă. Bugetul de două minute și limita de 12 încercări se aplică descoperirii variantelor, separat de seria de observații; variantele rămase neîncercate sunt marcate explicit. O citire inițială reușită nu confirmă stabilitatea sau reconectarea: rezultatele acestora sunt afișate separat.

Raportul unic include fiecare probă validată, fragmentele brute, latența, erorile, reconectările, intervalele de tensiune pe fiecare celulă, temperaturile, alarmele și stările MOS observate. Numără separat repausul, încărcarea și descărcarea, după curentul raportat; sensul nu este verificat cu un aparat extern. Regimurile neobservate rămân explicit neconfirmate. Păstrează aplicația deschisă; ecranul Android rămâne aprins pe durata testului și revine la comportamentul normal la final. Opțional, folosește încărcătorul și consumatorul obișnuit în timpul seriei repetate, dacă sunt disponibile; aplicația nu comută MOS-uri și nu schimbă parametri.

Dacă alegi bateria dintr-o scanare nouă, se păstrează publicitatea Bluetooth: nume, moment, RSSI, UUID-uri, date fabricant și service data. Alegerea din lista salvată sau introducerea MAC-ului poate să nu includă publicitatea; raportul și interfața arată lipsa acesteia. Diagnosticul citește și RSSI, MTU și câmpul standard 180F/2A19, dacă este expus și lizibil. Nivelul de la această interfață este păstrat separat și nu înlocuiește SOC-ul din protocolul BMS; nu se atribuie automat identitatea plăcii din identificatorii radio. Referință: [Bluetooth Battery Service](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/BAS_v1.1/out/en/index-en.html).

Salvarea este progresivă în același JSON (`mode`, `protocolCoverage`, `reconnections`, `observations`, `observationSummary`). Chiar dacă Bluetooth cade, oprești testul ori revii la pagina precedentă, poți exporta ce s-a citit. Modelul sau firmware-ul exact nu pot fi garantate dacă nu sunt expuse de dispozitiv. Un test complet reduce investigațiile separate, dar nu garantează că orice funcție necunoscută va putea fi integrată fără verificări suplimentare pe baterie.

### Identificare BMS și funcții în scanare

Testul afișează întotdeauna **Model BMS** și **Firmware BMS**, cu valoarea citită ori cu starea **Neraportat** și sursa verificată. Pentru JBD folosește modelul din `0x05` și firmware-ul din `0x03`. Nu deduce modelul plăcii din numele bateriei sau din varianta protocolului. Lista **Funcții și opțiuni** separă citirile confirmate, funcțiile neconfirmate și comenzile netestate; disponibilitatea unei funcții în aplicație este separată de dotarea reală a bateriei. Stările MOS nu confirmă posibilitatea comutării lor, iar un indicator de încălzire oprit nu confirmă existența încălzirii.

Identificarea Bluetooth citește un catalog fix de câmpuri standard, dacă sunt expuse și lizibile: nume, model, firmware, hardware, software, producător și PnP ID. Este păstrat separat rezultatul fiecărei citiri: câmp neexpus, citire indisponibilă, răspuns gol, format invalid, eroare sau valoare citită. PnP păstrează identificatorii vendor/produs/revizie; software-ul și revizia PnP nu sunt reinterpretate ca firmware. Nu se citesc serii, atribute necunoscute sau registre prin încercări exhaustive. Referințe: [Device Information Service](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/DIS_v1.2/out/en/index-en.html), [UUID-uri Bluetooth SIG](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/Assigned_Numbers/out/en/index-en.html).

Datele GATT pot aparține modulului radio și nu sunt atribuite automat plăcii BMS. Identificarea exactă depinde de identificatorii furnizați de dispozitiv și de existența unei comenzi de citire documentate pentru acel BMS. Pentru profilul BMS Monitoring cunoscut, telemetria `0x10`/`0x12` nu are câmpuri confirmate de model și firmware. Lipsa acestor câmpuri nu dovedește că BMS-ul nu ar avea o interfață proprie de identificare. Acea interfață rămâne de documentat.

JSON-ul include secțiunile `identification` și `detectedOptions`, cu surse și stări, inclusiv la eșec. Rapoartele vechi rămân lizibile și pot fi exportate cu un rezumat al dovezilor deja păstrate; câmpurile care nu au fost citite nu sunt declarate verificate. Pentru identificatorii suplimentari se rulează un test nou pe baterie.

## Baterii vechi cu BMS Monitoring

Versiunea 1.0.34 adaugă un driver **experimental de monitorizare** pentru profilul BLE FFE0/FFE1 din APK-ul BMS Monitoring furnizat. Nu este necesară alegerea manuală a protocolului: aplicația descoperă profilul, negociază cererile de citire 0x12/0x10 și confirmă conectarea numai după validarea datelor. Numele Bluetooth nu dovedește modelul BMS. Protocolul este integrat în ecranul Baterie, celule, grafice, istoric, estimări, alerte, raportul JSON/PDF și Panoul baterii.

Comenzile MOS și parametrii Service sunt blocate pentru această generație, inclusiv dacă modul Service este deblocat. Balansarea, încălzirea și firmware-ul nu sunt deduse din câmpuri neverificate. Temperaturile MOS sunt separate de temperaturile bateriei și nu intră în alerta de frig. Raportul de diagnostic păstrează varianta și ultimele fragmente de răspuns, inclusiv la eșecul conectării. Serverul propriu trebuie actualizat pentru noua metadată de protocol. Datele JBD vechi rămân compatibile.

**O citire reală în repaus a confirmat varianta `0x10` și reasamblarea răspunsului din două fragmente BLE.** Curentul nenul, alte funcții și varianta `0x12` rămân de verificat pe hardware. Testele automate folosesc mesaje sintetice și un simulator GATT; raportul privat nu este publicat. Detalii și limite: [protocolul BMS Monitoring](docs/BMS_MONITORING.md).

## Monitorizare și rapoarte

**Celule → Istoric** are șase grafice: tensiune, curent, putere, diferență între celule, procent baterie și temperatură maximă raportată de senzori. Axa verticală arată valori și unități. Atingerea sau glisarea selectează citirea reală cea mai apropiată; săgețile trec între citiri, cu valoare și dată/oră până la secundă. Nu se inventează valori între citiri. Lipsa unui senzor și pauzele de peste 210 s întrerup linia; limita permite citirea programată la 180 s plus 30 s de toleranță. Procentul folosește scara 0–100%; pentru istorice mari, desenarea păstrează extremele și întreruperile.

Celulele apar compact, cu minimul, maximul și balansarea etichetate; filtrele **Min / Max** și **Balansare** permit verificarea rapidă. Barele folosesc aceeași scară vizuală pentru toate celulele: 2,0–3,8 V pentru LiFePO₄, 2,5–4,3 V pentru Li-ion/NMC sau 0–5 V dacă profilul nu este ales. Aceasta nu reprezintă pragurile de protecție ale bateriei și nu schimbă parametrii BMS. Valorile în afara scării sunt afișate numeric și marcate.

**LiFePO₄ este profilul implicit** pentru bateriile noi și înregistrările fără un profil salvat. Poți alege și Li-ion/NMC sau Nespecificată din **Config → Chimia bateriei**. Profilurile deja salvate se păstrează la actualizare. Alegerea profilului în aplicație nu scrie parametri în BMS.

Antetul distinge conectarea, reconectarea și deconectarea prin stări scurte, fără vârsta ultimei citiri. Datele neactuale sunt marcate separat, fără contor. Același format este folosit în panoul cu mai multe baterii. Mesajele scurte au **Detalii** pentru diagnosticul tehnic. **Reîncearcă** reia numai citirea sau conexiunea, fără repetarea scrierilor.

Estimările de timp folosesc media ponderată în timp a curentului recent, pe maximum 60 s, independent pentru fiecare baterie. Fereastra se reinițializează la schimbarea sensului, repaus, deconectare sau pauze de citire; prima citire dă o estimare inițială. La citiri din 180 în 180 s se folosește curentul ultimei citiri, fără a declara o medie pe 60 s neobservate. Se afișează durata mediei și curentul folosit.

Pagina bateriei, panoul cu mai multe baterii și vizualizarea la distanță afișează separat **Încărcare la 100%** și **Descărcare la 0%**. Încărcarea este estimată din `(capacitate − Ah rămași) / curent pozitiv`, iar autonomia din `Ah rămași / |curent negativ|`. Ambele câmpuri sunt vizibile, iar valoarea este disponibilă în regimul corespunzător. La repaus (maximum 0,1 A în valoare absolută), cu date neactuale, capacitate inconsistentă sau o estimare de peste 999 h, aplicația afișează motivul indisponibilității. Sunt estimări la curent constant, nu un cronometru sau o predicție a protecțiilor: reducerea curentului la finalul încărcării și modificarea consumului schimbă timpul real.

Meniul **Control → Alerte** conține toate setările notificărilor pentru bateria selectată. **Control → Monitorizare** conține panoul cu mai multe baterii și configurarea monitorizării la distanță. **Control → Rapoarte și date** include PDF, diagnostic BMS, CSV, statistici și fișele de intervenție Service. Alertele au praguri proprii pentru fiecare baterie, separate de protecțiile hardware, și sunt oprite implicit. Pentru notificări cu ecranul închis activează și monitorizarea în fundal din **Control → Setări aplicație** și permite notificările Android.

În **Control → Alerte** activezi **Notificări pentru această baterie**. Pragul de **temperatură scăzută este implicit 5 °C**, modificabil între −40 și 50 °C; se verifică cel mai rece senzor valid raportat de BMS și se notifică strict sub prag, inclusiv în timpul încărcării sau repausului. **Procent minim la descărcare** este implicit **20%**, configurabil între 1 și 99%; notificarea apare la sau sub prag numai când curentul este negativ sub −0,1 A. Începerea încărcării închide alerta de procent.

Bifa **Baterie încărcată la 100%**, oprită implicit, adaugă o notificare când BMS-ul raportează exact 100% în încărcare sau repaus (curent de cel puțin −0,1 A, pentru banda de zgomot). Este suficient și curentul zero la terminarea încărcării; o primă citire la 100% în descărcare nu anunță încărcarea completă. Se folosește procentul BMS, fără oprirea încărcării sau modificarea protecțiilor. Notificarea se confirmă după 5 s de observații recente, apare o dată pe episod și nu se repetă la citiri identice sau fluctuații 99–100%. Se rearmează la cel mult 97%, cu același interval minim de 10 minute între notificările acestui tip. Dezactivarea bifei anulează numai notificarea de încărcare completă, inclusiv fără o citire recentă. Alegerea se salvează separat pentru fiecare baterie și se păstrează la repornire și actualizare.

Condiția trebuie să persiste 5 s în observații recente. Se trimite o notificare pe episod de monitorizare, cu minimum 10 minute între notificările aceluiași tip. Revenirea se confirmă la 2 °C peste pragul rece, respectiv 3 puncte peste pragul de procent. Lipsa senzorilor sau a citirilor recente întrerupe confirmarea unei alerte noi. Setările sunt salvate separat pentru fiecare baterie și sunt păstrate la repornire; pragurile vechi se păstrează la actualizare. Butonul de salvare a alertelor rămâne accesibil și cu tastatura deschisă. Alertele necesită monitorizare activă și notificări permise în Android; oprirea aplicației sau lipsa unei conexiuni nu permit măsurători noi de temperatură ori procent.

PDF-ul include identificarea bateriei, momentul ultimei citiri, starea, alarmele, celulele, temperaturile, ultimele 7 zile cu statistici și până la 10 fișe Service. Este generat local, inclusiv fonturile pentru diacritice. Fișa Service salvează motivul, valorile înainte/cerute/recitite și rezultatul operației; salvarea intenției este obligatorie înainte de scriere. Scrierile parțiale sunt marcate neconfirmate. Fișele și copiile configurației rămân la ștergerea istoricului de măsurători.

Statisticile estimează energia și sarcina din citiri consecutive la maximum 210 s distanță, cu separarea încărcării/descărcării și a zilelor calendaristice. Limita permite intervalul programat de 180 s. Se afișează timpul acoperit; pauzele mai lungi sunt excluse. Aceste estimări și capacitatea configurată în BMS nu reprezintă o măsurare a sănătății bateriei.

Panoul folosește sesiuni BLE separate, cu maximum 4 conexiuni inclusiv bateria deschisă pentru control. Istoricul și erorile sunt separate după MAC. Butonul compact **Deschide bateria** păstrează o zonă de atingere de minimum 48 dp, iar lista respectă zona de siguranță Android și permite derularea completă a butonului deasupra barei telefonului, inclusiv cu text mărit. Stabilitatea simultană necesită verificare pe bateriile și telefonul reale.

Monitorizarea la distanță este opțională și oprită implicit. Necesită un telefon Android gateway lângă baterii și un server propriu cu HTTPS. Pe telefonul de vizualizare sunt disponibile doar citiri. Serverul și instrucțiunile sunt în [`server/README.md`](server/README.md). În această etapă software-ul este verificat cu date simulate; serverul public și echipamentul utilizatorului nu sunt încă instalate/configurate.

Pachetul separat **Ronic-Monitor-Server-<versiune>.zip** se publică alături de APK în GitHub Releases. Poate fi păstrat pentru instalare ulterioară; cheile de acces se generează abia pe serverul ales.

## Raport BMS pentru analiză

Conectează bateria și deschide **Control → Rapoarte și date → Trimite raportul BMS**. Aplicația recitește starea, celulele și modelul, apoi deschide meniul Android de partajare pentru fișierul JSON. Salvează fișierul sau trimite-l printr-o aplicație aleasă, apoi atașează-l în conversația ChatGPT. Raportul JSON nu este trimis automat către un server sau către această conversație.

Raportul include numele și ID-ul Bluetooth, modelul și firmware-ul raportate, data fabricației, temperaturile, celulele, alarmele, serviciile GATT, ultimele răspunsuri pentru citirile folosite de aplicație și jurnalul recent. Nu include parole sau istoricul complet de măsurători. Revizia hardware rămâne necunoscută dacă nu este furnizată. Datele demo sunt marcate explicit.

Citirea celor 32 de parametri V12 este opțională și poate întrerupe conexiunea dacă BMS-ul nu răspunde. Raportul parțial poate fi trimis și în acest caz. Generarea raportului nu trimite comenzi de scriere și nu modifică protecțiile sau MOS-urile. Funcțiile citite și comenzile confirmate anterior prin recitire sunt raportate separat; o funcție netestată nu este declarată compatibilă.

**[Descarcă ultimul APK](https://github.com/minuteoneminute/jbd-control/releases/latest)**

## Conectare prin QR

Deschide **Bateriile mele → Scanează QR-ul bateriei**, permite camera și încadrează o singură etichetă. Aplicația extrage MAC-ul și se conectează când exact acea adresă este găsită prin Bluetooth. Nu alege dispozitivul cu semnalul cel mai puternic. Dacă bateria nu este găsită, poți reîncerca sau scana alt cod. Bateriile conectate cu succes rămân în lista locală, cu istoric separat.

Căutarea Bluetooth se pregătește în paralel cu încadrarea QR-ului, maximum 30 s. După citirea MAC-ului, aplicația folosește numai o detectare proaspătă a acelei adrese, din scanarea curentă și veche de cel mult 12 s. Dacă există deja potrivirea, nu mai pornește încă o scanare; altfel continuă căutarea în curs sau începe una filtrată de 12 s dacă pregătirea s-a terminat. Anularea camerei oprește pregătirea Bluetooth. Descoperirea serviciilor și validarea răspunsurilor JBD rămân necesare; durata efectivă depinde de telefon și BMS. Butoanele QR și Bluetooth au spațiu între ele și păstrează țintele de atingere de minimum 48 dp.

Pentru etichetele cu două coduri, scanează QR-ul **„Second step”**, aflat lângă MAC-ul tipărit; cel pentru descărcarea aplicației nu identifică bateria. Apropie telefonul până când QR-ul este mare și clar. **Mărire** și gestul cu două degete controlează zoomul camerei; butonul alăturat îl resetează. Lanterna și **Repornește camera** sunt în antet. Mesajele disting camera care caută un QR, un QR citit fără MAC și erorile camerei sau ale decodorului.

Scannerul afișează și citește întreaga imagine, fără decuparea nativă la rama verde; rama este un reper pentru poziționare. Solicită 1920×1080, cu adaptare la ce suportă camera. Verifică textul brut, textul afișat și octeții UTF-8. Dacă pe aceeași etichetă sunt mai multe QR-uri, cele fără MAC sunt ignorate, iar o singură adresă validă este acceptată. Două adrese diferite blochează selecția; nu se alege după poziție sau semnal Bluetooth. Sunt acceptate și MAC-uri cu spații, caractere Unicode de prezentare, terminatori de șir invizibili sau în format JSON string. Nu se ghicesc caractere. La un format nerecunoscut, **Conținut QR → Copiază** oferă textul citit și reprezentarea octeților pentru diagnostic local; camera se oprește cât timp sunt deschise aceste detalii. Introducerea manuală și detaliile rămân accesibile prin derulare, inclusiv cu tastatura deschisă.

Sunt acceptate MAC-uri cu două puncte, cratime sau 12 caractere hexazecimale, precum și adrese în text, URL sau JSON. Codurile ambigue sunt respinse; linkurile din QR nu sunt deschise. Există și introducere manuală a MAC-ului. Camera este folosită numai în scanner; recunoașterea QR se face local, cu modelul inclus în APK, fără încărcarea imaginilor. Conectarea prin MAC este destinată Android.

Monitorizare baterie și celule, temperaturi, alarme, grafice, istoric local, CSV, comenzi MOS și parametri V12. Comenzile sunt confirmate prin recitire. Compatibilitatea exactă depinde de firmware-ul BMS și trebuie verificată pe bateria reală.

## Mod Service și revenirea la configurație

În **Config → Mod Service** introduci parola pentru deblocare. Parola implicită este **`000000`**, exact șase zerouri. Nu există alegerea unei parole la prima pornire: aplicația pregătește parola implicită și rămâne blocată până când este introdusă corect. Citirea parametrilor rămâne disponibilă fără parolă; editarea, scrierea și restaurarea necesită deblocare. Parola poate fi schimbată numai folosind parola curentă, cu minimum 6 caractere pentru parola nouă. O parolă deja salvată în versiunile anterioare se păstrează la actualizare. Sesiunea expiră după 15 minute și se blochează când aplicația trece în fundal. Parola protejează operațiile din această aplicație și nu schimbă autentificarea Bluetooth a BMS-ului.

La prima citire V12 se salvează **configurația inițială** a bateriei pe telefon. Înainte de fiecare scriere se salvează încă o copie; sunt păstrate configurația inițială și ultimele 20 de copii pentru fiecare baterie. Dacă salvarea copiei eșuează, scrierea este oprită. Ștergerea istoricului de măsurători păstrează copiile configurației.

În **Config → Parametri și protecții V12 → Copii și restaurare** alegi copia, revizuiești diferențele și confirmi scrierea. Sunt restaurați parametrii editabili, cu verificarea bateriei, modelului, numărului de celule și unităților, apoi recitire. Prima configurație salvată nu este garantat configurația din fabrică. Poți exporta copiile în JSON pentru păstrare în afara telefonului; dezinstalarea sau ștergerea datelor aplicației elimină copiile locale și parola.

Butonul de revizuire rămâne fix deasupra barei Android. Butonul Back revine din paginile secundare și apoi prin meniurile vizitate, fără să închidă aplicația de pe pagina principală.

## Actualizări

Aplicația verifică automat GitHub Releases, cel mult o dată la 8 ore. Poți verifica manual în **Control → Setări aplicație → Verifică acum**. Actualizarea se descarcă prin HTTPS, se verifică dimensiunea și SHA-256, apoi Android verifică identificatorul, versiunea și semnătura APK-ului. Instalarea cere confirmarea standard Android. Nu există token GitHub în aplicație. Mecanismul de actualizare nu încarcă datele bateriei.

Versiunea inițială 1.0.0 nu avea mecanism de actualizare: instalează o singură dată APK-ul nou peste ea. Datele se păstrează, deoarece identificatorul și cheia de semnare sunt aceleași.

## Publicare automată

Orice push pe `main`, după verificări și teste, generează un APK semnat și o versiune GitHub Release. Dacă între timp ajunge un commit nou, compilarea veche nu se publică; următoarea rulare publică versiunea curentă din `main`. Workflow-ul atribuie `1.0.<numărul rulării>` și un cod de versiune crescător; numerele pot avea pauze. Release-ul se pregătește ca draft și se publică numai după încărcarea APK-ului și a manifestului `update.json`. O versiune deja publicată nu este înlocuită la rerularea aceluiași workflow.

Cheia și parolele de semnare sunt păstrate numai în GitHub Actions Secrets și în fișierele private locale. Nu sunt în istoricul Git. Pull request-urile rulează verificări fără acces la cheia de semnare.

## Probleme la conectare

Închide conexiunea din Xiaoxiang înainte de conectare. Aplicația nu solicită mărirea MTU și încearcă, la prima citire, cele două moduri de scriere GATT disponibile. Dacă BMS-ul nu răspunde, folosește **Detalii → Exportă diagnosticul** din mesajul de eroare. Raportul include serviciile, proprietățile caracteristicilor, cererile și numărul/tipul răspunsurilor; nu presupune automat că lipsa răspunsului înseamnă autentificare.

Nu este necesară desfacerea bateriei. Nu sunt implementate ocolirea autentificării, credențiale ascunse sau actualizări de firmware.

## Dezvoltare

Codul Flutter este în [`app`](app). Instrucțiunile de compilare și protocol sunt în [`app/README.md`](app/README.md). Toolchain: Flutter 3.24.4, Dart 3.5.4, JDK 17, Android SDK 35. Cheia originală este necesară pentru actualizări instalabile peste APK-urile existente.
