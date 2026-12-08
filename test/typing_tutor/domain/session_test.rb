# frozen_string_literal: true

require 'test_helper'

class TypingTutorSessionTest < Minitest::Test
  Session = TypingTutor::Domain::Session

  def type_all(session, text, from: 0.0, step: 1.0)
    text.each_char.with_index { |c, i| session.type(c, at: from + (i * step)) }
  end

  def position(session) = [session.word_index, session.char_index]

  def test_starts_ready_at_the_first_char
    s = Session.new(%w[sit tin])

    assert_equal :ready, s.state
    assert_equal [0, 0], position(s)
    assert_equal 'sit tin', s.target
  end

  def test_first_keystroke_starts_the_clock
    s = Session.new(%w[sit tin])

    assert_equal :correct, s.type('s', at: 10.0)
    assert_equal :running, s.state
    assert_in_delta 10.0, s.started_at
  end

  def test_a_correct_char_advances
    s = Session.new(%w[sit tin])
    s.type('s', at: 1.0)
    s.type('i', at: 2.0)

    assert_equal [0, 2], position(s)
  end

  def test_a_wrong_char_is_an_error_and_does_not_advance
    s = Session.new(%w[sit tin])
    s.type('s', at: 1.0)

    assert_equal :error, s.type('x', at: 2.0)
    assert_equal [0, 1], position(s)
    assert_equal 1, s.errors
    assert_includes s.errored, [0, 1]
    assert_equal 1, s.missed['i']
  end

  def test_a_wrong_first_key_still_starts_the_clock
    s = Session.new(%w[sit])

    assert_equal :error, s.type('x', at: 5.0)
    assert_equal :running, s.state
    assert_in_delta 5.0, s.started_at
  end

  def test_space_ends_a_word
    s = Session.new(%w[sit tin])
    type_all(s, 'sit ')

    assert_equal [1, 0], position(s)
  end

  def test_a_letter_where_space_is_expected_errors_on_the_space
    s = Session.new(%w[sit tin])
    type_all(s, 'sit')

    assert_equal [0, 3], position(s)
    assert_equal :error, s.type('t', at: 9.0)
    assert_includes s.errored, [0, 3]
    assert_equal 1, s.missed[' ']
  end

  def test_a_spare_key_is_always_an_error
    s = Session.new(%w[sit])

    assert_equal :error, s.type(nil, at: 1.0)
    assert_equal 1, s.keystrokes
  end

  def test_the_last_char_finishes
    s = Session.new(%w[sit tin])
    type_all(s, 'sit tin', from: 0.0, step: 1.0)

    assert_equal :finished, s.state
    assert_in_delta 6.0, s.finished_at
  end

  def test_input_after_finish_is_ignored
    s = Session.new(%w[sit])
    type_all(s, 'sit')

    assert_equal :ignored, s.type('s', at: 99.0)
    assert_equal 3, s.keystrokes
    assert_equal 0, s.errors
  end

  def test_repeated_errors_at_one_position_count_each_try
    s = Session.new(%w[sit])
    s.type('s', at: 1.0)
    3.times { |i| s.type('x', at: 2.0 + i) }

    assert_equal 3, s.errors
    assert_equal [[0, 1]], s.errored.to_a
    assert_equal 3, s.missed['i']
  end

  def test_a_single_item_run_has_no_trailing_space
    s = Session.new(%w[sit])
    type_all(s, 'sit')

    assert_equal 'sit', s.target
    assert_equal :finished, s.state
  end

  def test_rejects_an_empty_list_or_a_non_letter_item
    assert_raises(ArgumentError) { Session.new([]) }
    assert_raises(ArgumentError) { Session.new(['Sit']) }
  end

  def test_typed_chars_counts_correct_characters
    s = Session.new(%w[sit tin])
    type_all(s, 'si')
    s.type('x', at: 5.0)

    assert_equal 2, s.typed_chars
  end
end
