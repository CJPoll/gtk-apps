# frozen_string_literal: true

require 'test_helper'

# What the connect dialog accepts before it will submit. Both the Connect
# button and the Enter key route through this, so Enter cannot send a
# credential the button refuses.
class CredentialRulesTest < Minitest::Test
  def complete?(**arguments)
    Airlock::Domain::CredentialRules.complete?(**arguments)
  end

  def test_a_psk_of_eight_characters_is_complete
    assert complete?(eap: false, password: '12345678')
  end

  def test_a_short_psk_is_not_complete
    refute complete?(eap: false, password: '123')
  end

  def test_an_empty_password_is_not_complete
    refute complete?(eap: false, password: '')
    refute complete?(eap: true, password: '', identity: 'cjpoll')
  end

  def test_an_enterprise_login_needs_an_identity_and_any_password
    assert complete?(eap: true, password: 'x', identity: 'cjpoll')
    refute complete?(eap: true, password: 'x', identity: '')
  end

  # The defect: Enter used to submit whatever was typed, ignoring the rule the
  # greyed-out Connect button enforces.
  def test_enter_does_not_submit_what_the_button_refuses
    refute Airlock::Domain::CredentialRules.enter_submits?(eap: false, password: '123')
    refute Airlock::Domain::CredentialRules.enter_submits?(eap: true, password: 'x', identity: '')
  end

  def test_enter_submits_what_the_button_accepts
    assert Airlock::Domain::CredentialRules.enter_submits?(eap: false, password: '12345678')
    assert Airlock::Domain::CredentialRules.enter_submits?(eap: true, password: 'x', identity: 'a')
  end

  def test_on_enter_runs_the_block_only_when_complete
    calls = 0
    Airlock::Domain::CredentialRules.on_enter(eap: false, password: '123') { calls += 1 }
    assert_equal 0, calls

    Airlock::Domain::CredentialRules.on_enter(eap: false, password: '12345678') { calls += 1 }
    assert_equal 1, calls
  end

  def test_an_enterprise_password_has_no_length_floor
    assert complete?(eap: true, password: 'x', identity: 'a')
  end
end
