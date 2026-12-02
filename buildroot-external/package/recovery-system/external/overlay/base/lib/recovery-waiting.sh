#!/bin/sh
# shellcheck shell=dash disable=SC2169,SC3010
#
# openccu-lite (task 534): the recovery's page while an update could not be written.
#
# S90AutoUpdate leaves /tmp/.recoveryWaiting when a write that had started did not finish twice
# (the automatic attempt and its one retry), and /tmp/.recoveryWriteFailed with failures=<n>,
# partition=<name> and error=<the log's last ERROR line>. The system is not started then: a
# partition is neither the old nor the new one. index.cgi shows this page instead of its menu
# (the menu is one click away) - in German or in English, by the browser's Accept-Language. The
# page is ISO-8859-1 as index.cgi's, so every letter outside ASCII is an entity.

# recovery_waiting_page: the whole HTML page (index.cgi has sent the header)
recovery_waiting_page() {
  local failed=/tmp/.recoveryWriteFailed n part err de=0
  n=$(sed -n 's/^failures=\([0-9][0-9]*\)$/\1/p' "${failed}" 2>/dev/null | head -n 1)
  part=$(sed -n 's/^partition=\([a-z]*\)$/\1/p' "${failed}" 2>/dev/null | head -n 1)
  # the error line: S90AutoUpdate keeps letters, digits and a few signs only; once more here
  err=$(sed -n 's/^error=//p' "${failed}" 2>/dev/null | head -n 1 | tr -cd 'A-Za-z0-9 ._:()/=!,+-' | cut -c1-200)
  case "${HTTP_ACCEPT_LANGUAGE:-}" in de*) de=1 ;; esac

  local title what why attempts again upload menu log bootwarn storage
  if [[ ${de} -eq 1 ]]; then
    case "${part}" in
      rootfs) what="die System-Partition" ;;
      bootfs) what="die Boot-Partition" ;;
      bootloader) what="den Bootloader" ;;
      partitions|userfs) what="die Partitionstabelle" ;;
      *) what="das System" ;;
    esac
    title="Das Update konnte nicht geschrieben werden"
    why="Das Update hat begonnen, ${what} zu schreiben, und konnte es nicht beenden. Das System wurde nicht gestartet, weil ${what} jetzt weder die alte noch die neue Version enth&auml;lt. Es bleibt im Recovery-System."
    attempts="Versuche: ${n:-?} (der zweite automatisch direkt nach dem ersten)."
    again="Erneut installieren"
    upload="Eine andere Update-Datei hochladen"
    menu="Zum Men&uuml; des Recovery-Systems"
    log="Die Ausgabe der Installation"
    bootwarn="Die Boot-Partition tr&auml;gt auch das Recovery-System. Starten Sie das System nicht neu und schalten Sie es nicht aus, bevor ein Update vollst&auml;ndig geschrieben wurde: Es k&ouml;nnte sonst gar nicht mehr starten."
    storage="Scheitert es wieder, ist oft die Speicherkarte defekt: Pr&uuml;fen Sie sie im Men&uuml; (Check+Repair Storage) oder stellen Sie eine Sicherung auf einer neuen Karte wieder her."
  else
    case "${part}" in
      rootfs) what="the system partition" ;;
      bootfs) what="the boot partition" ;;
      bootloader) what="the boot loader" ;;
      partitions|userfs) what="the partition table" ;;
      *) what="the system" ;;
    esac
    title="The update could not be written"
    why="The update started to write ${what} and could not finish it. The system was not started, because ${what} now holds neither the old nor the new version. It stays in its recovery system."
    attempts="Attempts: ${n:-?} (the second one automatically, right after the first)."
    again="Install again"
    upload="Upload another update file"
    menu="The recovery system's menu"
    log="The output of the installation"
    bootwarn="The boot partition also holds the recovery system. Do not restart the system or switch it off before an update has been written completely: it might not start at all any more."
    storage="If it fails again, the memory card is often faulty: check it in the menu (Check+Repair Storage), or restore a backup onto a new card."
  fi

  cat <<EOF
<html>
  <head>
    <meta http-equiv="Content-Type" content="text/html; charset=iso-8859-1">
    <meta http-equiv="expires" content="0">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <link rel="stylesheet" type="text/css" href="css/index.css" />
    <title>CCU Recovery System</title>
  </head>
  <body id="body" bgcolor="#cccccc" text="#000000">
    <div id="webuilaoder_background">
      <div><img style="float: left; margin:10px; position: fixed;" src="img/homematic_logo_small.png"/></div>
      <div style="text-align: center;"><h1>CCU Recovery System</h1></div>
      <hr noshade size="4" align="left" color="white">
    </div>
    <div id="writeFailed" style="max-width: 40em; margin: 1em auto; padding: 0 1em; color: lightgrey;" data-write-failed="${part:-system}">
      <h2 style="color: #ffb000;">${title}</h2>
      <p>${why}</p>
      <p>${attempts}</p>
EOF
  [[ -n "${err}" ]] && echo "      <p><code>${err}</code></p>"
  [[ "${part}" = bootfs ]] || [[ "${part}" = bootloader ]] && echo "      <p style=\"color: #ffb000; font-weight: bold;\" data-boot-warning>${bootwarn}</p>"
  cat <<EOF
      <p>${storage}</p>
      <form action="cgi-bin/install_again.cgi" method="post" style="margin: 1.5em 0;">
        <input class="NavButton" type="submit" value="${again}" data-install-again>
      </form>
      <form name="frmUpload" action="cgi-bin/firmware_update.cgi" method="post" enctype="multipart/form-data" style="margin: 1.5em 0;">
        <p>${upload}<br/><input type="file" name="Datei"></p>
        <input class="NavButton" type="submit" value="${upload}">
      </form>
      <p><a href="/fwinstall.log" style="color: lightgrey;">${log}</a> &middot; <a href="/?menu" style="color: lightgrey;">${menu}</a></p>
    </div>
  </body>
</html>
EOF
}
