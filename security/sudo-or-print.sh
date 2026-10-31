#!/bin/bash
# sudo-or-print.sh – führt einen Root-Befehl nur aus, wenn die sudo-Positivliste
# ihn freigibt; sonst wird er zum Abtippen ausgegeben.
#
# Für Skripte des Agenten-Kontos (Killswitch, Neustart nach Deploy), das kein
# Passwort-sudo hat. `sudo -n -l <befehl>` fragt die Liste ab, ohne etwas zu
# tun; erst bei Freigabe folgt `sudo -n <befehl>`. Ein Befehl, der nicht in der
# Liste steht, wird nie versucht – er landet als Zeile für den Menschen im Log.
#
#   Benutzung:  sudo-or-print.sh /bin/launchctl kickstart -k system/com.example.agent-listener
#   Rückgabe:   Rückgabewert des Befehls, oder 1 wenn keine Freigabe besteht
#   DRY_RUN=1:  nur anzeigen, nichts ausführen
set -uo pipefail
ADMIN_HINT="${ADMIN_HINT:-als Admin-Benutzer ausführen}"

sudo_or_print() {
  if [ "${DRY_RUN:-0}" = 1 ]; then echo "  [dry-run] sudo $*"; return 0; fi
  if ! sudo -n -l "$@" >/dev/null 2>&1; then
    echo "  keine Freigabe – $ADMIN_HINT: sudo $*"
    return 1
  fi
  sudo -n "$@"
}

[ $# -gt 0 ] || { sed -n '2,13p' "$0"; exit 2; }
sudo_or_print "$@"
