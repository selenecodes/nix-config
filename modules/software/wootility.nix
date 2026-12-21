_: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          # Installs Wootility plus udev rules granting the logged-in user
          # access to Wooting hidraw/usb nodes (also enables WebUSB in Chrome).
          hardware.wooting.enable = true;
        };
      };
    }
  ];
}
