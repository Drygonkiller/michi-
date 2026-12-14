import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// Run from the project root with:
/// flutter drive --driver=test_driver/integration_test.dart
///   --target=integration_test/guest_flow_test.dart -d DEVICE_ID
Future<void> main() => integrationDriver(
  onScreenshot:
      (String name, List<int> bytes, [Map<String, Object?>? args]) async {
        if (!{
          'android-home',
          'android-question',
          'ios-home',
          'ios-question',
        }.contains(name)) {
          return false;
        }
        final output = File('docs/screenshots/$name.png');
        await output.parent.create(recursive: true);
        await output.writeAsBytes(bytes, flush: true);
        return true;
      },
  responseDataCallback: (data) => writeResponseData(
    {
      for (final entry in (data ?? <String, dynamic>{}).entries)
        if (entry.key != 'screenshots') entry.key: entry.value,
      'screenshots': [
        for (final screenshot in (data?['screenshots'] as List? ?? []))
          (screenshot as Map)['screenshotName'],
      ],
    },
    destinationDirectory: 'docs',
    testOutputFilename: 'device-integration-results',
  ),
);
