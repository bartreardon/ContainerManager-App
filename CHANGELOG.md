# Changelog

All notable changes to ContainerManager.

## 1.2.0 — 2026-11-30

Moves to Apple's container 1.7.1. Along the way, 1.4.1 fixed a number of security issues in image loading and unpacking, and the app picks up new capabilities from 1.4.1 and 1.6.0.

### New
- **ContainerManager updates itself.** **Update…** in Settings ▸ Updates, or **Update ContainerManager…** in the update alert, downloads the new version, checks its signature, and replaces and relaunches the app. It no longer just opens the release page. Checks still follow **Check automatically**.
- **A privileged helper for the jobs that need root.** It's registered when the app launches; allow it once in System Settings ▸ General ▸ Login Items & Extensions. Disabling it in Settings ▸ Privileged Helper keeps it off. After that, updating `container`, setting up local DNS and turning it off happen without a password prompt for administrators; other accounts are asked for an administrator's password. The helper only installs Apple's notarized `container` package and only touches what that package installed, plus the `/etc/resolver` entries for local DNS.
- **Uninstall container.** With the helper enabled, Settings ▸ Container Tool ▸ **Uninstall container…** stops the services and removes the tool and its local DNS entries. You can keep your images, containers, volumes and machines, or delete them too.
- **Reclaim unused space from a running container.** Right-click a running container (or a stack service) ▸ **Reclaim Unused Space**. Files deleted inside a container don't shrink its disk image on the Mac; this hands that space back. It covers the container's own filesystem and any writable named volumes, so it's most worthwhile on a database that has churned through data. It's `container clean` from 1.4.1, and only works while the container is running.
- **Re-create a container onto the current version of container.** Each container keeps the in-VM agent it was created with, and ones created before container 1.4.1 can't reclaim space. The app recognises them, and their menu offers **Re-create to Reclaim Space…** instead. It rebuilds the container from its own settings: name, image, entrypoint and arguments, environment, ports (including UDP and ranges), volumes, folders shared from your Mac, tmpfs, labels, network, CPU and memory. It then starts it again if it was running. Named volumes keep their data; the confirmation says anything that can't be carried over, and offers to export the filesystem first. If the image can't be fetched, nothing is removed. For a stack service, services that depend on it are updated with its new address. If Reclaim fails on a container the app couldn't identify, the alert offers the same re-create.
- **Choose the account inside a new machine.** New Machine has an **Account** section for the user name, UID, GID and home folder created inside the machine. Leave them blank to match your Mac account, as before. This is `container machine create --user/--uid/--gid/--home` from 1.6.0.
- **Service diagnostics in Settings.** A new **Diagnostics** section in Settings shows the services' version, build and commit, the client library version ContainerManager was built with, the host, the data, install and log folders (each with a Show in Finder button), and container and image counts. It's the same information as `container system status`. **Copy Diagnostics** puts it all on the clipboard for a bug report. If the services and client libraries differ, which is the usual cause of obscure errors, a warning says so; supported services that are only older get a note instead.
- **Restore running containers and machines after the services come back.** Settings ▸ Services ▸ **Restore running containers and machines**, off by default. When ContainerManager stops the services (Stop, Restart, an update or a repair), it notes the containers, machines and stacks that were running, and starts them again once the services are up, whether the app started them or you did from a terminal. Stacks start through their own Start, so services come up in order with their addresses updated. It's remembered until the app quits, so a relaunch doesn't restart things from long ago.

