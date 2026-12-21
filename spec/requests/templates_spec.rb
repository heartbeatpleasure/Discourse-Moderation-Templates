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
    body = { catalog: catalog.merge("items" => items).to_json }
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
end
