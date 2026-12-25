# pacman-auto-update

[Deutsche Version](README.md)

[![License: AGPL v3](https://img.shields.io/badge/License-AGPL_v3-blue.svg)](LICENSE)

Automatic pacman system updates via a systemd timer, including desktop notifications for active Wayland/X11 sessions.

## Clone Repository

```bash
# Via Gitea (HTTPS)
git clone https://git.home.sindz.de/steffen/pacman-autoupdate.git

# Alternatively via GitHub (HTTPS)
git clone https://github.com/stesind/pacman-autoupdate.git
```

Via SSH:

```bash
# Gitea
git clone ssh://git@git.home.sindz.de:2222/steffen/pacman-autoupdate.git

# GitHub
git clone git@github.com:stesind/pacman-autoupdate.git
```

Then change into the directory and install:

```bash
cd pacman-autoupdate
sudo ./install.sh
```

## Installation

```bash
sudo ./install.sh
```

Optional notification parameters:

```bash
sudo ./install.sh --max-packages 10 --timeout-ms 30000
```

- `--max-packages <N>`: maximum number of packages shown in the notification (`0` = show all)
- `--timeout-ms <MS>`: notification display duration in milliseconds (`0` = never hide automatically)

The values are stored as a drop-in at `/etc/systemd/system/pacman-auto-update.service.d/10-install-options.conf`. Without these options, the script defaults apply (`all packages`, `15000 ms`).

Optionally run an update immediately after installation:

```bash
sudo ./install.sh --run-now
```

Uninstall:

```bash
sudo ./install.sh --uninstall
```

## What gets installed?

- `/usr/local/bin/pacman-auto-update.sh` – runs `pacman -Syu --noconfirm --needed` with a lock guard and waits up to 60 seconds for working network/DNS beforehand (important after resuming from suspend)
- `/etc/systemd/system/pacman-auto-update.service` – oneshot service
- `/etc/systemd/system/pacman-auto-update.timer` – daily timer with randomized delay (`Persistent=true`)

## Notifications

The update script notifies all active graphical sessions via `notify-send`:

- successful updates (count and full package list; can optionally be limited via `NOTIFY_MAX_PACKAGES`, `0` = all)
- failed updates (exit code and error excerpt, urgency `critical`)
- required reboot (e.g. after kernel/microcode updates or `/run/reboot-required`)

Additionally, the script writes a clear status entry with the complete list of updated packages to the journal:

```text
[pacman-auto-update] Status: erfolgreich
[pacman-auto-update] Aktualisierte Pakete (3): linux, mesa, firefox
[pacman-auto-update] Neustart erforderlich
```

Notifications are only shown if a graphical session is logged in at the time the update runs.

## Configuration via systemd drop-in

```bash
sudo systemctl edit pacman-auto-update.service
```

```ini
[Service]
Environment=NOTIFY_MAX_PACKAGES=10
Environment=NOTIFY_TIMEOUT_MS=30000
```

- `NOTIFY_MAX_PACKAGES`: maximum number of packages in the notification, `0` = all (default)
- `NOTIFY_TIMEOUT_MS`: display duration in milliseconds, `0` = never hide automatically (default: `15000`)

Note: Some desktop environments ignore the timeout (e.g. GNOME Shell) or handle `critical` notifications differently (e.g. KDE Plasma).

## Control

```bash
sudo systemctl start pacman-auto-update.service
systemctl list-timers pacman-auto-update.timer
journalctl -u pacman-auto-update.service -n 50 --no-pager
```

Adjust the timer schedule:

```bash
sudo systemctl edit pacman-auto-update.timer
```

For example:

```ini
[Timer]
OnCalendar=*-*-* 18:00:00
```

## Requirements

- Arch Linux or CachyOS with `systemd` and `pacman`
- `libnotify` (`notify-send`) for desktop notifications; installed automatically by the installer if needed

## Legal

- [Disclaimer](DISCLAIMER.md)
- [Privacy Policy](PRIVACY.md)
- License: [GNU Affero General Public License v3.0](LICENSE) (`AGPL-3.0-only`)
