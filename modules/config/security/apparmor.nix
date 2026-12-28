# AppArmor profiles from apparmor.d, packaged for NixOS by security.nix.
#
# The package and the module are used exactly as security.nix ships them. Only host settings
# belong here. Everything starts in complain mode, which logs instead of blocking, except
# for the explicit deny rules in a profile.
# See: https://github.com/Yunor743/security.nix/blob/main/docs/apparmor.md
{inputs, ...}: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          pkgs,
          ...
        }: let
          # security.nix does not export its load script, only through this trigger.
          loader =
            lib.findFirst (lib.hasSuffix "-apparmor-d-load")
            (throw "security.nix no longer has a script named apparmor-d-load")
            (map toString config.systemd.services.apparmor.restartTriggers);
          # Says for which profiles and kernel the cache is complete. The load script removes it
          # when it starts, so an interrupted load does not count.
          marker = "/var/cache/apparmor-d/complete";
          script = name: text:
            pkgs.writeShellScript name ''
              PATH=${lib.makeBinPath [pkgs.coreutils]}
              key="${loader} $(uname -r)"
              ${text}
            '';
          isCached = ''[ "$(cat ${marker} 2> /dev/null)" = "$key" ]'';
          markComplete = script "apparmor-d-mark-complete" ''
            # The profiles have to be on the disk before the marker is.
            sync -f /var/cache/apparmor-d
            echo "$key" > ${marker}
          '';
        in {
          imports = [inputs.security-nix.nixosModules.apparmor];

          systemd.services = {
            # This service runs before the login screen. Compiling every profile takes minutes, so
            # it only loads them here if they are already compiled.
            apparmor.serviceConfig = {
              ExecStartPost = lib.mkForce [
                (script "apparmor-d-load-cached" ''
                  if ${isCached}; then
                    ${loader} && ${markComplete}
                  else
                    echo "The profiles are not compiled yet. apparmor-d-compile.service does that in the background."
                  fi
                '')
              ];
              # After the load script of security.nix, which uses mkAfter.
              ExecReload = lib.mkOrder 2000 [markComplete];
            };

            apparmor-d-compile = {
              description = "Compile and load the AppArmor profiles";
              wantedBy = ["multi-user.target"];
              after = ["apparmor.service"];
              unitConfig.ConditionSecurity = "apparmor";
              serviceConfig = {
                # Not oneshot, because multi-user.target would wait until it is done.
                Type = "exec";
                ExecCondition = script "apparmor-d-needs-compile" "! ${isCached}";
                ExecStart = script "apparmor-d-compile" "${loader} && ${markComplete}";
                # Leave the processor and disk to other programs.
                CPUSchedulingPolicy = "idle";
                IOSchedulingClass = "idle";
              };
            };
          };

          security = {
            apparmor-d = {
              enable = true;
              mode = "complain";
              # Enforce one at a time, after checking its log. For example:
              # profiles.top = "enforce";
            };

            # The CIS preset stops every running program that gained a profile. With profiles for
            # the desktop and system services, that would end the session during a switch.
            apparmor.killUnconfinedConfinables = false;
          };
        };
      };
    }
  ];
}
