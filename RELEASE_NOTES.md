Ronic Battery Manager adaugă funcții de monitorizare și documentare, păstrând parola Service implicită **000000** pentru instalările care nu au deja o parolă salvată.

Este inclus acum și pachetul separat **Ronic-Monitor-Server-<versiune>.zip**, pregătit pentru găzduire proprie ulterioară. Include configurația Docker/HTTPS, exemplul de domeniu și instrucțiunile, fără chei preconfigurate sau date ale bateriilor. Fișierul SHA256SUMS.txt verifică atât APK-ul, cât și arhiva serverului.

- **Alerte Android locale**, configurate separat pentru fiecare baterie: SOC scăzut, temperatură mare, diferență între celule și lipsa citirilor. Sunt oprite implicit; pragurile aplicației nu modifică protecțiile BMS.
- **Raport PDF RONIC**, generat offline, cu identificare, ultima citire, celule, temperaturi, alarme, statistici și intervenții recente.
- **Fișe Service**, cu motiv, valori înainte/cerute/recitite, copie restaurată și rezultat. Fișa și copia de siguranță sunt obligatorii înainte de scriere; o operație întreruptă nu este declarată confirmată.
- **Statistici zilnice**: Wh/Ah estimate separat pentru încărcare și descărcare, extreme și timp acoperit. Intervalele de peste 90 s fără citiri nu sunt interpolate.
- **Panou pentru mai multe baterii**, cu conexiuni și istoric separate după MAC, comparație și preluarea conexiunii pentru control. Limita software este 4 conexiuni, inclusiv cea de control; stabilitatea depinde de telefon și BMS și necesită verificare pe baterii reale.
- **Monitorizare la distanță opțională**, oprită implicit: telefon Android gateway lângă baterii, server propriu cu HTTPS și telefon de vizualizare. Rolurile au chei separate; vizualizarea nu permite comenzi BMS. Serverul și instrucțiunile sunt în directorul `server` al depozitului.

Monitorizarea la distanță necesită echipament, server și configurare. Software-ul a fost verificat cu date simulate și cu un server local real; instalarea publică și conexiunile simultane pe bateriile utilizatorului sunt încă de efectuat. Nu există push de pe server pentru un telefon de vizualizare închis. Gateway-ul trebuie să rămână pornit, în raza Bluetooth și conectat la internet; Android poate opri aplicația.

Actualizarea păstrează datele locale, copiile configurațiilor, parola deja salvată, scannerul QR, sigla RONIC și pictograma din favicon.png. Citirea parametrilor rămâne disponibilă fără parolă; editarea, scrierea și restaurarea necesită deblocare Service.