### Changed
- **Built against container 1.7.1** (was 1.2.1). Its client libraries ask the services for an image's platforms before creating a container, which older services can't answer, so creating from an image you hadn't pulled would fail on them.
- **The minimum supported container version is now 1.6.1**, up from 1.2.0. That's the first release with the platform lookup above, and 1.6.1 and 1.7.1 both have signed installers, so older installs get the usual prompt to update and the app can install the update itself.
- **Machines and `container cluster` nodes are left out of Containers and Stacks**, as `container ls` does. container 1.7.1 stops its own start, stop, kill and delete commands acting on cluster nodes, and the app no longer offers them either.
- **Updating container installs the newest release with a signed installer.** container 1.6.0 was published with only an unsigned package, which can’t be checked before installing it, and the update check failed with “No signed installer package was found”. It now skips such a release, and Software Update says it’s out but can’t be installed from the app yet. Once Apple adds the signed package it’s offered as usual.
- **Machine user setup runs on every boot.** container 1.6.0 replaced the one-time `init -u` step with an idempotent setup script, so booting a machine from the app now does what `container machine boot` does. On 1.6 the old step would have booted a second init instead of creating your account.
- **Registries are always reached over HTTPS.** container 1.3.0 removed the `auto` scheme, which quietly used plain HTTP for `localhost` and private-network registries. Pulling from a local registry that only speaks HTTP now fails.
- The sidebar shows the container version as a plain number (e.g. `1.7.1`).
- **Turning off local DNS removes the resolver entry** when the helper is enabled, instead of leaving an inert file in `/etc/resolver`.
- **Local DNS domains are lowercase letters, digits and hyphens**, with each label up to 63 characters. What you type is lowercased.
- **Installing, updating and uninstalling container show their progress.** A small window shows each step: stopping the services, downloading (with a progress bar), installing, and starting them again.

### Fixed
- **Usage keeps updating after the services start or restart.** A container's or machine's Usage stayed on "Measuring…" if ContainerManager was opened before the services were running, or the services were restarted while it was open. Stats now reconnect, and a pane that's still open keeps asking.
- **A failed check for ContainerManager updates no longer shows Sparkle's error.** When the update feed can't be read, the app checks its latest GitHub release instead and offers to download a newer one from the release page; otherwise it says no update is available. The Sparkle error goes to the log. Software Update also puts ContainerManager and container on separate lines, so it's clear which one has the update.
- **Updating container without the helper waits for the Installer to finish.** The app stopped waiting as soon as it saw any supported version, which on an update is the old one, so it restarted the services within seconds while the Installer was still running. It now waits for the new version to appear.
- **Lists no longer squash their rows.** Rows that arrived with a refresh — the first time Images, Networks or Volumes was shown, or a new container appearing in its own group — kept a single-line height, so the second line vanished and sizes were cut off under the row dividers. Leaving the section and coming back used to be the only fix.
- **Updating a stack service's addresses no longer repeats its image's entrypoint.** When a stack started and re-created a service whose dependencies had moved, it passed the whole command line back as arguments, which the runtime appends to the image's ENTRYPOINT. It now rebuilds the service exactly, changing only the addresses.
- **Published ports read as numbers, not quantities.** A container's detail showed port 1337 as `1,337/tcp` and `localhost:1,337`.
- **Long network names stay on one line** instead of wrapping beside the subnet.
- **The "not running", "needs updating" and "not installed" screens fit.** They were drawn in the narrow list column, which cut off their text and buttons. They now fill the main area of the window.

## 1.1.0 — 2026-08-07

Moves to Apple's container 1.2.1 and picks up two of its new capabilities.

### New
- **Forward your SSH agent to an image build.** A switch on the Build Image sheet passes `--ssh default`, so a Dockerfile can reach private repositories with `RUN --mount=type=ssh …` without a key ever being written into the image.
- **Export a container's filesystem.** Right-click a container ▸ **Export Filesystem…** to save it as a tar archive. Useful for inspecting or extracting what's inside a running container — note it's the files only, with no layers or image configuration, and `container` has no matching import, so it doesn't load back.
- **See which images nothing is using.** Images not referenced by any container (running or stopped) or machine are badged **Unused**, and **Delete Unused Images…** removes them in one go through the usual confirmation. Stopped containers count, which is why deleting an image can appear to free nothing: its data stays alive while something still references it. The runtime's own builder and init images are never listed, so they can't be swept up — though superseded `vminit` versions will show, and are usually the easiest space to reclaim.
- **Save and load images as archives.** Right-click an image ▸ **Save as Archive…** writes an OCI archive (layers and configuration included), and **Load from Archive…** reads one back. Unlike the container export this genuinely round-trips, so it's the way to move an image to another Mac or keep one that isn't in a registry.

### Fixed
- **A stack's web UI is judged by the service that serves it.** The menu bar offered to *start* a stack whose site was already up, and "Open in Browser" stayed enabled when the web service was down but something else was running. Both now check the service carrying the web address, so a one-shot init container exiting doesn't misreport the site.
- **A partly-running stack couldn't be stopped.** The toolbar swapped Start for Stop based on every service running, so a stack containing a one-shot service — an init container that exits by design — could never show Stop at all. Both buttons now hold their positions and enable or disable instead.

