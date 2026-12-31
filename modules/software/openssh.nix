let
  topology = import ../../lib/ai/topology.nix;
  # Post-quantum hybrid key exchange only (OpenSSH >= 9.0 for sntrup, >= 9.9 for mlkem).
  kexAlgorithms = [
    "mlkem768x25519-sha256"
    "sntrup761x25519-sha512"
    "sntrup761x25519-sha512@openssh.com"
  ];
in
  _: {
    repository.features = [
      {
        nixos = {
          # The laptop accepts no SSH connections.
          targets = ["gayming"];
          module = {config, ...}: {
            # Only devices at home and on the tailnet can reach SSH. The SSH key decides who gets in.
            networking.firewall = {
              interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [22];
              extraInputRules = "ip saddr ${topology.homeNetwork} tcp dport 22 accept";
            };

            services.openssh = {
              enable = true;
              openFirewall = false;
              settings = {
                PasswordAuthentication = false;
                KbdInteractiveAuthentication = false;
                PermitRootLogin = "no";
                X11Forwarding = false;
                AllowAgentForwarding = true;
                AllowUsers = [config.myConfig.user.name];
                KexAlgorithms = kexAlgorithms;
              };
            };
          };
        };
        homeManager = {
          targets = ["*"];
          module = {
            pkgs,
            lib,
            config,
            ...
          }: {
            options.myConfig.ssh.identityAgent = lib.mkOption {
              example = "~/.ssh/agent.sock";
              description = "OpenSSH IdentityAgent value for local sessions. Quote paths containing spaces. Null leaves agent selection unchanged. Remote shells keep their forwarded agent.";
              relatedPackages = ["openssh"];
              type = lib.types.nullOr lib.types.str;
              default = null;
            };

            config.programs.ssh = {
              enable = true;
              enableDefaultConfig = false;
              settings = lib.mkMerge [
                (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
                  "gayming" = {
                    hostname = topology.gayming.address;
                    forwardAgent = true;
                    inherit kexAlgorithms;
                  };
                })
                (lib.mkIf (config.myConfig.ssh.identityAgent != null) {
                  "Match host * exec \"test -z $SSH_CONNECTION\"" = {
                    identityAgent = config.myConfig.ssh.identityAgent;
                  };
                })
              ];
            };
          };
        };
      }
    ];
  }
