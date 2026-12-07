import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tomo/services/comic_extractor.dart';
import 'package:tomo/services/parsers/docx_parser.dart';
import 'package:tomo/services/parsers/epub_parser.dart';

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

List<int> _zip(Map<String, List<int>> entries) {
  final Archive archive = Archive();
  for (final MapEntry<String, List<int>> entry in entries.entries) {
    archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
  }
  return ZipEncoder().encode(archive)!;
}

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('tomo_test');
  });

  tearDown(() async {
    try {
      if (await temp.exists()) await temp.delete(recursive: true);
    } catch (_) {}
  });

  test('extrae CBZ en orden natural', () async {
    final String source = p.join(temp.path, 'comic.cbz');
    final String destination = p.join(temp.path, 'pages');
    await File(source).writeAsBytes(
      _zip(<String, List<int>>{
        'page10.png': _png,
        'page1.png': _png,
        'page2.png': _png,
        'readme.txt': utf8.encode('ignorar'),
      }),
    );

    final int count = extractCbzSync(source, destination);
    expect(count, 3);

    final List<File> pages = ComicExtractor.listPages(destination);
    expect(pages.length, 3);
    expect(p.basename(pages[0].path), '00000.png');
    expect(p.basename(pages[1].path), '00001.png');
    expect(p.basename(pages[2].path), '00002.png');
  });

  test('interpreta un EPUB mínimo con índice y portada', () {
    final String source = p.join(temp.path, 'libro.epub');
    File(source).writeAsBytesSync(
      _zip(<String, List<int>>{
        'META-INF/container.xml': utf8.encode(
          '<?xml version="1.0"?>'
          '<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0">'
          '<rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>'
          '</container>',
        ),
        'OEBPS/content.opf': utf8.encode(
          '<?xml version="1.0" encoding="utf-8"?>'
          '<package xmlns="http://www.idpf.org/2007/opf" version="3.0">'
          '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">'
          '<dc:title>Mi Libro</dc:title><dc:creator>Autora</dc:creator>'
          '</metadata>'
          '<manifest>'
          '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>'
          '<item id="ch1" href="chapter1.xhtml" media-type="application/xhtml+xml"/>'
          '<item id="cover" href="cover.png" media-type="image/png" properties="cover-image"/>'
          '</manifest>'
          '<spine><itemref idref="ch1"/></spine>'
          '</package>',
        ),
        'OEBPS/nav.xhtml': utf8.encode(
          '<?xml version="1.0" encoding="utf-8"?>'
          '<html xmlns="http://www.w3.org/1999/xhtml"><body><nav><ol>'
          '<li><a href="chapter1.xhtml">Capítulo Uno</a></li>'
          '</ol></nav></body></html>',
        ),
        'OEBPS/chapter1.xhtml': utf8.encode(
          '<?xml version="1.0" encoding="utf-8"?>'
          '<html xmlns="http://www.w3.org/1999/xhtml"><body>'
          '<h1>Capítulo Uno</h1>'
          '<p>Hola <em>mundo</em>.</p>'
          '<p>Segundo párrafo.</p>'
          '<p><img src="cover.png" alt="portada"/></p>'
          '</body></html>',
        ),
        'OEBPS/cover.png': _png,
      }),
    );

    final Map<String, dynamic> map = parseEpubToMap(
      source,
      p.join(temp.path, 'epub'),
    );
    expect(map['title'], 'Mi Libro');
    expect(map['author'], 'Autora');
    expect(map['cover'], isNotNull);

    final List<dynamic> chapters = map['chapters'] as List<dynamic>;
    expect(chapters.length, 1);
    final Map<String, dynamic> chapter = Map<String, dynamic>.from(
      chapters.first as Map,
    );
    expect(chapter['title'], 'Capítulo Uno');

    final List<dynamic> blocks = chapter['blocks'] as List<dynamic>;
    expect(
      blocks.where((dynamic block) => (block as Map)['type'] == 'h1').length,
      1,
    );
    expect(
      blocks.where((dynamic block) => (block as Map)['type'] == 'image').length,
      1,
    );
    expect(
      blocks.any((dynamic block) => (block as Map)['text'] == 'Hola mundo.'),
      isTrue,
    );
  });

  test('interpreta un DOCX mínimo con estilos e imágenes', () {
    final String source = p.join(temp.path, 'documento.docx');
    File(source).writeAsBytesSync(
      _zip(<String, List<int>>{
        'word/document.xml': utf8.encode(
          '<?xml version="1.0" encoding="utf-8"?>'
          '<w:document '
          'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
          'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
          '<w:body>'
          '<w:p><w:pPr><w:pStyle w:val="Heading1"/></w:pPr>'
          '<w:r><w:t>Título</w:t></w:r></w:p>'
          '<w:p><w:r><w:t>Hola </w:t></w:r>'
          '<w:r><w:rPr><w:b/></w:rPr><w:t>mundo</w:t></w:r></w:p>'
          '<w:p><w:r><w:drawing><a:blip r:embed="rId1"/></w:drawing></w:r></w:p>'
          '</w:body></w:document>',
        ),
        'word/_rels/document.xml.rels': utf8.encode(
          '<?xml version="1.0" encoding="utf-8"?>'
          '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/image1.png"/>'
          '</Relationships>',
        ),
        'word/media/image1.png': _png,
        'docProps/core.xml': utf8.encode(
          '<?xml version="1.0" encoding="utf-8"?>'
          '<cp:coreProperties '
          'xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
          'xmlns:dc="http://purl.org/dc/elements/1.1/">'
          '<dc:title>Doc Prueba</dc:title><dc:creator>Daniel</dc:creator>'
          '</cp:coreProperties>',
        ),
      }),
    );

    final Map<String, dynamic> map = parseDocxToMap(
      source,
      p.join(temp.path, 'media'),
    );
    expect(map['title'], 'Doc Prueba');
    expect(map['author'], 'Daniel');

    final List<dynamic> chapters = map['chapters'] as List<dynamic>;
    final List<dynamic> blocks =
        (chapters.first as Map)['blocks'] as List<dynamic>;
    expect((blocks.first as Map)['type'], 'h1');
    expect(
      blocks.any((dynamic block) => (block as Map)['type'] == 'image'),
      isTrue,
    );
    expect(
      blocks.any((dynamic block) => (block as Map)['text'] == 'Hola mundo'),
      isTrue,
    );
  });
}
