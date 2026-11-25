import 'app_documents_stub.dart'
    if (dart.library.io) 'app_documents_io.dart' as impl;

Future<String> appDocumentsPath() => impl.appDocumentsPath();

Future<String> appTemporaryPath() => impl.appTemporaryPath();

Future<void> writeBytesToFile(String path, List<int> bytes) =>
    impl.writeBytesToFile(path, bytes);

Future<List<int>?> readBytesFromFile(String path) =>
    impl.readBytesFromFile(path);

Future<bool> fileExists(String path) => impl.fileExists(path);

Future<void> deleteFileIfExists(String path) => impl.deleteFileIfExists(path);

/// Nombres de archivo en el directorio de documentos de la app.
Future<List<String>> listDocumentFileNames() => impl.listDocumentFileNames();

/// Nombres de archivo en un directorio absoluto (p. ej. getDatabasesPath).
Future<List<String>> listFilesInDirectory(String dirPath) =>
    impl.listFilesInDirectory(dirPath);
