import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';

import '../../models/book.dart';
import '../../models/reader_settings.dart';
import '../../services/comic_extractor.dart';
import '../../services/native_bridge.dart';
import '../../services/pdf_page_loader.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/sheet_insets.dart';
import '../../widgets/sheets/reader_settings_sheet.dart';

class ComicReader extends StatefulWidget {
  const ComicReader({super.key, required this.book, this.onOpenBook});

  final Book book;
  final ValueChanged<Book>? onOpenBook;

  @override
  State<ComicReader> createState() => _ComicReaderState();
}

class _ComicReaderState extends State<ComicReader> with WidgetsBindingObserver {
  static const double _pdfRenderWidth = 2000;
  static const double _fallbackAspect = 0.7;

  late Book _book;
  final ScrollController _scroll = ScrollController();
  PageController? _controller;
  PdfPageLoader? _pdf;
  List<String> _pages = <String>[];

  int _index = 0;
  int _count = 0;
  bool _loading = true;
  String? _error;
  bool _barsVisible = true;
  bool _vertical = false;
  bool _rtl = true;
  bool _disposed = false;
  double _pageAspect = _fallbackAspect;
  double? _sliderValue;

  @override
  void initState() {
    super.initState();
    _book = widget.book;
    _rtl = AppState.instance.settings.rightToLeft;
    _vertical = AppState.instance.settings.verticalScroll;
    _index = _book.currentPage;
    WidgetsBinding.instance.addObserver(this);
    AppState.instance.addListener(_onAppStateChanged);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    NativeBridge.setKeepScreenOn(AppState.instance.settings.keepScreenOn);
    _init();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    AppState.instance.removeListener(_onAppStateChanged);
    AppState.instance.save();
    _pdf?.dispose();
    _controller?.dispose();
    _scroll.dispose();
    NativeBridge.setKeepScreenOn(false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _persist();
      AppState.instance.save();
    }
  }

