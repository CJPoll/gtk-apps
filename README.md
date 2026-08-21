# widgets

GTK4 + Ruby desktop applications for a Hyprland (Wayland) system. See
`CLAUDE.md` for architecture and development conventions.

| App | Entry point | What it is |
|--------------|--------------------|--------------------------------------------------|
| bar | `bin/bar` | Per-monitor status bar (layer-shell surface) |
| launcher | `bin/launcher` | Mac-style dock with icon magnification |
| portland | `bin/portland` | Portage frontend (search, install, USE config) |
| hypr-manager | `bin/hypr-manager` | Display layout / workspace-bind GUI |
| airlock | `bin/airlock` | Wifi / ethernet manager (wpa_supplicant control socket) |
| askpass | `bin/askpass` | `SUDO_ASKPASS` password dialog |

## System Dependencies

Package atoms are Gentoo's. On another distribution, translate by the tool
named in each row.

### Core (every app)

| Dependency | Gentoo package | Notes |
|-----------------------|--------------------------------|---------------------------------------------------|
| Ruby 3.4.x | via asdf (`~/.tool-versions`) | `bin/*` wrappers resolve the asdf shim path |
| Bundler + gems | — | `bundle install`; gems listed in `Gemfile` |
| GTK 4 | `gui-libs/gtk:4` | Tested against 4.20; headers needed at gem build |
| GObject Introspection | `dev-libs/gobject-introspection` | Ruby reaches all C libraries through GI typelibs |
| Hyprland | `gui-wm/hyprland` | `hyprctl` + the IPC event socket |

The `gtk4` gem compiles native extensions at `bundle install` time, so the
GTK4 development headers must already be installed.

### Layer shell (bar, launcher)

| Dependency | Gentoo package | Notes |
|------------------|-----------------------------|--------------------------------------------------------|
| gtk4-layer-shell | `gui-libs/gtk4-layer-shell` | **Requires `USE=introspection`** — the Ruby bindings load the `Gtk4LayerShell-1.0` typelib, which that flag installs |

```sh
echo 'gui-libs/gtk4-layer-shell introspection' | sudo tee /etc/portage/package.use/gtk4-layer-shell
sudo emerge --ask gui-libs/gtk4-layer-shell
```

The `bin/bar` and `bin/launcher` wrappers set
`LD_PRELOAD=/usr/lib64/libgtk4-layer-shell.so`. This is required: the
library must interpose libwayland-client symbols before GTK connects to the
compositor, and loading it via GObject Introspection alone happens too late
(see the [gtk4-layer-shell linking notes][layer-shell-linking]).

[layer-shell-linking]: https://github.com/wmww/gtk4-layer-shell/blob/main/linking.md

### bar

Widgets shell out to these tools. A missing tool degrades its widget
(blank or hidden) rather than crashing the bar.

| Tool | Gentoo package | Used by |
|------------|-----------------------------------|----------------------------------------|
| `pactl` | `media-libs/libpulse` | volume widget, audio-sink switching |
| `wpctl` | `media-video/wireplumber` | audio-sink widget (PipeWire) |
| `wpa_cli` | `net-wireless/wpa_supplicant` | network widget (scan/connect) |
| `iw` | `net-wireless/iw` | network widget (link status) |
| `ip` | `sys-apps/iproute2` | network widget (interface addresses) |
| `gdbus` | `dev-libs/glib` (glib-utils) | SNI system tray (StatusNotifierItem) |
| `hyprlock` | `gui-apps/hyprlock` | power controls: Lock |
| `loginctl` | `sys-auth/elogind` | power controls: Power Off |

Optional helper scripts, expected at `~/dev/custom/scripts/`; their widgets
hide themselves when a script is absent:

- `waybar-memory-procs` (memory widget)
- `waybar-battery` (battery widget)
- `waybar-brightness` (brightness widget)

### portland

| Tool | Gentoo package | Used for |
|---------------------|-----------------------------|------------------------------------------------------|
| `emerge`, `portageq`| `sys-apps/portage` | installs, dependency pre-resolution, repo metadata |
| `qlist`, `qsearch` | `app-portage/portage-utils` | installed-state queries, package search |
| `sudo` | `app-admin/sudo` | root work via `sudo -A` (askpass) — never in-process |
| `alacritty` | `x11-terms/alacritty` | interactive terminal for emerge runs |

### hypr-manager

Only `hyprctl` (from Hyprland itself). Writes `~/hyprland.local.conf` —
user-owned; the one app with no sudo path at all.

### airlock

| Tool / service   | Gentoo package                | Used for                                                  |
|------------------|-------------------------------|-----------------------------------------------------------|
| `wpa_supplicant` | `net-wireless/wpa_supplicant` | every wifi operation, over the daemon's control socket    |
| `ip`             | `sys-apps/iproute2`           | link state, IPv4 addresses, default route (`ip -j`)        |
| `dhcpcd`         | `net-misc/dhcpcd`             | addressing — automatic; airlock never triggers DHCP itself |
| `sudo`           | `app-admin/sudo`              | `sudo -A ip link set <iface> up\|down` — the only root path |

Airlock talks to the **running** wpa_supplicant through its UNIX control
socket, so that daemon (the OpenRC `wpa_supplicant` service here) must be
started with a config that grants your user access and lets the daemon
persist its own file. In `/etc/wpa_supplicant/wpa_supplicant.conf`:

```
ctrl_interface=DIR=/var/run/wpa_supplicant GROUP=wheel
update_config=1
```

- **`GROUP=wheel`** (or any group you belong to) makes the per-interface
  socket group-writable, which is what keeps scanning, connecting,
  forgetting and reordering networks free of sudo. Join the group with
  `sudo gpasswd -a "$USER" wheel` and log in again; verify with
  `ls -l /var/run/wpa_supplicant/`.
- **`update_config=1`** lets the root daemon rewrite its own config on
  `SAVE_CONFIG`, which is how a new network is saved. Airlock never writes
  `wpa_supplicant.conf` — without this flag, networks connect but do not
  persist.

Airlock deliberately does **not** use the D-Bus interface
(`fi.w1.wpa_supplicant1`): it is bus-activatable, and since the service
daemon runs without `-u`, activation would start a *second* supplicant
competing for the same interface.

Root work is limited to bringing a link up or down, which runs through
`sudo -A` with `bin/askpass` — never inside the app process.

### Fonts

The stylesheets and widget labels use Nerd Font glyphs:

| Font | Gentoo package |
|-----------------------------|-----------------------------|
| Inconsolata Nerd Font Mono | `media-fonts/nerdfonts` |
| Inconsolata (fallback) | `media-fonts/inconsolata` |

Missing fonts render as placeholder boxes but break nothing.

## Setup

```sh
cd ~/dev/widgets
bundle install
./bin/bar        # or launcher / portland / hypr-manager / airlock
```

`bin/bar` and `bin/launcher` are the Hyprland `exec-once` entry points; they
log to `logs/<app>.log`, truncated per launch.

## Tests

```sh
find test -name '*_test.rb' -exec bundle exec ruby -Itest {} \;
```

Pure-domain and adapter contract tests; no GTK or display required. Adapter
tests read the live portage database (read-only) and drive a scripted fake
wpa_supplicant over a temporary socket — nothing talks to the real daemon
except a handful of read-only smoke tests, which skip themselves when the
system they describe is absent.
