# frozen_string_literal: true

module TypingTutor
  module Domain
    # One keyboard event in plain terms. The Window builds it from the GTK
    # event, so nothing past the Window ever sees a GTK value.
    #   keycode: GDK hardware keycode (evdev + 8)
    #   char:    the letter the OS produced ("a".."z") or nil
    #   special: :space, :escape, :return or nil
    #   ctrl, alt: modifier held
    KeyEvent = Struct.new(:keycode, :char, :special, :ctrl, :alt, keyword_init: true)
  end
end
