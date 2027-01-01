# frozen_string_literal: true

module Plurimath
  module Errors
    autoload :Evaluation, "#{__dir__}/errors/evaluation"
    autoload :AccessibilityEngineFailed, "#{__dir__}/errors/accessibility_engine_failed"
    autoload :AccessibilityEngineUnavailable, "#{__dir__}/errors/accessibility_engine_unavailable"
    autoload :UnsupportedAccessibilityEngine, "#{__dir__}/errors/unsupported_accessibility_engine"
    autoload :UnsupportedAccessibilityOption, "#{__dir__}/errors/unsupported_accessibility_option"
    autoload :UnsupportedSemanticTreeError, "#{__dir__}/errors/unsupported_semantic_tree_error"
    autoload :InvalidNumber, "#{__dir__}/errors/invalid_number"
    autoload :RenderingFailed, "#{__dir__}/errors/rendering_failed"
    autoload :RenderingUnavailable, "#{__dir__}/errors/rendering_unavailable"
    autoload :InvalidUncertainty, "#{__dir__}/errors/invalid_uncertainty"
    autoload :UnsupportedBase, "#{__dir__}/errors/unsupported_base"
    autoload :UnsupportedLocale, "#{__dir__}/errors/unsupported_locale"
    autoload :UnsupportedSerialization, "#{__dir__}/errors/unsupported_serialization"
    autoload :UnsupportedRenderFormat, "#{__dir__}/errors/unsupported_render_format"
    autoload :UnsupportedRenderEngine, "#{__dir__}/errors/unsupported_render_engine"
  end
end
