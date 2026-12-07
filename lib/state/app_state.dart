import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:pdfx/pdfx.dart';

import '../models/book.dart';
import '../models/document_content.dart';
import '../models/import_candidate.dart';
import '../models/library_collection.dart';
import '../models/reader_settings.dart';
import '../services/comic_extractor.dart';
import '../services/document_loader.dart';
import '../services/native_bridge.dart';
import '../services/storage_service.dart';

class ImportResult {
  const ImportResult({
    required this.imported,
    required this.failed,
    this.errors = const <String>[],
    this.notes = const <String>[],
  });

  final int imported;
  final int failed;
  final List<String> errors;
  final List<String> notes;
}

class _ImportedBook {
  const _ImportedBook(this.book, [this.note]);

  final Book book;
  final String? note;
}

class AppState extends ChangeNotifier {
  AppState._();

  static final AppState instance = AppState._();

  final StorageService storage = StorageService.instance;
  final List<Book> books = <Book>[];
  final List<LibraryCollection> collections = <LibraryCollection>[];
  final Map<String, DocumentContent> _documents = <String, DocumentContent>{};

  ReaderSettings settings = ReaderSettings.defaults();
  bool ready = false;

  Timer? _saveTimer;
  Future<void> _writeQueue = Future<void>.value();

  Future<void> init() async {
    await storage.init();
    final Map<String, dynamic>? data = await storage.read();
    if (data != null) {
      final List<dynamic> rawBooks =
          (data['books'] as List<dynamic>?) ?? const <dynamic>[];
      for (final dynamic raw in rawBooks) {
        try {
          books.add(Book.fromJson(Map<String, dynamic>.from(raw as Map)));
        } catch (_) {}
      }
      final List<dynamic> rawCollections =
          (data['collections'] as List<dynamic>?) ?? const <dynamic>[];
      for (final dynamic raw in rawCollections) {
        try {
          collections.add(
            LibraryCollection.fromJson(Map<String, dynamic>.from(raw as Map)),
          );
        } catch (_) {}
      }
      final dynamic rawSettings = data['settings'];
      if (rawSettings is Map) {
        try {
          settings = ReaderSettings.fromJson(
            Map<String, dynamic>.from(rawSettings),
          );
        } catch (_) {}
      }
    }
    await _migrateSeriesCollections();
    books.sort((Book a, Book b) => _recency(b).compareTo(_recency(a)));
    ready = true;
    notifyListeners();
  }

  Future<void> _migrateSeriesCollections() async {
    final Map<String, List<Book>> groups = <String, List<Book>>{};
    final Map<String, String> labels = <String, String>{};
    for (final Book book in books) {
      if (book.collectionId != null || !book.format.isComic) continue;
      final BookSeriesInfo info = parseBookSeries(
        title: book.title,
        series: book.series,
        volume: book.volume,
      );
      if (info.key.isEmpty) continue;
      groups.putIfAbsent(info.key, () => <Book>[]).add(book);
      final String label = info.series?.trim().isNotEmpty == true
          ? info.series!.trim()
          : book.title;
      labels.putIfAbsent(info.key, () => label);
    }

    bool changed = false;
    for (final MapEntry<String, List<Book>> entry in groups.entries) {
      if (entry.value.length < 2) continue;
      String name = labels[entry.key] ?? 'Serie';
      LibraryCollection? target;
      for (final LibraryCollection item in collections) {
        if (normalizeSeriesKey(item.name) == entry.key) {
          target = item;
          break;
        }
      }
      if (target == null) {
        target = LibraryCollection(
          id: 'col_${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(9999)}',
          name: name,
          addedAt: entry.value
              .map((Book book) => book.addedAt)
              .reduce((int a, int b) => a < b ? a : b),
        );
        collections.add(target);
      }
      for (final Book book in entry.value) {
        book.collectionId = target.id;
      }
      changed = true;
    }
    if (changed) await save();
  }

