# frozen_string_literal: true

# Boot for the typing tutor (run through bin/typing-tutor). Flags are parsed
# here, before GTK: GApplication with FLAGS_NONE would reject --layout as an
# unknown option, so it never sees ARGV.

require 'optparse'

APP_DIR = __dir__

USAGE = <<~TEXT
  Usage: bin/typing-tutor [--layout ID] [--keymap ID] [--input physical|keysym]

  A GTK typing tutor for a 3x5 split keyboard layout. Lessons are YAML in
  apps/typing-tutor/lessons/<layout>/ (regenerate with bin/typing-tutor-lessons).
  Progress is saved to ${XDG_STATE_HOME:-~/.local/state}/typing-tutor/progress.json.
  Text size: Ctrl+= larger, Ctrl+- smaller, Ctrl+0 reset (or the A-/A+ buttons); saved in settings.json there.

    --layout ID     layout file apps/typing-tutor/layouts/<ID>.yaml (default: 02-alternation)
    --keymap ID     physical keymap apps/typing-tutor/keymaps/<ID>.yaml (default: qwerty-positions)
    --input MODE    physical (default): the key's position picks the layout's letter,
                    whatever the OS layout is. keysym: trust the letter the OS sends
                    (once the layout is flashed to the keyboard).
    -h, --help      print this help and exit
TEXT

options = { layout: '02-alternation', keymap: 'qwerty-positions', input: :physical }
begin
  OptionParser.new do |o|
    o.on('--layout ID') { |v| options[:layout] = v }
    o.on('--keymap ID') { |v| options[:keymap] = v }
    o.on('--input MODE', %w[physical keysym]) { |v| options[:input] = v.to_sym }
    o.on('-h', '--help') do
      puts USAGE
      exit 0
    end
  end.parse!(ARGV)
rescue OptionParser::ParseError => e
  warn "#{e.message}\n\n#{USAGE}"
  exit 2
end

require 'gtk4'
require 'zeitwerk'

module TypingTutor; end

loader = Zeitwerk::Loader.new
loader.inflector.inflect('ui' => 'UI')
loader.push_dir(File.expand_path('../../lib', APP_DIR))
loader.push_dir(APP_DIR, namespace: TypingTutor)
loader.ignore(__FILE__, File.join(APP_DIR, 'tools'))
loader.setup

# An ordinary window: no layer-shell.
TypingTutor::Application.new(options).run([$PROGRAM_NAME])
