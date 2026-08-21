# apps/airlock

Wifi and ethernet management: wpa_supplicant's control interface driven from
the desktop, plus a privileged link toggle. The protocol adapters and the
pure domain live in `lib/network` (see its CLAUDE.md); everything here is
airlock-private orchestration and UI.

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
the manager holds `Pending(id:, ssid:, kind:)` and `#claim`s it when a
matching `CONNECTED` or `SSID-TEMP-DISABLED` arrives. `kind` drives the whole
policy:

- `:new` — we built the entry. `SAVE_CONFIG` only after it associates, and
  `REMOVE_NETWORK` on `reason=WRONG_KEY`, so wpa_supplicant.conf never
  accumulates credentials that do not work.
- `:select` — the user's existing entry. Never saved, never removed (a
  changed password is theirs to fix), but `SELECT_NETWORK` disabled every
  other network, so all non-`TEMP-DISABLED` ones are re-enabled once the
  connection completes or auto-join is dead until the next restart.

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

## The privileged collaborator has no default

`LinksManager.new` requires `link_control:`. It is the only thing in the app
that runs `sudo -A`, and a manager that silently acquired one would be a
surprising object to construct. Its contract is asynchronous — the outcome
arrives in a completion block, not a return value — because the real adapter
answers from a child watch after askpass; blocking the UI thread on a
password prompt is not an option.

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
