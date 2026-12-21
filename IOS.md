# Pregătirea Ronic Battery Manager pentru iOS

Aplicația rămâne Flutter/Dart, cu același cod pentru interfață, protocolul JBD,
istoric, rapoarte și modul Service. Nu există configurare sau dependențe Expo/EAS.
Această etapă pregătește dezvoltarea; nu reprezintă o versiune iPhone publicată
sau validată cu bateria fizică.

Verificare inițială reușită la 21 decembrie 2026: analiză Dart, 101 teste Flutter,
8 teste API și 3 teste pentru pachetul serverului. [Compilarea macOS](https://github.com/minuteoneminute/jbd-control/actions/runs/50761277949)
a produs atât aplicația pentru simulator, cât și build-ul iPhone nesemnat.
Aceste rezultate nu includ rularea aplicației sau conectarea BLE pe iPhone.

## Pregătit în proiect

- `app/ios`: proiect Xcode, workspace CocoaPods, Runner Swift și schemele Flutter.
- Nume: **Ronic Battery Manager**. Pictograme din `favicon.png`, opace inclusiv
  imaginea de 1024 px; ecran de lansare cu sigla RONIC.
- Bundle ID propus: `com.ronicenergy.batterymanager`. Nu este înregistrat la Apple.
  Echipa și certificatele Apple nu sunt configurate. Identificatorul Android rămâne separat.
- Versiunea vine din `app/pubspec.yaml`; minimul iOS de dezvoltare este 13.0 în
  proiect, framework și Podfile. Compatibilitatea efectivă se confirmă prin build și teste.
- Descrieri în română pentru permisiunile Bluetooth și cameră. Nu se solicită
  localizare, acces la fotografii sau excepții generale de la HTTPS.
- Pluginul existent `flutter_secure_storage` folosește Keychain pe iOS pentru
  verificatorul Service și cheile serverului. Nu s-au schimbat parola implicită,
  regulile de deblocare sau protecția comenzilor. Persistența se verifică pe iPhone.
- Canalul nativ iOS furnizează numai versiunea instalată. Funcțiile Android nu
  au implementări iOS fictive. Fișierele exportate au ancoră pentru partajarea pe iPad.
- Manifest de confidențialitate de bază fără urmărire. Înainte de publicare trebuie
  verificat raportul agregat Xcode, motivele API ale tuturor pluginurilor și
  declarațiile App Store, inclusiv serviciul propriu opțional și criptarea.

## Comportament în prima etapă iOS

| Funcție | Pregătire și limită |
| --- | --- |
| Interfață, demo, grafice, istoric, PDF/CSV/JSON | Cod comun; necesită probă în simulator și verificare a exporturilor pe dispozitiv. |
| Bluetooth JBD | Folosește pluginul existent cu suport iOS; validarea necesită iPhone și BMS. |
| Alegerea bateriei | Scanare Bluetooth și selectarea dispozitivului; ID-ul Apple este păstrat ca identificator opac. |
| QR cu MAC | Conectarea prin MAC este disponibilă pe Android. Pe iPhone se explică alegerea din lista Bluetooth. Nu se ghicește corespondența MAC–UUID. |
| Parametri și Service | Cod comun, cu parolă și copii înainte de scriere; se testează întâi citirile, apoi comenzile aprobate. |
| Notificări / monitorizare în fundal | Comenzile sunt dezactivate pe iOS. Această etapă oferă monitorizare cu aplicația deschisă. |
| Acces la distanță | iPhone-ul poate fi vizualizator prin HTTPS. Publicarea ca gateway rămâne disponibilă pe Android. |
| Actualizări | iOS nu verifică, descarcă sau instalează APK-uri. Distribuirea viitoare se configurează prin TestFlight/App Store. |

iOS nu expune MAC-ul Bluetooth în locul ID-ului CoreBluetooth. Pentru asociere QR
va trebui să confirmăm dacă modelul JBD transmite un identificator verificabil
în reclamă sau în datele sale. Dacă nu există unul, rămâne alegerea explicită din
listă și denumirea bateriei. Copiile asociate unui MAC Android nu se restaurează
automat peste o baterie identificată diferit de iOS.

## Prima verificare pe Mac

Pentru dezvoltare locală sunt necesare un Mac, Xcode cu SDK/simulator iOS,
Flutter, Ruby cu Bundler **4.1.2** și Python 3. CocoaPods este instalat local prin
Gemfile. Pentru Bluetooth este necesar un iPhone real,
cu bateria în apropiere; simulatorul nu validează comunicația BLE.

Toolchain-ul existent este Flutter **3.24.4** / Dart **3.5.4**. Fluxul de verificare
inițial folosește Xcode **16.4**, fără semnare. Acesta verifică pregătirea pentru
dezvoltare; înainte de TestFlight/App Store trebuie făcută separat actualizarea
și verificarea Flutter/pluginurilor cu SDK-ul cerut atunci de Apple.
`app/ios/Gemfile` fixează CocoaPods **1.16.2** și Xcodeproj **1.27.0**;
scriptul instalează aceste unelte prin Bundler în `.tools/ios-bundle` și le
folosește numai pentru acest proiect, inclusiv în procesele pornite de Flutter.

Scannerul fixat la `mobile_scanner 5.2.3` depinde pe iOS de Google ML Kit 6,
care nu oferă simulator arm64. Verificarea inițială folosește un runner **Mac Intel**
(`macos-15-intel`), iar build-ul pentru iPhone folosește arm64. Pe un Mac Apple
Silicon, pentru această combinație de dependențe se pregătește build-ul pentru
dispozitiv; suportul simulatorului nativ cere actualizarea scannerului/toolchain-ului.
Aceasta trebuie inclusă în etapa de modernizare înainte de distribuție.
Configurațiile Flutter păstrează explicit excluderea arm64 **numai pentru simulator**,
după setările generate de Flutter, pentru a construi aplicația și Pods cu aceleași
arhitecturi. Build-ul pentru iPhone păstrează arm64.

Din rădăcina depozitului:

```bash
python3 tools/check_ios_project.py
bash tools/build_ios.sh --simulator
bash tools/build_ios.sh --device
```

Prima comandă verifică numai fișierele statice și rulează și pe Windows/Linux.
Scriptul de build verifică uneltele, dependențele blocate, analiza Dart și testele
de separare a platformelor, apoi compilează. `--device` produce cod pentru iPhone
**fără semnare**, care nu se poate instala direct. Scriptul nu publică nimic.

Workflow-ul `iOS development checks (unsigned)` din `.github/workflows/ios.yml`
poate verifica pe un runner macOS simulatorul și compilarea pentru dispozitiv.
Nu folosește secrete Apple și nu încarcă aplicația în TestFlight/App Store.
Testele complete ale aplicației și serverului rămân în fluxul Android existent.

După generarea dependențelor, deschide `app/ios/Runner.xcworkspace` în Xcode,
nu doar fișierul `.xcodeproj`. Selectează echipa Apple în Signing & Capabilities
pentru instalarea pe un iPhone. Nu adăuga în Git certificate, chei sau profile;
extensiile lor sunt excluse. `Podfile.lock`, `Gemfile.lock` și integrarea Pods din
proiectul Xcode provin din compilarea macOS reușită și sunt păstrate în Git.
CI folosește lockfile-urile fără actualizarea automată a dependențelor Ruby.

## Ce urmează înainte de o versiune pentru utilizatori

1. Confirmarea unui build nativ și pornirea în simulator: demo, navigare, SafeArea,
   text mărit, temă, rotire și partajare pe iPhone/iPad.
2. Pe iPhone + BMS: permisiuni acceptate/refuzate, Bluetooth oprit/pornit, prima
   conectare, UUID salvat, reconectare, celule, temperaturi și comparație cu Android.
3. Verificarea Keychain și parolei Service după repornire/actualizare, blocarea la
   trecerea în fundal, copiile și restaurarea doar pe bateria corectă.
4. Verificarea scrierilor autorizate, a recitirii și a întreruperii conexiunii.
5. Asocierea QR numai după confirmarea identificatorului transmis de BMS.
6. Implementarea separată a notificărilor și a ciclului BLE în fundal pe iOS,
   cu state restoration și testarea suspendării; un serviciu Android nu se transferă.
7. Alegerea contului Apple al proprietarului, înregistrarea Bundle ID-ului,
   certificate, provisioning, actualizarea toolchain-ului pentru cerințele Apple,
   verificarea confidențialității și distribuție TestFlight pentru testeri.

Nu sunt necesare conturi Expo pentru acești pași. Contul Apple Developer Program
este necesar pentru distribuirea prin TestFlight/App Store; nu este configurat aici.

## Documentație

- [Configurarea iOS pentru Flutter](https://docs.flutter.dev/platform-integration/ios/setup)
- [Build și distribuire Flutter iOS](https://docs.flutter.dev/deployment/ios)
- [FlutterBluePlus folosit în proiect](https://pub.dev/packages/flutter_blue_plus/versions/1.34.5)
- [Scannerul folosit în proiect](https://pub.dev/packages/mobile_scanner/versions/5.2.3)
- [Stocarea securizată folosită în proiect](https://pub.dev/packages/flutter_secure_storage/versions/9.2.2)
- [Limitări ML Kit pentru simulatoare iOS](https://developers.google.com/ml-kit/known-issues)

Resursele de marcă se regenerează cu `python tools/prepare_ios_assets.py`
(necesită Pillow). Nu afectează resursele Android.