  void _onAppStateChanged() {
    if (!mounted || _disposed) return;
    final ReaderSettings settings = AppState.instance.settings;
    if (settings.rightToLeft != _rtl || settings.verticalScroll != _vertical) {
      final PageController? previous = _controller;
      setState(() {
        _rtl = settings.rightToLeft;
        _vertical = settings.verticalScroll;
        if (_controller != null) {
          _controller = PageController(initialPage: _index);
        }
      });
      if (previous != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          previous.dispose();
        });
      }
      if (_vertical) _jumpVerticalTo(_index);
    } else {
      setState(() {});
    }
  }

  Future<void> _init() async {
    try {
      if (_book.format == BookFormat.pdf) {
        final PdfPageLoader loader = PdfPageLoader(_book.sourcePath);
        final int count = await loader.open();
        if (_disposed) {
          loader.dispose();
          return;
        }
        _pdf = loader;
        _count = count;
      } else {
        _pages = ComicExtractor.listPages(
          _book.pagesDir,
        ).map((File file) => file.path).toList();
        _count = _pages.length;
      }
      if (_count <= 0) {
        throw Exception('No se encontraron páginas legibles en el archivo');
      }
      _index = _clampIndex(_index);
      await _resolvePageAspect(_index);
      if (_disposed) return;
      _controller = PageController(initialPage: _index);
      if (!mounted) return;
      setState(() => _loading = false);
      AppState.instance.markOpened(_book);
      _persist();
      _prefetch(_index);
      if (_vertical) _jumpVerticalTo(_index);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  int _clampIndex(int value) {
    if (value < 0) return 0;
    if (value >= _count) return _count - 1;
    return value;
  }

  Future<void> _resolvePageAspect(int index) async {
    if (index < 0 || index >= _count) return;
    try {
      double? aspect;
      if (_book.format == BookFormat.pdf) {
        aspect = await _pdf?.aspect(index);
      } else {
        final bytes = await File(_pages[index]).readAsBytes();
        final ui.Codec codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: 32,
        );
        try {
          final ui.FrameInfo frame = await codec.getNextFrame();
          if (frame.image.width > 0 && frame.image.height > 0) {
            aspect = frame.image.width / frame.image.height;
          }
          frame.image.dispose();
        } finally {
          codec.dispose();
        }
      }
      if (aspect != null && aspect.isFinite && aspect > 0.05) {
        _pageAspect = aspect.clamp(0.2, 3.0).toDouble();
      }
    } catch (_) {}
  }

  void _persist() {
    if (_count <= 0) return;
    AppState.instance.updateProgress(
      _book,
      page: _index,
      pageCount: _count,
      progress: ((_index + 1) / _count).clamp(0.0, 1.0).toDouble(),
    );
  }

  void _prefetch(int index) {
    final PdfPageLoader? pdf = _pdf;
    if (pdf == null) return;
    for (final int offset in <int>[1, 2, -1]) {
      final int target = index + offset;
      if (target < 0 || target >= _count) continue;
      pdf.image(target, _pdfRenderWidth).ignore();
    }
  }

  void _onPageChanged(int index) {
    if (index == _index) return;
    setState(() {
      _index = index;
      _sliderValue = null;
      if (index >= _count - 1) _barsVisible = true;
    });
    _persist();
    _prefetch(index);
  }

  void _onSliderChanged(double value) {
    if (_count <= 1) return;
    setState(() => _sliderValue = value);
  }

  void _onSliderChangeEnd(double value) {
    if (_count <= 1) return;
    final int target = _clampIndex(value.round());
    setState(() => _sliderValue = null);
    _jumpTo(target);
  }

  void _go(int delta) {
    final int target = _clampIndex(_index + delta);
    if (target == _index) return;
    if (_vertical) {
      _jumpTo(target);
    } else {
      _controller?.animateToPage(
        target,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _jumpTo(int value) {
    final int target = _clampIndex(value);
    if (_vertical) {
      if (target != _index) {
        setState(() => _index = target);
        _persist();
      }
      _jumpVerticalTo(target);
    } else {
      if (_controller?.hasClients ?? false) {
        _controller?.jumpToPage(target);
      } else {
        setState(() => _index = target);
      }
    }
  }

  void _jumpVerticalTo(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _count <= 1) return;
      final double max = _scroll.position.maxScrollExtent;
      if (max <= 0) return;
      final double ratio = (index / (_count - 1)).clamp(0.0, 1.0).toDouble();
      _scroll.jumpTo(max * ratio);
    });
  }

  void _syncVerticalIndex(ScrollMetrics metrics) {
    if (_count <= 1) return;
    final double max = metrics.maxScrollExtent;
    if (max <= 0) return;
    final double ratio = (metrics.pixels / max).clamp(0.0, 1.0).toDouble();
    final int target = (ratio * (_count - 1)).round();
    if (target != _index) {
      setState(() {
        _index = target;
        if (target >= _count - 1) _barsVisible = true;
      });
      _persist();
    }
  }

  void _handleTap(TapUpDetails details, dynamic controllerValue) {
    final double scale = controllerValue is num
        ? controllerValue.toDouble()
        : (controllerValue?.scale is num
              ? (controllerValue.scale as num).toDouble()
              : 1);
    if (scale > 1.05) return;
    if (!_barsVisible) {
      setState(() => _barsVisible = true);
      return;
    }
    if (_vertical) {
      setState(() => _barsVisible = false);
      return;
    }
    final double width = MediaQuery.of(context).size.width;
    final double x = details.localPosition.dx;
    if (x < width * 0.3) {
      _go(_rtl ? 1 : -1);
    } else if (x > width * 0.7) {
      _go(_rtl ? -1 : 1);
    } else {
      setState(() => _barsVisible = false);
    }
  }

  ImageProvider _providerFor(int index) {
    if (_book.format == BookFormat.pdf) {
      return PdfPageProvider(
        loader: _pdf!,
        pageIndex: index,
        renderWidth: _pdfRenderWidth,
      );
    }
    return ResizeImage(FileImage(File(_pages[index])), width: 2400);
  }

  Color _backgroundColor(ReaderSettings settings) {
    switch (settings.comicBackground) {
      case 1:
        return const Color(0xFF111113);
      case 2:
        return const Color(0xFFFFFFFF);
      default:
        return const Color(0xFF000000);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ReaderSettings settings = AppState.instance.settings;
    final Color background = _backgroundColor(settings);
    final bool light = background.computeLuminance() > 0.5;
    final Color foreground = light
        ? const Color(0xFF111114)
        : const Color(0xFFFFFFFF);
    final Color barColor = light
        ? Colors.white.withValues(alpha: 0.86)
        : Colors.black.withValues(alpha: 0.46);
    final Book? nextBook = AppState.instance.nextInSeries(_book);
    return Scaffold(
      backgroundColor: background,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          _content(settings, background, foreground),
          if (!_loading && _error == null)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              top: _barsVisible ? 0 : -180,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !_barsVisible,
                child: IgnorePointer(
                  ignoring: false,
                  child: _topBar(foreground, barColor),
                ),
              ),
            ),
          if (!_loading && _error == null)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              bottom: _barsVisible ? 0 : -180,
              left: 0,
              right: 0,
              child: IgnorePointer(
                ignoring: !_barsVisible,
                child: _bottomBar(settings, foreground, barColor, nextBook),
              ),
            ),
          if (settings.brightness < 0.999)
            IgnorePointer(
              child: ColoredBox(
                color: Colors.black.withValues(
                  alpha: (1 - settings.brightness) * 0.85,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _content(ReaderSettings settings, Color background, Color foreground) {
    if (_loading) {
      return _loadingView(foreground);
    }
    if (_error != null) {
      return _errorView(foreground);
    }
    if (_count == 0) {
      return _errorView(foreground);
    }
    return _vertical
        ? _verticalView(background, foreground)
        : _galleryView(background, foreground);
  }

  Widget _galleryView(Color background, Color foreground) {
    return PhotoViewGallery.builder(
      itemCount: _count,
      pageController: _controller,
      reverse: _rtl,
      scrollPhysics: const BouncingScrollPhysics(),
      backgroundDecoration: BoxDecoration(color: background),
      onPageChanged: _onPageChanged,
      loadingBuilder: (BuildContext context, ImageChunkEvent? event) {
        return Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: TomoTheme.accent.withValues(alpha: 0.85),
            ),
          ),
        );
      },
      builder: (BuildContext context, int index) {
        return PhotoViewGalleryPageOptions(
          imageProvider: _providerFor(index),
          initialScale: PhotoViewComputedScale.contained,
          minScale: PhotoViewComputedScale.contained * 0.9,
          maxScale: PhotoViewComputedScale.covered * 4.5,
          filterQuality: FilterQuality.high,
          gestureDetectorBehavior: HitTestBehavior.opaque,
          onTapUp:
              (
                BuildContext context,
                TapUpDetails details,
                dynamic controllerValue,
              ) => _handleTap(details, controllerValue),
          errorBuilder:
              (BuildContext context, Object error, StackTrace? stackTrace) {
                return Center(
                  child: Text(
                    'No se pudo mostrar la página',
                    style: TextStyle(
                      fontSize: 12,
                      color: foreground.withValues(alpha: 0.7),
                    ),
                  ),
                );
              },
        );
      },
    );
  }

  Widget _verticalView(Color background, Color foreground) {
    final Color placeholder = background.computeLuminance() > 0.5
        ? const Color(0xFFECECEF)
        : const Color(0xFF111113);
    return NotificationListener<ScrollEndNotification>(
      onNotification: (ScrollEndNotification notification) {
        _syncVerticalIndex(notification.metrics);
        return false;
      },
      child: ListView.builder(
        controller: _scroll,
        padding: EdgeInsets.zero,
        cacheExtent: 2200,
        itemCount: _count,
        itemBuilder: (BuildContext context, int index) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (TapUpDetails details) {
              setState(() => _barsVisible = !_barsVisible);
            },
            onDoubleTap: () => _openZoom(index),
            child: AspectRatio(
              aspectRatio: _pageAspect,
              child: Image(
                image: _providerFor(index),
                fit: BoxFit.contain,
                gaplessPlayback: true,
                frameBuilder:
                    (
                      BuildContext context,
                      Widget child,
                      int? frame,
                      bool wasSynchronouslyLoaded,
                    ) {
                      if (frame == null) {
                        return ColoredBox(color: placeholder);
                      }
                      return child;
                    },
                errorBuilder:
                    (
                      BuildContext context,
                      Object error,
                      StackTrace? stackTrace,
                    ) {
                      return Container(
                        alignment: Alignment.center,
                        color: placeholder,
                        child: Text(
                          'No se pudo mostrar la página',
                          style: TextStyle(
                            fontSize: 12,
                            color: foreground.withValues(alpha: 0.6),
                          ),
                        ),
                      );
                    },
              ),
            ),
          );
        },
      ),
    );
  }

  void _openZoom(int index) {
    final ImageProvider provider = _providerFor(index);
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.black,
        pageBuilder:
            (
              BuildContext context,
              Animation<double> animation,
              Animation<double> secondaryAnimation,
            ) {
              return _ComicZoomView(imageProvider: provider);
            },
        transitionsBuilder:
            (
              BuildContext context,
              Animation<double> animation,
              Animation<double> secondaryAnimation,
              Widget child,
            ) {
              return FadeTransition(opacity: animation, child: child);
            },
      ),
    );
  }

  Widget _loadingView(Color foreground) {
    return ColoredBox(
      color: Colors.black,
      child: SafeArea(
        child: Stack(
          children: <Widget>[
            Center(
              child: SizedBox(
                width: 30,
                height: 30,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: TomoTheme.accent.withValues(alpha: 0.9),
                ),
              ),
            ),
            Positioned(
              left: 6,
              top: 6,
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white70,
                  size: 24,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorView(Color foreground) {
    return ColoredBox(
      color: Colors.black,
      child: SafeArea(
        child: Column(
          children: <Widget>[
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white70,
                  size: 24,
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(
                        Icons.broken_image_rounded,
                        size: 42,
                        color: Colors.white38,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'No se pudo abrir el archivo',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _error ??
                            'El archivo no contiene páginas que se puedan mostrar.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: Colors.white54,
                        ),
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _retry,
                        style: FilledButton.styleFrom(
                          backgroundColor: TomoTheme.accent,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                        ),
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _retry() {
    setState(() {
      _loading = true;
      _error = null;
      _count = 0;
      _pages = <String>[];
      _pdf?.dispose();
      _pdf = null;
    });
    _init();
  }

  Widget _topBar(Color foreground, Color barColor) {
    return GlassSurface(
      color: barColor,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 54,
          child: Row(
            children: <Widget>[
              _BarIcon(
                icon: Icons.chevron_left_rounded,
                color: foreground,
                size: 28,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _showPageJump,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _book.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: foreground,
                          letterSpacing: -0.1,
                        ),
                      ),
                      Text(
                        'Página ${_index + 1} de $_count',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: foreground.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _BarIcon(
                icon: _vertical
                    ? Icons.view_carousel_rounded
                    : Icons.view_day_rounded,
                color: foreground,
                onTap: _toggleLayout,
              ),
              _BarIcon(
                icon: _book.bookmarks.contains(_index)
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                color: _book.bookmarks.contains(_index)
                    ? TomoTheme.accent
                    : foreground,
                onTap: _toggleBookmark,
              ),
              _BarIcon(
                icon: Icons.tune_rounded,
                color: foreground,
                onTap: _openSettings,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomBar(
    ReaderSettings settings,
    Color foreground,
    Color barColor,
    Book? nextBook,
  ) {
    return SafeArea(
      top: false,
      child: GlassSurface(
        color: barColor,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_index >= _count - 1)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Fin del tomo',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: foreground,
                              ),
                            ),
                            if (nextBook != null)
                              Text(
                                nextBook.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: foreground.withValues(alpha: 0.6),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (nextBook != null && widget.onOpenBook != null)
                        FilledButton.icon(
                          onPressed: () => widget.onOpenBook!(nextBook),
                          icon: const Icon(Icons.skip_next_rounded, size: 18),
                          label: Text(
                            nextBook.volume != null
                                ? 'Tomo ${nextBook.volume}'
                                : 'Siguiente tomo',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: TomoTheme.accent,
                            foregroundColor: Colors.white,
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (_count > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      activeTrackColor: TomoTheme.accent,
                      inactiveTrackColor: foreground.withValues(alpha: 0.22),
                      thumbColor: foreground,
                      overlayColor: TomoTheme.accent.withValues(alpha: 0.12),
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 7,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 16,
                      ),
                    ),
                    child: Slider(
                      value: (_sliderValue ?? _index.toDouble())
                          .clamp(0, (_count - 1).toDouble())
                          .toDouble(),
                      min: 0,
                      max: (_count - 1).toDouble(),
                      divisions: _count - 1,
                      onChanged: _onSliderChanged,
                      onChangeEnd: _onSliderChangeEnd,
                    ),
                  ),
                ),
              Row(
                children: <Widget>[
                  Text(
                    '${(_sliderValue ?? _index.toDouble()).round().clamp(0, _count - 1) + 1} / $_count',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: foreground,
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _showBookmarks,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(
                        Icons.bookmarks_outlined,
                        size: 16,
                        color: foreground.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  Text(
                    _book.format.label,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: foreground.withValues(alpha: 0.55),
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleLayout() {
    final ReaderSettings settings = AppState.instance.settings;
    AppState.instance.updateSettings(
      settings.copyWith(verticalScroll: !settings.verticalScroll),
    );
  }

  void _toggleBookmark() {
    AppState.instance.toggleBookmark(_book, _index);
    setState(() {});
  }

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext context) => ReaderSettingsSheet(book: _book),
    );
  }

  Future<void> _showPageJump() async {
    final TextEditingController controller = TextEditingController();
    final int? page = await showDialog<int>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Ir a la página'),
          content: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(hintText: '1 – $_count'),
            onSubmitted: (String value) {
              Navigator.of(dialogContext).pop(int.tryParse(value));
            },
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(
                dialogContext,
              ).pop(int.tryParse(controller.text)),
              child: const Text('Ir'),
            ),
          ],
        );
      },
    );
    if (!mounted || page == null) return;
    _jumpTo(page - 1);
  }

  Future<void> _showBookmarks() async {
    final List<int> marks = _book.bookmarks
        .where((int page) => page >= 0 && page < _count)
        .toList();
    final int? selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            final TomoColors colors = TomoColors.of(context);
            return SafeArea(
              top: false,
              bottom: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.6,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 4, 12, 8),
                      child: Row(
                        children: <Widget>[
                          Text(
                            'Marcadores',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.3,
                              color: colors.text,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            onPressed: () => Navigator.of(sheetContext).pop(),
                            icon: Icon(
                              Icons.close_rounded,
                              color: colors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (marks.isEmpty)
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          24,
                          8,
                          24,
                          40 + sheetBottomInset(context),
                        ),
                        child: Text(
                          'Todavía no has guardado marcadores en este título.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: colors.secondary,
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          padding: EdgeInsets.only(
                            bottom: sheetBottomInset(context),
                          ),
                          itemCount: marks.length,
                          itemBuilder: (BuildContext context, int position) {
                            final int page = marks[position];
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 2,
                              ),
                              leading: const Icon(
                                Icons.bookmark_rounded,
                                size: 18,
                                color: TomoTheme.accent,
                              ),
                              title: Text(
                                'Página ${page + 1}',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: colors.text,
                                ),
                              ),
                              trailing: GestureDetector(
                                onTap: () {
                                  AppState.instance.toggleBookmark(_book, page);
                                  setSheetState(() {
                                    marks.remove(page);
                                  });
                                },
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 17,
                                  color: colors.secondary,
                                ),
                              ),
                              onTap: () => Navigator.of(sheetContext).pop(page),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (!mounted || selected == null) return;
    _jumpTo(selected);
  }
}

class _ComicZoomView extends StatelessWidget {
  const _ComicZoomView({required this.imageProvider});

  final ImageProvider imageProvider;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          PhotoView(
            imageProvider: imageProvider,
            backgroundDecoration: const BoxDecoration(color: Colors.black),
            initialScale: PhotoViewComputedScale.contained,
            minScale: PhotoViewComputedScale.contained,
            maxScale: PhotoViewComputedScale.covered * 5.5,
            filterQuality: FilterQuality.high,
            gestureDetectorBehavior: HitTestBehavior.opaque,
            scaleStateCycle: (PhotoViewScaleState scaleState) =>
                scaleState == PhotoViewScaleState.initial
                ? PhotoViewScaleState.zoomedIn
                : PhotoViewScaleState.initial,
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Material(
                  color: Colors.black54,
                  shape: const CircleBorder(),
                  child: IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarIcon extends StatelessWidget {
  const _BarIcon({
    required this.icon,
    required this.color,
    required this.onTap,
    this.size = 20,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Icon(icon, size: size, color: color),
      ),
    );
  }
}
