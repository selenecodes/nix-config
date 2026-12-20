_: {
  repository.features = [
    {
      homeManager = {
        targets = ["gayming" "rwslaptop" "studio"];
        module = {pkgs, ...}: {
          home.packages = with pkgs; [
            kubectl
            kubectx
            kubernetes-helm
            kind
            tilt
            ctlptl
          ];
        };
      };
    }
  ];
}
