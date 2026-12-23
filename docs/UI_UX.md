# Interfață Ronic Smart Manager 1.3.0

Aplicația folosește un singur limbaj vizual: Lato, texte uzuale de 11–14 pt, titluri de secțiune de 13–16 pt, valori principale de 15–24 pt, carduri cu rază de 16 px și navigare de 60 px. Preferințele telefonului pentru text mărit și mișcare redusă sunt păstrate. Verdele indică selecția și bateria, portocaliul identifică solarul; pierderea actualității este indicată explicit.

## Organizare

- **Sistem:** grafic de 320 × 248 unități pentru sistemul asociat, rezumat scurt/apăsabil pentru fiecare dispozitiv și energia sesiunii cu detalii extensibile. La 360 × 720, cu inset Android de 28 px, panoul cu o baterie și un controler are cel mult 24 px de derulare. La 320 × 568, cu text standard, limita verificată este sub 150 px. Aceste limite privesc starea implicită, fără alerte și fără secțiuni extinse de utilizator.
- **Doar baterie:** grafic propriu fără surse presupuse, rezumat scurt și adăugare MPPT opțională. MPPT independent rămâne separat. Corelarea păstrează asocierea explicită, portul confirmat și citirile compatibile/proaspete.
- **Baterie:** informații, celule, configurare și comenzi în patru opțiuni vizibile, fără derulare laterală. La text mărit se folosesc două coloane. Procentele, puterea/curentul, tensiunea și alertele sunt imediate; autonomia și datele de identificare sunt în secțiuni extensibile. Senzorii individuali rămân accesibili în pagina celulelor.
- **Controler:** aceeași structură principală și aceeași navigare ca la baterie. Patru valori esențiale sunt imediate; tensiunile, celelalte ieșiri, energiile și consumatorii sunt grupate și se extind separat. Puterea/curentul de sinteză folosesc portul asociat; toate canalele originale rămân distincte în detalii. Valorile neraportate rămân „—”.
- **Preferințe:** tema este vizibilă direct; conexiunea, actualizările și informațiile aplicației au pagini dedicate. Istoricul, raportarea, monitorizarea, alertele și asistența sunt accesibile din aceeași structură, cu aceeași tipografie și aceleași carduri.

## Repere de organizare

