# Ronic Battery Manager 1.0.36

- Meniu propriu **Control → Alerte**, cu setările notificărilor pentru bateria selectată. Alertele au fost mutate din Monitorizare și au o singură intrare în meniu.
- Nou: bifa **Baterie încărcată la 100%**, oprită implicit. Când notificările bateriei sunt activate, anunță 100% raportat de BMS în încărcare sau repaus, inclusiv după ce curentul de încărcare a ajuns la zero.
- Confirmare după 5 secunde de observații recente, o notificare pe episod și rearmare la cel mult 97%. Citirile repetate și fluctuațiile 99–100% nu repetă notificarea. Se păstrează intervalul minim de 10 minute între notificările aceluiași tip.
- Opțiunea se salvează separat pentru fiecare baterie. Dezactivarea ei închide numai notificarea de încărcare completă. Pragurile și alegerile existente se păstrează la actualizare.
- Setările și butonul de salvare permit derularea pe telefoane mici, inclusiv cu text mărit și tastatura deschisă. Back revine din Alerte în Control.

Verificat cu teste automate și citiri simulate. Notificările necesită monitorizare activă și permisiunea Android; pentru utilizare cu ecranul închis se activează monitorizarea în fundal. Noul prag nu modifică parametrii sau stările MOS ale bateriei.
