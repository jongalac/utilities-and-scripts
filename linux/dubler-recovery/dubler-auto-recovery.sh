#!/bin/bash
set -eu

if [ "$(id -u)" -eq 0 ]; then
    echo 'Run this as the Ubuntu desktop user.'
    exit 1
fi

install -d -m 0755 "$HOME/.local/bin" "$HOME/.config/systemd/user"
cat > "$HOME/.local/bin/dubler-recovery-check" <<'CHECK'
#!/bin/bash
set -eu
export LC_ALL=C

state_file="${RUNTIME_DIRECTORY:?}/status"
previous=$(cat "$state_file" 2>/dev/null || true)

update_status() {
    if [ "$previous" != "$1" ]; then
        printf '%s\n' "$1" > "$state_file"
        printf '%s\n' "$2"
    fi
}

if ! arecord -l 2>/dev/null | grep -F 'Dubler USB' >/dev/null; then
    if grep -F 'Dubler USB' /proc/asound/cards >/dev/null 2>&1; then
        update_status permissions 'Dubler registered with ALSA but unavailable to this user. Check audio group and session permissions.'
    elif lsusb -d 0d8c:0134 >/dev/null 2>&1; then
        update_status driver 'Dubler detected on USB but no ALSA capture device is available.'
    else
        update_status usb 'Dubler absent from USB. Check the cable and port.'
    fi
    exit 0
fi

if status=$(wpctl status 2>/dev/null); then
    source_id=$(printf '%s\n' "$status" | awk '
        /^Audio$/ { audio = 1 }
        /^Video$/ { audio = 0 }
        /Sources:/ { sources = audio; next }
        /Filters:|Streams:/ { sources = 0 }
        sources && /Dubler USB/ {
            for (i = 1; i <= NF; i++) {
                if ($i ~ /^[0-9]+\.$/) {
                    sub(/\.$/, "", $i)
                    print $i
                    exit
                }
            }
        }')
    if [ -n "$source_id" ]; then
        default_source=$(wpctl inspect @DEFAULT_AUDIO_SOURCE@ 2>/dev/null || true)
        if ! printf '%s\n' "$default_source" | grep -F 'node.name = "alsa_input.usb-C-MEDIA_Dubler_USB' >/dev/null; then
            wpctl set-default "$source_id"
            echo 'Restored the Dubler as the default input.'
        fi
        update_status healthy 'Dubler is available in PipeWire and selected as default.'
        exit 0
    fi
fi

case "$previous" in
    attempted) ;;
    missing)
        update_status attempted 'Dubler is missing from PipeWire for a second check. Restarting WirePlumber once.'
        systemctl --user restart wireplumber.service
        ;;
    *) update_status missing 'Dubler is available in ALSA but missing from PipeWire. Checking again on the next run.' ;;
esac
CHECK
chmod 0755 "$HOME/.local/bin/dubler-recovery-check"

cat > "$HOME/.config/systemd/user/dubler-recovery.service" <<'SERVICE'
[Unit]
Description=Check and recover the Dubler USB microphone

[Service]
Type=oneshot
ExecStart=%h/.local/bin/dubler-recovery-check
RuntimeDirectory=dubler-recovery
RuntimeDirectoryMode=0700
RuntimeDirectoryPreserve=yes
TimeoutStartSec=30s
SERVICE

cat > "$HOME/.config/systemd/user/dubler-recovery.timer" <<'TIMER'
[Unit]
Description=Check the Dubler USB microphone every minute

[Timer]
OnStartupSec=1min
OnUnitInactiveSec=1min
AccuracySec=5s

[Install]
WantedBy=timers.target
TIMER

bash -n "$HOME/.local/bin/dubler-recovery-check"
systemd-analyze --user verify "$HOME/.config/systemd/user/dubler-recovery.service" "$HOME/.config/systemd/user/dubler-recovery.timer"
systemctl --user daemon-reload
systemctl --user enable --now dubler-recovery.timer
systemctl --user start dubler-recovery.service
