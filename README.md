# JBD Control

Aplicație Android pentru monitorizarea și controlul BMS-urilor JBD, cu interfață în română.

**[Descarcă ultimul APK](https://github.com/minuteoneminute/jbd-control/releases/latest)**

Monitorizare baterie și celule, temperaturi, alarme, grafice, istoric local, CSV, comenzi MOS și parametri V12. Comenzile sunt confirmate prin recitire. Compatibilitatea exactă depinde de firmware-ul BMS și trebuie verificată pe bateria reală.

## Actualizări

Aplicația verifică automat GitHub Releases, cel mult o dată la 8 ore. Poți verifica manual în **Control → Aplicație → Verifică acum**. Actualizarea se descarcă prin HTTPS, se verifică dimensiunea și SHA-256, apoi Android verifică identificatorul, versiunea și semnătura APK-ului. Instalarea cere confirmarea standard Android. Nu există token GitHub în aplicație și nu sunt încărcate datele bateriei.

Versiunea inițială 1.0.0 nu avea mecanism de actualizare: instalează o singură dată APK-ul nou peste ea. Datele se păstrează, deoarece identificatorul și cheia de semnare sunt aceleași.

## Publicare automată

Orice push pe `main`, după verificări și teste, generează un APK semnat și o versiune GitHub Release. Dacă între timp ajunge un commit nou, compilarea veche nu se publică; următoarea rulare publică versiunea curentă din `main`. Workflow-ul atribuie `1.0.<numărul rulării>` și un cod de versiune crescător; numerele pot avea pauze. Release-ul se pregătește ca draft și se publică numai după încărcarea APK-ului și a manifestului `update.json`. O versiune deja publicată nu este înlocuită la rerularea aceluiași workflow.

Cheia și parolele de semnare sunt păstrate numai în GitHub Actions Secrets și în fișierele private locale. Nu sunt în istoricul Git. Pull request-urile rulează verificări fără acces la cheia de semnare.

## Probleme la conectare

Închide conexiunea din Xiaoxiang înainte de conectare. Aplicația nu solicită mărirea MTU și încearcă, la prima citire, cele două moduri de scriere GATT disponibile. Dacă BMS-ul nu răspunde, folosește **Exportă diagnosticul** din mesajul de eroare. Raportul include serviciile, proprietățile caracteristicilor, cererile și numărul/tipul răspunsurilor; nu presupune automat că lipsa răspunsului înseamnă autentificare.

Nu este necesară desfacerea bateriei. Nu sunt implementate ocolirea autentificării, credențiale ascunse sau actualizări de firmware.

## Dezvoltare

Codul Flutter este în [`app`](app). Instrucțiunile de compilare și protocol sunt în [`app/README.md`](app/README.md). Toolchain: Flutter 3.24.4, Dart 3.5.4, JDK 17, Android SDK 35. Cheia originală este necesară pentru actualizări instalabile peste APK-urile existente.
