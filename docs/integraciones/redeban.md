# Integración Android con Redeban

Revisión: 2026-11-25. Describe código presente, sin certificar pruebas en dispositivo.

## Compra

`redebanPay` recibe `amount` y `tax` como cadenas; permite `inc`, `montoBaseIva`, `montoBaseInc` y `baseDevolucion` como enteros opcionales. Devuelve `Future<Result<RedebanResponse, String>>`.

Android convierte monto e IVA mediante `toDoubleOrNull()?.toInt()`: trunca decimales. Un valor no convertible produce `INVALID_AMOUNT`; no hay validación explícita de rango ni positividad. No interpretar esto como regla de redondeo contable.

La solicitud contiene `TipoTransaccion: "1"` y estas propiedades:

| Propiedad | Valor enviado |
|---|---|
| `FlagConfirmacionValores` | Cadena fija `"1"`: omite confirmación de datos del monto |
| `Monto` | Entero convertido desde `amount` |
| `Iva` | IVA convertido; cero si es menor o igual a cero |
| `Inc` | Entero recibido o cero |
| `Monto_base_iva` | Valor explícito o monto menos IVA; la base calculada es cero si IVA es menor o igual a cero |
| `Monto_base_inc` | Valor explícito o cero |
| `Base_devolucion` | Valor explícito; si falta, base IVA explícita o calculada |

Fragmento incorporado dentro de `properties`:

```json
{"FlagConfirmacionValores":"1"}
```

Aplica a `redebanPay`, `redebanPayFull` y `redebanPayComplete`, que convergen en el mismo flujo nativo. No hay opción Dart para modificarlo. Según el manual v7 WMUtilities aportado por el usuario, página 8, `"0"` confirma los datos del monto (predeterminado del protocolo) y `"1"` no los confirma. El plugin establece explícitamente `"1"` desde el cambio `661b308`. La palabra `string` en el manual indica tipo, no valor literal. Este significado corresponde a compra; no extrapolarlo a otras transacciones del protocolo.

Fuente: [plugin Kotlin](../../android/src/main/kotlin/com/example/zencillo_redeban/ZencilloRedebanPlugin.kt).

## Conversion

- `redebanPayFull` recibe total, subtotal, impuesto, identificadores de turno/documento/forma de pago y número de turno; convierte una compra aprobada a `FormaPagoDetalleModel`.
- `redebanPayComplete` recibe total, subtotal e impuesto; usa cero para los identificadores y número de turno del modelo.
- Ambos envían `subTotal.round()` como base IVA y de devolución si `taxTotal > 0`; en otro caso usan el cálculo nativo.

El [mapper](../../lib/map/map.dart) asigna red `REDEBAN`, autorización, franquicia, recibo, últimos dígitos y montos. Convierte recibo a entero con fallback cero, usa fecha/hora local al mapear y completa otros campos con valores vacíos o predeterminados. No persiste una venta ni la verifica en servidor.

## Anulacion

`redebanAnulacion` recibe `numeroRecibo` y `claveSupervisor` como cadenas obligatorias en Dart. Android envía `TipoTransaccion: "2"`, con `Numero_recibo` y `Clave_supervisor` en `properties`. El flag de confirmación solo se agrega a compra. No se documentan credenciales reales.

## Respuestas

Android usa `Intent.ACTION_SEND` con componente explícito:

- Paquete: `rbm.pax.wimobile.com.rbmappcomercioswm`.
- Activity: `rbm.pax.wimobile.com.rbmappcomercios.features.mainmenu.ui.MainMenuActivity`.
- Extras de entrada: `data_input` (JSON) y `package` (paquete anfitrión).
- Retorno: `data_output`. Códigos locales de solicitud: 1001 compra, 10011 anulación.

Dart intenta decodificar el JSON original; solo usa la normalización heurística si falla. Construye [RedebanResponse](../../lib/models/redeban_response.dart) y clasifica el resultado:

| Código / respuesta | Estado | Resultado público |
|---|---|---|
| `00` (quitando espacios) | Aprobada | `Ok` |
| Vacío o ausente, con confirmación y recibo no vacíos, sin mensaje de error | Aprobada por regla local | `Ok` |
| Vacío sin esos datos o con mensaje de error | Indeterminada | `Err` |
| `86` | Cancelada | `Err` |
| `B1` | Pendiente | `Err` |
| W1, W2, W4, W5, W6, W7, W8 | Error de comunicación | `Err` |
| Otros códigos, incluido W3 (declinada) | Rechazada | `Err` |
| Respuesta ausente, JSON inválido, estructura inválida o error al procesar | Indeterminada | `Err` |

