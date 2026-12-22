# Ronic Battery Manager 1.0.38

- Opțiune **Diagnostic complet** în **Control → Test conectare baterie**, pentru colectarea unui singur raport într-o vizită. Modul rapid rămâne disponibil.
- Continuă cu celelalte variante de citire cunoscute oferite de GATT, fără a înlocui primul profil validat. Variantele neîncercate din cauza limitei de timp sunt marcate separat.
- Reconectare și 12 citiri repetate la minimum 10 secunde, cu reluare pe o legătură nouă după eroare. Numără citirile valide și eșuate, reconectările și regimurile observate: repaus, încărcare, descărcare.
- JSON unic cu fragmente brute, latențe, intervale pe celule și temperaturi, alarme, stări MOS și acoperirea testului. Publicitate Bluetooth din scanarea folosită la alegere, RSSI, MTU și nivel Bluetooth standard păstrat separat de SOC-ul BMS.
- Salvare după fiecare pas, export al rezultatului parțial și ecran Android menținut aprins numai în timpul testului.

Durată orientativă 3–6 minute, cu aplicația deschisă și bateria aproape. Dacă sunt disponibile, încărcătorul și consumatorul obișnuit pot surprinde ambele sensuri în seria repetată. Nu se modifică parametri sau MOS-uri. Modelul și firmware-ul exact rămân dependente de informațiile expuse de BMS; testul nu garantează identificarea ori suportul tuturor funcțiilor. Verificată prin teste automate și Bluetooth simulat; confirmarea hardware urmează pe bateria reală.
