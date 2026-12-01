## Sin publicar

* Se conecta `ZencilloRedeban.diagnostics` a la recepción de intents y al procesamiento Dart. Incluye estados, códigos, motivos y estructura de campos sin valores sensibles. Capturador debe persistir el stream; no hay archivo de logs ni reproducción de eventos pasados.
* Se acepta código de respuesta vacío/ausente únicamente con confirmación y recibo, sin mensaje de error (protección local pendiente de validar con Redeban). Se distinguen cancelación, pendiente, comunicación e indeterminada; se conserva la API `Result`.
* Se decodifica primero el JSON original para evitar alterar valores válidos con la normalización. Se agregan pruebas de clasificación y diagnósticos.

* Las solicitudes de compra en Android (`TipoTransaccion: "1"`) envían
  `"FlagConfirmacionValores": "1"` dentro de `properties` para omitir la
  confirmación de los datos del monto en la aplicación de Redeban.
  El valor se envía como cadena y se aplica a todos los métodos de pago del
  plugin sin configuración adicional desde Dart.

## 0.0.1

* TODO: Describe initial release.