Los códigos se normalizan a mayúsculas. Se conserva la aprobación existente por `00`. Para código vacío se exige `Numero_confirmacion` y `Numero_recibo`, sin `Mensaje_error`: es una protección local autorizada para este cambio, no una condición obligatoria o suficiente definida por el manual. Requiere validación con Redeban. La regla aplica a compra y anulación; tampoco equivale a conciliación contra el servidor.

El consumidor sigue recibiendo `Result<RedebanResponse, String>`. Los estados detallados se incluyen en diagnósticos y los errores tienen mensajes específicos. Capturador debe evitar convertir un `Err` en efectivo o asumir que pendiente/indeterminada equivale a rechazo definitivo.

Android devuelve `NO_ACTIVITY` si falta Activity. Mantiene un único `pendingResult`, no implementa timeout ni comprueba `resultCode` al procesar el retorno. Las excepciones al lanzar la app externa no tienen manejo específico en los métodos de lanzamiento. No superponer solicitudes. La verificación previa de instalación está comentada en compra y anulación.

### Stream diagnóstico preparado

La API pública `ZencilloRedeban.diagnostics` expone un `Stream<String>` transportado por el EventChannel independiente `zencillo_redeban/events`. Android registra el listener y conserva el `EventSink` mientras Flutter escucha. **Todavía no se emite ningún evento**: el origen de mensajes se definirá en otro cambio. El resultado del pago sigue viajando exclusivamente por el MethodChannel actual. El emisor futuro no debe publicar tramas crudas ni datos de tarjeta; debe usar un formato diagnóstico saneado.

## Plataformas

`getPlatformVersion` existe en Android e iOS. Android maneja también `isInstalled` nativamente; la API pública Dart no lo expone. iOS devuelve `FlutterMethodNotImplemented` para pagos/anulaciones: su registro en pubspec no acredita soporte de estas operaciones.

## Evidencia y validación pendiente

Fuentes: [API Dart](../../lib/zencillo_redeban.dart), [canal](../../lib/zencillo_redeban_method_channel.dart), [Kotlin](../../android/src/main/kotlin/com/example/zencillo_redeban/ZencilloRedebanPlugin.kt), [Swift](../../ios/Classes/ZencilloRedebanPlugin.swift), manual v7 aportado por el usuario (no incorporado al repositorio). Se conserva el [manual v6](../Entradas-Salidas-Integracion%20App%20Comercios%20v6.pdf) como antecedente.

Verificación automatizada: tests Dart de compras/anulaciones aprobadas con `00` y vacío, datos incompletos, códigos de rechazo/cancelación/pendiente/comunicación, conservación del JSON válido, ausencia de valores sensibles y tolerancia a fallo del logger. También se prueba el stream con dos suscriptores sobre una sola suscripción nativa simulada.

Pendiente en entorno autorizado: validación Android y datáfono, aprobación/rechazo/cancelación, impuestos/bases, anulación y recuperación sin retorno. No se ejecutaron transacciones ni builds Android en este cambio.

## Diagnosticos

Se utiliza el stream existente `ZencilloRedeban.diagnostics`, canal `zencillo_redeban/events`. Suscribirse antes de iniciar la operación y cancelar la suscripción al terminar el ciclo de vida del consumidor. Capturador es responsable de persistir los mensajes: el plugin no crea archivos y los eventos sin suscriptor no se reproducen después.

- Android emite metadatos de envío/retorno del intent (operación, `resultCode`, presencia de intent y longitud de salida), falta de Activity y errores de procesamiento. También escribe estos diagnósticos en Logcat bajo `RedebanDiagnostics`.
- Dart envía mensajes JSON mediante `logDiagnostic` al mismo puente nativo: inicio, recepción, normalización, inventario de campos con tipo/presencia, errores de plataforma y clasificación final. Incluye timestamp UTC, operación, código, estado, motivo y presencia de confirmación/recibo/error.
- Se conserva la estructura de campos, sin emitir sus valores: no se transmiten JSON crudos, credenciales, números de tarjeta, recibos ni autorizaciones. Los códigos con formato no válido se ocultan. El mensaje de error externo tampoco se incluye en diagnósticos.
- Un error del transporte de logs no cambia el resultado del pago. Android `resultCode` se registra como diagnóstico, no se interpreta como aprobación financiera.

```dart
final subscription = ZencilloRedeban.diagnostics.listen((message) {
  // Persistir message con el logger de Capturador.
});
// Ejecutar compra/anulación usando la API del plugin.
// Al destruir el consumidor: await subscription.cancel();
```

El stream no está implementado nativamente en iOS; esta integración de pagos y diagnósticos corresponde a Android.
