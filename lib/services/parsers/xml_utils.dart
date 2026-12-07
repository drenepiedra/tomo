import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

const Set<String> _imageExtensions = <String>{
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.gif',
  '.bmp',
};

bool isImageFileName(String name) =>
    _imageExtensions.contains(p.extension(name).toLowerCase());

ArchiveFile? archiveFile(Archive archive, String name) {
  final String target = _normalizeEntry(name);
  for (final ArchiveFile file in archive.files) {
    if (_normalizeEntry(file.name) == target) return file;
  }
  return null;
}

String _normalizeEntry(String name) {
  String normalized = name.replaceAll('\\', '/');
  normalized = p.posix.normalize(normalized);
  while (normalized.startsWith('./')) {
    normalized = normalized.substring(2);
  }
  if (normalized.startsWith('/')) normalized = normalized.substring(1);
  return normalized;
}

String? readEntryText(Archive archive, String name) {
  final ArchiveFile? file = archiveFile(archive, name);
  if (file == null || !file.isFile) return null;
  final dynamic content = file.content;
  if (content is! List<int>) return null;
  return utf8.decode(content, allowMalformed: true);
}

List<int>? readEntryBytes(Archive archive, String name) {
  final ArchiveFile? file = archiveFile(archive, name);
  if (file == null || !file.isFile) return null;
  final dynamic content = file.content;
  if (content is List<int>) return content;
  return null;
}

String sanitizeXml(String input) {
  String text = input;
  if (text.startsWith('\ufeff')) text = text.substring(1);
  text = text.replaceAll(RegExp(r'<!DOCTYPE[^>]*>', caseSensitive: false), '');
  const Map<String, String> entities = <String, String>{
    'nbsp': ' ',
    'mdash': '—',
    'ndash': '–',
    'hellip': '…',
    'lsquo': '‘',
    'rsquo': '’',
    'sbquo': '‚',
    'ldquo': '“',
    'rdquo': '”',
    'bdquo': '„',
    'laquo': '«',
    'raquo': '»',
    'copy': '©',
    'reg': '®',
    'trade': '™',
    'deg': '°',
    'middot': '·',
    'bull': '•',
    'eacute': 'é',
    'aacute': 'á',
    'iacute': 'í',
    'oacute': 'ó',
    'uacute': 'ú',
    'ntilde': 'ñ',
    'uuml': 'ü',
    'Eacute': 'É',
    'Ntilde': 'Ñ',
    'iquest': '¿',
    'iexcl': '¡',
    'shy': '',
  };
  text = text.replaceAllMapped(RegExp(r'&([a-zA-Z][a-zA-Z0-9]+);'), (
    Match match,
  ) {
    final String name = match.group(1)!;
    final String? value = entities[name];
    return value ?? match.group(0)!;
  });
  return text;
}

Iterable<XmlElement> elementsNamed(XmlNode node, String localName) {
  final String target = localName.toLowerCase();
  return node.descendants.whereType<XmlElement>().where(
    (XmlElement element) => element.name.local.toLowerCase() == target,
  );
}

XmlElement? firstElementNamed(XmlNode node, String localName) {
  for (final XmlElement element in elementsNamed(node, localName)) {
    return element;
  }
  return null;
}

String textOf(XmlNode node) {
  final StringBuffer buffer = StringBuffer();
  void collect(XmlNode current) {
    if (current is XmlText) {
      buffer.write(current.value);
      return;
    }
    if (current is XmlElement) {
      final String name = current.name.local.toLowerCase();
      if (name == 'script' || name == 'style') return;
      if (name == 'br') {
        buffer.write(' ');
        return;
      }
      for (final XmlNode child in current.children) {
        collect(child);
      }
    }
  }

  collect(node);
  return buffer.toString();
}

String cleanText(String input) {
  return input
      .replaceAll('\u00a0', ' ')
      .replaceAll('\r', ' ')
      .replaceAll('\n', ' ')
      .replaceAll('\t', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

String resolvePath(String baseFile, String href) {
  String clean = href;
  final int hash = clean.indexOf('#');
  if (hash >= 0) clean = clean.substring(0, hash);
  final int query = clean.indexOf('?');
  if (query >= 0) clean = clean.substring(0, query);
  clean = clean.replaceAll('\\', '/');
  try {
    clean = Uri.decodeComponent(clean);
  } catch (_) {}
  if (clean.startsWith('/')) return _normalizeEntry(clean);
  final String baseDir = p.posix.dirname(baseFile);
  final String joined = p.posix.normalize(
    baseDir == '.' ? clean : '$baseDir/$clean',
  );
  return _normalizeEntry(joined);
}

String safeRelativePath(String name) {
  final List<String> parts = <String>[];
  for (final String part in name.replaceAll('\\', '/').split('/')) {
    if (part.isEmpty || part == '.') continue;
    if (part == '..') {
      if (parts.isNotEmpty) parts.removeLast();
      continue;
    }
    parts.add(part);
  }
  if (parts.isEmpty) return 'file';
  return parts.join('/');
}

String attributeLocal(XmlElement element, String localName) {
  final String target = localName.toLowerCase();
  for (final XmlAttribute attribute in element.attributes) {
    if (attribute.name.local.toLowerCase() == target) return attribute.value;
  }
  return '';
}
