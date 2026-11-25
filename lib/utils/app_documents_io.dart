import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String> appDocumentsPath() async {
  final dir = await getApplicationDocumentsDirectory();
  return dir.path;
}

Future<String> appTemporaryPath() async {
  final dir = await getTemporaryDirectory();
  return dir.path;
}

Future<void> writeBytesToFile(String path, List<int> bytes) async {
  final file = File(path);
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes, flush: true);
}

Future<List<int>?> readBytesFromFile(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

Future<bool> fileExists(String path) async {
  return File(path).exists();
}

Future<void> deleteFileIfExists(String path) async {
  final file = File(path);
  if (await file.exists()) {
    await file.delete();
  }
}

Future<List<String>> listDocumentFileNames() async {
  return listFilesInDirectory(await appDocumentsPath());
}

Future<List<String>> listFilesInDirectory(String dirPath) async {
  if (dirPath.isEmpty) return const [];
  final dir = Directory(dirPath);
  if (!await dir.exists()) return const [];
  final names = <String>[];
  await for (final entity in dir.list(followLinks: false)) {
    if (entity is File) {
      names.add(entity.uri.pathSegments.isNotEmpty
          ? entity.uri.pathSegments.last
          : entity.path.split(Platform.pathSeparator).last);
    }
  }
  return names;
}
