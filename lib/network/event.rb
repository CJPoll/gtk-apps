# frozen_string_literal: true

module Network
  # An unsolicited control-socket event, parsed into a type and the fields
  # that type carries.
  Event = Struct.new(:type, :payload, keyword_init: true) do
    # Struct readers are defined on the class itself, so an override reads
    # the member through #[] rather than super.
    def payload
      self[:payload] || {}
    end
  end
end
