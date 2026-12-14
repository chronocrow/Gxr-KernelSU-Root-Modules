# GXR KernelSU Root Modules

KernelSU GXR modules for the Samsung Galaxy XR (SM-I610).

## Install

Add this repository as a source in KernelSU GXR:

```text
https://github.com/chronocrow/Gxr-KernelSU-Root-Modules
```

In the Manager: **Modules -> Sources -> Add source**. Sources installation
requires KernelSU GXR 1.0.6 or later. You can also install a module ZIP from
GitHub Releases.

Modules install disabled. Enable one, then run the Manager's soft restart.

### Updates

Each module has its own `updateJson` feed, so the Manager offers updates from
the module page. You do not need to download a ZIP for every release.

Earlier 0.2.6 and 0.2.0 ZIPs predate the feed. After the 0.2.7 / 0.2.1 releases
are published, install those ZIPs once. Later versions arrive through the
Manager. The source catalogue is generated from the release feeds, so a module
appears in Sources after its first tagged release.

## Modules

Module notes:

- [Galaxy XR black floor](modules/blackfloor/README.md)
- [Galaxy XR eye tracking at 60 Hz](modules/eye60/README.md)

Both restart a system service during activation. Read the module notes first.

Released versions are generated from the update feeds:

<!-- modules:start -->
No modules published yet.
<!-- modules:end -->

## Safety

- Packages install disabled. Activation is separate.
- Packages use the strict GXR layout, checksums and rollback checks.
- Firmware-specific offsets and checks are the module's responsibility.
- No original system file, partition, firmware image or boot image is modified.
- Read each module's README before enabling it.

## Development

Requires Python 3.11+.

```sh
python -m pip install -e ".[dev]"
```

Build and validate:

```sh
python -m tools.build <slug>   # or --all for every module
python -m tools.check
```

See `modules/README.md` for the module layout, new-module steps and the strict
package contract. New modules use `gxr_<slug>` IDs. Existing `gxr-<slug>` IDs are
accepted so module identity stays stable across the migration.

### Release and updates

The Manager reads `modules.json` / `modules-experimental.json`, then each
module's `updateJson` (`version`, `versionCode`, `zipUrl`, `sha256`). A higher
`versionCode` is offered as an update.

Tagging a module runs the release workflow. It builds the ZIP, verifies the
uploaded asset, publishes the GitHub release, writes `updates/<slug>.json` and
regenerates the catalogues:

```sh
git tag <slug>/v<version>
git push origin <slug>/v<version>
```

The workflow writes the feed from the verified asset. Do not commit a feed
before its release. Release tags only identify GitHub releases. The Manager uses
the feed.

## Repository layout

```text
modules/<slug>/module/     installable files
modules/<slug>/README.md   module notes and recovery
changelogs/<slug>.md       release notes per version
updates/<slug>.json        generated update feeds
modules.json               generated stable catalogue
modules-experimental.json  generated experimental catalogue
tools/                     build, check, catalogue and feed tools
```

## Acknowledgements

The release tooling and module layout are adapted from
[4uva4ek/galaxyxr-modules](https://github.com/4uva4ek/galaxyxr-modules) and
[aali195/gxr-root-modules](https://github.com/aali195/gxr-root-modules).

The root stack and Manager reference:

- [4uva4ek/KernelSU-GXR](https://github.com/4uva4ek/KernelSU-GXR)
