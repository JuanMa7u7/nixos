{ pkgs, lib, ... }:

let
  runtimePath = lib.makeBinPath [
    pkgs.bluez # bluetoothctl
    pkgs.coreutils # head, sleep, tail, printf
    pkgs.gawk # pactl output parsing
    pkgs.gnused
    pkgs.libnotify # notify-send
    pkgs.pulseaudio # pactl (services.pulseaudio.enable is false; binary only)
    pkgs.systemd # udevadm
  ];

  script = pkgs.writeShellScript "device-notify" ''
    # Long-running watchers for USB, Bluetooth, and audio-output device
    # events. Deliberately NO `set -e`: a failed notify-send or a transient
    # tool error must never kill the workers.
    export PATH="${runtimePath}:$PATH"

    # The unit normally inherits this from the user manager; fall back to the
    # standard user-bus socket so notify-send cannot fail silently (same
    # approach as the gsr save hook in hosts/mamalona/hm/default.nix).
    export DBUS_SESSION_BUS_ADDRESS="''${DBUS_SESSION_BUS_ADDRESS:-unix:path=''${XDG_RUNTIME_DIR:-/run/user/1000}/bus}"

    # $1 = icon, $2 = title, $3 = body. Retry briefly: the notification
    # daemon (quickshell) may not own the bus name yet right after login.
    notify() {
      local attempt
      for attempt in 1 2 3; do
        notify-send -a Devices -i "$1" -t 8000 "$2" "$3" 2>/dev/null && return 0
        sleep 1
      done
      return 0
    }

    # ------------------------------------------------------------------
    # USB (udevadm): one notification per physical device, not per
    # interface. `--subsystem-match=usb` also emits usb_interface events,
    # so DEVTYPE=usb_device filters to the device itself. ACTION is
    # restricted to add/remove; change events (autosuspend, reenumeration)
    # are ignored.
    # ------------------------------------------------------------------
    usb_block=""

    usb_flush() {
      [ -n "$usb_block" ] || return 0
      local action devtype model
      action=$(printf '%s\n' "$usb_block" | sed -n 's/^ACTION=//p' | head -n1)
      devtype=$(printf '%s\n' "$usb_block" | sed -n 's/^DEVTYPE=//p' | head -n1)
      model=$(printf '%s\n' "$usb_block" | sed -n 's/^ID_MODEL=//p' | head -n1)
      usb_block=""

      [ "$devtype" = "usb_device" ] || return 0
      case "$action" in
        add | remove) ;;
        *) return 0 ;;
      esac

      # ID_MODEL uses underscores (Logitech_G733_...). Some devices only
      # have vendor/product IDs in the event; fall back to a generic name
      # instead of showing raw IDs (generic-name choice per spec).
      [ -n "$model" ] || model="USB device"
      model="''${model//_/ }"

      if [ "$action" = "add" ]; then
        notify drive-removable-media "USB device" "$model connected"
      else
        notify drive-removable-media "USB device" "$model disconnected"
      fi
    }

    usb_worker() {
      local line
      while :; do
        while IFS= read -r line; do
          case "$line" in
            UDEV\ *) usb_flush ;;
            "") usb_flush ;;
            *)
              if [ -n "$usb_block" ]; then
                usb_block="$usb_block"$'\n'"$line"
              else
                usb_block="$line"
              fi
              ;;
          esac
        done < <(udevadm monitor --udev --property --subsystem-match=usb 2>/dev/null)
        # udevadm exited (udev restart?): back off and relaunch.
        sleep 3
      done
    }

    # ------------------------------------------------------------------
    # Bluetooth (bluetoothctl --monitor): watches Device...Connected
    # changes. `declare -A` state lives in this shell (process
    # substitution keeps the read loop out of a subshell), so:
    #   * bt_preload marks the current state of every known device, which
    #     stops the monitor's startup replay from firing a bogus
    #     "connected" notification;
    #   * per-MAC dedup collapses duplicate CHG lines (Connected and
    #     LE.Connected variants) into one notification.
    # ------------------------------------------------------------------
    declare -A bt_state=() bt_name=()

    bt_preload() {
      local kw mac rest info name state
      while read -r kw mac rest; do
        [ "$kw" = "Device" ] || continue
        [ -n "''${bt_state[$mac]:-}" ] && continue
        info=$(bluetoothctl info "$mac" 2>/dev/null)
        name=$(printf '%s\n' "$info" | sed -n 's/^[[:space:]]*Name: //p' | head -n1)
        state=$(printf '%s\n' "$info" | sed -n 's/^[[:space:]]*Connected: //p' | head -n1)
        [ -n "$state" ] || state=no
        bt_state[$mac]=$state
        [ -n "$name" ] && bt_name[$mac]=$name
      done < <(bluetoothctl devices 2>/dev/null)
    }

    bt_worker() {
      local line mac state name
      while :; do
        bt_preload
        while IFS= read -r line; do
          if [[ "$line" =~ Device\ (([0-9A-F]{2}:){5}[0-9A-F]{2})\ Connected:\ (yes|no) ]]; then
            mac="''${BASH_REMATCH[1]}"
            state="''${BASH_REMATCH[3]}"
            [ "''${bt_state[$mac]:-}" = "$state" ] && continue
            bt_state[$mac]=$state
            name="''${bt_name[$mac]:-}"
            if [ -z "$name" ]; then
              name=$(bluetoothctl info "$mac" 2>/dev/null | sed -n 's/^[[:space:]]*Name: //p' | head -n1)
              [ -n "$name" ] && bt_name[$mac]=$name
            fi
            [ -n "$name" ] || name="Bluetooth device"
            if [ "$state" = "yes" ]; then
              notify bluetooth-active "Bluetooth" "$name connected"
            else
              notify bluetooth-disabled "Bluetooth" "$name disconnected"
            fi
          elif [[ "$line" =~ \[NEW\]\ Device\ (([0-9A-F]{2}:){5}[0-9A-F]{2})\ (.+) ]]; then
            mac="''${BASH_REMATCH[1]}"
            name="''${BASH_REMATCH[3]}"
            [ -n "''${bt_name[$mac]:-}" ] || bt_name[$mac]="$name"
          fi
        done < <(
          # Keep stdin open forever: bluetoothctl quits on EOF otherwise.
          # One sed does both jobs (strip ANSI colors, drop CRs) and needs
          # -u: with an endless upstream it must not block-buffer or the
          # events never reach the read loop. `tr` is deliberately absent:
          # GNU tr block-buffers on a pipe and holds everything back while
          # bluetoothctl stays open (verified 2026-12-26: coreutils 9.12
          # tr -> 0 lines, uutils tr -> passthrough).
          bluetoothctl --monitor < <(tail -f /dev/null) 2>/dev/null |
            sed -u -e $'s/\x1b\\[[0-9;?]*[a-zA-Z]//g' -e 's/\r//g'
        )
        # bluetoothd restarted (or bluetoothctl died): state survives in
        # this shell; relaunch after a short backoff.
        sleep 3
      done
    }

    # ------------------------------------------------------------------
    # Audio sinks (pactl subscribe): reports outputs appearing and
    # disappearing (jack headphones, HDMI/DP audio). Deliberately skips:
    #   * bluez_*        -> Bluetooth audio, already reported by bt_worker;
    #   * alsa_output.usb-* -> USB audio, already reported by usb_worker;
    #   * auto_*         -> null/dummy fallback sinks, not real devices.
    # This keeps a single physical action at one notification.
    # ------------------------------------------------------------------
    declare -A sink_desc=()

    # Emits "index<TAB>name<TAB>description" for every existing sink.
    sink_list() {
      pactl list sinks 2>/dev/null | awk '
        BEGIN { idx = "" }
        /^Sink #/ {
          if (idx != "" && name != "") print idx "\t" name "\t" desc
          idx = $2; sub(/^#/, "", idx); name = ""; desc = ""
        }
        $1 == "Name:" { name = $2 }
        $1 == "Description:" {
          sub(/^[[:space:]]*Description:[[:space:]]*/, "")
          desc = $0
        }
        END {
          if (idx != "" && name != "") print idx "\t" name "\t" desc
        }
      '
    }

    sink_lookup() {
      sink_list | awk -F '\t' -v want="$1" '$1 == want { print $2 "\t" $3; exit }'
    }

    sink_filtered() {
      case "$1" in
        bluez_* | alsa_output.usb-* | auto_*) return 0 ;;
        *) return 1 ;;
      esac
    }

    sink_worker() {
      local line idx info name desc
      while :; do
        # (Re)load existing sinks so a later removal is reportable even
        # though we never saw the sink appear (e.g. service started late).
        while IFS=$'\t' read -r idx name desc; do
          [ -n "$name" ] || continue
          sink_filtered "$name" && continue
          sink_desc[$idx]=$desc
        done < <(sink_list)

        while IFS= read -r line; do
          case "$line" in
            *"Event 'new' on sink #"*)
              idx="''${line##*#}"
              # A reused index must not inherit the previous sink's name.
              unset "sink_desc[$idx]"
              sleep 0.3 # let pactl catch up with the fresh sink
              info=$(sink_lookup "$idx")
              [ -n "$info" ] || continue
              name="''${info%%$'\t'*}"
              desc="''${info#*$'\t'}"
              sink_filtered "$name" && continue
              [ -n "$desc" ] || desc="$name"
              sink_desc[$idx]=$desc
              notify audio-headphones "Audio output" "$desc connected"
              ;;
            *"Event 'remove' on sink #"*)
              idx="''${line##*#}"
              desc="''${sink_desc[$idx]:-}"
              [ -n "$desc" ] || continue
              unset "sink_desc[$idx]"
              notify audio-headphones "Audio output" "$desc disconnected"
              ;;
          esac
        done < <(pactl subscribe 2>/dev/null)
        # pipewire-pulse not up yet (or restarted): relaunch.
        sleep 3
      done
    }

    usb_worker &
    bt_worker &
    sink_worker &
    wait
  '';
