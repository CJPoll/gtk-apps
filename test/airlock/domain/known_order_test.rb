# frozen_string_literal: true

require 'test_helper'

# The list surgery behind the known-networks up/down buttons. Priorities
# themselves are wpa_supplicant's business; this decides what the new order
# is before the manager renumbers anything.
class KnownOrderTest < Minitest::Test
  def move(ids, id, direction)
    Airlock::Domain::KnownOrder.move(ids, id, direction)
  end

  def test_moves_an_id_one_place_toward_the_front
    assert_equal [1, 3, 2, 4], move([1, 2, 3, 4], 3, :up)
  end

  def test_moves_an_id_one_place_toward_the_back
    assert_equal [1, 3, 2, 4], move([1, 2, 3, 4], 2, :down)
  end

  def test_moving_the_first_id_up_changes_nothing
    assert_equal [1, 2, 3], move([1, 2, 3], 1, :up)
  end

  def test_moving_the_last_id_down_changes_nothing
    assert_equal [1, 2, 3], move([1, 2, 3], 3, :down)
  end

  def test_an_id_that_is_not_in_the_list_changes_nothing
    assert_equal [1, 2, 3], move([1, 2, 3], 9, :up)
  end

  def test_an_unknown_direction_changes_nothing
    assert_equal [1, 2, 3], move([1, 2, 3], 2, :sideways)
  end

  def test_a_single_entry_cannot_move
    assert_equal [7], move([7], 7, :up)
    assert_equal [7], move([7], 7, :down)
  end

  def test_an_empty_list_stays_empty
    assert_equal [], move([], 1, :up)
  end

  def test_the_original_list_is_left_alone
    ids = [1, 2, 3]
    move(ids, 2, :up)

    assert_equal [1, 2, 3], ids
  end

  def test_the_result_is_a_permutation_of_the_input
    assert_equal [1, 2, 3, 4].sort, move([1, 2, 3, 4], 4, :up).sort
  end
end
