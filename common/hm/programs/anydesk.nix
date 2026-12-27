{ lib, pkgs, inputs, ... }:

let
  pname = "anydesk";
  version = "8.1.1";

  src = pkgs.fetchurl {
    url = "https://download.anydesk.com/linux/anydesk-${version}-amd64.tar.gz";
    hash = "sha256-fYucXuNGRlf99aXJK7PXsbRVNktouLvCpQ+67hmxEsE=";
  };

  pkgsPatchelf = import inputs.nixpkgs-patchelf {
    system = pkgs.stdenv.hostPlatform.system;
  };

  anydesk = pkgs.anydesk.overrideAttrs (oldAttrs: {
    inherit pname version src;
    postFixup = lib.replaceStrings
      [ "patchelf" ]
      [ "${pkgsPatchelf.patchelf}/bin/patchelf" ]
      oldAttrs.postFixup;
  });
in
{
  home.packages = [ anydesk ];
}
