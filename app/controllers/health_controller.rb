# GET /health/status: what's working, as JSON; 503 if anything isn't.
# Render's own check stays on /health, so a stopped job worker raises an
# alert without Render restarting or refusing the site.
class HealthController < ActionController::API
  def status
    results = HealthCheck.results
    response.headers["Cache-Control"] = "no-store"
    render json: results, status: results.values.all? ? :ok : :service_unavailable
  end
end
