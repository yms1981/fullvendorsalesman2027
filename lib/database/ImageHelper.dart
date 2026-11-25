import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as path;

import '../utils/app_documents.dart';

/// Helper para manejar imágenes y convertirlas a BLOB
class ImageHelper {
  /// Descarga una imagen desde una URL y la convierte a BLOB
  static Future<Uint8List?> downloadImageAsBlob(String? imageUrl) async {
    if (imageUrl == null || imageUrl.isEmpty) {
      return null;
    }

    try {
      print('🖼️ Descargando imagen: $imageUrl');

      final response = await http.get(Uri.parse(imageUrl));

      if (response.statusCode == 200) {
        final imageBytes = response.bodyBytes;
        print('✅ Imagen descargada: ${imageBytes.length} bytes');
        return imageBytes;
      } else {
        print('❌ Error descargando imagen: ${response.statusCode}');
        return null;
      }
    } catch (e) {
      print('❌ Error descargando imagen: $e');
      return null;
    }
  }

  /// Descarga múltiples imágenes y retorna un mapa con los BLOBs
  static Future<Map<String, Uint8List?>> downloadMultipleImagesAsBlob(
    List<String> imageUrls,
  ) async {
    final Map<String, Uint8List?> imageBlobs = {};

    for (int i = 0; i < imageUrls.length; i++) {
      final imageUrl = imageUrls[i];
      final blob = await downloadImageAsBlob(imageUrl);
      imageBlobs[imageUrl] = blob;

      await Future.delayed(const Duration(milliseconds: 100));
    }

    return imageBlobs;
  }

  /// Guarda un BLOB de imagen en el sistema de archivos local (no-op en web)
  static Future<String?> saveBlobAsImageFile(
    Uint8List imageBlob,
    String fileName,
  ) async {
    if (kIsWeb) return null;
    try {
      final directory = await appDocumentsPath();
      final filePath = path.join(directory, 'images', fileName);
      await writeBytesToFile(filePath, imageBlob);
      print('💾 Imagen guardada: $filePath');
      return filePath;
    } catch (e) {
      print('❌ Error guardando imagen: $e');
      return null;
    }
  }

  /// Carga un BLOB de imagen desde un archivo local
  static Future<Uint8List?> loadImageBlobFromFile(String filePath) async {
    try {
      final bytes = await readBytesFromFile(filePath);
      if (bytes == null) {
        print('❌ Archivo no encontrado: $filePath');
        return null;
      }
      print('📁 Imagen cargada: ${bytes.length} bytes');
      return Uint8List.fromList(bytes);
    } catch (e) {
      print('❌ Error cargando imagen: $e');
      return null;
    }
  }

  /// Convierte un BLOB a una imagen temporal para mostrar
  static Future<String?> createTempImageFromBlob(
    Uint8List imageBlob,
    String prefix,
  ) async {
    if (kIsWeb) return null;
    try {
      final tempDir = await appTemporaryPath();
      final tempPath = path.join(
        tempDir,
        '${prefix}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await writeBytesToFile(tempPath, imageBlob);
      print('🖼️ Imagen temporal creada: $tempPath');
      return tempPath;
    } catch (e) {
      print('❌ Error creando imagen temporal: $e');
      return null;
    }
  }

  /// Obtiene el tamaño de un BLOB de imagen
  static int getBlobSize(Uint8List? imageBlob) {
    return imageBlob?.length ?? 0;
  }

  /// Verifica si un BLOB es una imagen válida
  static bool isValidImageBlob(Uint8List? imageBlob) {
    if (imageBlob == null || imageBlob.length < 4) {
      return false;
    }

    // JPEG
    if (imageBlob[0] == 0xFF && imageBlob[1] == 0xD8) {
      return true;
    }

    // PNG
    if (imageBlob[0] == 0x89 &&
        imageBlob[1] == 0x50 &&
        imageBlob[2] == 0x4E &&
        imageBlob[3] == 0x47) {
      return true;
    }

    // GIF
    if (imageBlob[0] == 0x47 &&
        imageBlob[1] == 0x49 &&
        imageBlob[2] == 0x46) {
      return true;
    }

    return false;
  }

  /// Limpia imágenes temporales antiguas (no-op en web)
  static Future<void> cleanupTempImages() async {
    if (kIsWeb) return;
    // En móvil/desktop la limpieza fina queda fuera de alcance web.
  }
}
