Ronic Battery Manager explică de ce trebuie oprită mai întâi încărcarea înainte de oprirea descărcării.

- Când apeși **Oprește descărcarea** în timpul încărcării, apare mesajul: **„Oprirea descărcării nu este permisă în timp ce bateria se încarcă. Pentru a opri descărcarea, oprește mai întâi încărcarea.”**
- Avertizarea folosește curentul de încărcare raportat de BMS, peste 0,1 A. La repaus sau descărcare nu apare, chiar dacă MOS-ul de încărcare este activ.
- Comanda de oprire a descărcării nu este trimisă în acest caz; comutatoarele arată în continuare starea raportată de BMS. Încărcarea poate fi oprită separat, cu confirmarea utilizatorului.
- Condiția este verificată și după confirmare. Dacă o citire nouă arată că încărcarea a început între timp, apare același mesaj informativ, fără eroare tehnică și fără comandă MOS.

Intervalele de citire, alertele, datele și setările existente se păstrează.
