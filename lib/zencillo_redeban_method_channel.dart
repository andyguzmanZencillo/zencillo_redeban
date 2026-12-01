import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:oxidized/oxidized.dart';

import 'models/redeban_response.dart';
import 'zencillo_redeban_platform_interface.dart';

/// An implementation of [ZencilloRedebanPlatform] that uses method channels.
class MethodChannelZencilloRedeban extends ZencilloRedebanPlatform {
  @visibleForTesting
  final methodChannel = const MethodChannel('zencillo_redeban');

  static const EventChannel _diagnosticChannel =
      EventChannel('zencillo_redeban/events');

  late final Stream<String> _diagnostics = _diagnosticChannel
      .receiveBroadcastStream()
      .where((event) => event is String)
      .cast<String>();

  @override
  Stream<String> get diagnostics => _diagnostics;

  void _diagnostic(String event, String operation,
      [Map<String, dynamic> details = const {}]) {
    final message = jsonEncode({
      'source': 'dart',
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'event': event,
      'operation': operation,
      ...details,
    });
    // Logging must never change or delay a payment result.
    unawaited(methodChannel
        .invokeMethod<void>('logDiagnostic', message)
        .catchError((Object _) {}));
  }

  @override
  Future<String?> getPlatformVersion() async {
    final version =
        await methodChannel.invokeMethod<String>('getPlatformVersion');
    return version;
  }

  @override
  Future<Result<RedebanResponse, String>> redeban({
    required String amount,
    required String tax,
    int? inc,
    int? montoBaseIva,
    int? montoBaseInc,
    int? baseDevolucion,
  }) async {
    _diagnostic('request_started', 'compra');
    try {
      final arguments = <String, dynamic>{
        'amount': amount,
        'tax': tax,
      };
      if (inc != null) {
        arguments['inc'] = inc;
      }
      if (montoBaseIva != null) {
        arguments['montoBaseIva'] = montoBaseIva;
      }
      if (montoBaseInc != null) {
        arguments['montoBaseInc'] = montoBaseInc;
      }
      if (baseDevolucion != null) {
        arguments['baseDevolucion'] = baseDevolucion;
      }

      final response = await methodChannel.invokeMethod<String>(
        'redeban',
        arguments,
      );

      return _procesarRespuesta(response, 'compra');
    } on PlatformException catch (e) {
      _diagnostic('platform_error', 'compra');
      return Result.err(e.message ?? 'Error de plataforma.');
    } catch (_) {
      _diagnostic('classified', 'compra', {
        'state': 'indeterminada',
        'reason': 'processing_error',
      });
      return const Result.err(
          'Resultado indeterminado: no se pudo procesar la respuesta. Verificar la operación.');
    }
  }

  @override
  Future<Result<RedebanResponse, String>> redebanAnulacion({
    required String numeroRecibo,
    required String claveSupervisor,
  }) async {
    _diagnostic('request_started', 'anulacion');
    try {
      final response = await methodChannel.invokeMethod<String>(
        'redebanAnulacion',
        {
          'numeroRecibo': numeroRecibo,
          'claveSupervisor': claveSupervisor,
        },
      );

      return _procesarRespuesta(response, 'anulacion');
    } on PlatformException catch (e) {
      _diagnostic('platform_error', 'anulacion');
      return Result.err(e.message ?? 'Error de plataforma.');
    } catch (_) {
      _diagnostic('classified', 'anulacion', {
        'state': 'indeterminada',
        'reason': 'processing_error',
      });
      return const Result.err(
          'Resultado indeterminado: no se pudo procesar la respuesta. Verificar la operación.');
    }
  }

