let
  topology = import ../../lib/ai/topology.nix;
  # Post-quantum hybrid key exchange only (OpenSSH >= 9.0 for sntrup, >= 9.9 for mlkem).
  kexAlgorithms = [
    "mlkem768x25519-sha256"
    "sntrup761x25519-sha512"
    "sntrup761x25519-sha512@openssh.com"
  ];
in
  {lib, ...}: let
    # Stage until both Linux console fingerprints and two hardware tokens
    # have been verified independently. Store only algorithm + public data.
    enforce = false;
    activeSlot = "primary";
    hostKeys = {}; # gayming and rwslaptop
    userKeys = {}; # primary, spare and optionally recovery
    revoked = [];
    hosts = ["gayming" "rwslaptop"];
    keys = builtins.attrValues userKeys;
    valid = prefix: key:
      builtins.match (prefix + " [A-Za-z0-9+/]+=*") key != null && !(lib.elem key revoked);
    knownHosts = lib.concatMapStrings (host: "${host} ${hostKeys.${host}}\n") hosts;
    ready =
      builtins.attrNames hostKeys
      == hosts
      && lib.all (valid "ssh-ed25519") (builtins.attrValues hostKeys)
      && lib.length (lib.unique (builtins.attrValues hostKeys)) == 2
      && lib.length (lib.unique keys) >= 2
      && lib.all (valid "sk-ssh-ed25519@openssh[.]com") keys
      && lib.elem activeSlot ["primary" "spare" "recovery"]
      && builtins.hasAttr activeSlot userKeys;
    strict =
      assert lib.assertMsg (!enforce || ready) "Verify both host keys and enroll two SSH credentials"; enforce;
  in {
    repository.features = [
      {
        nixos = {
          targets = ["*"];
          module = {config, ...}: {
            environment.etc."ssh/hardware-users" = lib.mkIf strict {
              text = lib.concatMapStrings (key: "${key}\n") keys;
            };
            services.openssh = {
              enable = true;
              authorizedKeysFiles = lib.mkIf strict (lib.mkForce ["/etc/ssh/hardware-users"]);
              extraConfig = lib.optionalString strict ''
                PubkeyAuthOptions touch-required verify-required
                PubkeyAcceptedAlgorithms sk-ssh-ed25519@openssh.com
                AuthenticationMethods publickey
                DisableForwarding yes
              '';
              settings = {
                PasswordAuthentication = false;
                KbdInteractiveAuthentication = false;
                PermitRootLogin = "no";
                X11Forwarding = false;
                AllowAgentForwarding = false;
                MaxAuthTries = 3;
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
            config,
            ...
          }: {
            options.myConfig.ssh.identityAgent = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
            };

            config.programs.ssh = {
              enable = true;
              enableDefaultConfig = false;
              settings = lib.mkMerge [
                (lib.mkIf strict (lib.genAttrs hosts (host: {
                  hostname =
                    if host == "gayming"
                    then topology.gayming.address
                    else host;
                  hostKeyAlias = host;
                  HostKeyAlgorithms = ["ssh-ed25519"];
                  strictHostKeyChecking = "yes";
                  updateHostKeys = false;
                  userKnownHostsFile = "/dev/null";
                  globalKnownHostsFile = "${pkgs.writeText "managed-hosts" knownHosts}";
                  identityAgent = "none";
                  identitiesOnly = true;
                  identityFile = ["~/.ssh/nix-hardware/ssh-${activeSlot}"];
                  forwardAgent = false;
                  KexAlgorithms = kexAlgorithms;
                })))
                (lib.mkIf (!strict && pkgs.stdenv.hostPlatform.isDarwin) {
                  "gayming" = {
                    hostname = topology.gayming.address;
                    forwardAgent = false;
                    KexAlgorithms = kexAlgorithms;
                  };
                })
                (lib.mkIf (config.myConfig.ssh.identityAgent != null) {
                  "Match originalhost ${if strict then "*,!gayming,!rwslaptop" else "*"} exec \"test -z $SSH_CONNECTION\"" = {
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
