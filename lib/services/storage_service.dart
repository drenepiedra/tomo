import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'native_bridge.dart';

class StorageService {
  StorageService._();

  static final StorageService instance = StorageService._();

  static const String _fileName = 'tomo_library.json';

  String? _root;

  String get root {
    final String? value = _root;
    if (value == null) {
      throw StateError('StorageService no ha sido inicializado');
    }
    return value;
  }

  Directory get rootDir => Directory(root);

  File get dataFile => File(p.join(root, _fileName));

  Future<void> init() async {
    final String? nativePath = await NativeBridge.storageDir();
    final String base = nativePath == null || nativePath.isEmpty
        ? Directory.systemTemp.path
        : nativePath;
    _root = base;
    await Directory(p.join(base, 'books')).create(recursive: true);
  }

  Future<Map<String, dynamic>?> read() async {
    try {
      final File file = dataFile;
      if (!await file.exists()) return null;
      final String text = await file.readAsString();
      if (text.trim().isEmpty) return null;
      final dynamic decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  Future<void> write(Map<String, dynamic> data) async {
    final File file = dataFile;
    await file.parent.create(recursive: true);
    final File temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(data), flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await temp.rename(file.path);
  }

  String newBookDir(String id) => p.join(root, 'books', id);
}
