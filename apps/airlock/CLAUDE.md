# apps/airlock

Wifi and ethernet management: wpa_supplicant's control interface driven from
the desktop, plus a privileged link toggle. The protocol adapters and the
pure domain live in `lib/network` (see its CLAUDE.md); everything here is
airlock-private orchestration and UI.

## The shell is one window, deliberately

`Application` follows the repo's re-activation pattern (reuse `@window`
unless it was destroyed, then `present`), and airlock is the app that most
needs it: a second window would mean a second `WifiManager`, a second pair
of wpa_supplicant control sockets and a second `ATTACH`ed event listener
racing the first over the same daemon. Gio forwards a second `bin/airlock`
launch to the running instance as another `activate`, so the guard is the
only thing standing between a stray relaunch and duplicate sockets.

Airlock is an ordinary toplevel, not a layer-shell surface, so it paints its
own background. `assets/base.css` declares `window { background-color:
transparent; }` for the bar and launcher — they draw pills straight onto the
desktop — and that rule loads at `PRIORITY_USER`, above the theme, for every
app in the repo. An ordinary window that does not override it renders as
text floating over the wallpaper; `assets/airlock.css` sets an opaque
background as its first rule.

## Launching

`bin/airlock` is the ordinary-window launcher (system Ruby, `bundler/setup`,
log to `logs/airlock.log`; no layer-shell preload). `desktop/airlock.desktop`
puts it in wofi's drun list via `bin/install-desktop-entries`; its
`StartupWMClass` is the application id `com.example.airlock`. Runtime
prerequisites (wpa_supplicant `ctrl_interface=... GROUP=wheel`, your user in
`wheel`) are in the repo README, `### airlock`.

## The connect dialog has no Enter-to-submit

The user clicks Connect; Enter in the password field does nothing. Connect is
sensitive only while `Domain::CredentialRules.complete?` holds (PSK of at least
8 characters; an EAP login also needs an identity). An Enter path was removed
because the earlier one bypassed that rule and GTK cannot be loaded without a
display to test one here; restoring it needs a run on a display.

## Smoke-testing the running app

The acceptance path for the UI tasks is the live system, not a test file:

```sh
./bin/airlock &                       # window state lands in logs/airlock.log
hyprctl clients -j | ruby -rjson -e '…'   # assert class/title/geometry
grim -g "<x>,<y> <w>x<h>" /tmp/shot.png   # confirm it actually rendered
pkill -f 'apps/airlock/mai[n].rb'     # note the bracket
```

Two traps, both silent:

- `pkill -f 'apps/airlock/main.rb'` matches *the shell running the pkill*,
  whose command line contains that string, and the cleanup kills the script
  mid-run. Bracket a character (`mai[n].rb`) so the pattern cannot match its
  own invocation.
- `hyprctl clients -j` prints both `class` and `initialClass`, so
  `grep -c` counts two lines per window. Count parsed objects, not lines, or
  a working single-instance guard reads as broken.

## The window is the only thing that knows a manager exists

`Window` builds the managers, wires their `on_*` callbacks to widgets, and is
what every widget callback lands in. The panels and rows below it receive
domain objects and `on_<interaction>:` lambdas and nothing else — an
`AccessPointRow` reports which access point was clicked, and whether that
means `connect_known`, a password dialog or an immediate `connect_open` is
decided one layer up, where the list of saved networks lives.

Which interface it builds that manager for comes from
`WifiManager.available_interfaces`, not from the socket directory: a control
socket alone is not enough, because wpa_supplicant also exposes `p2p-dev-*`
sockets that sort *before* the real interface's and cannot carry a
connection. The answer is the intersection of the live sockets and the
wireless links. No interface at all is a labelled panel, not a later failure
on every button.

The window also owns the state that spans a click: `@known_networks` (so a
scanned SSID can be recognised as one wpa_supplicant already has) and
`@prompted` (the access point whose dialog is waiting on an answer, so a
`WRONG_KEY` event can reopen the same dialog with an error on it). Commands
that change the saved list — `forget`, `reorder` — answer with the list that
remains, so the re-render comes from the daemon rather than from the window's
bookkeeping.

## GTK4 dialogs answer in a block

`Gtk::Dialog#run` is gone, so `ConnectDialog#ask` connects `response`,
destroys itself, and yields the credentials once (or nil on cancel).
Everything that happens after an answer lives in that block.

