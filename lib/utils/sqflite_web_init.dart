import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

void initSqfliteForWeb() {
  // sqlite3.wasm (versión = paquete sqlite3 del lock) + worker en /web.
  databaseFactory = createDatabaseFactoryFfiWeb(
    noWebWorker: true,
    options: SqfliteFfiWebOptions(
      sqlite3WasmUri: Uri.parse('sqlite3.wasm'),
    ),
  );
  print('🗄️ sqflite web factory lista (noWebWorker + sqlite3.wasm)');
}
