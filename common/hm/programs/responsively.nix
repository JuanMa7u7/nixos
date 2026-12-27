{ lib, pkgs, ... }:

let
  pname = "responsively";
  version = "2.0.1";

  src = pkgs.fetchurl {
    url = "https://github.com/responsively-org/responsively-app-releases/releases/download/v${version}/ResponsivelyApp-${version}.AppImage";
    hash = "sha256-pH2oPQ7Afdv0nhKp/Vwsu4s2XqawDiclZfdvgOgVH1A=";
  };

  icon = pkgs.fetchurl {
    url = "https://github.com/responsively-org/responsively-app/raw/refs/heads/main/desktop-app/assets/icon.svg";
    hash = "sha256-Qhmdd5gEfkrGepYf2QtvvHsirNCwoJ9WIEHC9SWTWU4=";
  };

  responsively = pkgs.appimageTools.wrapType2 {
    inherit pname version src;

    extraInstallCommands = ''
      if [ -e "$out/bin/${pname}-${version}" ]; then
        mv "$out/bin/${pname}-${version}" "$out/bin/${pname}"
      fi

      install -Dm644 ${icon} "$out/share/icons/hicolor/scalable/apps/${pname}.svg"
    '';

    meta = with lib; {
      description = "Responsively AppImage wrapper";
      homepage = "https://responsively.app/";
      sourceProvenance = with sourceTypes; [ binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
      mainProgram = pname;
    };
  };
in
{
  home.packages = [ responsively ];

  xdg.desktopEntries.responsively = {
    name = "Responsively";
    comment = "Browser for responsive web development";
    exec = "${lib.getExe responsively}";
    icon = "responsively";
    terminal = false;
    type = "Application";
    categories = [
      "Development"
      "WebDevelopment"
      "Utility"
    ];
    startupNotify = true;
  };
}