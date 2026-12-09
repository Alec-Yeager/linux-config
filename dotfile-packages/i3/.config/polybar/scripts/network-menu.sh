#!/usr/bin/env bash
# Rofi Wi-Fi picker backed by NetworkManager (nmcli).
# Used by the network module's click action in config-local.ini.

set -u

ROFI=(rofi -dmenu -i -no-custom)
notify() { notify-send -a network -t 4000 "Network" "$*" 2>/dev/null || true; }

wifi_dev=$(nmcli -t -f DEVICE,TYPE dev | awk -F: '$2=="wifi"{print $1; exit}')
wifi_state=$(nmcli radio wifi)

# "IN-USE:SSID:SIGNAL:SECURITY" with nmcli escaping ':' as '\:' inside fields.
list_networks() {
    nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan "${1:-no}" 2>/dev/null |
        sed 's/\\:/\x1f/g' |
        awk -F: '
            $2 == "" { next }                         # hidden SSIDs
            seen[$2]++ { next }                       # keep strongest BSSID per SSID
            {
                s = $3 + 0
                bars = s >= 75 ? "▂▄▆█" : s >= 50 ? "▂▄▆_" : s >= 25 ? "▂▄__" : "▂___"
                lock = ($4 == "" || $4 == "--") ? "open" : $4
                mark = ($1 == "*") ? "●" : " "
                printf "%s %-32s %s %3d%% %s\t%s\t%s\n", mark, $2, bars, s, lock, $2, $4
            }' |
        sed 's/\x1f/:/g'
}

main_menu() {
    local current entries choice
    current=$(nmcli -t -f ACTIVE,SSID dev wifi 2>/dev/null | sed 's/\\:/\x1f/g' | awk -F: '$1=="yes"{print $2; exit}' | sed 's/\x1f/:/g')

    entries=""
    [[ -n "$current" ]] && entries+="⏏  Disconnect from ${current}"$'\n'
    if [[ "$wifi_state" == "enabled" ]]; then
        entries+="↻  Rescan"$'\n'"⏻  Turn Wi-Fi off"$'\n'
    else
        entries+="⏻  Turn Wi-Fi on"$'\n'
    fi
    entries+="⚙  Connection editor"$'\n'

    local nets=""
    [[ "$wifi_state" == "enabled" ]] && nets=$(list_networks "${1:-no}")

    choice=$(printf '%s%s' "$entries" "$(cut -f1 <<<"$nets")" |
        "${ROFI[@]}" -p "Wi-Fi" -format 'i s' -mesg "${current:+Connected: $current}") || exit 0

    local idx=${choice%% *} label=${choice#* }
    case "$label" in
        "⏏  Disconnect from"*) nmcli dev disconnect "$wifi_dev" >/dev/null && notify "Disconnected from $current" ;;
        "↻  Rescan")           notify "Scanning…"; main_menu yes ;;
        "⏻  Turn Wi-Fi off")   nmcli radio wifi off ;;
        "⏻  Turn Wi-Fi on")    nmcli radio wifi on; notify "Wi-Fi on" ;;
        "⚙  Connection editor") nm-connection-editor >/dev/null 2>&1 & ;;
        *)
            local n_entries
            n_entries=$(printf '%s' "$entries" | grep -c '')
            local line
            line=$(sed -n "$((idx - n_entries + 1))p" <<<"$nets")
            [[ -z "$line" ]] && exit 0
            connect "$(cut -f2 <<<"$line")" "$(cut -f3 <<<"$line")"
            ;;
    esac
}

LOG=${XDG_RUNTIME_DIR:-/tmp}/network-menu.log

# Prints the password; returns 1 if the user cancelled, 2 if no prompt could be shown.
ask_password() {
    local ssid=$1 pw rc err
    # Give the previous rofi a moment to release its keyboard grab.
    sleep 0.3
    err=$(mktemp)
    pw=$(rofi -dmenu -password -p "Password for $ssid" -l 0 </dev/null 2>"$err"); rc=$?
    if [[ $rc -eq 0 ]]; then rm -f "$err"; printf '%s' "$pw"; return 0; fi
    if [[ ! -s "$err" ]]; then rm -f "$err"; return 1; fi     # Esc: cancelled
    { date; echo "rofi password prompt failed (rc=$rc):"; cat "$err"; } >>"$LOG"; rm -f "$err"
    # rofi couldn't open (e.g. keyboard grab failed): fall back to a GTK dialog.
    if command -v zenity >/dev/null; then
        pw=$(zenity --password --title="Wi-Fi password for $ssid" 2>>"$LOG") && { printf '%s' "$pw"; return 0; }
        return 1
    fi
    return 2
}

connect() {
    local ssid=$1 security=$2 out pw rc
    local secured=1
    [[ -z "$security" || "$security" == "--" ]] && secured=0

    # Existing profile for this SSID? Bring it up; if its secrets are wrong or
    # missing, ask for the password and update the profile.
    if nmcli -t -f NAME,TYPE con show | grep -Fxq "${ssid//:/\\:}:802-11-wireless"; then
        notify "Connecting to $ssid…"
        out=$(nmcli --wait 30 con up id "$ssid" 2>&1) && { notify "Connected to $ssid"; return; }
        if ((secured)); then
            pw=$(ask_password "$ssid"); rc=$?
            ((rc == 1)) && return
            ((rc == 2)) && { notify "Couldn't show a password prompt (see $LOG)"; return; }
            nmcli con modify id "$ssid" wifi-sec.psk "$pw" >/dev/null 2>&1
            out=$(nmcli --wait 30 con up id "$ssid" 2>&1) && { notify "Connected to $ssid"; return; }
        fi
        notify "Failed to connect to $ssid: $out"
        return
    fi

    # New network.
    if ((secured)); then
        pw=$(ask_password "$ssid"); rc=$?
        ((rc == 1)) && return
        ((rc == 2)) && { notify "Couldn't show a password prompt (see $LOG)"; return; }
        notify "Connecting to $ssid…"
        if out=$(nmcli --wait 30 dev wifi connect "$ssid" password "$pw" 2>&1); then
            notify "Connected to $ssid"; return
        fi
        # Don't leave a profile with a wrong password behind; next try will ask again.
        nmcli con delete id "$ssid" >/dev/null 2>&1
    else
        notify "Connecting to $ssid…"
        out=$(nmcli --wait 30 dev wifi connect "$ssid" 2>&1) && { notify "Connected to $ssid"; return; }
    fi
    notify "Failed to connect to $ssid: ${out:-unknown error}"
}

main_menu no
