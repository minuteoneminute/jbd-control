# Bestway în Ronic Smart Manager

## Unitatea pentru care există dovezi

- MAC: `FC:45:C3:86:8B:BD`.
- Model citit prin Bestway `0x20`: `BWBM-628-4S-150A-01K1611-A1`.
- Hardware 2.0, firmware 2.2, patru celule.
- Nume transmis la ultima verificare AWT: `PS-minute200`; nume anterior `JDY-23`.
- Capacitate declarată de proprietar: **200 Ah**, separat de datele BMS.
- Capacitate configurată raportată în cadre: aproximativ **141,7 Ah**. Nu este
  capacitatea reală măsurată și nu se corectează automat la 200 Ah.

Integrarea folosește fluxul normal Ronic: lista Bluetooth/QR/MAC, baterii
salvate, reconectare, Informații, Celule, Comenzi, Configurare și rapoarte.
Profilul se alege după MAC-ul cunoscut și se verifică prin modelul citit și
telemetria validă; denumirea JDY-23 nu este o identificare de protocol.

## Date și comenzi

Telemetria `0x12` reutilizează parserul verificat în AWT. Tensiunea totală
este suma celulelor; curentul folosește semnul/indicatorii de flux din BMS;
puterea este V × A. Procentul este raportul capacitate rămasă/configurată
din BMS, rotunjit în jos la procent întreg, nu un raport față de cei 200 Ah.
Celulele, temperaturile bateriei, temperaturile MOS, ciclurile și protecțiile
disponibile sunt decodate separat. Senzorii MOS nu intră în alerta de frig a
bateriei. Starea încălzirii, balansarea și Wi-Fi nu sunt funcții confirmate pe
această placă și nu sunt activate prin această integrare.

Comenzile sunt restrânse la **acest MAC + model live corespunzător + patru
celule + conexiune de scriere validă**. Identitatea se recitește la fiecare
conectare. FFE0/FFE1 sau numele transmis, singure, nu activează scrierile.
Diagnoza doar pentru citire nu permite MOS sau redenumire.

- MOS: Bestway `0x41` pe FFE1, mască `0x40` pentru încărcare sau `0x80` pentru
  descărcare. Un singur MOS se schimbă la o operație. După comandă se recitește
  telemetria și se verifică starea cerută și păstrarea celuilalt MOS. Un răspuns
  lipsă/diferit nu este succes. După o recitire lipsă, comenzile rămân dezactivate
  până la o citire validă nouă. Oprirea descărcării în timpul încărcării este blocată.
- Nume Bluetooth: numai varianta legacy verificată, pe FFE2: `E6 62` pentru
  citire, `E6 61 + ASCII` pentru scriere, `E9 01 01` pentru repornirea radioului.
  Maximum **12 caractere**, din A–Z, a–z, 0–9, `-`, `_`. Comenzile moderne nu
  sunt încercate pe această unitate.
- Redenumirea cere confirmare explicită. Numele memorat se recitește înainte
  de repornire; după aceea se cere un anunț Bluetooth nou de la același MAC,
  folosind numele din publicitate, fără aliasul Android. Se reconectează și se
  verifică din nou modelul și numele. Lipsa confirmării nu repetă scrierea.

Redenumirea este în **Configurare → Redenumește bateria → Nume Bluetooth**.
„Nume în aplicație” rămâne un alias local. Dacă aliasul coincide cu vechiul nume
Bluetooth, urmează noul nume numai după confirmarea anunțului; un alias
personalizat se păstrează. Legătura este identificată prin MAC și după redenumire.

Pragurile de protecție, calibrarea, capacitatea și firmware-ul BMS nu sunt
modificate. Parametrii Service sunt indisponibili pentru acest profil.
Istoricul și graficele folosesc măsurătorile existente. JSON păstrează protocolul
și sensul capacității; CSV Bestway adaugă la sfârșit sursa capacității/SOC și
temperaturile MOS, păstrând coloanele anterioare. CSV exclusiv JBD rămâne la
formatul anterior. PDF denumește capacitatea drept configurată/raportată de BMS.

## Niveluri de validare

1. **Hardware AWT, existent:** cele patru tranziții MOS au fost confirmate din
   aplicația AWT inițială și prin PC. Redenumirea legacy a fost confirmată prin
   PC, prin citirea numelui memorat și anunțuri noi. Testele au fost la 0 A și nu
   reprezintă o măsurare electrică externă a întreruperii curentului.
2. **AWT final:** APK-ul final cu interfața de redenumire nu fusese instalat și
   verificat pe telefon, conform `hardware-verification.json`. Această limită
   nu a fost schimbată.
3. **Integrarea Ronic de față:** testele de protocol și simulatorul canalului
   Flutter BLE folosesc cadre capturate. Verifică conectarea normală, profilul
   salvat, comenzile independente, lipsa/diferența recitirii, identitatea greșită,
   modul doar pentru citire, numele memorat, scanarea nouă, reconectarea și
   validarea/anularea din interfață. **Nu sunt teste pe bateria fizică sau pe
   telefon.** În dezvoltarea acestei integrări nu s-au trimis comenzi bateriei.

Cadrele strict necesare sunt în `app/test/fixtures/bestway_bwbm_628.json`, extrase
din `D:\Projects\AWT\pc-evidence.jsonl`. Protocolul și validările sunt portate din
`bestway_control_protocol.dart`, `transport.dart`, `awt_main.dart` și referința
`tools/pc_battery.py`. Nu sunt copiate APK-ul original sau surse decompilate.

## De verificat pe telefon

1. Instalează APK-ul **Ronic Smart Manager** ca actualizare a Ronic. Închide
   conexiunile Bestway/AWT și PC înainte de test; nu trebuie dezinstalate aplicațiile.
2. Scanează, adaugă și conectează bateria `PS-minute200`, MAC-ul de mai sus.
   Verifică modelul/firmware-ul, patru celule, suma tensiunilor, diferența min/max,
   curentul, puterea, capacitățile, procentul, temperaturile și ciclurile.
   Valorile exacte pot fi diferite de cele din capturile din 24 decembrie.
3. Verifică separarea **configurat BMS ~141,7 Ah / declarat 200 Ah**. Nu modifica
   configurația pentru a obține 200 Ah. Verifică semnul curentului și puterea
   în utilizare reală înainte de a te baza pe estimările de timp.
4. Deconectează și folosește reconectarea rapidă, apoi închide/redeschide Ronic
   și verifică profilul salvat. Verifică istoricul, graficele și exporturile.
5. Cu bateria fără încărcător și fără consumatori, testează explicit, pe rând,
   încărcare OFF → ON, apoi descărcare OFF → ON. După fiecare operație verifică
   recitirea și păstrarea celuilalt MOS. O eroare sau recitire lipsă nu este succes.
6. Din Configurare, deschide redenumirea Bluetooth. Verifică citirea numelui,
   validarea ASCII/12 caractere și anularea, înainte de orice confirmare de scriere.
7. Dacă dorești să verifici scrierea din noua interfață, confirmă explicit numele
   dorit; se poate păstra `PS-minute200`, fără un nume temporar. Verifică mesajul
   complet de confirmare: nume memorat, anunț nou, identitate și reconectare.
8. Dacă numele memorat este confirmat dar scanarea/reconectarea eșuează,
   reconectează după MAC și exportă diagnosticul. Nu repeta automat redenumirea.
9. Verifică din nou stările MOS actuale și exportă raportul BMS. Nu folosi
   actualizare firmware, calibrare, resetare BMS sau modificarea protecțiilor
   pentru a rezolva un test nereușit.