  Result<RedebanResponse, String> _procesarRespuesta(
      String? response, String operation) {
    if (response == null || response.trim().isEmpty) {
      _diagnostic('classified', operation,
          {'state': 'indeterminada', 'reason': 'empty_response'});
      return const Result.err(
          'Resultado indeterminado: no se recibió respuesta de Redeban. Verificar la operación.');
    }
    _diagnostic('response_received', operation, {'length': response.length});
    dynamic decoded;
    try {
      // Preserve valid JSON, including dates, apostrophes and colons in values.
      decoded = jsonDecode(response);
    } on FormatException {
      _diagnostic('json_normalization', operation);
      try {
        decoded = jsonDecode(limpiarJson(response));
      } on FormatException {
        _diagnostic('classified', operation,
            {'state': 'indeterminada', 'reason': 'invalid_json'});
        return const Result.err(
            'Resultado indeterminado: respuesta con JSON inválido. Verificar la operación.');
      }
    }
    if (decoded is! Map<String, dynamic>) {
      _diagnostic('classified', operation,
          {'state': 'indeterminada', 'reason': 'invalid_structure'});
      return const Result.err(
          'Resultado indeterminado: respuesta con formato inválido.');
    }
    // Keep the complete field inventory and types, never card data or credentials.
    _diagnostic('response_fields', operation, {
      'fields': decoded.map((key, value) => MapEntry(key, {
            'type': value.runtimeType.toString(),
            'present': value != null && value.toString().trim().isNotEmpty,
          })),
    });
    return _evaluarRespuestaRedeban(
        RedebanResponse.fromJson(decoded), operation);
  }

  /// Empty codes require confirmation and receipt as a local safeguard.
  /// Redeban has not specified these as mandatory or sufficient fields.
  Result<RedebanResponse, String> _evaluarRespuestaRedeban(
    RedebanResponse operacion,
    String operation,
  ) {
    final codigo = operacion.codigoRespuesta.trim().toUpperCase();
    final mensaje = operacion.mensajeError.trim();
    Result<RedebanResponse, String> finish(String state, String reason,
        [String? error]) {
      _diagnostic('classified', operation, {
        'state': state,
        'reason': reason,
        'code': RegExp(r'^[A-Z0-9]{2}$').hasMatch(codigo)
            ? codigo
            : (codigo.isEmpty ? '' : '[invalid]'),
        'hasErrorMessage': mensaje.isNotEmpty,
        'hasConfirmation': operacion.numeroConfirmacion.trim().isNotEmpty,
        'hasReceipt': operacion.numeroRecibo.trim().isNotEmpty,
      });
      return error == null ? Result.ok(operacion) : Result.err(error);
    }

    if (codigo == '86') {
      return finish('cancelada', 'cancel_code',
          mensaje.isNotEmpty ? mensaje : 'Transacción cancelada.');
    }
    if (codigo == 'B1') {
      return finish('pendiente', 'pending_code',
          'Pago pendiente por aprobación. Verificar antes de reintentar.');
    }
    const erroresComunicacion = {'W1', 'W2', 'W4', 'W5', 'W6', 'W7', 'W8'};
    if (erroresComunicacion.contains(codigo)) {
      return finish('error_comunicacion', 'communication_code',
          'Error de comunicación ($codigo). Verificar el resultado antes de reintentar.');
    }
    if (codigo == '00') {
      return finish('aprobada', 'approved_code');
    }
    if (codigo.isEmpty) {
      final tieneConfirmacion = operacion.numeroConfirmacion.trim().isNotEmpty;
      final tieneRecibo = operacion.numeroRecibo.trim().isNotEmpty;
      if (mensaje.isEmpty && tieneConfirmacion && tieneRecibo) {
        return finish('aprobada', 'empty_code_with_confirmation_and_receipt');
      }
      return finish('indeterminada', 'insufficient_approval_data',
          'Resultado indeterminado: respuesta sin código y sin datos suficientes de aprobación. Verificar la operación.');
    }
    return finish(
        'rechazada',
        'rejection_code',
        mensaje.isNotEmpty
            ? mensaje
            : 'Transacción rechazada (código $codigo).');
  }

  String limpiarJson(String entrada) {
    final claveValor = RegExp(r'(\w+):');

    var corregido = entrada
        .replaceAllMapped(
          claveValor,
          (m) => '"${m[1]}":',
        )
        .replaceAll("'", '"')
        .replaceAll(RegExp(r':\s*}'), ': ""}');

    if (!corregido.trim().startsWith('{')) {
      corregido = '{$corregido';
    }

    if (!corregido.trim().endsWith('}')) {
      corregido = '$corregido}';
    }

    return corregido;
  }
}
