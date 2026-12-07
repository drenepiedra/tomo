import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:tomo/models/book.dart';
import 'package:tomo/models/import_candidate.dart';
import 'package:tomo/models/library_collection.dart';
import 'package:tomo/models/reader_settings.dart';
import 'package:tomo/state/app_state.dart';
import 'package:tomo/services/comic_extractor.dart';
import 'package:tomo/services/native_bridge.dart';

void main() {
  test('deriva la extensión del nombre cuando la ruta no la tiene', () {
    final ImportCandidate candidate = ImportCandidate(
      path: '/cache/tomo_123',
      name: 'Naruto 01.cbr',
      extension: 'CBR',
      size: 1024,
    );

    expect(candidate.normalizedExtension, 'cbr');
    expect(candidate.isSupported, isTrue);
    expect(candidate.titleSource, 'Naruto 01');
    expect(candidate.sizeLabel, '1.0 KB');
  });

  test('usa la extensión de respaldo cuando el nombre no tiene extensión', () {
    expect(
      importExtensionOf('tomo_import_123', fallbackExtension: '.CBR'),
      'cbr',
    );
    expect(importExtensionOf('Naruto.CBZ'), 'cbz');
    expect(importExtensionOf('archivo sin extension'), '');
  });

  test('rechaza extensiones que no son de Tomo', () {
    final ImportCandidate candidate = ImportCandidate(
      path: '/cache/archivo.rar',
      name: 'archivo.rar',
      extension: 'rar',
    );

    expect(candidate.isSupported, isFalse);
    expect(unsupportedImportMessage(<String>['archivo.rar']), contains('CBR'));
  });

  test(
    'ImportCandidate.fromPath lee el nombre y el tamaño del archivo',
    () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'tomo_candidate',
      );
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final File file = File(p.join(dir.path, 'Naruto 01.cbr'));
      await file.writeAsBytes(<int>[1, 2, 3, 4]);

      final ImportCandidate candidate = ImportCandidate.fromPath(file.path);
      expect(candidate.name, 'Naruto 01.cbr');
      expect(candidate.normalizedExtension, 'cbr');
      expect(candidate.size, 4);
    },
  );

  test('detecta RAR por la cabecera aunque el archivo se llame .cbr', () async {
    final Directory dir = await Directory.systemTemp.createTemp(
      'tomo_rar_magic',
    );
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final File rar = File(p.join(dir.path, 'Naruto.cbr'));
    await rar.writeAsBytes(<int>[
      0x52,
      0x61,
      0x72,
      0x21,
      0x1A,
      0x07,
      0x01,
      0x00,
    ]);
    final File zip = File(p.join(dir.path, 'Otro.cbr'));
    await zip.writeAsBytes(<int>[0x50, 0x4B, 0x03, 0x04]);
    final File unknown = File(p.join(dir.path, 'Roto.cbr'));
    await unknown.writeAsBytes(<int>[0x00, 0x01, 0x02, 0x03]);

    expect(detectComicContainer(rar.path), ComicContainer.rar);
    expect(ComicExtractor.looksLikeRar(rar.path), isTrue);
    expect(detectComicContainer(zip.path), ComicContainer.zip);
    expect(ComicExtractor.looksLikeZip(zip.path), isTrue);
    expect(detectComicContainer(unknown.path), ComicContainer.unknown);
  });

  test('detecta el tomo y la serie para saltar al siguiente', () {
    final BookSeriesInfo naruto = parseBookSeries(title: 'Naruto Tomo 32');
    expect(naruto.series, 'Naruto');
    expect(naruto.volume, 32);
    expect(naruto.key, 'naruto');

    final BookSeriesInfo onePiece = parseBookSeries(
      title: 'One Piece, Vol. 105',
    );
    expect(onePiece.series, 'One Piece');
    expect(onePiece.volume, 105);

    final BookSeriesInfo numbered = parseBookSeries(
      title: '032',
      series: 'Berserk',
    );
    expect(numbered.series, 'Berserk');
    expect(numbered.volume, 32);

    final BookSeriesInfo mixedFolder = parseBookSeries(
      title: 'Naruto 32',
      series: 'Manga',
    );
    expect(mixedFolder.series, 'Naruto');
    expect(mixedFolder.volume, 32);

    final BookSeriesInfo genericChapter = parseBookSeries(
      title: 'Chapter 32',
      series: 'Naruto',
    );
    expect(genericChapter.series, 'Naruto');
    expect(genericChapter.volume, 32);
  });

  test('Book conserva serie y tomo al guardar y cargar', () {
    final Book book = Book(
      id: '1',
      title: 'Naruto Tomo 32',
      format: BookFormat.cbr,
      dir: '/tmp/1',
      sourcePath: '/tmp/1/source.cbr',
      pagesDir: '/tmp/1/pages',
      pageCount: 10,
      series: 'Naruto',
      volume: 32,
      collectionId: 'col_1',
    );
    final Book restored = Book.fromJson(book.toJson());
    expect(restored.series, 'Naruto');
    expect(restored.volume, 32);
    expect(restored.collectionId, 'col_1');
  });

  test('encuentra el siguiente tomo de la misma serie', () {
    final AppState app = AppState.instance;
    app.books.clear();
    Book make(String title, int volume) => Book(
      id: title,
      title: title,
      format: BookFormat.cbr,
      dir: '/tmp/$title',
      sourcePath: '/tmp/$title/source.cbr',
      pagesDir: '/tmp/$title/pages',
      pageCount: 10,
      series: 'Naruto',
      volume: volume,
    );
    final Book first = make('Naruto Tomo 31', 31);
    final Book second = make('Naruto Tomo 32', 32);
    final Book third = make('Naruto Tomo 33', 33);
    app.books.addAll(<Book>[third, first, second]);

    expect(app.nextInSeries(second)?.title, 'Naruto Tomo 33');
    expect(app.nextInSeries(third), isNull);
    app.books.clear();
  });

  test('la colección y la vista de biblioteca se guardan', () {
    final LibraryCollection collection = LibraryCollection(
      id: 'col_1',
      name: 'Naruto',
      addedAt: 1234,
      sourceUri: 'content://tree/naruto',
    );
    final LibraryCollection restored = LibraryCollection.fromJson(
      collection.toJson(),
    );
    expect(restored.name, 'Naruto');
    expect(restored.sourceUri, 'content://tree/naruto');

    final ReaderSettings settings = ReaderSettings.defaults().copyWith(
      libraryView: 1,
    );
    final ReaderSettings restoredSettings = ReaderSettings.fromJson(
      settings.toJson(),
    );
    expect(restoredSettings.libraryView, 1);
    expect(restoredSettings.libraryAsList, isTrue);
  });

  test('una carpeta SAF conserva nombre, serie y tamaño', () {
    final FolderListing listing = FolderListing.fromMap(<Object?, Object?>{
      'name': 'Naruto',
      'truncated': false,
      'entries': <Object?>[
        <Object?, Object?>{
          'name': 'Naruto Tomo 32.cbr',
          'uri': 'content://doc/32',
          'relativePath': 'Naruto Tomo 32.cbr',
          'size': 1024,
          'series': 'Naruto',
        },
        <Object?, Object?>{
          'name': 'Naruto Tomo 33.cbr',
          'uri': 'content://doc/33',
          'relativePath': 'Naruto Tomo 33.cbr',
          'size': 2048,
          'series': 'Naruto',
        },
      ],
    });
    expect(listing.name, 'Naruto');
    expect(listing.entries.length, 2);
    expect(listing.entries.first.extension, 'cbr');
    expect(listing.entries.first.series, 'Naruto');
    expect(listing.totalBytes, 3072);
  });

  test('el diagnóstico RAR incluye formato, entradas e imágenes', () {
    final RarReport report = RarReport.fromMap(<Object?, Object?>{
      'format': 'RAR5',
      'solid': true,
      'entries': 210,
      'imageEntries': 208,
      'freeSpaceBytes': 1073741824,
    });

    expect(report.summary, contains('RAR5'));
    expect(report.summary, contains('210 entradas'));
    expect(report.summary, contains('208 imágenes'));
    expect(report.summary, contains('sólido'));
    expect(report.withPages(208), contains('208 páginas'));
  });

  test('un error nativo conserva el diagnóstico para mostrarlo', () {
    const RarReport report = RarReport(
      format: 'RAR5',
      entries: 4,
      imageEntries: 0,
      freeSpaceBytes: 2048,
    );
    const RarExtractionException error = RarExtractionException(
      'El RAR no contiene imágenes compatibles.',
      report: report,
    );

    expect(error.toString(), contains('El RAR no contiene imágenes'));
    expect(error.toString(), contains('RAR5'));
    expect(error.toString(), contains('0 imágenes'));
  });
}
