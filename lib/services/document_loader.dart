import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../models/book.dart';
import '../models/document_content.dart';
import 'parsers/docx_parser.dart';
import 'parsers/epub_parser.dart';

class DocumentLoader {
  DocumentLoader._();

  static Future<DocumentContent> load(Book book) async {
    final String source = book.sourcePath;
    final String dir = book.dir;
    final bool isEpub = book.format == BookFormat.epub;
    final Map<String, dynamic> map = await Isolate.run(() {
      if (isEpub) {
        return parseEpubToMap(source, p.join(dir, 'epub'));
      }
      return parseDocxToMap(source, p.join(dir, 'media'));
    });
    final DocumentContent content = _contentFromMap(map);
    if (content.chapters.isEmpty) {
      throw Exception('El documento no tiene contenido legible');
    }
    return content;
  }

  static Future<Map<String, dynamic>> loadEpubMetadata(
    String sourcePath,
    String workDir,
  ) {
    return Isolate.run(
      () => parseEpubToMap(sourcePath, workDir, metadataOnly: true),
    );
  }

  static Future<Map<String, dynamic>> loadDocxMetadata(String sourcePath) {
    return Isolate.run(() => parseDocxMetadata(sourcePath));
  }

  static DocumentContent _contentFromMap(Map<String, dynamic> map) {
    final List<dynamic> rawChapters =
        (map['chapters'] as List<dynamic>?) ?? const <dynamic>[];
    final List<Chapter> chapters = <Chapter>[];
    for (final dynamic raw in rawChapters) {
      final Map<String, dynamic> chapter = Map<String, dynamic>.from(
        raw as Map,
      );
      final List<dynamic> rawBlocks =
          (chapter['blocks'] as List<dynamic>?) ?? const <dynamic>[];
      final List<DocBlock> blocks = rawBlocks
          .map((dynamic block) => DocBlock.fromMap(block as Map))
          .toList();
      chapters.add(
        Chapter(
          title: chapter['title'] as String? ?? 'Sin título',
          blocks: blocks,
        ),
      );
    }
    return DocumentContent(
      chapters: chapters,
      title: map['title'] as String?,
      author: map['author'] as String?,
      coverPath: map['cover'] as String?,
    );
  }
}
