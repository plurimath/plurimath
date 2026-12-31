# frozen_string_literal: true

require "plurimath/errors/evaluation"

module Plurimath
  module Math
    module Evaluation
      autoload :WichmannHill, "#{__dir__}/evaluation/wichmann_hill"
      autoload :DistributionSampler, "#{__dir__}/evaluation/distribution_sampler"
      autoload :CorrelatedNormalSampler, "#{__dir__}/evaluation/correlated_normal_sampler"
      autoload :SamplingPolynomial, "#{__dir__}/evaluation/compiled_polynomial"
      autoload :CompiledPolynomial, "#{__dir__}/evaluation/compiled_polynomial"
      autoload :SamplingFraction, "#{__dir__}/evaluation/compiled_rational"
      autoload :CompiledRational, "#{__dir__}/evaluation/compiled_rational"
      autoload :RationalSamplingCompiler, "#{__dir__}/evaluation/compiled_rational"
      autoload :SamplingCompiler, "#{__dir__}/evaluation/compiled_polynomial"
      autoload :MonteCarlo, "#{__dir__}/evaluation/monte_carlo"
      autoload :Statistics, "#{__dir__}/evaluation/statistics"
      autoload :Conformity, "#{__dir__}/evaluation/conformity"
      autoload :Covariance, "#{__dir__}/evaluation/covariance"
      autoload :ImplicitModel, "#{__dir__}/evaluation/implicit_model"
      autoload :Calibration, "#{__dir__}/evaluation/calibration"
      autoload :GroupedStatistics, "#{__dir__}/evaluation/grouped_statistics"
      autoload :Accuracy, "#{__dir__}/evaluation/accuracy"
      autoload :Evaluator, "#{__dir__}/evaluation/evaluator"
      autoload :ExpressionParser, "#{__dir__}/evaluation/expression_parser"
      autoload :Gum, "#{__dir__}/evaluation/gum"
      autoload :Iteration, "#{__dir__}/evaluation/iteration"
      autoload :Taylor, "#{__dir__}/evaluation/taylor"
      autoload :Differentiator, "#{__dir__}/evaluation/taylor"
      autoload :QuantityEvaluator, "#{__dir__}/evaluation/quantity_evaluator"
      autoload :Series, "#{__dir__}/evaluation/series"
      autoload :Constraint, "#{__dir__}/evaluation/constraint"
      autoload :Report, "#{__dir__}/evaluation/report"
      autoload :Result, "#{__dir__}/evaluation/result"
    end
  end
end
