import 'package:flutter/material.dart';

import '../models/book.dart';
import '../models/library_collection.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/book_cover.dart';
import '../widgets/book_list_tile.dart';
import '../widgets/sheets/book_details_sheet.dart';
import 'reader_screen.dart';

class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key, required this.collection});

  final LibraryCollection collection;

  void _openReader(BuildContext context, Book book) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ReaderScreen(book: book),
      ),
    );
  }

  void _openDetails(BuildContext context, Book book) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) {
        return BookDetailsSheet(
          book: book,
          onRead: () {
            Navigator.of(sheetContext).pop();
            _openReader(context, book);
          },
        );
      },
    );
  }

  Future<void> _delete(BuildContext context) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final TomoColors colors = TomoColors.of(dialogContext);
        return AlertDialog(
          backgroundColor: colors.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text('Eliminar carpeta', style: TextStyle(color: colors.text)),
          content: Text(
            'Se eliminarán «${collection.name}» y todos los tomos que contiene.',
            style: TextStyle(color: colors.secondary, height: 1.45),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFF3B30),
                foregroundColor: Colors.white,
              ),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;
    await AppState.instance.deleteCollection(collection);
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (BuildContext context, Widget? child) {
        final AppState app = AppState.instance;
        final List<Book> books = app.booksInCollection(collection.id);
        final bool listView = app.settings.libraryAsList;
        final TomoColors colors = TomoColors.of(context);
        final int started = books.where((Book book) => book.isStarted).length;
        return Scaffold(
          backgroundColor: colors.background,
          appBar: AppBar(
            leading: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.chevron_left_rounded, size: 27),
            ),
            titleSpacing: 0,
            title: Text(
              collection.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: <Widget>[
              IconButton(
                tooltip: listView ? 'Ver cuadrícula' : 'Ver lista',
                onPressed: () {
                  app.updateSettings(
                    app.settings.copyWith(libraryView: listView ? 0 : 1),
                  );
                },
                icon: Icon(
                  listView
                      ? Icons.grid_view_rounded
                      : Icons.view_agenda_rounded,
                  size: 21,
                ),
              ),
              PopupMenuButton<String>(
                color: colors.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                onSelected: (String value) {
                  if (value == 'delete') _delete(context);
                },
                itemBuilder: (BuildContext context) =>
                    const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text('Eliminar carpeta'),
                      ),
                    ],
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            bottom: false,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final double width = constraints.maxWidth;
                final int columns = width >= 960 ? 6 : (width >= 660 ? 4 : 2);
                return CustomScrollView(
                  slivers: <Widget>[
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: TomoTheme.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.folder_rounded,
                                color: TomoTheme.accent,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    '${books.length} ${books.length == 1 ? 'tomo' : 'tomos'}',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: colors.text,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    started == 0
                                        ? 'Sin empezar'
                                        : '$started ${started == 1 ? 'empezado' : 'empezados'}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: colors.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (books.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text(
                            'Esta carpeta está vacía.',
                            style: TextStyle(color: colors.secondary),
                          ),
                        ),
                      )
                    else if (listView)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          4,
                          16,
                          24 + MediaQuery.of(context).viewPadding.bottom,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate((
                            BuildContext context,
                            int index,
                          ) {
                            final Book book = books[index];
                            return BookListTile(
                              book: book,
                              onTap: () => _openReader(context, book),
                              onLongPress: () => _openDetails(context, book),
                            );
                          }, childCount: books.length),
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          8,
                          16,
                          24 + MediaQuery.of(context).viewPadding.bottom,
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
                              onTap: () => _openReader(context, book),
                              onLongPress: () => _openDetails(context, book),
                            );
                          }, childCount: books.length),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}
