# The hostnames this app answers to in production (config.hosts). Anything
# else is refused, which blocks Host-header attacks such as forged
# password-reset links and DNS rebinding.
#
# Both of our own addresses are always allowed, so moving the helpdesk from
# the main domain to support. can't lock everyone out part-way through.
module SiteHosts
  DOMAIN = "thomasinformationtechnology.com"
  OURS = [ DOMAIN, "www.#{DOMAIN}", "support.#{DOMAIN}" ].freeze

  # Also: APP_HOST and its www. form, Render's own *.onrender.com address, and
  # anything extra in ALLOWED_HOSTS (comma-separated).
  def self.all(env = ENV)
    app_host = env["APP_HOST"].presence
    [ *OURS, app_host, app_host && "www.#{app_host}", env["RENDER_EXTERNAL_HOSTNAME"],
      *env.fetch("ALLOWED_HOSTS", "").split(",").map(&:strip) ].compact_blank.uniq
  end
end
