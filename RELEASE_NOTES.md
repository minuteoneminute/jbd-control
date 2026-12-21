Ronic Battery Manager are un tablou de bord mai compact și pregătește conectarea Bluetooth în timpul scanării QR.

- Curentul și puterea sunt alăturate, cu etichete explicite: **Curent încărcare / Putere încărcare** în verde, **Curent descărcare / Putere descărcare** în roșu. La repaus sunt neutre; valorile neactuale sunt gri.
- Curentul este afișat cu două zecimale, puterea calculată cu una, ca mărimi pozitive cu direcția precizată în etichetă.
- Sumarul cu procentul bateriei și capacitatea este mai mic, iar estimările sunt două rânduri compacte. Ambele durate și explicațiile lor rămân disponibile.
- Textul mărit moderat permite în continuare curent și putere alăturate. La text foarte mare, afișarea se adaptează vertical.
- Butoanele QR și Bluetooth sunt distanțate și păstrează zone de atingere de minimum 48 dp.
- Căutarea Bluetooth pornește în timp ce încadrezi QR-ul. Dacă adresa exactă a fost deja detectată recent, aplicația trece la conectare fără încă o scanare. Dacă pregătirea a expirat, se reia căutarea filtrată. Anularea camerei oprește căutarea de pregătire.
- Conectarea continuă să valideze serviciile și răspunsurile JBD. Câștigul de timp depinde de telefon și BMS și necesită verificare pe echipamentele reale.

Sunt păstrate comenzile Pornește/Oprește, profilul implicit LiFePO₄ pentru bateriile noi, profilurile deja salvate, graficele interactive, estimările de timp, temele, istoricul și copiile configurațiilor. Parola Service existentă se păstrează; parola implicită rămâne **000000**.

Pachetul separat al serverului rămâne disponibil în Releases. Monitorizarea la distanță este opțională și necesită gateway și server configurate; instalarea pe echipamentele utilizatorului urmează după alegerea acestora.
