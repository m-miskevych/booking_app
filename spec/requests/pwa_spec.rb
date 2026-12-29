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

    # Returns the text between the opening delimiter at `open_at` and its match.
    def balanced_block(text, open_at)
      pairs = { "{" => "}", "(" => ")" }
      opener = text[open_at]
      depth = 0
      (open_at...text.length).each do |i|
        depth += 1 if text[i] == opener
        depth -= 1 if text[i] == pairs.fetch(opener)
        return text[open_at..i] if depth.zero?
      end
      text[open_at..]
    end

    def code_lines(block)
      block.lines.map { |line| line.sub(%r{//.*}, "").strip }.reject(&:empty?)
    end

    it "defers and retries nothing: no background sync and no non-GET handling" do
      expect(script).not_to match(/\bsync\b|periodicsync|SyncManager|BackgroundSync|backgroundSync/i)
      expect(script).not_to match(/method\s*={1,3}\s*["'](POST|PUT|PATCH|DELETE)/i)
      expect(script).to include('if (request.method !== "GET") return')
    end

    it "registers only install, activate and one fetch listener" do
      expect(script.scan("addEventListener").size).to eq(3)
      expect(script.scan(/addEventListener\(\s*["'](\w+)["']/).flatten).to eq(%w[install activate fetch])
      expect(script).not_to match(/\b(self|window|globalThis)\s*\.\s*on\w+|\bon(fetch|message|online|push|sync)\s*=/)
    end

    it "checks the method first in the fetch handler and stores nothing offline outside static assets" do
      expect(script).not_to match(/indexeddb/i)

      start = script.index(/addEventListener\(\s*["']fetch["']/)
      handler = balanced_block(script, script.index("{", start))
      statements = code_lines(handler[1..-2])
      expect(statements.first).to eq("const request = event.request")
      expect(statements.second).to eq('if (request.method !== "GET") return')

      branch_at = handler.index(/if \(STATIC_PREFIXES[^\n]*\{\s*$/)
      expect(branch_at).not_to be_nil
      static_branch = balanced_block(handler, handler.index("{", branch_at))
      expect(script.scan(".put(").size).to eq(static_branch.scan(".put(").size)
      expect(static_branch.scan(".put(").size).to eq(1)
    end

    it "never repeats a fetch inside a catch" do
      promise_catches = script.enum_for(:scan, /\.catch\s*\(/).map do
        balanced_block(script, Regexp.last_match.end(0) - 1)
      end
      block_catches = script.enum_for(:scan, /\bcatch\s*(?:\([^)]*\))?\s*\{/).map do
        balanced_block(script, Regexp.last_match.end(0) - 1)
      end
      catches = promise_catches + block_catches
      expect(catches).not_to be_empty
      catches.each { |body| expect(body).not_to match(/\bfetch\s*\(/) }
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
