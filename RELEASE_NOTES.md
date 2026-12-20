Ronic Battery Manager afișează acum timpul estimat de încărcare și autonomia de descărcare, cu interfață în culorile RONIC.

- **Încărcare la 100%**: timpul rămas calculat din capacitatea disponibilă pentru încărcare și curentul pozitiv raportat de BMS.
- **Descărcare la 0%**: autonomia calculată din Ah rămași și curentul de consum.
- Ambele câmpuri sunt vizibile pe pagina bateriei, în panoul cu mai multe baterii și la vizualizarea de la distanță. Estimarea este disponibilă pentru regimul activ; la repaus, cu citiri vechi sau date insuficiente se afișează motivul indisponibilității.
- **Verde și portocaliu RONIC**, preluate din favicon, pentru butoane, navigare, grafice, antete și indicatorii de timp. Nuanțele textului sunt adaptate fundalului închis.

Timpii sunt estimări la curent constant, pe baza capacității raportate de BMS. Reducerea curentului spre sfârșitul încărcării, consumul variabil și protecțiile pot modifica durata reală.

Actualizarea păstrează datele locale, parola Service existentă, copiile configurațiilor, rapoartele, alertele și scannerul QR. Parola implicită rămâne **000000** pentru instalările fără o parolă salvată; citirea parametrilor este disponibilă fără deblocare.

Pachetul separat **Ronic-Monitor-Server-<versiune>.zip** rămâne disponibil pentru găzduire proprie, cu Docker/HTTPS și instrucțiuni, fără chei preconfigurate. Monitorizarea la distanță rămâne opțională și necesită gateway și server configurate; instalarea pe echipamentele utilizatorului urmează după alegerea acestora.
