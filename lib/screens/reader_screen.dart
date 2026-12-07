import 'package:flutter/material.dart';

import '../models/book.dart';
import 'readers/comic_reader.dart';
import 'readers/text_reader.dart';

class ReaderScreen extends StatelessWidget {
  const ReaderScreen({super.key, required this.book});

  final Book book;

  void _openBook(BuildContext context, Book next) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ReaderScreen(book: next),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (book.format.isComic) {
      return ComicReader(
        book: book,
        onOpenBook: (Book next) => _openBook(context, next),
      );
    }
    return TextReader(
      book: book,
      onOpenBook: (Book next) => _openBook(context, next),
    );
  }
}
