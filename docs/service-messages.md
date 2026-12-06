# Suppressing service messages

*English — the German version is [service-messages.de.md](service-messages.de.md).*

The Status page lists the devices' service messages: communication disturbed (`UNREACH`), low battery (`LOWBAT`),
configuration pending (`CONFIG_PENDING`) and the like. A message you know about and cannot or do not want to fix - a
device that is switched off on purpose, a battery you will change at the weekend - can be **suppressed** there.

## Suppressing is not confirming

- **Confirming** resets a message that is *stored* (a "was disturbed" whose cause is gone). It is a one-off: the
  next time the device reports the problem, the message is back.
- **Suppressing** hides a message, including when it comes back. It writes nothing to the device and changes nothing
  in its configuration.

## How

In the opened list (*Show all*) every message has a button *Suppress this message*. It opens a dialog with two
choices:

- **What:** *This message only*, or *All messages of this device*.
- **How long:** *Permanently, until you unsuppress it*, or *Until the message is gone by itself* - for a message that
  will go away (a pending configuration, a battery that will be changed). The second is only offered for a message
  that is active now; once the device no longer reports it, the suppression ends by itself.

Suppressing needs an account of level *configure* or higher. A message that is only stored ("was disturbed") is
confirmed, not suppressed.

## Where suppressed messages are

The grey pill **Suppressed · n** at the end of the message kinds counts the suppressions (a whole device counts
once). It opens the list of suppressed messages, each with what is known about it and the button **Unsuppress**,
which takes effect at once. The heading's count, the colour of the card and *Confirm all* only count the messages that
are visible. When everything is suppressed, the card stays with "No service messages." and the pill, so that nothing
suppressed is lost from sight.

## Two ways of keeping a suppression

Which one is used depends on the interface; the dialog says which.

- **HmIP:** the HmIP interface keeps a permanent suppression itself. From then on it reports the state to no
  application, **the system included: whether the problem still exists is unknown** - the list of suppressed messages
  says "state unknown - the interface does not report it".
- **BidCos-RF and BidCos-Wired**, and every suppression *until the message is gone* (on HmIP too): the system keeps a
  rule in its metadata store. It **still knows the real state** and shows it in the list of suppressed messages
  ("not active now", "until the message is gone", or the message itself with its time). The rule travels with the
  device's names and rooms in backups and in an export.

A rule for a device that is deleted stays and is listed as "device not present"; it can be removed there.

## What applications see

- **Everything that uses the system's interface lite-rpc** - Control, Logic and its service message count,
  RedMatic, hm2mqtt.js, the HomeKit bridge, ioBroker's hm-rpc in openccu-lite mode, Homematic Manager -
  gets the value **without** the message (`UNREACH` false, `LOWBAT` false) and no event for it, as long as the
  suppression lasts. For these applications a suppressed BidCos message looks exactly like a suppressed HmIP one.
  When a suppression is set or lifted on an active message, they get one event with the new value.
- **An application with direct access to an interface process** - a program connected through *classic RPC* (ports
  2001, 2010, 2000; *Remote access*), or an addon that runs as root - **sees a rule's message unchanged**. Only the
  HmIP interface's own suppression reaches it too.

## Homematic Manager

Homematic Manager suppresses HmIP messages through the same calls of the HmIP interface: a message suppressed there
appears on the Status page under *Suppressed* and can be lifted there, and the other way round. Through lite-rpc the
same two calls (`suppressServiceMessages`, `getSuppressedServiceMessages`) work on BidCos-RF and BidCos-Wired as well,
where the system answers them with its rules; a Homematic Manager that offers suppression for every interface that
names these calls shares one list with the Status page. *Until the message is gone* and *all messages of this device*
are only offered on the Status page.

For integrators: the calls and the mask are described in occulited's
[docs/rpc-remote.md](https://github.com/openccu-lite/occulited/blob/master/docs/rpc-remote.md#suppressed-service-messages).
