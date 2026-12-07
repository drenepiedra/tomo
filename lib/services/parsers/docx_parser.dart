import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'xml_utils.dart';

Map<String, dynamic> parseDocxMetadata(String sourcePath) {
  final Archive archive = ZipDecoder().decodeBytes(
    File(sourcePath).readAsBytesSync(),
    verify: false,
  );
  final Map<String, String?> metadata = _readMetadata(archive);
  return <String, dynamic>{
    'title': metadata['title'],
    'author': metadata['author'],
  };
}

Map<String, dynamic> parseDocxToMap(String sourcePath, String mediaDir) {
  final Archive archive = ZipDecoder().decodeBytes(
    File(sourcePath).readAsBytesSync(),
    verify: false,
  );
  final String? documentText = readEntryText(archive, 'word/document.xml');
  if (documentText == null) {
    throw Exception('DOCX inválido: falta word/document.xml');
  }

  final Map<String, String> relationships = _readRelationships(archive);
  final Map<String, String> media = _extractMedia(archive, mediaDir);

  final XmlDocument document = XmlDocument.parse(sanitizeXml(documentText));
  final XmlElement body =
      firstElementNamed(document, 'body') ?? document.rootElement;
  final List<Map<String, dynamic>> blocks = <Map<String, dynamic>>[];

  void walk(XmlElement element) {
    final String name = element.name.local.toLowerCase();
    if (name == 'p') {
      _parseParagraph(element, relationships, media, blocks);
      return;
    }
    if (name == 'tbl') {
      for (final XmlElement paragraph in elementsNamed(element, 'p')) {
        _parseParagraph(paragraph, relationships, media, blocks);
      }
      return;
    }
    for (final XmlElement child in element.children.whereType<XmlElement>()) {
      walk(child);
    }
  }

  for (final XmlElement child in body.children.whereType<XmlElement>()) {
    walk(child);
  }

  if (blocks.isEmpty) throw Exception('DOCX sin contenido legible');

  final Map<String, String?> metadata = _readMetadata(archive);
  final String chapterTitle = metadata['title'] ?? 'Documento';
  return <String, dynamic>{
    'title': metadata['title'],
    'author': metadata['author'],
    'chapters': <Map<String, dynamic>>[
      <String, dynamic>{'title': chapterTitle, 'blocks': blocks},
    ],
  };
}

void _parseParagraph(
  XmlElement paragraph,
  Map<String, String> relationships,
  Map<String, String> media,
  List<Map<String, dynamic>> blocks,
) {
  final String style = _paragraphStyle(paragraph).toLowerCase();
  final int? outline = _outlineLevel(paragraph);
  final String type = _headingType(style, outline) ?? 'paragraph';

  final List<_DocxRun> runs = <_DocxRun>[];
  for (final XmlElement run in elementsNamed(paragraph, 'r')) {
    bool bold = false;
    bool italic = false;
    for (final XmlElement element in elementsNamed(run, 'b')) {
      bold = _isOn(element);
    }
    for (final XmlElement element in elementsNamed(run, 'i')) {
      italic = _isOn(element);
    }
    final StringBuffer buffer = StringBuffer();
    for (final XmlElement text in elementsNamed(run, 't')) {
      buffer.write(textOf(text));
    }
    if (elementsNamed(run, 'br').isNotEmpty ||
        elementsNamed(run, 'tab').isNotEmpty) {
      buffer.write(' ');
    }
    String? image;
    for (final XmlElement blip in elementsNamed(run, 'blip')) {
      final String embed = attributeLocal(blip, 'embed');
      if (embed.isEmpty) continue;
      final String? target = relationships[embed];
      if (target == null) continue;
      image = media[_mediaKey(target)];
    }
    final String text = buffer.toString();
    if (text.isNotEmpty || image != null) {
      runs.add(_DocxRun(text, bold, italic, image));
    }
  }

  final String text = cleanText(runs.map((_DocxRun run) => run.text).join());
  if (text.isNotEmpty) {
    final bool anyBold = runs.any((_DocxRun run) => run.bold);
    final bool allItalic =
        runs.isNotEmpty && runs.every((_DocxRun run) => run.italic);
    blocks.add(<String, dynamic>{
      'type': type,
      'text': text,
      'bold': type != 'paragraph' ? true : anyBold,
      'italic': allItalic,
    });
  }
  for (final _DocxRun run in runs) {
    if (run.image != null) {
      blocks.add(<String, dynamic>{'type': 'image', 'image': run.image});
    }
  }
}

