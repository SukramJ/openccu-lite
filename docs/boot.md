# Start, Update und Recovery

*Deutsch — die englische Fassung ist [boot.en.md](boot.en.md).*

Wie openccu-lite startet, wie sich der Start in der Weboberfläche verfolgen und beeinflussen lässt, was das
Recovery-System ist und was bei einem Update in welcher Reihenfolge passiert.

**Inhalt:** [Der Systemstart](#der-systemstart) · [In der Weboberfläche](#in-der-weboberfläche) ·
[Das Recovery-System](#das-recovery-system) · [Das Update](#das-update)

## Der Systemstart

### Vom Einschalten bis zum Kernel

Jedes Image hat drei Partitionen: die **Boot-Partition** mit dem Bootloader, dem Kernel und dem Recovery-System, die
**Systempartition** (schreibgeschützt eingehängt) und die **Benutzerpartition** `/usr/local` mit Einstellungen,
Anlernungen, Addons und Sicherungen.

- **Raspberry Pi 3 und 4:** Die Firmware des Pi (beim Pi 4 aus dem Bootloader im EEPROM) lädt U-Boot von der
  Boot-Partition. U-Boot startet das **Recovery-System**, wenn die Taste am Funkmodul RPI-RF-MOD gedrückt ist, wenn auf
  der Benutzerpartition die Datei `.recoveryMode` liegt oder wenn auf der Systempartition kein Kernel ist; sonst den
  Kernel der Systempartition.
- **Virtuelle Maschine:** BIOS oder UEFI starten GRUB. Sein Menü hat zwei Einträge, `OpenCCU` und `OpenCCU-recovery`,
  und wartet fünf Sekunden. Voreingestellt ist das Recovery-System unter denselben Bedingungen wie beim Pi
  (`.recoveryMode`, kein Kernel), sonst das System.

Der Kernel startet systemd. Auf einem Bildschirm zeigt das System seinen Start mit einem Fortschrittsbalken und am Ende
Version und Adresse der Weboberfläche.

### Units statt Startscripts

Jeder Dienst ist eine systemd-Unit, die sagt, wonach sie startet. Es gibt keine nummerierte Kette von Startscripts, in
der jedes Script auf das vorige wartet: Was nicht voneinander abhängt, startet gleichzeitig. Die Reihenfolge, auf die es
ankommt:

1. **Dateisysteme und Vorbereitung:** die Benutzerpartition, das Journal, die Kennung des Systems; eine vorgemerkte
   Wiederherstellung oder ein Zurücksetzen auf Werkseinstellungen; dann die eigenen Änderungen an Units aus der
   Weboberfläche (siehe [Units bearbeiten](#units-bearbeiten)). Sie gelten also schon beim ersten Start der Dienste.
2. **Die Funkmodulerkennung** sucht die Funkmodule und entscheidet, welcher Schnittstellenprozess welches Modul bedient
   ([Funkmodule und multimacd](radio.md)). Sie wartet nicht auf das Netzwerk; nur ein Funkmodul im LAN (HB-RF-ETH)
   wartet selbst, bis seine Adresse erreichbar ist. Ein Schnittstellenprozess, den dieses System nicht braucht, wird
   übersprungen, nicht als Fehler gemeldet.
3. **Die Schnittstellenprozesse:** `multimacd`, danach `rfd` (BidCos-RF) und `hmipserver` (HmIP-RF und die virtuellen
   Geräte); `hs485d` (Wired) unabhängig davon. `rfd` und `hmipserver` gelten erst als gestartet, wenn sie
   bereit sind, der HMIPServer erst, wenn seine Schnittstellen antworten.
4. **Weboberfläche:** Der Webserver und occulited, der Systemdienst hinter der Weboberfläche, starten nach dem Netzwerk
   und **gleichzeitig mit den Schnittstellenprozessen**. Die Weboberfläche ist deshalb da, während der HMIPServer noch
   lädt; solange occulited noch nicht antwortet, zeigt der Webserver eine Seite, die auf ihn wartet.
5. **Addons:** Jedes Addon hat eine eigene Unit, `addon-<name>`. Addons starten **nebeneinander**, nicht eines nach
   dem anderen; ein langsames Addon hält die anderen nicht auf. Ein Addon wartet auf die Schnittstellen, die es braucht
   (ohne Angabe auf `rfd` und `hmipserver`). Eines, das mit noch nicht bereiten Schnittstellen umgehen kann, startet
   auf Wunsch vor ihnen; eine Startverzögerung lässt Addons nacheinander statt im selben Moment verbinden (Seite
   *Zusatzsoftware*, *Start der Zusatzsoftware*).
6. **Zum Schluss** stehen Version und Adresse auf dem Bildschirm und auf der Konsole.

Welche Unit wann begann, wann sie bereit war und worauf sie gewartet hat, zeigt der
[Startablauf](#startablauf).

### Wenn ein Dienst hängt oder ausfällt

- **Jede Unit hat eine Höchstdauer für ihren Start.** Hängt ein Dienst, bricht systemd den Start nach dieser Zeit ab;
  die Units, die nicht auf ihn warten, sind längst gestartet. Der HMIPServer etwa darf bis zu sieben Minuten
  brauchen.
- **Ausgefallene Kerndienste werden neu gestartet,** zuerst nach zwei Sekunden, dann in immer längeren Abständen bis zu
  fünf Minuten, ohne aufzugeben.
- **Eine Schleife wird gemeldet:** Startet ein Dienst immer wieder neu, ohne zu laufen, steht auf der Statusseite die
  Warnung „Scheitert immer wieder und wird neu gestartet“, und die Statusleuchte des RPI-RF-MOD zeigt einen Ausfall.
  Bei Addons ebenso, dazu Warnungen für ein Addon, das fehlgeschlagen ist oder dessen Programm sich beendet hat.
  Scheitert occulited selbst immer wieder, sagt es die Warteseite des Webservers.
- **Während des Starts** zeigt die Statusseite eine Schnittstelle, deren Prozess noch startet, als „Startet“ mit der
  Zeit seit dem Beginn, nicht als ausgefallen. Die Statusleuchte blinkt dann doppelt magenta über ihrer normalen Farbe.
- **Der HMIPServer** kann beim Start hängen bleiben, ohne dass seine virtuellen Geräte erreichbar werden. Das System
  prüft das kurz nach dem Start und startet ihn in diesem Fall neu, wenige Male je Systemstart.
- **Der Hardware-Watchdog** wird von systemd versorgt: Hängt das ganze System, setzt er es zurück.
- War das System vor dem Start nicht sauber heruntergefahren (Stromausfall, Reset), sagt das eine Warnung auf der
  Statusseite.

## In der Weboberfläche

### Dienste

*System → Dienste* ([im Rundgang](walkthrough/README.md#dienste)) listet die Units mit Status, Benutzer, Speicher,
CPU und Laufzeit. Der Status sagt, was systemd über die Unit weiß: „Läuft“, „Startet“ mit der Zeit seit dem Beginn,
„Abgeschlossen“ (ein einmaliger Schritt), „Übersprungen · Bedingung nicht erfüllt“ (auf diesem System nicht nötig, etwa
`hs485d` ohne Wired), „Fehlgeschlagen“. „Systemdienste ausblenden“ und „occu-Dienste ausblenden“ blenden die Units des
Betriebssystems und die vorbereitenden Schritte aus; ein Suchbegriff durchsucht alle.

Je Dienst: Starten, Stoppen, Neu starten und sein Protokoll. Das Menü „…“ bietet „Unit bearbeiten…“ und „Deaktivieren“
bzw. „Aktivieren“; ein deaktivierter Dienst bleibt auch nach einem Neustart des Systems aus. Bei Addons wählt es
außerdem, ob das Addon unter einem eigenen Benutzer oder als root läuft. Darunter die **Zeitpläne** (systemd-Timer):
ihre nächsten und letzten Läufe, „Ausführen“, und eigene Zeitpläne mit „Neuer Zeitplan…“.

### Units bearbeiten

„Unit bearbeiten…“ öffnet links die **wirksame Unit**, wie `systemctl cat` sie zeigt, und rechts den **Override**.
Die Systempartition ist schreibgeschützt, deshalb wird nicht die Unit selbst geändert, sondern ein Drop-in darüber:

- „Override speichern“ legt ihn auf der Benutzerpartition ab (`/usr/local/etc/occulite/unit-overrides/<unit>.conf`)
  und lädt systemd neu. Er gilt ab dem nächsten Start des Dienstes; die Seite sagt, welcher neu zu starten ist.
- Bei jedem Systemstart wird er angewendet, bevor die Dienste starten. Ein Update bringt neue Units mit, und der
  Override gilt weiter darüber.
- Ein Drop-in ergänzt oder überschreibt Einträge, löschen kann er sie nicht. Eine Liste wie `ExecStart=` ersetzt man
  mit einem leeren `ExecStart=` und danach dem neuen Wert.
- „Override entfernen“ stellt die mitgelieferte Unit wieder her.

Ein Beispiel, das dem HMIPServer mehr Zeit für seinen Start gibt:

```ini
[Service]
TimeoutStartSec=600
```

### Startablauf

Unter den Zeitplänen klappt der **Startablauf** auf ([im Rundgang](walkthrough/README.md#startablauf)). Er zeigt für
jede Unit des Systemstarts, wann sie begann und wann sie bereit war, als Balken auf einer Zeitachse ab dem Einschalten
oder als Liste. Oben stehen die Dauer von Kernel und Userspace, wann der Start abgeschlossen war und die langsamste
Unit.

- **Systemstart:** dieser oder ein früherer; die Liste nennt zu jedem früheren seine Dauer.
- **Mit dem vorigen Systemstart vergleichen:** je Unit der Unterschied im Beginn und in der Dauer.
- **Kritische Kette:** die Units, auf die der Start nacheinander gewartet hat.
- **Units unter 10 ms ausblenden**, **Nur Dienste**, eine Suche, Zoom und **Exportieren** (Diagramm als SVG, Daten als
  JSON).
- **Je Unit:** Beginn, Dauer, worauf sie wartete, was danach startete, und das Log dieser Unit in diesem Systemstart.

Units, die erst nach dem Start liefen (Zeitpläne, ein Neustart von Hand), stehen in einer Zeile darüber und nicht im
Diagramm.

### Protokoll

*System → Protokoll* ([im Rundgang](walkthrough/README.md#protokoll)) zeigt das Journal, filterbar nach Unit,
Schwere, Zeit und mehr. Über „Systemstart“ lässt sich auf den laufenden Start beschränken. Frühere Systemstarts gibt
es nur, wenn das Journal dauerhaft gespeichert wird; ab Werk liegt es im Arbeitsspeicher (Einstellungen im Zahnrad
der Seite). Das Protokoll einer Installation aus dem Recovery-System übernimmt das System beim nächsten Start in sein
Journal.

## Das Recovery-System

Ein kleines eigenes System auf der Boot-Partition, das ganz im Arbeitsspeicher läuft und die Systempartition nicht
braucht. Es installiert Updates und ist der Weg zur Reparatur, wenn das System selbst nicht mehr startet.

**Hinein:**
- in der Weboberfläche über den Knopf ganz rechts in der Kopfzeile: „In das Recovery-System neu starten“. Ist ein
  Update bereitgestellt, wird es dort nicht angeboten (das Recovery-System würde es installieren);
- auf einem Raspberry Pi mit RPI-RF-MOD: die Taste am Funkmodul beim Einstecken der Stromversorgung gedrückt halten,
  auch wenn das System nicht mehr startet; im laufenden System kann ein langer Druck auf die Taste ins Recovery-System
  neu starten (Seite *Hardware*);
- in einer VM: im GRUB-Menü `OpenCCU-recovery` wählen;
- von selbst, wenn die Systempartition keinen Kernel hat.

**Erreichbar** ist es unter `http://<IP-Adresse des Systems>/` (über HTTPS nur, wenn das Zertifikat des Systems
dafür taugt). Die Weboberfläche verlinkt es mit dieser Adresse; ein Browser, der sich HSTS für den Namen des Systems
merkt, öffnet es unter dem Namen nicht. Solange das System im Recovery-System ist, zeigt eine noch offene Seite der
Weboberfläche das an, bei einem Update mit dem Fortschritt, und kehrt von selbst zurück, wenn das System wieder da ist.
Die Statusleuchte des RPI-RF-MOD zeigt Magenta.

**Es bietet** (die Seite ist englisch): *Recovery/Update Firmware* (eine Update-Datei hochladen und installieren),
*Create Backup* und *Restore Backup*, *Check+Repair Storage* (Dateisysteme prüfen, die Geschwindigkeit des
Datenträgers messen), *Clone System* (auf einen anderen Datenträger), *Factory Reset*, *Reset Network Settings*,
*Reset Admin Passwords* (jedes Administratorkonto der Weboberfläche kehrt zum ersten Start zurück und bekommt ein neues
Passwort; die Statusseite meldet das eine Woche lang), *Safe Mode Reboot* (ohne Addons), *Normal Reboot* und *Info*.

**Hinaus:** mit *Normal Reboot*. Das Recovery-System entfernt `.recoveryMode` schon beim eigenen Start, so dass der
nächste Neustart wieder das System startet. Nach einem Update startet es von selbst neu.

## Das Update

Auf der Seite *Updates* ([im Rundgang](walkthrough/README.md#updates)), per SSH mit `occulited update` oder über die
HTTP-API ([Updates aus einer Pipeline](update-pipeline.de.md)). Alle drei gehen denselben Weg. Welche Updates nötig
sind: [Empfehlungen](recommendations.de.md#updates).

**1. Prüfen und herunterladen.** „Jetzt prüfen“ fragt die Releases des Update-Kanals ab und zeigt die
Versionshinweise. „Herunterladen und bereitstellen“ lädt das Release von GitHub und vergleicht es mit seiner
veröffentlichten SHA-256-Prüfsumme; „Hochladen“ nimmt eine eigene Datei. „Herunterladen und installieren“ erledigt den
Download und die Schritte 2 und 3 in einem Zug: Es fragt einmal, vor dem Download, und startet in die Installation,
sobald die Datei geprüft ist. Schlägt der Download oder die Prüfung fehl, bleibt es dort mit dem Grund stehen, und
nichts startet neu.

**2. Vollständig prüfen, solange das System läuft.** Die bereitgestellte Datei wird ganz gelesen, wie das
Recovery-System sie lesen wird: ob sich das Archiv bis zum Ende lesen lässt, ob jede Datei darin zu ihrer mitgelieferten
Prüfsumme passt, ob das Image für diese Hardware ist und seine Boot-Partition zu der des Systems passt, und ob genug
Platz ist. Ein Download, der nicht zu seiner veröffentlichten Prüfsumme passt, wird schon vorher abgelehnt, sobald er
angekommen ist. Die Seite zeigt dabei den Fortschritt und danach „Geprüft: Die Datei ist vollständig und passt zu ihren
Prüfsummen“ mit der Version im Image. Was das Recovery-System ablehnen würde, wird jetzt abgelehnt: Die Datei wird
entfernt, nichts startet neu.

**3. Neu starten und installieren.** Die Rückfrage nennt eine ältere oder dieselbe Version ausdrücklich. Wurde die
Datei seit der Prüfung geändert oder occulited neu gestartet, wird sie vorher noch einmal ganz gelesen. Das System
notiert, was es nach dem Update erwartet, hinterlässt dem Recovery-System einen Vermerk, welche Datei es geprüft hat
und welche Prüfsumme sie hat, und startet ins Recovery-System. Vorher wird eine Sicherung auf allen aktiven
Sicherungszielen angelegt: auf der Seite *Updates* mit „Vorher sichern“ in der Rückfrage (eingeschaltet, solange ein
Sicherungsziel aktiv ist), per SSH mit `occulited update install` (`--no-backup` lässt sie aus). Die Installation
beginnt, sobald mindestens ein Ziel die neue Sicherung hat; hat sie keines, wird nichts installiert.

**4. Schreiben im Recovery-System.** Eine Seite der Weboberfläche, die offen bleibt, zeigt jeden Schritt mit Balken
und auf Wunsch die Ausgabe der Installation.
- Ein Release-Archiv (`.zip`) wird **direkt aus dem Archiv** geschrieben, nicht erst entpackt: weniger
  Schreibzugriffe auf die SD-Karte und kaum zusätzlicher Platz. Andere Dateien werden wie bisher erst entpackt.
- Bevor etwas geschrieben wird, berechnet das Recovery-System die Prüfsumme des Archivs. Ist es die, die das laufende
  System für die in Schritt 2 vollständig geprüfte Datei vermerkt hat, dann ist das Archiv diese Datei, ihr Image ist
  schon gegen seine Prüfsumme geprüft, und es wird vor dem Schreiben nicht ein zweites Mal durchgelesen. Ohne einen solchen Vermerk, oder wenn er nicht zur Datei passt - ein Upload auf
  der eigenen Seite des Recovery-Systems, eine geänderte Datei -, wird wie bisher zuerst das ganze Image einmal gegen
  seine Prüfsumme gelesen.
- Während das Image geschrieben wird, wird seine Prüfsumme in jedem Fall mit der im Archiv verglichen.
- Zuerst die Systempartition, danach die Boot-Partition. Das Recovery-System liegt auf der Boot-Partition: Bricht das
  Schreiben der Systempartition ab, ist es noch unverändert da.
- Das Archiv bleibt auf der Benutzerpartition liegen, bis das neue System gestartet ist.
- Das Protokoll nennt die Schreibrate des Datenträgers.

**5. Wenn etwas schiefgeht.**
- **Abgelehnt, bevor etwas geschrieben wurde** (Datei, Prüfsumme, Hardware, Platz): Das alte System startet wieder,
  der Grund steht im Protokoll.
- **Schreiben begonnen und abgebrochen:** Das halb geschriebene System wird nicht gestartet. Das Recovery-System
  versucht es sofort ein zweites Mal aus dem Archiv. Scheitert auch das, wartet es auf seiner Seite: was passiert ist,
  welche Partition, die Fehlermeldung, „Erneut installieren“ und „Eine andere Update-Datei hochladen“. Ein Aus- und
  Einschalten führt zurück auf diese Seite, ohne neuen Versuch: keine Schleife auf einer Karte, die sich nicht
  beschreiben lässt. Betraf es die Boot-Partition, warnt die Seite, das System nicht neu zu starten, bevor sie
  geschrieben ist.
- **Stromausfall während des Schreibens:** Beim nächsten Start installiert das Recovery-System erneut.

**6. Nach dem Update.** Das neue System startet; die Seite *Updates* sagt „Ein Update wurde installiert. Es wird
wenige Minuten nach dem Start geprüft“. Drei Minuten nach dem Start vergleicht das System sich mit dem, was es vor dem
Neustart notiert hat: die laufende Version und die der Boot-Partition, die Addons und ob sie laufen, die Dateien der
Funkkonfiguration und der Identität, die Einstellungen und Namen von occulited, ausgefallene Dienste und ob die Systempartition
schreibgeschützt ist. Ergebnis:
- „Update auf X erfolgreich.“
- „Das Update auf X wurde nicht installiert“, mit dem Weg zu den Meldungen des Recovery-Systems im Protokoll;
- oder was anders ist als vorher, als Liste, dazu eine Warnung auf der Statusseite, bis sie mit „OK“ bestätigt ist.

Der **Update-Verlauf** auf der Seite *Updates* behält die letzten Ergebnisse. Ein Update, das nicht über die Seite,
die API oder `occulited update` gestartet wurde (etwa direkt auf der Seite des Recovery-Systems), hat keine Erwartung und
wird nicht geprüft.
