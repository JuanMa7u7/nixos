{ pkgs, pkgs-edge, inputs, ... }:
let
  stablePkgs = with pkgs; [
    gamemode
    mangohud
    lutris
    android-tools
    protonup-ng
    gamescope
    protontricks
    steam-run
    vulkan-tools
    winetricks
    protonup-qt
    mangojuice
    openrgb-with-all-plugins
    lsfg-vk
    piper
    libratbag
    # bottles  # temporarily disabled - patool test issue
    prismlauncher
    dolphin-emu
    # pcsx2  # temporarily disabled - FFmpeg API build failure
    # rpcs3  # temporarily disabled - FFmpeg API build failure
    # shadps4
    inputs.trinity-launcher.packages.${pkgs.stdenv.hostPlatform.system}.default
    lsfg-vk
    lsfg-vk-ui
    umu-launcher
    moonlight-qt
    # CUDA-enabled so NVENC hardware encoding works. The default nixpkgs
    # build compiles CUDA out (nixpkgs#559144) and cannot load
    # libcuda/libnvidia-encode, silently falling back to software libx264 —
    # which saturates the CPU during game streaming and starves audio
    # threads (crackling on the client).
    (sunshine.override { cudaSupport = true; })
  ];
  edgePkgs = with pkgs-edge; [
  ];
in
{
  home.packages = stablePkgs ++ edgePkgs;
}
