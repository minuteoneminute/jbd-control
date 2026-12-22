# Ronic Battery Manager 1.0.34

- Suport experimental de monitorizare pentru generațiile care folosesc aplicația BMS Monitoring: detectare Bluetooth automată FFE0/FFE1 și negocierea celor două variante de citire. Conectarea este confirmată numai după primirea unor date valide.
- Citire tensiune, curent, procent calculat exact din capacitățile întregi raportate, fără pierderea unui punct procentual prin rotunjire, capacitate nominală, cicluri, celule, temperaturi baterie, stări MOS și protecții raportate. Datele folosesc istoricul, graficele, estimările, alertele și Panoul baterii existente.
- Pentru această generație, comenzile MOS, parametrii Service, starea balansării și încălzirii nu sunt disponibile. Config explică modul de monitorizare. Raportul include protocolul, varianta, serviciile Bluetooth și datele recente de diagnostic.
- Rapoartele și serverul propriu păstrează identificarea protocolului și alarmele suplimentare. Serverul trebuie actualizat pentru publicarea acestor date noi.
- Serviciile Bluetooth descoperite se păstrează în diagnostic și când profilul nu este acceptat. Suportul JBD și setările existente se păstrează.

Verificat cu mesaje simulate și teste automate, inclusiv conexiunea GATT simulată. Nu este încă verificat pe o baterie fizică din generația BMS Monitoring; numele Bluetooth singur nu confirmă compatibilitatea.
