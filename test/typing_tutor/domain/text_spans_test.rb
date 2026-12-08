# frozen_string_literal: true

require 'test_helper'

class TypingTutorTextSpansTest < Minitest::Test
  Session = TypingTutor::Domain::Session
  TextSpans = TypingTutor::Domain::TextSpans

  SIX = %w[sit tin ant one ear art].freeze

  def type_all(session, text)
    text.each_char { |c| session.type(c, at: 1.0) }
  end

  def roles(spans) = spans.map(&:role)

  def test_roles_at_the_start
    spans = TextSpans.window(Session.new(SIX))

    assert_equal %i[current next next upcoming upcoming upcoming], roles(spans)
    assert_equal SIX, spans.map(&:text)
  end

  def test_roles_mid_run
    s = Session.new(SIX)
    type_all(s, 'sit tin ')

    assert_equal %i[done done current next next upcoming], roles(TextSpans.window(s))
  end

  def test_fewer_than_two_items_left
    s = Session.new(SIX)
    type_all(s, 'sit tin ant one ear ')

    assert_equal %i[done done done done done current], roles(TextSpans.window(s))
  end

  def test_cursor_only_on_the_current_item
    s = Session.new(SIX)
    type_all(s, 'sit ti')

    spans = TextSpans.window(s)
    assert_equal 2, spans[1].cursor
    assert_equal [nil], (spans - [spans[1]]).map(&:cursor).uniq
  end

  def test_errored_chars_stay_on_done_items
    s = Session.new(SIX)
    s.type('s', at: 1.0)
    s.type('x', at: 1.0)
    type_all(s, 'it tin ')

    assert_equal [1], TextSpans.window(s)[0].errored
    assert_equal [], TextSpans.window(s)[1].errored
  end

  def test_an_errored_space_is_index_text_length
    s = Session.new(SIX)
    type_all(s, 'sit')
    s.type('x', at: 1.0)

    assert_equal [3], TextSpans.window(s)[0].errored
  end

  def test_finished_session_is_all_done
    s = Session.new(%w[sit tin])
    type_all(s, 'sit tin')

    assert_equal %i[done done], roles(TextSpans.window(s))
  end

  def test_window_limits_the_spans
    items = Array.new(100) { |i| i.even? ? 'sit' : 'tin' }
    s = Session.new(items)
    type_all(s, items.first(50).map { |i| "#{i} " }.join)

    spans = TextSpans.window(s, before: 8, after: 40)

    assert_equal 49, spans.size
    assert_equal :done, spans.first.role
    assert_equal :current, spans[8].role
    assert_equal :upcoming, spans.last.role
  end
end
