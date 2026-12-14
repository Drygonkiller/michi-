import 'package:integration_test/integration_test_driver_extended.dart';

/// Write only the allowlisted, nonsecret live cloud verification receipt.
/// Keep the guest-device results and screenshot artifacts unchanged.
Future<void> main() => integrationDriver(
  onScreenshot: (_, _, [_]) async => false,
  responseDataCallback: (data) async {
    final report = data?['liveCloud'];
    if (report is! Map) return;
    const allowed = {
      'projectId',
      'testUid',
      'phase',
      'appCheck',
      'serverCatalog',
      'emailPasswordSignIn',
      'noteBookmarkHistoryProgressUploaded',
      'logoutClearedIsolatedLocalData',
      'serverRestore',
      'crossUserReadDenied',
      'adminWritesDenied',
      'progressMutationDenied',
      'retryDidNotDuplicateAttempt',
    };
    await writeResponseData(
      {
        'liveCloud': {
          for (final entry in report.entries)
            if (allowed.contains(entry.key) &&
                (entry.value is String || entry.value is bool))
              entry.key.toString(): entry.value,
        },
      },
      destinationDirectory: 'docs',
      testOutputFilename: 'live-cloud-results',
    );
  },
);
