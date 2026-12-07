import 'dart:io';

import 'package:flutter/material.dart';

import '../../models/book.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../book_cover.dart';
import '../sheet_insets.dart';

class BookDetailsSheet extends StatefulWidget {
  const BookDetailsSheet({super.key, required this.book, required this.onRead});

  final Book book;
  final VoidCallback onRead;

  @override
  State<BookDetailsSheet> createState() => _BookDetailsSheetState();
}

class _BookDetailsSheetState extends State<BookDetailsSheet> {
  Book get book => widget.book;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return SafeArea(
      top: false,
      bottom: false,
      child: SingleChildScrollView(
        padding: sheetContentPadding(context, left: 24, top: 4, bottom: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: SizedBox(
                width: 136,
                height: 204,
                child: BookCover(book: book, radius: 16),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              book.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: colors.text,
              ),
            ),
            if (book.author != null && book.author!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                book.author!,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: colors.secondary),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                _Tag(text: book.format.label),
                _Tag(
                  text: book.format.isComic
                      ? '${book.pageCount} páginas'
                      : '${book.pageCount} capítulos',
                ),
                if (book.favorite) const _Tag(text: 'Favorito'),
              ],
            ),
            if (book.isStarted) ...<Widget>[
              const SizedBox(height: 22),
              Row(
                children: <Widget>[
                  Text(
                    'Progreso',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: colors.text,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${(book.readFraction * 100).round()}%',
                    style: TextStyle(fontSize: 12.5, color: colors.secondary),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: book.readFraction,
                  minHeight: 4,
                  backgroundColor: colors.chip,
                  color: TomoTheme.accent,
                ),
              ),
            ],
            const SizedBox(height: 22),
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: widget.onRead,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.text,
                  foregroundColor: colors.background,
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  book.isStarted ? 'Continuar leyendo' : 'Empezar a leer',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                _Action(
                  icon: book.favorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: 'Favorito',
                  onTap: () {
                    AppState.instance.toggleFavorite(book);
                    setState(() {});
                  },
                ),
                _Action(
                  icon: Icons.drive_file_rename_outline_rounded,
                  label: 'Renombrar',
                  onTap: _rename,
                ),
                _Action(
                  icon: Icons.restart_alt_rounded,
                  label: 'Reiniciar',
                  onTap: () {
                    AppState.instance.resetProgress(book);
                    setState(() {});
                  },
                ),
                _Action(
                  icon: Icons.delete_outline_rounded,
                  label: 'Borrar',
                  danger: true,
                  onTap: _delete,
                ),
              ],
            ),
            const SizedBox(height: 18),
            Divider(color: colors.divider),
            const SizedBox(height: 10),
            _MetaRow(label: 'Formato', value: book.format.label),
            _MetaRow(label: 'Tamaño', value: _size()),
            _MetaRow(label: 'Añadido', value: _date(book.addedAt)),
            _MetaRow(
              label: 'Última lectura',
              value: book.lastOpened == 0
                  ? 'Sin abrir'
                  : _date(book.lastOpened),
            ),
            if (book.format == BookFormat.cbr) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                'Los archivos CBR se extraen con el motor integrado (RAR 4 y RAR 5). No se admiten archivos con contraseña o DRM.',
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.45,
                  color: colors.secondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _rename() async {
    final TextEditingController controller = TextEditingController(
      text: book.title,
    );
    final String? value = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Renombrar'),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Título del libro'),
            onSubmitted: (String text) {
              Navigator.of(dialogContext).pop(text);
            },
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    );
    if (value == null) return;
    AppState.instance.renameBook(book, value);
    if (mounted) setState(() {});
  }

  Future<void> _delete() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Eliminar libro'),
          content: Text(
            'Se eliminará «${book.title}» y todos sus archivos de este dispositivo.',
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
    await AppState.instance.deleteBook(book);
    if (mounted) Navigator.of(context).pop();
  }

  String _size() {
    try {
      final int bytes = File(book.sourcePath).lengthSync();
      if (bytes >= 1024 * 1024) {
        return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      }
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    } catch (_) {
      return '—';
    }
  }

  String _date(int milliseconds) {
    final DateTime date = DateTime.fromMillisecondsSinceEpoch(milliseconds);
    final String day = date.day.toString().padLeft(2, '0');
    final String month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.chip,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: colors.secondary,
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    final Color iconColor = danger ? const Color(0xFFFF453A) : colors.text;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: <Widget>[
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: colors.chip,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, size: 21, color: iconColor),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: danger ? const Color(0xFFFF453A) : colors.secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: <Widget>[
          Text(
            label,
            style: TextStyle(fontSize: 12.5, color: colors.secondary),
          ),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: colors.text,
            ),
          ),
        ],
      ),
    );
  }
}
