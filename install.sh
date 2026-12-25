#!/usr/bin/env bash
# Installiert automatische Pacman-Updates inkl. Desktop-Benachrichtigungen.
set -euo pipefail

SERVICE_NAME="pacman-auto-update"
BIN_PATH="/usr/local/bin/${SERVICE_NAME}.sh"
SERVICE_PATH="/etc/systemd/system/${SERVICE_NAME}.service"
TIMER_PATH="/etc/systemd/system/${SERVICE_NAME}.timer"

MODE="install"
RUN_NOW=0

usage() {
    cat <<EOF
Verwendung: sudo $(basename "$0") [Optionen]

Richtet automatische Pacman-Updates per systemd-Timer ein und benachrichtigt
aktive grafische Sitzungen (Wayland/X11) über notify-send über Erfolg,
Fehler oder einen erforderlichen Neustart.

Optionen:
  --run-now     Nach der Installation einmal sofort ausführen
  --uninstall   Dienst, Timer und Skript wieder entfernen
  -h, --help    Diese Hilfe anzeigen
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --run-now)
            RUN_NOW=1
            shift
            ;;
        --uninstall)
            MODE="uninstall"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unbekannte Option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [ "${EUID}" -ne 0 ]; then
    echo "Fehler: Bitte als root bzw. mit sudo ausführen." >&2
    exit 1
fi

if [ "${MODE}" = "uninstall" ]; then
    systemctl disable --now "${SERVICE_NAME}.timer" 2>/dev/null || true
    systemctl stop "${SERVICE_NAME}.service" 2>/dev/null || true
    rm -f "${BIN_PATH}" "${SERVICE_PATH}" "${TIMER_PATH}"
    systemctl daemon-reload
    echo "pacman-auto-update wurde deinstalliert."
    exit 0
fi

if ! command -v pacman >/dev/null 2>&1; then
    echo "Fehler: pacman wurde nicht gefunden. Dieses Skript ist für Arch/CachyOS gedacht." >&2
    exit 1
fi

if ! command -v notify-send >/dev/null 2>&1; then
    echo "==> notify-send fehlt, installiere libnotify ..."
    pacman -S --needed --noconfirm libnotify || {
        echo "WARNUNG: libnotify konnte nicht installiert werden; Desktop-Benachrichtigungen sind ohne notify-send nicht möglich." >&2
    }
fi

cat > "${BIN_PATH}" <<'SCRIPT_EOF'
#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

LOCK=/run/pacman-auto-update.lock
exec 9>"$LOCK"
flock -n 9 || exit 0

notify_desktop() {
    local summary="$1"
    local body="$2"
    local urgency="${3:-normal}"

    [ -x /usr/bin/notify-send ] || return 0

    local sid uid user rest type runtime display wd home
    local -a envs

    while read -r sid uid user rest; do
        [ -n "${sid:-}" ] && [ -n "${uid:-}" ] && [ -n "${user:-}" ] || continue

        type=$(loginctl show-session "$sid" -p Type --value 2>/dev/null || true)
        case "$type" in
            wayland|x11) ;;
            *) continue ;;
        esac

        runtime="/run/user/$uid"
        [ -S "$runtime/bus" ] || continue
        home=$(getent passwd "$user" | cut -d: -f6)

        envs=(XDG_RUNTIME_DIR="$runtime"
              DBUS_SESSION_BUS_ADDRESS="unix:path=$runtime/bus"
              XDG_SESSION_TYPE="$type"
              HOME="$home")

        if [ "$type" = "wayland" ]; then
            wd=$(basename "$(find "$runtime" -maxdepth 1 -type s -name 'wayland-*' 2>/dev/null | head -n1)")
            [ -n "$wd" ] && envs+=(WAYLAND_DISPLAY="$wd")
        else
            display=$(loginctl show-session "$sid" -p Display --value 2>/dev/null || true)
            envs+=(DISPLAY="${display:-:0}")
        fi

        runuser -u "$user" -- env "${envs[@]}" \
            /usr/bin/notify-send -a "Pacman Auto-Update" -u "$urgency" \
            "$summary" "$body" >/dev/null 2>&1 || true
    done < <(loginctl list-sessions --no-legend 2>/dev/null)
}

