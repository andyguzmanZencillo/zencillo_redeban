# zencillo_redeban

## 1. Identificación y resumen ejecutivo

Plugin Flutter de Zencillo para solicitar compras y anulaciones a la app Comercios de Redeban en Android.
Entrega la respuesta de la transacción o la convierte al modelo interno `FormaPagoDetalleModel`.
Las compras envían `FlagConfirmacionValores` como cadena `"1"` para omitir la confirmación de los datos del monto.
iOS está registrado como plataforma, pero solo implementa la consulta de versión del sistema.

**Versión declarada:** 0.0.2; paquete privado (`publish_to: none`). **Estado del repositorio:** por confirmar con el equipo; sin evidencia de despliegue inspeccionada.

## 2. Responsables y contactos

| Rol | Responsable / contacto |
|---|---|
| Owner técnico principal | Pendiente de asignar |
| Suplente técnico | Pendiente de asignar |
| Mantenedores | Por confirmar |
| Responsable funcional | Por confirmar |
| Equipo y canal de contacto | Por confirmar |
| Fecha de revisión documental | 2026-11-25 |

## 3. Productos y módulos relacionados

| Producto / consumidor | Módulo | Relación |
|---|---|---|
| Aplicaciones Flutter de Zencillo; nombres concretos por confirmar | Pagos y anulación | Expone API Dart e implementa puente Android con Redeban |
| Modelos compartidos de `zencillo_helpers` | Detalle de forma de pago, venta y turno | Consume modelos y utilidades para transformar la respuesta |

No se inspeccionaron repositorios consumidores; no se atribuye esta integración a un producto específico sin evidencia.

## 4. Mapa de funcionalidades

Los IDs RDB son identificadores de navegación, no requisitos ni backlog. Código presente no acredita liberación o funcionamiento en datáfono.

