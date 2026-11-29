#!/bin/sh
# shellcheck shell=dash disable=SC2169

echo -ne "Content-Type: text/html; charset=iso-8859-1\r\n\r\n"

# check the request (CSRF) and claim the recovery action lock
. /lib/librecovery.sh
recovery_cgi_begin

echo -ne "[1/2] Scheduling reset of all administrator accounts (and of the OS root password) for next boot... "

if ! mount -o rw,remount /userfs; then
	echo "ERROR (rw remount)"
	exit 1
fi

# openccu-lite (task 519): the reset is performed by occulited's unit
# (occulited admin recovery-reset) at the next normal start; the same flag
# as upstream's, which S70ReGaHss consumes there
if ! touch /userfs/.doAdminPasswordReset; then
	echo "ERROR (touch)"
	mount -o ro,remount /userfs
	exit 1
fi

if ! mount -o ro,remount /userfs; then
	echo "ERROR (ro remount)"
	exit 1
fi

echo "done.<br>"

echo "[2/2] Rebooting...<br>"
echo "Please open the system afterwards and set a new administrator password immediately!"
recovery_reboot
