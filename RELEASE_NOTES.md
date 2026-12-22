# Ronic Battery Manager 1.0.35

- Nou: **Control → Test conectare baterie**, pentru baterii cunoscute sau încă nesalvate. Alegerea se poate face prin Bluetooth, QR sau MAC, fără a porni conectarea normală înaintea testului.
- Descoperă serviciile Bluetooth, reîncearcă o conectare inițială eșuată și testează variantele de citire JBD și BMS Monitoring 0x10/0x12, cu modurile de comunicare oferite de dispozitiv. Maximum 12 încercări de citire, în două runde, cu buget de timp. Prima telemetrie validată oprește căutarea; configurația se citește suplimentar numai dacă este solicitată și acceptată.
- Afișează valorile obținute și parametrii de configurare citiți, separat de accesul la modificare. Testul nu schimbă parametri sau stări MOS și nu testează parole.
- Păstrează local ultimele 20 de rapoarte, inclusiv încercările eșuate și testele oprite. Export JSON cu serviciile, variantele încercate, răspunsurile și valorile citite; raportul poate fi trimis ulterior pentru verificarea compatibilității.
- **Conectează cu setările găsite** folosește profilul reușit. După o conectare normală validată, setările sunt salvate separat pentru fiecare baterie și reutilizate inclusiv în Panoul baterii.
- Oprirea testului, revenirea cu Back sau trecerea în fundal închid conexiunea testată și păstrează datele obținute. Testul și monitorizarea existentă nu deschid simultan aceeași baterie.

Verificat cu teste automate, mesaje sintetice și conexiuni GATT simulate. Compatibilitatea unei baterii fizice din generația BMS Monitoring rămâne de confirmat; un profil necunoscut nu poate fi identificat doar din numele Bluetooth. În acest caz raportul poate fi exportat și fără o citire reușită.