bool _isOn(XmlElement element) {
  final String value = attributeLocal(element, 'val');
  if (value.isEmpty) return true;
  return value != '0' && value.toLowerCase() != 'false' && value != 'off';
}

String _paragraphStyle(XmlElement paragraph) {
  for (final XmlElement properties in elementsNamed(paragraph, 'ppr')) {
    for (final XmlElement style in elementsNamed(properties, 'pstyle')) {
      final String value = attributeLocal(style, 'val');
      if (value.isNotEmpty) return value;
    }
  }
  return '';
}

int? _outlineLevel(XmlElement paragraph) {
  for (final XmlElement properties in elementsNamed(paragraph, 'ppr')) {
    for (final XmlElement level in elementsNamed(properties, 'outlinelvl')) {
      final int? value = int.tryParse(attributeLocal(level, 'val'));
      if (value != null) return value;
    }
  }
  return null;
}

String? _headingType(String style, int? outline) {
  if (style.isNotEmpty) {
    final bool looksLikeHeading =
        style.contains('heading') ||
        style.contains('titulo') ||
        style.contains('ttulo') ||
        style.contains('title');
    if (looksLikeHeading) {
      final RegExpMatch? match = RegExp(r'(\d+)').firstMatch(style);
      final int level = match == null
          ? 1
          : (int.tryParse(match.group(1)!) ?? 1);
      if (level <= 1) return 'h1';
      if (level == 2) return 'h2';
      return 'h3';
    }
  }
  if (outline != null) {
    if (outline <= 0) return 'h1';
    if (outline == 1) return 'h2';
    if (outline == 2) return 'h3';
  }
  return null;
}

Map<String, String> _readRelationships(Archive archive) {
  final Map<String, String> result = <String, String>{};
  final String? text = readEntryText(archive, 'word/_rels/document.xml.rels');
  if (text == null) return result;
  try {
    final XmlDocument document = XmlDocument.parse(sanitizeXml(text));
    for (final XmlElement element in elementsNamed(document, 'relationship')) {
      final String id = element.getAttribute('Id') ?? '';
      final String target = element.getAttribute('Target') ?? '';
      if (id.isNotEmpty && target.isNotEmpty) result[id] = target;
    }
  } catch (_) {}
  return result;
}

String _mediaKey(String target) {
  final String normalized = p.posix.normalize(target.replaceAll('\\', '/'));
  if (normalized.startsWith('word/media/')) return normalized;
  final String prefixed = p.posix.normalize('word/$normalized');
  if (prefixed.startsWith('word/media/')) return prefixed;
  return 'word/media/${p.posix.basename(normalized)}';
}

Map<String, String> _extractMedia(Archive archive, String mediaDir) {
  final Map<String, String> result = <String, String>{};
  final Directory out = Directory(mediaDir)..createSync(recursive: true);
  for (final ArchiveFile file in archive.files) {
    if (!file.isFile) continue;
    final String normalized = file.name.replaceAll('\\', '/');
    if (!normalized.startsWith('word/media/')) continue;
    final List<int>? bytes = readEntryBytes(archive, normalized);
    if (bytes == null) continue;
    final String fileName = p.posix.basename(normalized);
    final File target = File(p.join(out.path, fileName));
    target.writeAsBytesSync(bytes, flush: true);
    result[normalized] = target.path;
  }
  return result;
}

Map<String, String?> _readMetadata(Archive archive) {
  String? title;
  String? author;
  final String? text = readEntryText(archive, 'docProps/core.xml');
  if (text != null) {
    try {
      final XmlDocument document = XmlDocument.parse(sanitizeXml(text));
      for (final XmlElement element in elementsNamed(document, 'title')) {
        final String value = cleanText(textOf(element));
        if (value.isNotEmpty) {
          title = value;
          break;
        }
      }
      for (final XmlElement element in elementsNamed(document, 'creator')) {
        final String value = cleanText(textOf(element));
        if (value.isNotEmpty) {
          author = value;
          break;
        }
      }
    } catch (_) {}
  }
  return <String, String?>{'title': title, 'author': author};
}

class _DocxRun {
  const _DocxRun(this.text, this.bold, this.italic, this.image);

  final String text;
  final bool bold;
  final bool italic;
  final String? image;
}
