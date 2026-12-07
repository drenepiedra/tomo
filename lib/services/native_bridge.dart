import 'package:flutter/services.dart';

import '../models/book.dart';
import '../models/import_candidate.dart';

class RarReport {
  const RarReport({
    this.format = 'RAR',
    this.encrypted = false,
    this.passwordProtected = false,
    this.solid = false,
    this.multivolume = false,
    this.entries = 0,
    this.files = 0,
    this.imageEntries = 0,
    this.extracted = 0,
    this.extractedImages = 0,
    this.brokenHeaders = 0,
    this.headerErrors = const <String>[],
    this.freeSpaceBytes = 0,
    this.unpackedBytes = 0,
    this.errorClass,
    this.error,
  });

  factory RarReport.fromMap(Map<Object?, Object?>? map) {
    if (map == null) return const RarReport();
    final List<String> headers = <String>[];
    final Object? rawHeaders = map['headerErrors'];
    if (rawHeaders is List) {
      for (final Object? item in rawHeaders) {
        final String value = item?.toString().trim() ?? '';
        if (value.isNotEmpty) headers.add(value);
      }
    }
    return RarReport(
      format: _string(map['format'], 'RAR'),
      encrypted: _bool(map['encrypted']),
      passwordProtected: _bool(map['passwordProtected']),
      solid: _bool(map['solid']),
      multivolume: _bool(map['multivolume']),
      entries: _int(map['entries']),
      files: _int(map['files']),
      imageEntries: _int(map['imageEntries']),
      extracted: _int(map['extracted']),
      extractedImages: _int(map['extractedImages']),
      brokenHeaders: _int(map['brokenHeaders']),
      headerErrors: headers,
      freeSpaceBytes: _int(map['freeSpaceBytes']),
      unpackedBytes: _int(map['unpackedBytes']),
      errorClass: _stringOrNull(map['errorClass']),
      error: _stringOrNull(map['error']),
    );
  }

  final String format;
  final bool encrypted;
  final bool passwordProtected;
  final bool solid;
  final bool multivolume;
  final int entries;
  final int files;
  final int imageEntries;
  final int extracted;
  final int extractedImages;
  final int brokenHeaders;
  final List<String> headerErrors;
  final int freeSpaceBytes;
  final int unpackedBytes;
  final String? errorClass;
  final String? error;

  bool get hasWarnings =>
      brokenHeaders > 0 || encrypted || passwordProtected || multivolume;

  String get summary {
    final List<String> parts = <String>[format];
    if (passwordProtected) {
      parts.add('contraseña');
    } else if (encrypted) {
      parts.add('cifrado');
    }
    if (multivolume) parts.add('multivolumen');
    if (solid) parts.add('sólido');
    parts.add('$entries ${entries == 1 ? 'entrada' : 'entradas'}');
    parts.add('$imageEntries ${imageEntries == 1 ? 'imagen' : 'imágenes'}');
    if (brokenHeaders > 0) {
      parts.add(
        '$brokenHeaders ${brokenHeaders == 1 ? 'cabecera dañada' : 'cabeceras dañadas'}',
      );
    }
    if (freeSpaceBytes > 0) {
      parts.add('${formatBytes(freeSpaceBytes)} libres');
    }
    return parts.join(' · ');
  }

  String withPages(int pages) {
    final List<String> parts = <String>[
      format,
      '$pages ${pages == 1 ? 'página' : 'páginas'}',
    ];
    if (passwordProtected) {
      parts.add('contraseña');
    } else if (encrypted) {
      parts.add('cifrado');
    }
    if (multivolume) parts.add('multivolumen');
    if (solid) parts.add('sólido');
    parts.add('$entries ${entries == 1 ? 'entrada' : 'entradas'}');
    parts.add('$imageEntries ${imageEntries == 1 ? 'imagen' : 'imágenes'}');
    if (brokenHeaders > 0) {
      parts.add(
        '$brokenHeaders ${brokenHeaders == 1 ? 'cabecera dañada' : 'cabeceras dañadas'}',
      );
    }
    if (freeSpaceBytes > 0) {
      parts.add('${formatBytes(freeSpaceBytes)} libres');
    }
    return parts.join(' · ');
  }

  String get technicalDetails {
    final List<String> lines = <String>[summary];
    if (unpackedBytes > 0) {
      lines.add('Tamaño descomprimido: ${formatBytes(unpackedBytes)}');
    }
    if (extracted > 0) {
      lines.add('Extraídos: $extracted archivos ($extractedImages imágenes)');
    }
    if (errorClass != null && errorClass!.isNotEmpty) {
      lines.add('Error nativo: $errorClass');
    }
    if (error != null && error!.trim().isNotEmpty) {
      lines.add('Detalle: ${error!.trim()}');
    }
    for (final String header in headerErrors.take(5)) {
      lines.add('Cabecera: $header');
    }
    return lines.join('\n');
  }

