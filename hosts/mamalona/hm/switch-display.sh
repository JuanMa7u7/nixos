#!/usr/bin/env bash
# Cycle the display that Instant Replay records (nix-managed source:
# hosts/mamalona/hm/switch-display.sh; deployed to
# ~/.config/hypr/custom/scripts/switch-recording-display.sh by host.nix).
#
# Writes the state file that the gpu-screen-recorder-replay service wrapper
# reads (~/.config/gpu-screen-recorder/record-output, default DP-2) and
# restarts the service, because gsr cannot change its capture source at
# runtime. Restarting discards whatever is currently in the 60s buffer.
set -u

STATE_FILE="$HOME/.config/gpu-screen-recorder/record-output"
SERVICE="gpu-screen-recorder-replay.service"

mapfile -t monitors < <(gpu-screen-recorder --list-monitors 2>/dev/null | cut -d'|' -f1)

if [ "${#monitors[@]}" -eq 0 ]; then
    notify-send -u critical "Screen recorder" "No displays detected"
    exit 1
fi

current="$(cat "$STATE_FILE" 2>/dev/null || true)"
# No state file yet = the service default (DP-2), so the first press moves on
# from DP-2 rather than jumping to whatever gsr lists first.
[ -n "$current" ] || current="DP-2"
index=-1
for i in "${!monitors[@]}"; do
    if [ "${monitors[$i]}" = "$current" ]; then
        index=$i
        break
    fi
done

# index -1 (no state file / unknown display) lands on the first display.
next="${monitors[$(( (index + 1) % ${#monitors[@]} ))]}"

mkdir -p "$(dirname "$STATE_FILE")"
printf '%s\n' "$next" > "$STATE_FILE"

# Only bounce the service if it is actually running: F11 chooses the display,
# F9 owns on/off, so pressing F11 while recording is off must not start it.
if ! systemctl --user is-active --quiet "$SERVICE"; then
    notify-send -u low "Screen recorder" "Recording display: $next (replay is OFF)"
    exit 0
fi

systemctl --user restart "$SERVICE"
sleep 1

if systemctl --user is-active --quiet "$SERVICE"; then
    notify-send -u low "Screen recorder" "Recording display: $next"
else
    notify-send -u critical "Screen recorder" "Could not restart the recorder on $next"
    exit 1
fi
