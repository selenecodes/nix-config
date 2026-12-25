# AI agents in a virtual machine

`agent-vm` runs Claude Code, Codex or OpenCode in a small virtual machine (VM) that
[OpenShell](https://github.com/ai-openshell/openshell) manages. It is off by default. The normal
`claude`, `codex` and `opencode` commands stay as they are.

No agent has run in it yet: the machine that built it has no KVM, and with slow emulation the VM
crashed while starting. Do the [first test](#first-test) before you rely on it.

## What it protects

- The agent works on a copy of the project. Its work comes back as a patch file, which you review
  and apply yourself.
- The VM has none of your files: no SSH or GPG keys, cloud logins, browser profiles, sockets or
  `/run/secrets`.
- The VM has no network card. A proxy on the host only allows the model API of Bifrost. The home
  network, Tailscale, the internet and Bifrost's MCP tools are blocked.
- The Claude token stays on the host. The agent sees a placeholder, and the proxy fills in the
  token for requests to Bifrost.

## What it does not protect

- The agent can send the project to the model provider. That includes the full Git history of the
  current branch, so secrets that were ever committed go along.
- The patch is untrusted. Read it before you apply it, above all files that tools run by
  themselves, such as `.envrc`, `flake.nix`, `justfile` and `.github/`.
- OpenShell and its VM driver are young. Treat this as an extra wall, not a perfect one.

## Turn it on

Add this to the host's configuration and rebuild:

```nix
myConfig.agentSandbox.enable = true;
```

The first build compiles the gateway and a guest kernel. The gateway alone took 23 minutes on four
slow cores. `cores`, `memory` and `diskSize` set the size of each VM.

It uses `/dev/kvm`, which systemd already opens to every local user, so no group changes.

For Claude, make a token and store it once. The gateway keeps it encrypted in
`~/.local/state/openshell`, next to the key, so anything that runs as you can still read it:

```sh
claude setup-token
agent-vm login
```

OpenShell's own Claude profile only takes API keys, so this repository has its own profile for the
subscription token. Codex and OpenCode use the Azure models of Bifrost and need no login. The
ChatGPT login of Codex is not available in the VM.

## Use it

In a Git project:

```sh
agent-vm claude
agent-vm codex
agent-vm opencode
agent-vm shell          # look around in the VM
agent-vm --keep claude  # keep the VM afterwards
```

Uncommitted changes to tracked files go along. Untracked files, ignored files, submodules, Git
settings and hooks do not. Afterwards the command prints where the patch is:

```sh
less ~/.local/state/agent-vm/agent-….patch
git apply --3way ~/.local/state/agent-vm/agent-….patch
```

The agent can't download packages. To allow another address, answer its request in
`openshell term`, for that VM only.

## First test

```sh
systemctl --user start openshell-gateway
openshell status
mkdir /tmp/try && cd /tmp/try && git init && echo one > a && git add a && git commit -m try
agent-vm shell
```

The first start downloads a Debian image (pinned by digest) and unpacks the agent image, so it takes
a few minutes. In the VM, check that:

- `ls /home /run/secrets` shows nothing of yours.
- `curl -m 5 https://example.com` and `curl -m 5 http://10.10.50.10:8000` fail.
- `curl -m 5 http://host.openshell.internal:4000/v1/models` fails too, because only the agents may
  use Bifrost.
- After `echo two >> a` and `exit`, the patch holds that change and `/tmp/try/a` is unchanged.

Then run `agent-vm login` and `agent-vm claude`. In Claude, `! echo $CLAUDE_CODE_OAUTH_TOKEN` must
show a placeholder that starts with `openshell:`, and a prompt must get an answer.

If something fails: `journalctl --user -u openshell-gateway` and `openshell logs <name>`.

## Turn it off

Remove the option and rebuild. Delete what is left of it with:

```sh
rm -r ~/.local/state/openshell ~/.config/openshell
```

Patches stay in `~/.local/state/agent-vm`.

## Update

These versions belong together, so change them in one commit:

- `rev` in `lib/openshell/gateway.nix`: an OpenShell Desktop commit.
- `version` in `lib/openshell/default.nix`: the OpenShell release in that commit's `Cargo.lock`.
- `openshell-kernels` in `flake.nix`: the `sandbox-kernels` commit in that commit's `flake.lock`.
