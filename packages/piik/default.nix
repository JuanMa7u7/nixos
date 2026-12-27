{
  autoPatchelfHook,
  fetchurl,
  glib,
  gst_all_1,
  lib,
  libportal,
  makeWrapper,
  stdenv,
  unzip,
}:

let
  pname = "piik";
  version = "3.2.1";

  src = fetchurl {
    url = "https://github.com/TNTcraftHIM/Piik/releases/download/v${version}/piik-app-linux-amd64.zip";
    hash = "sha256:94cfe668a20c34620538b78673345b1883f3ac6f08ad4982693e8e80a968e2db";
  };

  icon = fetchurl {
    url = "https://github.com/TNTcraftHIM/Piik/raw/main/src/client/ui/brand-mark.svg";
    hash = "sha256:b37f4909217c0954b074fa42008f6fd974a1bf4109aa9343a7f8fc483225afc2";
  };

  gstreamerPlugins = with gst_all_1; [
    gstreamer
    gst-plugins-base
    gst-plugins-good
    gst-plugins-bad
  ];

  runtimeLibraries = [
    glib
    libportal
  ]
  ++ gstreamerPlugins;

  pluginPath = lib.makeSearchPath "lib/gstreamer-1.0" gstreamerPlugins;
in
stdenv.mkDerivation {
  inherit pname version src;

  dontUnpack = true;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    unzip
  ];

  buildInputs = runtimeLibraries;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/libexec/${pname}" "$out/bin"
    unzip -q "$src" -d "$out/libexec/${pname}"

    makeWrapper "$out/libexec/${pname}/piik-app" "$out/bin/piik-app" \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath runtimeLibraries}" \
      --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : "${pluginPath}"

    install -Dm644 ${icon} "$out/share/icons/hicolor/scalable/apps/${pname}.svg"

    runHook postInstall
  '';

  meta = with lib; {
    description = "Private screen sharing for friends";
    homepage = "https://github.com/TNTcraftHIM/Piik";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "piik-app";
  };
}
