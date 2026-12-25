# pacman-auto-update

Automatische Pacman-Systemupdates per systemd-Timer inklusive Desktop-Benachrichtigungen für aktive Wayland-/X11-Sitzungen.

## Installation

```bash
sudo ./install.sh
```

Optional direkt einmal ausführen:

```bash
sudo ./install.sh --run-now
```

Deinstallation:

```bash
sudo ./install.sh --uninstall
```

## Was wird installiert?

- `/usr/local/bin/pacman-auto-update.sh` – führt `pacman -Syu --noconfirm --needed` mit Lock-Schutz aus und wartet vorher bis zu 60 Sekunden auf funktionierendes Netzwerk/DNS (wichtig nach Resume aus Suspend)
- `/etc/systemd/system/pacman-auto-update.service` – Oneshot-Service
- `/etc/systemd/system/pacman-auto-update.timer` – täglicher Timer mit zufälliger Verzögerung (`Persistent=true`)

## Benachrichtigungen

Das Update-Skript benachrichtigt alle aktiven grafischen Sitzungen per `notify-send`:

- erfolgreiche Updates (Anzahl und vollständige Paketliste; optional über `NOTIFY_MAX_PACKAGES` in der Benachrichtigung limitierbar, `0` = alle)
- fehlgeschlagene Updates (Exit-Code und Fehlerauszug, Urgency `critical`)
- erforderlichen Neustart (z. B. nach Kernel-, Microcode-Update oder `/run/reboot-required`)

Zusätzlich schreibt das Skript einen klaren Status-Eintrag mit der vollständigen Liste der aktualisierten Pakete ins Journal:

```text
[pacman-auto-update] Status: erfolgreich
[pacman-auto-update] Aktualisierte Pakete (3): linux, mesa, firefox
[pacman-auto-update] Neustart erforderlich
```

Die Benachrichtigung erscheint nur, wenn zum Laufzeitpunkt eine grafische Sitzung angemeldet ist.

## Steuerung

```bash
sudo systemctl start pacman-auto-update.service
systemctl list-timers pacman-auto-update.timer
journalctl -u pacman-auto-update.service -n 50 --no-pager
```

Timer-Zeitpunkt anpassen:

```bash
sudo systemctl edit pacman-auto-update.timer
```

z. B.:

```ini
[Timer]
OnCalendar=*-*-* 18:00:00
```

## Voraussetzungen

- Arch Linux oder CachyOS mit `systemd` und `pacman`
- `libnotify` (`notify-send`) für Desktop-Benachrichtigungen; wird bei Bedarf vom Installationsskript nachinstalliert
