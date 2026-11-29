# Empfehlungen

Was sich im Betrieb von openccu-lite bewährt hat: die Hardware (auch VM oder eigene Hardware), der Umstieg von
CCU3 oder OpenCCU, der Funk, der Schlüssel des HmIP-Netzes, die Updates und die Sicherungen.

- [Hardware](#hardware)
- [Umstieg von CCU3 oder OpenCCU](#umstieg-von-ccu3-oder-openccu)
- [Funk](#funk)
- [Lokaler Schlüsselmodus](#lokaler-schlüsselmodus)
- [Updates](#updates)
- [Sicherungen](#sicherungen)

## Hardware

**Am zuverlässigsten** läuft openccu-lite auf einer **originalen CCU3** oder einem **ELV „Charly“** – also einem
**Raspberry Pi 3 B (nicht 3 B+) mit [RPI-RF-MOD](https://de.elv.com/search?q=rpi-rf-mod&ms=true)** auf der GPIO-Leiste.
Das Funkmodul hängt dort ohne USB- oder Netzwerkschicht direkt am System, und der Pi 3 B stört den 868-MHz-Funk am
wenigsten.

* Gute Erfahrungen mit einem **PoE-Splitter**, ähnlich z. B. [dieser](https://de.aliexpress.com/item/1005008712707676.html). 
* **Gehäuse** für Pi und RPI-RF-MOD [„Raspberrymatic CCU3 Case Upgrade RPI-RF-MOD“](https://www.thingiverse.com/thing:4146052) von raabi91 und moclub.

openccu-lite gibt es auch als VM-Image (OVA), und dieses Image wird unterstützt: Es wird vor jeder Veröffentlichung
getestet, und Fehler darin werden behoben. Viele betreiben ihre Zentrale so, und zwar erfolgreich und stabil. Für ein
System, auf das sich das Haus verlässt, ist der Betrieb auf eigener Hardware aber die ruhigere Wahl:

* **Der Funk ist zeitkritisch.** Auf einer CCU3 oder einem Charly hängt das Funkmodul direkt an der seriellen
  Schnittstelle des Systems. In einer VM liegen dazwischen der Hypervisor und je nach Funkmodul USB-Durchreichung oder
  das Netzwerk zu einem HB-RF-ETH. Jede dieser Schichten kann kurz hängen, etwa wenn der Host ausgelastet ist, ein
  Backup läuft oder ein USB-Gerät kurz verschwindet. Bei BidCos bleibt für die Bestätigung eines Telegramms nur ein
  Zeitfenster von Millisekunden. Was zu spät kommt, wiederholt das Gerät oder meldet es als nicht erreichbar.
* **Strom und Standort sprechen nicht für die VM.** Wer die VM mit einem HB-RF-ETH betreibt, hat ohnehin ein eigenes
  Gerät mit Funkmodul im Haus. An dessen Stelle kann genauso gut ein Raspberry Pi 3 B mit RPI-RF-MOD stehen, also die
  ganze Zentrale. Der Unterschied im Stromverbrauch ist aus meiner Sicht nicht wesentlich, und der Ort, der für den Funk
  günstig ist, bleibt derselbe.
* **openccu-lite ist ein Embedded-System.** Gebaut mit Buildroot, mit schreibgeschützter Systempartition, Updates als
  komplettes Image und einem eigenen Recovery-System, ist es für den Betrieb auf einem eigenen, dedizierten Gerät
  gedacht. Das VM-Image funktioniert und wird gepflegt, aber für eine virtualisierte Umgebung ist diese Architektur
  eigentlich nicht ausgelegt.

Wer trotzdem eine VM betreibt: das Funkmodul möglichst per Netzwerk (HB-RF-ETH) oder per USB fest durchgereicht
anbinden und der VM eigene CPU-Anteile geben.

**Empfehlung: für ein Produktivsystem eigene Hardware statt einer VM.**

## Umstieg von CCU3 oder OpenCCU

**Empfehlung: Umstieg als Update über das bestehende System, mit Kopie vorher und demselben Funkmodul.**

* **Update statt Neuinstallation.** Eine CCU3 oder OpenCCU lässt sich direkt auf openccu-lite umstellen, über das
  normale Software-Update. Alles, was die Zentrale ausmacht, bleibt dabei, wo es ist: die angelernten Geräte, die
  Funkschlüssel, Namen, Räume und Gewerke. Eine Neuinstallation mit Import einer Sicherung geht auch, hat aber mehr
  Schritte, an denen etwas hängen bleiben kann.
* **Vorher klonen.** Die SD-Karte als Image sichern bzw. von der VM einen Snapshot oder Klon anlegen. Damit ist der Weg
  zurück in wenigen Minuten erledigt, ohne Wiederherstellung aus einer Sicherung
  ([wie](switching.de.md#zuerst-eine-kopie-des-ganzen-systems)). Ein Backup über die WebUI der CCU schadet trotzdem
  nie und sollte zusätzlich angelegt werden.
* **Auf demselben Funkmodul bleiben.** Die HmIP-Geräte sind an das Funkmodul gebunden. Wer beim Umstieg auf ein anderes
  Modul wechselt, muss das HmIP-Netz über einen Funkmodul-Tausch neu verschlüsseln lassen (Rekeying). Das ist ein
  eigener, fehleranfälliger Schritt, den man besser nicht mit dem Umstieg verbindet.

Die Schritte im Einzelnen: [Umstieg von einer CCU3 oder OpenCCU auf openccu-lite](umstieg.md).

## Funk

**Bei vielen Geräten: HmIP und BidCos auf getrennte Funkmodule legen.** Standardmäßig bedient das RPI-RF-MOD beide
Funkstandards, und die teilen sich dann seinen Duty Cycle. Das reicht für die meisten Installationen. Wer viele Geräte
hat und merkt, dass der Duty Cycle zum Problem wird, gibt BidCos ein zweites Funkmodul. Dann hat jeder Funkstandard
sein eigenes Modul und seinen eigenen Duty Cycle, und das RPI-RF-MOD bedient HmIP direkt, ohne multimacd.

Das ist ein Kompromiss: Das zweite Funkmodul hängt wieder per USB oder Netzwerk am System, mit genau den Schichten, die
der Abschnitt oben bei der VM nennt. Für BidCos empfehle ich ein **HM-MOD-RPI-PCB** auf einem **HB-RF-USB** (USB) oder
**HB-RF-ETH** (Netzwerk). Vorhandene HM-LGW-O-TW-W-EU (Funk-LAN-Gateway) oder HM-CFG-USB-2 (mit der Firmware von
Michael Gernoth) funktionieren ebenso, sind aber nur noch gebraucht zu bekommen.

**Raspberry Pi 4: das Ethernet auf 100 Mbit/s begrenzen.** Gigabit-Ethernet gilt auf diesem Board als mögliche
Störquelle für den 868-MHz-Funk; bei 100 Mbit/s fällt sie nach allem, was bekannt ist, geringer aus. Da eine Zentrale
die höhere Geschwindigkeit nicht braucht, empfehle ich die Begrenzung grundsätzlich: *System → Netzwerk →
Ethernet-Geschwindigkeit* von „automatisch“ auf „100 Mbit/s“. Die Schnittstelle handelt die Verbindung weiter mit dem
Switch aus, bietet aber nichts Schnelleres an.

**Empfehlung: nicht genutztes Funkprotokoll abschalten.** Wer kein BidCos-Gerät hat, stellt
*Schnittstellen → BidCos-RF* auf „Aus (nur HmIP)“. Das RPI-RF-MOD bedient dann nur HmIP, und multimacd fällt weg:
hmipserver spricht das Funkmodul direkt an, eine Schicht weniger, die Fehler einführen könnte. (Ein HM-MOD-RPI-PCB
braucht multimacd auch für HmIP allein.)

Umgekehrt schaltet *HmIP-RF* → „Keins (nur virtuelle Geräte)“ HmIP ab, wenn es kein HmIP-Gerät gibt: hmipserver läuft
dann als HMServer.jar mit etwa halb so viel Speicher. Ohne HmIP-Funkmodul ist das nötig, denn HMIPServer.jar startet
ohne sein Modul nicht. Alle Einstellungen: [radio.md](radio.md).

## Lokaler Schlüsselmodus

**Empfehlung: auf einer Neuinstallation den lokalen Schlüsselmodus für HmIP einschalten** – im Willkommensassistenten
oder später auf der Seite Schlüssel. Der Netzwerkschlüssel des HmIP-Netzes gehört dann dem System statt dem Funkmodul:
HmIP funktioniert ohne Internet, und ein Tausch des Funkmoduls braucht den Schlüsselserver von eQ-3 nicht, der einen
solchen Tausch auch ablehnen kann.

Am besten gleich zu Beginn, solange noch kein HmIP-Gerät angelernt ist: dann kostet der Modus nichts. Eine bestehende
Installation muss beim Umstieg jedes HmIP-Gerät einmal neu anlernen. Die Geräteschlüssel (QR-Code bzw. KEY vom
Aufkleber) am besten gleich beim Anlernen auf der Seite Schlüssel erfassen; ohne Schlüsselserver nimmt das System ein
Gerät nur mit seinem Schlüssel an.

Das Risiko: der Schlüssel steht im Klartext in jeder Sicherung – Sicherungen deshalb verschlüsselt anlegen und sicher
aufbewahren. Außerdem ist der lokale Schlüsselmodus kein von eQ-3 offiziell unterstützter Betriebsmodus. Alles Weitere
in [lokaler-schluesselmodus.md](lokaler-schluesselmodus.md).

## Updates

**Empfehlung: Major-Versionen installieren, Minor- und Patch-Versionen nur bei Bedarf.** Nicht jedes System braucht
jedes Update. Eine neue Major-Version (z. B. 2.x auf 3.0) gibt es immer dann, wenn eQ-3 eine neue Version des
geschlossenen HmIP-Teils (HMIPServer) liefert. Sie sollte installiert werden, weil solche Versionen auch Korrekturen
enthalten können, die das HmIP-Netz stabiler machen und die sich von außen nicht einzeln beurteilen lassen. Eine Minor-
oder Patch-Version (z. B. 2.0 auf 2.1 oder 2.0.1 auf 2.0.2) lohnt sich dagegen nur, wenn sie einen Fehler behebt, von
dem das eigene System betroffen ist, oder eine neue Funktion bringt, die man nutzen möchte – was drin ist, steht in den
Release Notes.

Für Sicherheitslücken gibt es die [Security Advisories](https://github.com/openccu-lite/openccu-lite/security/advisories): Sie nennen, welche Versionen
betroffen sind, über welchen Weg sich eine Lücke ausnutzen lässt und ab welcher Version sie geschlossen ist. Ob ein
Update deshalb nötig ist, hängt davon ab, wer das System erreichen kann – wer sein Netz als vertrauenswürdig einstuft und
das System nicht aus dem Internet erreichbar macht, kann eine Lücke, die nur aus dem lokalen Netz ausnutzbar ist, anders
gewichten als jemand mit Gästen, vielen fremden Geräten oder einer Portfreigabe im Netz.

Vorabversionen (dev, beta, rc) bringen Neues früher, sind aber weniger erprobt. Wer sie einsetzt, sollte seinem System
etwas mehr Aufmerksamkeit schenken: nach dem Update einen Blick auf die Statusseite und ins Log werfen, prüfen, ob Funk,
Addons und Programme wie gewohnt laufen, und vorher eine aktuelle Sicherung anlegen. Auffälligkeiten bitte als Issue
melden – das hilft, die nächste Version stabiler zu machen.

## Sicherungen

**Empfehlung: nächtlich, verschlüsselt und außerhalb des Systems sichern.** Die Seite Sicherung legt die nächtliche
Sicherung auf einem Sicherungsziel ab – einem USB-Stick oder einer Freigabe im Netz, nicht auf dem System selbst, mit dem
sie sonst zusammen verloren geht. Die *Verschlüsselung* auf derselben Seite schützt, was in einer Sicherung steht: die
Funkschlüssel, die Zugangsdaten und die Zertifikate. Den Wiederherstellungsschlüssel (Notfallkit) getrennt vom System
aufbewahren, etwa in einem Passwort-Manager: ohne ihn lässt sich eine verschlüsselte Sicherung auf keinem anderen
System einspielen, und auf diesem nicht mehr, sobald sein Speicher verloren ist.

**Von einem anderen Rechner abholen:** Wer die Sicherung lieber von einem Server oder NAS aus holt (cron, systemd-Timer,
Synology, QNAP), nimmt [occulite-backup](https://github.com/openccu-lite/occulite-backup): ein Shell-Script, das mit
einem API-Token, das nur Sicherungen darf, eine frische Sicherung herunterlädt, sie prüft und die neuesten N behält;
eine verschlüsselte Sicherung bleibt verschlüsselt.
