# Monitorizare RONIC la distanță

Server pentru instantanee ale bateriilor; nu expune comenzi de scriere, MOS, parametri sau parola Service. Nu este necesar un cont Xiaoxiang. Este separat de actualizările APK de pe GitHub.

## Echipamente

Un telefon Android dedicat rămâne în raza Bluetooth a bateriilor, alimentat și conectat la internet prin Wi-Fi sau date mobile. Pe el rulează aplicația Ronic Battery Manager și monitorizarea în fundal. Telefonul de vizualizare poate fi oriunde, cu acces la internet. Sistemul de operare poate opri aplicația: serviciul persistent nu oferă repornire după reboot sau după oprirea forțată. Oprirea gateway-ului trebuie să se vadă ca date neactuale pe celălalt telefon.

Serverul poate fi instalat pe un VPS sau mini-PC cu Docker Compose și un domeniu care indică spre el. Porturile publice 80/443 trebuie să ajungă la Caddy; portul intern 8000 nu se publică. Caddy gestionează HTTPS. Un mini-PC fără Android nu înlocuiește încă telefonul gateway: clientul BLE din această versiune este în aplicația Android.

## Instalare

Descarcă **Ronic-Monitor-Server-<versiune>.zip** din [GitHub Releases](https://github.com/minuteoneminute/jbd-control/releases/latest) și dezarhivează-l. Arhiva include sursa, configurația Docker/HTTPS, exemplul de domeniu și instrucțiunile; cheile și datele bateriilor se creează doar la instalare. Fișierul `PACKAGE.json` identifică versiunea și commit-ul sursă. `SHA256SUMS.txt` din aceeași versiune include și arhiva serverului.

În folderul dezarhivat (sau în directorul `server` dacă ai clonat depozitul), cu Python 3 disponibil:

```sh
python3 create_config.py private/ronic.json --gateway ronic-1
```

Fișierul generat conține două chei aleatorii diferite: `gateways.ronic-1.writeToken` pentru publicare și `viewers[0].token` pentru vizualizare. Nu îl publica, nu îl trimite în rapoarte și limitează accesul local la administratorul serverului. Generatorul refuză suprascrierea unui fișier existent și, pe Linux, creează directorul nou cu permisiuni 700 și fișierul cu 600. Fișierul trebuie să poată fi citit de UID 10001 în container; păstrează directorul privat inaccesibil altor utilizatori ai gazdei.

Pe Linux, ca administrator, poți seta `chmod 700 private`, `chown 10001:10001 private/ronic.json` și `chmod 600 private/ronic.json`. Fișierul este montat individual în container, iar directorul privat rămâne protejat pe gazdă. Pe Windows configurează permisiunile NTFS ale directorului privat pentru administratorul instalării.

Copiază `.env.example` în `.env` și scrie domeniul real:

```text
RONIC_DOMAIN=monitor.exemplu.ro
```

Pornește serverul:

```sh
docker compose up -d --build
docker compose logs --tail=50
```

Acesta este un pas de instalare pe serverul ales, nu este făcut automat prin instalarea APK-ului. Datele sunt într-un volum SQLite `readings`; cheile nu sunt în baza de date. Pentru copii de siguranță folosește un backup SQLite consistent și păstrează separat fișierul privat. Nu publica endpoint-ul API direct prin HTTP. Datele bateriilor sunt returnate cu `Cache-Control: no-store`; jurnalizarea acceselor Uvicorn este dezactivată și antetul Authorization nu trebuie adăugat în jurnalele proxy-ului.

## Configurarea telefoanelor

1. Gateway: conectează pe rând fiecare baterie prin Bluetooth/QR ca să fie salvată. În **Control → Monitorizare → Panou cu mai multe baterii**, bifează bateriile și activează **Continuă în fundal**. Se reține selecția pentru următoarea pornire a aplicației; monitorizarea în fundal se activează din nou explicit după repornire.
2. În **Control → Monitorizare → Monitorizare la distanță → Configurează conexiunea**, introdu `https://domeniul-tău`, bifează publicarea, introdu ID-ul `ronic-1` și cheia de publicare. La salvare autorizezi transmiterea bateriilor bifate. Datele demo ale paginii de control nu sunt publicate.
3. Pe telefonul de vizualizare introdu aceeași adresă, bifează vizualizarea și introdu numai cheia de vizualizare. Nu este necesară conexiune Bluetooth la baterii.

Aplicația publică/reîmprospătează aproximativ la 15 secunde. Cheile sunt salvate în stocarea securizată Android, separat de parola Service. Nu sunt acceptate redirecționări HTTP sau chei în URL. Telefonul de vizualizare nu poate trimite comenzi BMS.

## Date și limite

Se trimit ID-ul/MAC-ul, numele, modelul și ultima măsurătoare: tensiune, curent, SOC, capacități raportate, cicluri, celule, temperaturi, alarme, MOS și firmware. Nu se trimit istoricul complet, copiile de configurație, fișele Service, diagnosticul brut sau parolele Service. Serverul păstrează doar ultimul instantaneu al fiecărui gateway, fără istoric. Statisticile zilnice și PDF-urile sunt locale pe telefonul care a înregistrat datele.

Gateway-ul este declarat neactual dacă serverul nu primește date de peste 60 s; citirea este neactuală dacă măsurătoarea are peste 210 s sau conexiunea BMS este oprită. Limita permite intervalul de citire de 180 s plus 30 s de toleranță; gateway-ul continuă sincronizarea la 15 s. Aplicația de vizualizare ține cont și de ultima ei sincronizare. Ceasul gateway-ului trebuie să fie corect; măsurătorile cu peste 2 minute în viitor sunt respinse. Nu se completează golurile cu date inventate.

Oprirea publicării lasă ultimul instantaneu pe server, care va deveni neactual. Pentru eliminarea datelor publicate: debifează toate bateriile, publică instantaneul gol, apoi oprește publicarea. Revocarea unei chei se face prin schimbarea ei în configurația privată și repornirea API-ului. Pentru mai mulți clienți, creează ID-uri/chei de gateway separate și limitează lista `gateways` a fiecărei chei de vizualizare.

Sunt permise maximum 32 baterii într-un instantaneu; APK-ul limitează conexiunile simultane la 4, inclusiv cea folosită pentru control. Limita reală depinde de telefon și BMS. Nu au fost încă validate simultan baterii fizice în acest mediu și nu a fost instalat un server public pentru utilizator. Alertele sunt locale pe gateway; nu există încă un serviciu push care să notifice un telefon de vizualizare închis.

## Verificări

```sh
python3 -m pip install -r requirements-test.txt
python3 -m unittest discover -p 'test_*.py'
```

Testul Flutter `remote_server_e2e_test.dart` pornește un server local real și verifică publicarea/vizualizarea unor date JBD simulate. Setează `RONIC_SERVER_PYTHON` la executabilul Python cu dependențele serverului instalate, apoi rulează `flutter test` din `app`. Pipeline-ul GitHub rulează și acest test.
