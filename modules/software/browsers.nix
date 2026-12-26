{inputs, ...}: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {pkgs, ...}: {
          environment.systemPackages = [pkgs.google-chrome];
        };
      };
      homeManager = {
        targets = ["*"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: let
          essentialPin = container: url: position: {
            inherit container url position;
            isEssential = true;
          };
          commonSearch = {
            force = true;
            default = "google";
            engines = {
              google = {
                name = "Google";
                urls = [{template = "https://www.google.com/search?q={searchTerms}";}];
              };
              github = {
                name = "GitHub";
                definedAliases = ["@gh"];
                urls = [{template = "https://github.com/search?q={searchTerms}";}];
              };
              gmail = {
                name = "Gmail";
                definedAliases = ["@gmail"];
                urls = [{template = "https://mail.google.com/mail/ca/u/0/#apps/{searchTerms}";}];
              };
              gitlab = {
                name = "GitLab";
                definedAliases = ["@gl"];
                urls = [{template = "https://gitlab.at.rws.nl/data_en_ai_lab?filter={searchTerms}";}];
              };
            };
          };
          profileSettings = {
            "zen.welcome-screen.seen" = true;
            "browser.aboutwelcome.enabled" = false;
            "browser.startup.homepage_override.mstone" = "ignore";
            "browser.shell.checkDefaultBrowser" = false;
            "signon.rememberSignons" = false;
            "signon.autofillForms" = false;
            "extensions.formautofill.addresses.enabled" = false;
            "extensions.formautofill.creditCards.enabled" = false;
            "browser.formfill.enable" = false;
            "zen.view.show-newtab-button-top" = false;
            "zen.workspaces.wrap-around-navigation" = false;
            "zen.workspaces.swipe-actions.edge-actions" = true;
            "zen.library.enabled" = true;
            "zen.library.last-tab" = "media";
          };
        in {
          imports = [inputs.zen-browser.homeModules.beta];
          programs.zen-browser = {
            enable = true;
            setAsDefaultBrowser = true;
            nativeMessagingHosts = [pkgs._1password-gui];
            policies.ExtensionSettings = {
              "{d634138d-c276-4fc8-924b-40a0ea21d284}" = {
                installation_mode = "force_installed";
                install_url = "https://addons.mozilla.org/firefox/downloads/latest/1password-x-password-manager/latest.xpi";
              };
              "uBlock0@raymondhill.net" = {
                installation_mode = "force_installed";
                install_url = "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi";
              };
            };
            profiles = {
              personal = {
                id = 0;
                isDefault = true;
                containersForce = true;
                containers.Personal = {
                  id = 1;
                  color = "purple";
                  icon = "fingerprint";
                };
                containers.Work = {
                  id = 2;
                  color = "blue";
                  icon = "briefcase";
                };
                search = commonSearch;
                settings = profileSettings;
                spacesForce = true;
                spaces.Personal = {
                  container = 1;
                  position = 1000;
                  icon = "chrome://browser/skin/zen-icons/selectable/planet.svg";
                  theme = {
                    colors = [
                      {
                        red = 237;
                        green = 199;
                        blue = 120;
                        algorithm = "complementary";
                        primary = true;
                        lightness = 70;
                        position = {
                          x = 215;
                          y = 210;
                        };
                        type = "explicit-lightness";
                      }
                      {
                        red = 121;
                        green = 158;
                        blue = 236;
                        algorithm = "complementary";
                        primary = false;
                        lightness = 70;
                        position = {
                          x = 143;
                          y = 148;
                        };
                        type = "explicit-lightness";
                      }
                    ];
                    opacity = 0.8;
                  };
                  pins = {
                    Gmail = essentialPin 1 "https://mail.google.com/mail/u/0/" 1;
                    YouTube = essentialPin 1 "https://yt.intranet.seleneblok.com/" 2;
                    YouTubeMusic = essentialPin 1 "https://music.youtube.com/" 3;
                    UniFi = essentialPin 1 "https://unifi.seleneblok.com/network/default/devices" 4;
                    WhatsApp = essentialPin 1 "https://web.whatsapp.com/" 5;
                    Komodo = essentialPin 1 "https://komodo.intranet.seleneblok.com/" 6;
                    Dashboard = essentialPin 1 "http://10.10.40.10:8080/Dashboard" 7;
                  };
                };
                spaces.Work = {
                  container = 2;
                  position = 2000;
                  icon = "chrome://browser/skin/zen-icons/selectable/flag.svg";
                  theme = {
                    colors = [
                      {
                        red = 156;
                        green = 175;
                        blue = 252;
                        algorithm = "complementary";
                        primary = true;
                        lightness = 80;
                        position = {
                          x = 172;
                          y = 171;
                        };
                        type = "explicit-lightness";
                      }
                      {
                        red = 253;
                        green = 235;
                        blue = 155;
                        algorithm = "complementary";
                        primary = false;
                        lightness = 80;
                        position = {
                          x = 186;
                          y = 187;
                        };
                        type = "explicit-lightness";
                      }
                    ];
                    opacity = 0.8;
                  };
                  pins = {
                    GitLab = essentialPin 2 "https://gitlab.at.rws.nl/data_en_ai_lab/projects/rws-webui/-/boards" 1;
                    AzurePortal = essentialPin 2 "https://portal.azure.com/#home" 2;
                    SharePoint = essentialPin 2 "https://rijkswaterstaat-my.sharepoint.com/" 3;
                    Microsoft365 = essentialPin 2 "https://m365.cloud.microsoft/apps" 4;
                    Werkplek = essentialPin 2 "https://werkplek.rws.nl/" 5;
                    AzureDevOps = essentialPin 2 "https://dev.azure.com/Rijkswaterstaat/DatalabOps/_git/" 6;
                    Teams = essentialPin 2 "https://teams.cloud.microsoft/" 7;
                  };
                  routes = {
                    gitlab.reference = "gitlab.at.rws.nl";
                    azure.reference = "https?://.*\\.azure\\.com";
                    azure.matchType = "regex";
                  };
                };
              };
            };
          };
          # The Zen module only adds spaces and pins to a session file that already exists. On a new
          # home folder there is none, so they would be missing until Zen has run once and the
          # configuration is activated again. Start with an empty session instead.
          home.activation.zenInitialSession = let
            zen = config.programs.zen-browser;
            session = "${zen.profilesPath}/${zen.profiles.personal.path}/zen-sessions.jsonlz4";
          in
            lib.hm.dag.entryBetween ["zen-browser-personal"] ["writeBoundary"] ''
              if [[ ! -e ${lib.escapeShellArg session} ]]; then
                run mkdir -p ${lib.escapeShellArg (dirOf session)}
                run ${lib.getExe' pkgs.mozlz4a "mozlz4a"} ${pkgs.writeText "zen-empty-session.json" "{}"} ${lib.escapeShellArg session}
              fi
            '';
          home.activation.defaultBrowser = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (
            lib.hm.dag.entryAfter ["linkGeneration"] ''
              ${pkgs.duti}/bin/duti -s app.zen-browser.zen all
            ''
          );
        };
      };
    }
  ];
}
