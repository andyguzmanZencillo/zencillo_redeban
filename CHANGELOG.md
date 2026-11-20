## Sin publicar

* Se prepara un EventChannel `zencillo_redeban/events` y una API Dart `ZencilloRedeban.diagnostics` para eventos de texto independientes del resultado del pago. No se conecta aún a `data_output` ni a otro emisor; el contrato de mensajes y origen queda pendiente.

* Las solicitudes de compra en Android (`TipoTransaccion: "1"`) envían
  `"FlagConfirmacionValores": "1"` dentro de `properties` para omitir la
  confirmación de los datos del monto en la aplicación de Redeban.
  El valor se envía como cadena y se aplica a todos los métodos de pago del
  plugin sin configuración adicional desde Dart.

## 0.0.1

* TODO: Describe initial release.
