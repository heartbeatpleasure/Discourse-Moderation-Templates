# frozen_string_literal: true

abort "Run this file directly in an isolated Ruby process" unless $PROGRAM_NAME == __FILE__
# Run in a separate Ruby process. No Rails database required.
require "json"
module ModerationTemplates
  PLUGIN_NAME = "Discourse-Moderation-Templates"
end
module PluginStore
  def self.get(*) = @stored
  def self.set(_, _, value) = @stored = JSON.parse(JSON.generate(value))
end
class PluginStoreRow
  def self.transaction(requires_new:)
    previous = PluginStore.get
    yield
  rescue StandardError
    PluginStore.set(nil, nil, previous)
    raise
  end
end
module DistributedMutex
  def self.synchronize(_) = yield
end
module RailsMultisite
  module ConnectionManagement
    def self.current_db = "test"
  end
end
require_relative "../lib/catalog"
C = ModerationTemplates::Catalog
def reject_change(error)
  yield
  raise "Unexpected acceptance"
rescue error
end
initial = C.read
row = initial.fetch("items").first
raise unless row["suspend"] && !row["silence"] && row["amount"].zero?
valid = C.save(JSON.parse(JSON.generate(initial))) { |result| raise unless result["revision"] == 1 }
raise unless valid["revision"] == 1
reject_change(C::Conflict) { C.save(JSON.parse(JSON.generate(initial))) }
[
  { "reason" => " " }, { "reason" => "a" * 301 }, { "reason" => "a\nb" },
  { "suspend" => false }, { "amount" => -1 }, { "amount" => 1.5 },
  { "amount" => 121, "unit" => "months" }, { "active" => "yes" },
  { "user_id" => 99 }, { "note" => [] }, { "unit" => "years", "amount" => 11 }, { "unit" => "forever", "amount" => 1 },
].each { |bad| reject_change(C::Invalid) { C.validate!([row.merge(bad)]) } }
reject_change(C::Invalid) { C.validate!([row.dup, row.merge("name" => row["name"].upcase)]) }
reject_change(C::Invalid) { C.validate!([row] * 101) }
C.validate!([row.merge("unit" => "years", "amount" => 10)])
C.validate!([row.merge("unit" => "forever", "amount" => 0)])
fresh = { "revision" => 1, "items" => [] }
reject_change(C::Invalid) { C.save(fresh.merge("other" => 1)) }
reject_change(C::Invalid) { C.save(fresh.merge("revision" => 1.0)) }
reject_change(C::Invalid) { C.validate!([row.merge("name" => "\u200B")]) }
reject_change(C::Invalid) { C.validate!([row.merge("message" => "x\u202Ey")]) }
reject_change(C::Invalid) { C.validate!([row.merge("note" => "x" * 1001)]) }
C.validate!([row.merge("message" => "Résumé\nمرحبا\t世界")])
reject_change(C::StorageError) { C.save(fresh) { raise C::StorageError } }
raise unless C.read == valid
C.save(fresh) { |result| raise unless result["items"].empty? }
raise unless C.read["items"].empty?
puts "Catalog checks passed"
