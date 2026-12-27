{ lib, pkgs, ... }:

let
  pname = "quiver-launcher";
  version = "4.4.1";

  # Upstream moved the repo to the QuiverLauncher org and renamed the asset
  # to QuiverLauncher_<version>_amd64.AppImage.
  appImage = pkgs.fetchurl {
    url = "https://github.com/QuiverLauncher/quiver-launcher/releases/download/v${version}/QuiverLauncher_${version}_amd64.AppImage";
    hash = "sha256:0b80d7f3b3ff894714b6a9349d86fadb5aaab0755c8365745d94f692552a11e3";
  };

  # All 4.x AppImages embed a DWARFS filesystem payload, which nixpkgs'
  # appimageTools (unsquashfs) cannot extract. Extract the payload with
  # dwarfs and repack the unmodified ELF stub plus a squashfs payload so
  # wrapType2 can process it. The ELF stub is never executed: wrapType2
  # extracts the image at build time and runs the inner binary via FHS.
  src = pkgs.runCommand "${pname}-${version}-appimage" {
    nativeBuildInputs = [ pkgs.binutils pkgs.dwarfs pkgs.squashfsTools ];
  } ''
    offset=$(readelf -h ${appImage} | awk '
      /Start of section headers/  { e_shoff = $5 }
      /Size of section headers/   { e_shentsize = $5 }
      /Number of section headers/ { e_shnum = $5 }
      END { print e_shoff + e_shentsize * e_shnum }')
    tail -c +$((offset + 1)) ${appImage} > payload.dwarfs
    mkdir root
    dwarfsextract -i payload.dwarfs -o root --skip-devices --skip-specials
    mksquashfs root payload.squashfs -comp zstd -noappend -quiet
    head -c "$offset" ${appImage} > "$out"
    cat payload.squashfs >> "$out"
  '';

  icon = pkgs.fetchurl {
    url = "https://quiverlauncher.com/quiver-icon-96.png";
    hash = "sha256-4qHu43cwIAVoIr2VJRjRJlq5tzWnBM4421KQ53GaHIQ=";
  };

  quiverLauncher = pkgs.appimageTools.wrapType2 {
    inherit pname version src;

    extraPkgs = pkgs: [ pkgs.icu ];

    extraInstallCommands = ''
      if [ -e "$out/bin/${pname}-${version}" ]; then
        mv "$out/bin/${pname}-${version}" "$out/bin/${pname}"
      fi

      install -Dm644 ${icon} "$out/share/icons/hicolor/96x96/apps/${pname}.png"
    '';

    meta = with lib; {
      description = "Quiver Launcher";
      homepage = "https://quiverlauncher.com/";
      sourceProvenance = with sourceTypes; [ binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
      mainProgram = pname;
    };
  };
in
{
  home.packages = [ quiverLauncher ];

  xdg.desktopEntries.quiver-launcher = {
    name = "Quiver Launcher";
    comment = "Quiver Launcher";
    exec = "${quiverLauncher}/bin/${pname}";
    icon = pname;
    terminal = false;
    type = "Application";
    categories = [
      "Game"
      "Utility"
    ];
    startupNotify = true;
  };
}