Two things about credentials: they are never stored on the dialog beyond the
entry it collects them in, and `Gtk::PasswordEntry` (with
`show_peek_icon = true`) is the masked entry plus its reveal toggle. Connect
stays insensitive until the passphrase could plausibly be accepted — WPA-PSK
is 8–63 characters, and refusing a shorter one here turns a cryptic
"wpa_supplicant rejected set psk" into a button that is not clickable yet.

## Driving the UI without a pointer

There is no input-injection tool on this system (no ydotool/wtype), so
"click it and see" is not available to an agent. A driver script that boots
the real `Application` and adds its own `activate` handler can click for it:

```ruby
app.signal_connect('activate') do   # runs after the app's own handler
  GLib::Timeout.add(100) { ... }    # poll a step to a tick deadline
end
button.activate                     # emits "clicked" on a Gtk::Button
Gtk::Window.list_toplevels          # dialogs are NOT in Gtk::Application#windows
```

Walk the widget tree with `first_child`/`next_sibling` to find widgets by
class or label. Steps are polled with a deadline rather than slept on, and a
step that acts must be separated from the step that waits for the result —
a polled step runs again every tick, so a click inside one fires repeatedly.

This covers the safe paths end to end (scan → daemon → event → re-render, and
the dialog's own behaviour). The paths that mutate the user's network —
joining, forgetting, reordering — are left to the operator; a failed join on
the machine's only interface takes the session's connectivity with it.

## Managers publish, they never reach into the UI

Each manager exposes named `on_<something>` registrars — `on_scan_results`,
`on_state_change`, `on_links_change`, `on_error` — and the window wires them
to widgets. One handler per name; registration answers `self` so calls chain.
The mechanics are shared in `Managers::Callbacks`, which every manager
includes.

Handlers run UI code from inside GLib timers and watches. An exception thrown
there unwinds out of `Gio::Application#run` and takes the process with it, so
`Callbacks#notify` logs and swallows anything a handler raises. Do not
"improve" that by letting it propagate.

## Manager methods report, they do not raise

A manager method is called straight from a button handler. Daemon refusals,
timeouts, unreachable sockets and unsendable values all become an `on_error`
message and a nil/empty/false return — `WifiManager#guard` is the single
place that conversion happens. Callers stay free of `begin/rescue`, and a
wifi network that will not join is a label in the window, not a crash.

Two consequences worth remembering:

- `known_networks` answers `[]` when the daemon is unreachable, not nil.
- `ArgumentError` is in the rescue list on purpose: it is what `WpaControl`
  raises for a value it cannot frame (a password containing a newline).

## The event pump is the seam

`Network::WpaEvents` deliberately contains no GLib; `WifiManager#start` puts
its socket on the main loop and `#pump` is the body of that watch:

```ruby
@channel = GLib::IOChannel.new(events.io.fileno)
@watch = @channel.add_watch(GLib::IOCondition::IN) { pump; true }
```

The channel is only a readiness signal — the bytes are read through the
adapter — but it must stay referenced in an ivar for as long as the watch
lives, and the watch is torn down with `GLib::Source.remove`. Because `#pump`
is public and takes nothing, a test delivers events by pushing lines onto a
fake adapter and calling it directly: no main loop, no sockets, no waiting.
One integration test (`wifi_manager_event_loop_test.rb`) covers the wiring
`#pump` alone cannot.

## A connection in flight is one `Pending` record

Connect commands return immediately; the outcome arrives as a later event, so
the manager holds `Pending(id:, ssid:, kind:, held_off:)` and `#claim`s it when a
matching `CONNECTED` or `SSID-TEMP-DISABLED` arrives. `kind` drives the whole
policy:

- `:new` — we built the entry, enabled it and `SELECT_NETWORK`ed it (enabling
  alone would not move an existing association). `SAVE_CONFIG` only after it
  associates, and `REMOVE_NETWORK` on `reason=WRONG_KEY`, so
  wpa_supplicant.conf never accumulates credentials that do not work.
- `:select` — the user's existing entry. Never saved, never removed (a
  changed password is theirs to fix). Selecting the network that is already
  current is a no-op (no `CONNECTED` would ever resolve it).

