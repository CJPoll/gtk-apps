# lib/network

Shared networking code for the bar's status widget and the airlock app:
wpa_supplicant control-socket adapters, link inspection, and the pure domain
that models both.

## Namespace is flat

Constants are `Network::AccessPoint`, `Network::LinkParser`,
`Network::WpaControl` — no `Domain::`/`Adapters::` sub-namespaces. This
follows `GtkKit` (also flat); `Compositor` predates the convention. Bucket
*discipline* still holds even though bucket *directories* do not:

- Domain files (`security.rb`, `signal.rb`, `frequency.rb`, `link_parser.rb`,
  the structs) must never require `gtk4`, open a socket, or shell out. They
  are unit-tested with no mocks.
- Adapter files own all side effects and return raw strings or domain
  structs — never GTK objects, never parsed-by-hand data.

## Struct member overrides need `self[:member]`, not `super`

`Struct.new(..., keyword_init: true)` defines accessors on the struct class
itself, so an override in the block body has no superclass method to call.
Nil-defaulting a member reads the slot directly:

```ruby
def flags
  self[:flags] || []   # `super` raises NoMethodError here
end
```

## Interface filtering is classification, not a blocklist

`LinkParser` keeps only names matching the kernel's predictable prefixes —
`wl*` (wifi) and `en*` (ethernet). This machine has ~16 docker bridges plus
veth pairs; enumerating them to exclude them would rot. Anything unclassified
is simply not a link airlock manages.

## `ip -j addr show` already reports operstate

Its `operstate` field carries the same value as
`/sys/class/net/<iface>/operstate` (uppercased). One `ip` call is enough —
adapters need not read /sys for link state.

## Tests mirror the lib path

`lib/network/security.rb` → `test/network/security_test.rb`. Structs and
their small derived helpers share `test/network/models_test.rb`, one
`Minitest::Test` subclass per struct.

## Every SSID on the wire is printf-encoded

Scan results, network listings and event lines all print SSIDs through
wpa_supplicant's `printf_encode`: `\\`, `\"`, `\n`, `\r`, `\t`, `\e`, and
`\xNN` for every other byte. An SSID is 32 arbitrary bytes and the protocol is
line- and tab-delimited text, so this is not optional — decode with
`Network::Ssid.decode` wherever an SSID is read, including the `ssid=` field
of a STATUS reply or an event line. Decoding is byte-wise: consecutive
`\xNN` escapes spell out one multi-byte UTF-8 character.

The upshot for the split: a literal tab inside an SSID arrives as `\t`, so
splitting a row on tabs can never be confused by its contents.

## Tab-splitting needs an explicit limit

`"0\tHalda\tany\t".split("\t")` drops the trailing empty field and yields 3
elements, not 4. Both listings end in a legitimately-empty column (flags in
`LIST_NETWORKS`, a hidden SSID in `SCAN_RESULTS`), so always
`split("\t", COLUMNS)` and reject rows whose length still falls short.

## Parsers skip malformed rows, they never raise

Input is the live output of a long-running daemon that may be mid-upgrade or
answering `FAIL`. A parser returns `[]`/`{}` for `nil`, empty, and error
replies, and drops any row it cannot make sense of. One garbled beacon must
not empty the scan list or take down the UI.

## Coerce numbers by key, not by shape

`StatusReply` promotes only the members of an explicit `INTEGER_KEYS` set.
Coercing anything that looks like digits would turn an all-numeric SSID (or
`id_str`) into an Integer. Same reasoning applies to any future key=value
reply.

## STATUS and SIGNAL_POLL share one vocabulary

STATUS spells its keys lowercase (`freq`, `wpa_state`), SIGNAL_POLL uppercase
(`RSSI`, `FREQUENCY`). `StatusReply.parse` downcases both, so a manager can
merge the two hashes and read `status[:freq]` and `status[:rssi]` without
caring which command answered.

## Only events airlock acts on get a type

`Events.parse` maps `SCAN-RESULTS`/`CONNECTED`/`DISCONNECTED`, plus
`SSID-TEMP-DISABLED` **only when `reason=WRONG_KEY`** (that is the wrong-
password signal). Everything else — including a temp-disable for another
reason — is `:unknown`, and every event carries its original line as
`payload[:raw]` so it can be logged without being interpreted. Blank input
returns `nil` rather than an event, so a drained socket buffer maps straight
through.

## Capturing fresh protocol fixtures

Test fixtures are real captures. To take more, talk to the live daemon
read-only from a scratch script — bind a client path, connect, send, `recv`:

```ruby
s = Socket.new(Socket::AF_UNIX, Socket::SOCK_DGRAM, 0)
s.bind(Socket.pack_sockaddr_un("#{Dir.tmpdir}/probe-#{Process.pid}"))
s.connect(Socket.pack_sockaddr_un('/var/run/wpa_supplicant/wlo1'))
s.send('SCAN_RESULTS', 0)
puts s.recv(65_536).inspect   # .inspect — the tabs matter
```

Read-only commands (`PING`, `STATUS`, `SIGNAL_POLL`, `SCAN_RESULTS`,
`LIST_NETWORKS`, `GET_NETWORK`) are safe against the running daemon; anything
that mutates state is not.

