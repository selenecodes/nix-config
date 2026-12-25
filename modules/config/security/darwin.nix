# macOS hardening. Settings that macOS only lets you change by hand are in
# modules/hosts/mac-studio/README.md. Guest login is off in ../system/macos-defaults.nix.
_: {
  repository.features = [
    {
      darwin = {
        targets = ["studio"];
        module = {
          config,
          lib,
          ...
        }: {
          # ====================================
          # Firewall
          # ====================================
          networking.applicationFirewall = {
            # Decide per app who may accept connections from the network.
            # See: https://support.apple.com/guide/mac-help/mh11783/mac
            enable = true;
            # Do not block everything, because that also stops AirDrop and shared folders.
            # See: https://support.apple.com/guide/mac-help/mh11783/mac
            blockAllIncoming = false;
            # Let the software that comes with macOS accept connections, for example AirDrop.
            # See: https://support.apple.com/guide/mac-help/mh11783/mac
            allowSigned = true;
            # Let downloaded apps with a valid signature accept connections, for example Docker
            # Desktop and Zed. macOS asks about programs without one.
            # See: https://support.apple.com/guide/mac-help/mh11783/mac
            allowSignedApp = true;
            # Do not answer pings or connection attempts to closed ports, so scans do not find
            # this Mac.
            # See: https://support.apple.com/guide/mac-help/mh11783/mac
            enableStealthMode = true;
          };

          # ====================================
          # sudo
          # ====================================
          security = {
            pam.services.sudo_local = {
              # Accept Touch ID or an Apple Watch for sudo. Without either, sudo asks for the
              # password as before.
              # See: https://nix-darwin.github.io/nix-darwin/manual/#opt-security.pam.services.sudo_local.touchIdAuth
              touchIdAuth = true;
              # Make Touch ID work inside tmux and screen too.
              # See: https://github.com/fabianishere/pam_reattach
              reattach = true;
            };

            # Ask again one minute after the last sudo, instead of five. This limits what another
            # program in the same terminal can do as root.
            # See: https://www.sudo.ws/docs/man/sudoers.man/#timestamp_timeout
            sudo.extraConfig = "Defaults timestamp_timeout=1\n";
          };

          system = {
            defaults = {
              # ====================================
              # Updates
              # ====================================
              # nix-darwin only has an option for full macOS updates. That one is not set here,
              # because those updates restart the Mac.
              CustomSystemPreferences."/Library/Preferences/com.apple.SoftwareUpdate" = {
                # Look for updates in the background.
                # See: https://support.apple.com/guide/mac-help/mchlpx1065/mac
                AutomaticCheckEnabled = true;
                # Download updates in the background, so they are ready to install.
                # See: https://support.apple.com/guide/mac-help/mchlpx1065/mac
                AutomaticDownload = true;
                # Install security responses without asking.
                # See: https://support.apple.com/en-us/101591
                CriticalUpdateInstall = true;
                # Install new malware definitions (XProtect) and other security data without asking.
                # See: https://support.apple.com/en-us/101591
                ConfigDataInstall = true;
              };

              # ====================================
              # Privacy
              # ====================================
              CustomUserPreferences = {
                # Do not use personal data to choose ads in Apple's own apps.
                # See: https://support.apple.com/105131
                "com.apple.AdLib".allowApplePersonalizedAdvertising = false;
                # Do not let Apple keep and review Siri and Dictation recordings. 2 means no.
                # See: https://support.apple.com/guide/mac-help/mh27990/mac
                "com.apple.assistant.support"."Siri Data Sharing Opt-In Status" = 2;
              };
            };

            # ====================================
            # Settings without a nix-darwin option
            # ====================================
            activationScripts = {
              # Everything runs in `( ... ) || true`, so a failure here never stops activation.
              securityChecks.text = ''
                echo "checking macOS security settings..." >&2
                (
                  warn() { printf '\e[1;33mwarning: %s\e[0m\n' "$*" >&2; }
                  user=${lib.escapeShellArg config.system.primaryUser}

                  # Turn off automatic login. It skips the password at startup, and keeps a
                  # recoverable copy of it in kcpassword.
                  # See: https://support.apple.com/HT201476
                  loginwindow=/Library/Preferences/com.apple.loginwindow
                  if defaults read "$loginwindow" autoLoginUser > /dev/null 2>&1; then
                    if defaults delete "$loginwindow" autoLoginUser && rm -f /etc/kcpassword; then
                      echo "turned off automatic login" >&2
                    else
                      warn "could not turn off automatic login"
                    fi
                  fi

                  # Do not send crash and usage reports to Apple or to app developers.
                  # See: https://support.apple.com/guide/mac-help/mh27990/mac
                  reports="/Library/Application Support/CrashReporter/DiagnosticMessagesHistory.plist"
                  for key in AutoSubmit ThirdPartyDataSubmit; do
                    defaults write "$reports" "$key" -bool false || warn "could not set $key"
                  done
                  # System Settings has to be able to read the file.
                  chmod 644 "$reports" || warn "could not make $reports readable"

                  # FileVault asks for a password and shows a recovery key, so only check it.
                  # See: https://support.apple.com/guide/mac-help/mh11785/mac
                  if [[ $(fdesetup status 2>&1) == *"FileVault is Off"* ]]; then
                    warn "FileVault is off, so the disk opens without your password. See modules/hosts/mac-studio/README.md"
                  fi

                  # Gatekeeper checks downloaded apps before they open. It is on by default.
                  # See: https://support.apple.com/guide/security/sec5599b66df/web
                  if [[ $(spctl --status 2>&1) == *disabled* ]]; then
                    warn "Gatekeeper is off. Turn it on with: sudo spctl --global-enable"
                  fi

                  # macOS ignores the screensaver password options of nix-darwin, and changing this
                  # setting needs the password. So only check it.
                  # See: https://www.kolide.com/blog/how-kolide-built-its-macos-screenlock-check
                  lock=$(launchctl asuser "$(id -u -- "$user")" sudo --user="$user" -- sysadminctl -screenLock status 2>&1)
                  if [[ $lock == *"screenLock is off"* ]]; then
                    warn "the screen unlocks without a password. See modules/hosts/mac-studio/README.md"
                  elif [[ $lock =~ screenLock\ delay\ is\ ([0-9]+) ]] && ((BASH_REMATCH[1] > 60)); then
                    warn "the screen only asks for a password after ''${BASH_REMATCH[1]} seconds. See modules/hosts/mac-studio/README.md"
                  fi
                ) || true
              '';
              # Run last, so the warnings are not lost above the Homebrew output.
              postActivation.text = lib.mkAfter config.system.activationScripts.securityChecks.text;
            };
          };
        };
      };
    }
  ];
}
