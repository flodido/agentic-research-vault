# Least Privilege für das Agenten-Konto

Dieser Ordner enthält zwei kleine, wiederverwendbare Bausteine aus dem Betrieb
des Workflows: eine **sudo-Positivliste** für ein unprivilegiertes Agenten-Konto
und einen **Shell-Helfer**, der einen Root-Befehl nur dann ausführt, wenn diese
Liste ihn freigibt – und ihn sonst zum Abtippen ausgibt, statt zu scheitern.

> Hintergrund: Ein dauerhaft betriebener Agent (Slack, Mail, Git, SSH) sammelt
> auf seiner Maschine mit der Zeit Rechte an, die niemand bewusst vergeben hat –
> Mitgliedschaft in der Admin-Gruppe, Besitz des Paketmanagers, Dateien, die ein
> Root-Dienst startet. Die Bausteine hier sind das Ergebnis eines Umbaus, bei
> dem das Agenten-Konto zum Standardbenutzer wurde. Sie ersetzen keine Sandbox
> und keine Token-Hygiene; sie sind die Mindeststufe darunter.

## Das Prinzip in einem Satz

**Nichts, was mit mehr Rechten läuft als der Agent, darf Dateien ausführen oder
lesen, die der Agent schreiben kann.**

Daraus folgen drei Regeln für die Maschine, auf der der Agent läuft:

1. **Root-Dienste starten nur root-eigene Dateien.** Liegt das Skript eines
   Root-Dienstes im Vault oder im Home des Agenten, ist der Agent faktisch root –
   beim nächsten Start des Dienstes. Abhilfe: root-eigene Kopie in einem
   root-eigenen Verzeichnis (z. B. `/usr/local/libexec/<projekt>/`), die der
   Mensch nach Änderungen per `sudo install` erneuert. Der Reibungsverlust ist
   gewollt.
2. **Der Paketmanager gehört dem Menschen.** Gehören Homebrew, pip- oder
   npm-Präfixe dem Agenten, läuft jedes Programm, das der Mensch daraus startet,
   durch Code, den der Agent austauschen kann. Der Agent darf benutzen, nicht
   installieren. Gleiches gilt für gemeinsam beschreibbare Verzeichnisse mit
   Git-Klonen, aus denen der Mensch Dienste startet.
3. **Der Agent ist kein Admin, und sudo ist eine Positivliste.** Keine Shell,
   kein Editor, kein Interpreter, kein `cp`/`tee`/`chown`, kein Paketmanager.
   Nur vollständige Befehle mit festen Argumenten – in der Praxis: den eigenen
   Dienst neu starten, stoppen, starten. Alles andere gibt der Agent als Befehl
   an den Menschen aus.

Zwei Fallen, die nicht im Dateisystem stehen:

- **Der Mensch als Brücke.** Wer in der Sitzung des Agenten `sudo` oder `su`
  tippt, gibt sein Passwort an eine Shell, deren Startdateien (`.zshrc`,
  `.bashrc`) der Agent schreibt. Root-Arbeiten nur aus der eigenen Sitzung oder
  per SSH von einem anderen Gerät.
- **Sync als Ausführungsbrücke.** Wird das Vault samt `.git` auf andere Geräte
  synchronisiert und dort ausgeführt (Hooks, Skripte, venvs), reisen Dateien des
  Agenten in die Sitzungen des Menschen. Sendeordner statt Empfangsordner auf
  der Agenten-Maschine, und auf den Zielgeräten nichts aus dem Sync ausführen.

## Dateien

| Datei | Zweck |
|---|---|
| `sudoers-agent-allowlist.example` | Vorlage für `/etc/sudoers.d/<agent>`: nur `launchctl`-Befehle für die eigenen Dienste, feste Argumente, keine Platzhalter. macOS; Linux-Entsprechung mit `systemctl` am Ende der Datei. |
| `sudo-or-print.sh` | Führt einen Befehl per `sudo -n` aus, wenn die Positivliste ihn kennt. Sonst druckt er den Befehl für den Menschen und liefert Rückgabewert 1. Für Killswitch-/Neustart-Skripte des Agenten. |

## Einbau (als Admin-Benutzer, nie aus der Agenten-Sitzung)

```bash
# 1. Vorlage anpassen: Benutzername und Dienst-Labels eintragen
cp security/sudoers-agent-allowlist.example /tmp/agent-sudoers
# 2. Syntax prüfen, erst dann installieren
sudo visudo -cf /tmp/agent-sudoers
sudo install -o root -g wheel -m 440 /tmp/agent-sudoers /etc/sudoers.d/agent
sudo visudo -c
```

## Gegenprobe (aus der Agenten-Sitzung)

```bash
sudo -n -l                                   # zeigt genau die Liste, sonst nichts
sudo -n /bin/launchctl kickstart -k system/com.example.agent-listener   # rc=0
sudo -n true                                 # muss abgelehnt werden
sudo -n /bin/launchctl kickstart system/com.example.agent-listener      # ohne -k: abgelehnt
```

Dazu die drei Besitzprüfungen, die den Umbau überhaupt ausgelöst haben:

```bash
# Welche Root-Dienste starten Dateien, die dem Agenten gehören?
for p in /Library/LaunchDaemons/*.plist; do
  prog=$(/usr/libexec/PlistBuddy -c 'Print :ProgramArguments:0' "$p" 2>/dev/null || /usr/libexec/PlistBuddy -c 'Print :Program' "$p" 2>/dev/null)
  [ -n "$prog" ] && [ "$(stat -f %Su "$prog" 2>/dev/null)" = "$(whoami)" ] && echo "ACHTUNG: $p startet $prog (gehört $(whoami))"
done
# Wem gehört der Paketmanager?
stat -f '%Su %N' /opt/homebrew /usr/local/Cellar 2>/dev/null
# Kann das Agenten-Konto in gemeinsame Programm-/Code-Verzeichnisse schreiben?
for d in /Applications /usr/local/bin /Users/Shared; do [ -w "$d" ] && echo "beschreibbar: $d"; done
```

Jede Zeile mit „ACHTUNG“ oder „beschreibbar“ ist ein Befund, kein Fehler des
Skripts.