| ID | Funcionalidad | Descripción / cobertura | Producto / módulo | Estado | Responsable | Detalle |
|---|---|---|---|---|---|---|
| RDB-001 | Compra | `redebanPay`: monto, impuestos y bases opcionales; flag fijo `"1"` para omitir confirmación | Zencillo / pagos | Estado no verificado | Por confirmar | [Compra](docs/integraciones/redeban.md#compra) |
| RDB-002 | Detalle interno del pago | `redebanPayFull` y `redebanPayComplete`: compra y conversión a `FormaPagoDetalleModel` | Zencillo / ventas y turnos | Estado no verificado | Por confirmar | [Conversión](docs/integraciones/redeban.md#conversion) |
| RDB-003 | Anulación | Solicitud por recibo y clave de supervisor | Zencillo / pagos | Estado no verificado | Por confirmar | [Anulación](docs/integraciones/redeban.md#anulacion) |
| RDB-004 | Evaluación del resultado | Decodificación y `Result`; `00` o código vacío con confirmación, recibo y sin mensaje de error | Zencillo / pagos | Estado no verificado | Por confirmar | [Respuestas](docs/integraciones/redeban.md#respuestas) |
| RDB-005 | Diagnóstico de plataforma | Versión Android/iOS y stream de diagnóstico Android de recepción y clasificación | Zencillo / soporte | Estado no verificado | Por confirmar | [Plataformas](docs/integraciones/redeban.md#plataformas) |

**Cobertura:** archivos Dart de `lib/`, implementaciones Android/iOS, manifiestos, dependencias, test Kotlin y documentación existente. No se verificaron consumidores, infraestructura, despliegues ni app externa. No se identificaron otras capacidades implementadas. Las operaciones adicionales del protocolo Redeban no se consideran soportadas por este plugin.

## 5. Dependencias e integraciones

| Dependencia | Dirección y finalidad | Criticidad | Fuente |
|---|---|---|---|
| `zencillo_helpers` | El plugin consume modelos y utilidades; dependencia Git en `main` | Necesaria para compilar; criticidad operativa por verificar | [Repositorio](https://github.com/andyguzmanZencillo/zencillo_helpers), [pubspec](pubspec.yaml) |
| App Comercios Redeban WM | Android envía intents y recibe `data_output` | Necesaria para compra/anulación | [Contrato implementado](docs/integraciones/redeban.md) |
| Flutter y `plugin_platform_interface` | Canal e interfaz de plataforma | Necesarias para compilar y comunicar Dart con código nativo | [pubspec](pubspec.yaml) |
| `oxidized` | Resultado de éxito/error mediante `Result` | Necesaria para la API Dart | [pubspec](pubspec.yaml) |
| Aplicación anfitriona Flutter | Consume el plugin y aporta Activity | Necesaria para operar; consumidor por identificar | [API pública](lib/zencillo_redeban.dart) |

No se identificaron bases de datos, colas, servicios MCP ni APIs HTTP propias en el código inspeccionado.

## 6. Arquitectura y tecnologías

Flujo: aplicación Flutter → API Dart → interfaz de plataforma → `MethodChannel('zencillo_redeban')` → Kotlin → intent explícito a Redeban → resultado de Activity → evaluación Dart → respuesta o modelo interno.

| Componente | Tecnología / fuente |
|---|---|
| API y modelos | Dart; [API](lib/zencillo_redeban.dart), [respuesta](lib/models/redeban_response.dart), [mapper](lib/map/map.dart) |
| Canal e interfaz | [MethodChannel](lib/zencillo_redeban_method_channel.dart), [interfaz](lib/zencillo_redeban_platform_interface.dart) |
| Android | Kotlin 1.7.10, AGP 7.3.0, compile SDK 34, min SDK 21 y JVM 1.8 según [build.gradle](android/build.gradle) |
| iOS | Swift 5, mínimo iOS 12.0 según [podspec](ios/zencillo_redeban.podspec); solo versión del sistema |

## 7. Documentación ampliada

- El EventChannel `ZencilloRedeban.diagnostics` está preparado para diagnóstico textual. Aún no tiene emisor conectado; no recibe progreso ni respuestas hasta definir el punto nativo de publicación.

- [Contrato, parámetros, errores y limitaciones](docs/integraciones/redeban.md).
- [Manual Redeban v6 conservado](docs/Entradas-Salidas-Integracion%20App%20Comercios%20v6.pdf).
- [Historial de cambios](CHANGELOG.md).
- [README original preservado](docs/antecedentes/README.original.md), con plantilla Flutter y enlaces de referencia.
- [Estándar corporativo de README v2.0](https://drive.google.com/file/d/1Vk37MYGB1BzqTXWnHjwZsHC-KyjbkcL1/view).

El flag se contrastó en esta sesión con el manual v7 WMUtilities aportado por el usuario, página 8. Ese archivo no está incorporado al repositorio; el PDF v6 conservado es un antecedente. No se encontraron `AGENTS.md`, `CLAUDE.md` ni estructura `.zencillo-ai` en la raíz inspeccionada.

## 8. Desarrollo local y pruebas

Requisitos declarados: Dart `>=3.4.4 <4.0.0`, Flutter `>=3.3.0` y acceso a `zencillo_helpers`. Android requiere SDK compatible con compile SDK 34 y aplicación anfitriona. Las restricciones de pubspec no acreditan compatibilidad de todas las combinaciones de herramientas.

Comandos habituales desde la raíz, documentados para el mantenedor:

```sh
flutter pub get
flutter analyze
```

Validación del cambio de respuestas (2026-11-25): `flutter test --no-pub` y `flutter analyze --no-pub`. Los [tests Dart](test/redeban_response_test.dart) cubren clasificación, diagnóstico y protección de datos. No hay app de ejemplo ni Gradle wrapper versionado. El [test Kotlin](android/src/test/kotlin/com/example/zencillo_redeban/ZencilloRedebanPluginTest.kt) solo cubre versión Android; su comentario remite a `example/android/`, ruta ausente. Las pruebas nativas necesitan un entorno anfitrión; no hay receta autónoma validada aquí.

Pendiente en dispositivo y entorno autorizado: compra aprobada/rechazada/cancelada, ausencia de confirmación con el flag `"1"`, impuestos y anulación. No incluir claves de supervisor ni datos de tarjetas en ejemplos o evidencias.

## 9. Despliegue y operación

Librería privada integrada en la aplicación anfitriona, sin servidor propio. Consumidores, entornos, distribución y responsables de soporte: **por confirmar**. No se verificó uso productivo.

Se requiere Activity activa y app Redeban instalada y configurada. Realizar operaciones secuenciales: solo hay una respuesta pendiente. Los diagnósticos de Android y Dart se envían a `ZencilloRedeban.diagnostics`; Capturador debe suscribirse antes de operar y persistir los eventos. Se registran código, estados, motivos y presencia/tipos de campos, sin valores de tarjetas, claves ni tramas completas. Ver [contrato de diagnóstico](docs/integraciones/redeban.md#diagnosticos).

El rollback requiere revertir la referencia del plugin en el consumidor y reconstruir su aplicación según su procedimiento. Revertir código no revierte transacciones financieras. Procedimiento específico y monitoreo centralizado: por confirmar.

## 10. Evolución y mantenimiento

**Última revisión:** 2026-11-25. **Responsable permanente:** pendiente de asignar.

- Cambio `661b308`: flag de compra fijo como cadena `"1"`, sin parámetro público para modificarlo. Ver [CHANGELOG](CHANGELOG.md).
- Limitaciones: sin pagos iOS, sin evidencia de prueba en datáfono, sin control de concurrencia ni timeout, sin verificación activa de instalación antes del intent.
- Pendientes: responsables, consumidores/productos, estado de liberación, procedimientos de pruebas/distribución y referencia compartida al manual v7.
- Actualizar mapa funcional, enlaces y detalle en el mismo cambio que modifique capacidades. Conservar IDs e historia; no inferir producción ni aprobaciones del código.

### Continuidad documental

Normalización autorizada en este chat el 2026-11-03. README previo conservado mediante copia verificada; detalle añadido según código inspeccionado. No había continuidad previa ni controles SDD identificados en el alcance inspeccionado; no se adoptó toolkit.

Verificación: enlaces relativos, anclas y alcance del diff. Sin ejecución del aplicativo, tests funcionales o despliegues. Siguiente paso: revisión técnica y funcional por los responsables para completar pendientes. Esta documentación no acredita aceptación humana ni prueba del dispositivo.

Actualización 2026-11-25: clasificación de respuestas y conexión del stream de diagnóstico. Se mantiene la API `Result`: cancelada, pendiente, error de comunicación e indeterminada retornan `Err`, sin convertirlos en efectivo. La regla local para código vacío está pendiente de validación con Redeban; no es un requisito explícito del manual. Pendiente validar integración Android en datáfono y persistencia desde Capturador.
