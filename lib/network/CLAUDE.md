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
