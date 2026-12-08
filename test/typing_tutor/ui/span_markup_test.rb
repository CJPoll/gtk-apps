# frozen_string_literal: true

require 'test_helper'

# Pure: WordSpans in, Pango markup out. No GTK loaded.
class TypingTutorSpanMarkupTest < Minitest::Test
  SpanMarkup = TypingTutor::UI::SpanMarkup
  WordSpan = TypingTutor::Domain::TextSpans::WordSpan

  def span(text, role, errored: [], cursor: nil)
    WordSpan.new(text: text, role: role, errored: errored, cursor: cursor)
  end

  def test_each_role_gets_its_colour
    markup = SpanMarkup.render([span('ant', :done), span('sit', :current, cursor: 0), span('tin', :next),
                                span('one', :upcoming)])

    assert_includes markup, '<span foreground="#5a5b7d">ant </span>'
    assert_includes markup, '<span foreground="#f1fa8c">tin </span>'
    assert_includes markup, '<span foreground="#9b9dc7">one</span>'
  end

  def test_current_item_bolds_typed_chars_and_underlines_the_cursor
    markup = SpanMarkup.render([span('sit', :current, cursor: 1), span('tin', :next)])

    assert markup.start_with?('<span foreground="#00f3ff" weight="bold">s</span>' \
                              '<span foreground="#00f3ff" underline="single">i</span>' \
                              '<span foreground="#00f3ff">t </span>'), markup
  end

  def test_errored_chars_are_red_in_any_role
    markup = SpanMarkup.render([span('sit', :done, errored: [1]), span('tin', :current, cursor: 0)])

    assert_includes markup, '<span foreground="#ff0066">i</span>'
  end

  def test_an_errored_space_is_a_red_dot
    markup = SpanMarkup.render([span('sit', :done, errored: [3]), span('tin', :current, cursor: 0)])

    assert_includes markup, '<span foreground="#ff0066">·</span>'
    refute_includes markup, 'sit '
  end

  def test_the_cursor_on_the_space_underlines_it
    markup = SpanMarkup.render([span('sit', :current, cursor: 3), span('tin', :next)])

    assert_includes markup, '<span foreground="#00f3ff" underline="single"> </span>'
  end

  def test_the_last_span_has_no_trailing_space
    assert_equal '<span foreground="#5a5b7d">sit</span>', SpanMarkup.render([span('sit', :done)])
  end

  def test_text_is_escaped
    assert_equal '&lt;a&amp;b&gt;', SpanMarkup.escape('<a&b>')
  end
end
