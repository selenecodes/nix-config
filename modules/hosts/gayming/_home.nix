{
  environment.persistence."/persist".users.selene.directories = [
    "Desktop"
    "Documents"
    "Downloads"
    "Music"
    "Pictures"
    "Public"
    "Templates"
    "Videos"
    "Projects"
    "nix-config"
    # Keep login databases, session history, extensions and their storage together.
    # Home Manager generates Zen's profiles.ini outside the persistent profile.
    {
      directory = ".config/zen/personal";
      mode = "0700";
    }
    {
      directory = ".config/google-chrome";
      mode = "0700";
    }
    {
      directory = ".config/mozilla/firefox";
      mode = "0700";
    }
    # Native games may save in Unity's config directory or the install tree.
    ".config/unity3d"
    ".local/share/lutris"
    {
      directory = ".local/share/Steam";
      mode = "0700";
    }
    {
      directory = "certs";
      mode = "0700";
    }
    {
      directory = ".ssh";
      mode = "0700";
    }
    {
      directory = ".gnupg";
      mode = "0700";
    }
    {
      directory = ".local/share/keyrings";
      mode = "0700";
    }
  ];
}
