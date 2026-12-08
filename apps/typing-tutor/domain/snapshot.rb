# frozen_string_literal: true

module TypingTutor
  module Domain
    # Everything the window renders, as one value the Tutor manager returns.
    #   screen    :lessons, :drill or :error
    #   lessons   Array<Progress::LessonStatus> (the picker)
    #   lesson    the chosen Lesson, or nil
    #   spans     Array<TextSpans::WordSpan> (drill)
    #   keyboard  KeyboardView.build output
    #   stats     Scoring::Live (drill)
    #   result    Scoring::Result once the run finished, else nil
    #   message   an error or notice line to show, or nil
#   font_scale FontScale: the text size to render at
    Snapshot = Struct.new(:screen, :lessons, :lesson, :spans, :keyboard, :stats, :result, :message,
                          :font_scale, keyword_init: true)
  end
end