### Changed
- **Consistent toolbars across every section.** Actions that create things (New Machine, New Container, Build/Pull Image, New Network, New Volume, New Stack) sit at the window's leading edge, where Finder puts its own, so they no longer shift sideways when you select something. The selected item's actions — start/stop, item-specific ones, and Delete — sit together at the detail pane's leading edge. Delete is a direct button everywhere now, rather than being tucked inside the ⋯ menu on Machines and Containers.
- **Saving, loading and exporting show progress**, and reveal the finished file in Finder when they're done.
- **Lists group things together.** Volumes group by label or the stack that created them; containers and networks by the stack they belong to; images by what uses them, with anything used by more than one thing under **Shared** and the rest under **Unused**. Group headers collapse with a click and stay collapsed across relaunches.
- **Built against container 1.2.1** (was 1.0.0). Verified against both a 1.2.0 and a 1.2.1 daemon.
- **The minimum supported container version is now 1.2.0**, up from 1.0.0. That's the oldest daemon the 1.2.1 client libraries have been verified against; older ones failed obscurely over XPC instead of prompting you to update. Exporting a container needs 1.2.1.

## 1.0.8-1 — 2026-08-06

A rebuild of 1.0.8 fixing stacks that broke when restarted.

### Fixed
- **Restarting a stack no longer breaks the services in it.** Services find each other by IP, and those addresses are written into a container's environment when it's created — but the runtime reassigns them as containers start, so after a restart every dependant was left calling an address that no longer existed (`dial tcp 192.168.69.4:3306: connect: no route to host`). Starting a stack now brings its services up in dependency order and re-creates any whose addresses have gone stale. Only the address entries are changed — anything edited by hand since, such as a corrected password or a tweaked command, is carried over untouched.
- **Creating or starting a stack no longer stalls at the end.** Each service was waited on until it accepted connections, including the last one that nothing depends on — so a slow-starting app (Fleet running its database migrations, say) held the sheet open long after the work was done. Only services that others actually address are waited for now.
- **Custom stacks are remembered too.** Stacks built with the custom builder now save their definition like template and compose ones, so they also self-heal and can use **Re-create** and **Prefill from definition**.
- The readiness log names the address it's waiting on, and skips the wait entirely for a container that has no address yet, instead of timing out against nothing.

## 1.0.8 — 2026-08-05

### New
- **Environment variables when building an image.** The Build Image sheet has an **Environment** switch that reveals a `KEY=value` field, with **Import from File…** to load a `.env` file (the format `--env-file` accepts — comments, `export`, and quoted values are handled). Values are applied both ways: passed as `--build-arg` for Dockerfiles that declare matching `ARG`s, and baked into the image as `ENV` defaults so containers run from it inherit them. Saved builds remember their env.
- **Import an env file when running a container.** The container create sheet's Environment field gains the same **Import from File…** button.
- **Edit a stack's services.** A stack's detail view gains **Add Service…**, plus **Replace…** and **Remove from Stack** on each service. Replacing re-creates a service with new settings — the way to repair one that failed to create — carrying over the stack's labels, network, and web URL, and leaving named volumes untouched.
- **Stacks keep a log of how they were built.** A **Log** button on a stack shows what its import couldn't carry over, the full creation transcript including readiness waits and any failure, and services added or replaced since — the import summary previously appeared once in an alert and was then gone. Stored beside the stack's definition and removed with it.
- **Stacks list the volumes they use.** A **Volumes** section shows each named volume the stack mounts and which service mounts it where, so the association is visible without cross-referencing creation dates in the Volumes section.

