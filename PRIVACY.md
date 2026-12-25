# Datenschutzerklärung / Privacy Policy

Stand / Last updated: 2026-12-25

## Deutsch

Diese Software dient ausschließlich der lokalen Verwaltung von Systemupdates auf dem jeweiligen Rechner.

- **Keine Telemetrie:** Das Skript sammelt, speichert und überträgt keine personenbezogenen Daten an den Autor oder Dritte.
- **Keine Netzwerkdienste des Skripts:** Abgesehen von den von `pacman` selbst durchgeführten Paketabfragen und -downloads baut das Update-Skript keine eigenen Netzwerkverbindungen auf.
- **Lokale Protokollierung:** Statusmeldungen, Fehlerauszüge und aktualisierte Paketnamen werden im lokalen systemd-Journal (`journalctl -u pacman-auto-update.service`) gespeichert. Diese Daten verlassen den Rechner nicht.
- **Desktop-Benachrichtigungen:** Benachrichtigungen werden lokal über D-Bus an aktive grafische Sitzungen übergeben. Es werden keine Daten an externe Benachrichtigungsdienste gesendet.
- **Paketquellen:** Bei einer Systemaktualisierung kontaktiert `pacman` die in `/etc/pacman.conf` konfigurierten Paketquellen. Für deren Datenverarbeitung gelten die Bestimmungen der jeweiligen Betreiber.
- **Repository-Hosting:** Beim Besuch der Projektseiten auf Gitea oder GitHub können durch die jeweiligen Hosting-Anbieter Zugriffsdaten (z. B. IP-Adresse, Zeitpunkt) verarbeitet werden. Darauf hat der Autor keinen Einfluss.

Es werden keine Cookies, Tracking-Werkzeuge oder Werbung eingesetzt.

## English

This software is solely intended for local system update management on the respective machine.

- **No telemetry:** The script does not collect, store, or transmit personal data to the author or third parties.
- **No network services by the script:** Apart from package database requests and downloads performed by `pacman` itself, the update script does not establish its own network connections.
- **Local logging:** Status messages, error excerpts, and updated package names are stored in the local systemd journal (`journalctl -u pacman-auto-update.service`). This data does not leave the machine.
- **Desktop notifications:** Notifications are delivered locally via D-Bus to active graphical sessions. No data is sent to external notification services.
- **Package repositories:** During a system update, `pacman` contacts the package repositories configured in `/etc/pacman.conf`. Their operators' privacy policies apply to their processing.
- **Repository hosting:** When visiting the project pages on Gitea or GitHub, the respective hosting providers may process access data (e.g. IP address, timestamp). The author has no control over this.

No cookies, tracking tools, or advertising are used.
