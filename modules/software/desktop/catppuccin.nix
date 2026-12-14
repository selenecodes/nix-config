_: {
  repository.features = [
    {
      homeManager = {
        targets = ["studio"];
        module = {
          catppuccin = {
            enable = true;
            autoEnable = true;
            flavor = "frappe";
            starship.enable = true;
          };
        };
      };
    }
  ];
}
