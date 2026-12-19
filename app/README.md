# Ronic Battery Manager

Aplicație Android independentă pentru BMS JBD, cu interfață în română. Proiectul nu conține cod sau firmware copiat din APK-ul XiaoXiangElectric. Inventarul APK-ului original se află separat în `../apk-inspection.json`.

## Utilizare

1. Instalează APK-ul din [GitHub Releases](https://github.com/minuteoneminute/jbd-control/releases/latest) pe Android 6 sau mai nou. Are un identificator separat de Xiaoxiang și poate fi instalată alături de acesta.
2. Închide conexiunea Bluetooth din Xiaoxiang. Deschide Ronic Battery Manager, alege **Conectează bateria**, pornește scanarea și acordă permisiunea Bluetooth. Pe Android 6–11 scanarea necesită și permisiunea de localizare și, în funcție de telefon, localizarea activată.
3. Selectează bateria. Conexiunea este considerată validă numai după primirea și validarea informațiilor JBD și a listei de celule.
4. **Baterie** afișează starea generală; **Celule** afișează tensiunile și balansarea; **Istoric** afișează grafice și evenimente; **Control** oferă MOS, configurare, preferințe și export.
5. Modul demo nu comunică cu bateria. Datele sale sunt marcate și păstrate separat.

## Compatibilitate și comportament

- Bluetooth LE JBD standard: serviciul `FF00`, notificări `FF01`, scriere `FF02`.
- Informații și celule prin comenzile `03`, `04`, model prin `05`; MOS prin `E1`.
- Parametrii prin `FA`, conform General Protocol V12. Citirea trebuie să întoarcă exact adresa, numărul de registre și numărul corect de celule. Nu se transformă automat registre vechi în registre V12.
- Capacitate nominală, praguri de temperatură și revenire, tensiune baterie/celulă și revenire, supracurent și pornire balansare. Pentru scriere se selectează chimia din specificația bateriei și se revizuiesc modificările.
- Parametrii se recitesc înainte de scriere pentru a detecta modificări externe. Ieșirea din modul de configurare se încearcă inclusiv la eroare. După scriere se recitesc valorile; o simplă confirmare a comenzii nu este raportată drept verificare completă.
- Editarea, scrierea și restaurarea parametrilor necesită o sesiune Service deblocată. Parola implicită este `000000` (șase zerouri) și nu poate fi aleasă sau înlocuită fără parola curentă la prima pornire. Parolele existente sunt păstrate la actualizare. Schimbarea parolei necesită verificarea parolei curente; noua parolă acceptă 6–128 de caractere. Sesiunea expiră în 15 minute sau la trecerea în fundal. Verificatorul parolei este păstrat prin `flutter_secure_storage`; nu este inclus în rapoarte sau exporturi. Dacă stocarea securizată nu este disponibilă, modul Service rămâne blocat.
- SQLite păstrează prima configurație V12 citită și ultimele 20 de configurații de dinaintea scrierilor, separat pentru fiecare baterie. Copia este obligatorie înainte de scriere. Restaurarea verifică identitatea și profilul bateriei, încarcă numai parametrii editabili în formular și necesită aceeași revizuire și recitire ca orice modificare. Prima citire nu certifică valorile din fabrică. Pragurile existente în afara limitelor generice ale profilului pot fi păstrate sau restaurate; introducerea unor praguri noi în afara profilului este respinsă.
- Actualizarea mai multor parametri nu este atomică. Dacă se întrerupe legătura, unele valori pot fi deja modificate: reconectează și recitește configurația. Valorile vechi și cele solicitate sunt păstrate în jurnal.
- Nu implementează actualizare firmware, recuperare parole, acces prin credențiale ascunse sau acces la distanță. Modulele cu autentificare obligatorie ori alt protocol vor necesita o integrare compatibilă, autorizată, înainte să poată fi utilizate.
- Datele învechite sunt etichetate; comenzile sunt dezactivate dacă lipsesc citiri recente. Protecțiile hardware au prioritate față de cererile aplicației.

## Date și monitorizare

Fără cont, cloud sau telemetrie. Internetul este folosit exclusiv pentru verificarea și descărcarea actualizărilor GitHub; datele bateriei nu sunt încărcate. Măsurătorile se salvează în SQLite la minimum 10 secunde, până la 30 de zile și maximum 100.000 de înregistrări în total. Jurnalul păstrează maximum 5.000 de evenimente. Datele sunt separate după identificatorul Bluetooth al bateriei. Exportul CSV include toate celulele și temperaturile; raportul JSON include modelul, parametrii citiți, jurnalul și serviciile Bluetooth detectate.

Monitorizarea în fundal pornește un serviciu Android cu notificare și un wake lock pe durata conexiunii. Oprirea forțată, închiderea din lista de aplicații sau restricțiile producătorului telefonului pot opri procesul. Nu există colectare în intervalele fără conexiune, iar graficele nu completează acele intervale cu valori simulate.

## Actualizări din aplicație

În Control → Aplicație se pot verifica și instala versiunile publicate pe GitHub. Verificarea automată se face cel mult o dată la 8 ore. APK-ul este descărcat prin HTTPS și verificat ca dimensiune, SHA-256, identificator, versiune și semnătură. Android solicită confirmarea instalării. Instalarea unei actualizări repornește aplicația și întrerupe temporar monitorizarea.

## Dezvoltare

Toolchain folosit: Flutter 3.24.4 / Dart 3.5.4, JDK 17, Android SDK 35, Gradle 8.10.2, Android Gradle Plugin 8.6.1. Dependențele exacte sunt în `pubspec.lock`.

Antetul comun este în `lib/branding.dart`. Pictogramele Android sunt generate din `../favicon.png` prin `python tools/prepare_brand_icons.py`, rulat din rădăcina depozitului; scriptul necesită Pillow. Resursele generate sunt incluse în Git, astfel încât publicarea APK-ului nu necesită acest script sau Pillow.

```powershell
./build-release.ps1 -Flutter 'C:/flutter/flutter/bin/flutter.bat' -Jdk 'cale/jdk17' -AndroidSdk 'C:/androidSDK'
```

Scriptul scrie numai configurarea locală a proiectului, rulează analiza statică, testele și compilarea release și copiază APK-ul în folderul părinte. Pentru compilare manuală, configurează `JAVA_HOME`, `ANDROID_HOME` și `android/local.properties`, apoi rulează:

```text
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter test integration_test/app_test.dart -d <identificator-emulator>
```

Cheia de semnare generată local este în `android/upload-keystore.jks`, iar configurarea în `android/key.properties`. Ambele sunt excluse din Git. Păstrează-le într-un backup privat: actualizările instalabile peste versiunea curentă trebuie semnate cu aceeași cheie. Pentru o distribuție nouă fără aceste fișiere, generează propria cheie cu `keytool` și configurează `storeFile`, `storePassword`, `keyAlias`, `keyPassword` în `android/key.properties`.

## Surse de protocol

- [JBD: descărcări și documentație](https://www.jbd-bms.com/pages/download)
- [JBD General Protocol V4](https://cdn-files.myshopline.com/file/store/1720492677212/JBD-communication-protocol-new-RS485,RS232,UART.pdf)
- [JBD General Protocol V12](https://cdn-files.myshopline.com/file/store/1720492677212/JBD-Smart-BMS-RS485-RS232-UART-Protocl-New-pdf-WiFi.pdf)
- [FlutterBluePlus 1.34.5](https://pub.dev/packages/flutter_blue_plus/versions/1.34.5)

Compatibilitatea cu bateria fizică a utilizatorului nu poate fi certificată din APK sau din simulator. Confirmarea necesită o conectare reală și compararea citirilor cu Xiaoxiang, apoi verificarea comenzilor acceptate de modelul respectiv.
