# frozen_string_literal: true

require "test_helper"

class ReviewTest < Minitest::Test
  SECRET = ReviewCases::SECRET

  extend ReviewCases

  def test_generated_setup_has_no_errors_or_warnings
    PagosParaguayMcp::Gateway.all.map(&:key).each do |key|
      with_app(key) do |dir|
        assert_empty review(dir, key).reject { |finding| finding.level == :nota }, key
      end
    end
  end

  # Cada caso rompe una sola cosa de la app de ejemplo: pasarela, nivel, parte del mensaje y cambio.
  BANCARD = "config/initializers/bancard.rb"
  PAGOPAR = "config/initializers/pagopar.rb"
  MODEL = "app/models/payment.rb"
  CSP = "config/initializers/content_security_policy.rb"
  CASES = {
    missing_gem: ["bancard", :error, "Gemfile", { "Gemfile" => %(gem "rails"\n) }],
    private_key: ["bancard", :error, "clave privada", { BANCARD => ["bancard[:private_key]", %("#{SECRET}")] }],
    public_key: ["bancard", :aviso, "clave pública", { BANCARD => ["bancard[:public_key]", %("#{SECRET}")] }],
    key_in_env_default: ["pagopar", :error, "clave privada",
                         { PAGOPAR => ["pagopar[:private_key]", %(ENV.fetch("PAGOPAR_PRIVATE_KEY", "#{SECRET}"))] }],
    key_in_client: ["pagopar", :error, "clave privada",
                    { "lib/cobro.rb" => %(Pagopar::Client.new(public_key: x,\n  private_key: "#{SECRET}")\n) }],
    key_in_yaml: ["bancard", :error, "clave privada",
                  { "config/pagos.yml" => "bancard:\n  private_key: #{SECRET}\n" }],
    env_file: ["bancard", :error, ".env", { ".env" => "X=1", ".gitignore" => "/log\n" }],
    master_key: ["bancard", :error, "master.key", { "config/master.key" => SECRET }],
    engine: ["bancard", :error, "montar el engine", { "config/routes.rb" => ["mount Bancard", "# mount Bancard"] }],
    wildcard: ["pagopar", :error, "comodín",
               { "config/routes.rb" => ["  mount", %(  get "*path", to: "pages#show"\n  mount)] }],
    callback: ["bancard", :error, "on_confirmation", { BANCARD => "Bancard.configure do |config|\nend\n" }],
    query: ["bancard", :error, "consulta del estado", { "app/jobs/reconcile_payments_job.rb" => nil }],
    attempt: ["bancard", :aviso, "id del pedido", { MODEL => ["shop_process_id: id", "shop_process_id: order.id"] }],
    lock: ["pagopar", :aviso, "with_lock", { MODEL => %w[with_lock tap] }],
    frame_src: ["bancard", :error, "frame_src", { CSP => ['"https://vpos.infonet.com.py", ', ""] }],
    frame_src_staging: ["bancard", :aviso, "frame_src", { CSP => [', "https://vpos.infonet.com.py:8888"', ""] }],
    unverified_confirmation: ["bancard", :error, "valid?",
                              { "app/controllers/avisos_controller.rb" => <<~RUBY }],
                                class AvisosController < ActionController::API
                                  def create = Payment.first.settle!(Bancard::Confirmation.new(params))
                                end
                              RUBY
    bancard_amount: ["bancard", :aviso, "confirmation.amount",
                     { MODEL => "class Payment\n  def settle!(c) = with_lock { paid! if c.approved? }\nend\n" }],
    browser_result: ["bancard", :error, "return_url",
                     { "app/controllers/vuelta_controller.rb" => <<~RUBY }],
                       class VueltaController < ApplicationController
                         def show
                           payment.paid! if params[:status] == "payment_success"
                         end
                       end
                     RUBY
    only_n_is_rejected: ["bancard", :error, "no siempre es",
                         { "app/models/cobro.rb" => %(# Bancard\nrejected! if operation["response"] == "N"\n) }],
    s_is_not_approved: ["bancard", :error, "no alcanza para aprobar",
                        { "app/models/cobro.rb" => %(paid! if confirmation.response == "S"\n) }],
    bancard_environment: ["bancard", :error, ":test", { BANCARD => [": :staging", ": :test"] }],
    bancard_iframe: ["bancard", :aviso, "iframe", { "app/javascript/controllers/bancard_controller.js" => nil }],
    bancard_charge: ["bancard", :aviso, "ConnectionError",
                     { "app/controllers/payments_controller.rb" => nil, "app/jobs/reconcile_payments_job.rb" => nil,
                       "app/models/card.rb" => "Bancard.client.charge(amount: 1)\n" }],
    stored_alias: ["bancard", :aviso, "alias_token",
                   { "db/schema.rb" => %(create_table "cards" do |t|\n  t.string "alias_token"\nend\n) }],
    bancard_qr: ["bancard", :nota, "QR", { "app/models/mesa.rb" => "Bancard.qr.generate(amount: 1)\n" }],
    pagopar_notice: ["pagopar", :error, "callback decide",
                     { PAGOPAR => ["PaymentSyncJob.perform_later(payment) if payment",
                                   "payment.paid! if notification.paid?"] }],
    pagopar_amount: ["pagopar", :aviso, "monto", { MODEL => ["pedido.monto", "amount"] }],
    other_host: ["pagopar", :error, "allow_other_host",
                 { "app/controllers/payments_controller.rb" => [", allow_other_host: true", ""] }],
    turbo: ["pagopar", :aviso, "turbo", { "app/views/orders/show.html.erb" => "<%= button_to 'Pagar', x %>" }],
    utc: ["pagopar", :aviso, "UTC", { MODEL => ['.in_time_zone("America/Asuncion")', ""] }],
    confirm_card: ["pagopar", :error, "confirm_card",
                   { "app/models/card.rb" => "Pagopar.recurrent.add_card(identificador: 1, url: u)\n" }],
    schedule: ["pagopar", :aviso, "job programado",
               { "config/recurring.yml" => "production:\n  x:\n    class: LimpiezaJob\n" }],
    attempt_text: ["pagopar", :aviso, "id del pedido",
                   { MODEL => ["id_pedido_comercio: id", "id_pedido_comercio: \"PED-\#{order.id}\""] }]
  }.freeze

  define_cases(CASES)

  def test_reports_file_and_line
    with_app("bancard", BANCARD => ["bancard[:private_key]", %("#{SECRET}")]) do |dir|
      assert_match(%r{`config/initializers/bancard.rb:6` Hay una clave privada}, PagosParaguayMcp::Review.new(dir).to_s)
    end
  end

  def test_ignores_comments_placeholders_and_other_gems
    note = %(# Bancard.configuration.private_key = "#{SECRET}"\nBancard.configuration.private_key = "..."\n)
    stripe = %(Stripe.configure { |c| c.private_key = "#{SECRET}" }\n)
    with_app("bancard", "config/initializers/stripe.rb" => stripe, "lib/nota.rb" => note) do |dir|
      assert_empty(review(dir, "bancard").select { |finding| finding.level == :error })
    end
  end

  def test_accepts_the_event_instead_of_the_callback
    with_app("pagopar", PAGOPAR => <<~RUBY) do |dir|
      ActiveSupport::Notifications.subscribe("notification.pagopar") { |event| SyncJob.perform_later(event) }
    RUBY
      refute(review(dir, "pagopar").any? { |finding| finding.message.include?("Nadie atiende") })
    end
  end

  def test_accepts_response_codes_checked_together
    code = %(paid! if operation["response"] == "S" && operation["response_code"] == "00" # Bancard\n)
    with_app("bancard", "app/models/cobro.rb" => code) do |dir|
      refute(review(dir, "bancard").any? { |finding| finding.file == "app/models/cobro.rb" })
    end
  end

  def test_reviews_only_the_gateways_in_use
    with_app("pagopar") do |dir|
      assert_equal %w[pagopar], PagosParaguayMcp::Review.new(dir).results.keys.map(&:key)
    end
  end

  def test_never_opens_credentials_or_leaves_the_project
    Dir.mktmpdir do |outside|
      write(outside, "clave.rb", "Bancard")
      with_app("bancard", "config/credentials.yml" => "x", "config/credentials/production.yml" => "x",
                          "config/secrets.yml" => "x", ".env" => "x") do |dir|
        File.symlink(File.join(outside, "clave.rb"), File.join(dir, "lib_externa.rb"))
        FileUtils.mkdir_p(File.join(dir, "lib"))
        File.symlink(File.join(outside, "clave.rb"), File.join(dir, "lib/clave.rb"))
        paths = PagosParaguayMcp::Project.new(dir).files.map(&:path)

        assert_empty(paths.grep(/credentials|secrets|env|clave/))
      end
    end
  end

  def test_does_not_modify_the_project
    with_app("bancard") do |dir|
      before = snapshot(dir)
      PagosParaguayMcp::Review.new(dir).to_s

      assert_equal before, snapshot(dir)
    end
  end

  def test_rejects_folders_that_are_not_rails_apps
    Dir.mktmpdir { |dir| assert_raises(PagosParaguayMcp::Error) { PagosParaguayMcp::Review.new(dir) } }
    assert_raises(PagosParaguayMcp::Error) { PagosParaguayMcp::Review.new("/no/existe") }
  end

  private

  def snapshot(dir)
    Dir.glob("**/*", File::FNM_DOTMATCH, base: dir).sort.map { |path| [path, File.mtime(File.join(dir, path))] }
  end
end
