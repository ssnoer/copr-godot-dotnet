# godot-dotnet — Fedora COPR Package

RPM packaging for [Godot Engine](https://godotengine.org) with .NET/C# scripting support, for Fedora Linux.

Fedora's official repos ship the standard Godot build (GDScript only). This COPR package wraps the upstream pre-built .NET binary into a proper RPM so you can install and update it with `dnf`.

## For Users

### Enable the repo and install

```bash
sudo dnf copr enable ssnoer/godot-dotnet
sudo dnf install godot-dotnet
```

This will:
- Install the Godot .NET editor to `/opt/godot-dotnet/`
- Create a symlink at `/usr/bin/godot-dotnet`
- Add a desktop entry ("Godot Engine (.NET)") to your application menu
- Pull in `dotnet-sdk-9.0` and graphics libraries as dependencies

### Run it

```bash
godot-dotnet          # from terminal
# or launch "Godot Engine (.NET)" from your desktop's app launcher
```

### Uninstall

```bash
sudo dnf remove godot-dotnet
sudo dnf copr disable ssnoer/godot-dotnet
```

---

## For Maintainers

### Prerequisites

- A [Fedora Account](https://accounts.fedoraproject.org) (for COPR access)
- `copr-cli` installed: `sudo dnf install copr-cli`
- `rpm-build` and `rpmdevtools`: `sudo dnf install rpm-build rpmdevtools`

### Initial COPR setup

1. **Create the COPR project** at https://copr.fedorainfracloud.org/coprs/add/:
   - Name: `godot-dotnet`
   - Chroots: select `fedora-rawhide-x86_64`, `fedora-41-x86_64`, `fedora-40-x86_64` (or whichever releases you want)
   - Description: "Godot Engine with .NET/C# support"
   - Homepage: `https://godotengine.org`
   - Check **"Follow Fedora branching"** to auto-add new Fedora releases

2. **Configure copr-cli** (one-time):
   - Check the man page for `copr-cli` (1) under AUTHENTICATION.

### Building and submitting

Everything is handled by a single script:

```bash
# Build current version and submit to COPR
./packager.sh build --copr-project myuser/godot-dotnet

# Build only (no COPR submission) — good for local testing
./packager.sh build --build-only
```

The script sets up `~/rpmbuild`, downloads the upstream zip, builds the SRPM,
copies it into the project directory, and **cleans up `~/rpmbuild`** afterward
(even on failure).

Or use the SCM method — push this repo to GitHub and point COPR at it directly.

### Updating to a new Godot version

The `bump` subcommand updates the spec + metainfo, then builds and submits in
one shot:

```bash
./packager.sh bump 4.7.0 stable 2026-06-15
./packager.sh bump 4.7.0 stable 2026-06-15 --build-only  # skip COPR
```

You can set `MAINTAINER` to customize the changelog author:

```bash
MAINTAINER="Jane Doe <jane@example.com>" ./packager.sh bump 4.7.0 stable 2026-06-15
```

### Important notes

- **dotnet-sdk version**: Godot 4.7.x requires .NET 9.0. If a future Godot release requires .NET 10, update the `Requires: dotnet-sdk-9.0` line in the spec.
- **Architecture**: This package is x86_64 only. For aarch64, duplicate the spec with the arm64 zip variant and adjust the `%global` macros.
- **Why /opt?**: The Godot binary must be co-located with its `GodotSharp/` directory. Using `/opt/godot-dotnet/` keeps this self-contained and avoids FHS conflicts with bundled .NET assemblies.

## File inventory

| File | Purpose |
|------|---------|
| `godot-dotnet.spec` | RPM spec file — the core of the package |
| `godot-dotnet.desktop` | Freedesktop `.desktop` entry for app launchers |
| `godot-dotnet.metainfo.xml` | AppStream metadata for GNOME Software / Discover |
| `packager.sh` | Build, bump, submit, and clean up — the main entry point |
| `README.md` | This file |

## License

The packaging files in this repository are MIT-licensed.
Godot Engine itself is MIT-licensed — see https://godotengine.org/license.
Thanks to the origanal project by [sdellysse](https://github.com/sdellysse)