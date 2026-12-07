import 'dart:io';

import 'package:path/path.dart' as p;

import 'book.dart';

const List<String> supportedImportExtensions = <String>[
  'cbz',
  'cbr',
  'pdf',
  'epub',
  'docx',
];

String importExtensionOf(String name, {String? fallbackExtension}) {
  String extension = (fallbackExtension ?? '').trim().toLowerCase();
  if (extension.startsWith('.')) extension = extension.substring(1);
  if (extension.isNotEmpty) return extension;
  return p.extension(name).replaceFirst('.', '').toLowerCase();
}

String? unsupportedImportMessage(List<String> names) {
  if (names.isEmpty) return null;
  final String list = names.join(', ');
  return names.length == 1
      ? '"$list" no es compatible. Usa CBZ, CBR, PDF, EPUB o DOCX.'
      : 'Estos archivos no son compatibles: $list. Usa CBZ, CBR, PDF, EPUB o DOCX.';
}

class ImportCandidate {
  const ImportCandidate({
    required this.path,
    required this.name,
    this.extension = '',
    this.size,
    this.fromSaf = false,
    this.copiedToTemp = false,
    this.sourceUri,
    this.series,
    this.volume,
    this.relativePath,
  });

  factory ImportCandidate.fromPath(String path) {
    final String name = p.basename(path);
    return ImportCandidate(
      path: path,
      name: name,
      extension: importExtensionOf(name),
      size: _fileSize(path),
    );
  }

  final String path;
  final String name;
  final String extension;
  final int? size;
  final bool fromSaf;
  final bool copiedToTemp;
  final String? sourceUri;
  final String? series;
  final int? volume;
  final String? relativePath;

  String get normalizedExtension =>
      importExtensionOf(name, fallbackExtension: extension);

  BookFormat? get format => bookFormatFromExtension(normalizedExtension);

  bool get isSupported => format != null;

  String get displayName {
    final String trimmed = name.trim();
    return trimmed.isEmpty ? p.basename(path) : trimmed;
  }

  String get titleSource {
    final String base = p.basenameWithoutExtension(displayName).trim();
    return base.isEmpty ? displayName : base;
  }

  String get sizeLabel => formatBytes(size);

  String get originLabel {
    if (copiedToTemp) return 'copiado a temporal';
    if (sourceUri != null) return 'desde carpeta (SAF)';
    if (fromSaf) return 'copiado desde SAF';
    return 'ruta local/caché';
  }

  static int? _fileSize(String path) {
    try {
      final File file = File(path);
      if (!file.existsSync()) return null;
      return file.lengthSync();
    } catch (_) {
      return null;
    }
  }
}

String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return 'tamaño desconocido';
  const List<String> units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  double value = bytes.toDouble();
  int unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final String fixed = value >= 100 || unit == 0
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$fixed ${units[unit]}';
}
