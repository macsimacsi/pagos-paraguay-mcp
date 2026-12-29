# frozen_string_literal: true

module PagosParaguayMcp
  module Gateways
    # Pedido con redirección al checkout de Pagopar.
    class Pagopar < Gateway
      def name = "Pagopar"
      def notices_page = "notificaciones"
      def notice_class = "Notification"
      def notice_level = :aviso
      def callback = "on_notification"
      def event = "notification.pagopar"
      def identifier = "id_pedido_comercio"
      def query = /\b(?:Pagopar\.client|client)\.order\b/
      def query_example = "Pagopar.client.order"
      def csp_directives = []
      def frame_hosts = {}
      def checks_class = PagoparChecks

      def manual_steps
        ["Cargar las claves del panel con `bin/rails credentials:edit`.",
         "En \"Integrar con mi sitio web\", cargar la URL de respuesta: `https://TU-DOMINIO/pagopar/notifications`.",
         "Ahí mismo, cargar la URL de redirección: `https://TU-DOMINIO/pagos/resultado/` y la variable del hash.",
         "Al pasar a producción, copiar de nuevo las claves y cargar la IP de salida del servidor."]
      end

      def comparison
        {
          "Cómo paga el cliente" => ["Sale de tu página y vuelve: el checkout está en el sitio de Pagopar",
                                     "inicio-rapido"],
          "Medios que cubre la gema" => ["Los que tenga habilitados el comercio en Pagopar, también efectivo o " \
                                         "transferencia, que pueden acreditarse días después", "tips"],
          "Cómo llega el resultado" => ["Aviso con token, pero el token no cubre si está pagado ni el monto. " \
                                        "Hay que consultar", "notificaciones"],
          "Si el aviso se pierde" => ["Pagopar reintenta cada 10 minutos hasta recibir un 200. Igual conviene un job",
                                      "notificaciones"],
          "Para desarrollar" => ["Mismo servidor para desarrollo y producción: el modo se cambia en el panel",
                                 "produccion"],
          "Reversas" => ["Por API, con `reverse_order`", "referencia"],
          "Tarjetas guardadas" => ["Sí, con un contrato aparte. El formulario lo arma la app", "tarjetas"],
          "Antes de producción" => ["Tres pasos en el panel, claves nuevas e IP habilitada", "produccion"]
        }
      end
    end

    # Reglas propias de Pagopar.
    class PagoparChecks < Checks
      check :valid_notices, "Los avisos se validan antes de usarse"
      def valid_notices = require_valid_in_controllers

      check :notice_is_not_proof, "El pago se decide con una consulta, no con el aviso"
      def notice_is_not_proof
        notice_blocks.each do |match|
          next unless match.data[:body].match?(/\b#{notice_parameter(match)}\.(?:paid\?|pagado|monto)/)

          add :error, "El callback decide con el aviso. Su token no firma `pagado` ni `monto`: encolá un job que " \
                      "llame a `Pagopar.client.order`.", at: match, page: "notificaciones"
        end
      end

      check :amount_compared, "Se compara el monto pagado"
      def amount_compared
        return if project.match?(/\.monto\b|\["monto"\]/)

        add :aviso, "No encontré dónde se compara `monto` con el monto que guardaste.", page: "tips"
      end

      check :checkout_redirect, "La redirección al checkout funciona"
      def checkout_redirect
        project.matches(/redirect_to[ (]+Pagopar\.checkout_url\([^\n]*(?:,\s*\n[^\n]*)*/, "app/").each do |match|
          next if match.data[0].include?("allow_other_host")

          add :error, "Falta `allow_other_host: true`: Rails bloquea la redirección a Pagopar.", at: match, page: "tips"
        end
        turbo
      end

      check :expiration, "La fecha de vencimiento va en hora de Paraguay"
      def expiration
        project.matches(/\bfecha_maxima_pago:/).each do |match|
          if match.file.code.match?(/in_time_zone|Asuncion/) || project.match?(%r{time_zone\s*=\s*["']America/Asuncion})
            next
          end

          add :aviso, "`fecha_maxima_pago` parece ir en UTC. Usá `in_time_zone(\"America/Asuncion\")`.",
              at: match, page: "tips"
        end
      end

      check :cards, "Las tarjetas guardadas se usan con cuidado"
      def cards
        check_stored_alias
        added = project.matches(/\bPagopar\.recurrent\.add_card\b/).first
        if added && !project.match?(/\.confirm_card\b/)
          add :error, "Falta `confirm_card` después de `add_card`: el catastro queda incompleto.", at: added,
                                                                                                   page: "tarjetas"
        end
        check_blind_charge(/\bPagopar\.recurrent\.pay\b/, gateway.query)
      end

      private

      def turbo
        redirect = project.matches(/Pagopar\.checkout_url/, "app/controllers").first
        return if redirect.nil? || !project.file("Gemfile")&.code&.match?(/["']turbo-rails["']/)
        return if project.match?(/turbo:\s*false|data-turbo=["']false|turbo["']?\s*=>\s*false/, "app/")

        add :aviso, "No encontré `turbo: false` en ningún formulario. Con Turbo activo, el botón de pago no hace nada.",
            at: redirect, page: "tips"
      end
    end
  end
end