Both kinds ran `SELECT_NETWORK`, which disabled every other network, so on
completion (before any `SAVE_CONFIG`, which persists enable state) and on a
wrong key, the other networks are re-enabled — except `TEMP-DISABLED` ones
and those in `held_off`, the ids the user had disabled before the attempt.
An attempt that ends with neither event (AP out of range, `CONN_FAILED`, an
EAP rejection) is undone by `abandon_pending` before the next connect,
`forget`, `reorder` or `close`.

Events for another network id are not ours: they publish a state change and
nothing else. An event with no id at all is assumed to be ours, because only
one attempt is ever in flight and refusing it would leave working credentials
unsaved.

`TEMP-DISABLED` is the daemon's own auth-failure back-off — re-enabling those
entries restarts the retry storm, so they are always skipped.

## Priorities are renumbered wholesale

wpa_supplicant priorities are arbitrary integers with no defined tiebreak (it
falls back to network id). `reorder` therefore assigns a dense descending
sequence to *every* known network and saves once, rather than swapping two
values: incremental swaps accumulate duplicates until the order stops meaning
anything. `known_networks` sorts by `[-priority, id]` to match the daemon's
own ordering, and enriches each entry with `GET_NETWORK <id> priority`
because `LIST_NETWORKS` does not report it. An unset priority answers `FAIL`,
which reads as 0.

## Only LinksManager polls

There is nothing to subscribe to for interface state, so it refreshes on a
`GLib::Timeout`. Everything else in airlock is event-driven. To keep a
five-second poll from fighting the pointer, `refresh` publishes only when the
list actually differs — `Network::Link` is a Struct and compares by value, so
that is the whole test.

That "publish only on change" rule is also why the address in the status
header arrives from here rather than from wpa_supplicant: an association
completes seconds before dhcpcd has an address to show, so the header holds
the address separately (`render_address`) and redraws its detail line
whenever either half changes.

## The privileged collaborator has no default

`LinksManager.new` requires `link_control:`. It is the only thing in the app
that runs `sudo -A`, and a manager that silently acquired one would be a
surprising object to construct. Its contract is asynchronous — the outcome
arrives in a completion block, not a return value — because the real adapter
answers after askpass; blocking the UI thread on a password prompt is not an
option.

`Adapters::LinkControl` is that adapter, and it is the whole of airlock's
root surface: one command shape, `sudo -A ip link set <iface> up|down`, with
`SUDO_ASKPASS` pointed at `bin/askpass` so the password is collected in a
GTK dialog rather than on a terminal that does not exist. The wait happens on
its own thread and the answer hops back with `GLib::Idle.add`, because
everything it wakes up (the banner, the panel's refresh) is UI. Portland's
`ConfigInstaller` has the same shape; a privileged command in this repo is
expected to look like it.

Its process boundary is an injected callable, `run:`, whose default is the
real `sudo`. That is what makes the command line and the environment
assertable — the tests check the exact argv and that `bin/askpass` is on disk
and executable, and never invoke sudo. The argv is an array, so there is no
shell and no quoting; the name is still checked against a kernel-interface
pattern, and a name that fails it raises `ArgumentError`, which the manager's
`guard` turns into a message in the window.

`ip link set` is idempotent, which is why the toggle button has no pending
state. A button that disabled itself on click would need a re-enable, and the
only thing that re-renders the panel is a *change* in the links — which a
failed toggle never produces, so the button would stay dead. A second click
asks for the state the first one is already asking for.

## Faking the adapters

`test/support/fake_wpa_control.rb` holds `FakeWpaControl` and
`FakeWpaEvents`: minitest 6 ships no `Mock` and no `stub`, so collaborators
are hand-rolled. `FakeWpaControl` records every call as
`[:set_network, 7, 'ssid', 'Halda']` and answers from a reply table keyed
either by command name or by exact arguments; an Array reply is a script
whose last entry repeats, which is how "the listing changes after
`REMOVE_NETWORK`" is expressed, and an exception is raised rather than
returned. Fake only the socket boundary — the parsers stay real, so a manager
test exercises the domain for free.

## Nothing here logs a credential

The same rule as `lib/network`, and it reaches the error messages: `guard`'s
text names the action and the SSID, and `build`'s names the *variable* that
was rejected, never its value. A PSK or EAP password in an `on_error` string
ends up in `logs/airlock.log`.
