# Feature targeting style

When you add a feature under `modules/config/` or `modules/software/`, declare
one record in `repository.features`. The record names the hosts that get the
feature and the module each platform uses.

## Use shared modules

If NixOS and Darwin use the same settings, define the module once and refer to it from both entries.

```nix
let
	packageModule = {pkgs, ...}: {
		environment.systemPackages = [pkgs.usbutils];
	};
in
	_: {
		repository.features = [
			{
				nixos = {
					targets = ["*"];
					module = packageModule;
				};
				darwin = {
					targets = ["*"];
					module = packageModule;
				};
			}
		];
	}
```

If the platforms need different packages, services, or settings, give each platform its own module. Each platform entry is a facet.

```nix
_: {
	repository.features = [
		{
			nixos = {
				targets = ["gayming"];
				module = {pkgs, ...}: {
					environment.systemPackages = [pkgs.solaar];
				};
			};
			darwin = {
				targets = ["studio"];
				module.homebrew.casks = ["openlogi"];
			};
		}
	];
}
```

## Choose which hosts get the feature

In each `nixos`, `darwin`, or `homeManager` entry, choose one form:

- Use `targets = ["*"]` to include all current and future outputs for that module system.
- List output names to include only those hosts. The current names are
  `gayming`, `rwslaptop`, and `studio`. Use `studio` for the Mac Studio.

## Keep targeting with the feature

For a feature you can add or remove on its own, put the targets in the feature record. Keep its targets out of shared directory helpers and host-group directories such as `common/` or `work/`.

```nix
let
	packageModule = {pkgs, ...}: {
		environment.systemPackages = [pkgs.bat];
	};
in
_: {
	repository.features = [
		{
			nixos = {
				targets = ["*"];
				module = packageModule;
			};
			darwin = {
				targets = ["*"];
				module = packageModule;
			};
		}
	];
}
```

Group a feature in a directory when you need to remove all its files together. Add an `.interconnected` marker and a `README.md`. If `default.nix` supplies the targets for the whole feature, describe them in the README.
