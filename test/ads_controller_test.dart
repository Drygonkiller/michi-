import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:michi/core/ads/ads_controller.dart';

class _Backend implements AdsBackend {
  final calls = <String>[];
  bool allowed = false;
  bool optionsRequired = false;
  bool updateFails = false;
  bool formFails = false;
  bool permissionFails = false;
  bool privacyFails = false;
  bool initializationFails = false;
  Completer<void>? updateGate;
  Completer<void>? formGate;
  Completer<void>? permissionGate;
  Completer<void>? optionsGate;
  Completer<void>? configurationGate;
  Completer<void>? initializationGate;
  Completer<void>? privacyGate;
  AdMobConfig? receivedConfig;

  @override
  Future<void> requestConsentInfoUpdate() async {
    calls.add('update');
    await updateGate?.future;
    if (updateFails) throw StateError('private update detail');
  }

  @override
  Future<void> loadAndShowConsentFormIfRequired() async {
    calls.add('form');
    await formGate?.future;
    if (formFails) throw StateError('private form detail');
  }

  @override
  Future<bool> canRequestAds() async {
    calls.add('permission');
    await permissionGate?.future;
    if (permissionFails) throw StateError('private permission detail');
    return allowed;
  }

  @override
  Future<bool> privacyOptionsRequired() async {
    calls.add('options');
    await optionsGate?.future;
    return optionsRequired;
  }

  @override
  Future<void> configureRequest(AdMobConfig config) async {
    calls.add('configure');
    await configurationGate?.future;
    receivedConfig = config;
  }

  @override
  Future<void> initialize() async {
    calls.add('initialize');
    await initializationGate?.future;
    if (initializationFails) throw StateError('private initialization detail');
  }

  @override
  Future<void> showPrivacyOptionsForm() async {
    calls.add('privacy');
    await privacyGate?.future;
    if (privacyFails) throw StateError('private privacy detail');
  }
}

Future<void> _flush() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.value();
  }
}

