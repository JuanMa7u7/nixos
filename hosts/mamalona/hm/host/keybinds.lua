-- mamalona host keybinds (nix-managed: hosts/mamalona/hm/host/keybinds.lua).
-- Re-appended to ~/.config/hypr/custom/keybinds.lua after every switch.
-- end-4 already binds SUPER+T/E/W/C/Q/F via first-available app launchers,
-- so only host-specific additions live here (adding those would double-fire).
hl.bind("SUPER + ALT + H", hl.dsp.exec_cmd('kitty zsh -lc "ssh $USER@thinkpad-l15"'), { description = "SSH to thinkpad-l15" })
hl.bind("SUPER + ALT + F10", hl.dsp.exec_cmd("gsr-cli -ipc \"${XDG_RUNTIME_DIR:-/run/user/1000}/gsr-replay.sock\" save-replay || notify-send -u critical 'Screen recorder' 'Could not save the replay'"), { description = "Save last 60 seconds" })
-- Toggle the replay buffer on/off (reset-failed first so a unit that gave up
-- retrying after a broken portal session can be started again).
hl.bind("SUPER + ALT + F9", hl.dsp.exec_cmd("if systemctl --user is-active --quiet gpu-screen-recorder-replay.service; then systemctl --user stop gpu-screen-recorder-replay.service; notify-send -u low 'Screen recorder' 'Instant replay OFF'; else systemctl --user reset-failed gpu-screen-recorder-replay.service; if systemctl --user start gpu-screen-recorder-replay.service; then notify-send -u low 'Screen recorder' 'Instant replay ON'; else notify-send -u critical 'Screen recorder' 'Could not start the replay buffer'; fi; fi"), { description = "Toggle screen recording" })
-- Cycle the display being recorded: switch-recording-display.sh writes the
-- state file the service wrapper reads and restarts the buffer (the current
-- 60s buffer is discarded on a switch). SUPER+ALT+F11/F12 are NOT free: the
-- upstream hyprland/keybinds.lua claims them for hidden notification demos,
-- and Hyprland runs every matching bind, so F11 used to fire both.
hl.bind("SUPER + ALT + D", hl.dsp.exec_cmd("$HOME/.config/hypr/custom/scripts/switch-recording-display.sh"), { description = "Change recorded display" })
-- NOTE: SUPER+T opens kitty via common/hm/variables.lua (terminal override),
-- so no separate kitty bind is needed here.
