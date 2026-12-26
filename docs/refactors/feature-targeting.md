# Select hosts for a feature

Create one record in `repository.features` for each feature under `modules/config/` or `modules/software/`.
Each record has an entry for each applicable module system.
Each entry (facet) specifies a module and its targets.

## Select the targets

For each `nixos`, `darwin`, or `homeManager` entry, select one option.

- To include all current and future outputs for that module system, use `targets = ["*"]`.
- To include only specific hosts, list their output names. The names are `gayming`, `rwslaptop`, and `studio`.

Use `studio` for the `mac-studio` directory.
Do not combine `"*"` with a host name.

## Use the same module on both platforms

If NixOS and Darwin require the same configuration, define the module once.
Refer to that module in both entries.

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

## Use a different module for each platform

If the packages, services, or settings differ, specify a module for each platform.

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

## Keep the target list with the feature

For an independent feature, put the targets in the feature record.
Do not use a shared directory such as `common/` or `work/` to select the hosts.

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

If you must remove several files together, keep these files in one directory.
Add an `.interconnected` marker and a `README.md` file.
If `default.nix` supplies shared targets, describe these targets in the README.
