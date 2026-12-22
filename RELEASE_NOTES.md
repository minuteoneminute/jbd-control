Ronic Battery Manager afișează compact starea încălzirii pentru bateriile echipate cu această funcție.

- În **Config → Încălzire baterie** alegi **Automat**, **Cu încălzire** sau **Fără încălzire**, separat pentru fiecare baterie. Alegerea se salvează local după MAC și se păstrează după redenumire și repornire.
- **Fără încălzire** ascunde complet indicatorul, fără spațiu gol în sumar sau în Panou baterii.
- **Automat** este implicit. Indicatorul apare după prima activare raportată de BMS; aplicația ține minte raportarea și poate afișa apoi și **Oprită**.
- **Cu încălzire** afișează indicatorul de la început. Până când raportarea BMS este observată pentru prima dată, apare **Stare indisponibilă**, fără a presupune că încălzirea este oprită.
- Încălzirea activă este portocalie. Datele neactuale sunt gri și marcate ca ultima citire. Indicatorul este compact și permite text mărit.
- Starea folosește bitul de încălzire JBD din citirile obișnuite. Alegerea controlează afișarea; nu pornește încălzirea și nu scrie parametri în BMS. Raportul de diagnostic include configurația și starea observată.

Datele, alertele, intervalele de citire și setările existente se păstrează.
