import 'dart:io';

import 'package:flutter/material.dart';

import '../../models/book.dart';
import '../../models/document_content.dart';
import '../../models/reader_settings.dart';
import '../../services/native_bridge.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/glass_surface.dart';
import '../../widgets/sheets/reader_settings_sheet.dart';
import '../../widgets/sheets/toc_sheet.dart';

class TextReader extends StatefulWidget {
  const TextReader({super.key, required this.book, this.onOpenBook});

  final Book book;
  final ValueChanged<Book>? onOpenBook;

  @override
  State<TextReader> createState() => _TextReaderState();
}

class _TextReaderState extends State<TextReader> {
  final ScrollController _scroll = ScrollController();

  DocumentContent? _content;
  String? _error;
  bool _loading = true;
  int _chapter = 0;

  Book get book => widget.book;

  @override
  void initState() {
    super.initState();
    _chapter = book.currentPage;
    NativeBridge.setKeepScreenOn(AppState.instance.settings.keepScreenOn);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    NativeBridge.setKeepScreenOn(false);
    AppState.instance.save();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final DocumentContent content = await AppState.instance.documentFor(book);
      if (!mounted) return;
      final int last = content.chapters.length - 1;
      setState(() {
        _content = content;
        _loading = false;
        _chapter = _chapter < 0 ? 0 : (_chapter > last ? last : _chapter);
      });
      AppState.instance.markOpened(book);
      _persist();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _persist() {
    final DocumentContent? content = _content;
    if (content == null || content.chapters.isEmpty) return;
    AppState.instance.updateProgress(
      book,
      page: _chapter,
      pageCount: content.chapters.length,
    );
  }

  void _goChapter(int index) {
    final DocumentContent? content = _content;
    if (content == null) return;
    final int target = index < 0
        ? 0
        : (index >= content.chapters.length
              ? content.chapters.length - 1
              : index);
    if (target == _chapter) return;
    setState(() => _chapter = target);
    _persist();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  Future<void> _openToc() async {
    final DocumentContent? content = _content;
    if (content == null) return;
    final int? selected = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext context) => TocSheet(
        titles: content.chapters
            .map((Chapter chapter) => chapter.title)
            .toList(),
        currentIndex: _chapter,
      ),
    );
    if (!mounted || selected == null) return;
    _goChapter(selected);
  }

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext context) => ReaderSettingsSheet(book: book),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (BuildContext context, Widget? child) {
        final ReaderSettings settings = AppState.instance.settings;
        final _ReaderPalette palette = _palette(
          settings.textThemeMode,
          Theme.of(context).brightness,
        );
        final DocumentContent? content = _content;
        final List<Chapter> chapters = content?.chapters ?? const <Chapter>[];
        final Chapter? chapter = chapters.isEmpty
            ? null
            : chapters[_chapter < 0
                  ? 0
                  : (_chapter >= chapters.length
                        ? chapters.length - 1
                        : _chapter)];
        return Scaffold(
          backgroundColor: palette.background,
          body: Column(
            children: <Widget>[
              GlassSurface(
                color: palette.background.withValues(alpha: 0.86),
                child: SafeArea(
                  bottom: false,
                  child: _topBar(palette, chapter, chapters.length),
                ),
              ),
              if (chapters.length > 1)
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: (_chapter + 1) / chapters.length,
                    minHeight: 2,
                    backgroundColor: palette.divider,
                    color: palette.accent,
                  ),
                ),
              Expanded(
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: _body(palette, settings, chapter),
                ),
              ),
              if (chapters.length > 1)
                SafeArea(
                  top: false,
                  child: _bottomBar(palette, chapters.length),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _topBar(_ReaderPalette palette, Chapter? chapter, int count) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.divider, width: 0.6)),
      ),
      child: Row(
        children: <Widget>[
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 28,
              color: palette.text,
            ),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Text(
                  book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: palette.text,
                  ),
                ),
                if (chapter != null)
                  Text(
                    chapter.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: palette.secondary),
                  ),
              ],
            ),
          ),
          if (count > 1)
            IconButton(
              onPressed: _openToc,
              icon: Icon(
                Icons.format_list_bulleted_rounded,
                size: 21,
                color: palette.text,
              ),
              tooltip: 'Índice',
            ),
          IconButton(
            onPressed: _openSettings,
            icon: Icon(
              Icons.text_fields_rounded,
              size: 21,
              color: palette.text,
            ),
            tooltip: 'Ajustes de lectura',
          ),
        ],
      ),
    );
  }

  Widget _body(
    _ReaderPalette palette,
    ReaderSettings settings,
    Chapter? chapter,
  ) {
    if (_loading) {
      return Center(
        child: SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(
            strokeWidth: 2.4,
            color: palette.accent,
          ),
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.menu_book_rounded, size: 40, color: palette.secondary),
              const SizedBox(height: 16),
              Text(
                'No se pudo abrir el documento',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: palette.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.4,
                  color: palette.secondary,
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () {
                  AppState.instance.forgetDocument(book.id);
                  _load();
                },
                child: const Text('Reintentar'),
              ),
            ],
          ),
        ),
      );
    }
    if (chapter == null) {
      return Center(
        child: Text(
          'Sin contenido',
          style: TextStyle(color: palette.secondary),
        ),
      );
    }
    final List<DocBlock> blocks = chapter.blocks;
    return SelectionArea(
      child: ListView.builder(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(24, 10, 24, 40),
        itemCount: blocks.length + 2,
        itemBuilder: (BuildContext context, int index) {
          if (index == 0) {
            return _chapterHeader(palette, settings, chapter);
          }
          if (index == blocks.length + 1) {
            return _chapterFooter(palette, settings);
          }
          return _block(palette, settings, blocks[index - 1]);
        },
      ),
    );
  }

  Widget _chapterHeader(
    _ReaderPalette palette,
    ReaderSettings settings,
    Chapter chapter,
  ) {
    final bool showTitle =
        chapter.title.trim().isNotEmpty &&
        !RegExp(
          r'^cap[ií]tulo\s+\d+$',
          caseSensitive: false,
        ).hasMatch(chapter.title.trim());
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (showTitle) ...<Widget>[
            Text(
              chapter.title,
              style: TextStyle(
                fontSize: settings.fontSize + 9,
                height: 1.2,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: palette.text,
                fontFamily: settings.serifFont ? 'serif' : null,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Container(width: 34, height: 3, color: palette.accent),
        ],
      ),
    );
  }

  Widget _chapterFooter(_ReaderPalette palette, ReaderSettings settings) {
    final DocumentContent? content = _content;
    if (content == null) return const SizedBox.shrink();
    final bool hasNext = _chapter < content.chapters.length - 1;
    final Book? nextBook = AppState.instance.nextInSeries(book);
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 30),
      child: Column(
        children: <Widget>[
          Text(
            hasNext ? 'Fin del capítulo' : 'Has llegado al final',
            style: TextStyle(fontSize: 12, color: palette.secondary),
          ),
          if (hasNext) ...<Widget>[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => _goChapter(_chapter + 1),
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: const Text('Siguiente capítulo'),
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
            ),
          ] else if (nextBook != null && widget.onOpenBook != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              nextBook.title,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: palette.secondary),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => widget.onOpenBook!(nextBook),
              icon: const Icon(Icons.skip_next_rounded, size: 18),
              label: Text(
                nextBook.volume != null
                    ? 'Siguiente · Tomo ${nextBook.volume}'
                    : 'Siguiente tomo',
              ),
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _block(
    _ReaderPalette palette,
    ReaderSettings settings,
    DocBlock block,
  ) {
    final String? font = settings.serifFont ? 'serif' : null;
    switch (block.type) {
      case DocBlockType.image:
        final String? path = block.imagePath;
        if (path == null || !File(path).existsSync()) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.file(
              File(path),
              width: double.infinity,
              fit: BoxFit.fitWidth,
              errorBuilder:
                  (BuildContext context, Object error, StackTrace? stack) {
                    return const SizedBox.shrink();
                  },
            ),
          ),
        );
      case DocBlockType.heading1:
        return Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 10),
          child: Text(
            block.text,
            style: TextStyle(
              fontSize: settings.fontSize + 8,
              height: 1.25,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: palette.text,
              fontFamily: font,
            ),
          ),
        );
      case DocBlockType.heading2:
        return Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(
            block.text,
            style: TextStyle(
              fontSize: settings.fontSize + 5,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: palette.text,
              fontFamily: font,
            ),
          ),
        );
      case DocBlockType.heading3:
        return Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(
            block.text,
            style: TextStyle(
              fontSize: settings.fontSize + 2,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: palette.text,
              fontFamily: font,
            ),
          ),
        );
      case DocBlockType.quote:
        return Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.only(left: 14),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: palette.accent.withValues(alpha: 0.55),
                width: 3,
              ),
            ),
          ),
          child: Text(
            block.text,
            style: TextStyle(
              fontSize: settings.fontSize - 0.5,
              height: settings.lineHeight,
              fontStyle: FontStyle.italic,
              color: palette.secondary,
              fontFamily: font,
            ),
          ),
        );
      case DocBlockType.listItem:
        return Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '•  ',
                style: TextStyle(
                  fontSize: settings.fontSize,
                  height: settings.lineHeight,
                  color: palette.accent,
                ),
              ),
              Expanded(
                child: Text(
                  block.text,
                  style: _paragraphStyle(
                    palette,
                    settings,
                    bold: block.bold,
                    italic: block.italic,
                  ),
                ),
              ),
            ],
          ),
        );
      case DocBlockType.paragraph:
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(
            block.text,
            style: _paragraphStyle(
              palette,
              settings,
              bold: block.bold,
              italic: block.italic,
            ),
          ),
        );
    }
  }

  TextStyle _paragraphStyle(
    _ReaderPalette palette,
    ReaderSettings settings, {
    bool bold = false,
    bool italic = false,
  }) {
    return TextStyle(
      fontSize: settings.fontSize,
      height: settings.lineHeight,
      color: palette.text,
      fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      fontFamily: settings.serifFont ? 'serif' : null,
      letterSpacing: 0.05,
    );
  }

  Widget _bottomBar(_ReaderPalette palette, int count) {
    final bool hasPrevious = _chapter > 0;
    final bool hasNext = _chapter < count - 1;
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: palette.divider, width: 0.6)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
      child: Row(
        children: <Widget>[
          _NavButton(
            icon: Icons.chevron_left_rounded,
            label: 'Anterior',
            enabled: hasPrevious,
            color: palette.text,
            onTap: () => _goChapter(_chapter - 1),
          ),
          Expanded(
            child: Text(
              '${_chapter + 1} / $count',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: palette.secondary),
            ),
          ),
          _NavButton(
            icon: Icons.chevron_right_rounded,
            label: 'Siguiente',
            enabled: hasNext,
            color: palette.text,
            trailing: true,
            onTap: () => _goChapter(_chapter + 1),
          ),
        ],
      ),
    );
  }
}

