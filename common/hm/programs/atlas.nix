{ lib, pkgs, ... }:

let
  pname = "atlas";
  version = "0.3.4";

  # Keep the version, release URL, and fixed hash in sync when updating this AppImage.
  src = pkgs.fetchurl {
    url = "https://github.com/neondeex/atlas-filemanager/releases/download/v${version}/Atlas-${version}-x86_64.AppImage";
    hash = "sha256:42b4e350767cb93ac3fc3d58b947f30fc235641e9671b59692ed2e80c5ae24ba";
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

  # Right-click unmount for mounted removable-media folders. Guarded to
  # /run/media (udisks-managed mounts) so fstab mounts (/mnt, /boot, ...) can
  # never be unmounted from Atlas.
  unmountDrive = pkgs.writeShellScriptBin "atlas-unmount-drive" ''
    set -u
    target="''${1:?target required}"
    case "$target" in
      /run/media/* | /media/*) ;;
      *)
        echo "atlas-unmount-drive: refusing to unmount '$target' (not a removable-media mount)" >&2
        exit 1
        ;;
    esac
    # Resolves the mount containing the target (works from subfolders too).
    src=$(findmnt -n -o SOURCE --target "$target") || exit 1
    exec udisksctl unmount -b "$src"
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
    unmountDrive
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

  # Local declarative extension: right-click "Open with <app>" entries. Atlas
  # 0.1.10 only has a native Open-with chooser on Windows (see its OSS_PLAN),
  # so these declarative context_menu commands provide it on Linux. Commands
  # are hidden automatically when their `requires` binary is not on PATH.
  xdg.dataFile."atlas/extensions/atlas-open-with/extension.toml".text = ''
    id = "atlas-open-with"
    name = "Open with"
    version = "0.1.0"
    author = "juan_ma7u7"
    description = "Right-click Open with entries for common file types"
    kind = "declarative"

    [[commands]]
    id = "open-with-gimp"
    title = "Open with GIMP"
    context_menu = true
    per_file = true
    requires = ["gimp"]
    run = "gimp {input}"
    accepts = { extensions = ["jpg", "jpeg", "png", "webp", "gif", "bmp", "tiff", "tif"] }

    [[commands]]
    id = "open-with-blender"
    title = "Open with Blender"
    context_menu = true
    per_file = true
    requires = ["blender"]
    run = "blender {input}"
    accepts = { extensions = ["3mf", "stl", "obj"] }

    [[commands]]
    id = "open-with-orca"
    title = "Open with OrcaSlicer"
    context_menu = true
    per_file = true
    requires = ["orca-slicer"]
    run = "orca-slicer {input}"
    accepts = { extensions = ["gcode", "gco"] }

    [[commands]]
    id = "open-with-onlyoffice"
    title = "Open with OnlyOffice"
    context_menu = true
    per_file = true
    requires = ["onlyoffice-desktopeditors"]
    run = "onlyoffice-desktopeditors {input}"
    accepts = { extensions = ["pdf", "doc", "docx", "odt", "rtf", "xls", "xlsx", "ods", "ppt", "pptx", "odp"] }

    [[commands]]
    id = "open-with-zen"
    title = "Open with Zen"
    context_menu = true
    per_file = true
    requires = ["zen-beta"]
    run = "zen-beta {input}"
    accepts = { extensions = ["html", "htm", "xhtml"] }
  '';

  # Local declarative extension: right-click "Unmount drive" on folders. The
  # helper itself refuses anything outside /run/media, so the entry is a safe
  # no-op elsewhere (Atlas has no path-based menu filtering).
  xdg.dataFile."atlas/extensions/atlas-unmount/extension.toml".text = ''
    id = "atlas-unmount"
    name = "Drive Unmount"
    version = "0.1.0"
    author = "juan_ma7u7"
    description = "Right-click unmount for mounted removable-media folders"
    kind = "declarative"

    [[commands]]
    id = "unmount-drive"
    title = "Unmount drive"
    context_menu = true
    per_file = true
    requires = ["atlas-unmount-drive"]
    run = "atlas-unmount-drive {input}"
    accepts = { dirs = true }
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
