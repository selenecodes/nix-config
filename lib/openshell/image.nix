# The root filesystem of the agent VM, as the plain tar archive that OpenShell's VM driver accepts.
# It holds the agents, a few development tools and their closure, but no credentials.
{
  bashInteractive,
  buildEnv,
  cacert,
  closureInfo,
  coreutils,
  curl,
  diffutils,
  fd,
  findutils,
  gawk,
  git,
  glibc,
  gnugrep,
  gnumake,
  gnused,
  gnutar,
  gzip,
  jq,
  just,
  less,
  nodejs,
  patch,
  pigz,
  procps,
  python3,
  ripgrep,
  runCommand,
  uv,
  which,
  xz,
  # The agents themselves.
  agents,
  # Directory with the files of the agent's home.
  home,
}: let
  tools = buildEnv {
    name = "openshell-agent-tools";
    paths =
      agents
      ++ [
        bashInteractive
        coreutils
        curl
        diffutils
        fd
        findutils
        gawk
        git
        gnugrep
        gnumake
        gnused
        gnutar
        gzip
        jq
        just
        less
        nodejs
        patch
        procps
        python3
        ripgrep
        uv
        which
        xz
      ];
    pathsToLink = ["/bin"];
    ignoreCollisions = true;
  };
in
  runCommand "openshell-agent-rootfs.tar.gz" {
    nativeBuildInputs = [pigz];
    closure = closureInfo {rootPaths = [tools cacert glibc];};
    # The archive names store paths, but everything it needs is inside it.
    __structuredAttrs = true;
    unsafeDiscardReferences.out = true;
  } ''
    # Real directories: the guest's Landlock rules don't follow links in the root.
    mkdir -p root/{bin,etc/ssl/certs,lib64,nix/store,opt,proc,run,sandbox,srv,sys,dev,usr/bin,var/log}
    mkdir -m 1777 root/tmp
    ln -s ${tools}/bin/* root/usr/bin/
    ln -s ${bashInteractive}/bin/bash root/bin/bash
    ln -s ${bashInteractive}/bin/bash root/bin/sh
    # Lets binaries that expect a normal distribution find the dynamic loader.
    ln -s ${glibc}/lib/ld-linux-x86-64.so.2 root/lib64/

    echo 'root:x:0:0:root:/root:/bin/sh' > root/etc/passwd
    echo 'sandbox:x:1000:1000:sandbox:/sandbox:/bin/bash' >> root/etc/passwd
    printf 'root:x:0:\nsandbox:x:1000:\n' > root/etc/group
    echo 'hosts: files dns' > root/etc/nsswitch.conf
    cp ${cacert}/etc/ssl/certs/ca-bundle.crt root/etc/ssl/certs/ca-certificates.crt
    cp -rL --no-preserve=mode ${home}/. root/sandbox/

    tar --sort=name --mtime=@1 --owner=0 --group=0 --numeric-owner --hard-dereference -cf - \
      -C "$PWD/root" . \
      -C / $(sed 's|^/||' "$closure/store-paths") \
      | pigz -6 -n > "$out"
  ''