reboot_needed() {
    local updates_log="$1"

    [ -e /run/reboot-required ] && return 0
    [ ! -e "/usr/lib/modules/$(uname -r)/vmlinuz" ] && return 0

    grep -Eq 'upgrading (linux|linux-lts|linux-zen|linux-hardened|linux-rt|linux-cachyos|linux-cachyos-lts|linux-cachyos-server|amd-ucode|intel-ucode)([[:space:]]|$)' "$updates_log" && return 0

    return 1
}

wait_for_network() {
    local i
    for i in $(seq 1 30); do
        if getent hosts archlinux.org >/dev/null 2>&1; then
            return 0
        fi
        sleep 2
    done
    return 1
}

OUT=$(mktemp)
trap 'rm -f "$OUT"' EXIT

echo "=== Auto-Update $(date -Is) ==="

if ! wait_for_network; then
    notify_desktop "Pacman Auto-Update fehlgeschlagen" \
        "Kein Netzwerk/DNS verfuegbar - Update abgebrochen." "critical"
    echo "Fehler: Kein Netzwerk/DNS verfuegbar - Update abgebrochen." >&2
    exit 1
fi

if pacman -Syu --noconfirm --needed 2>&1 | tee "$OUT"; then
    UPGRADED=$(grep -Ec 'upgrading ' "$OUT" || true)

    if [ "$UPGRADED" -gt 0 ]; then
        notify_desktop "Pacman Auto-Update erfolgreich" \
            "$UPGRADED Pakete wurden aktualisiert." "normal"
    else
        notify_desktop "Pacman Auto-Update" \
            "System ist bereits aktuell - keine Updates installiert." "low"
    fi

    if reboot_needed "$OUT"; then
        notify_desktop "Neustart erforderlich" \
            "Die Systemupdates benoetigen einen Neustart." "normal"
    fi
else
    rc=$?
    ERR=$(grep -E 'error:|error target|failed|conflict' "$OUT" | tail -n 3 | tr '\n' ' ')
    notify_desktop "Pacman Auto-Update fehlgeschlagen" \
        "Exit-Code $rc${ERR:+: $ERR}" "critical"
    exit "$rc"
fi
SCRIPT_EOF
chmod 0755 "${BIN_PATH}"
chown root:root "${BIN_PATH}"

cat > "${SERVICE_PATH}" <<'SERVICE_EOF'
[Unit]
Description=Automatic pacman system update
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/pacman-auto-update.sh
Nice=19
IOSchedulingClass=idle
SERVICE_EOF
chmod 0644 "${SERVICE_PATH}"

cat > "${TIMER_PATH}" <<'TIMER_EOF'
[Unit]
Description=Daily automatic pacman update

[Timer]
OnCalendar=daily
RandomizedDelaySec=1h
Persistent=true

[Install]
WantedBy=timers.target
TIMER_EOF
chmod 0644 "${TIMER_PATH}"

systemctl daemon-reload
systemctl enable --now "${SERVICE_NAME}.timer"

if [ "${RUN_NOW}" -eq 1 ]; then
    echo "==> Führe erstes Update sofort aus ..."
    systemctl start "${SERVICE_NAME}.service"
fi

echo
echo "Installation abgeschlossen."
echo "  Skript: ${BIN_PATH}"
echo "  Service: ${SERVICE_PATH}"
echo "  Timer:   ${TIMER_PATH}"
echo
echo "Status:"
systemctl list-timers "${SERVICE_NAME}.timer" --no-pager || true
echo
echo "Logs:"
echo "  journalctl -u ${SERVICE_NAME}.service -n 50 --no-pager"
