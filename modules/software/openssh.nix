let
  topology = import ../../lib/ai/topology.nix;
  # Post-quantum hybrid key exchange only (OpenSSH >= 9.0 for sntrup, >= 9.9 for mlkem).
  kexAlgorithms = [
    "mlkem768x25519-sha256"
    "sntrup761x25519-sha512"
    "sntrup761x25519-sha512@openssh.com"
  ];
  hardwareKeyType = "sk-ssh-ed25519@openssh.com";
in
  _: {
    repository.features = [
      {
        nixos = {
          # The laptop accepts no SSH connections.
          targets = ["gayming"];
          module = {
            config,
            lib,
            ...
          }: let
            cfg = config.myConfig.security.ssh;
            # The part after the key type identifies the key. A comment does not make it a different key.
            distinctHardwareKeys = lib.unique (map (key: builtins.elemAt (lib.splitString " " key) 1) cfg.hardwareKeys);
          in {
            options.myConfig.security.ssh = {
              hardwareKeys = lib.mkOption {
                type = lib.types.listOf (lib.types.strMatching "sk-ssh-ed25519@openssh[.]com AAAA[A-Za-z0-9+/]+=*( [^\n]*)?");
                default = [];
                description = "Public SSH keys that live on a hardware key. They may log in next to the existing key.";
              };
              verifyHardwareKeys = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Ask for the PIN of the hardware key as well as a touch.";
              };
              requireHardwareKey = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Accept only hardware keys. Needs at least two, so losing one does not lock you out.";
              };
            };

            config = {
              assertions = [
                {
                  assertion = cfg.requireHardwareKey -> lib.length distinctHardwareKeys >= 2;
                  message = "myConfig.security.ssh.requireHardwareKey needs two different keys in hardwareKeys: one to use and one as backup.";
                }
              ];

              # Only devices at home and on the tailnet can reach SSH. The SSH key decides who gets in.
              networking.firewall = {
                interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [22];
                extraInputRules = "ip saddr ${topology.homeNetwork} tcp dport 22 accept";
              };

              users.users.${config.myConfig.user.name}.openssh.authorizedKeys.keys =
                map (key: lib.optionalString cfg.verifyHardwareKeys "verify-required " + key) cfg.hardwareKeys;

              services.openssh = {
                enable = true;
                openFirewall = false;

                # ====================================
                # Who can log in
                # ====================================
                # Only accept the keys in this repository, not those in ~/.ssh/authorized_keys.
                # Otherwise a program running as the user could add a key and keep access.
                # See: https://man.openbsd.org/sshd_config#AuthorizedKeysFile
                authorizedKeysInHomedir = false;

                settings = {
                  # Never accept a password, only a key.
                  # See: https://man.openbsd.org/sshd_config#PasswordAuthentication
                  PasswordAuthentication = false;
                  # The same for passwords asked for through PAM.
                  # See: https://man.openbsd.org/sshd_config#KbdInteractiveAuthentication
                  KbdInteractiveAuthentication = false;
                  # Nobody logs in as root directly. Use sudo after logging in.
                  # See: https://man.openbsd.org/sshd_config#PermitRootLogin
                  PermitRootLogin = "no";
                  # No other account can log in, even if it gets a key.
                  # See: https://man.openbsd.org/sshd_config#AllowUsers
                  AllowUsers = [config.myConfig.user.name];
                  # When hardware keys are required, refuse every other type, including the existing key.
                  # null keeps the default list.
                  # See: https://man.openbsd.org/sshd_config#PubkeyAcceptedAlgorithms
                  PubkeyAcceptedAlgorithms =
                    if cfg.requireHardwareKey
                    then hardwareKeyType
                    else null;
                  # Disconnect after a minute without a login, instead of two. This leaves time to
                  # approve the key in 1Password or touch a hardware key.
                  # See: https://man.openbsd.org/sshd_config#LoginGraceTime
                  LoginGraceTime = 60;

                  # ====================================
                  # Encryption
                  # ====================================
                  # Only key exchange that a future quantum computer cannot break. NixOS already
                  # limits the ciphers and MACs to modern ones.
                  # See: https://man.openbsd.org/sshd_config#KexAlgorithms
                  KexAlgorithms = kexAlgorithms;

                  # ====================================
                  # Forwarding
                  # ====================================
                  # No remote windows on the client's screen.
                  # See: https://man.openbsd.org/sshd_config#X11Forwarding
                  X11Forwarding = false;
                  # Lets a session on this host use the client's 1Password agent, for example to sign
                  # commits. Root on this host can use the agent too while a session is open. Only the
                  # client can prevent that, see myConfig.ssh.forwardAgent below.
                  # See: https://man.openbsd.org/sshd_config#AllowAgentForwarding
                  AllowAgentForwarding = true;
                  # `ssh -L` still works. `ssh -R`, which opens a port on this host, does not.
                  # See: https://man.openbsd.org/sshd_config#AllowTcpForwarding
                  AllowTcpForwarding = "local";
                  # No forwarding of socket files. Nothing here uses it, and it could reach sockets such
                  # as Docker's. Agent forwarding does not depend on it.
                  # See: https://man.openbsd.org/sshd_config#AllowStreamLocalForwarding
                  AllowStreamLocalForwarding = false;

                  # ====================================
                  # Logging
                  # ====================================
                  # Also log which keys were refused, so an unknown key shows up in the journal.
                  # See: https://man.openbsd.org/sshd_config#LogLevel
                  LogLevel = "VERBOSE";
                };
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
          }: let
            cfg = config.myConfig.ssh;
          in {
            options.myConfig.ssh = {
              identityAgent = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
              };
              forwardAgent = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Let sessions on gayming use the SSH agent of this computer. Without it they cannot sign commits or reach other SSH hosts.";
              };
              gaymingHostKey = lib.mkOption {
                type = lib.types.nullOr (lib.types.strMatching "ssh-ed25519 AAAA[A-Za-z0-9+/]+=*");
                default = null;
                description = "First two fields of /etc/ssh/ssh_host_ed25519_key.pub on gayming. When set, ssh refuses to connect if gayming shows another key.";
              };
            };

            config.programs.ssh = {
              enable = true;
              enableDefaultConfig = false;
              settings = lib.mkMerge [
                {
                  "*" = {
                    # Do not store the names of visited hosts in readable form. Only affects new entries.
                    # See: https://man.openbsd.org/ssh_config#HashKnownHosts
                    HashKnownHosts = true;
                  };
                }
                (lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
                  "gayming" =
                    {
                      hostname = topology.gayming.address;
                      # See: https://man.openbsd.org/ssh_config#ForwardAgent
                      ForwardAgent = cfg.forwardAgent;
                      # Home Manager only joins the list with commas under this exact spelling.
                      KexAlgorithms = kexAlgorithms;
                    }
                    // lib.optionalAttrs (cfg.gaymingHostKey != null) {
                      # Look the key up by name, so it also matches when the address changes.
                      # See: https://man.openbsd.org/ssh_config#HostKeyAlias
                      HostKeyAlias = "gayming";
                      # Trust only the key from this repository.
                      # See: https://man.openbsd.org/ssh_config#UserKnownHostsFile
                      UserKnownHostsFile = "${pkgs.writeText "gayming-known-hosts" "gayming ${cfg.gaymingHostKey}\n"}";
                      # Never offer to accept another key.
                      # See: https://man.openbsd.org/ssh_config#StrictHostKeyChecking
                      StrictHostKeyChecking = true;
                    };
                })
                (lib.mkIf (cfg.identityAgent != null) {
                  "Match host * exec \"test -z $SSH_CONNECTION\"" = {
                    inherit (cfg) identityAgent;
                  };
                })
              ];
            };
          };
        };
      }
    ];
  }
