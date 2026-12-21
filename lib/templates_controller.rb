# frozen_string_literal: true

class ::ModerationTemplates::TemplatesController < ::ApplicationController
  requires_plugin ::ModerationTemplates::PLUGIN_NAME
  before_action :ensure_logged_in
  before_action :require_staff_access

  def index
    data = ::ModerationTemplates::Catalog.read
    unless current_user.admin?
      data = data.merge("items" => data["items"].select { |row| row["active"] })
    end
    render json: data
  end

  def update
    raise Discourse::InvalidAccess unless current_user.admin?
    payload = params.require(:catalog)
    unless payload.is_a?(String) && payload.bytesize <= 2_500_000
      return render json: { errors: ["Invalid catalog size."] }, status: 422
    end
    render json: ::ModerationTemplates::Catalog.save(JSON.parse(payload))
  rescue JSON::ParserError, ::ModerationTemplates::Catalog::Invalid => e
    message = e.is_a?(JSON::ParserError) ? "Invalid JSON." : e.message
    render json: { errors: [message] }, status: 422
  rescue ::ModerationTemplates::Catalog::Conflict
    render json: { errors: ["Another admin saved changes. Reload before editing again."] }, status: 409
  end

  private

  def require_staff_access
    raise Discourse::InvalidAccess unless SiteSetting.moderation_templates_enabled && current_user&.staff?
    response.headers["Cache-Control"] = "private, no-store"
  end
end
