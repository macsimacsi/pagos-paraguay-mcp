---
title: Reglas de integración
description: Lo que un agente tiene que respetar, lo que falta verificar y lo que decide una persona.
---
Leé en este orden: [inicio-rapido](inicio-rapido.md), [notificaciones](notificaciones.md), [tips](tips.md). Para nombres y parámetros exactos, [referencia](referencia.md). Todo está también dentro de la gema instalada: `bundle show pagopar-rails`.

### Reglas

- Marcá un pedido como pagado solo con la respuesta de `Pagopar.client.order`. El token de la notificación firma el hash, **no** `pagado` ni `monto`.
- Usá un `id_pedido_comercio` único **por intento de pago**. Tampoco se puede repetir entre desarrollo y producción.
- Compará `monto` con el monto que guardaste al crear el pago.
- En `on_notification` encolá un job y terminá. Pagopar reintenta cada 10 minutos si no recibe `200`, así que el job tiene que ser idempotente.
- Mandá `fecha_maxima_pago` en hora de Paraguay: `in_time_zone("America/Asuncion")`.
- Los `precio_total` de los ítems tienen que sumar `monto_total`.
- Redirigí con `allow_other_host: true` y apagá Turbo en el formulario de pago.
- Un pedido puede pagarse días después. No lo canceles porque el cliente volvió sin pagar.
- Después de catastrar una tarjeta llamá siempre a `confirm_card`. El `alias_token` vence a los 15 minutos: no lo guardes.

### Sin verificar o sin implementar

- La gema se probó con respuestas simuladas, no contra los servidores de Pagopar.
- La gema no incluye un helper para el formulario de catastro de tarjetas.
- La documentación de Pagopar usa `resultado` en la notificación y un ejemplo usa `result`; la gema acepta los dos.

Si la tarea depende de uno de estos puntos, decíselo a la persona. No lo des por resuelto.

### Lo decide una persona

Cargar claves, usar el entorno de producción, reversar pagos reales y el pase a producción en el panel de Pagopar. No escribas claves en el código, en los tests ni en los logs. No llames a los servidores de Pagopar para probar: usá los ejemplos de [pruebas](pruebas.md).
