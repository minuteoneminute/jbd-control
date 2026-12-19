Modul Service are parola implicită **000000** (exact șase zerouri). La prima utilizare se cere această parolă; nu se mai oferă alegerea unei parole fără autentificare.

Editarea, scrierea și restaurarea parametrilor BMS necesită deblocare Service. Citirea și exportul rămân disponibile fără deblocare. Schimbarea parolei necesită parola curentă; sunt acceptate parole noi de minimum 6 caractere.

Parolele deja salvate în versiunile anterioare rămân valabile la actualizare. Dacă nu există o parolă salvată, se pregătește automat cea implicită. Sesiunea se blochează în fundal și după cel mult 15 minute.

Actualizarea păstrează datele locale, copiile configurațiilor, sigla RONIC și pictograma din favicon.png. Dacă parola implicită nu poate fi pregătită în stocarea securizată, aplicația nu permite deblocarea sau scrierea parametrilor.
