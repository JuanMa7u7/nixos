{ pkgs, ... }:
let
  # gsr does not exit when its capture stream dies: it keeps running and
  # encodes the last frame forever, so every saved replay is a single still
  # image. Journal evidence (22 starts / 21 failures since Dec 19): with
  # portal capture the stream errored ~3s after a session start with
  #   gsr error: pipewire: error id:2 seq:47 res:-32: no more input formats
  # while mid-session starts succeeded. Recording now uses direct KMS capture
  # (-w <monitor>), which avoids the portal path entirely, but the watcher
  # below is kept for portal mode (still selectable by hand in the state file)
  # and for any future stream-level failure.
  #
  # Capture target: a monitor name (default DP-2) from the state file written
  # by switch-recording-display.sh, or "portal". The target is validated
  # against the displays gsr itself reports so a disconnected display cannot
  # leave the unit restart-looping.
  #
  # Audio: one track mixing desktop audio with the microphone ("|" mixes
  # within a single -a argument; separate -a arguments would create separate
  # tracks, and a player that only plays track 1 would then look mic-less).
  # Muting the mic (SUPER + ALT + M) just mixes in silence.
  replayScript = pkgs.writeShellScript "gpu-screen-recorder-replay" ''
    mkdir -p "$HOME/Videos/Clips"

    # systemd's `kill` broadcasts to the whole cgroup, so a stray SIGUSR1 used
    # to kill this wrapper (the unit's main process) instead of gsr, taking the
    # unit down without saving anything. Ignore the replay/save signals here
    # and in the log tee; gsr receives them directly when they are meant for it.
    # (double quotes on purpose: a pair of single quotes would end the Nix
    # indented string this script lives in)
    trap "" USR1 USR2

    state="$HOME/.config/gpu-screen-recorder/record-output"
    target="$(${pkgs.coreutils}/bin/cat "$state" 2>/dev/null || true)"
    [ -n "$target" ] || target="DP-2"

    monitors="$(${pkgs.gpu-screen-recorder}/bin/gpu-screen-recorder --list-monitors 2>/dev/null | ${pkgs.coreutils}/bin/cut -d'|' -f1)"
    if [ "$target" != "portal" ] && ! printf '%s\n' "$monitors" | ${pkgs.gnugrep}/bin/grep -qxF "$target"; then
      target="$(printf '%s\n' "$monitors" | ${pkgs.coreutils}/bin/head -n1)"
      [ -n "$target" ] || target="portal"
    fi
    echo "gpu-screen-recorder: recording target: $target" >&2

    log="''${XDG_RUNTIME_DIR:-/tmp}/gpu-screen-recorder-replay.log"
    : > "$log"

    ${pkgs.gpu-screen-recorder}/bin/gpu-screen-recorder \
      -w "$target" \
      -f 60 \
      -a "default_output|default_input" \
      -c mp4 \
      -r 60 \
      -bm cbr \
      -q 40000 \
      -sc ${saveNotifyScript} \
      -ipc "''${XDG_RUNTIME_DIR:-/run/user/1000}/gsr-replay.sock" \
      -o "$HOME/Videos/Clips" \
      2> >({ trap "" USR1 USR2; exec ${pkgs.coreutils}/bin/tee "$log" >&2; }) &
    recorder=$!

    while kill -0 "$recorder" 2>/dev/null; do
      if ${pkgs.gnugrep}/bin/grep -q "gsr error: pipewire: error" "$log" 2>/dev/null; then
        echo "gpu-screen-recorder: capture stream died, exiting for systemd restart" >&2
        # Bounded shutdown: never wait forever on a wedged recorder, otherwise
        # the unit would stay "active" and systemd would never restart it.
        kill -INT "$recorder" 2>/dev/null || true
        for _ in 1 2 3 4 5; do
          kill -0 "$recorder" 2>/dev/null || break
          ${pkgs.coreutils}/bin/sleep 1
        done
        kill -KILL "$recorder" 2>/dev/null || true
        wait "$recorder" 2>/dev/null || true
        exit 1
      fi
      ${pkgs.coreutils}/bin/sleep 2
    done

    wait "$recorder"
  '';

  # gsr -sc hook: runs after a save completes (verified with gsr 6.1.7:
  # "$1" = file path, "$2" = type: replay|regular|screenshot). It does NOT run
  # when a save fails, so this only ever reports successful saves.
  saveNotifyScript = pkgs.writeShellScript "gpu-screen-recorder-notify" ''
    file="''${1:-}"
    kind="''${2:-recording}"
    [ -n "$file" ] || exit 0
    # Belt-and-braces: the unit already has the session bus address, but fall
    # back to the standard user-bus socket so notify-send cannot fail silently.
    export DBUS_SESSION_BUS_ADDRESS="''${DBUS_SESSION_BUS_ADDRESS:-unix:path=''${XDG_RUNTIME_DIR:-/run/user/1000}/bus}"
    ${pkgs.libnotify}/bin/notify-send -u low -t 5000 "Screen recorder" "$kind saved: $(${pkgs.coreutils}/bin/basename "$file")"
  '';
in
{
  imports = [
    ./host.nix
  ];

  # Started from mamalona's Hyprland startup hook after importing the Wayland
  # session environment.
  systemd.user.services.gpu-screen-recorder-replay = {
    Unit = {
      Description = "GPU Screen Recorder 60-second replay buffer";
      # The wrapper exits non-zero when the capture stream dies: retry while
      # the session settles, but stop retrying if capture stays broken
      # (the unit then stays failed until manually started again).
      StartLimitIntervalSec = "300";
      StartLimitBurst = "10";
    };

    Service = {
      ExecStart = "${replayScript}";
      KillSignal = "SIGINT";
      TimeoutStopSec = "15s";
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };
}
