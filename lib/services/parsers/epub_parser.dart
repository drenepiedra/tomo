import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'xml_utils.dart';

Map<String, dynamic> parseEpubToMap(
  String sourcePath,
  String workDir, {
  bool metadataOnly = false,
}) {
  final List<int> bytes = File(sourcePath).readAsBytesSync();
  final Archive archive = ZipDecoder().decodeBytes(bytes, verify: false);
  final Directory outDir = Directory(workDir)..createSync(recursive: true);

  final Map<String, String> extracted = <String, String>{};

  String? extractEntry(String name) {
    final String? cached = extracted[name];
    if (cached != null) return cached;
    final List<int>? data = readEntryBytes(archive, name);
    if (data == null) return null;
    final File out = File(p.join(outDir.path, safeRelativePath(name)));
    out.parent.createSync(recursive: true);
    out.writeAsBytesSync(data, flush: true);
    extracted[name] = out.path;
    return out.path;
  }

  final String? containerText = readEntryText(
    archive,
    'META-INF/container.xml',
  );
  String opfPath = '';
  if (containerText != null) {
    try {
      final XmlDocument container = XmlDocument.parse(
        sanitizeXml(containerText),
      );
      for (final XmlElement element in elementsNamed(container, 'rootfile')) {
        final String? fullPath = element.getAttribute('full-path');
        if (fullPath != null && fullPath.isNotEmpty) {
          opfPath = fullPath;
          break;
        }
      }
    } catch (_) {}
  }
  if (opfPath.isEmpty && archiveFile(archive, 'content.opf') != null) {
    opfPath = 'content.opf';
  }
  final String? opfText = opfPath.isEmpty
      ? null
      : readEntryText(archive, opfPath);
  if (opfText == null) {
    throw Exception('EPUB inválido: no se encontró el paquete OPF');
  }

  final XmlDocument opf = XmlDocument.parse(sanitizeXml(opfText));

  String? title;
  String? author;
  for (final XmlElement element in elementsNamed(opf, 'title')) {
    final String value = cleanText(textOf(element));
    if (value.isNotEmpty) {
      title = value;
      break;
    }
  }
  for (final XmlElement element in elementsNamed(opf, 'creator')) {
    final String value = cleanText(textOf(element));
    if (value.isNotEmpty) {
      author = value;
      break;
    }
  }

  final Map<String, Map<String, String>> manifest =
      <String, Map<String, String>>{};
  for (final XmlElement element in elementsNamed(opf, 'item')) {
    final String id = element.getAttribute('id') ?? '';
    if (id.isEmpty) continue;
    manifest[id] = <String, String>{
      'href': element.getAttribute('href') ?? '',
      'type': (element.getAttribute('media-type') ?? '').toLowerCase(),
      'props': (element.getAttribute('properties') ?? '').toLowerCase(),
    };
  }

  final List<String> spine = <String>[];
  for (final XmlElement element in elementsNamed(opf, 'itemref')) {
    final String? idRef = element.getAttribute('idref');
    if (idRef != null) spine.add(idRef);
  }

  int chapterCount = 0;
  for (final String id in spine) {
    final Map<String, String>? item = manifest[id];
    if (item != null && item['type']!.contains('html')) chapterCount++;
  }

  String? cover;
  for (final Map<String, String> item in manifest.values) {
    if (item['props']!.contains('cover-image')) {
      cover = resolvePath(opfPath, item['href']!);
      break;
    }
  }
  if (cover == null) {
    String? coverId;
    for (final XmlElement element in elementsNamed(opf, 'meta')) {
      if ((element.getAttribute('name') ?? '').toLowerCase() == 'cover') {
        coverId = element.getAttribute('content');
        break;
      }
    }
    final Map<String, String>? coverItem = coverId == null
        ? null
        : manifest[coverId];
    if (coverItem != null) cover = resolvePath(opfPath, coverItem['href']!);
  }
  cover ??= _findCoverEntry(archive);
  String? coverPath;
  if (cover != null && !cover.toLowerCase().endsWith('.svg')) {
    coverPath = extractEntry(cover);
  }

  if (metadataOnly) {
    return <String, dynamic>{
      'title': title,
      'author': author,
      'cover': coverPath,
      'chapterCount': chapterCount,
      'chapters': <dynamic>[],
    };
  }

  final Map<String, String> tocTitles = <String, String>{};

  String? navHref;
  for (final Map<String, String> item in manifest.values) {
    if (item['props']!.contains('nav')) {
      navHref = item['href'];
      break;
    }
  }
  if (navHref != null) {
    final String navPath = resolvePath(opfPath, navHref);
    final String? navText = readEntryText(archive, navPath);
    if (navText != null) {
      try {
        final XmlDocument navDoc = XmlDocument.parse(sanitizeXml(navText));
        for (final XmlElement link in elementsNamed(navDoc, 'a')) {
          final String href = link.getAttribute('href') ?? '';
          final String value = cleanText(textOf(link));
          if (href.isEmpty || value.isEmpty) continue;
          tocTitles.putIfAbsent(resolvePath(navPath, href), () => value);
        }
      } catch (_) {}
    }
  }

  String? ncxPath;
  for (final XmlElement spineElement in elementsNamed(opf, 'spine')) {
    final String? toc = spineElement.getAttribute('toc');
    final Map<String, String>? ncxItem = toc == null ? null : manifest[toc];
    if (ncxItem != null) ncxPath = resolvePath(opfPath, ncxItem['href']!);
  }
  if (ncxPath != null) {
    final String? ncxText = readEntryText(archive, ncxPath);
    if (ncxText != null) {
      try {
        final XmlDocument ncx = XmlDocument.parse(sanitizeXml(ncxText));
        for (final XmlElement navPoint in elementsNamed(ncx, 'navpoint')) {
          String? label;
          String? src;
          for (final XmlElement text in elementsNamed(navPoint, 'text')) {
            final String value = cleanText(textOf(text));
            if (value.isNotEmpty) {
              label = value;
              break;
            }
          }
          for (final XmlElement content in elementsNamed(navPoint, 'content')) {
            final String? value = content.getAttribute('src');
            if (value != null && value.isNotEmpty) {
              src = value;
              break;
            }
          }
          if (label != null && src != null) {
            tocTitles.putIfAbsent(resolvePath(ncxPath, src), () => label!);
          }
        }
      } catch (_) {}
    }
  }

  final List<Map<String, dynamic>> chapters = <Map<String, dynamic>>[];
  for (final String id in spine) {
    final Map<String, String>? item = manifest[id];
    if (item == null || !item['type']!.contains('html')) continue;
    final String href = resolvePath(opfPath, item['href']!);
    final String? html = readEntryText(archive, href);
    if (html == null) continue;
    final List<Map<String, dynamic>> blocks = _blocksFromXhtml(
      html,
      href,
      extractEntry,
    );
    if (blocks.isEmpty) continue;
    String? heading;
    for (final Map<String, dynamic> block in blocks) {
      if (block['type'] == 'h1' || block['type'] == 'h2') {
        final String value = (block['text'] as String?) ?? '';
        if (value.isNotEmpty) {
          heading = value;
          break;
        }
      }
    }
    final String chapterTitle =
        tocTitles[href] ?? heading ?? 'Capítulo ${chapters.length + 1}';
    chapters.add(<String, dynamic>{'title': chapterTitle, 'blocks': blocks});
  }

  if (chapters.isEmpty) {
    final List<Map<String, dynamic>> blocks = <Map<String, dynamic>>[];
    for (final String id in spine) {
      final Map<String, String>? item = manifest[id];
      if (item == null) continue;
      final String href = resolvePath(opfPath, item['href']!);
      final String? html = readEntryText(archive, href);
      if (html == null) continue;
      blocks.addAll(_blocksFromXhtml(html, href, extractEntry));
    }
    if (blocks.isNotEmpty) {
      chapters.add(<String, dynamic>{
        'title': title ?? 'Documento',
        'blocks': blocks,
      });
    }
  }

  if (chapters.isEmpty) throw Exception('EPUB sin contenido legible');

  return <String, dynamic>{
    'title': title,
    'author': author,
    'cover': coverPath,
    'chapterCount': chapters.length,
    'chapters': chapters,
  };
}

