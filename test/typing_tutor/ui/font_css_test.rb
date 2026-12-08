# frozen_string_literal: true

require 'test_helper'

# Pure CSS generation: no GTK, no display.
class TypingTutorFontCssTest < Minitest::Test
  FontScale = TypingTutor::Domain::FontScale
  FontCss = TypingTutor::UI::FontCss
  ROOT = File.expand_path('../../..', __dir__)

  def css(percent) = FontCss.build(FontScale.new(percent))

  def test_default_sizes_equal_the_stylesheet_bases
    assert_includes css(100), '.tt-text-pane label { font-size: 28px; }'
    assert_includes css(100), '.tt-keycap label { font-size: 22px; }'
    assert_includes css(100), '.tt-keycap { min-width: 58px; min-height: 58px; }'
  end

  def test_every_surface_scales_together
    out = css(150)
    assert_includes out, '.tt-text-pane label { font-size: 42px; }'
    assert_includes out, '.tt-stats label { font-size: 24px; }'
    assert_includes out, '.tt-keycap label { font-size: 33px; }'
    assert_includes out, '.tt-result-verdict { font-size: 39px; }'
    assert_includes out, '.tt-keycap { min-width: 87px; min-height: 87px; }'
    assert_includes out, '.tt-root, .tt-root * { font-size: 21px; }'
  end

  def test_the_bases_match_the_static_stylesheet
    sheet = File.read(File.join(ROOT, 'apps', 'typing-tutor', 'assets', 'typing-tutor.css'))
    FontCss::FONT_BASES.reject { |selector, _| selector.empty? }.each do |selector, base|
      block = sheet[/#{Regexp.escape(selector)}\s*\{[^}]*\}/m]
      refute_nil block, "#{selector} is not in typing-tutor.css"
      assert_includes block, "font-size: #{base}px", "#{selector} base differs from typing-tutor.css"
    end
  end
end
