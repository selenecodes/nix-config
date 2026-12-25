{
  device,
  driver,
  interface,
  vm ? false,
}: {
  lib,
  pkgs,
  ...
}: {
  boot.initrd = {
    luks.devices = (
      if vm
      then lib.mkVMOverride
      else lib.id
    ) {cryptroot = {inherit device;};};
    kernelModules = [driver];
    clevisLuksAskpass = {
      enable = true;
      useTang = true;
    };
    systemd.network = {
      enable = true;
      networks."10-tang" = {
        matchConfig.Name = interface;
        networkConfig.DHCP = "ipv4";
        linkConfig.RequiredForOnline = "routable";
      };
      wait-online.timeout = 50;
    };
  };
  environment.systemPackages = [pkgs.clevis pkgs.cryptsetup];
}
