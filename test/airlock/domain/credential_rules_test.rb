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

  def test_an_enterprise_password_has_no_length_floor
    assert complete?(eap: true, password: 'x', identity: 'a')
  end
end