Au fost consultate documentația [VictronConnect](https://www.victronenergy.com/media/pg/VictronConnect_app/en/application-overview.html), prezentarea oficială [SRNE Monitoring](https://play.google.com/store/apps/details?id=com.srne.androidapp) și prezentarea [SOK Battery](https://apps.apple.com/us/app/sok-battery/id6737956162). Reperul folosit este separarea stării curente de istoric și configurare. Grafica, codul și identitatea vizuală rămân proprii Ronic; nu sunt importate resurse ale altor aplicații.

## Dovezi de verificare

`smart_manager_test.dart` verifică limitele de derulare, accesul din desen/carduri, aceeași navigare pentru ambele dispozitive, extinderea detaliilor, date necunoscute, teme, preferințe și ecran de 320 px la text de 100%/200%. `readability_ui_test.dart`, `dashboard_cards_test.dart` și testele existente păstrează verificările de accesibilitate, teme, celule, istoric, comenzi și parametri. Previzualizările sunt randări Flutter cu fonturile reale și date sintetice, nu teste radio pe controlere fizice.

Capturi în `app/build/verification`: `readability_unified_system_*`, `readability_battery_only_*`, `readability_compact_battery_details_*`, `readability_compact_mppt_*`, `readability_compact_preferences_*`, `readability_compact_battery_*` și `readability_compact_menu_*`.

## Rafinare grafică — 1.3.1

Bateria folosește un singur desen vectorial în ambele moduri: carcasă în perspectivă, borne roșie/neagră și marcaje de polaritate, mâner, afișaj cu contrast propriu și bară segmentată de încărcare. Ultimul segment este proporțional, astfel încât 99% nu este desenat drept 100%. Cablu și retur ajung la bornele desenate; segmentele animate urmăresc sensul fluxului net. În modul baterie, capetele externe nu sunt etichetate ca încărcător sau consumator identificat. Desenul este o ilustrație a datelor, nu o identificare a carcasei/modelului fizic. Dimensiunile panoului rămân 320 × 190 și 320 × 248.


## Grafică și demo complet — 1.4.0

Panourile au celule individuale, cadru metalic și reflexie discretă. Controlerul are radiator, afișaj cu puterea livrată, indicator și borne. Desenul bateriei și cablurile păstrează proporțiile compacte și sensul fluxului. Nu este identificată carcasa fizică a dispozitivului și nu este inventat un consum total măsurat.

Demo-ul se deschide din ecranul de pornire, selectorul de baterie sau **Setări → Demo**. Folosește aceeași navigare și aceleași pagini ca aplicația normală, cu o bandă vizibilă pe toate paginile. Butonul cu reglaje deschide combinațiile baterie + solar / doar baterie / doar solar și scenariile Soare, Nori, Noapte, Consum ridicat și Alertă. Istoricul conține un interval simulat de 24 de ore, cu putere, curent, tensiune, celule, nivel și temperaturi; energia simulată a intervalului este disponibilă imediat. Citirile curente se actualizează la două secunde. Atingerea fiecărui dispozitiv deschide detaliile, configurarea, comenzile și istoricul existent.

`SystemDemo` deține controlere proprii, transporturi simulate și stocări exclusiv în memorie, inclusiv copii de configurație, intervenții și acreditări Service. Parola demonstrativă inițială este `000000`. Comenzile MOS, parametrii bateriei și comutarea consumatorilor au confirmare prin recitirea transportului simulat; se păstrează verificările funcționale normale. Setările MPPT se citesc în demo, ca în aplicația normală; această versiune nu adaugă scriere de parametri MPPT reali. Monitorizarea la distanță este o previzualizare locală, iar actualizările și testele radio explică revenirea în modul real. Exporturile pot fi generate din datele demo.

Demo-ul nu deschide BLE, nu citește dispozitive salvate, nu modifică preferințe/istoric/acreditări reale și nu pornește sau oprește serviciile native de monitorizare. La ieșire se distrug controlerele demo, iar aplicația reală rămâne montată cu datele și conexiunile ei. Agregatorul pentru dispozitive reale continuă să refuze bateriile demo; capturile simulate folosesc un constructor distinct, marcat `simulated`.

`demo_system_test.dart` verifică datele, scenariile, comenzile cu recitire, copiile/intervențiile și izolarea preferințelor/serviciilor native. `demo_ui_test.dart` verifică intrarea/ieșirea, revenirea cu Back, paginile bateriei, graficele populate, teme și dispozitive independente la 320 px cu text 200%. Capturile `readability_demo_*` sunt randări Flutter cu date simulate. Compatibilitatea radio a controlerelor fizice rămâne de verificat cu aparatele alimentate.


## Tutorial și prezentare comercială — 1.5.0

Ghidul are șase pași cu Înainte, revenire, indicator de progres și Sari peste: prezentare, baterie, solar, detalii, istoric și demo. La final utilizatorul intră în aplicație sau deschide demo-ul complet. Apare o dată după instalare/actualizarea la versiunea care îl introduce, prin preferința `ronicGuideSeenVersion`; poate fi reluat din butonul ? din Setări și din Despre aplicație → Descoperă aplicația. Back revine la pasul anterior; în primul pas închide ghidul. Spațiul pentru navigarea Android este păstrat, iar la text mărit conținutul se poate derula cu comenzile de avansare permanent accesibile. Previzualizările sunt marcate ca exemple.

Tutorialul nu creează controlere, nu scanează și nu modifică conexiuni, dispozitive sau istoric. În demo nu apare automat și nu citește/scrie preferința de pornire; reluarea manuală rămâne locală simulării și nu poate deschide un alt demo peste cel activ. `tutorial_test.dart` verifică navigarea, persistența, legătura spre demo, izolarea, ecranul de 320 × 568 cu inset 28 și text 100%/200%, în ambele teme.

Pagina Despre aplicație și metadatele folosesc mesajul comercial „Energia ta, sub control.” și descriu beneficiile. Datele/confidențialitatea sunt grupate separat. Intrările despre licențe au fost eliminate din Asistență și din prezentarea obișnuită. Textele și atribuțiile terților rămân disponibile în Despre aplicație → ⋯ → Informații legale. Nu sunt șterse `LicenseRegistry`, licențele Flutter, fontul Lato/OFL sau fișierele de mențiuni incluse la construire. Aceste componente cer păstrarea mențiunilor la distribuire; meniul discret le păstrează accesibile fără să încarce fluxurile uzuale.


## 1.6.0 — 12 V și configurarea instalației

Demo-ul și exemplul din ghid folosesc 12 V, iar bateria simulată are 4 celule. Panoul din desenul comun este apăsabil în ambele moduri; un rând compact arată puterea nominală instalată sau invită la configurare. Detaliile controlerului oferă același acces și în absența unei baterii conectate. Grafica live continuă să ceară surse recente, compatibile și asociate fizic.

Adăugarea MPPT începe cu catalogul și alegerea variantei/tensiunii, apoi scanarea Bluetooth. Există model personalizat și salvare fără conexiune live. Configurarea panourilor suportă valori opționale necunoscute, zecimale cu virgulă și șiruri serie/paralel identice. Datele de pe etichetă nu înlocuiesc măsurătorile și nu comandă echipamentele. Catalogul, formularul și detaliile se derulează și respectă zona sigură pe telefoane mici, inclusiv text mărit.
