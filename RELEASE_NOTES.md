# Ronic Battery Manager 1.0.37

- Scanare extinsă în **Control → Test conectare baterie**, cu secțiuni **Identificare BMS** și **Funcții și opțiuni**. Modelul și firmware-ul BMS apar cu sursa citirii ori starea Neraportat și explicația verificărilor.
- Citirea identificatorilor Bluetooth standard: nume, model, firmware, hardware, software, producător și PnP ID. Raportul păstrează separat câmpurile neexpuse, erorile, răspunsurile goale și formatele invalide. Nu sunt citite serii, atribute necunoscute sau registre prin încercări exhaustive.
- Datele modulului Bluetooth sunt separate de identitatea plăcii BMS. Numele bateriei, varianta protocolului, versiunea aplicației și revizia PnP nu sunt prezentate ca model ori firmware BMS.
- Lista de funcții distinge citirile confirmate, funcțiile neconfirmate, comenzile netestate și suportul implementat în aplicație. Starea MOS nu confirmă posibilitatea comutării, iar un indicator de încălzire oprit nu confirmă dotarea.
- Exportul JSON include `identification` și `detectedOptions`, cu surse și stări. Rapoartele vechi se deschid în continuare; un test nou citește câmpurile suplimentare de pe baterie.

O citire reală în repaus a confirmat profilul BMS Monitoring 0x10. Pentru acel profil, mesajele de telemetrie cunoscute nu furnizează model și firmware; identificarea exactă rămâne dependentă de informațiile expuse de dispozitiv sau de documentarea unei comenzi proprii de identificare. Scanarea nu modifică parametri sau stări MOS. Verificată cu teste automate și GATT simulat.
