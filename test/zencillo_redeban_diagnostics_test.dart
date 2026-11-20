import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:zencillo_redeban/zencillo_redeban.dart';
import 'package:zencillo_redeban/zencillo_redeban_platform_interface.dart';

class _FakeRedebanPlatform extends ZencilloRedebanPlatform
    with MockPlatformInterfaceMixin {
  final StreamController<String> controller =
      StreamController<String>.broadcast(sync: true);

  @override
  Stream<String> get diagnostics => controller.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ZencilloRedeban diagnostics', () {
    late ZencilloRedebanPlatform originalPlatform;
    late _FakeRedebanPlatform fakePlatform;

    setUp(() {
      originalPlatform = ZencilloRedebanPlatform.instance;
      fakePlatform = _FakeRedebanPlatform();
      ZencilloRedebanPlatform.instance = fakePlatform;
    });

    tearDown(() async {
      ZencilloRedebanPlatform.instance = originalPlatform;
      await fakePlatform.controller.close();
    });

    test('forwards textual events from the platform stream', () async {
      final event = ZencilloRedeban.diagnostics.first;
      fakePlatform.controller.add('diagnostic event');

      expect(await event, 'diagnostic event');
    });
  });
}
