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
