# frozen_string_literal: true

module Datadog
  class Statsd
    module Serialization
      class EventSerializer
        EVENT_BASIC_OPTIONS = {
          date_happened:    'd:',
          hostname:         'h:',
          aggregation_key:  'k:',
          priority:         'p:',
          source_type_name: 's:',
          alert_type:       't:',
        }.freeze

        def initialize(container_id, external_data, global_tags: [])
          @tag_serializer = TagSerializer.new(global_tags)
          @field_serializer = FieldSerializer.new(container_id, external_data)
        end

        def format(title, text, options = EMPTY_OPTIONS)
          title = escape(title)
          text = escape(text)

          String.new.tap do |event|
            event << '_e{'
            event << title.bytesize.to_s
            event << ','
            event << text.bytesize.to_s
            event << '}:'
            event << title
            event << '|'
            event << text

            # we are serializing the generic service check options
            # before serializing specialized options that need edge-cases
            EVENT_BASIC_OPTIONS.each do |option_key, shortcut|
              if value = options[option_key]
                event << '|'
                event << shortcut
                event << value.to_s.delete('|')
              end
            end

            # also returns the global tags from serializer
            if tags = tag_serializer.format(options[:tags])
              event << '|#'
              event << tags
            end

            if fields = field_serializer.format(options[:cardinality])
              event << fields
            end

            if event.bytesize > MAX_EVENT_SIZE
              if options[:truncate_if_too_long]
                # The header holds the text size and the Agent rejects an event
                # that is shorter, so shorten the text and serialize again.
                text_size = text.bytesize - (event.bytesize - MAX_EVENT_SIZE)
                if text_size > 0
                  return format(title, text.byteslice(0, text_size).scrub(''), options)
                end

                event.replace(event.byteslice(0, MAX_EVENT_SIZE).scrub(''))
              else
                raise "Event #{title} payload is too big (more that 8KB), event discarded"
              end
            end
          end
        end

        protected
        attr_reader :tag_serializer
        attr_reader :field_serializer

        def escape(text)
          text.delete('|').tap do |t|
            t.gsub!("\n", '\n')
          end
        end
      end
    end
  end
end