## The control socket is a datagram socket, so the client must bind too

`SOCK_DGRAM`, not `SOCK_STREAM`: the daemon answers by sending to the
address a request arrived from. A client that only `connect`s has no address
to reply to and hears nothing back. `Network::WpaSocket` binds a private path
(`$XDG_RUNTIME_DIR/airlock-<pid>-<n>`) before connecting and unlinks it on
close — the counter matters because the app holds two sockets at once
(`WpaControl` and `WpaEvents`) and a per-pid path would collide with itself.

## Discard pending datagrams before every request

A request whose reply timed out does not cancel the reply; it arrives later
and sits in the queue. Read it as the answer to the *next* command and every
reply after that is off by one — `ADD_NETWORK` returning the previous
`SCAN`'s `OK`, and so on. `WpaControl#request` therefore drains the queue
before sending. This is also why the request socket must never `ATTACH`:
event lines would poison the same queue.

## Quoting is the adapter's job, driven by a variable table

wpa_supplicant's config grammar quotes free text (`ssid`, `psk`, `identity`,
`password`, `phase2`) and leaves keywords bare (`key_mgmt`, `eap`,
`priority`). Getting it wrong is not a syntax error:
`SET_NETWORK 0 ssid Halda 5G` answers `OK` and sets the SSID to `Halda`.
`WpaControl::QUOTED_VARIABLES` decides, so no caller can forget; `quote:`
overrides it for a variable the table does not list. Values are rejected
outright if they contain `\n`, `\r` or NUL — those would end the command and
start another one — and the rejected value never appears in the exception,
because it may be a password.

## Nothing in the wpa adapters logs

PSKs and EAP passwords pass through `set_network`. A debug `puts` of the
command or the reply writes a credential to `logs/airlock.log`. If a trace is
ever needed, log the *variable name*, never the value.

## The event stream is chatty; drain is cheap and typed events are rare

One `SCAN` produced 33 event lines on this machine: 32 `CTRL-EVENT-BSS-ADDED`
(one per beacon) and a single `CTRL-EVENT-SCAN-RESULTS`. `WpaEvents#drain` is
non-blocking and returns everything queued; `Events.parse` types only what
airlock acts on, so consumers must expect a flood of `:unknown` and ignore it
rather than treating each line as a UI update.

## Adapters return raw strings

`WpaControl#scan_results` hands back the reply verbatim — not stripped, not
parsed, `"3\n"` and `"FAIL\n"` included. Parsing lives in the domain, which
is where it can be tested without a socket. `WpaEvents#drain` likewise yields
raw lines; it only splits datagrams on newlines and drops empties, which is
framing, not interpretation.

## Testing sockets: a scripted server, not a mock

`test/support/fake_wpa_supplicant.rb` binds a real dgram socket in a
`Dir.mktmpdir`, answers from a reply table on a background thread, and can
`push_event` to every ATTACHed client. Mocking `Socket` would prove nothing
about the part that is actually subtle (reply-to-sender addressing). Two
timing facts make its tests deterministic without sleeps:

- A UNIX datagram `send` lands in the peer's receive queue before it returns,
  so anything pushed is immediately readable — no wait needed after
  `push_event`.
- What *is* asynchronous is the server thread recording a received command.
  Wait for that with `wait_for_command`, which blocks on a condition
  variable the server signals on each received command (up to a deadline), so
  it returns the moment the command lands; nothing polls or sleeps.

A live smoke test (`wpa_live_smoke_test.rb`) sends one `PING` to the real
daemon and skips when no writable socket exists.

## Shelling out: an argument array, no shell, stderr to /dev/null

`Network::Links.capture` runs `IO.popen(['ip', '-j', ...], err: File::NULL)`
rather than a backtick string. The array form never reaches a shell, so
nothing needs quoting and no `2>/dev/null` suffix is required; `err:` handles
the stream that would otherwise land in `logs/airlock.log`. A missing binary
raises `Errno::ENOENT` from `popen` (with a shell it would silently exit 127),
and the rescue turns that — plus any nonzero exit — into `''`, which the
parsers already treat as "no data". An absent iproute2 is an empty panel, not
an exception the UI has to catch.

## Minitest 6 has no `Mock` and no `stub`

`require 'minitest/mock'` fails: minitest 6 dropped both. Fake collaborators
by hand instead. For a module-function adapter that would otherwise be
un-fakeable, take the boundary as an injected callable with a real default:

```ruby
def all(run: method(:capture))
  LinkParser.parse(run.call(*ADDR_COMMAND), run.call(*ROUTE_COMMAND))
end
```

Callers get `Links.all`; the test passes `run:` and scripts the output. Inject
the *process/socket boundary only* — anything above it is domain code that
should be exercised for real.

## Adapter tests prove the boundary, not the parsing

`links_test.rb` asserts which commands run, that both outputs reach the
parser, and how failure degrades — the JSON→struct work is already exhaustive
in `link_parser_test.rb`. Alongside it, `links_live_smoke_test.rb` runs the
real `ip` and compares against `/sys/class/net`, so a distro that changes the
JSON shape fails loudly instead of quietly returning an empty list. Every
live test skips when its dependency is missing.
