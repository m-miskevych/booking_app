require "rails_helper"

RSpec.describe "PWA files", type: :request do
  let(:public_dir) { Rails.public_path }

  describe "manifest" do
    let(:manifest) { JSON.parse(public_dir.join("manifest.webmanifest").read) }

    it "has the names, display mode, start URL and theme colors" do
      expect(manifest).to include(
        "name" => "Rezervácie tréningov", "short_name" => "Tréningy",
        "display" => "standalone", "start_url" => "/", "lang" => "sk"
      )
      expect(manifest["theme_color"]).to match(/\A#\h{6}\z/)
      expect(manifest["background_color"]).to match(/\A#\h{6}\z/)
    end

    it "matches the locale names" do
      expect(manifest["name"]).to eq(I18n.t("app.name"))
      expect(manifest["short_name"]).to eq(I18n.t("app.short_name"))
    end

    it "lists 192 and 512 pixel icons that exist with those sizes" do
      sizes = manifest["icons"].to_h { |icon| [ icon["sizes"], icon["src"] ] }
      expect(sizes.keys).to include("192x192", "512x512")
      sizes.each do |size, src|
        width, height = public_dir.join(src.delete_prefix("/")).binread[16, 8].unpack("N2")
        expect([ width, height ]).to eq(size.split("x").map(&:to_i))
      end
    end

    it "uses the generated emerald icon with the letter T, not the Rails default" do
      svg = public_dir.join("icon.svg").read
      expect(svg).to include("#059669")
      expect(svg).not_to include("fill=\"red\"")
      png = public_dir.join("icon.png").binread
      expect(png.bytesize).to be < 20_000
    end

    it "is served and linked from the layout" do
      get "/manifest.webmanifest"
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("application/manifest+json")
      get new_user_session_path
      expect(response.body).to include('href="/manifest.webmanifest"')
    end

    it "no longer has the default Rails PWA views" do
      expect(Rails.root.join("app/views/pwa")).not_to exist
    end
  end

  describe "service worker" do
    let(:script) { public_dir.join("service-worker.js").read }

    it "is served from the root" do
      get "/service-worker.js"
      expect(response).to have_http_status(:ok)
    end

    it "precaches only the offline page and icons" do
      expect(script).to include('"/offline.html"', "cache.addAll(PRECACHE)")
      expect(script).not_to match(%r{PRECACHE = \[[^\]]*(calendar|client|trainer|users|bookings)})
    end

    it "handles navigation network-first with the offline page as fallback" do
      expect(script).to include('request.mode === "navigate"')
      expect(script).to match(/fetch\(request\)\.catch\(\(\) => caches\.match\(OFFLINE_URL\)\)/)
    end

    it "caches only GET requests for same-origin static assets" do
      expect(script).to include('request.method !== "GET"', "url.origin !== self.location.origin")
      expect(script).to include('STATIC_PREFIXES = ["/assets/"]')
    end

    it "never stores navigation responses" do
      navigate_branch = script[/if \(request\.mode === "navigate"\) \{.*?\n  \}/m]
      expect(navigate_branch).not_to include("cache.put")
    end

    it "is registered by the application script" do
      expect(Rails.root.join("app/javascript/application.js").read).to include('register("/service-worker.js"')
    end
  end

  describe "offline page" do
    let(:html) { public_dir.join("offline.html").read }

    it "is static Slovak with inline styles and the required message" do
      expect(html).to include('lang="sk"', "<style>",
        "Nie ste pripojený k internetu. Skontrolujte pripojenie a skúste to znova.")
      expect(html).not_to match(/<link|<script|https?:\/\//)
    end

    it "is served" do
      get "/offline.html"
      expect(response).to have_http_status(:ok)
    end
  end

  it "forces SSL in production and allows tunnel hosts in development" do
    expect(Rails.root.join("config/environments/production.rb").read).to match(/^\s*config\.force_ssl = true/)
    expect(Rails.root.join("config/environments/development.rb").read).to include('config.hosts << ".trycloudflare.com"')
  end
end