in
{
  # Reports USB/Bluetooth/audio-output connect and disconnect events as
  # desktop notifications on both desktop hosts (common/hm is not applied
  # to homelab).
  #
  # Event sources were verified unprivileged on 2026-12-26:
  #   * `udevadm monitor --udev --property` receives udev events as a
  #     normal user;
  #   * `bluetoothctl --monitor` streams Device...Connected changes (plain
  #     dbus-monitor eavesdropping on the *system* bus is denied for
  #     unprivileged clients, so BlueZ's own client is used);
  #   * `pactl subscribe` reports sink new/remove against pipewire-pulse.
  #
  # `default.target` is used on purpose: graphical-session-pre.target is
  # inactive in a greetd/Hyprland session (see keyring.nix).
  systemd.user.services.device-notify = {
    Unit = {
      Description = "Notify on USB/Bluetooth/audio device connections";
      Documentation = [ "man:udevadm(8)" "man:bluetoothctl(1)" "man:pactl(1)" ];
      After = [ "dbus-broker.service" ];
    };

    Service = {
      Type = "simple";
      ExecStart = "${script}";
      Restart = "always";
      RestartSec = 5;
    };

    Install.WantedBy = [ "default.target" ];
  };

  # Start it right away when the config is applied, so the notifications
  # work without waiting for the next login. If the service is already
  # running it keeps the previous script until restarted; a fresh deploy
  # (the normal case) starts the new unit directly. `systemctl --user`
  # needs a running user manager, which is not guaranteed (e.g.
  # `home-manager switch` over SSH), hence the `|| true`.
  home.activation.deviceNotify = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    systemctl --user start device-notify.service \
      >/dev/null 2>&1 || true
  '';
}