### Changed
- **Compose import understands `${VAR}` and `command:`.** Compose files that interpolate variables (`MYSQL_PASSWORD=${MYSQL_PASSWORD}`) previously failed to import, because `${…}` clashed with the stack format's own field syntax. Each variable now becomes a field on the create sheet, prefilled from a `.env` sitting next to the compose file, with password-like names masked; `${VAR:-default}` is honoured. A service's `command:` (string or list form) is also carried through instead of being dropped, so images that need one — Fleet, Redis with flags — import intact.
- Commands are now split with quotes respected, so `sh -c "a && b"` stays a single argument instead of being torn apart on spaces.
- **Compose `platform:` is honoured.** Apple silicon can run `linux/amd64` images under emulation, so a service pinned to x86 now carries that through instead of failing with "image … does not support required platforms". Compose's `linux/x86_64` spelling is translated to the OCI `linux/amd64`.
- **Group volumes by label.** The Volumes list groups into collapsible sections so it's clear what belongs together, instead of guessing from creation dates. A volume's group comes from a label you set (right-click one or several → **Set Label…** / **Group N Volumes…**), a label recorded on the volume itself, or — while the stack is running — the stack that mounts it. Stacks now claim their named volumes up front so the association is written to the volume as a real label, surviving deletion of the stack. Right-clicking a group header acts on the whole group: select, relabel, or delete it.
- **Stacks remember what they were created from.** The definition and the values entered at create time — including anything pulled in from a compose file's `.env` — are saved with the stack. A stack that's missing services (one that failed to create) now shows them with a **Re-create** action that rebuilds them exactly as defined, and the service sheet can **Prefill from definition** instead of retyping image, command, env, ports, volumes, and platform. The saved definition can contain credentials, so it's written owner-read-only and deleted with the stack.
- **Stack services wait for their dependencies.** Compose's `depends_on: condition: service_healthy` can't be honoured directly, and "started" isn't "ready" — a database initialising a fresh volume can take a minute, while a dependent that connects on startup (Fleet runs `fleet prepare db` immediately) fails outright against it. Each service is now waited on until it accepts connections on the ports it exposes before the next one starts.
- **Open a terminal into a stack service.** Right-click a service in a stack for **Open Terminal** (in-app) or **Open in Terminal.app** — the shell sees the stack's volumes mounted, so its data is inspectable in place.
- **Creating a stack shows progress immediately.** The sheet scrolls to the progress log when you hit Create and seeds a first line, instead of appearing to hang while the first image downloads.
- **Compose imports say *why* a key was skipped.** Instead of a bare list, each entry explains the consequence — e.g. "`restart:` — restart policies aren't supported; start the stack again if a service stops" — and the list is kept in the stack's log rather than only shown once.

### Fixed
- **Creating a stack no longer freezes the app.** Image pull, unpack and container creation ran on the main actor (the target defaults every type to `MainActor`, and the orchestrator was explicitly annotated too), so the create sheet couldn't repaint or scroll for the whole run. That work now runs off the main actor, with only progress callbacks hopping back.
- **The progress log stays in view.** The sheet scrolled to the log once when the run started, then the log box grew line by line and slid below the fold. The log and status areas are now fixed-height, and the sheet re-pins to them as they update.
- **A create sheet says what happened.** A failed run left "Cancel" beside a re-armed "Create", as though nothing had occurred — while services created before the failure were in fact running. Both sheets now report "Created N of M services" with the reason, and offer **Close** (plus **Retry** on failure) instead.
- **Stacks are checked before anything is created.** Missing host bind paths, mount paths left empty by an unset variable, invalid port mappings, and missing images are all reported together up front, instead of standing up half a stack and failing on the last service.
- **Replacing a service kept the whole command.** The runtime stores a container's executable separately from its arguments, so the prefill dropped `argv[0]` — `sh -c "…"` came back as `-c "…"` and the container failed to start.
- **Pasting a docker-compose file into the Build Image sheet** produced a cryptic `unknown instruction: services:` from the builder. It's now detected up front, pointing at Stacks ▸ New Stack ▸ Import Template… instead.

## 1.0.7 — 2026-07-21

### New
- **Menu bar item.** ContainerManager now lives in the menu bar: the icon reflects whether the container subsystem is running, and its menu gives quick access to **running machines** (Open Terminal, Copy IP) and **stack web UIs**, plus Start/Stop services and Open/Quit. A web UI that's running opens in the browser; one that's stopped starts the stack instead. ContainerManager keeps running in the menu bar after you close the window, and the **Dock icon hides while no window is open** and returns when you open one. "Open Container Manager" reuses the existing window rather than opening another. Settings ▸ Menu Bar toggles the icon.
- **Custom stack name & icon.** A stack's detail view now has an **Appearance** section to give it a friendly name and pick an icon (from a set of SF Symbols). These show in the Stacks list, the window title, and the menu bar.

