import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

import 'native_bridge.dart';

const Set<String> _imageExtensions = <String>{
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.gif',
  '.bmp',
};

bool isImagePath(String path) =>
    _imageExtensions.contains(p.extension(path).toLowerCase());

String _pageFileName(int index, String extension) =>
    '${index.toString().padLeft(5, '0')}$extension';

enum ComicContainer { zip, rar, unknown }

ComicContainer detectComicContainer(String path) {
  try {
    final RandomAccessFile handle = File(path).openSync();
    try {
      final List<int> header = handle.readSync(8);
      if (header.length >= 2 && header[0] == 0x50 && header[1] == 0x4B) {
        return ComicContainer.zip;
      }
      if (header.length >= 7 &&
          header[0] == 0x52 && // R
          header[1] == 0x61 && // a
          header[2] == 0x72 && // r
          header[3] == 0x21 && // !
          header[4] == 0x1A &&
          header[5] == 0x07) {
        return ComicContainer.rar;
      }
      if (header.length >= 4 &&
          header[0] == 0x52 &&
          header[1] == 0x45 &&
          header[2] == 0x7E &&
          header[3] == 0x5E) {
        return ComicContainer.rar;
      }
    } finally {
      handle.closeSync();
    }
  } catch (_) {}
  return ComicContainer.unknown;
}

int extractCbzSync(String source, String destination) {
  final InputFileStream input = InputFileStream(source);
  try {
    final Archive archive = ZipDecoder().decodeBuffer(input);
    final List<ArchiveFile> entries =
        archive.files
            .where((ArchiveFile file) => file.isFile && isImagePath(file.name))
            .toList()
          ..sort(
            (ArchiveFile a, ArchiveFile b) => naturalCompare(a.name, b.name),
          );
    final Directory target = Directory(destination)
      ..createSync(recursive: true);
    int written = 0;
    for (final ArchiveFile file in entries) {
      final dynamic content = file.content;
      if (content is! List<int>) continue;
      final String extension = p.extension(file.name).toLowerCase();
      final File out = File(
        p.join(target.path, _pageFileName(written, extension)),
      );
      out.writeAsBytesSync(content, flush: true);
      written++;
    }
    return written;
  } finally {
    try {
      input.closeSync();
    } catch (_) {}
  }
}

int normalizeExtractedRarSync(String rawDirectory, String destination) {
  final Directory raw = Directory(rawDirectory);
  final List<File> images = <File>[];
  if (raw.existsSync()) {
    for (final FileSystemEntity entity in raw.listSync(recursive: true)) {
      if (entity is File && isImagePath(entity.path)) {
        images.add(entity);
      }
    }
  }
  images.sort((File a, File b) => naturalCompare(a.path, b.path));
  final Directory target = Directory(destination)..createSync(recursive: true);
  int written = 0;
  for (final File image in images) {
    final String extension = p.extension(image.path).toLowerCase();
    image.copySync(p.join(target.path, _pageFileName(written, extension)));
    written++;
  }
  return written;
}

int naturalCompare(String a, String b) {
  final RegExp chunk = RegExp(r'\d+|\D+');
  final List<String> left = chunk
      .allMatches(a.toLowerCase())
      .map((RegExpMatch match) => match.group(0)!)
      .toList();
  final List<String> right = chunk
      .allMatches(b.toLowerCase())
      .map((RegExpMatch match) => match.group(0)!)
      .toList();
  final int shared = left.length < right.length ? left.length : right.length;
  for (int i = 0; i < shared; i++) {
    final String x = left[i];
    final String y = right[i];
    final int? xNumber = int.tryParse(x);
    final int? yNumber = int.tryParse(y);
    if (xNumber != null && yNumber != null) {
      if (xNumber != yNumber) return xNumber.compareTo(yNumber);
    } else {
      final int comparison = x.compareTo(y);
      if (comparison != 0) return comparison;
    }
  }
  return a.length.compareTo(b.length);
}

class ComicExtractionException implements Exception {
  const ComicExtractionException(this.message, {this.details});

  final String message;
  final String? details;

  @override
  String toString() {
    final String? extra = details;
    return extra == null || extra.isEmpty ? message : '$message\n$extra';
  }
}

class CbrExtractionResult {
  const CbrExtractionResult({
    required this.pages,
    required this.note,
    this.report,
  });

  final int pages;
  final String note;
  final RarReport? report;
}

class ComicExtractor {
  ComicExtractor._();

  static bool looksLikeZip(String path) =>
      detectComicContainer(path) == ComicContainer.zip;

  static bool looksLikeRar(String path) =>
      detectComicContainer(path) == ComicContainer.rar;

  static Future<int> extractCbz({
    required String source,
    required String destination,
  }) {
    return Isolate.run(() => extractCbzSync(source, destination));
  }

  static Future<CbrExtractionResult> _extractRar({
    required String source,
    required String destination,
    required String rawDestination,
  }) async {
    final RarReport report = await NativeBridge.extractRar(
      path: source,
      destination: rawDestination,
    );
    int pages;
    try {
      pages = await Isolate.run(
        () => normalizeExtractedRarSync(rawDestination, destination),
      );
    } finally {
      try {
        final Directory raw = Directory(rawDestination);
        if (raw.existsSync()) raw.deleteSync(recursive: true);
      } catch (_) {}
    }
    if (pages <= 0) {
      throw ComicExtractionException(
        'El RAR se abrió, pero no se encontró ninguna imagen compatible.',
        details: report.technicalDetails,
      );
    }
    return CbrExtractionResult(
      pages: pages,
      note: report.withPages(pages),
      report: report,
    );
  }

  static Future<CbrExtractionResult> extractRarFile({
    required String source,
    required String destination,
    required String rawDestination,
  }) {
    return _extractRar(
      source: source,
      destination: destination,
      rawDestination: rawDestination,
    );
  }

  static Future<CbrExtractionResult> extractCbr({
    required String source,
    required String destination,
    required String rawDestination,
  }) async {
    final ComicContainer container = detectComicContainer(source);
    if (container == ComicContainer.zip) {
      final int pages = await extractCbz(
        source: source,
        destination: destination,
      );
      return CbrExtractionResult(
        pages: pages,
        note:
            'ZIP dentro de .cbr · $pages ${pages == 1 ? 'página' : 'páginas'}',
      );
    }
    if (container != ComicContainer.rar) {
      throw const ComicExtractionException(
        'El archivo .cbr no es un RAR ni un ZIP válido. Revisa que la descarga haya terminado y que no sea un 7z u otro formato.',
      );
    }
    return _extractRar(
      source: source,
      destination: destination,
      rawDestination: rawDestination,
    );
  }

  static List<File> listPages(String directory) {
    final Directory dir = Directory(directory);
    if (!dir.existsSync()) return const <File>[];
    final List<File> pages =
        dir
            .listSync()
            .whereType<File>()
            .where((File file) => isImagePath(file.path))
            .toList()
          ..sort((File a, File b) => naturalCompare(a.path, b.path));
    return pages;
  }

  static String? firstPage(String directory) {
    final List<File> pages = listPages(directory);
    return pages.isEmpty ? null : pages.first.path;
  }
}
