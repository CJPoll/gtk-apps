# frozen_string_literal: true

module TypingTutor
  class Application < GtkKit::Application
    # options: { layout:, keymap:, input: } from main.rb's OptionParser.
    def initialize(options)
      super('com.example.TypingTutor')
      @options = options
      @window = nil
    end

    private

    def stylesheet_paths
      super + [File.join(__dir__, 'assets', 'typing-tutor.css')]
    end

    # Re-activation (a second launch forwarded to this instance) presents
    # the existing window rather than stacking a new one.
    def on_activate
      @window = Window.new(application: self, options: @options) if @window.nil? || @window.destroyed?
      @window.present
    end

    def on_shutdown
      @window&.destroy
    end
  end
end
