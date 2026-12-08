# frozen_string_literal: true

require 'test_helper'

# The Enter-key wiring of the connect dialog, driven through a stand-in entry:
# the regression is a handler that submitted without asking the rule.
class EnterBindingTest < Minitest::Test
  # Records the block connected to a signal, the way Gtk::Entry would hold it.
  class FakeEntry
    attr_reader :signal, :handler

    def signal_connect(signal, &handler)
      @signal = signal
      @handler = handler
    end

    def press_enter
      handler.call
    end
  end

  def bound(typed)
    entry = FakeEntry.new
    submitted = []
    Airlock::Domain::EnterBinding.bind(entry, typed: -> { typed }) { submitted << :ok }
    [entry, submitted]
  end

  def test_it_listens_for_activate
    entry, = bound(eap: false, password: '12345678')

    assert_equal 'activate', entry.signal
  end

  def test_enter_on_a_short_passphrase_submits_nothing
    entry, submitted = bound(eap: false, password: '123')
    entry.press_enter

    assert_empty submitted
  end

  def test_enter_on_an_empty_identity_submits_nothing
    entry, submitted = bound(eap: true, password: 'x', identity: '')
    entry.press_enter

    assert_empty submitted
  end

  def test_enter_on_a_complete_login_submits
    entry, submitted = bound(eap: false, password: '12345678')
    entry.press_enter

    assert_equal [:ok], submitted
  end

  def test_the_rule_is_read_at_each_enter_not_at_bind_time
    typed = { eap: false, password: '123' }
    entry = FakeEntry.new
    submitted = []
    Airlock::Domain::EnterBinding.bind(entry, typed: -> { typed }) { submitted << :ok }

    entry.press_enter
    typed[:password] = '12345678'
    entry.press_enter

    assert_equal [:ok], submitted
  end
end
