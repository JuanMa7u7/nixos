{
  description = "JuanMa NixOS multi-host configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    # AnyDesk 8.1.0 needs patchelf 0.15.2; newer patchelf breaks its ELF loader.
    nixpkgs-patchelf.url = "github:NixOS/nixpkgs/c59305bab2065cfecc4944690d9eedbb56f3a9fa";

    home-manager.url = "github:nix-community/home-manager";

    
    quickshell = {
      url = "git+https://git.outfoxxed.me/outfoxxed/quickshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    dotfiles = {
      url = "git+https://github.com/end-4/dots-hyprland?submodules=1";
      flake = false;
    };

    illogical-flake = {
      url = "git+https://github.com/soymou/illogical-flake?submodules=1";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.quickshell.follows = "quickshell";
      inputs.nur.follows = "nur";
      inputs.dotfiles.follows = "dotfiles";
    };
    
    zen-browser.url = "github:0xc000022070/zen-browser-flake";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    # Launcher for Minecraft Bedrock Edition (Codeberg)
    trinity-launcher.url = "git+https://codeberg.org/javiercplus/Trinity-Launcher-NIXOS";

    # Elgato 4K60 Pro capture card driver
    sc0710.url = "github:Nakildias/sc0710";

  };

  outputs = inputs:
    let
      system = "x86_64-linux";
      userName = "juan_ma7u7";
      lib = inputs.nixpkgs.lib;

      # mkHost is the single entry point for every host. withHomeManager
      # defaults to true so existing desktop hosts keep their user config;
      # the headless homelab host opts out entirely (no home-manager
      # evaluation, no hosts/<name>/home.nix + hm/ files required).
      mkHost =
        {
          hostName,
          hardwareModules ? [ ],
          extraModules ? [ ],
          withHomeManager ? true,
        }:
        lib.nixosSystem {
          inherit system;

          specialArgs = {
            inherit hostName inputs withHomeManager userName;
          };

          modules =
            [
              {
                nixpkgs.config = {
                  allowUnfree = true;
                  permittedInsecurePackages = [
                    "nodejs-22.12.0"
                    "nodejs-slim-22.12.0"
                  ];
                };

                # Pinned nixpkgs still ships protontricks 1.15.0, which dies
                # with FileNotFoundError on Steam's sharded appinfo cache.
                # Steam's appinfo v42 format replaced the single
                # appcache/appinfo.vdf with appcache/appinfo/appinfo_XX.vdf and
                # then deleted the original, so it never comes back on its own.
                # Upstream fixed this in protontricks 1.15.1; delete this
                # overlay once the pinned nixpkgs provides >= 1.15.1.
                nixpkgs.overlays = [
                  (final: prev:
                    let
                      protonSteamRun =
                        (final.steam.override {
                          extraLibraries =
                            p: with p; [
                              # Fixes installing vcrun2022
                              # https://github.com/Matoking/protontricks/issues/461
                              freetype
                            ];
                        }).run-free;
                    in
                    {
                      protontricks = prev.protontricks.overrideAttrs (old: {
                        version = "1.15.2";
                        src = final.fetchFromGitHub {
                          owner = "Matoking";
                          repo = "protontricks";
                          tag = "1.15.2";
                          hash =
                            "sha256-2QGNnKXQtcbW1/WBrfdHBGn8+mjNUem9EePzNo29MMo=";
                        };

                        # nixpkgs' own patch set for 1.15.2, vendored from
                        # NixOS/nixpkgs@89b4425d. The pinned revision only
                        # carries the 1.15.0 variants, which no longer apply.
                        patches = [
                          (final.replaceVars ./patches/protontricks-steam-run.patch {
                            steamRun = final.lib.getExe protonSteamRun;
                            bash = final.writeShellScript "steam-run-bash" ''
                              exec ${final.lib.getExe protonSteamRun} bash "$@"
                            '';
                          })
                          ./patches/protontricks-revert-vendored-vdf.patch
                        ];
                      });
                    })
                ];
              }
              ./common/default.nix
              ./hosts/${hostName}/hardware-configuration.nix
              ./hosts/${hostName}/configuration.nix
            ]
            ++ hardwareModules
            ++ extraModules;
        };
    in
    {
      packages.${system} = {
        # Standalone build for measuring the theme without a full rebuild:
        # nix build .#og-xbox-plymouth
        og-xbox-plymouth =
          (import inputs.nixpkgs {
            inherit system;
            config.allowUnfree = true;
          }).callPackage ./packages/og-xbox-plymouth {
            srcVideo = ./assets/boot.webm;
          };
      };

      nixosConfigurations = {        thinkpad-l15 = mkHost {
          hostName = "thinkpad-l15";
          hardwareModules = [
            inputs.nixos-hardware.nixosModules.common-cpu-amd
            inputs.nixos-hardware.nixosModules.common-pc
            inputs.nixos-hardware.nixosModules.common-pc-ssd
          ];
        };

        mamalona = mkHost {
          hostName = "mamalona";
          hardwareModules = [
            inputs.nixos-hardware.nixosModules.common-pc
            inputs.nixos-hardware.nixosModules.common-pc-ssd
            inputs.nixos-hardware.nixosModules.common-gpu-nvidia
            inputs.sc0710.nixosModules.default
          ];
        };

        # Headless homelab server (HP Pavilion dm1 / AMD E-350, then a
        # ThinkCentre/EliteDesk mini PC). No desktop stack, no home-manager.
        # The whole server stack lives in common/server/ so desktop hosts
        # are completely unaffected.
        homelab = mkHost {
          hostName = "homelab";
          withHomeManager = false;
          extraModules = [ ./common/server ];
        };
      };
    };
}
