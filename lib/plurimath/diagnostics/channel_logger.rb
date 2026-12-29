# frozen_string_literal: true

require "time"

module Plurimath
  module Diagnostics
    # A per-Ractor channel logger materialised from the frozen plurimath
    # profile. It accepts only declared channels, filters events below the
    # channel's declared minimum level, and hands validated Precono::LogEvent
    # values to the configured handler. With the default NullHandler no event
    # is constructed at all.
    class ChannelLogger
      LEVELS = Precono::LEVELS

      attr_reader :handler

      def initialize(profile:, handler: NullHandler.instance)
        @channels = profile["channels"]
          .to_h { |channel| [channel["name"], channel] }
          .freeze
        @handler = handler
        freeze
      end

      def channel_names
        @channels.keys
      end

      def declared?(name)
        @channels.key?(name)
      end

      # @param channel [String] a declared channel name
      # @param level [String] one of Precono::LEVELS
      # @param message [String, nil]
      # @param attributes [Hash, nil]
      # @param correlation_id [String, nil]
      # @return [Precono::LogEvent, nil] the event, or nil when filtered
      def log(channel, level: "info", message: nil, attributes: nil,
              correlation_id: nil)
        definition = definition_for(channel)

        rank = LEVELS.index(level)
        raise ArgumentError, "unknown level: #{level.inspect}" if rank.nil?
        return nil if rank < LEVELS.index(definition["level"])
        return nil if @handler.equal?(NullHandler.instance)

        emit(channel, level, message, attributes, correlation_id)
      end

      private

      def definition_for(channel)
        @channels.fetch(channel) do
          raise ArgumentError, "undeclared channel: #{channel.inspect}"
        end
      end

      def emit(channel, level, message, attributes, correlation_id)
        event = Precono::LogEvent.new(
          timestamp: Time.now.utc.iso8601,
          channel: channel,
          level: level,
          message: message,
          attributes: attributes,
          correlation_id: correlation_id,
        )
        @handler.emit_log_event(event)
        event
      end
    end
  end
end
