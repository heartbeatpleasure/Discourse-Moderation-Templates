# frozen_string_literal: true

class ::ModerationTemplates::TemplatesController < ::ApplicationController
  requires_plugin ::ModerationTemplates::PLUGIN_NAME
  before_action :ensure_logged_in
  before_action :require_staff_access

  def index
    limit_requests!("read", 120)
    kind = params[:penalty_type]
    if !kind.nil? && !%w[suspend silence].include?(kind)
      return render json: { errors: ["Invalid moderation action."] }, status: 422
    end

    data = ::ModerationTemplates::Catalog.read
    if params[:revision_only] == "1"
      return render json: { revision: data.fetch("revision") }
    end
    # The moderation form needs only active templates for the current action,
    # even when the moderator happens to be an administrator.
    if kind || !current_user.admin?
      items = data.fetch("items").select { |row| row["active"] == true && (!kind || row[kind] == true) }
      data = { "revision" => data.fetch("revision"), "items" => items }
    end
    render json: data
  end

  def update
    raise Discourse::InvalidAccess unless current_user.admin?
    limit_requests!("write", 20)
    payload = request.request_parameters["moderation_templates_catalog"]
    unless payload.is_a?(String) && payload.bytesize.between?(1, 2_500_000)
      return render json: { errors: ["Invalid catalog or size. Reload the editor."] }, status: 422
    end

    data = parse_catalog(payload)
    saved = ::ModerationTemplates::Catalog.save(data) do |result|
      StaffActionLogger.new(current_user).log_custom(
        "moderation_templates_updated",
        { revision: result.fetch("revision"), template_count: result.fetch("items").size,
          active_count: result.fetch("items").count { |row| row["active"] } },
      )
    end
    render json: saved
  rescue ::ModerationTemplates::Catalog::Invalid => e
    render json: { errors: [e.message] }, status: 422
  rescue ::ModerationTemplates::Catalog::Conflict
    render json: { errors: ["Another admin saved changes. Reload before editing again."] }, status: 409
  rescue ::ModerationTemplates::Catalog::StorageError, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved
    Rails.logger.error("Moderation Templates: catalog write failed for admin #{current_user.id}")
    render json: { errors: ["Save failed. Reload to verify the current revision."] }, status: 503
  end

  private

  def parse_catalog(payload)
    JSON.parse(payload, max_nesting: 5, create_additions: false, allow_nan: false)
  rescue JSON::ParserError
    raise ::ModerationTemplates::Catalog::Invalid, "Invalid catalog JSON."
  end

  def limit_requests!(operation, count)
    RateLimiter.new(current_user, "moderation-templates-#{operation}", count, 60, apply_limit_to_staff: true).performed!
  end

  def require_staff_access
    response.headers["Cache-Control"] = "private, no-store"
    raise Discourse::InvalidAccess unless SiteSetting.moderation_templates_enabled && current_user&.staff?
  end
end
