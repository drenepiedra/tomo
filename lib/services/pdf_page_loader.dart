import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:pdfx/pdfx.dart';

class PdfPageLoader {
  PdfPageLoader(this.path);

  final String path;

  Future<PdfDocument>? _opening;
  Future<void> _queue = Future<void>.value();
  bool _disposed = false;

  int pageCount = 0;
  final Map<int, Uint8List> _cache = <int, Uint8List>{};
  final List<int> _lru = <int>[];
  static const int _maxCacheEntries = 5;

  Future<int> open() async {
    final PdfDocument document = await _getDocument();
    pageCount = document.pagesCount;
    return pageCount;
  }

  Future<double?> aspect(int index) async {
    try {
      final PdfDocument document = await _getDocument();
      final PdfPage page = await document.getPage(index + 1);
      try {
        if (page.width <= 0 || page.height <= 0) return null;
        return page.width / page.height;
      } finally {
        await page.close();
      }
    } catch (_) {
      return null;
    }
  }

  Future<PdfDocument> _getDocument() {
    return _opening ??= PdfDocument.openFile(path);
  }

  Future<Uint8List> image(int index, double width) {
    final Completer<Uint8List> completer = Completer<Uint8List>();
    _queue = _queue.then((_) async {
      if (_disposed) {
        if (!completer.isCompleted) {
          completer.completeError(StateError('El documento se ha cerrado'));
        }
        return;
      }
      final Uint8List? cached = _cache[index];
      if (cached != null) {
        _touch(index);
        if (!completer.isCompleted) completer.complete(cached);
        return;
      }
      try {
        final PdfDocument document = await _getDocument();
        final PdfPage page = await document.getPage(index + 1);
        final double renderWidth = width < 480
            ? 480
            : (width > 1800 ? 1800 : width);
        final double renderHeight = page.width <= 0
            ? renderWidth * 1.4
            : renderWidth * page.height / page.width;
        final PdfPageImage? rendered = await page.render(
          width: renderWidth,
          height: renderHeight,
          format: PdfPageImageFormat.jpeg,
          quality: 88,
          backgroundColor: '#FFFFFF',
        );
        try {
          await page.close();
        } catch (_) {}
        if (rendered == null) {
          throw StateError('No se pudo renderizar la página ${index + 1}');
        }
        _store(index, rendered.bytes);
        if (!completer.isCompleted) completer.complete(rendered.bytes);
      } catch (error, stackTrace) {
        if (!completer.isCompleted) {
          completer.completeError(error, stackTrace);
        }
      }
    });
    return completer.future;
  }

  void _touch(int index) {
    _lru.remove(index);
    _lru.add(index);
  }

  void _store(int index, Uint8List bytes) {
    _cache[index] = bytes;
    _touch(index);
    while (_lru.length > _maxCacheEntries) {
      final int oldest = _lru.removeAt(0);
      _cache.remove(oldest);
    }
  }

  Future<void> dispose() async {
    _disposed = true;
    _cache.clear();
    _lru.clear();
    final Future<PdfDocument>? opening = _opening;
    _opening = null;
    if (opening != null) {
      try {
        final PdfDocument document = await opening;
        await document.close();
      } catch (_) {}
    }
  }
}

class PdfPageProvider extends ImageProvider<PdfPageProvider> {
  PdfPageProvider({
    required this.loader,
    required this.pageIndex,
    required this.renderWidth,
  });

  final PdfPageLoader loader;
  final int pageIndex;
  final double renderWidth;

  @override
  Future<PdfPageProvider> obtainKey(ImageConfiguration configuration) {
    return SynchronousFuture<PdfPageProvider>(this);
  }

  @override
  ImageStreamCompleter loadImage(
    PdfPageProvider key,
    ImageDecoderCallback decode,
  ) {
    return OneFrameImageStreamCompleter(_load(key, decode));
  }

  Future<ImageInfo> _load(
    PdfPageProvider key,
    ImageDecoderCallback decode,
  ) async {
    final Uint8List bytes = await loader.image(key.pageIndex, key.renderWidth);
    final ui.ImmutableBuffer buffer = await ui.ImmutableBuffer.fromUint8List(
      bytes,
    );
    final ui.Codec codec = await decode(buffer);
    final ui.FrameInfo frame = await codec.getNextFrame();
    return ImageInfo(image: frame.image, scale: 1.0);
  }

  @override
  bool operator ==(Object other) {
    return other is PdfPageProvider &&
        other.loader == loader &&
        other.pageIndex == pageIndex &&
        other.renderWidth == renderWidth;
  }

  @override
  int get hashCode => Object.hash(loader, pageIndex, renderWidth);

  @override
  String toString() => 'PdfPageProvider(page: $pageIndex)';
}
