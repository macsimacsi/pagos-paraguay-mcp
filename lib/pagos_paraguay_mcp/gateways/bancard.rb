# frozen_string_literal: true

module PagosParaguayMcp
  module Gateways
    # vPOS con formulario embebido, tarjetas guardadas y QR.
    class Bancard < Gateway
      def name = "Bancard"
      def notices_page = "confirmaciones"
      def notice_class = "Confirmation"
      def notice_level = :error
      def callback = "on_confirmation"
      def event = "confirmation.bancard"
      def identifier = "shop_process_id"
      def environments = "`:staging` o `:production`"
      def query = /\b(?:Bancard\.client|client)\.confirmation\b/
      def query_example = "Bancard.client.confirmation"
      def csp_directives = %i[frame_src]
      def checks_class = BancardChecks

      def frame_hosts
        { production: "https://vpos.infonet.com.py", staging: "https://vpos.infonet.com.py:8888" }
      end

      def manual_steps
        ["Cargar las claves de staging con `bin/rails credentials:edit`.",
         "En el portal de comercios, cargar la URL de confirmación: `https://TU-DOMINIO/bancard/confirmations`.",
         "Completar la certificación que pide Bancard antes de pasar a producción."]
      end

      def comparison
        {
          "Cómo paga el cliente" => ["En tu página, con un formulario de Bancard en un iframe", "inicio-rapido"],
          "Medios que cubre la gema" => ["Tarjetas y Zimple por vPOS. QR incompleto: genera y revierte, " \
                                         "pero no recibe el aviso de pago", "qr"],
          "Cómo llega el resultado" => ["Aviso firmado. La firma cubre identificador, monto y moneda",
                                        "confirmaciones"],
          "Si el aviso se pierde" => ["Consultás vos con un job", "confirmaciones"],
          "Para desarrollar" => ["Servidor de staging propio. Hace falta un túnel para recibir confirmaciones, " \
                                 "o se simulan", "pruebas"],
          "Reversas" => ["Por API, mientras la operación no se cerró", "tips"],
          "Tarjetas guardadas" => ["Sí, con `charge`. El iframe de 3D Secure lo arma la app", "tarjetas"],
          "Antes de producción" => ["Certificación en el portal de Bancard", "produccion"]
        }
      end
    end

    # Reglas propias de Bancard.
    class BancardChecks < Checks
      check :valid_notices, "Los avisos se validan antes de usarse"
      def valid_notices = require_valid_in_controllers

      check :amount_compared, "Se compara el monto confirmado"
      def amount_compared
        names = notice_blocks.filter_map { |match| notice_parameter(match) } | %w[confirmation confirmacion]
        return if project.match?(/\b(?:#{names.join('|')})\.amount\b|\["amount"\]/)

        add :aviso, "No encontré dónde se compara `confirmation.amount` con el monto que guardaste.", page: "tips"
      end

      # "S" significa que Bancard procesó el pago, no que lo aprobó.
      check :response_codes, "Aprobado es `response` \"S\" con `response_code` \"00\""
      def response_codes
        project.matches(/\bresponse(?:["']\]|\b)\s*==\s*["'](?<value>[SN])["']/).each do |match|
          next if !match.file.raw.match?(/\bBancard\b|shop_process_id|confirmation/) || response_code_near?(match)

          add :error, response_message(match.data[:value]), at: match, page: "confirmaciones"
        end
      end

      check :browser_result, "El resultado no sale de los parámetros del navegador"
      def browser_result
        project.app_files("app/controllers").each do |file|
          next unless file.code.match?(/\bpaid!|status:\s*["':]*paid|paid:\s*true|pagado/)

          match = project.matches(/payment_success|params\[:status\]/, file.path).first or next
          add :error, "Este controlador mira lo que vuelve en `return_url` y también marca pagos. Esos parámetros " \
                      "los puede escribir cualquiera: usá la confirmación.", at: match, page: "tips"
        end
      end

      check :environment, "El entorno configurado es válido y explícito"
      def environment = check_environment(:test)

      check :iframe_listener, "La página escucha al iframe"
      def iframe_listener
        check_stimulus("bancard_checkout_iframe", :aviso,
                       "Nadie escucha los mensajes del iframe: no va a crecer ni a redirigir al terminar.")
      end

      check :cards, "Las tarjetas guardadas se usan con cuidado"
      def cards
        check_stored_alias
        check_blind_charge(/\bBancard\.client\.charge\b/, gateway.query)
      end

      check :qr, "No depende de avisos de QR"
      def qr
        match = project.matches(/\bBancard\.qr\.generate\b/).first or return
        add :nota, "La gema no recibe avisos de pagos QR y por defecto usa el servidor de producción, " \
                   "también en staging. Definí con Bancard cómo se confirma el pago.", at: match, page: "qr"
      end

      private

      def response_code_near?(match)
        lines = match.file.code.lines[[match.line - 3, 0].max..(match.line + 1)].join
        lines.include?("response_code")
      end

      def response_message(value)
        if value == "S"
          "`response` \"S\" no alcanza para aprobar: un rechazo también puede traer \"S\". Pedí además " \
            "`response_code` \"00\", o usá `approved?`."
        else
          "Un rechazo no siempre es `response` \"N\": también puede ser \"S\" con un `response_code` distinto de " \
            "\"00\", y ese pago quedaría pendiente. Usá `rejected?`."
        end
      end
    end
  end
end
