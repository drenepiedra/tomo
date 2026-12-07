import 'dart:io';

import 'package:flutter/material.dart';

import '../models/book.dart';
import '../theme.dart';

class BookCover extends StatelessWidget {
  const BookCover({
    super.key,
    required this.book,
    this.radius = 14,
    this.showFormatBadge = true,
  });

  final Book book;
  final double radius;
  final bool showFormatBadge;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: colors.isDark ? 0.45 : 0.14),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            _image(context),
            if (showFormatBadge)
              Positioned(
                left: 7,
                top: 7,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.52),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    book.format.label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            if (book.favorite)
              Positioned(
                right: 7,
                top: 7,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    size: 12,
                    color: Color(0xFFFF6B8A),
                  ),
                ),
              ),
            if (book.isStarted)
              Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  height: 3,
                  child: LinearProgressIndicator(
                    value: book.readFraction,
                    backgroundColor: Colors.black.withValues(alpha: 0.35),
                    color: TomoTheme.accent,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _image(BuildContext context) {
    final String? coverPath = book.coverPath;
    if (coverPath != null && File(coverPath).existsSync()) {
      return Image.file(
        File(coverPath),
        fit: BoxFit.cover,
        cacheWidth: 560,
        gaplessPlayback: true,
        errorBuilder: (BuildContext context, Object error, StackTrace? stack) {
          return _placeholder(context);
        },
      );
    }
    return _placeholder(context);
  }

  Widget _placeholder(BuildContext context) {
    int hash = 0;
    for (final int codeUnit in book.title.codeUnits) {
      hash = (hash * 31 + codeUnit) & 0x7fffffff;
    }
    final double hue = (hash % 360).toDouble();
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color top = HSLColor.fromAHSL(
      1,
      hue,
      0.30,
      isDark ? 0.30 : 0.62,
    ).toColor();
    final Color bottom = HSLColor.fromAHSL(
      1,
      (hue + 34) % 360,
      0.36,
      isDark ? 0.16 : 0.44,
    ).toColor();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[top, bottom],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.auto_stories_rounded,
          size: 30,
          color: Colors.white.withValues(alpha: 0.65),
        ),
      ),
    );
  }
}

class BookTile extends StatelessWidget {
  const BookTile({
    super.key,
    required this.book,
    required this.onTap,
    required this.onLongPress,
  });

  final Book book;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(child: BookCover(book: book)),
          const SizedBox(height: 9),
          Text(
            book.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              height: 1.2,
              letterSpacing: -0.1,
              color: colors.text,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            book.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: colors.secondary),
          ),
        ],
      ),
    );
  }
}
