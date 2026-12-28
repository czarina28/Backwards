# BACKWARDS Web-Beta (Deutsch)

Kostenloser, eigenständiger Teststand für Windows, iPhone, Android und andere moderne Browser. Die native iOS-App bleibt vollständig in ihrem bisherigen Verzeichnis. Diese Beta enthält keine Abrechnung, kein Benutzerkonto, keinen Server und keine externen Analyse-Dienste. Sie ist öffentlich zugänglich, sobald GitHub Pages veröffentlicht wurde.

## GitHub Pages

1. Im Repository **Settings → Pages → Build and deployment → Source** auf **GitHub Actions** stellen und speichern.
2. Unter Actions den Workflow **Web-Beta testen und veröffentlichen** auswählen. **Run workflow** auf dem Branch `main` klicken, falls er nicht bereits beim Commit läuft.
3. Der Test muss erfolgreich sein. Danach veröffentlicht der Workflow ausschließlich das Verzeichnis `web/`, einschließlich des vorhandenen App-Icons. Der iOS-Quellcode wird nicht veröffentlicht.
4. Den Link aus dem Deployment unter **Settings → Pages** bzw. aus dem Workflow übernehmen. Erwartet: https://czarina28.github.io/Backwards/ (Groß-/Kleinschreibung beachten).

Ein privates Repository erfordert für GitHub Pages einen entsprechenden kostenpflichtigen GitHub-Tarif. Die veröffentlichte Website ist öffentlich; der private Quellcode bleibt privat. Wenn GitHub Pages nicht verfügbar ist, können die statischen Dateien auf einem vorhandenen HTTPS-VPS veröffentlicht werden. Das Repository muss nicht öffentlich gemacht werden.

## Lokal starten

Auf Windows im geklonten Repository (PowerShell):
```powershell
Copy-Item Backwards/Assets.xcassets/AppIcon.appiconset/AppIcon.png web/icon.png
python -m http.server 8765 --directory web
```
Dann http://localhost:8765/ öffnen. Die Mikrofon-API benötigt HTTPS oder localhost; ein normaler unverschlüsselter LAN-Link funktioniert nicht.

## Spiel

Solo, Party (2–6 Personen), 104 rotierende deutsche Wochenaufgaben, normale und verlangsamte Wiedergabe. Bewertungen sind Selbsteinschätzungen. Aufnahmen maximal 15 Sekunden; die Anzahl der Runden ist unbegrenzt. Der Spielverlauf ist optional, lokal und enthält keine Audioaufnahmen. Audio bleibt im Arbeitsspeicher. Eine neue Runde, ein Seitenneustart oder „Runde verwerfen“ löscht die Aufnahmen.

## Beta-Checkliste

- Auf iPhone Safari und Android Chrome ausprobieren, Mikrofon erlauben und ablehnen.
- Original aufnehmen, rückwärts abspielen, nachsprechen, umdrehen und vergleichen.
- Party-Spiel und Wochenaufgabe ausprobieren; Verlauf ein-/ausschalten und löschen.
- Testen, ob das Spiel nach einem Anruf oder Wechsel in eine andere App sauber weiterläuft.
- Keine Zahlungsdaten eingeben: Es handelt sich um eine kostenlose Beta. Bei der späteren iOS-Version wird die StoreKit-Abrechnung auf Deutsch eingerichtet.

## Automatisierte Tests

Der Workflow verwendet Chromium mit einem simulierten Mikrofon. Er testet Audio-Puffer-Umkehrung, Aufnahme und Wiedergabe, Nachsprechen, Party-Punkte, Verlauf und Wochenaufgabe. Das ersetzt keine Tests auf einem physischen iPhone.
