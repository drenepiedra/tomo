import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/book.dart';
import '../models/import_candidate.dart';
import '../models/library_collection.dart';
import '../screens/collection_screen.dart';
import '../screens/reader_screen.dart';
import '../screens/settings_screen.dart';
import '../services/native_bridge.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/book_cover.dart';
import '../widgets/book_list_tile.dart';
import '../widgets/sheets/book_details_sheet.dart';
import '../widgets/sheets/import_dialog.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickAndImport() async {
    final List<File> temporaryFiles = <File>[];
    final List<String> rejected = <String>[];
    try {
      List<PlatformFile> picked;
      try {
        // FileType.any avoids Android's MIME translation dropping .cbr, which
        // has no reliable MIME type on many devices. The extension is checked
        // below, inside the app.
        picked = await FilePicker.pickFiles(
          type: FileType.any,
          dialogTitle: 'Elegir archivo (CBZ, CBR, PDF, EPUB o DOCX)',
        );
      } on PlatformException catch (error) {
        if (!mounted) return;
        _snack('No se pudo abrir el selector: ${error.message ?? error.code}');
        return;
      } on MissingPluginException {
        if (!mounted) return;
        _snack(
          'El selector de archivos no está disponible en este dispositivo.',
        );
        return;
      }

      if (!mounted) return;
      if (picked.isEmpty) {
        _snack(
          'No se seleccionó ningún archivo. Formatos admitidos: CBZ, CBR, PDF, EPUB y DOCX.',
        );
        return;
      }

      final List<ImportCandidate> candidates = <ImportCandidate>[];
      for (int index = 0; index < picked.length; index++) {
        final PlatformFile file = picked[index];
        final String name = file.name.trim();
        final String extension = importExtensionOf(
          name,
          fallbackExtension: file.extension,
        );
        if (bookFormatFromExtension(extension) == null) {
          rejected.add(name.isEmpty ? 'archivo sin nombre' : name);
          continue;
        }

        String? path = file.path;
        bool copiedToTemp = false;
        if (path == null || path.isEmpty) {
          final File temp = File(
            p.join(
              Directory.systemTemp.path,
              'tomo_import_${DateTime.now().microsecondsSinceEpoch}_$index.$extension',
            ),
          );
          final IOSink sink = temp.openWrite();
          try {
            await for (final List<int> chunk in file.readAsByteStream()) {
              sink.add(chunk);
            }
          } finally {
            await sink.close();
          }
          temporaryFiles.add(temp);
          path = temp.path;
          copiedToTemp = true;
        }

        candidates.add(
          ImportCandidate(
            path: path,
            name: name.isEmpty ? p.basename(path) : name,
            extension: extension,
            size: file.lengthSync() ?? await _fileSize(path),
            fromSaf: file.uri.scheme == 'content',
            copiedToTemp: copiedToTemp,
          ),
        );
      }

      if (!mounted) return;
      if (candidates.isEmpty) {
        await _showUnsupported(rejected);
        return;
      }

      final ImportResult? outcome = await showDialog<ImportResult>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) => ImportDialog(candidates: candidates),
      );
      if (!mounted || outcome == null) return;

      if (rejected.isNotEmpty) {
        final String list = rejected.take(3).join(', ');
        final String suffix = rejected.length > 3 ? ' y más' : '';
        final String prefix = outcome.imported > 0
            ? '${outcome.imported} añadidos. '
            : '';
        _snack(
          '$prefix${rejected.length} no compatible(s) omitido(s): $list$suffix',
        );
        return;
      }
      if (outcome.failed > 0) {
        _snack('${outcome.imported} añadidos · ${outcome.failed} con errores');
      } else if (outcome.imported > 0) {
        _snack(
          outcome.imported == 1
              ? '1 archivo añadido'
              : '${outcome.imported} archivos añadidos',
        );
      }
    } catch (error) {
      _snack('No se pudo importar: ${_cleanError(error)}');
    } finally {
      for (final File file in temporaryFiles) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _showImportChooser() async {
    final int? selection = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        final TomoColors colors = TomoColors.of(sheetContext);
        return Container(
          margin: EdgeInsets.fromLTRB(
            12,
            12,
            12,
            12 + MediaQuery.of(sheetContext).viewPadding.bottom,
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          decoration: BoxDecoration(
            color: colors.card,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.divider,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 16),
              _ImportChoice(
                icon: Icons.insert_drive_file_rounded,
                title: 'Archivos',
                subtitle: 'CBZ, CBR, PDF, EPUB o DOCX',
                onTap: () => Navigator.of(sheetContext).pop(0),
              ),
              const SizedBox(height: 8),
              _ImportChoice(
                icon: Icons.folder_copy_rounded,
                title: 'Carpeta completa',
                subtitle: 'Añade todos los tomos que haya dentro',
                onTap: () => Navigator.of(sheetContext).pop(1),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || selection == null) return;
    if (selection == 0) {
      await _pickAndImport();
    } else {
      await _pickFolderAndImport();
    }
  }

  Future<void> _pickFolderAndImport() async {
    try {
      final Uri? directory = await FilePicker.pickDirectory();
      if (!mounted) return;
      if (directory == null) {
        _snack('No se seleccionó ninguna carpeta.');
        return;
      }

      final FolderListing listing = directory.scheme == 'file'
          ? await _localFolderListing(directory.toFilePath())
          : await NativeBridge.listFolder(directory.toString());
      if (!mounted) return;

      final List<ImportCandidate> candidates = <ImportCandidate>[];
      for (final FolderEntry entry in listing.entries) {
        if (!entry.isSupported || entry.name.isEmpty) continue;
        final bool isContent = entry.uri.startsWith('content://');
        candidates.add(
          ImportCandidate(
            path: isContent ? '' : entry.uri,
            name: entry.name,
            extension: entry.extension,
            size: entry.size,
            fromSaf: isContent,
            sourceUri: isContent ? entry.uri : null,
            series: entry.series,
            relativePath: entry.relativePath,
          ),
        );
      }

      if (candidates.isEmpty) {
        if (!mounted) return;
        await _showFolderMessage(
          'Carpeta sin archivos compatibles',
          'No se encontraron CBZ, CBR, PDF, EPUB ni DOCX dentro de "${listing.name}".',
        );
        return;
      }

      final bool? confirmed = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) {
          final TomoColors colors = TomoColors.of(dialogContext);
          final String truncated = listing.truncated
              ? '\nSe alcanzó el límite de 20.000 archivos; puede faltar alguno.'
              : '';
          return AlertDialog(
            backgroundColor: colors.card,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Text(
              'Importar carpeta',
              style: TextStyle(color: colors.text),
            ),
            content: Text(
              '${candidates.length} archivos compatibles · ${formatBytes(listing.totalBytes)}\n'
              '"${listing.name}"$truncated',
              style: TextStyle(color: colors.secondary, height: 1.45),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Importar'),
              ),
            ],
          );
        },
      );
      if (!mounted || confirmed != true) return;

      final ImportResult? outcome = await showDialog<ImportResult>(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext context) => ImportDialog(
          candidates: candidates,
          collectionName: listing.name,
          collectionSourceUri: directory.toString(),
        ),
      );
      if (!mounted || outcome == null) return;
      if (outcome.failed > 0) {
        _snack('${outcome.imported} añadidos · ${outcome.failed} con errores');
      } else if (outcome.imported > 0) {
        _snack(
          outcome.imported == 1
              ? '1 archivo añadido'
              : '${outcome.imported} archivos añadidos',
        );
      }
    } catch (error) {
      _snack('No se pudo importar la carpeta: ${_cleanError(error)}');
    }
  }

  Future<FolderListing> _localFolderListing(String rootPath) async {
    final Directory root = Directory(rootPath);
    if (!await root.exists()) throw Exception('Carpeta no encontrada');
    final List<FolderEntry> entries = <FolderEntry>[];
    await for (final FileSystemEntity entity in root.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      final String name = p.basename(entity.path);
      if (bookFormatFromExtension(importExtensionOf(name)) == null) continue;
      final String relativePath = p
          .relative(entity.path, from: rootPath)
          .replaceAll('\\', '/');
      final String parent = p.dirname(relativePath);
      entries.add(
        FolderEntry(
          name: name,
          uri: entity.path,
          relativePath: relativePath,
          size: await entity.length(),
          series: parent == '.' ? p.basename(rootPath) : p.basename(parent),
        ),
      );
    }
    entries.sort(
      (FolderEntry a, FolderEntry b) =>
          a.relativePath.toLowerCase().compareTo(b.relativePath.toLowerCase()),
    );
    return FolderListing(name: p.basename(rootPath), entries: entries);
  }

  Future<void> _showFolderMessage(String title, String message) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        final TomoColors colors = TomoColors.of(dialogContext);
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text(title, style: TextStyle(color: colors.text)),
          content: Text(
            message,
            style: TextStyle(color: colors.secondary, height: 1.45),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Entendido'),
            ),
          ],
        );
      },
    );
  }

  Future<int?> _fileSize(String path) async {
    try {
      return await File(path).length();
    } catch (_) {
      return null;
    }
  }

  String _cleanError(Object error) {
    final String text = error.toString();
    return text.startsWith('Exception: ') ? text.substring(11) : text;
  }

  Future<void> _showUnsupported(List<String> names) async {
    final List<String> shown = names.take(6).toList(growable: false);
    String detail =
        unsupportedImportMessage(shown) ??
        'El archivo seleccionado no es compatible.';
    if (names.length > shown.length) {
      detail += ' Y ${names.length - shown.length} archivo(s) más.';
    }
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        final TomoColors colors = TomoColors.of(dialogContext);
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text(
            'Formato no compatible',
            style: TextStyle(color: colors.text),
          ),
          content: Text(
            detail,
            style: TextStyle(color: colors.secondary, height: 1.4),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Entendido'),
            ),
          ],
        );
      },
    );
  }

  void _openReader(Book book) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ReaderScreen(book: book),
      ),
    );
  }

  void _openDetails(Book book) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) {
        return BookDetailsSheet(
          book: book,
          onRead: () {
            Navigator.of(sheetContext).pop();
            _openReader(book);
          },
        );
      },
    );
  }

  void _openCollection(LibraryCollection collection) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) =>
            CollectionScreen(collection: collection),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (BuildContext context, Widget? child) {
        final AppState app = AppState.instance;
        final TomoColors colors = TomoColors.of(context);
        final int sort = app.settings.sortMode;
        final bool listView = app.settings.libraryAsList;
        final List<Book> books = app.visibleBooks(
          query: _query,
          filter: 0,
          sort: sort,
          onlyStandalone: true,
        );
        final List<LibraryCollection> collections = app.visibleCollections(
          query: _query,
          filter: 0,
          sort: sort,
        );
        final bool noItems = books.isEmpty && collections.isEmpty;
        final Book? last = app.lastRead;
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double width = constraints.maxWidth;
                final int columns = width >= 960 ? 6 : (width >= 660 ? 4 : 2);
                return CustomScrollView(
                  slivers: <Widget>[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 10, 16, 0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    'Tomo',
                                    style: TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -1.2,
                                      height: 1.05,
                                      color: colors.text,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${app.books.length} ${app.books.length == 1 ? 'título' : 'títulos'}'
                                    '${app.collections.isEmpty ? '' : ' · ${app.collections.length} ${app.collections.length == 1 ? 'carpeta' : 'carpetas'}'}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: colors.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _CircleButton(
                              icon: Icons.tune_rounded,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (BuildContext context) =>
                                        const SettingsScreen(),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: colors.chip,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: <Widget>[
                              Icon(
                                Icons.search_rounded,
                                size: 19,
                                color: colors.secondary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: TextField(
                                  controller: _search,
                                  onChanged: (String value) {
                                    setState(() => _query = value);
                                  },
                                  textInputAction: TextInputAction.search,
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: colors.text,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Buscar en tu biblioteca',
                                    hintStyle: TextStyle(
                                      fontSize: 15,
                                      color: colors.secondary,
                                    ),
                                  ),
                                ),
                              ),
                              if (_query.isNotEmpty)
                                GestureDetector(
                                  onTap: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 17,
                                    color: colors.secondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 10, 0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: <Widget>[
                            IconButton(
                              tooltip: listView
                                  ? 'Ver cuadrícula'
                                  : 'Ver lista',
                              onPressed: () {
                                app.updateSettings(
                                  app.settings.copyWith(
                                    libraryView: listView ? 0 : 1,
                                  ),
                                );
                              },
                              icon: Icon(
                                listView
                                    ? Icons.grid_view_rounded
                                    : Icons.view_agenda_rounded,
                                size: 21,
                                color: colors.secondary,
                              ),
                            ),
                            PopupMenuButton<int>(
                              initialValue: sort,
                              onSelected: (int value) {
                                AppState.instance.updateSettings(
                                  AppState.instance.settings.copyWith(
                                    sortMode: value,
                                  ),
                                );
                              },
                              color: colors.card,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              icon: Icon(
                                Icons.sort_rounded,
                                size: 21,
                                color: colors.secondary,
                              ),
                              itemBuilder: (BuildContext context) =>
                                  const <PopupMenuEntry<int>>[
                                    PopupMenuItem<int>(
                                      value: 0,
                                      child: Text('Recientes'),
                                    ),
                                    PopupMenuItem<int>(
                                      value: 1,
                                      child: Text('Título (A-Z)'),
                                    ),
                                    PopupMenuItem<int>(
                                      value: 2,
                                      child: Text('Añadidos'),
                                    ),
                                  ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (last != null && last.isStarted)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                          child: _ContinueCard(
                            book: last,
                            onTap: () => _openReader(last),
                          ),
                        ),
                      ),
                    if (collections.isNotEmpty) ...<Widget>[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
                          child: _SectionHeader(
                            title: 'Carpetas',
                            count: collections.length,
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: 132,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: collections.length,
                            separatorBuilder:
                                (BuildContext context, int index) =>
                                    const SizedBox(width: 10),
                            itemBuilder: (BuildContext context, int index) {
                              final LibraryCollection collection =
                                  collections[index];
                              return _CollectionCard(
                                collection: collection,
                                onTap: () => _openCollection(collection),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                    if (books.isNotEmpty && collections.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
                          child: _SectionHeader(
                            title: 'Archivos',
                            count: books.length,
                          ),
                        ),
                      ),
                    if (books.isNotEmpty)
                      listView
                          ? SliverPadding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                4,
                                16,
                                100,
                              ),
                              sliver: SliverList(
                                delegate: SliverChildBuilderDelegate((
                                  BuildContext context,
                                  int index,
                                ) {
                                  final Book book = books[index];
                                  return BookListTile(
                                    book: book,
                                    onTap: () => _openReader(book),
                                    onLongPress: () => _openDetails(book),
                                  );
                                }, childCount: books.length),
                              ),
                            )
                          : SliverPadding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                4,
                                16,
                                100,
                              ),
                              sliver: SliverGrid(
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      mainAxisSpacing: 24,
                                      crossAxisSpacing: 14,
                                      childAspectRatio: 0.55,
                                    ),
                                delegate: SliverChildBuilderDelegate((
                                  BuildContext context,
                                  int index,
                                ) {
                                  final Book book = books[index];
                                  return BookTile(
                                    book: book,
                                    onTap: () => _openReader(book),
                                    onLongPress: () => _openDetails(book),
                                  );
                                }, childCount: books.length),
                              ),
                            ),
                    if (noItems)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: app.books.isEmpty && app.collections.isEmpty
                            ? _EmptyLibrary(
                                onImport: _pickAndImport,
                                onImportFolder: _pickFolderAndImport,
                              )
                            : _NoResults(query: _query),
                      ),
                    if (!noItems)
                      const SliverToBoxAdapter(child: SizedBox(height: 20)),
                  ],
                );
              },
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _showImportChooser,
            elevation: 0,
            highlightElevation: 0,
            backgroundColor: colors.text,
            foregroundColor: colors.background,
            shape: const StadiumBorder(),
            icon: const Icon(Icons.add_rounded, size: 22),
            label: const Text(
              'Importar',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        );
      },
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: colors.chip, shape: BoxShape.circle),
        child: Icon(icon, size: 20, color: colors.text),
      ),
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.book, required this.onTap});

  final Book book;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colors.divider, width: 0.6),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withValues(
                alpha: colors.isDark ? 0.35 : 0.05,
              ),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 58,
              height: 84,
              child: BookCover(book: book, radius: 10, showFormatBadge: false),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'CONTINUAR LEYENDO',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: colors.secondary,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(height: 9),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: book.readFraction,
                      minHeight: 3.5,
                      backgroundColor: colors.chip,
                      color: TomoTheme.accent,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: TomoTheme.accent,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 24,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onImport, required this.onImportFolder});

  final VoidCallback onImport;
  final VoidCallback onImportFolder;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 20, 40, 120),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 130,
              height: 140,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  Transform.rotate(
                    angle: -0.20,
                    child: Container(
                      width: 70,
                      height: 102,
                      decoration: BoxDecoration(
                        color: colors.chip,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  Transform.rotate(
                    angle: 0.14,
                    child: Container(
                      width: 70,
                      height: 102,
                      decoration: BoxDecoration(
                        color: TomoTheme.accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  Container(
                    width: 74,
                    height: 106,
                    decoration: BoxDecoration(
                      color: colors.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.divider),
                    ),
                    child: Icon(
                      Icons.auto_stories_rounded,
                      size: 30,
                      color: colors.secondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            Text(
              'Tu biblioteca está vacía',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.2,
                color: colors.text,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Importa archivos CBZ, CBR, PDF, EPUB o DOCX, o una carpeta completa con todos tus tomos.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: colors.secondary,
              ),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: onImport,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Importar archivos'),
              style: FilledButton.styleFrom(
                backgroundColor: colors.text,
                foregroundColor: colors.background,
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 13,
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: onImportFolder,
              icon: const Icon(Icons.folder_copy_rounded, size: 19),
              label: const Text('Importar carpeta'),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.text,
                side: BorderSide(color: colors.divider),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                textStyle: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(40, 20, 40, 100),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.search_off_rounded, size: 38, color: colors.secondary),
            const SizedBox(height: 14),
            Text(
              query.isEmpty
                  ? 'No hay títulos en este filtro'
                  : 'Sin resultados',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImportChoice extends StatelessWidget {
  const _ImportChoice({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Material(
      color: colors.chip,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: TomoTheme.accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 21, color: TomoTheme.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 11.5, color: colors.secondary),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: colors.secondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Row(
      children: <Widget>[
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: colors.text,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '$count',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: colors.secondary,
          ),
        ),
      ],
    );
  }
}

class _CollectionCard extends StatelessWidget {
  const _CollectionCard({required this.collection, required this.onTap});

  final LibraryCollection collection;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    final AppState app = AppState.instance;
    final List<Book> books = app.booksInCollection(collection.id);
    final Book? latest = app.collectionLatestBook(collection);
    final double progress = latest?.readFraction ?? 0;
    final String subtitle = latest == null
        ? 'Sin abrir'
        : latest.volume != null
        ? 'Tomo ${latest.volume} · ${(progress * 100).round()}%'
        : '${(progress * 100).round()}% leído';
    return SizedBox(
      width: 190,
      child: Material(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.divider, width: 0.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: TomoTheme.accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.folder_rounded,
                        color: TomoTheme.accent,
                        size: 19,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${books.length} ${books.length == 1 ? 'tomo' : 'tomos'}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: colors.secondary,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  collection.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.2,
                    letterSpacing: -0.1,
                    color: colors.text,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: colors.secondary),
                ),
                if (progress > 0.001) ...<Widget>[
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                      backgroundColor: colors.chip,
                      color: TomoTheme.accent,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
