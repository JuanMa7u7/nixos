{ lib, pkgs, ... }:

let
  pname = "atlas";
  version = "0.1.10";

  # Keep the version, release URL, and fixed hash in sync when updating this AppImage.
  src = pkgs.fetchurl {
    url = "https://github.com/neondeex/atlas-filemanager/releases/download/v${version}/Atlas-${version}-x86_64.AppImage";
    hash = "sha256-/7e4ZuHlTwAbKfDGKeXYjqRFUPGxzGv9cN7Rc4iZflE=";
  };

  # Placeholder folder icon for now. The AppImage itself ships
  # usr/share/icons/hicolor/512x512/apps/atlas.png if the official icon is wanted later.
  icon = pkgs.writeText "${pname}.svg" ''
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" aria-hidden="true">
      <path fill="#C97B23" d="M48 112a32 32 0 0 1 32-32h112a32 32 0 0 1 22.6 9.4L256 128h192a32 32 0 0 1 32 32v232a32 32 0 0 1-32 32H80a32 32 0 0 1-32-32z"/>
      <path fill="#F2A93B" d="M48 184h416v176a32 32 0 0 1-32 32H80a32 32 0 0 1-32-32z"/>
      <path fill="#FFD98E" d="M48 184h416v24H48z"/>
    </svg>
  '';

  # Extracts the preview PNG that slicers embed in 3MF archives. The priority
  # list was verified against ~130 real files in ~/Downloads (Metadata/thumbnail.png,
  # Auxiliaries/.thumbnails/*, Metadata/plate_1.png). Exits non-zero when no
  # PNG preview exists, so Atlas falls back to the file-type glyph.
  thumb3mf = pkgs.writeShellScriptBin "atlas-3mf-thumb" ''
    set -u
    input="''${1:?input required}"
    output="''${2:?output required}"
    unzip="${pkgs.unzip}/bin/unzip"
    names=$("$unzip" -Z1 "$input" 2>/dev/null) || exit 1
    [ -n "$names" ] || exit 1
    for entry in \
      "Metadata/thumbnail.png" \
      "Auxiliaries/.thumbnails/thumbnail_middle.png" \
      "Auxiliaries/.thumbnails/thumbnail_3mf.png" \
      "Auxiliaries/.thumbnails/thumbnail_small.png" \
      "Metadata/plate_1.png" \
      "Metadata/plate_1_small.png" \
      "Metadata/top_1.png"
    do
      if printf '%s\n' "$names" | grep -Fxq "$entry"; then
        tmp=$(mktemp)
        if "$unzip" -p "$input" "$entry" >"$tmp" 2>/dev/null && [ -s "$tmp" ]; then
          magic=$(head -c4 "$tmp" | od -An -tx1 | tr -d ' \n')
          if [ "$magic" = "89504e47" ]; then
            mv "$tmp" "$output"
            exit 0
          fi
        fi
        rm -f "$tmp"
      fi
    done
    exit 1
  '';

  atlas = pkgs.appimageTools.wrapType2 {
    inherit pname version src;

    extraPkgs = pkgs: with pkgs; [
      # libgcc_s/libstdc++: NEEDED by the native binary, not part of the AppImage FHS defaults
      stdenv.cc.cc.lib
    ];

    extraInstallCommands = ''
      if [ -e "$out/bin/${pname}-${version}" ]; then
        mv "$out/bin/${pname}-${version}" "$out/bin/${pname}"
      fi

      install -Dm644 ${icon} "$out/share/icons/hicolor/scalable/apps/${pname}.svg"
    '';

    meta = with lib; {
      description = "Modern file manager built with Rust and GPUI";
      homepage = "https://github.com/neondeex/atlas-filemanager";
      license = licenses.agpl3Plus;
      sourceProvenance = with sourceTypes; [ binaryNativeCode ];
      platforms = [ "x86_64-linux" ];
      mainProgram = pname;
    };
  };
in
{
  home.packages = [
    atlas
    thumb3mf
  ];

  # Local declarative extension: Atlas picks up thumbnail commands whose
  # `requires` binaries are on PATH and caches the PNG as the grid thumbnail.
  xdg.dataFile."atlas/extensions/atlas-3mf-thumbs/extension.toml".text = ''
    id = "atlas-3mf-thumbs"
    name = "3MF Thumbnails"
    version = "0.1.0"
    author = "juan_ma7u7"
    description = "Grid thumbnails for 3MF files using the preview embedded by slicers"
    kind = "declarative"

    [[commands]]
    id = "thumb-3mf"
    title = "3MF thumbnail"
    thumbnail = true
    requires = ["atlas-3mf-thumb"]
    run = "atlas-3mf-thumb {input} {output}"
    accepts = { extensions = ["3mf"] }
  '';

  xdg.desktopEntries.atlas = {
    name = "Atlas";
    genericName = "File Manager";
    comment = "Modern cross-platform file manager";
    exec = "${lib.getExe atlas} %F";
    icon = pname;
    terminal = false;
    type = "Application";
    categories = [
      "System"
      "FileManager"
      "Utility"
    ];
    # Registering inode/directory makes Atlas a candidate to open folders and
    # to be selected as the default file manager (mirrors the upstream entry).
    mimeType = [ "inode/directory" ];
    startupNotify = true;
    settings = {
      Keywords = "files;folders;explorer;manager;";
      StartupWMClass = pname;
    };
  };
}
