# Start, update and recovery

*English — the German version is [boot.md](boot.md).*

How openccu-lite starts, how the start can be followed and influenced in the web interface, what the recovery system
is, and what happens in which order during an update.

**Contents:** [The system start](#the-system-start) · [In the web interface](#in-the-web-interface) ·
[The recovery system](#the-recovery-system) · [The update](#the-update)

## The system start

### From power-on to the kernel

Every image has three partitions: the **boot partition** with the boot loader, the kernel and the recovery system, the
**system partition** (mounted read-only) and the **user partition** `/usr/local` with the settings, pairings, addons
and backups.

- **Raspberry Pi 3 and 4:** the Pi's firmware (on a Pi 4 from the boot loader in its EEPROM) loads U-Boot from the boot
  partition. U-Boot starts the **recovery system** when the button on the RPI-RF-MOD radio module is pressed, when the
  file `.recoveryMode` is on the user partition, or when there is no kernel on the system partition; otherwise the
  system partition's kernel.
- **Virtual machine:** BIOS or UEFI start GRUB. Its menu has two entries, `OpenCCU` and `OpenCCU-recovery`, and waits
  five seconds. The recovery system is the default under the same conditions as on the Pi (`.recoveryMode`, no
  kernel), the system otherwise.

The kernel starts systemd. On a screen the system shows its start with a progress bar, and at the end the version and
the address of the web interface.

### Units instead of start scripts

Every service is a systemd unit that says what it starts after. There is no numbered chain of start scripts in which
each script waits for the one before it: what does not depend on each other starts at the same time. The order that
matters:

1. **File systems and preparation:** the user partition, the journal, the system's identity; a restore or a factory
   reset that was set for this start; then the own changes to units made in the web interface (see
   [Editing units](#editing-units)), so they apply from the first start of the services.
2. **The radio module detection** finds the radio modules and decides which interface process serves which module
   ([Radio modules and multimacd](radio.en.md)). It does not wait for the network; only a radio module on the LAN
   (HB-RF-ETH) waits itself until its address can be reached. An interface process this system does not need is
   skipped, not reported as a failure.
3. **The interface processes:** `multimacd`, then `rfd` (BidCos-RF) and `hmipserver` (HmIP-RF and the virtual
   devices); `hs485d` (Wired) independently of them. `rfd` and `hmipserver` count as started only once they are
   ready, the HMIPServer only once its interfaces answer.
4. **The web interface:** the web server and occulited, the system service behind the web interface, start after the
   network and **at the same time as the interface processes**. The web interface is there while the HMIPServer is
   still loading; as long as occulited does not answer yet, the web server shows a page that waits for it.
5. **Addons:** every addon has a unit of its own, `addon-<name>`. Addons start **side by side**, not one after the
   other; a slow addon does not hold up the others. An addon waits for the interfaces it needs (without a declaration
   for `rfd` and `hmipserver`). One that copes with interfaces that are not ready yet can start before them; a start
   delay lets addons connect one after the other instead of at the same moment (*Addons* page, *Addon start*).
6. **At the end** the version and the address are on the screen and the console.

When each unit began, when it was up and what it waited for is shown by the [boot timeline](#boot-timeline).

### When a service hangs or fails

- **Every unit has a time limit for its start.** When a service hangs, systemd ends its start after that time; the
  units that do not wait for it have long started. The HMIPServer, for example, may take up to seven minutes.
- **Core services that fail are restarted,** first after two seconds, then at longer and longer intervals of up to five
  minutes, without giving up.
- **A loop is reported:** when a service keeps restarting without running, the Status page shows the warning "Keeps
  failing and restarting", and the RPI-RF-MOD's status LED shows a failure. The same goes for addons, plus warnings for
  an addon that failed or whose program has ended. When occulited itself keeps failing, the web server's waiting page
  says so.
- **During the start** the Status page shows an interface whose process is still starting as "Starting", with the time
  since it began, not as down. The status LED then blinks magenta twice over its normal colour.
- **The HMIPServer** can hang in its start without its virtual devices becoming reachable. The system checks that
  shortly after the start and restarts it in that case, a few times per system start at most.
- **The hardware watchdog** is fed by systemd: when the whole system hangs, it resets it.
- When the system was not shut down cleanly before the start (a power loss, a reset), a warning on the Status page
  says so.

## In the web interface

### Services

*System → Services* ([in the walkthrough](walkthrough/README.md#dienste), German) lists the units with their status,
user, memory, CPU and uptime. The status says what systemd knows about the unit: "Running", "Starting" with the time
since it began, "Completed" (a one-time step), "Skipped · condition not met" (not needed on this system, such as
`hs485d` without Wired), "Failed". "Hide system services" and "Hide occu services" hide the operating system's units
and the preparing steps; a typed filter searches all of them.

Per service: Start, Stop, Restart and its log. The "…" menu offers "Edit unit…" and "Disable" or "Enable"; a disabled
service stays off across a restart of the system as well. For addons it also chooses whether the addon runs as its own
user or as root. Below, the **Timers** (systemd timers): their next and last runs, "Run now", and own timers with "New
timer…".

### Editing units

"Edit unit…" opens the **effective unit** on the left, as `systemctl cat` shows it, and the **override** on the right.
The system partition is read-only, so the unit itself is not changed; a drop-in goes on top of it:

- "Save override" stores it on the user partition (`/usr/local/etc/occulite/unit-overrides/<unit>.conf`) and reloads
  systemd. It applies from the service's next start; the page says which one to restart.
- It is applied at every system start, before the services start. An update brings new units, and the override still
  applies on top of them.
- A drop-in adds or overrides directives; it cannot delete them. A list such as `ExecStart=` is replaced with an empty
  `ExecStart=` followed by the new value.
- "Remove override" brings the shipped unit back.

An example that gives the HMIPServer more time for its start:

```ini
[Service]
TimeoutStartSec=600
```

### Boot timeline

Below the timers, the **boot timeline** unfolds ([in the walkthrough](walkthrough/README.md#startablauf), German). For
every unit of the system start it shows when the unit began and when it was up, as bars on a time axis from power-on
or as a list. At the top: the time of kernel and userspace, when the start finished, and the slowest unit.

- **Boot:** this one or an earlier one; the list gives each earlier one's duration.
- **Compare with the previous boot:** per unit, the difference in its begin and its duration.
- **Critical chain:** the units the start waited for, one after the other.
- **Hide units under 10 ms**, **Only services**, a search, zoom and **Export** (the chart as SVG, the data as JSON).
- **Per unit:** begin, duration, what it waited for, what started after it, and the log of this unit in this boot.

Units that only ran after the start (timers, a restart by hand) are named in a line above, not in the chart.

### Log

*System → Log* ([in the walkthrough](walkthrough/README.md#protokoll), German) shows the journal, filtered by unit,
severity, time and more. "Boot" narrows it to the running start. Earlier starts are there only when the journal is kept
on storage; by default it is in RAM (the settings behind the page's gear). The log of an install in the recovery system
is taken into the system's journal at the next start.

## The recovery system

A small system of its own on the boot partition, which runs entirely in RAM and does not need the system partition. It
installs updates, and it is the way to a repair when the system itself no longer starts.

**Getting in:**
- in the web interface, with the button on the far right of the top bar: "Reboot into the recovery system". It is not
  offered there while an update is staged (the recovery system would install it);
- on a Raspberry Pi with an RPI-RF-MOD: hold the button on the radio module while plugging in the power supply, also
  when the system no longer starts; in the running system a long press on the button can reboot into the recovery
  system (*Hardware* page);
- in a VM: choose `OpenCCU-recovery` in the GRUB menu;
- by itself, when the system partition has no kernel.

**It is reached** at `http://<the system's IP address>/` (over HTTPS only when the system's certificate is usable for
it). The web interface links it by that address; a browser that remembers HSTS for the system's name does not open it
by the name. While the system is in its recovery system, a page of the web interface that is still open says so, with
the progress during an update, and comes back by itself when the system is back. The RPI-RF-MOD's status LED shows
magenta.

**It offers:** *Recovery/Update Firmware* (upload an update file and install it), *Create Backup* and *Restore Backup*,
*Check+Repair Storage* (check the file systems, measure the storage's speed), *Clone System* (to another storage
device), *Factory Reset*, *Reset Network Settings*, *Reset Admin Passwords* (every administrator account of the web
interface goes back to the first start and gets a new password; the Status page says so for a week), *Safe Mode Reboot*
(without addons), *Normal Reboot* and *Info*.

**Getting out:** with *Normal Reboot*. The recovery system removes `.recoveryMode` already at its own start, so the next
reboot starts the system again. After an update it reboots by itself.

## The update

On the *Updates* page ([in the walkthrough](walkthrough/README.md#updates), German), over SSH with `occulited update`,
or through the HTTP API ([Updating from a pipeline](update-pipeline.md)). All three take the same path. Which updates
are needed: [recommendations](recommendations.de.md#updates) (German).

**1. Check and download.** "Check now" asks for the releases of the update channel and shows the release notes.
"Download and stage" downloads the release from GitHub and compares it with its published SHA-256 checksum; "Upload"
takes a file of your own. "Download and install" does the download and steps 2 and 3 in one go: it asks once, before
the download, and reboots into the installation when the file is checked. When the download or the check fails, it
stops there with the reason, and nothing reboots.

**2. A full check while the system runs.** The staged file is read in full, the way the recovery system will read it:
whether the archive can be read to its end, whether every file in it matches the checksum it comes with, whether the
image is for this hardware and its boot partition fits the system's, and whether there is enough room. A download that
does not match its published checksum is refused before this, as soon as it has arrived. The page shows the progress
and then "Checked: the file is complete and matches its checksums" with the version in the image. What the recovery
system would refuse is refused now: the file is removed, nothing reboots.

**3. Reboot and install.** The question names an older or the same version explicitly. When the file changed since
the check, or occulited was restarted, it is read once more first, in full. The system writes down what it expects
after the update, leaves a note for the recovery system that says which file it checked and that file's checksum, and
reboots into the recovery system. Before that, a backup is written to every enabled backup target: on the *Updates*
page the install question's "Back up first" (on while a backup target is enabled), over SSH `occulited update install`
(`--no-backup` skips it). The install starts when at least one target holds the new backup; when none does, nothing is
installed.

**4. Writing in the recovery system.** A page of the web interface that stays open shows every step with a bar and,
when asked, the output of the installation.
- A release archive (`.zip`) is **written straight from the archive**, not unpacked first: fewer writes to the SD card
  and hardly any extra room. Other files are unpacked first as before.
- Before anything is written, the recovery system computes the archive's checksum. When it is the one the running
  system noted for the file it checked in full in step 2, the archive is that file, its image has been checked against
  its checksum already, and the image is not read through a second time before the write. Without such a note, or when it does not fit the file - an upload on the recovery system's own
  page, a file that changed - the whole image is read once against its checksum first, as before.
- While the image is written, its checksum is compared with the one in the archive, in every case.
- The system partition first, the boot partition after it. The recovery system lives on the boot partition: when the
  system partition's write is cut short, it is still there unchanged.
- The archive stays on the user partition until the new system has started.
- The log names the storage's write rate.

**5. When something goes wrong.**
- **Refused before anything was written** (the file, a checksum, the hardware, the room): the old system starts again,
  the reason is in the log.
- **A write started and did not finish:** the half-written system is not started. The recovery system tries a second
  time at once, from the archive. When that fails too, it waits on its page: what happened, which partition, the error,
  "Install again" and "Upload another update file". Switching it off and on leads back to this page without a new
  attempt: no loop on a card that cannot be written. When it was the boot partition, the page warns not to restart the
  system before it is written.
- **A power loss during the write:** at the next start the recovery system installs again.

**6. After the update.** The new system starts; the *Updates* page says "An update was installed. It is checked a few
minutes after the start". Three minutes after the start the system compares itself with what it wrote down before the
reboot: the running version and the boot partition's, the addons and whether they run, the files of the radio
configuration and identity, occulited's settings and names, failed services, and whether the system partition is
read-only. The result:
- "The update to X succeeded."
- "The update to X was not installed", with the way to the recovery system's messages in the log;
- or what differs from before, as a list, plus a warning on the Status page until it is acknowledged with "OK".

The **update history** on the *Updates* page keeps the latest results. An update that was not started through the page,
the API or `occulited update` (directly on the recovery system's page, say) has no expectation and is not checked.