  static int _recency(Book book) =>
      book.lastOpened > 0 ? book.lastOpened : book.addedAt;

  Future<void> save() async {
    _saveTimer?.cancel();
    final Map<String, dynamic> snapshot = <String, dynamic>{
      'version': 2,
      'books': books.map((Book book) => book.toJson()).toList(),
      'collections': collections
          .map((LibraryCollection collection) => collection.toJson())
          .toList(),
      'settings': settings.toJson(),
    };
    _writeQueue = _writeQueue.then((_) async {
      try {
        await storage.write(snapshot);
      } catch (_) {}
    });
    await _writeQueue;
  }

  void scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 650), () {
      save();
    });
  }

  Book? get lastRead {
    Book? latest;
    for (final Book book in books) {
      if (book.lastOpened <= 0) continue;
      if (latest == null || book.lastOpened > latest.lastOpened) {
        latest = book;
      }
    }
    if (latest != null && latest.progress >= 0.999 && books.length > 1) {
      Book? other;
      for (final Book book in books) {
        if (book.id == latest.id || book.lastOpened <= 0) continue;
        if (other == null || book.lastOpened > other.lastOpened) {
          other = book;
        }
      }
      if (other != null) return other;
    }
    return latest;
  }

  List<Book> visibleBooks({
    required String query,
    required int filter,
    required int sort,
    bool onlyStandalone = false,
  }) {
    Iterable<Book> result = books;
    if (onlyStandalone) {
      result = result.where((Book book) => book.collectionId == null);
    }
    final String normalized = query.trim().toLowerCase();
    if (normalized.isNotEmpty) {
      result = result.where((Book book) {
        if (book.title.toLowerCase().contains(normalized)) return true;
        final String? author = book.author;
        return author != null && author.toLowerCase().contains(normalized);
      });
    }
    switch (filter) {
      case 1:
        result = result.where(
          (Book book) => book.progress > 0.001 && book.progress < 0.999,
        );
        break;
      case 2:
        result = result.where((Book book) => book.favorite);
        break;
      case 3:
        result = result.where((Book book) => book.format.isComic);
        break;
      case 4:
        result = result.where((Book book) => book.format.isText);
        break;
    }
    final List<Book> list = result.toList();
    switch (sort) {
      case 1:
        list.sort(
          (Book a, Book b) =>
              a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
        break;
      case 2:
        list.sort((Book a, Book b) => b.addedAt.compareTo(a.addedAt));
        break;
      default:
        list.sort((Book a, Book b) => _recency(b).compareTo(_recency(a)));
    }
    return list;
  }

  List<Book> booksInCollection(String collectionId) {
    final List<Book> list = books
        .where((Book book) => book.collectionId == collectionId)
        .toList();
    list.sort((Book a, Book b) {
      final int? volumeA = parseBookSeries(
        title: a.title,
        series: a.series,
        volume: a.volume,
      ).volume;
      final int? volumeB = parseBookSeries(
        title: b.title,
        series: b.series,
        volume: b.volume,
      ).volume;
      if (volumeA != null && volumeB != null && volumeA != volumeB) {
        return volumeA.compareTo(volumeB);
      }
      if (volumeA != null && volumeB == null) return -1;
      if (volumeA == null && volumeB != null) return 1;
      return naturalCompare(a.title, b.title);
    });
    return list;
  }

  Book? collectionLatestBook(LibraryCollection collection) {
    Book? latest;
    for (final Book book in books) {
      if (book.collectionId != collection.id) continue;
      if (latest == null || _recency(book) > _recency(latest)) {
        latest = book;
      }
    }
    return latest;
  }

  List<LibraryCollection> visibleCollections({
    required String query,
    required int filter,
    required int sort,
  }) {
    final String normalized = query.trim().toLowerCase();
    final List<LibraryCollection> list = collections.where((
      LibraryCollection collection,
    ) {
      final List<Book> children = books
          .where((Book book) => book.collectionId == collection.id)
          .toList();
      if (children.isEmpty && normalized.isEmpty) return false;

      bool matchesFilter(Book book) {
        switch (filter) {
          case 1:
            return book.progress > 0.001 && book.progress < 0.999;
          case 2:
            return book.favorite;
          case 3:
            return book.format.isComic;
          case 4:
            return book.format.isText;
          default:
            return true;
        }
      }

      final bool hasFilteredChild = children.any(matchesFilter);
      if (filter != 0 && !hasFilteredChild) return false;
      if (normalized.isEmpty) return children.isNotEmpty;
      final bool nameMatch = collection.name.toLowerCase().contains(normalized);
      final bool childMatch = children.any((Book book) {
        if (book.title.toLowerCase().contains(normalized)) return true;
        final String? author = book.author;
        return author != null && author.toLowerCase().contains(normalized);
      });
      return nameMatch || childMatch;
    }).toList();

    switch (sort) {
      case 1:
        list.sort(
          (LibraryCollection a, LibraryCollection b) =>
              a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
        break;
      case 2:
        list.sort(
          (LibraryCollection a, LibraryCollection b) =>
              b.addedAt.compareTo(a.addedAt),
        );
        break;
      default:
        list.sort((LibraryCollection a, LibraryCollection b) {
          final Book? latestA = collectionLatestBook(a);
          final Book? latestB = collectionLatestBook(b);
          final int recencyA = latestA == null ? a.addedAt : _recency(latestA);
          final int recencyB = latestB == null ? b.addedAt : _recency(latestB);
          return recencyB.compareTo(recencyA);
        });
    }
    return list;
  }

  Future<ImportResult> importPaths(
    List<String> paths, {
    void Function(double progress, String label)? onProgress,
  }) {
    return importCandidates(
      paths.map(ImportCandidate.fromPath).toList(growable: false),
      onProgress: onProgress,
    );
  }

  Future<ImportResult> importCandidates(
    List<ImportCandidate> candidates, {
    void Function(double progress, String label)? onProgress,
    String? collectionName,
    String? collectionSourceUri,
  }) async {
    int imported = 0;
    final List<String> errors = <String>[];
    final List<String> notes = <String>[];

    LibraryCollection? collection;
    bool createdCollection = false;
    final String trimmedCollection = collectionName?.trim() ?? '';
    if (trimmedCollection.isNotEmpty && candidates.isNotEmpty) {
      if (collectionSourceUri != null && collectionSourceUri.isNotEmpty) {
        for (final LibraryCollection item in collections) {
          if (item.sourceUri == collectionSourceUri) {
            collection = item;
            break;
          }
        }
      }
      if (collection == null) {
        final String normalizedCollection = normalizeSeriesKey(
          trimmedCollection,
        );
        for (final LibraryCollection item in collections) {
          if (item.sourceUri == null &&
              normalizeSeriesKey(item.name) == normalizedCollection) {
            collection = item;
            break;
          }
        }
      }
      if (collection == null) {
        collection = LibraryCollection(
          id: 'col_${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(9999)}',
          name: trimmedCollection,
          addedAt: DateTime.now().millisecondsSinceEpoch,
          sourceUri: collectionSourceUri,
        );
        collections.add(collection);
        createdCollection = true;
        notifyListeners();
        await save();
      }
    }

    for (int index = 0; index < candidates.length; index++) {
      final ImportCandidate candidate = candidates[index];
      onProgress?.call(index / candidates.length, candidate.displayName);
      try {
        final _ImportedBook outcome = await _importOne(
          candidate,
          collectionId: collection?.id,
        );
        books.add(outcome.book);
        imported++;
        final String? note = outcome.note;
        if (note != null && note.trim().isNotEmpty) {
          notes.add(
            '${candidate.displayName} · ${candidate.sizeLabel} · ${candidate.originLabel}\n$note',
          );
        }
        notifyListeners();
        await save();
      } catch (error) {
        errors.add(
          '${candidate.displayName} (${candidate.sizeLabel}, ${candidate.originLabel}): ${_message(error)}',
        );
      }
    }
    if (collection != null && createdCollection && imported == 0) {
      final String collectionId = collection.id;
      collections.removeWhere(
        (LibraryCollection item) => item.id == collectionId,
      );
      notifyListeners();
      await save();
    }
    onProgress?.call(1, 'Completado');
    return ImportResult(
      imported: imported,
      failed: errors.length,
      errors: errors,
      notes: notes,
    );
  }

  static String _message(Object error) {
    final String text = error.toString();
    if (text.startsWith('Exception: ')) return text.substring(11);
    return text;
  }

  Future<_ImportedBook> _importOne(
    ImportCandidate candidate, {
    String? collectionId,
  }) async {
    final String extension = candidate.normalizedExtension;
    final BookFormat? format = bookFormatFromExtension(extension);
    if (format == null) {
      throw Exception('Formato no soportado (.$extension)');
    }

    File? temporarySource;
    String sourcePath = candidate.path;
    if (sourcePath.isEmpty && candidate.sourceUri != null) {
      final Directory tempDir = Directory(
        p.join(Directory.systemTemp.path, 'tomo_folder_import'),
      );
      await tempDir.create(recursive: true);
      temporarySource = File(
        p.join(
          tempDir.path,
          'tomo_${DateTime.now().microsecondsSinceEpoch}.$extension',
        ),
      );
      await NativeBridge.copyDocument(
        uri: candidate.sourceUri!,
        destination: temporarySource.path,
      );
      sourcePath = temporarySource.path;
    }

    try {
      final File sourceFile = File(sourcePath);
      if (!await sourceFile.exists()) throw Exception('Archivo no encontrado');
      final int length = await sourceFile.length();
      if (length <= 0) throw Exception('El archivo está vacío');

      final String id =
          '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(9999)}';
      final Directory dir = Directory(storage.newBookDir(id));
      await dir.create(recursive: true);
      final String storedSource = p.join(dir.path, 'source.$extension');

      final String pagesDir = p.join(dir.path, 'pages');
      String? coverPath;
      int pageCount = 0;
      String title = prettyTitle(candidate.titleSource);
      String? author;
      String? note;

      try {
        await sourceFile.copy(storedSource);

        if (format == BookFormat.cbz) {
          if (ComicExtractor.looksLikeRar(storedSource)) {
            final CbrExtractionResult result =
                await ComicExtractor.extractRarFile(
                  source: storedSource,
                  destination: pagesDir,
                  rawDestination: p.join(dir.path, 'raw'),
                );
            pageCount = result.pages;
            note = result.note;
          } else {
            pageCount = await ComicExtractor.extractCbz(
              source: storedSource,
              destination: pagesDir,
            );
          }
          coverPath = await _coverFromPages(pagesDir, dir.path);
        } else if (format == BookFormat.cbr) {
          final CbrExtractionResult result = await ComicExtractor.extractCbr(
            source: storedSource,
            destination: pagesDir,
            rawDestination: p.join(dir.path, 'raw'),
          );
          pageCount = result.pages;
          note = result.note;
          coverPath = await _coverFromPages(pagesDir, dir.path);
        } else if (format == BookFormat.pdf) {
          final (int, String?) info = await _pdfInfo(
            storedSource,
            p.join(dir.path, 'cover.jpg'),
          );
          pageCount = info.$1;
          coverPath = info.$2;
        } else if (format == BookFormat.epub) {
          final Map<String, dynamic> metadata =
              await DocumentLoader.loadEpubMetadata(
                storedSource,
                p.join(dir.path, 'epub'),
              );
          final String? parsedTitle = (metadata['title'] as String?)?.trim();
          if (parsedTitle != null && parsedTitle.isNotEmpty) {
            title = parsedTitle;
          }
          author = (metadata['author'] as String?)?.trim();
          if (author != null && author.isEmpty) author = null;
          coverPath = metadata['cover'] as String?;
          pageCount = (metadata['chapterCount'] as num?)?.toInt() ?? 0;
        } else if (format == BookFormat.docx) {
          final Map<String, dynamic> metadata =
              await DocumentLoader.loadDocxMetadata(storedSource);
          final String? parsedTitle = (metadata['title'] as String?)?.trim();
          if (parsedTitle != null && parsedTitle.isNotEmpty) {
            title = parsedTitle;
          }
          author = (metadata['author'] as String?)?.trim();
          if (author != null && author.isEmpty) author = null;
          pageCount = 1;
        }

        if (pageCount <= 0) {
          throw Exception('No se encontró contenido legible');
        }

        final BookSeriesInfo seriesInfo = parseBookSeries(
          title: title,
          series: candidate.series,
          volume: candidate.volume,
        );

        return _ImportedBook(
          Book(
            id: id,
            title: title,
            author: author,
            format: format,
            dir: dir.path,
            sourcePath: storedSource,
            pagesDir: pagesDir,
            coverPath: coverPath,
            pageCount: pageCount,
            series: seriesInfo.series,
            volume: seriesInfo.volume,
            collectionId: collectionId,
            addedAt: DateTime.now().millisecondsSinceEpoch,
            lastOpened: 0,
          ),
          note,
        );
      } catch (_) {
        try {
          if (await dir.exists()) await dir.delete(recursive: true);
        } catch (_) {}
        rethrow;
      }
    } finally {
      if (temporarySource != null) {
        try {
          if (await temporarySource.exists()) {
            await temporarySource.delete();
          }
        } catch (_) {}
      }
    }
  }

  Book? nextInSeries(Book book) {
    final BookSeriesInfo current = parseBookSeries(
      title: book.title,
      series: book.series,
      volume: book.volume,
    );
    if (current.key.isEmpty) return null;

    final List<Book> candidates = books.where((Book item) {
      if (item.id == book.id) return false;
      if (item.format.isComic != book.format.isComic) return false;
      final BookSeriesInfo info = parseBookSeries(
        title: item.title,
        series: item.series,
        volume: item.volume,
      );
      return info.key == current.key;
    }).toList();

    if (candidates.isEmpty) return null;
    candidates.sort((Book a, Book b) {
      final int? volumeA = parseBookSeries(
        title: a.title,
        series: a.series,
        volume: a.volume,
      ).volume;
      final int? volumeB = parseBookSeries(
        title: b.title,
        series: b.series,
        volume: b.volume,
      ).volume;
      if (volumeA != null && volumeB != null && volumeA != volumeB) {
        return volumeA.compareTo(volumeB);
      }
      if (volumeA != null && volumeB == null) return -1;
      if (volumeA == null && volumeB != null) return 1;
      return naturalCompare(a.title, b.title);
    });

    if (current.volume != null) {
      for (final Book item in candidates) {
        final int? volume = parseBookSeries(
          title: item.title,
          series: item.series,
          volume: item.volume,
        ).volume;
        if (volume != null && volume > current.volume!) return item;
      }
      return null;
    }

    for (final Book item in candidates) {
      if (naturalCompare(item.title, book.title) > 0) return item;
    }
    return null;
  }

  Future<String?> _coverFromPages(String pagesDir, String bookDir) async {
    try {
      final String? first = ComicExtractor.firstPage(pagesDir);
      if (first == null) return null;
      final String extension = p.extension(first).toLowerCase();
      final String destination = p.join(bookDir, 'cover$extension');
      await File(first).copy(destination);
      return destination;
    } catch (_) {
      return null;
    }
  }

  Future<(int, String?)> _pdfInfo(String source, String coverPath) async {
    PdfDocument? document;
    try {
      document = await PdfDocument.openFile(source);
      final int count = document.pagesCount;
      String? cover;
      if (count > 0) {
        final PdfPage page = await document.getPage(1);
        final double width = 700;
        final double height = page.width <= 0
            ? width * 1.4
            : width * page.height / page.width;
        final PdfPageImage? image = await page.render(
          width: width,
          height: height,
          format: PdfPageImageFormat.jpeg,
          quality: 82,
          backgroundColor: '#FFFFFF',
        );
        try {
          await page.close();
        } catch (_) {}
        if (image != null) {
          final File file = File(coverPath);
          await file.parent.create(recursive: true);
          await file.writeAsBytes(image.bytes, flush: true);
          cover = file.path;
        }
      }
      return (count, cover);
    } finally {
      try {
        await document?.close();
      } catch (_) {}
    }
  }

  void markOpened(Book book) {
    book.lastOpened = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    scheduleSave();
  }

  void updateProgress(
    Book book, {
    required int page,
    int? pageCount,
    double? progress,
  }) {
    book.currentPage = page;
    if (pageCount != null && pageCount > 0) book.pageCount = pageCount;
    book.progress =
        progress ??
        (book.pageCount <= 0
            ? 0
            : ((page + 1) / book.pageCount).clamp(0.0, 1.0).toDouble());
    book.lastOpened = DateTime.now().millisecondsSinceEpoch;
    notifyListeners();
    scheduleSave();
  }

  void toggleFavorite(Book book) {
    book.favorite = !book.favorite;
    notifyListeners();
    scheduleSave();
  }

  void renameBook(Book book, String title) {
    final String value = title.trim();
    if (value.isEmpty) return;
    book.title = value;
    notifyListeners();
    scheduleSave();
  }

  void resetProgress(Book book) {
    book.currentPage = 0;
    book.progress = 0;
    notifyListeners();
    scheduleSave();
  }

  void toggleBookmark(Book book, int index) {
    if (book.bookmarks.contains(index)) {
      book.bookmarks.remove(index);
    } else {
      book.bookmarks.add(index);
      book.bookmarks.sort();
    }
    notifyListeners();
    scheduleSave();
  }

  Future<void> deleteBook(Book book) async {
    _documents.remove(book.id);
    try {
      final Directory dir = Directory(book.dir);
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
    books.removeWhere((Book item) => item.id == book.id);
    final String? collectionId = book.collectionId;
    if (collectionId != null &&
        !books.any((Book item) => item.collectionId == collectionId)) {
      collections.removeWhere(
        (LibraryCollection item) => item.id == collectionId,
      );
    }
    notifyListeners();
    await save();
  }

  Future<void> deleteCollection(LibraryCollection collection) async {
    final List<Book> children = books
        .where((Book book) => book.collectionId == collection.id)
        .toList();
    for (final Book book in children) {
      _documents.remove(book.id);
      try {
        final Directory dir = Directory(book.dir);
        if (await dir.exists()) await dir.delete(recursive: true);
      } catch (_) {}
    }
    books.removeWhere((Book book) => book.collectionId == collection.id);
    collections.removeWhere(
      (LibraryCollection item) => item.id == collection.id,
    );
    notifyListeners();
    await save();
  }

  Future<DocumentContent> documentFor(Book book) async {
    final DocumentContent? cached = _documents[book.id];
    if (cached != null) return cached;
    final DocumentContent content = await DocumentLoader.load(book);
    _documents[book.id] = content;
    return content;
  }

  void forgetDocument(String bookId) {
    _documents.remove(bookId);
  }

  void updateSettings(ReaderSettings value) {
    settings = value;
    notifyListeners();
    scheduleSave();
  }
}

String prettyTitle(String raw) {
  String value = raw.replaceAll(RegExp(r'[_\.]+'), ' ');
  value = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (value.isEmpty) return raw;
  return value;
}
