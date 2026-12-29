---
title: Reglas de integración
description: Lo que un agente tiene que respetar, lo que falta verificar y lo que decide una persona.
---
Leé en este orden: [inicio-rapido](inicio-rapido.md), [confirmaciones](confirmaciones.md), [tips](tips.md). Para nombres y parámetros exactos, [referencia](referencia.md). Todo está también dentro de la gema instalada: `bundle show bancard-rails`.

### Reglas

- Marcá un pedido como pagado solo desde una `Bancard::Confirmation` válida o desde `Bancard.client.confirmation`. Los parámetros que vuelven en `return_url` no prueban nada.
- Usá un `shop_process_id` entero y único **por intento de pago**, no por pedido. No uses UUID.
- Compará `confirmation.amount` con el monto que guardaste al iniciar el pago.
- Hacé idempotente `on_confirmation`: puede llegar junto con la conciliación. Usá `with_lock`.
- Programá un job que consulte los pagos pendientes de más de 10 minutos.
- Ante `Bancard::ConnectionError` en `charge`, consultá antes de volver a cobrar.
- No guardes `alias_token` en la base: pedí `users_cards` justo antes de usarlo.
- Si la app tiene CSP, agregá los servidores de Bancard a `frame_src` (el de staging lleva `:8888`).

### Sin verificar o sin implementar

- La gema se probó con respuestas simuladas. En el staging de Bancard solo se verificó la consulta de un cobro con tarjeta guardada.
- El engine no recibe avisos de pagos QR. No inventes un endpoint para eso.
- `config.environment = :staging` no cambia el servidor de QR, que por defecto es el de producción.
- No está confirmado qué respuesta espera Bancard a su `POST` vacío de monitoreo; hoy el engine responde `401`.

Si la tarea depende de uno de estos puntos, decíselo a la persona. No lo des por resuelto.

### Lo decide una persona

Cargar claves, usar el entorno de producción, reversar pagos reales y la certificación con Bancard. No escribas claves en el código, en los tests ni en los logs. No llames a los servidores de Bancard para probar: usá los ejemplos de [pruebas](pruebas.md).
