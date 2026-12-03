{ pkgs, ... }:

let 

  insiders = (pkgs.vscode.override { 
    isInsiders = true;
    commandLineArgs = "--password-store='kwalletd6'";
  }).overrideAttrs (oldAttrs: rec {
  src = (builtins.fetchTarball {
    url = "https://code.visualstudio.com/sha/download?build=insider&os=linux-x64";
    sha256 = "01ln0dv9f3dpvh9q2jplmjv8ldidpxgycl0k5nnrdkkzn28r60y2";
  });
  version = "latest";
  dontStrip = true;

  buildInputs = oldAttrs.buildInputs ++ [ pkgs.krb5 ];
});

 in
{
  programs.vscode = {
    enable = true;
    # Work around Electron on Linux resolving system-ui to an incorrect font.
    package = pkgs.vscode.override {
      commandLineArgs = "--system-font-family='DejaVu Sans'";
    };
    # package = insiders.fhs;

    # Shared base settings for every desktop host. `mutableUserSettings`
    # merges the declared keys into the real settings.json on each activation
    # (declared keys win, everything else stays editable in the UI).
    # Extensions, keybindings, snippets, and tasks are NOT managed here: they
    # are owned by VS Code's built-in Settings Sync. See docs/ARCHITECTURE.md.
    profiles.default = {
      mutableUserSettings = true;
      userSettings = ../confs/vscode/settings.json;
    };
  };
}
