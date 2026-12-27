# Ronic Smart Manager 1.8.0

- Profil Bestway în conectarea și reconectarea normală, cu identitate BMS citită live. Pentru unitatea și modelul verificate în AWT: tensiune calculată din celule, curent, putere, SOC din raportul capacităților BMS, capacități, patru celule, temperaturi baterie/MOS separate, cicluri și alarme disponibile.
- Comenzi separate pentru încărcare și descărcare, cu recitirea stării și verificarea că celălalt MOS nu s-a schimbat. Lipsa recitirii sau o stare diferită nu este succes. Comenzile rămân dezactivate până la o citire nouă după o confirmare lipsă.
- Redenumire în Configurare → Redenumește bateria → Nume Bluetooth. Numai protocolul legacy confirmat pe FFE2, maximum 12 caractere ASCII, nume memorat recitit, anunț nou și reconectare verificate. Comenzile moderne nu sunt încercate; redenumirile neconfirmate nu se repetă automat.
- Scrierile necesită MAC-ul autorizat, modelul live corect, patru celule și capabilități confirmate. Alte dispozitive FFE0/FFE1 și modul de diagnostic rămân fără scrieri. Nu sunt modificate protecțiile, calibrarea, capacitatea sau firmware-ul Bestway; încălzirea, Wi-Fi și balansarea nu sunt prezentate ca funcții confirmate.
- Capacitatea configurată BMS (~141,7 Ah) nu este înlocuită cu cei 200 Ah declarați de proprietar și nu este prezentată ca o măsurare reală. Istoricul/graficele se reutilizează; JSON/CSV/PDF păstrează datele și proveniența capacității. CSV exclusiv JBD păstrează formatul anterior.
- Protocolul este portat din implementarea AWT verificată. Testele integrării folosesc cadre capturate și simulatorul Flutter BLE, fără comenzi către bateria fizică. Verificarea noii versiuni Ronic pe telefon este încă necesară: [procedura Bestway](https://github.com/minuteoneminute/jbd-control/blob/main/docs/BESTWAY-TESTARE-TELEFON.md).

# Ronic Smart Manager 1.7.13

- Butonul „Am înțeles” / „Revino și reîncearcă” din Ajutor pentru conectare rămâne fix și complet vizibil deasupra barei telefonului. Instrucțiunile și setările se derulează separat, iar butoanele pentru setările Android au spațiu între ele.
- Scurtătură „Monitorizare în fundal” direct din Alerte, cu starea curentă. Deschide aceeași pagină ca Preferințe, pentru activarea sau oprirea monitorizării din sesiunea curentă. Nu conectează bateria și nu modifică parametrii BMS.
- Revenirea din monitorizare păstrează bifele și pragurile nesalvate din Alerte. O activare nereușită păstrează setarea oprită și explică problema.
- Verificări pentru bare de navigare și gesturi, text mărit, ambele teme, revenire și păstrarea formularului de alerte.

# Ronic Smart Manager 1.7.12

- Listă simplă pentru o singură baterie: căutarea și filtrul de locație sunt ascunse. Căutarea apare de la două baterii, iar filtrul numai dacă există locații diferite sau baterii fără locație. Un filtru ascuns nu poate ascunde bateria rămasă.
- „Vezi bateria” din alertă deschide ecranul complet al bateriei corespunzătoare, inclusiv cu valorile locale când bateria este deconectată. Schimbarea conexiunii cere confirmare și deschide pagina numai după conectarea reușită. Protocoalele salvate sunt păstrate.
- Deschiderea notificării păstrează ecranele și formularele existente. Butonul „Vezi bateria” cere confirmare înainte de a închide alte ecrane și avertizează despre modificările nesalvate; renunțarea păstrează formularul. Modul Service deblocat împiedică schimbarea bateriei din alertă.
- Dispunere adaptată textului mărit: butoanele de adăugare trec pe o singură coloană, bara de navigare are înălțime suficientă, iar confirmările pot fi derulate pe ecrane mici. Verificări în ambele teme, inclusiv la 200%.

# Ronic Smart Manager 1.7.11

- Atingerea unei notificări deschide bateria și mesajul exact, inclusiv la pornirea aplicației. Sunt afișate numai măsurătorile acelei baterii. Conexiunea curentă și formularele nesalvate sunt păstrate; schimbarea unei baterii conectate cere confirmare, iar modul Service deblocat împiedică schimbarea din alertă.
- Ajutor pentru conectare în Asistență, în lista de scanare și lângă erorile de conexiune: Bluetooth, permisiuni, apropierea telefonului, scanarea etichetei și reîncercare. Setările telefonului se deschid numai la apăsare; detaliile tehnice sunt disponibile separat.
- Bateriile salvate pot avea locație și o singură preferată. Dispozitive oferă căutare după nume, locație sau MAC, filtru de locație și preferata prima în listă. Organizarea se păstrează local, separat de parametrii BMS și de redenumire.
- Verificare în teren în Asistență: opt probe confirmate manual, măsurători și evenimente înregistrate separat, salvare locală, istoric și export JSON. Aplicația nu marchează automat probele fizice ca reușite; acestea se efectuează lângă bateriile reale. Fișa Service PDF pentru client rămâne pentru viitor.
- Verificări automate pentru notificări, formulare nesalvate, baterii eliminate, organizare, export și ecrane mici cu text mărit la 200%, în ambele teme.

# Ronic Smart Manager 1.7.10

- Aspect unitar în întreaga aplicație: font Lato, dimensiuni comune pentru titluri, texte și valori, butoane și câmpuri aliniate, margini și colțuri consecvente. Textele mici au minimum 12 sp, iar zonele de atingere păstrează minimum 48 dp.
- Culori adaptate temei luminoase și întunecate: încărcare verde, descărcare roșie, avertizări portocalii și stări inactive neutre. Diagrama sistemului folosește aceeași paletă. Câmpurile au contur clar la selectare și la erori.
- Mesaje simplificate, inclusiv „Aplică modificările”, „Parametrii bateriei”, raportul bateriei și monitorizarea la distanță. Erorile de actualizare și stocare au explicații scurte; detaliile originale rămân accesibile separat. Jurnalul afișează rezultate clare, iar datele tehnice sunt păstrate în rapoarte.
- Explicațiile statisticilor sunt disponibile în Ajutor, iar identificatorii și firmware-ul bateriilor monitorizate la distanță sunt în Detalii tehnice. Verificată afișarea pe ecrane mici, cu text mărit și în ambele teme.
- Protecția prin parola Service, validarea parametrilor, reperul inițial, copiile de siguranță și verificarea modificărilor sunt păstrate.

# Ronic Smart Manager 1.7.9

- Valorile primei configurații salvate pe telefon apar ca reper „Inițial” lângă fiecare parametru. Reperul este separat pe baterie și rămâne neschimbat după modificări, recitire sau restaurare; data este disponibilă în explicații. Sunt valori citite la acel moment, fără presupunerea că reprezintă setările din fabrică.
- Revenire individuală la valoarea inițială și buton „Încarcă valorile inițiale” pentru întregul formular. Încărcarea nu scrie în BMS: sunt necesare sesiunea Service, validarea, revizuirea și confirmarea. Copiile incompatibile cu bateria, modelul sau unitățile curente nu sunt folosite ca reper.
- Service organizat pe categorii, câmpuri modificate evidențiate, număr de modificări și comparație Actuală/Nouă la confirmare. Erorile de introducere deschid categoria și indică valoarea de corectat.
- Înapoi, Recitire, blocarea manuală și înlocuirea formularului cer confirmare când există editări nesalvate. Schimbarea bateriei sau configurației în timpul revizuirii oprește scrierea vechiului formular.
- Dispozitive afișează toate bateriile salvate, cu conectare/deschidere directă și identificatorul Bluetooth în Detalii. Alertele afișează compact bifa și pragul; configurarea unui prag se extinde la cerere, păstrând valorile și opțiunile fiecărei baterii.

# Ronic Smart Manager 1.7.8

- Modul Service afișează direct parametrii editabili ai bateriei după verificarea parolei și citirea configurației. Dispare pasul „Continuă” și revenirea la meniul anterior pentru acces la parametri.
- Salvarea și restaurarea rămân în același ecran, cu revizuirea diferențelor, motivul intervenției, copie înainte de scriere și confirmarea valorilor prin recitire. Copiile, blocarea sesiunii și schimbarea parolei sunt accesibile din Service.
- Pagina separată a parametrilor este pentru citire fără parolă și oferă acces direct la Service pentru modificări. Blocarea sesiunii ascunde formularul editabil; schimbarea bateriei dezactivează vechiul formular. Actualizările periodice nu întrerup editarea câmpurilor.

# Ronic Smart Manager 1.7.7

- Eliminat butonul „+” redundant din bara de sus a paginii Sistem. Conectarea bateriei și adăugarea controlerelor rămân disponibile prin butoanele din pagină și din Dispozitive.

# Ronic Smart Manager 1.7.6

- Bifă separată pentru fiecare notificare: încărcare la 100%, procent scăzut în descărcare, temperatură scăzută, temperatură ridicată, diferență între celule și lipsă citiri. Comutatorul general permite oprirea tuturor notificărilor bateriei.
- Pragurile rămân salvate când o alertă este debifată; câmpul ei devine inactiv. Un prag nevalid al unei alerte debifate nu blochează salvarea, fiind păstrată ultima valoare validă. Opțiunile sunt independente și separate pentru fiecare baterie.
- Debifarea anulează notificarea activă a acelui tip și oprește declanșările ulterioare, fără a afecta alertele rămase bifate. Se păstrează confirmarea modificărilor nesalvate, temporizările și protecția împotriva notificărilor repetate.
- Setările din versiunile anterioare sunt păstrate la actualizare. Bifele controlează notificările aplicației și nu modifică protecțiile hardware ale BMS-ului.

# Ronic Smart Manager 1.7.5

- Buton „Testează notificarea” în Alerte, cu verificarea permisiunii Android și acces direct la setările aplicației sau ale categoriei „Alerte baterii”. Starea se recitește la revenirea în aplicație. Testul este marcat explicit și nu modifică pragurile, istoricul sau episoadele alertelor reale; în demo nu trimite notificări pe telefon.
- Modificările nesalvate ale alertelor sunt protejate la Înapoi: Salvează, Renunță sau Continuă editarea. Erorile de validare și salvare rămân vizibile lângă buton; schimbarea bateriei nu redirecționează salvarea către alt dispozitiv.
- Acțiunile indisponibile explică motivul: lipsă conexiune sau citire recentă, operație în curs, limitări BMS, lipsa datelor pentru PDF și setări de controler indisponibile. Citirea fără parolă și protecția Service pentru scriere/restaurare se păstrează.
- Panou baterii compact: nume, procent, conexiune și deschidere pentru control; MAC, model, măsurători și estimări în Detalii. Comparația se deschide la cerere. Erorile sunt prezentate într-o singură zonă, cu limbaj clar și diagnostic separat.
- Pagini fără date mai clare pentru Dispozitive și Istoric. Graficele fără citiri în interval oferă „Schimbă perioada”; eșecurile de încărcare oferă reîncercare, iar istoricul gol explică înregistrarea. Exportul controlerului este dezactivat dacă nu există date.
- Verificări pentru navigare, salvare separată pe baterie, permisiuni de notificare, izolare demo, recuperarea istoricului și ecrane mici cu text mărit, în ambele teme.

# Ronic Smart Manager 1.7.4

- Organizare clară: rapoarte PDF, CSV și statistici în Istoric; diagnostic și test de conectare în Setări → Asistență. Fișele Service sunt lângă configurarea bateriei. Scurtăturile de conectare și navigarea Înapoi se păstrează.
- Fundaluri neutre, liste grupate, iconițe și ferestre unitare. Verdele și roșul rămân pentru sensul fluxului și stările relevante; sigla RONIC apare și în antetul paginilor secundare.
- Identificarea bateriei, modelul, firmware-ul, protocolul și MAC-ul sunt în Detalii tehnice, accesibile fără parolă. Explicațiile despre scara celulelor, istoricul local și estimările de timp se deschid la cerere.
- Limbaj clar pentru utilizator: permisiunea de încărcare/descărcare este distinctă de fluxul efectiv; confirmările și validările nu mai afișează prefixele excepțiilor Dart.
- O singură zonă pentru erori și alerte pe ecranele principale. Aceeași eroare nu mai este repetată în mesaje temporare și carduri; detaliile brute se deschid separat. Reîncercarea unei citiri nu repetă comenzile de scriere.
- Alertele afișate folosesc episoadele confirmate și revenirea la normal din motorul existent de notificări. Pragurile, notificarea la 100%, protecția Service și copiile parametrilor se păstrează.
- Verificări pentru navigare, comenzi respinse, lipsa duplicatelor, accesul la informații fără parolă, ecrane mici și text la 200%, în ambele teme.

# Ronic Smart Manager 1.7.3

- Un singur card pentru bateria de pe pagina Sistem: nume, conexiune, desen 3D și valori, urmate de acțiunea principală. Reconectarea prin nume, desen sau buton și accesul separat la ultima citire se păstrează.
- Stări de conexiune vizibile în text pentru baterie și controlere. Citirea neactuală nu este confundată cu pierderea conexiunii; acțiunea principală rămâne în aceeași poziție când se schimbă starea.
- Etichete secundare de minimum 12 sp în zonele revizuite, cifre cu lățime constantă și unități mai discrete. Aceeași prezentare a valorilor pentru baterie și controler; verificări pentru contrast și zone de atingere.
- Intervalul și mărimea aleasă în graficul bateriei, intervalul graficului controlerului și secțiunile de informații deschise se salvează local și se restaurează la repornire. Preferințele din demo sunt izolate și nu se salvează peste cele reale.
- Intervalele controlerului: 1 oră, 24 ore, 7 zile și 30 zile. Alegerea filtrează numai citirile disponibile, fără completarea golurilor. Poziția în pagină se păstrează la revenirea din detalii.
- Verificată pe ecrane mici, în mod luminos/întunecat și cu text mărit la 200%, cu teste de persistență, navigare și Bluetooth simulat.

# Ronic Smart Manager 1.7.2

- Reconectare directă pe prima pagină: buton vizibil pentru bateria deconectată. Apăsarea pe numele sau desenul bateriei pornește aceeași reconectare, folosind MAC-ul și profilul Bluetooth salvat, fără o scanare nouă.
- Ultima citire și detaliile rămân accesibile separat. Butonul este blocat cât timp există o conectare, o operație sau un test în curs.
- Dacă există o singură baterie salvată, este selectată și la redeschiderea aplicației, inclusiv fără o preferință de ultimă selecție.
- Desen 3D mai mare și proporționat pentru o singură baterie, folosind aceeași carcasă ca în demo. Valori native, adaptabile la text mărit, lângă baterie; starea deconectată folosește culori neutre și ultima citire este etichetată.
- Publicarea automată preia numele versiunii din proiect și păstrează codul Android în creștere. Funcțiile Smart Manager din versiunea 1.7.1 sunt incluse.

Verificată prin teste automate, Bluetooth simulat și capturi ale interfeței. Reconectarea pe bateria fizică rămâne de confirmat.

# Ronic Smart Manager 1.7.1

- Scannerul nu mai etichetează toate dispozitivele Bluetooth drept „Controler 1, 2, 3…”.
- Controlerele posibile apar separat de celelalte dispozitive, care sunt grupate într-o listă suplimentară închisă implicit. Bateriile deja cunoscute și reclamele neconectabile sunt excluse.
- Identificatori distincți și ordine stabilă, fără renumerotare la actualizarea rezultatelor. Semnalul este indicat discret; numele producătorilor nu sunt afișate în lista obișnuită.
- Reclamele sunt indicii; profilul și citirea validă confirmă în continuare compatibilitatea înainte de alegerea modelului. Dispozitivele cu reclame generice rămân accesibile în lista suplimentară.
- Rezultatele vechi ale altor scanări nu sunt preluate automat. Datele existente se păstrează la actualizare.
- O încercare nereușită asupra unui dispozitiv nou nu mai lasă un controler neconfirmat în lista salvată. Dispozitivele existente sunt păstrate.

# Ronic Smart Manager 1.7.0

- Conectare în ordinea scanare → citire validată → alegerea modelului. Poți închide lista și alege ori schimba modelul ulterior, fără a pierde conexiunea.
- Lista de selecție include doar cele 12 modele cu Bluetooth inclus sau prin modul opțional; configurațiile vechi se păstrează.
- B2B121230 și B2B1260 cu BT-10 opțional, alături de modelele MPPT și hibride. SRNE rămâne exclus. Citire DC-DC documentată pentru curent, tensiune baterie, tensiune baterie de pornire și energie livrată; fără comenzi de scriere și cu verificare fizică încă necesară.
- MPPT, DC-DC și hibrid în aceeași zonă „Controler”, cu tip discret și profil personalizat. Identificarea protocolului rămâne separată de modelul declarat; tipurile încă nesuportate sunt explicate fără măsurători inventate.
- Ramură grafică „Altă sursă” cu aport suplimentar estimat în A și W când încărcarea netă a bateriei depășește ieșirile monitorizate. Folosește numai surse asociate, valide și apropiate în timp, cu marjă de variație și confirmare repetată. Diferența nu identifică automat un încărcător AC-DC.
- Scenariu demo „Altă sursă”, păstrând sistemul pe 12 V și toate detaliile bateriei. Etichetele energiei livrate se referă la controlere, pentru a putea include și surse nesolare.
- Același pachet Android, aceeași semnătură și versiune superioară pentru actualizarea aplicației existente. Verificarea fizică a controlerelor rămâne necesară.

# Ronic Smart Manager 1.6.0

- Butonul Android Înapoi revine prin formularele și paginile demo înainte de a închide simularea.

- Demo complet pe 12 V: baterie LiFePO4 cu 4 celule, identitate, protecții de pachet, setări MPPT și istoric coerente.
- Panouri configurabile prin atingerea desenului sau din detaliile controlerului: model, putere pe panou, Vmp, Imp, Voc, Isc și legare serie/paralel. Puterea instalată rămâne distinctă de producția citită.
- Catalog offline cu cele 16 modele de controlere găsite pe Ronic Energy; căutare, tensiune nominală și parametri potriviți variantei alese.
- Opțiune de controler personalizat cu parametrii proprii. Modelele fără Bluetooth se pot salva în sistem fără măsurători live.
- Identificarea Bluetooth și verificările pentru fluxul comun baterie–solar se păstrează; alegerea unui model nu garantează interoperabilitatea cu un dispozitiv încă neverificat.
- Configurațiile se păstrează după repornire. Modificările din demo rămân separate de echipamentele reale.

# Ronic Smart Manager 1.5.0

- Tur de pornire în șase pași, cu Înainte, revenire și Sari peste. Apare o singură dată și poate fi reluat din Setări sau din prezentarea aplicației.
- La finalul ghidului poți intra direct în aplicație sau în demo-ul complet. Ghidul nu modifică dispozitivele și conexiunile existente.
- Prezentare comercială nouă: „Energia ta, sub control.”, cu accent pe baterie, energia solară și accesul simplu la informații.
- Detaliile despre date și confidențialitate se deschid separat. Trimiterile la licențe au fost scoase din meniurile principale; mențiunile componentelor rămân accesibile discret în Despre aplicație → ⋯ → Informații legale.
- Tutorialul respectă bara de navigare a telefonului, textul mărit și preferința pentru mișcare redusă.

# Ronic Smart Manager 1.4.0

- Grafică rafinată pentru sistemul solar: panouri cu celule și reflexii, controler cu radiator, borne și afișaj al puterii, cabluri și sensuri ale fluxului.
- Mod demo complet din pornire, selectorul bateriei sau Setări → Demo. Aceleași pagini și meniuri, cu date și comenzi simulate.
- Scenarii Soare, Nori, Noapte, Consum ridicat și Alertă; moduri baterie + solar, doar baterie sau doar solar. Butonul cu reglaje schimbă scenariul; X închide demo-ul.
- Istoric simulat de 24 de ore pentru grafice, statistici și energie; celule, temperaturi, parametri, comenzi, alerte, monitorizare locală demonstrativă și rapoarte accesibile.
- Simularea are controlere, transporturi și stocări proprii în memorie. Nu modifică dispozitivele, istoricul, preferințele sau conexiunile reale. Parola Service demo inițială: 000000.
- Același pachet Android și aceeași semnătură pentru actualizarea aplicației existente. MPPT-urile fizice necesită în continuare verificarea cu aparatele alimentate.

# Ronic Smart Manager 1.3.1

- Baterie redesenată, cu carcasă în perspectivă, mâner, borne marcate și afișaj lizibil în ambele teme.
- Același desen în modul baterie și în sistemul comun; cabluri către borne, animație mai discretă și nivel segmentat proporțional cu procentul raportat.
- Dimensiunile panoului și accesul prin apăsare sunt păstrate, inclusiv preferința pentru mișcare redusă și oprirea animației pe date neactuale.

# Ronic Smart Manager 1.3.0

- Interfață uniformizată: texte și valori mai discrete, carduri, selecții și spațieri coerente în ambele teme.
- Grafic compact și rezumate scurte. Panoul cu o baterie și un controler este verificat la 360 × 720 cu cel mult 24 px de derulare în starea implicită.
- Bateria și controlerul păstrează aceeași bară principală și același comportament la revenire.
- Informațiile secundare sunt grupate și se deschid la cerere: energie, autonomie, identificare, senzori și măsurători ale controlerului.
- Secțiunile bateriei sunt vizibile fără derulare laterală. Textul mărit folosește o dispunere adaptată.
- Preferințe scurte, cu pagini separate pentru conexiune, actualizări și informațiile aplicației. Funcțiile existente și datele sunt păstrate.

# Ronic Smart Manager 1.2.1

- Pornire directă cu scanarea și conectarea bateriei. Bateria are propriul grafic, fără elemente solare, și poate fi folosită fără pași suplimentari.
- Adăugarea MPPT-ului este opțională. Graficul se extinde după conectare, asocierea fizică și validarea citirilor; pierderea unei surse readuce informațiile separate.
- Carduri compacte, apăsabile, sub grafic pentru baterie și fiecare controler. Temperatura maximă a bateriei și temperatura controlerului apar când sunt raportate; valorile necunoscute rămân „—”.
- Detaliile controlerului includ tensiuni, curenți, temperaturi, etapă de încărcare și energiile/canalele disponibile. Ieșirea aleasă pentru baterie rămâne distinctă de celelalte ieșiri.
- Desenele și cardurile deschid detaliile dispozitivelor. Graficul bateriei oprește animația pentru citiri vechi și respectă mișcarea redusă.

# Ronic Smart Manager 1.2.0

- Navigare unitară: Sistem, Dispozitive, Istoric și Setări. Informațiile, celulele, configurarea și comenzile bateriei se deschid în aceeași structură, fără un al doilea antet sau o a doua bară de navigare.
- Panou grafic pentru sistemul solar și bateria asociate: panouri, controler, baterie, cabluri și sensuri ale fluxurilor. Puterile provin din citirile valide ale dispozitivelor; consumul total nemăsurat nu este calculat ca și cum ar fi măsurat.
- Grafic interactiv: apăsarea bateriei sau controlerului deschide detaliile sale. Mișcarea este oprită în afara ecranului și la preferința de accesibilitate pentru mișcare redusă.
- Detalii despre baterie, energie solară și încărcarea acumulată sub grafic. Dispozitivele independente și citirile incompatibile rămân separate.
- Antet compact, tipografie Lato, meniuri organizate și teme întunecată/luminoasă coerente.
- Datele, funcțiile existente și semnarea Android sunt păstrate pentru actualizarea aplicației instalate.

# Ronic Smart Manager 1.1.8

- Apăsarea pe numele sau cardul bateriei deschide direct informațiile bateriei, inclusiv după folosirea altei secțiuni.
- Cardul bateriei este redus la nume, conexiune și procent. Alertele rămân vizibile; măsurătorile detaliate sunt în pagina bateriei.
- Panoul comun al sistemului solar și bateriei păstrează informațiile corelate.

# Ronic Smart Manager 1.1.7

- Panou comun pentru bateria și controlerele solare asociate explicit, numai cu citiri valide și apropiate în timp. Adună ieșirile solare distincte și arată separat curentul și puterea netă ale bateriei.
- Estimări de energie livrată de solar și încărcare netă a bateriei în perioada conectată (Wh și Ah). Nu integrează golurile dintre conexiuni și nu atribuie automat solarului toată încărcarea bateriei. Estimarea sesiunii se resetează la schimbarea asocierii sau redeschiderea aplicației.
- Revenire la informații separate când dispozitivele nu sunt asociate sau citirile nu pot fi corelate. O ieșire secundară cere confirmarea portului.
- Ecrane uzuale simplificate: fără numele producătorilor sau profiluri de protocol, texte mai mici, informații esențiale și detalii la cerere.
- Spațiu rezervat pentru bara de navigare a telefonului în panou, setări și istoric solar.

# Ronic Smart Manager 1.1.6

- Butoane principale egale, cu același stil și aceeași lățime.
- Numele bateriei mai discret și limitat la două rânduri.
- Valorile BMS afișate compact pe două coloane, cu texte mai mici.

# Ronic Smart Manager 1.1.5

Panou de energie pentru baterii și controlere solare Bluetooth. Funcțiile existente ale bateriilor sunt păstrate, inclusiv istoricul, celulele, configurarea, comenzile, monitorizarea și actualizările.

- Conectarea bateriei se deschide direct din panoul comun, prin selectorul Bluetooth/QR/MAC existent.
- Pierderea conexiunii MPPT invalidează imediat starea și comenzile, inclusiv la intervale de citire de 180 s. Reconectarea urmează temporizarea de reluare, independent de intervalul normal de citire.
- Adăugare și monitorizare independentă pentru familiile SolarLifeBT/Lumiax, ChargerConnect/OLYS și ChargePro/Helios.
- Identificare automată pe baza serviciilor Bluetooth, confirmată prin telemetrie validă; alegerea manuală rămâne disponibilă. Profilul confirmat se salvează pentru reconectare.
- Modelul de pe eticheta MPPT-ului poate fi ales și salvat separat de familia Bluetooth. Pentru WIN40100-K și WIN60100-K sunt ascunse măsurătorile și comenzile LOAD, iar comenzile sunt blocate și în sesiune, chiar dacă protocolul raportează un registru LOAD. Celelalte modele păstrează capabilitățile neconfirmate ca necunoscute.
- Pagina Parametri MPPT citește la cerere blocurile documentate SolarLife și ChargePro, fără scrieri. Păstrează ultima citire validă și data ei; parametrii nu actualizează artificial telemetria sau istoricul. Un răspuns valid de registru nesuportat păstrează monitorizarea, iar un timeout închide legătura incertă înainte de reconectare. OLYS rămâne explicit indisponibil pentru această citire.
- OLYS cu identitate duală (tip 7): tensiuni, curenți și energie cumulată separate pe ieșiri; asocierea cu BMS cere alegerea portului. Asocierile vechi cu un controler dual trebuie reconfirmate. Contoarele de energie încărcată nu sunt etichetate drept producție PV totală, iar câmpurile LOAD neaplicabile tipului raportat sunt ascunse. Istoricul și CSV-ul păstrează separat ieșirea secundară.
- Mai multe MPPT-uri salvate, fiecare cu propria sesiune și propriul istoric local; export CSV și diagnostic JSON.
- Asociere confirmată cu bateria cablată fizic; comparații numai între citiri reale, recente și apropiate în timp. Datele BMS și MPPT sunt identificate separat.
- SolarLife: comandă pentru consumatorii DC, cu confirmare și recitire. Celelalte comenzi și configurări MPPT sunt încă în verificare.

Compatibilitatea controlerelor fizice ale utilizatorului nu este încă confirmată. Unele familii sau firmware-uri pot necesita completări. Pachetul Android și cheia originală se păstrează pentru actualizare peste aplicația de baterii.
