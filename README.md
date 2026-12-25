# pacman-auto-update

[English version](README.en.md)

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](LICENSE)

Automatische Pacman-Systemupdates per systemd-Timer inklusive Desktop-Benachrichtigungen für aktive Wayland-/X11-Sitzungen.

## Repository klonen

```bash
# Über Gitea (HTTPS)
git clone https://git.home.sindz.de/steffen/pacman-autoupdate.git

# Alternativ über GitHub (HTTPS)
git clone https://github.com/stesind/pacman-autoupdate.git
```

Per SSH:

```bash
# Gitea
git clone ssh://git@git.home.sindz.de:2222/steffen/pacman-autoupdate.git

# GitHub
git clone git@github.com:stesind/pacman-autoupdate.git
```

Danach ins Verzeichnis wechseln und installieren:

```bash
cd pacman-autoupdate
sudo ./install.sh
```

## Installation

```bash
sudo ./install.sh
```

Optionale Parameter für Benachrichtigungen:

```bash
sudo ./install.sh --max-packages 10 --timeout-ms 30000
```

- `--max-packages <N>`: maximale Paketanzahl in der Benachrichtigung (`0` = alle)
- `--timeout-ms <MS>`: Anzeigedauer in Millisekunden (`0` = nie automatisch ausblenden)

Die Werte werden als Drop-in unter `/etc/systemd/system/pacman-auto-update.service.d/10-install-options.conf` abgelegt. Ohne die Optionen gelten die Skript-Standardwerte (`alle Pakete`, `15000 ms`).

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

## Konfiguration per systemd-Drop-in

```bash
sudo systemctl edit pacman-auto-update.service
```

```ini
[Service]
Environment=NOTIFY_MAX_PACKAGES=10
Environment=NOTIFY_TIMEOUT_MS=30000
```

- `NOTIFY_MAX_PACKAGES`: maximale Anzahl Pakete in der Benachrichtigung, `0` = alle (Standard)
- `NOTIFY_TIMEOUT_MS`: Anzeigedauer in Millisekunden, `0` = nie automatisch ausblenden (Standard: `15000`)

Hinweis: Manche Desktop-Umgebungen ignorieren den Timeout (z. B. GNOME Shell) oder behandeln `critical`-Benachrichtigungen anders (z. B. KDE Plasma).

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

## Rechtliches

- [Haftungsausschluss](DISCLAIMER.md)
- [Datenschutzerklärung](PRIVACY.md)
- Lizenz: [GNU Affero General Public License v3.0](LICENSE) (`AGPL-3.0-only`)
