# Placeholder until the first install. nixos-anywhere overwrites this file
# (`--generate-hardware-config nixos-generate-config`, see scripts/placidity-install.sh);
# commit the generated version afterwards. File systems come from disko.nix.
# Values below: the usual ones for a Mac mini Late 2014 (Macmini7,1, Intel Haswell).
{
  lib,
  modulesPath,
  ...
}:

{
  imports = [ (modulesPath + "/installer/scan/not-detected.nix") ];

  boot.initrd.availableKernelModules = [
    "xhci_pci"
    "ahci"
    "usbhid"
    "usb_storage"
    "sd_mod"
  ];
  boot.kernelModules = [ "kvm-intel" ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.intel.updateMicrocode = lib.mkDefault true;
}
