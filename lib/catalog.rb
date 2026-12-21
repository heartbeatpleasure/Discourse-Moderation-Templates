# frozen_string_literal: true

module ::ModerationTemplates
  module Catalog
    class Invalid < StandardError
    end

    class Conflict < StandardError
    end

    KEY = "catalog_v1"
    TEXT = { "name" => 80, "reason" => 300, "message" => 4000, "note" => 1000 }.freeze
    FLAGS = %w[active suspend silence editable].freeze
    FIELDS = (TEXT.keys + FLAGS + %w[unit amount]).sort.freeze
    DEFAULT = {
      "name" => "Duplicate accounts",
      "active" => true,
      "suspend" => true,
      "silence" => false,
      "editable" => true,
      "reason" => "Duplicate account in violation of our Community Guidelines.",
      "message" => "We have suspended this account because we identified it as a duplicate. As previously communicated, our Community Guidelines allow only one account per person.",
      "note" => "Verify ownership and the previous notice. Check the target account, duration, evidence and appeal instructions. A shared IP alone does not establish ownership.",
      "unit" => "days",
      "amount" => 0,
    }.freeze

    def self.read
      PluginStore.get(PLUGIN_NAME, KEY) || { "revision" => 0, "items" => [DEFAULT] }
    end

    def self.validate!(rows)
      raise Invalid, "Use a list of up to 100 templates." unless rows.is_a?(Array) && rows.size <= 100
      seen = {}
      rows.each_with_index do |row, i|
        label = "Template #{i + 1}"
        raise Invalid, "#{label}: unexpected fields." unless row.is_a?(Hash) && row.keys.sort == FIELDS
        TEXT.each do |key, limit|
          value = row[key]
          unless value.is_a?(String) && value.size <= limit && !value.include?("\0")
            raise Invalid, "#{label}: check #{key} (maximum #{limit} characters)."
          end
        end
        %w[name reason].each do |key|
          value = row[key].strip
          raise Invalid, "#{label}: enter a single-line #{key}." if value.empty? || value.match?(/[[:cntrl:]]/)
          row[key] = value
        end
        name = row["name"].downcase
        raise Invalid, "#{label}: duplicate name." if seen[name]
        seen[name] = true
        unless FLAGS.all? { |key| [true, false].include?(row[key]) } && (row["suspend"] || row["silence"])
          raise Invalid, "#{label}: select at least one action and check the options."
        end
        limit = { "days" => 3650, "months" => 120, "hours" => 87_600, "years" => 10, "forever" => 0 }[row["unit"]]
        unless limit && row["amount"].is_a?(Integer) && row["amount"].between?(0, limit)
          raise Invalid, "#{label}: use a whole duration from zero to ten years."
        end
      end
      rows
    end

    def self.save(data)
      raise Invalid, "Invalid catalog." unless data.is_a?(Hash)
      rows = validate!(data["items"])
      DistributedMutex.synchronize("moderation-templates-#{RailsMultisite::ConnectionManagement.current_db}") do
        current = read
        raise Conflict unless data["revision"].eql?(current["revision"])
        result = { "revision" => current["revision"] + 1, "items" => rows }
        PluginStore.set(PLUGIN_NAME, KEY, result)
        result
      end
    end
  end
end