  static bool _bool(Object? value) =>
      value == true || value == 'true' || value == 1;

  static int _int(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String _string(Object? value, String fallback) {
    final String text = value?.toString().trim() ?? '';
    return text.isEmpty ? fallback : text;
  }

  static String? _stringOrNull(Object? value) {
    final String text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }
}

class RarExtractionException implements Exception {
  const RarExtractionException(this.message, {this.report});

  final String message;
  final RarReport? report;

  @override
  String toString() {
    final RarReport? value = report;
    if (value == null) return message;
    return '$message\nDiagnóstico: ${value.technicalDetails}';
  }
}

class FolderEntry {
  const FolderEntry({
    required this.name,
    required this.uri,
    required this.relativePath,
    this.size,
    this.series,
  });

  factory FolderEntry.fromMap(Map<Object?, Object?> map) {
    return FolderEntry(
      name: (map['name'] as String?)?.trim() ?? '',
      uri: (map['uri'] as String?)?.trim() ?? '',
      relativePath: (map['relativePath'] as String?)?.trim() ?? '',
      size: (map['size'] as num?)?.toInt(),
      series: (map['series'] as String?)?.trim(),
    );
  }

  final String name;
  final String uri;
  final String relativePath;
  final int? size;
  final String? series;

  String get extension => importExtensionOf(name);

  bool get isSupported => bookFormatFromExtension(extension) != null;
}

class FolderListing {
  const FolderListing({
    required this.name,
    required this.entries,
    this.truncated = false,
  });

  factory FolderListing.fromMap(Map<Object?, Object?> map) {
    final List<FolderEntry> entries = <FolderEntry>[];
    final Object? rawEntries = map['entries'];
    if (rawEntries is List) {
      for (final Object? raw in rawEntries) {
        if (raw is Map) {
          entries.add(FolderEntry.fromMap(Map<Object?, Object?>.from(raw)));
        }
      }
    }
    return FolderListing(
      name: (map['name'] as String?)?.trim() ?? '',
      entries: entries,
      truncated: map['truncated'] == true,
    );
  }

  final String name;
  final List<FolderEntry> entries;
  final bool truncated;

  int get totalBytes => entries.fold<int>(
    0,
    (int total, FolderEntry entry) => total + (entry.size ?? 0),
  );
}

class FolderAccessException implements Exception {
  const FolderAccessException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NativeBridge {
  NativeBridge._();

  static const MethodChannel _channel = MethodChannel('tomo/native');

  static Future<RarReport> extractRar({
    required String path,
    required String destination,
  }) async {
    try {
      final dynamic result = await _channel.invokeMethod<dynamic>(
        'extractRar',
        <String, dynamic>{'path': path, 'destination': destination},
      );
      if (result is Map) {
        return RarReport.fromMap(Map<Object?, Object?>.from(result));
      }
      return const RarReport();
    } on PlatformException catch (error) {
      final String message = error.message?.trim().isNotEmpty == true
          ? error.message!.trim()
          : 'No se pudo extraer el archivo RAR.';
      throw RarExtractionException(
        message,
        report: _reportFromDetails(error.details),
      );
    }
  }

  static RarReport? _reportFromDetails(Object? details) {
    if (details is Map) return RarReport.fromMap(details);
    return null;
  }

  static Future<FolderListing> listFolder(String uri) async {
    try {
      final dynamic result = await _channel.invokeMethod<dynamic>(
        'listFolder',
        <String, dynamic>{'uri': uri},
      );
      if (result is Map) {
        return FolderListing.fromMap(Map<Object?, Object?>.from(result));
      }
      return const FolderListing(name: '', entries: <FolderEntry>[]);
    } on PlatformException catch (error) {
      throw FolderAccessException(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'No se pudo leer la carpeta seleccionada.',
      );
    }
  }

  static Future<void> copyDocument({
    required String uri,
    required String destination,
  }) async {
    try {
      await _channel.invokeMethod<bool>('copyDocument', <String, dynamic>{
        'uri': uri,
        'destination': destination,
      });
    } on PlatformException catch (error) {
      throw FolderAccessException(
        error.message?.trim().isNotEmpty == true
            ? error.message!.trim()
            : 'No se pudo copiar el archivo de la carpeta.',
      );
    }
  }

  static Future<void> setKeepScreenOn(bool on) async {
    try {
      await _channel.invokeMethod<bool>('setKeepScreenOn', <String, dynamic>{
        'on': on,
      });
    } catch (_) {}
  }

  static Future<String?> storageDir() async {
    try {
      return await _channel.invokeMethod<String>('getStorageDir');
    } catch (_) {
      return null;
    }
  }
}
