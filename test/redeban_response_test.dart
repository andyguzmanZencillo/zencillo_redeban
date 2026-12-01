import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zencillo_redeban/zencillo_redeban_method_channel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late MethodChannelZencilloRedeban platform;
  late List<Map<String, dynamic>> logs;
  String? response;
  bool failLogging = false;
  final approved = <String, dynamic>{
    'Bin': 123456,
    'Codigo_respuesta': '',
    'Mensaje_error': '',
    'Numero_confirmacion': 'AUTH01',
    'Numero_recibo': '000123',
    'Fecha_hora': '2026-11-25 12:34:56',
    'Comercio': "Comercio d'ejemplo",
    'Ultimos_digitos_tarjeta': '1234',
    'panTj': 'sensitive-card-value',
  };

  setUp(() {
    platform = MethodChannelZencilloRedeban();
    logs = [];
    failLogging = false;
    response = jsonEncode(approved);
    messenger.setMockMethodCallHandler(platform.methodChannel, (call) async {
      if (call.method == 'logDiagnostic') {
        if (failLogging) throw PlatformException(code: 'LOGGER_FAILED');
        logs.add(jsonDecode(call.arguments as String) as Map<String, dynamic>);
        return null;
      }
      return response;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(platform.methodChannel, null);
  });

  for (final operation in ['compra', 'anulacion']) {
    for (final code in ['00', '', ' 00 ']) {
      test('$operation approves code "$code" with transaction data', () async {
        response = jsonEncode({...approved, 'Codigo_respuesta': code});
        final result = operation == 'compra'
            ? await platform.redeban(amount: '1000', tax: '0')
            : await platform.redebanAnulacion(
                numeroRecibo: '000123', claveSupervisor: 'secret');
        expect(result.isOk(), isTrue);
        expect(result.unwrap().fechaHora, approved['Fecha_hora']);
        expect(result.unwrap().comercio, approved['Comercio']);
        await Future<void>.delayed(Duration.zero);
        expect(logs.last['state'], 'aprobada');
        final text = jsonEncode(logs);
        for (final secret in [
          'AUTH01',
          '000123',
          'secret',
          'sensitive-card-value'
        ]) {
          expect(text, isNot(contains(secret)));
        }
      });
    }
  }

  for (final code in [
    '86',
    'B1',
    'W1',
    'W2',
    'W4',
    'W5',
    'W6',
    'W7',
    'W8',
    'W3',
    '05',
    '51',
    '91'
  ]) {
    test('classifies $code without approving', () async {
      response = jsonEncode({...approved, 'Codigo_respuesta': code});
      final result = await platform.redeban(amount: '1000', tax: '0');
      expect(result.isErr(), isTrue);
      await Future<void>.delayed(Duration.zero);
      final expected = code == '86'
          ? 'cancelada'
          : code == 'B1'
              ? 'pendiente'
              : ['W1', 'W2', 'W4', 'W5', 'W6', 'W7', 'W8'].contains(code)
                  ? 'error_comunicacion'
                  : 'rechazada';
      expect(logs.last['state'], expected);
    });
  }

  for (final payload in <String?>[
    null,
    '',
    '{}',
    'not json',
    '[]',
    jsonEncode({...approved, 'Numero_recibo': ''}),
    jsonEncode({...approved, 'Numero_confirmacion': ''}),
    jsonEncode({...approved, 'Mensaje_error': 'Error'}),
  ]) {
    test('does not approve insufficient or invalid response $payload',
        () async {
      response = payload;
      expect(
          (await platform.redeban(amount: '1000', tax: '0')).isErr(), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(logs.last['state'], 'indeterminada');
    });
  }

  test('missing code uses the same confirmation/receipt safeguard', () async {
    response = jsonEncode({...approved}..remove('Codigo_respuesta'));
    expect((await platform.redeban(amount: '1000', tax: '0')).isOk(), isTrue);
  });

  test('logging failure does not alter approval', () async {
    failLogging = true;
    expect((await platform.redeban(amount: '1000', tax: '0')).isOk(), isTrue);
    await Future<void>.delayed(Duration.zero);
  });

  test('diagnostics share one native subscription and relay processing logs',
      () async {
    const channel = MethodChannel('zencillo_redeban/events');
    var listens = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'listen') listens++;
      return null;
    });
    final first = <String>[];
    final second = <String>[];
    final sub1 = platform.diagnostics.listen(first.add);
    final sub2 = platform.diagnostics.listen(second.add);
    await Future<void>.delayed(Duration.zero);
    messenger.setMockMethodCallHandler(platform.methodChannel, (call) async {
      if (call.method == 'logDiagnostic') {
        await messenger.handlePlatformMessage(
          'zencillo_redeban/events',
          const StandardMethodCodec().encodeSuccessEnvelope(call.arguments),
          (_) {},
        );
        return null;
      }
      return response;
    });
    try {
      expect((await platform.redeban(amount: '1000', tax: '0')).isOk(), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(listens, 1);
      expect(first, isNotEmpty);
      expect(second, first);
      expect(jsonDecode(first.last)['state'], 'aprobada');
    } finally {
      await sub1.cancel();
      await sub2.cancel();
      messenger.setMockMethodCallHandler(channel, null);
    }
  });
}
