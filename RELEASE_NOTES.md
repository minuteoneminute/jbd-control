Ronic Battery Manager îmbunătățește interpretarea și diagnosticarea codurilor QR pentru baterii.

- Acceptă MAC-uri cu spații, caractere invizibile de prezentare, terminatori de șir și valori de tip JSON string. Adresele ambigue și codurile fără MAC continuă să fie respinse.
- Rama verde delimitează zona efectivă de scanare; camera solicită o rezoluție mai mare pentru etichetele mici.
- La un cod nerecunoscut apare **Conținut QR → Copiază**, pentru examinarea locală a textului și octeților citiți. Nu se trimit automat date și nu se deschid linkuri din QR.
- Introducerea manuală și detaliile pot fi derulate pe ecrane mici, inclusiv cu tastatura deschisă.

Sunt păstrate comenzile Pornește/Oprește, profilul implicit LiFePO₄ pentru bateriile noi, profilurile deja salvate, graficele interactive, estimările de timp, temele, istoricul și copiile configurațiilor. Parola Service existentă se păstrează; parola implicită rămâne **000000**.

Pachetul separat al serverului rămâne disponibil în Releases. Monitorizarea la distanță este opțională și necesită gateway și server configurate; instalarea pe echipamentele utilizatorului urmează după alegerea acestora.
