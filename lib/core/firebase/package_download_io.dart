import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:path_provider/path_provider.dart';

Future<List<int>> downloadStoragePackage(
  Reference ref,
  int maxBytes,
  void Function(double)? onProgress,
) async {
  final directory = await getTemporaryDirectory();
  final file = File(
    '${directory.path}/michi-${DateTime.now().microsecondsSinceEpoch}.gz',
  );
  final task = ref.writeToFile(file);
  final subscription = task.snapshotEvents.listen((snapshot) {
    if (snapshot.totalBytes > 0) {
      onProgress?.call(
        (snapshot.bytesTransferred / snapshot.totalBytes).clamp(0, 1),
      );
    }
  });
  try {
    await task;
    if (await file.length() > maxBytes) {
      throw StateError('The content package exceeds the supported size.');
    }
    return await file.readAsBytes();
  } finally {
    await subscription.cancel();
    if (await file.exists()) await file.delete();
  }
}
