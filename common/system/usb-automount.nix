{ config, lib, pkgs, userName, ... }:

let
  # udev runs this as root for every added USB block device. Mounts happen in
  # the desktop user's context so udisks2 places the mount under
  # /run/media/<user>/<label> and polkit sees their active session (verified:
  # user-context udisksctl mount of rm=0 bridges works without a password).
  # Absolute store paths only — udev's RUN environment has a minimal PATH.
  automount = pkgs.writeShellScript "usb-automount" ''
    set -u
    dev="$1"

    # Only devices that carry a filesystem: skips partition tables on whole
    # disks and empty card readers. blkid exit!=0 (no filesystem) is fine.
    fstype=$(${pkgs.util-linux}/bin/blkid -o value -s TYPE -- "$dev" 2>/dev/null || true)
    [ -n "$fstype" ] || exit 0

    # Already mounted (fstab or an earlier event)? Nothing to do.
    if ${pkgs.util-linux}/bin/findmnt -n --source "$dev" >/dev/null 2>&1; then
      exit 0
    fi

    exec ${pkgs.util-linux}/bin/runuser -u ${userName} -- \
      ${pkgs.udisks2}/bin/udisksctl mount -b "$dev"
  '';
in
# udisks2 is force-disabled on the headless homelab template, so the rule must
# not exist there (udisksctl would be missing).
lib.mkIf config.services.udisks2.enable {
  services.udev.extraRules = ''
    # Auto-mount USB block devices on plug. DEVPATH is kernel-provided, so this
    # has no ordering dependency on udev's persistent-storage rules (ID_BUS is
    # unreliable for USB-SATA bridges anyway: they report "ata"). Needed so
    # file managers that only list kernel-removable drives (Atlas filters on
    # lsblk rm/hotplug, both reads of the read-only sysfs "removable" attr)
    # can still browse fixed-enclosure drives at /run/media/<user>/.
    ACTION=="add", SUBSYSTEM=="block", ENV{DEVPATH}=="*usb*", RUN+="${automount} $env{DEVNAME}"
  '';
}
