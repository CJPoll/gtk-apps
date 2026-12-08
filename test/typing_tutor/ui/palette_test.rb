# frozen_string_literal: true

require 'test_helper'

# A data check: UI::Palette holds no GTK, so it loads without a display.
class TypingTutorPaletteTest < Minitest::Test
  Palette = TypingTutor::UI::Palette
  ROOT = File.expand_path('../../..', __dir__)

  def css
    [File.join(ROOT, 'assets', 'base.css'), File.join(ROOT, 'apps', 'typing-tutor', 'assets', 'typing-tutor.css')]
      .map { |p| File.read(p) }.join("\n").downcase
  end

  def test_every_colour_exists_in_the_theme_css
    text = css
    Palette.constants.each do |name|
      value = Palette.const_get(name)
      assert_includes text, value.downcase, "Palette::#{name} #{value} is not in base.css or typing-tutor.css"
    end
  end

  def test_the_requested_roles_map_to_the_theme_values
    assert_equal '#00f3ff', Palette::CURRENT
    assert_equal '#f1fa8c', Palette::NEXT
    assert_equal '#ff0066', Palette::ERROR
    assert_equal '#9b9dc7', Palette::UPCOMING
    assert_equal '#5a5b7d', Palette::DONE
  end
end