## 1.0.6 — 2026-06-30

### New
- **Software updates.** ContainerManager now checks GitHub for newer releases of **both itself and the Apple container tool** (previously it only flagged container installs *below* its minimum version). **Check for Updates…** in the app menu runs a check and reports a per-component summary. Settings ▸ Updates shows a **Components** panel with each piece's installed version and status, an automatic-check cadence (on launch / daily / weekly / never), and the last-checked time. A newer container release also surfaces as a passive **Update to …** badge in the sidebar. Applying a container update reuses the signed-installer flow; ContainerManager updates open the release page for download (the app doesn't self-update yet).
- **Stack definitions are now files.** Templates are declarative JSON documents (`.containerstack`) instead of code — see the [stack definitions guide](https://github.com/bartreardon/ContainerManager-App/wiki/Stack-Definitions):
  - **Import**: New Stack ▸ **Import Template…** (or double-click a `.containerstack` in Finder). Imported templates join the New Stack menu, stored in `Application Support/ContainerManager/StackTemplates` (New Stack ▸ **Show Templates Folder** to hand-manage them).
  - **Export**: every template's create sheet has **Export…** — including the built-ins, which now ship in the same format and double as documented examples.
  - **docker-compose import**: choosing a `compose.yml` converts a practical subset (image, environment, short- and long-form ports/volumes, depends_on ordering; service-name references become `${IP:…}` tokens). Services that can't be represented (e.g. `build:`) are skipped rather than failing the whole file, and everything that didn't carry over is summarised in an "Imported with caveats" alert.

### Fixed
- **Container services left stopped after an update.** Updating the container tool stops services so the installer can replace files; it now restarts them afterwards only if they were running beforehand, instead of leaving them down.

## 1.0.5 — 2026-06-23

A "Mac-native polish" release.

### New
- **Multi-selection + bulk actions.** Shift/⌘-click to select several items (⌘A selects all); right-click acts on the whole selection — Start / Stop / Delete many machines, containers, stacks, images, networks, or volumes at once.
- **Copy & drag-out.** ⌘C (and drag) copies an item's name/id as text — images copy their full reference (e.g. `docker.io/library/nginx:latest`) — to paste into Terminal, a Dockerfile, or the app's own fields.
- **Search.** Each section has a search field (⌘F) to filter by name/id/image.
- **Settings window (⌘,).** Set the container CLI location (or leave it Automatic) and the list refresh interval.
- **Window tabs.** ⌘T opens a new tab (⌘N still opens a new window); the tab title shows the current section and selected item, e.g. "Machines — dev".

### Changed
- The detail pane shows a count when several items are selected.
- Status indicators now convey state by **shape and colour** (and read out to VoiceOver), not colour alone.
- Remembers the selected section per window across launches.

## 1.0.4 — 2026-06-23

### New
- **Right-click context menus.**
  - Sidebar category rows → **New …** for that category.
  - A list's empty/blank area → **New …** for the current category.
  - A list item → **Start / Stop / Delete** (as applicable). Machines and containers also offer **Open Terminal** (in-app tab) and **Open in Terminal.app**.
- **Menu bar commands** (with shortcuts where it makes sense):
  - **File ▸ New ▸** Machine (⇧⌘M), Container (⇧⌘K), Stack (⇧⌘S), Image (⇧⌘B), Network, Volume.
  - **File ▸ Start / Stop Container Services.**
  - **View ▸** one item per category, **⌘1–⌘6**, switching the focused window.
  - **Help** rebuilt with links to the GitHub repo and the bundled guides (replacing the default "Help isn't available").
- **Import a Dockerfile from a file.** The Build Image sheet has an **Import from File…** button next to the editor — pick any file on disk and its contents load in.
- **Drag a Dockerfile to build.** Drop a Dockerfile (or a folder containing one) onto the Images view or the sidebar's **Images** entry to open the Build sheet prefilled with it.

### Fixed
- **Homebrew installs not detected** ([#1](https://github.com/bartreardon/ContainerManager-App/issues/1)). When `container` was installed via Homebrew (`/opt/homebrew/bin`), the app reported it as not installed and offered to reinstall. The CLI path resolver now checks the Homebrew location in addition to `/usr/local/bin`.

## 1.0.2 — 2026-06-15

### New
- **Build images from a Dockerfile.** The Images section gains a **Build Image…** action: edit a Dockerfile in-app, give it a tag, and build a local image with live output. Builds are saved under Application Support (Images › Build › *Reveal in Finder* to hand-manage and add files for `COPY`/`ADD`), and the build folder is the build context. The result is a normal local image, so it's immediately usable for containers and machines — with one-click **Create Machine** / **Run Container** shortcuts after a successful build (matching the "bring your own machine image" flow).
- **Create a container or machine from any image.** The image detail view now has **Run Container** and **Create Machine** actions that open the create sheet prefilled with that image — so the shortcut isn't limited to a freshly built image.

### Fixed
- **False "Base Environment Missing" on a working install.** The readiness check looked for the init-filesystem (`vminit`) image by an exact, build-time version tag. When the app was built against a different `containerization` version than the installed `container` CLI, the tags didn't match and a perfectly healthy system was reported as missing its base environment, with a Repair button that couldn't fix it.
- **Fresh-install "Repair" deadlock.** Readiness no longer requires the `vminit` image to be present at all. That image is fetched on demand the first time a container or machine is created, so a brand-new install legitimately has none yet — but the old check hid the create UI behind a Repair wall, and the only thing that pulls `vminit` is creating something. The check now gates solely on a configured **default kernel** (the real boot prerequisite), which `system start --enable-kernel-install` installs and Repair can genuinely fix. The corresponding gate is retitled "Linux Kernel Not Installed."

### Changed
- **Start/Stop moved to the toolbar's leading edge** in the machine and container detail views, with the Details/Terminal toggle centred and the remaining actions kept on the right. Stop is no longer next to "Open in Terminal," so reaching for a shell can't accidentally stop the machine or container.
- **Dependency on the `container` package is now a pinned remote reference** (`apple/container`, exact `1.0.0`) instead of a local path that assumed a specific checkout layout. The project now builds on any machine without extra setup, and the pin keeps the app aligned with a known CLI version.

### Docs
- Added a [building images guide](https://github.com/bartreardon/ContainerManager-App/wiki/Images-and-Builds); updated the Images feature list and the container-machine guide to point at the in-app build flow.

## 1.0.1 — 2026-06-14

### New
- **More one-click stack templates.** Alongside WordPress + MariaDB, the New Stack menu now offers **PostgreSQL**, **PostgreSQL + Adminer**, **Mailpit** (local email testing), **Gitea**, **code-server** (VS Code in the browser), and **Nginx + host folder** (serve a folder from your Mac). Templates are now data-driven, so they share one create flow.
- **Integrated terminal for containers.** Container detail gains a Details/Terminal toggle that opens an interactive shell inside a running container (`exec`), in addition to the existing machine terminal.
- **Guided setup & health checks.** ContainerManager now:
  - offers to **download and install** the `container` tool (latest release) when it isn't present;
  - requires a **minimum version (1.0.0)** and prompts to update an older install instead of failing silently;
  - detects when the services are running but the **base Linux environment** (kernel / init filesystem) didn't finish downloading, and offers a one-click **Repair**.
- **App identity.** The app now presents as "Container Manager" and is categorized as a Utility.

### Fixed
- **Machine terminal working directory.** The integrated machine terminal now opens in your shared macOS home (`/Users/<you>`), matching Terminal.app, instead of the machine's `/home/<you>`.
- **code-server stack start failure.** The code-server template no longer crashes on first launch with a permission error writing its config volume; it now uses an image that handles volume ownership correctly.

### Docs
- Added a Stacks guide and a note about the one-time Metal Toolchain component needed to build the app.

## 1.0.0 — 2026-06-12

Initial release — a native macOS app for Apple's `container` tool:

- **Machines, Containers, Images, Networks, Volumes,** and **System** control, all through `container`'s own client libraries.
- Create and run containers (image, command, env, resources, network, published ports, volume/bind mounts); create and manage container machines.
- **Guided Stacks**: WordPress + MariaDB, plus a custom web + database builder, with automatic networking between services.
- **Integrated terminal** for container machines, and an "Open in Terminal.app" option.
- Daemon status with start/stop, CLI auto-discovery, and machine boot diagnostics.
