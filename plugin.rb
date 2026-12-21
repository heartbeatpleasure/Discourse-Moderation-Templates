# frozen_string_literal: true

# name: Discourse-Moderation-Templates
# about: Staff templates for the native suspension and silence dialogs
# version: 0.1.5
# authors: Chris

enabled_site_setting :moderation_templates_enabled
add_admin_route "admin.moderation_templates.title", "moderationTemplates"
register_asset "stylesheets/moderation-templates.scss"

module ::ModerationTemplates
  PLUGIN_NAME = "Discourse-Moderation-Templates"
end

after_initialize do
  Rails.application.config.filter_parameters << :moderation_templates_catalog
  require_relative "lib/catalog"
  require_relative "lib/templates_controller"

  Discourse::Application.routes.append do
    get "/admin/plugins/moderation-templates" => "admin/plugins#index", constraints: AdminConstraint.new
    get "/moderation-templates/catalog" => "moderation_templates/templates#index"
    put "/moderation-templates/catalog" => "moderation_templates/templates#update"
  end
end
