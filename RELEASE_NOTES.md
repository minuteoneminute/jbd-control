Ronic Battery Manager adaugă alerta de temperatură scăzută și notificarea de procent la descărcare.

- **Temperatură scăzută:** notificare când cel mai rece senzor raportat de BMS este sub **5 °C**. Pragul poate fi schimbat din aplicație; alerta funcționează și la încărcare sau repaus.
- **Procent minim la descărcare:** prag configurabil, implicit **20%**. Se notifică la sau sub prag, doar când curentul indică descărcare; începerea încărcării închide alerta de procent.
- Configurare: **Control → Monitorizare → Alerte aplicație → Notificări pentru această baterie**. Setările sunt separate pe baterie și se păstrează după repornire. Pragurile existente nu sunt resetate.
- Condiția trebuie să persiste 5 secunde. Se trimite o notificare pe episod, cu minimum 10 minute între notificările de același tip. Revenirea folosește o marjă de 2 °C pentru frig și 3 puncte pentru procent.
- Alertele noi se bazează pe observații recente; lipsa senzorilor întrerupe confirmarea temperaturii. Butonul de salvare rămâne vizibil deasupra tastaturii.
- Pentru ecran închis, activează **Monitorizare în fundal** din **Control → Setări aplicație**. Sunt necesare monitorizarea bateriei și notificările permise în Android. Pragurile aplicației nu modifică protecțiile BMS.

Sunt păstrate conectarea QR cu pregătire Bluetooth, curentul și puterea alăturate cu etichete și culori după sensul curentului, comenzile Pornește/Oprește, profilul implicit LiFePO₄ pentru bateriile noi, profilurile deja salvate, graficele interactive, estimările de timp, temele, istoricul și copiile configurațiilor. Parola Service existentă se păstrează; parola implicită rămâne **000000**.

Pachetul separat al serverului rămâne disponibil în Releases. Monitorizarea la distanță este opțională și necesită gateway și server configurate; instalarea pe echipamentele utilizatorului urmează după alegerea acestora.
