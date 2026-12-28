# Extra audit rules: log who touches the keys of this repository and of SSH.
#
# nix-mineral.nix already turns auditing on, with the CIS rules for accounts, sudo, programs that run as
# root and kernel modules. Those do not cover the files below. The rules are locked after they are loaded,
# so a change needs `just boot <host>` and a reboot. See docs/security/nix-mineral.md.
#
# Read the log by the names after `-F key=`:
#   sudo ausearch --start today --key sops-key --interpret
_: {
  repository.features = [
    {
      nixos = {
        targets = ["*"];
        module = {
          config,
          lib,
          ...
        }: let
          user = config.users.users.${config.myConfig.user.name};
          # 32-bit programs use other system call numbers, so every rule is needed twice.
          onBoth = rule: map (arch: "-a always,exit -F arch=${arch} ${rule}") ["b64" "b32"];
        in {
          # First, because the kernel only uses the first rule that matches. The CIS rules would otherwise
          # log some of these events under a more general name.
          # See: https://man7.org/linux/man-pages/man7/audit.rules.7.html
          security.audit.rules = lib.mkBefore (
            [
              # Load the other rules when one names a folder that does not exist yet.
              # See: https://man7.org/linux/man-pages/man8/auditctl.8.html
              "-i"
            ]
            ++ lib.concatMap onBoth [
              # Programs that read or change the key that decrypts every secret in this repository.
              "-F path=${config.sops.age.keyFile} -F perm=rwa -F key=sops-key"
              # Changes to the SSH keys that may log in, and to the keys and settings of the server.
              "-F path=${user.home}/.ssh/authorized_keys -F perm=wa -F key=ssh-access"
              "-F dir=/etc/ssh -F perm=wa -F key=ssh-access"
            ]
          );
        };
      };
    }
  ];
}
