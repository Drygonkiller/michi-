import 'package:firebase_storage/firebase_storage.dart';

Future<List<int>> downloadStoragePackage(
  Reference ref,
  int maxBytes,
  void Function(double)? onProgress,
) async {
  onProgress?.call(0);
  final data = await ref.getData(maxBytes);
  if (data == null) {
    throw StateError('The content package could not be downloaded.');
  }
  onProgress?.call(1);
  return data;
}
