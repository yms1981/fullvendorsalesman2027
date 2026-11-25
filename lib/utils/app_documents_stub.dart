Future<String> appDocumentsPath() async => '';

Future<String> appTemporaryPath() async => '';

Future<void> writeBytesToFile(String path, List<int> bytes) async {}

Future<List<int>?> readBytesFromFile(String path) async => null;

Future<bool> fileExists(String path) async => false;

Future<void> deleteFileIfExists(String path) async {}

Future<List<String>> listDocumentFileNames() async => const [];

Future<List<String>> listFilesInDirectory(String dirPath) async => const [];
