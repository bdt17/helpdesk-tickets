# Render puts Cloudflare in front of the app, so every request arrives from one
# of Cloudflare's servers. Rails only skips private addresses by default, so
# request.remote_ip was a Cloudflare server instead of the visitor, and the
# per-visitor rate limits counted those shared, changing addresses.
#
# Listing Cloudflare as a trusted proxy makes Rails skip it and use the address
# before it in X-Forwarded-For. A visitor can put anything at the start of that
# header, but Cloudflare adds the real address after it, and that one wins.
#
# From https://www.cloudflare.com/ips/ (checked 2026-12-30). If Cloudflare adds
# a range, visitors arriving through it show up as Cloudflare until it's added
# here. Left out on purpose: 2a06:98c0::/29, which other people's Cloudflare
# Workers connect from, so they can't pass off a made-up address as real.
cloudflare = %w[
  173.245.48.0/20 103.21.244.0/22 103.22.200.0/22 103.31.4.0/22
  141.101.64.0/18 108.162.192.0/18 190.93.240.0/20 188.114.96.0/20
  197.234.240.0/22 198.41.128.0/17 162.158.0.0/15 104.16.0.0/13
  104.24.0.0/14 172.64.0.0/13 131.0.72.0/22
  2400:cb00::/32 2606:4700::/32 2803:f800::/32 2405:b500::/32
  2405:8100::/32 2c0f:f248::/32
]

Rails.application.config.action_dispatch.trusted_proxies =
  ActionDispatch::RemoteIp::TRUSTED_PROXIES + cloudflare.map { |range| IPAddr.new(range) }
