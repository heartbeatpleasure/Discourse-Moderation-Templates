# frozen_string_literal: true

RSpec.describe "Moderation templates" do
  fab!(:admin)
  fab!(:moderator)
  fab!(:user)
  let(:path) { "/moderation-templates/catalog.json" }
  let(:catalog) { ModerationTemplates::Catalog.read }
  before { SiteSetting.moderation_templates_enabled = true }

  it "refuses ordinary users and anonymous access" do
    get path
    expect(response.status).not_to eq(200)
    sign_in(user)
    get path
    expect(response.status).to eq(403)
  end

  it "keeps inactive templates private and prevents moderator writes" do
    sign_in(admin)
    items = catalog["items"] + [catalog["items"].first.merge("active" => false, "name" => "Draft")]
    body = { moderation_templates_catalog: catalog.merge("items" => items).to_json }
    put path, params: body
    expect(response.status).to eq(200)
    put path, params: body
    expect(response.status).to eq(409)
    sign_in(moderator)
    get path
    expect(response.parsed_body.fetch("items").size).to eq(1)
    put path, params: body
    expect(response.status).to eq(403)
  end

  it "rejects access when disabled" do
    sign_in(admin)
    SiteSetting.moderation_templates_enabled = false
    get path
    expect(response.status).not_to eq(200)
  end

  it "limits the modal response to active rows for that action and exposes only the revision on request" do
    sign_in(admin)
    get path, params: { penalty_type: "silence" }
    expect(response.parsed_body.fetch("items")).to eq([])
    expect(response.headers["Cache-Control"]).to include("no-store")
    get path, params: { revision_only: "1" }
    expect(response.parsed_body).to eq("revision" => catalog.fetch("revision"))
  end

  it "logs successful changes without template text" do
    sign_in(admin)
    body = { moderation_templates_catalog: catalog.to_json }
    put path, params: body
    expect(response.status).to eq(200)
    log = UserHistory.find_by!(acting_user_id: admin.id, custom_type: "moderation_templates_updated")
    expect(log.details).to include("revision: 1")
    expect(log.details).not_to include(catalog.fetch("items").first.fetch("note"))
  end

  it "leaves the catalog unchanged on a failed write" do
    sign_in(admin)
    allow(PluginStore).to receive(:set).and_call_original
    allow(PluginStore).to receive(:set).with(ModerationTemplates::PLUGIN_NAME, "catalog_v1", anything).and_return(false)
    put path, params: { moderation_templates_catalog: catalog.to_json }
    expect(response.status).to eq(503)
    expect(ModerationTemplates::Catalog.read).to eq(catalog)
  end

  it "rolls back a catalog change if its audit record fails" do
    sign_in(admin)
    allow_any_instance_of(StaffActionLogger).to receive(:log_custom).and_raise(ActiveRecord::RecordNotSaved)
    put path, params: { moderation_templates_catalog: catalog.to_json }
    expect(response.status).to eq(503)
    expect(ModerationTemplates::Catalog.read).to eq(catalog)
  end

  it "rejects malformed catalog data without reflecting the request body" do
    sign_in(admin)
    put path, params: { moderation_templates_catalog: "invalid catalog data" }
    expect(response.status).to eq(422)
    expect(response.body).not_to include("invalid catalog data")
  end

  it "does not accept a catalog in the URL or permit non-admin writes" do
    sign_in(user)
    put path, params: { moderation_templates_catalog: catalog.to_json }
    expect(response.status).to eq(403)
    sign_in(admin)
    put "#{path}?moderation_templates_catalog=invalid"
    expect(response.status).to eq(422)
    expect(ModerationTemplates::Catalog.read).to eq(catalog)
  end

  it "denies writes and revision reads while disabled" do
    sign_in(admin)
    SiteSetting.moderation_templates_enabled = false
    put path, params: { moderation_templates_catalog: catalog.to_json }
    expect(response.status).not_to eq(200)
    get path, params: { revision_only: "1" }
    expect(response.status).not_to eq(200)
  end
end