void main() {
  test('default controller never contacts advertising services', () async {
    final backend = _Backend()..allowed = true;
    final controller = AdsController(backend: backend);
    addTearDown(controller.dispose);
    await controller.initialize();
    await controller.showPrivacyOptions();
    expect(controller.enabled, false);
    expect(controller.ready, false);
    expect(controller.busy, false);
    expect(backend.calls, isEmpty);
  });

  test(
    'no UMP permission means no Mobile Ads configuration or start',
    () async {
      final backend = _Backend();
      final controller = AdsController(enabled: true, backend: backend);
      addTearDown(controller.dispose);
      await controller.initialize();
      expect(backend.calls, ['update', 'form', 'permission', 'options']);
      expect(controller.ready, false);
      expect(controller.busy, false);
    },
  );

  test('current UMP permission precedes configuration and SDK start', () async {
    final backend = _Backend()
      ..allowed = true
      ..optionsRequired = true;
    final config = AdMobConfig.forBuild(releaseMode: false);
    final controller = AdsController(
      enabled: true,
      backend: backend,
      config: config,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(backend.calls, [
      'update',
      'form',
      'permission',
      'options',
      'configure',
      'initialize',
    ]);
    expect(backend.receivedConfig, same(config));
    expect(controller.ready, true);
    expect(controller.privacyOptionsRequired, true);
    expect(controller.testing, true);
    expect(controller.bannerUnitId, AdMobConfig.sampleBanner);
    expect(controller.error, isNull);
  });

  test(
    'failed consent update remains blocked without previous permission',
    () async {
      final backend = _Backend()..updateFails = true;
      final controller = AdsController(enabled: true, backend: backend);
      addTearDown(controller.dispose);
      await controller.initialize();
      expect(backend.calls, ['update', 'permission', 'options']);
      expect(controller.ready, false);
      expect(controller.error, 'Ads privacy could not be updated.');
      expect(controller.error, isNot(contains('private')));
    },
  );

  test(
    'failed update may use permission that UMP retained previously',
    () async {
      final backend = _Backend()
        ..updateFails = true
        ..allowed = true;
      final controller = AdsController(enabled: true, backend: backend);
      addTearDown(controller.dispose);
      await controller.initialize();
      expect(backend.calls, [
        'update',
        'permission',
        'options',
        'configure',
        'initialize',
      ]);
      expect(controller.ready, true);
    },
  );

  test(
    'form errors still require UMP permission and permission errors close ads',
    () async {
      final backend = _Backend()
        ..formFails = true
        ..allowed = true
        ..permissionFails = true;
      final controller = AdsController(enabled: true, backend: backend);
      addTearDown(controller.dispose);
      await controller.initialize();
      expect(backend.calls, ['update', 'form', 'permission']);
      expect(controller.ready, false);
      expect(controller.error, 'Ads privacy could not be checked.');
    },
  );

  test(
    'successful consent retained after a form error can start ads',
    () async {
      final backend = _Backend()
        ..formFails = true
        ..allowed = true;
      final controller = AdsController(enabled: true, backend: backend);
      addTearDown(controller.dispose);
      await controller.initialize();
      expect(controller.ready, true);
      expect(backend.calls.where((call) => call == 'initialize'), hasLength(1));
    },
  );

  test(
    'startup callers share work and repeated rebuilds cannot restart it',
    () async {
      final backend = _Backend()
        ..allowed = true
        ..updateGate = Completer<void>();
      final controller = AdsController(enabled: true, backend: backend);
      addTearDown(controller.dispose);
      final first = controller.initialize();
      final second = controller.initialize();
      expect(first, same(second));
      expect(controller.busy, true);
      expect(backend.calls, ['update']);
      backend.updateGate!.complete();
      await Future.wait([first, second]);
      await controller.initialize();
      expect(backend.calls.where((call) => call == 'update'), hasLength(1));
      expect(backend.calls.where((call) => call == 'initialize'), hasLength(1));
    },
  );

  test(
    'failed startup is also deduplicated rather than retrying on rebuild',
    () async {
      final backend = _Backend()..updateFails = true;
      final controller = AdsController(enabled: true, backend: backend);
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.initialize();
      expect(backend.calls.where((call) => call == 'update'), hasLength(1));
      expect(controller.ready, false);
    },
  );

  test(
    'transient update failure retries only after cooldown and shares work',
    () async {
      var now = DateTime.utc(2026, 1, 1);
      final backend = _Backend()..updateFails = true;
      final controller = AdsController(
        enabled: true,
        backend: backend,
        now: () => now,
      );
      addTearDown(controller.dispose);
      final first = controller.initialize();
      await first;
      backend
        ..updateFails = false
        ..allowed = true
        ..updateGate = Completer<void>();
      now = now.add(const Duration(seconds: 29));
      expect(controller.initialize(), same(first));
      expect(backend.calls.where((call) => call == 'update'), hasLength(1));
      now = now.add(const Duration(seconds: 1));
      final retry = controller.initialize();
      expect(retry, isNot(same(first)));
      expect(controller.initialize(), same(retry));
      expect(controller.busy, true);
      backend.updateGate!.complete();
      await retry;
      expect(controller.ready, true);
      expect(controller.error, isNull);
      now = now.add(const Duration(days: 1));
      expect(controller.initialize(), same(retry));
      expect(backend.calls.where((call) => call == 'update'), hasLength(2));
      expect(backend.calls.where((call) => call == 'initialize'), hasLength(1));
    },
  );

  test('recoverable SDK failure retries within the same launch', () async {
    var now = DateTime.utc(2026, 1, 1);
    final backend = _Backend()
      ..allowed = true
      ..initializationFails = true;
    final controller = AdsController(
      enabled: true,
      backend: backend,
      now: () => now,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(controller.ready, false);
    backend.initializationFails = false;
    now = now.add(const Duration(seconds: 30));
    await controller.initialize();
    expect(controller.ready, true);
    expect(backend.calls.where((call) => call == 'permission'), hasLength(2));
    expect(backend.calls.where((call) => call == 'initialize'), hasLength(2));
  });

  test('retry cannot reuse permission after a consent check failure', () async {
    var now = DateTime.utc(2026, 1, 1);
    final backend = _Backend()
      ..allowed = true
      ..permissionFails = true;
    final controller = AdsController(
      enabled: true,
      backend: backend,
      now: () => now,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    backend
      ..permissionFails = false
      ..allowed = false;
    now = now.add(const Duration(seconds: 30));
    await controller.initialize();
    expect(controller.ready, false);
    expect(backend.calls.where((call) => call == 'permission'), hasLength(2));
    expect(backend.calls, isNot(contains('configure')));
    expect(backend.calls, isNot(contains('initialize')));
    backend.allowed = true;
    now = now.add(const Duration(days: 1));
    await controller.initialize();
    expect(backend.calls.where((call) => call == 'update'), hasLength(2));
    expect(controller.ready, false);
  });

  test(
    'confirmed false UMP decision never triggers automatic consent retries',
    () async {
      var now = DateTime.utc(2026, 1, 1);
      final backend = _Backend();
      final controller = AdsController(
        enabled: true,
        backend: backend,
        now: () => now,
      );
      addTearDown(controller.dispose);
      final first = controller.initialize();
      await first;
      backend.allowed = true;
      now = now.add(const Duration(days: 1));
      expect(controller.initialize(), same(first));
      expect(controller.ready, false);
      expect(backend.calls.where((call) => call == 'update'), hasLength(1));
      expect(backend.calls.where((call) => call == 'form'), hasLength(1));
    },
  );

  test(
    'repeated transient failures exhaust a bounded launch retry budget',
    () async {
      var now = DateTime.utc(2026, 1, 1);
      final backend = _Backend()..updateFails = true;
      final controller = AdsController(
        enabled: true,
        backend: backend,
        now: () => now,
      );
      addTearDown(controller.dispose);
      for (var attempt = 0; attempt < 8; attempt++) {
        await controller.initialize();
        now = now.add(const Duration(minutes: 1));
      }
      expect(backend.calls.where((call) => call == 'update'), hasLength(3));
      expect(backend.calls, isNot(contains('form')));
      expect(backend.calls, isNot(contains('initialize')));
      expect(controller.busy, false);
      expect(controller.ready, false);
    },
  );

  testWidgets(
    'timed out UMP update stays blocked and shares native work until a later event',
    (tester) async {
      var now = DateTime.utc(2026, 1, 1);
      final gate = Completer<void>();
      final backend = _Backend()
        ..allowed = true
        ..updateGate = gate;
      final controller = AdsController(
        enabled: true,
        backend: backend,
        operationTimeout: const Duration(seconds: 1),
        maxStartupAttempts: 1,
        now: () => now,
      );
      addTearDown(controller.dispose);
      final first = controller.initialize();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await first;
      expect(controller.ready, false);
      expect(controller.busy, false);
      // Cached permission must not be used while the native update can still
      // change it. Retrying the wait must not issue a second native update.
      expect(backend.calls, ['update']);
      now = now.add(const Duration(seconds: 30));
      final retry = controller.initialize();
      expect(retry, isNot(same(first)));
      expect(controller.initialize(), same(retry));
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await retry;
      expect(backend.calls, ['update']);
      expect(controller.ready, false);
      backend.allowed = false;
      gate.complete();
      await tester.pump();
      expect(backend.calls, ['update']);
      expect(controller.ready, false);
      // A legitimate later event can finish the last budgeted native update.
      // Late completion itself never presents forms or starts the ads SDK.
      now = now.add(const Duration(seconds: 30));
      final resumed = controller.initialize();
      await tester.pump();
      await resumed;
      expect(backend.calls, ['update', 'form', 'permission', 'options']);
      expect(controller.ready, false);
      expect(controller.busy, false);
      now = now.add(const Duration(days: 1));
      expect(controller.initialize(), same(resumed));
      expect(backend.calls, ['update', 'form', 'permission', 'options']);
    },
  );

  testWidgets(
    'late terminal UMP error may honor current permission on a later event',
    (tester) async {
      var now = DateTime.utc(2026, 1, 1);
      final gate = Completer<void>();
      final backend = _Backend()
        ..allowed = true
        ..updateGate = gate;
      final controller = AdsController(
        enabled: true,
        backend: backend,
        operationTimeout: const Duration(seconds: 1),
        now: () => now,
      );
      addTearDown(controller.dispose);
      final first = controller.initialize();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await first;
      backend.updateFails = true;
      gate.complete();
      await tester.pump();
      expect(controller.ready, false);
      expect(backend.calls, ['update']);
      now = now.add(const Duration(seconds: 30));
      final resumed = controller.initialize();
      await tester.pump();
      await resumed;
      expect(controller.ready, true);
      expect(backend.calls, [
        'update',
        'permission',
        'options',
        'configure',
        'initialize',
      ]);
    },
  );

  for (final stage in ['update', 'permission', 'configure', 'initialize']) {
    testWidgets(
      'stalled $stage is bounded and late completion cannot enable ads',
      (tester) async {
        final gate = Completer<void>();
        final backend = _Backend()..allowed = true;
        switch (stage) {
          case 'update':
            backend.updateGate = gate;
          case 'permission':
            backend.permissionGate = gate;
          case 'configure':
            backend.configurationGate = gate;
          case 'initialize':
            backend.initializationGate = gate;
        }
        final controller = AdsController(
          enabled: true,
          backend: backend,
          operationTimeout: const Duration(seconds: 1),
        );
        addTearDown(controller.dispose);
        final operation = controller.initialize();
        await tester.pump();
        expect(controller.busy, true);
        await tester.pump(const Duration(seconds: 2));
        await operation;
        expect(controller.busy, false);
        expect(controller.ready, false);
        expect(controller.error, isNotNull);
        gate.complete();
        await tester.pump();
        expect(controller.ready, false);
        expect(controller.busy, false);
        if (stage == 'update') {
          expect(backend.calls, isNot(contains('form')));
          expect(backend.calls, isNot(contains('permission')));
        }
        if (stage == 'permission') {
          expect(backend.calls, isNot(contains('initialize')));
        }
      },
    );
  }

  testWidgets(
    'stalled privacy requirement check cannot prevent permitted SDK start',
    (tester) async {
      final gate = Completer<void>();
      final backend = _Backend()
        ..allowed = true
        ..optionsGate = gate;
      final controller = AdsController(
        enabled: true,
        backend: backend,
        operationTimeout: const Duration(seconds: 1),
      );
      addTearDown(controller.dispose);
      final operation = controller.initialize();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await operation;
      expect(controller.busy, false);
      expect(controller.ready, true);
      expect(backend.calls.where((call) => call == 'permission'), hasLength(1));
      gate.complete();
      await tester.pump();
      expect(controller.ready, true);
    },
  );

  for (final stage in ['consent', 'privacy']) {
    testWidgets('visible $stage form is never timed out or duplicated', (
      tester,
    ) async {
      final gate = Completer<void>();
      final backend = _Backend()
        ..allowed = true
        ..optionsRequired = true;
      final controller = AdsController(
        enabled: true,
        backend: backend,
        operationTimeout: const Duration(seconds: 1),
      );
      addTearDown(controller.dispose);
      if (stage == 'consent') {
        backend.formGate = gate;
      } else {
        final initialized = controller.initialize();
        await tester.pump();
        await initialized;
        backend.privacyGate = gate;
      }
      final operation = stage == 'consent'
          ? controller.initialize()
          : controller.showPrivacyOptions();
      await tester.pump();
      await tester.pump(const Duration(minutes: 5));
      expect(controller.busy, true);
      expect(controller.ready, false);
      if (stage == 'consent') {
        expect(controller.initialize(), same(operation));
        expect(backend.calls.where((call) => call == 'form'), hasLength(1));
        expect(backend.calls, isNot(contains('initialize')));
      } else {
        expect(controller.showPrivacyOptions(), same(operation));
        expect(backend.calls.where((call) => call == 'privacy'), hasLength(1));
      }
      gate.complete();
      await tester.pump();
      await operation;
      expect(controller.busy, false);
      expect(controller.ready, true);
    });
  }

  test(
    'a synchronous busy listener cannot start a second consent request',
    () async {
      final backend = _Backend()..allowed = true;
      final controller = AdsController(enabled: true, backend: backend);
      addTearDown(controller.dispose);
      Future<void>? fromListener;
      controller.addListener(() {
        fromListener = controller.initialize();
      });
      final first = controller.initialize();
      expect(fromListener, same(first));
      await first;
      expect(backend.calls.where((call) => call == 'update'), hasLength(1));
      expect(backend.calls.where((call) => call == 'initialize'), hasLength(1));
    },
  );

  test(
    'disposing during consent update ignores callbacks and never starts SDK',
    () async {
      final backend = _Backend()
        ..allowed = true
        ..updateGate = Completer<void>();
      final controller = AdsController(enabled: true, backend: backend);
      var notifications = 0;
      controller.addListener(() => notifications++);
      final initializing = controller.initialize();
      expect(notifications, 1);
      controller.dispose();
      backend.updateGate!.complete();
      await initializing;
      expect(backend.calls, ['update']);
      expect(notifications, 1);
      expect(controller.ready, false);
    },
  );

  test(
    'disposing during SDK start cannot publish ready or notify listeners',
    () async {
      final backend = _Backend()
        ..allowed = true
        ..initializationGate = Completer<void>();
      final controller = AdsController(enabled: true, backend: backend);
      var notifications = 0;
      controller.addListener(() => notifications++);
      final initializing = controller.initialize();
      await _flush();
      expect(backend.calls.last, 'initialize');
      controller.dispose();
      backend.initializationGate!.complete();
      await initializing;
      expect(controller.ready, false);
      expect(notifications, 1);
    },
  );

  test(
    'privacy form removes ready and revocation cannot restart the banner',
    () async {
      final backend = _Backend()
        ..allowed = true
        ..optionsRequired = true
        ..privacyGate = Completer<void>();
      final controller = AdsController(enabled: true, backend: backend);
      addTearDown(controller.dispose);
      await controller.initialize();
      expect(controller.ready, true);
      final first = controller.showPrivacyOptions();
      final second = controller.showPrivacyOptions();
      expect(first, same(second));
      await _flush();
      expect(controller.ready, false);
      expect(controller.busy, true);
      expect(backend.calls.where((call) => call == 'privacy'), hasLength(1));
      backend.allowed = false;
      backend.privacyGate!.complete();
      await first;
      expect(controller.ready, false);
      expect(controller.busy, false);
      expect(backend.calls.where((call) => call == 'initialize'), hasLength(1));
    },
  );

  test(
    'privacy form failure checks retained permission and does not reinitialize',
    () async {
      final backend = _Backend()
        ..allowed = true
        ..optionsRequired = true
        ..privacyFails = true;
      final controller = AdsController(enabled: true, backend: backend);
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.showPrivacyOptions();
      expect(controller.ready, true);
      expect(controller.error, 'Ad privacy options could not be opened.');
      expect(backend.calls.where((call) => call == 'permission'), hasLength(2));
      expect(backend.calls.where((call) => call == 'initialize'), hasLength(1));
    },
  );

  test('unneeded privacy options never present a form', () async {
    final backend = _Backend()..allowed = true;
    final controller = AdsController(enabled: true, backend: backend);
    addTearDown(controller.dispose);
    await controller.showPrivacyOptions();
    expect(backend.calls, isNot(contains('privacy')));
    expect(controller.ready, true);
  });

  test('SDK start failure is coarse and never enables a banner', () async {
    final backend = _Backend()
      ..allowed = true
      ..initializationFails = true;
    final controller = AdsController(enabled: true, backend: backend);
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(controller.ready, false);
    expect(controller.error, 'Ads are temporarily unavailable.');
    expect(controller.busy, false);
  });

  test(
    'debug own unit requires opt-in and an entirely valid test-device list',
    () {
      const id = 'abcdef0123456789abcdef0123456789';
      for (final value in ['', 'invalid', '$id,invalid', '$id,']) {
        final config = AdMobConfig.forBuild(
          releaseMode: false,
          useOwnUnit: true,
          testDeviceIds: value,
        );
        expect(config.bannerUnitId, AdMobConfig.sampleBanner);
        expect(config.testing, true);
        expect(config.testDeviceIds, isEmpty);
      }
      final noOptIn = AdMobConfig.forBuild(
        releaseMode: false,
        testDeviceIds: id,
      );
      expect(noOptIn.bannerUnitId, AdMobConfig.sampleBanner);
      final explicit = AdMobConfig.forBuild(
        releaseMode: false,
        useOwnUnit: true,
        testDeviceIds: ' $id , ${id.toUpperCase()} ',
      );
      expect(explicit.bannerUnitId, AdMobConfig.androidBannerUnit);
      expect(explicit.testing, true);
      expect(explicit.testDeviceIds, [id.toUpperCase()]);
      expect(() => explicit.testDeviceIds.add(id), throwsUnsupportedError);
    },
  );

  test('release uses owner unit and removes all developer testing options', () {
    final config = AdMobConfig.forBuild(
      releaseMode: true,
      useOwnUnit: true,
      testDeviceIds: 'ABCDEF0123456789ABCDEF0123456789',
    );
    expect(config.bannerUnitId, AdMobConfig.androidBannerUnit);
    expect(config.testing, false);
    expect(config.usingOwnUnit, true);
    expect(config.testDeviceIds, isEmpty);
  });
}
