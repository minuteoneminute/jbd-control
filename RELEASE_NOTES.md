Ronic Battery Manager oferă citiri la 10, 30, 60 sau 180 de secunde și un singur loc pentru redenumirea bateriei.

- **Interval de citire:** 10 s minim și implicit, cu opțiunile 30, 60 și 180 s în **Control → Setări aplicație**. Intervalele vechi de 2/3/5 s devin 10 s; alegerile 10/30 s se păstrează. Setarea se salvează după repornire și se aplică și panoului cu mai multe baterii.
- **Redenumire:** doar în **Config → Redenumește bateria**, pentru bateria selectată. Au fost eliminate intrările duplicate din Setări aplicație și meniul Bateriile mele.
- **Alerte la intervale lungi:** pauza programată dintre citiri nu mai produce notificări false de conexiune pierdută. Schimbările de temperatură și procent sunt observate la următoarea citire, conform intervalului ales.
- **Istoric și statistici:** citirile la 180 s sunt acceptate în grafice și estimările de energie; pauzele de peste 210 s sunt excluse. Estimările de timp nu declară o medie recentă pentru citiri separate prin 3 minute. Serverul opțional acceptă și el citiri recente la 180 s.
- **Diagnostic MOS:** acceptarea comenzii și confirmarea stării sunt afișate distinct. Când BMS continuă să raporteze altă stare, mesajul include stările MOS, curentul și indicatorul de blocare software. Raportul JSON păstrează ultima cerere, acceptarea și recitirea; o încercare neconfirmată nu mai apare drept netestată. Comanda E1 rămâne unică, fără oprirea automată a celuilalt MOS. Comportamentul intern al BMS în timpul încărcării rămâne de confirmat pe hardware.

Sunt păstrate alertele configurabile sub 5 °C și la 20% în descărcare, setările pe baterie, istoricul, conectarea QR, interfața RONIC și parola Service existentă. Implicit, parola Service este **000000**. Actualizarea se instalează peste versiunea anterioară și păstrează datele locale.

Pachetul separat al serverului rămâne disponibil în Releases. Monitorizarea la distanță este opțională și necesită gateway și server configurate; instalarea pe echipamentele utilizatorului urmează după alegerea acestora.
