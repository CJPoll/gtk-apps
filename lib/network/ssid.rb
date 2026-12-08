# frozen_string_literal: true

module Network
  # wpa_supplicant printf-encodes every SSID it prints — scan results, network
  # listings and event lines all arrive escaped, because an SSID is 32
  # arbitrary bytes and the control protocol is line- and tab-delimited text.
  # Decoding is the inverse of that encoding.
  module Ssid
    # `\xNN` names a raw byte; everything else is a single-character escape.
    ESCAPE = /\\(?:x(\h{2})|(.))/.freeze

    SINGLE_CHARACTER = {
      'n' => "\n",
      'r' => "\r",
      't' => "\t",
      'e' => "\e",
      '"' => '"',
      '\\' => '\\'
    }.freeze

    module_function

    # Works byte-wise, because consecutive `\xNN` escapes spell out one
    # multi-byte UTF-8 character. An SSID that is not valid UTF-8 after
    # decoding is scrubbed rather than raising: it is display text, and a
    # broken beacon must not take down the scan list.
    def decode(text)
      return '' if text.nil?

      decoded = text.to_s.b.gsub(ESCAPE) do
        hex = Regexp.last_match(1)
        next hex.to_i(16).chr if hex

        character = Regexp.last_match(2)
        SINGLE_CHARACTER.fetch(character) { "\\#{character}" }
      end

      decoded.force_encoding(Encoding::UTF_8)
      decoded.valid_encoding? ? decoded : decoded.scrub
    end
  end
end