class _ReaderPalette {
  const _ReaderPalette(
    this.background,
    this.text,
    this.secondary,
    this.divider,
    this.accent,
  );

  final Color background;
  final Color text;
  final Color secondary;
  final Color divider;
  final Color accent;
}

_ReaderPalette _palette(TextThemeMode mode, Brightness brightness) {
  const _ReaderPalette light = _ReaderPalette(
    Colors.white,
    Color(0xFF111114),
    Color(0xFF7A7A80),
    Color(0xFFE5E5EA),
    TomoTheme.accent,
  );
  const _ReaderPalette sepia = _ReaderPalette(
    Color(0xFFF7EFDD),
    Color(0xFF3B3020),
    Color(0xFF8B7A58),
    Color(0xFFE5D8BA),
    Color(0xFFA9742A),
  );
  const _ReaderPalette dark = _ReaderPalette(
    Color(0xFF000000),
    Color(0xFFE7E7E9),
    Color(0xFF8E8E93),
    Color(0xFF2C2C2E),
    TomoTheme.accent,
  );
  switch (mode) {
    case TextThemeMode.light:
      return light;
    case TextThemeMode.sepia:
      return sepia;
    case TextThemeMode.dark:
      return dark;
    case TextThemeMode.system:
      return brightness == Brightness.dark ? dark : light;
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.color,
    required this.onTap,
    this.trailing = false,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final Color color;
  final VoidCallback onTap;
  final bool trailing;

  @override
  Widget build(BuildContext context) {
    final Color effective = enabled ? color : color.withValues(alpha: 0.25);
    final Widget content = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (!trailing) Icon(icon, size: 20, color: effective),
        if (!trailing) const SizedBox(width: 2),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: effective,
          ),
        ),
        if (trailing) const SizedBox(width: 2),
        if (trailing) Icon(icon, size: 20, color: effective),
      ],
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: content,
      ),
    );
  }
}
