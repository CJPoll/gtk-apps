# frozen_string_literal: true

# Lesson generator CLI (run through bin/typing-tutor-lessons). Framework
# bucket: parses argv, wires the adapters into Managers::LessonBuilder, and
# turns errors into an exit code. No GTK.

require 'optparse'
require 'zeitwerk'

module TypingTutor; end

APP_ROOT = File.expand_path('..', __dir__)

loader = Zeitwerk::Loader.new
loader.inflector.inflect('ui' => 'UI')
loader.push_dir(APP_ROOT, namespace: TypingTutor)
loader.ignore(__dir__, File.join(APP_ROOT, 'main.rb'))
loader.setup

USAGE = <<~TEXT
  Usage: bin/typing-tutor-lessons [--layout ID] [--check]

  Generates apps/typing-tutor/lessons/<ID>/*.yaml from
  apps/typing-tutor/layouts/<ID>.yaml, apps/typing-tutor/data/lesson-plan.yaml
  and apps/typing-tutor/data/corpus/. Replaces every *.yaml in that directory.

    --layout ID   layout file to generate for (default: 02-alternation)
    --check       write nothing; exit 1 if the committed lessons differ from
                  a fresh generation (stale after a plan/layout/corpus edit)
    -h, --help    print this help and exit

  Exit: 0 ok, 1 --check found stale lessons, 2 invalid input (the message
  names the file and field).
TEXT

options = { layout: '02-alternation', check: false }
begin
  OptionParser.new do |o|
    o.on('--layout ID') { |v| options[:layout] = v }
    o.on('--check') { options[:check] = true }
    o.on('-h', '--help') do
      puts USAGE
      exit 0
    end
  end.parse!(ARGV)
rescue OptionParser::ParseError => e
  warn "#{e.message}\n\n#{USAGE}"
  exit 2
end

layout_path = File.join(APP_ROOT, 'layouts', "#{options[:layout]}.yaml")
plan_path = File.join(APP_ROOT, 'data', 'lesson-plan.yaml')
lesson_root = File.join(APP_ROOT, 'lessons')
corpus = TypingTutor::Adapters::CorpusFiles.new(File.join(APP_ROOT, 'data', 'corpus'))

begin
  if options[:check]
    # Generate in memory and compare with the committed files; write nothing.
    yaml = TypingTutor::Adapters::YamlFiles
    layout = TypingTutor::Domain::Layout.build(yaml.read(layout_path))
    result = TypingTutor::Domain::LessonGenerator.generate(layout: layout, corpus: corpus.load,
                                                           plan: yaml.read(plan_path))
    committed = TypingTutor::Adapters::LessonFiles.new(lesson_root).read_all(layout.id)
    if committed == result.lessons
      puts "lessons/#{layout.id}: #{committed.size} lessons, up to date"
      exit 0
    end
    warn "lessons/#{layout.id} is stale: run bin/typing-tutor-lessons --layout #{layout.id} and commit the result"
    exit 1
  end

  builder = TypingTutor::Managers::LessonBuilder.new(
    yaml: TypingTutor::Adapters::YamlFiles, corpus_files: corpus,
    lesson_files: TypingTutor::Adapters::LessonFiles.new(lesson_root)
  )
  outcome = builder.build(layout_path: layout_path, plan_path: plan_path)
  outcome.report.each { |line| puts line }
  puts "wrote #{outcome.paths.size} lessons to #{File.join(lesson_root, options[:layout])}"
rescue TypingTutor::Domain::Layout::Invalid, TypingTutor::Domain::Corpus::Invalid,
       TypingTutor::Domain::LessonGenerator::Error, TypingTutor::Adapters::YamlFiles::Error => e
  warn "error: #{e.message}"
  warn 'Fix: correct the named file and field, then re-run bin/typing-tutor-lessons.'
  exit 2
end
