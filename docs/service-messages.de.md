# Servicemeldungen unterdrücken

*Deutsch — die englische Fassung ist [service-messages.md](service-messages.md).*

Die Statusseite zeigt die Servicemeldungen der Geräte: gestörte Kommunikation (`UNREACH`), schwache Batterie
(`LOWBAT`), Konfigurationsdaten stehen zur Übertragung an (`CONFIG_PENDING`) und Ähnliches. Eine Meldung, die Sie
kennen und nicht beheben können oder wollen - ein Gerät, das absichtlich ausgeschaltet ist, eine Batterie, die Sie am
Wochenende tauschen -, lässt sich dort **unterdrücken**.

## Unterdrücken ist nicht Bestätigen

- **Bestätigen** setzt eine *gespeicherte* Meldung zurück (ein „war gestört“, dessen Ursache vorbei ist). Das gilt
  einmal: Meldet das Gerät das Problem wieder, ist die Meldung wieder da.
- **Unterdrücken** blendet eine Meldung aus, auch wenn sie wiederkommt. Es schreibt nichts auf das Gerät und ändert
  nichts an seiner Konfiguration.

## So geht es

In der aufgeklappten Liste (*Alle anzeigen*) hat jede Meldung eine Schaltfläche *Meldung unterdrücken*. Sie öffnet
einen Dialog mit zwei Fragen:

- **Was:** *Nur diese Meldung* oder *Alle Meldungen dieses Geräts*.
- **Wie lange:** *Dauerhaft, bis Sie die Unterdrückung aufheben* oder *Bis die Meldung von selbst verschwindet* -
  für eine Meldung, die vorübergeht (eine ausstehende Konfiguration, eine Batterie, die getauscht wird). Das Zweite
  gibt es nur für eine Meldung, die gerade ansteht; sobald das Gerät sie nicht mehr meldet, endet die Unterdrückung
  von selbst.

Unterdrücken darf ein Konto der Stufe *konfigurieren* oder höher. Eine nur gespeicherte Meldung („war gestört“) wird
bestätigt, nicht unterdrückt.

## Wo unterdrückte Meldungen bleiben

Die graue Schaltfläche **Unterdrückt · n** am Ende der Meldungsarten zählt die Unterdrückungen (ein ganzes Gerät
zählt einmal). Sie öffnet die Liste der unterdrückten Meldungen, jede mit dem, was über sie bekannt ist, und mit
**Unterdrückung aufheben**, das sofort wirkt. Die Zahl in der Überschrift, die Farbe der Karte und *Alle bestätigen*
zählen nur die sichtbaren Meldungen. Ist alles unterdrückt, bleibt die Karte mit „Keine Servicemeldungen.“ und der
Schaltfläche stehen, damit nichts Unterdrücktes aus dem Blick gerät.

## Zwei Arten, eine Unterdrückung zu halten

Welche greift, hängt von der Schnittstelle ab; der Dialog sagt es.

- **HmIP:** Die HmIP-Schnittstelle hält eine dauerhafte Unterdrückung selbst. Ab dann meldet sie den Zustand keiner
  Anwendung mehr, **auch dem System nicht: Ob das Problem noch besteht, ist unbekannt** - die Liste der unterdrückten
  Meldungen sagt „Zustand unbekannt - die Schnittstelle meldet ihn nicht“.
- **BidCos-RF und BidCos-Wired**, und jede Unterdrückung *bis die Meldung von selbst verschwindet* (auch bei HmIP):
  Das System hält eine Regel in seinem Metadatenspeicher. Es **kennt den echten Zustand weiter** und zeigt ihn in der
  Liste der unterdrückten Meldungen („zurzeit nicht aktiv“, „bis die Meldung verschwindet“ oder die Meldung selbst mit
  ihrer Zeit). Die Regel wandert mit den Namen und Räumen des Geräts in Sicherungen und in einen Export.

Die Regel eines gelöschten Geräts bleibt und steht als „Gerät nicht vorhanden“ in der Liste; dort lässt sie sich
entfernen.

## Was Anwendungen sehen

- **Alles, was die Schnittstelle lite-rpc des Systems nutzt** - Control, Logic und dessen Zähler der
  Servicemeldungen, RedMatic, hm2mqtt.js, die HomeKit-Brücke, hm-rpc im ioBroker im openccu-lite-Modus,
  Homematic Manager - bekommt den Wert **ohne** die Meldung (`UNREACH` falsch, `LOWBAT` falsch) und kein Ereignis
  dafür, solange die Unterdrückung gilt. Für diese Anwendungen sieht eine unterdrückte BidCos-Meldung genauso aus wie
  eine unterdrückte HmIP-Meldung. Wird eine Unterdrückung auf einer anstehenden Meldung gesetzt oder aufgehoben,
  bekommen sie ein Ereignis mit dem neuen Wert.
- **Eine Anwendung mit Direktzugriff auf einen Schnittstellenprozess** - ein Programm über *klassisches RPC* (Ports
  2001, 2010, 2000; *Fernzugriff*) oder eine Zusatzsoftware, die als root läuft - **sieht die Meldung einer Regel
  unverändert**. Nur die eigene Unterdrückung der HmIP-Schnittstelle erreicht auch sie.

## Homematic Manager

Homematic Manager unterdrückt HmIP-Meldungen über dieselben Aufrufe der HmIP-Schnittstelle: Eine dort unterdrückte
Meldung erscheint auf der Statusseite unter *Unterdrückt* und lässt sich dort aufheben, und umgekehrt. Über lite-rpc
funktionieren dieselben beiden Aufrufe (`suppressServiceMessages`, `getSuppressedServiceMessages`) auch für
BidCos-RF und BidCos-Wired; dort beantwortet sie das System mit seinen Regeln. Ein Homematic Manager, der das
Unterdrücken für jede Schnittstelle anbietet, die diese Aufrufe nennt, teilt sich so eine Liste mit der Statusseite.
*Bis die Meldung von selbst verschwindet* und *Alle Meldungen dieses Geräts* gibt es nur auf der Statusseite.

Für Entwickler: Die Aufrufe und die Maske beschreibt occulited in
[docs/rpc-remote.md](https://github.com/openccu-lite/occulited/blob/master/docs/rpc-remote.md#suppressed-service-messages)
(englisch).
