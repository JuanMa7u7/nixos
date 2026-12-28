{ pkgs, userName, ... }:
{
  imports = [
    ./openrgb.nix
    ./hyprland.nix
    ./fonts.nix
    ./upstream-compat.nix
    ./audio.nix
    ./plymouth.nix
    ./keyring.nix
    ./owly.nix
  ];

  # Prevent /boot from filling up again (see thinkpad-l15 2026-09-30: 511M
  # EFI partition hit 100% on stale systemd-boot kernels + 100+ loader
  # entries). Caps GRUB menu entries and garbage-collects weekly.
  # NOTE: plymouth.nix force-lowers both loaders to 3 entries to fit the
  # 1080p60 og-xbox frame set in initrd (approved trade-off to keep 60fps).
  boot.loader.grub.configurationLimit = 10;
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  # Local time for both hosts (was defaulting to UTC).
  time.timeZone = "America/Mexico_City";
  programs.zsh.enable = true;

  nix.settings.experimental-features = ["nix-command" "flakes"];

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [ 5900 5901 ];
  };

  boot.extraModprobeConfig = ''
    options bluetooth disable_ertm=Y
    options btusb enable_autosuspend=n
  '';

  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
    settings = {
      General = {
        Experimental = true;
        FastConnectable = true;
        JustWorksRepairing = "always";
        # LE bonds with Xbox controllers stay incomplete without host privacy:
        # the controller later rejects encryption and reconnects fail with
        # "Authentication Failure". See xpadneo docs/TROUBLESHOOTING.md
        # ("Controller Keeps Blinking After Pairing") and
        # ValveSoftware/SteamOS#3058. Requires removing the old bond and
        # re-pairing the controller after this option is activated.
        Privacy = "device";
      };
      # Xbox Series controllers (LE) run at 100 Hz internally but do not
      # negotiate connection parameters properly; these are xpadneo's
      # recommended values (docs/TROUBLESHOOTING.md, "High Latency or Lost
      # Button Events with Bluetooth LE"). Applies to all LE devices.
      LE = {
        MinConnectionInterval = 7;
        MaxConnectionInterval = 9;
        ConnectionLatency = 0;
        ConnectionSupervisionTimeout = 200;
      };
      Policy.AutoEnable = true;
    };
  };

  hardware.xpadneo.enable = true;
  services.blueman.enable = true;

  environment.sessionVariables = {
    PRISMA_FMT_BINARY = "${pkgs.prisma-engines_6}/bin/prisma-fmt";
    PRISMA_QUERY_ENGINE_BINARY = "${pkgs.prisma-engines_6}/bin/query-engine";
    PRISMA_QUERY_ENGINE_LIBRARY = "${pkgs.prisma-engines_6}/lib/libquery_engine.node";
    PRISMA_SCHEMA_ENGINE_BINARY = "${pkgs.prisma-engines_6}/bin/schema-engine";
  };

  users.users.${userName} = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "video" "docker" "games" "render"];
    shell = pkgs.zsh;
  };

  services.flatpak.enable = true;
  xdg.portal.enable = true;

  boot.supportedFilesystems = [ "ntfs" "exfat" ];
  security.polkit.enable = true;

  services = {
    gvfs.enable = true;
    udisks2.enable = true;
    tailscale.enable = true;
    printing = {
      enable = true;
      drivers = with pkgs; [ gutenprint ];
    };
  };

  services.owly.enable = true;
  # MT7922/RZ616 (mt7921e, PCI ID 14c3:0616) requires Owly's opt-in.
  services.owly.settings.allow_untested = true;

  virtualisation.docker = {
    enable = true;
    enableOnBoot = true;
    daemon.settings.dns = [ "1.1.1.1" "8.8.8.8" ];
  };

  environment.systemPackages = with pkgs; [
    docker-compose
    tailscale
    system-config-printer
    icu
  ];

  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [ icu ];

  openrgb.enable = true;

  programs.appimage = {
    enable = true;
    binfmt = true;
    package = pkgs.appimage-run.override {
      extraPkgs = pkgs: with pkgs; [
        vulkan-loader
        libglvnd
        libx11
        libxext
        libxrandr
        libxcursor
        libxi
        wayland
      ];
    };
  };
}