String? _findCoverEntry(Archive archive) {
  for (final ArchiveFile file in archive.files) {
    if (!file.isFile) continue;
    final String lower = file.name.toLowerCase();
    if (!isImageFileName(lower)) continue;
    if (p.posix.basename(lower).contains('cover')) return file.name;
  }
  return null;
}

List<Map<String, dynamic>> _blocksFromXhtml(
  String html,
  String chapterPath,
  String? Function(String) extract,
) {
  final List<Map<String, dynamic>> blocks = <Map<String, dynamic>>[];
  XmlDocument document;
  try {
    document = XmlDocument.parse(sanitizeXml(html));
  } catch (_) {
    return _fallbackBlocks(html);
  }
  final XmlElement body =
      firstElementNamed(document, 'body') ?? document.rootElement;

  void addImage(XmlElement image) {
    String? src = image.getAttribute('src');
    if (src == null || src.isEmpty) {
      for (final XmlAttribute attribute in image.attributes) {
        final String name = attribute.name.local.toLowerCase();
        if (name == 'href') {
          src = attribute.value;
          break;
        }
      }
    }
    if (src == null || src.isEmpty) return;
    final String lower = src.toLowerCase();
    if (lower.startsWith('http://') ||
        lower.startsWith('https://') ||
        lower.startsWith('data:')) {
      return;
    }
    final String resolved = resolvePath(chapterPath, src);
    final String? path = extract(resolved);
    if (path != null) {
      blocks.add(<String, dynamic>{'type': 'image', 'image': path});
    }
  }

  void walk(XmlNode node) {
    if (node is! XmlElement) return;
    final String name = node.name.local.toLowerCase();
    if (name == 'script' ||
        name == 'style' ||
        name == 'head' ||
        name == 'nav') {
      return;
    }
    if (name == 'img' || name == 'image') {
      addImage(node);
      return;
    }
    if (name == 'p' ||
        name == 'h1' ||
        name == 'h2' ||
        name == 'h3' ||
        name == 'h4' ||
        name == 'h5' ||
        name == 'h6' ||
        name == 'li' ||
        name == 'blockquote' ||
        name == 'pre' ||
        name == 'figcaption') {
      final String text = cleanText(textOf(node));
      if (text.isNotEmpty) {
        blocks.add(<String, dynamic>{'type': _blockType(name), 'text': text});
      }
      for (final XmlElement image in elementsNamed(node, 'img')) {
        addImage(image);
      }
      for (final XmlElement image in elementsNamed(node, 'image')) {
        addImage(image);
      }
      return;
    }
    for (final XmlNode child in node.children) {
      walk(child);
    }
  }

  for (final XmlNode child in body.children) {
    walk(child);
  }
  if (blocks.isEmpty) return _fallbackBlocks(html);
  return blocks;
}

String _blockType(String name) {
  switch (name) {
    case 'h1':
      return 'h1';
    case 'h2':
      return 'h2';
    case 'h3':
    case 'h4':
    case 'h5':
    case 'h6':
      return 'h3';
    case 'blockquote':
      return 'quote';
    case 'li':
      return 'listItem';
    default:
      return 'paragraph';
  }
}

List<Map<String, dynamic>> _fallbackBlocks(String html) {
  String text = html.replaceAll(
    RegExp(r'<(script|style)[^>]*>[\s\S]*?</\1>', caseSensitive: false),
    ' ',
  );
  text = text.replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n');
  text = text.replaceAll(
    RegExp(r'</(p|div|h[1-6]|li|tr)>', caseSensitive: false),
    '\n',
  );
  text = text.replaceAll(RegExp(r'<[^>]+>'), ' ');
  final List<Map<String, dynamic>> blocks = <Map<String, dynamic>>[];
  for (final String part in text.split('\n')) {
    final String value = cleanText(part);
    if (value.isNotEmpty) {
      blocks.add(<String, dynamic>{'type': 'paragraph', 'text': value});
    }
  }
  return blocks;
}
