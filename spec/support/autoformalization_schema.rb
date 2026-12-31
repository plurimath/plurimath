# frozen_string_literal: true

# A small JSON Schema (draft 2020-12) checker for the keywords used by
# docs/autoformalization.schema.json and docs/autoformalization-tools.json:
# $ref (same document), oneOf, const, enum, type (including type arrays
# such as ["string", "null"]), properties, required, additionalProperties,
# items, minimum and minLength. It exists so the contract specs can check
# real requests and responses against the published schema without adding
# a dependency.
module AutoformalizationSchema
  class ValidationError < StandardError; end

  BOOLEAN_VALUES = [true, false].freeze

  module_function

  def validate!(schema, value, root = schema)
    validate(schema, value, root, "$")
  end

  def validate(schema, value, root, path)
    return if schema == true
    raise ValidationError, "#{path}: schema is false" if schema == false

    if schema.key?("$ref")
      return validate(resolve_ref(schema["$ref"], root), value, root, path)
    end

    check_type(schema, value, path)
    check_const(schema, value, path)
    check_enum(schema, value, path)
    check_minimum(schema, value, path)
    check_min_length(schema, value, path)
    check_one_of(schema, value, root, path)
    check_object(schema, value, root, path) if value.is_a?(Hash)
    check_array(schema, value, root, path) if value.is_a?(Array)
  end

  def resolve_ref(ref, root)
    unless ref.start_with?("#/$defs/")
      raise ValidationError, "unsupported $ref #{ref.inspect}"
    end

    root.fetch("$defs").fetch(ref.delete_prefix("#/$defs/")) do
      raise ValidationError, "unresolved $ref #{ref.inspect}"
    end
  end

  def check_type(schema, value, path)
    return unless schema.key?("type")

    types = Array(schema["type"])
    return if types.any? { |type| type_match?(type, value) }

    raise ValidationError,
          "#{path}: expected #{types.join(' or ')}, got #{value.inspect}"
  end

  def type_match?(type, value)
    case type
    when "object" then value.is_a?(Hash)
    when "array" then value.is_a?(Array)
    when "string" then value.is_a?(String)
    when "integer" then value.is_a?(Integer)
    when "boolean" then BOOLEAN_VALUES.include?(value)
    when "null" then value.nil?
    when "number" then value.is_a?(Numeric)
    else raise ValidationError, "unsupported type #{type.inspect}"
    end
  end

  def check_const(schema, value, path)
    return unless schema.key?("const")
    return if value == schema["const"]

    raise ValidationError,
          "#{path}: expected #{schema['const'].inspect}, got #{value.inspect}"
  end

  def check_enum(schema, value, path)
    return unless schema.key?("enum")
    return if schema["enum"].any?(value)

    raise ValidationError, "#{path}: #{value.inspect} is not in the enum"
  end

  def check_minimum(schema, value, path)
    return unless schema.key?("minimum") && value.is_a?(Numeric)
    return if value >= schema["minimum"]

    raise ValidationError,
          "#{path}: #{value} is below minimum #{schema['minimum']}"
  end

  def check_min_length(schema, value, path)
    return unless schema.key?("minLength") && value.is_a?(String)
    return if value.length >= schema["minLength"]

    raise ValidationError, "#{path}: shorter than #{schema['minLength']}"
  end

  def check_one_of(schema, value, root, path)
    return unless schema.key?("oneOf")

    matches = schema["oneOf"].count do |candidate|
      validate(candidate, value, root, path)
      true
    rescue ValidationError
      false
    end
    return if matches == 1

    raise ValidationError,
          "#{path}: expected exactly one oneOf branch, matched #{matches}"
  end

  def check_object(schema, value, root, path)
    (schema["required"] || []).each do |key|
      raise ValidationError, "#{path}: missing required #{key.inspect}" unless value.key?(key)
    end

    properties = schema["properties"] || {}
    value.each do |key, child|
      if properties.key?(key)
        validate(properties[key], child, root, "#{path}.#{key}")
      elsif schema["additionalProperties"] == false
        raise ValidationError, "#{path}: unexpected property #{key.inspect}"
      elsif schema["additionalProperties"].is_a?(Hash)
        validate(schema["additionalProperties"], child, root, "#{path}.#{key}")
      end
    end
  end

  def check_array(schema, value, root, path)
    return unless schema["items"]

    value.each_with_index do |child, index|
      validate(schema["items"], child, root, "#{path}[#{index}]")
    end
  end
end
