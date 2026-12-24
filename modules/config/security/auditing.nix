# Kernel auditing: keep a log of security-relevant actions. Off by default.
#
# Turn it on with `myConfig.security.audit.enable = true`, rebuild and reboot. To turn it off, remove
# that line, rebuild and reboot.
#
# Off by default because it only helps if someone reads the log, and because the kernel then does extra
# work for every program. Containers also add events, since each one changes the firewall and loads BPF.
# Those two kinds are left out below. If a container still fills the log, leave out more with
# `security.audit.rules`.
#
# Read the log by the names after `-F key=`:
#   sudo aureport --start this-week --key --summary
#   sudo ausearch --start today --key privilege --interpret
#
# Root can remove this log or the rules. To protect it from root, send it to another computer.
_: {
  repository.features = [
    {
      nixos = {
        targets = ["gayming" "rwslaptop"];
        module = {
          config,
          lib,
          ...
        }: let
          user = config.users.users.${config.myConfig.user.name};
          # 32-bit programs use other system call numbers, so every rule is needed twice.
          onBoth = rule: map (arch: "-a always,exit -F arch=${arch} ${rule}") ["b64" "b32"];
        in {
          options.myConfig.security.audit.enable = lib.mkEnableOption "a log of security-relevant actions";

          config = lib.mkIf config.myConfig.security.audit.enable {
            security.auditd = {
              enable = true;
              settings = {
                # ====================================
                # Disk space
                # ====================================
                # Keep at most 5 files of 20 MiB and remove the oldest.
                # See: https://man7.org/linux/man-pages/man5/auditd.conf.5.html
                max_log_file = 20;
                num_logs = 5;
                max_log_file_action = "rotate";
                # Never stop the computer because the log cannot be written. Warn, then stop logging.
                # See: https://man7.org/linux/man-pages/man5/auditd.conf.5.html
                space_left_action = "syslog";
                admin_space_left_action = "suspend";
                disk_full_action = "suspend";
                disk_error_action = "suspend";
              };
            };

            # Do not store every event a second time in the journal.
            # See: https://www.freedesktop.org/software/systemd/man/latest/systemd-journald-audit.socket.html
            systemd.sockets.systemd-journald-audit.enable = false;

            security.audit = {
              enable = true;
              # Room for the many events during startup, before the log service runs.
              # See: https://man7.org/linux/man-pages/man8/auditctl.8.html
              backlogLimit = 8192;
              # Drop events above this many per second instead of slowing the computer down.
              # See: https://man7.org/linux/man-pages/man8/auditctl.8.html
              rateLimit = 1000;
              # If events are lost, say so in the kernel log. Never stop the computer.
              # See: https://man7.org/linux/man-pages/man8/auditctl.8.html
              failureMode = "printk";

              # See: https://man7.org/linux/man-pages/man7/audit.rules.7.html
              rules =
                [
                  # Load the other rules when one names a folder that does not exist yet.
                  "-i"

                  # ====================================
                  # Left out: noise from containers and VPNs
                  # ====================================
                  # Firewall changes.
                  "-a always,exclude -F msgtype=NETFILTER_CFG"
                  # Loaded BPF programs.
                  "-a always,exclude -F msgtype=BPF"
                ]
                ++ lib.concatMap onBoth [
                  # ====================================
                  # Secrets
                  # ====================================
                  # Programs that read or change the key that decrypts every secret in this repository.
                  "-F path=${config.sops.age.keyFile} -F perm=rwa -F key=sops-key"

                  # ====================================
                  # Who may log in and become root
                  # ====================================
                  # Changes to the SSH keys that may log in.
                  "-F path=${user.home}/.ssh/authorized_keys -F perm=wa -F key=ssh-access"
                  "-F dir=/etc/ssh -F perm=wa -F key=ssh-access"
                  # Changes to accounts and passwords.
                  "-F path=/etc/passwd -F perm=wa -F key=accounts"
                  "-F path=/etc/shadow -F perm=wa -F key=accounts"
                  "-F path=/etc/group -F perm=wa -F key=accounts"
                  # Changes to sudo and PAM. Every rebuild also writes these.
                  "-F path=/etc/sudoers -F perm=wa -F key=sudo-pam"
                  "-F dir=/etc/pam.d -F perm=wa -F key=sudo-pam"

                  # ====================================
                  # Actions
                  # ====================================
                  # A normal user starts a program that runs as root, such as sudo or pkexec.
                  "-S execve,execveat -C uid!=euid -F euid=0 -F key=privilege"
                  # Kernel modules that are loaded or removed.
                  "-S init_module,finit_module,delete_module -F key=modules"
                ];
            };
          };
        };
      };
    }
  ];
}
