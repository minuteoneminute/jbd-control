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
