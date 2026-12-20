/**
  Disk layout of placidity (roadmap #91): the 500 GB SATA SSD in the 2.5" bay.
  GPT, 1 GiB EFI system partition on /boot, ext4 root on the rest; swap as a file.
  nixos-anywhere partitions and formats the disk from this file (all data on it is lost).
*/
{
  disko.devices.disk.main = {
    type = "disk";
    # The 2.5" SanDisk SSD, by id: the Mac mini also holds the original Apple
    # SSD (128 GB, macOS), and sda/sdb can swap between boots.
    device = "/dev/disk/by-id/ata-SanDisk_SSD_PLUS_480GB_2104BN449314";
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
          };
        };
      };
    };
  };
}
