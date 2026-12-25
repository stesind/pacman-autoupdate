#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# Installiert automatische Pacman-Updates inkl. Desktop-Benachrichtigungen.
set -euo pipefail

SERVICE_NAME="pacman-auto-update"
BIN_PATH="/usr/local/bin/${SERVICE_NAME}.sh"
SERVICE_PATH="/etc/systemd/system/${SERVICE_NAME}.service"
TIMER_PATH="/etc/systemd/system/${SERVICE_NAME}.timer"
DROPIN_DIR="/etc/systemd/system/${SERVICE_NAME}.service.d"
DROPIN_PATH="${DROPIN_DIR}/10-install-options.conf"

MODE="install"
RUN_NOW=0
NOTIFY_MAX_PACKAGES=""
NOTIFY_TIMEOUT_MS=""

usage() {
    cat <<EOF
Verwendung: sudo $(basename "$0") [Optionen]

Richtet automatische Pacman-Updates per systemd-Timer ein und benachrichtigt
aktive grafische Sitzungen (Wayland/X11) über notify-send über Erfolg,
Fehler oder einen erforderlichen Neustart.

Optionen:
  --run-now               Nach der Installation einmal sofort ausführen
  --max-packages <N>      Maximale Paketanzahl in der Benachrichtigung (0 = alle)
  --timeout-ms <MS>       Anzeigedauer der Benachrichtigung in ms (0 = nie ausblenden)
  --uninstall             Dienst, Timer und Skript wieder entfernen
  -h, --help              Diese Hilfe anzeigen
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --run-now)
            RUN_NOW=1
            shift
            ;;
        --max-packages)
            NOTIFY_MAX_PACKAGES="${2:-}"
            if ! printf '%s' "${NOTIFY_MAX_PACKAGES}" | grep -Eq '^[0-9]+$'; then
                echo "Fehler: --max-packages erwartet eine ganze Zahl >= 0." >&2
                exit 1
            fi
            shift 2
            ;;
        --timeout-ms)
            NOTIFY_TIMEOUT_MS="${2:-}"
            if ! printf '%s' "${NOTIFY_TIMEOUT_MS}" | grep -Eq '^[0-9]+$'; then
                echo "Fehler: --timeout-ms erwartet eine ganze Zahl >= 0." >&2
                exit 1
            fi
            shift 2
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
    rm -f "${BIN_PATH}" "${SERVICE_PATH}" "${TIMER_PATH}" "${DROPIN_PATH}"
    rmdir "${DROPIN_DIR}" 2>/dev/null || true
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

# Maximale Anzahl Pakete in der Desktop-Benachrichtigung (0 = alle anzeigen).
# Kann z. B. per systemd-Drop-in ueber Environment=NOTIFY_MAX_PACKAGES=10 gesetzt werden.
NOTIFY_MAX_PACKAGES="${NOTIFY_MAX_PACKAGES:-0}"

# Anzeigedauer der Desktop-Benachrichtigung in Millisekunden (0 = nie automatisch ausblenden).
# Hinweis: Nicht jeder Desktop respektiert diesen Wert (GNOME Shell ignoriert ihn meist).
# Kann per systemd-Drop-in ueber Environment=NOTIFY_TIMEOUT_MS=30000 gesetzt werden.
NOTIFY_TIMEOUT_MS="${NOTIFY_TIMEOUT_MS:-15000}"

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
            /usr/bin/notify-send -a "Pacman Auto-Update" -u "$urgency" -t "$NOTIFY_TIMEOUT_MS" \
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

parse_upgraded_packages() {
    local updates_log="$1"
    awk '
        /upgrading / {
            for (i = 1; i <= NF; i++) {
                if ($i == "upgrading" && i < NF) {
                    pkg = $(i + 1)
                    gsub(/\r/, "", pkg)
                    if (!(pkg in seen)) {
                        print pkg
                        seen[pkg] = 1
                    }
                    break
                }
            }
        }
    ' "$updates_log"
}

format_package_list() {
    local pkgs="$1"
    local max="${2:-0}"
    local total shown rest

    if [ -z "$pkgs" ]; then
        printf 'keine'
        return
    fi

    total=$(printf '%s\n' "$pkgs" | grep -c . || true)
    if [ "$max" -le 0 ] || [ "$total" -le "$max" ]; then
        printf '%s\n' "$pkgs" | paste -sd ',' - | sed 's/,/, /g'
    else
        shown=$(printf '%s\n' "$pkgs" | head -n "$max" | paste -sd ',' - | sed 's/,/, /g')
        rest=$((total - max))
        printf '%s, ... und %d weitere' "$shown" "$rest"
    fi
}

