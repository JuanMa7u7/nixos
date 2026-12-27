-- mamalona autostart (nix-managed: hosts/mamalona/hm/host/execs.lua).
-- Deployed as ~/.config/hypr/custom/execs.lua after every switch (full
-- ownership: the end-4 default file is empty). Hand-edits to the deployed
-- file do not survive: edit this source instead.
-- Pattern follows end-4: one-shot commands inside hl.on("hyprland.start").
-- Already covered by end-4, NOT repeated here: gnome-keyring, cliphist
-- watchers, easyeffects, geoclue agent, cursor theme, shell itself.
-- No polkit agent: quickshell provides it (built with SERVICE_POLKIT=ON).
hl.on("hyprland.start", function()
    -- Forward bluetooth media keys to MPRIS
    hl.exec_cmd("mpris-proxy")
    -- Hardware RGB (service is also enabled system-wide)
    hl.exec_cmd("sleep 3 && openrgb --startminimized")
    -- Chat, minimized to tray
    hl.exec_cmd("sleep 3 && vesktop --start-minimized")
    -- Tailscale tray
    hl.exec_cmd("ktailctl")
    -- Steam, silent (programs.steam; mamalona-only)
    hl.exec_cmd("sleep 5 && steam -silent")
    -- Start Instant Replay with this Hyprland session. The 10s delay lets the
    -- session (monitors/DRM) settle before capture starts; it is a precaution,
    -- not a proven fix — if the first attempt still fails, the service wrapper
    -- and Restart=on-failure bring up a fresh one.
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY && sleep 10 && systemctl --user restart gpu-screen-recorder-replay.service")
end)
