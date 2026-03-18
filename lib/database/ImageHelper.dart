import 'dart:typed_data';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;

/// Helper para manejar imágenes y convertirlas a BLOB
class ImageHelper {
  
  /// Descarga una imagen desde una URL y la convierte a BLOB
  static Future<Uint8List?> downloadImageAsBlob(String? imageUrl) async {
    if (imageUrl == null || imageUrl.isEmpty) {
      return null;
    }

    try {
      print('🖼️ Descargando imagen: $imageUrl');
      
      // Realizar petición HTTP para obtener la imagen
      final response = await http.get(Uri.parse(imageUrl));
      
      if (response.statusCode == 200) {
        // Convertir la respuesta a Uint8List (BLOB)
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
      
      // Pequeña pausa para no sobrecargar el servidor
      await Future.delayed(const Duration(milliseconds: 100));
    }
    
    return imageBlobs;
  }
  
  /// Guarda un BLOB de imagen en el sistema de archivos local
  static Future<String?> saveBlobAsImageFile(
    Uint8List imageBlob,
    String fileName,
  ) async {
    try {
      // Obtener directorio de documentos
      final directory = await getApplicationDocumentsDirectory();
      final imagesDir = Directory(path.join(directory.path, 'images'));
      
      // Crear directorio si no existe
      if (!await imagesDir.exists()) {
        await imagesDir.create(recursive: true);
      }
      
      // Crear archivo
      final file = File(path.join(imagesDir.path, fileName));
      await file.writeAsBytes(imageBlob);
      
      print('💾 Imagen guardada: ${file.path}');
      return file.path;
    } catch (e) {
      print('❌ Error guardando imagen: $e');
      return null;
    }
  }
  
  /// Carga un BLOB de imagen desde un archivo local
  static Future<Uint8List?> loadImageBlobFromFile(String filePath) async {
    try {
      final file = File(filePath);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        print('📁 Imagen cargada: ${bytes.length} bytes');
        return bytes;
      } else {
        print('❌ Archivo no encontrado: $filePath');
        return null;
      }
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
    try {
      // Obtener directorio temporal
      final tempDir = await getTemporaryDirectory();
      final tempFile = File(path.join(
        tempDir.path,
        '${prefix}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      ));
      
      // Escribir BLOB al archivo temporal
      await tempFile.writeAsBytes(imageBlob);
      
      print('🖼️ Imagen temporal creada: ${tempFile.path}');
      return tempFile.path;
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
    if (imageBlob == null || imageBlob.isEmpty) {
      return false;
    }
    
    // Verificar headers de imagen comunes
    if (imageBlob.length < 4) return false;
    
    // JPEG
    if (imageBlob[0] == 0xFF && imageBlob[1] == 0xD8) return true;
    
    // PNG
    if (imageBlob[0] == 0x89 && 
        imageBlob[1] == 0x50 && 
        imageBlob[2] == 0x4E && 
        imageBlob[3] == 0x47) return true;
    
    // GIF
    if (imageBlob[0] == 0x47 && 
        imageBlob[1] == 0x49 && 
        imageBlob[2] == 0x46) return true;
    
    return false;
  }
  
  /// Limpia imágenes temporales antiguas
  static Future<void> cleanupTempImages() async {
    try {
      final tempDir = await getTemporaryDirectory();
      final files = tempDir.listSync();
      
      int deletedCount = 0;
      for (final file in files) {
        if (file is File && file.path.contains('temp_image_')) {
          final stat = await file.stat();
          final age = DateTime.now().difference(stat.modified);
          
          // Eliminar archivos temporales más antiguos de 1 hora
          if (age.inHours > 1) {
            await file.delete();
            deletedCount++;
          }
        }
      }
      
      print('🧹 Imágenes temporales limpiadas: $deletedCount archivos');
    } catch (e) {
      print('❌ Error limpiando imágenes temporales: $e');
    }
  }
}