OUT=$(mktemp)
trap 'rm -f "$OUT"' EXIT

echo "=== Auto-Update $(date -Is) ==="

if ! wait_for_network; then
    echo "[pacman-auto-update] Status: fehlgeschlagen (kein Netzwerk/DNS verfuegbar)"
    notify_desktop "Pacman Auto-Update fehlgeschlagen" \
        "Kein Netzwerk/DNS verfuegbar - Update abgebrochen." "critical"
    echo "Fehler: Kein Netzwerk/DNS verfuegbar - Update abgebrochen." >&2
    exit 1
fi

if pacman -Syu --noconfirm --needed 2>&1 | tee "$OUT"; then
    PKG_LIST=$(parse_upgraded_packages "$OUT")
    PKG_COUNT=$(printf '%s\n' "$PKG_LIST" | grep -c . || true)

    if [ "$PKG_COUNT" -gt 0 ]; then
        PKG_FULL=$(printf '%s\n' "$PKG_LIST" | paste -sd ',' - | sed 's/,/, /g')
        PKG_PREVIEW=$(format_package_list "$PKG_LIST" "$NOTIFY_MAX_PACKAGES")

        echo "[pacman-auto-update] Status: erfolgreich"
        echo "[pacman-auto-update] Aktualisierte Pakete (${PKG_COUNT}): ${PKG_FULL}"

        notify_desktop "Pacman Auto-Update erfolgreich" \
            "${PKG_COUNT} Pakete aktualisiert:
${PKG_PREVIEW}" "normal"
    else
        echo "[pacman-auto-update] Status: erfolgreich (bereits aktuell, keine Pakete aktualisiert)"
        notify_desktop "Pacman Auto-Update" \
            "System ist bereits aktuell - keine Updates installiert." "low"
    fi

    if reboot_needed "$OUT"; then
        echo "[pacman-auto-update] Neustart erforderlich"
        notify_desktop "Neustart erforderlich" \
            "Die Systemupdates benoetigen einen Neustart." "normal"
    fi
else
    rc=$?
    ERR=$(grep -E 'error:|error target|failed|conflict' "$OUT" | tail -n 3 | tr '\n' ' ')
    PKG_LIST=$(parse_upgraded_packages "$OUT")
    PKG_COUNT=$(printf '%s\n' "$PKG_LIST" | grep -c . || true)

    echo "[pacman-auto-update] Status: fehlgeschlagen (Exit-Code ${rc})"
    [ -n "$ERR" ] && echo "[pacman-auto-update] Fehler: ${ERR}"
    if [ "$PKG_COUNT" -gt 0 ]; then
        PKG_FULL=$(printf '%s\n' "$PKG_LIST" | paste -sd ',' - | sed 's/,/, /g')
        echo "[pacman-auto-update] Vor Fehler aktualisierte Pakete (${PKG_COUNT}): ${PKG_FULL}"
    fi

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

if [ -n "${NOTIFY_MAX_PACKAGES}" ] || [ -n "${NOTIFY_TIMEOUT_MS}" ]; then
    install -d -m 0755 "${DROPIN_DIR}"
    {
        echo "[Service]"
        if [ -n "${NOTIFY_MAX_PACKAGES}" ]; then
            echo "Environment=NOTIFY_MAX_PACKAGES=${NOTIFY_MAX_PACKAGES}"
        fi
        if [ -n "${NOTIFY_TIMEOUT_MS}" ]; then
            echo "Environment=NOTIFY_TIMEOUT_MS=${NOTIFY_TIMEOUT_MS}"
        fi
    } > "${DROPIN_PATH}"
    chmod 0644 "${DROPIN_PATH}"
else
    rm -f "${DROPIN_PATH}"
    rmdir "${DROPIN_DIR}" 2>/dev/null || true
fi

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
if [ -n "${NOTIFY_MAX_PACKAGES}" ] || [ -n "${NOTIFY_TIMEOUT_MS}" ]; then
    echo "  Notification-Drop-in: ${DROPIN_PATH}"
fi
echo
echo "Status:"
systemctl list-timers "${SERVICE_NAME}.timer" --no-pager || true
echo
echo "Logs:"
echo "  journalctl -u ${SERVICE_NAME}.service -n 50 --no-pager"
