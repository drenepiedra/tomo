enum BookFormat { cbz, cbr, pdf, epub, docx }

BookFormat? bookFormatFromExtension(String extension) {
  switch (extension.toLowerCase()) {
    case 'cbz':
      return BookFormat.cbz;
    case 'cbr':
      return BookFormat.cbr;
    case 'pdf':
      return BookFormat.pdf;
    case 'epub':
      return BookFormat.epub;
    case 'docx':
      return BookFormat.docx;
  }
  return null;
}

String bookFormatLabel(BookFormat format) {
  switch (format) {
    case BookFormat.cbz:
      return 'CBZ';
    case BookFormat.cbr:
      return 'CBR';
    case BookFormat.pdf:
      return 'PDF';
    case BookFormat.epub:
      return 'EPUB';
    case BookFormat.docx:
      return 'DOCX';
  }
}

extension BookFormatInfo on BookFormat {
  bool get isComic =>
      this == BookFormat.cbz ||
      this == BookFormat.cbr ||
      this == BookFormat.pdf;

  bool get isText => !isComic;

  String get label => bookFormatLabel(this);
}

class BookSeriesInfo {
  const BookSeriesInfo({
    required this.series,
    required this.volume,
    required this.key,
  });

  final String? series;
  final int? volume;
  final String key;
}

BookSeriesInfo parseBookSeries({
  required String title,
  String? series,
  int? volume,
}) {
  String? resolvedSeries = series?.trim();
  int? resolvedVolume = volume;
  if (resolvedSeries != null && resolvedSeries.isEmpty) {
    resolvedSeries = null;
  }
  String cleaned = title.replaceAll(RegExp(r'[_\.]+'), ' ');
  cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();

  RegExpMatch? match;
  final List<RegExp> patterns = <RegExp>[
    RegExp(
      r'^(.*?)[\s\-–—:]*\b(?:tomo|vol(?:umen)?|libro|book|v|#)\s*\.?\s*0*(\d{1,4})(?:\s*\(.*\))?(?:\s*[-–—:].*)?$',
      caseSensitive: false,
    ),
    RegExp(
      r'^(.*?)\s+0*(\d{1,4})(?:\s*\(.*\))?(?:\s*[-–—:].*)?$',
      caseSensitive: false,
    ),
    RegExp(r'^0*(\d{1,4})(?:\s*[-–—:].*)?$', caseSensitive: false),
  ];
  for (final RegExp pattern in patterns) {
    match = pattern.firstMatch(cleaned);
    if (match != null) break;
  }

  if (match != null) {
    if (match.groupCount >= 2) {
      final String candidate = (match.group(1) ?? '').trim();
      final String normalized = candidate
          .replaceAll(RegExp(r'[\s\-–—:,]+$'), '')
          .trim();
      if (normalized.isNotEmpty && !_isGenericSeriesName(normalized)) {
        resolvedSeries = normalized;
      }
      resolvedVolume ??= int.tryParse(match.group(2) ?? '');
    } else {
      resolvedVolume ??= int.tryParse(match.group(1) ?? '');
    }
  }

  if (resolvedSeries != null && resolvedSeries.isEmpty) {
    resolvedSeries = null;
  }
  final String key = normalizeSeriesKey(resolvedSeries ?? '');
  return BookSeriesInfo(
    series: resolvedSeries,
    volume: resolvedVolume,
    key: key,
  );
}

String normalizeSeriesKey(String value) {
  return value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9áéíóúüñ]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

bool _isGenericSeriesName(String value) {
  return RegExp(
    r'^(?:chapter|cap[ií]tulo|capitulo|tomo|vol(?:umen)?|book|libro|parte|part)$',
    caseSensitive: false,
  ).hasMatch(value.trim());
}

class Book {
  Book({
    required this.id,
    required this.title,
    required this.format,
    required this.dir,
    required this.sourcePath,
    required this.pagesDir,
    this.author,
    this.coverPath,
    this.pageCount = 0,
    this.currentPage = 0,
    this.progress = 0,
    this.favorite = false,
    this.series,
    this.volume,
    this.collectionId,
    List<int>? bookmarks,
    int? addedAt,
    int? lastOpened,
  }) : bookmarks = bookmarks ?? <int>[],
       addedAt = addedAt ?? DateTime.now().millisecondsSinceEpoch,
       lastOpened = lastOpened ?? 0;

  final String id;
  String title;
  String? author;
  final BookFormat format;
  final String dir;
  final String sourcePath;
  final String pagesDir;
  String? coverPath;
  int pageCount;
  int currentPage;
  double progress;
  bool favorite;
  String? series;
  int? volume;
  String? collectionId;
  List<int> bookmarks;
  final int addedAt;
  int lastOpened;

  double get readFraction => progress.clamp(0.0, 1.0).toDouble();

  bool get isStarted => progress > 0.001;

  String get subtitle {
    if (format.isComic) {
      return '${format.label} · $pageCount ${pageCount == 1 ? 'página' : 'páginas'}';
    }
    return '${format.label} · $pageCount ${pageCount == 1 ? 'capítulo' : 'capítulos'}';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'author': author,
    'format': format.name,
    'dir': dir,
    'sourcePath': sourcePath,
    'pagesDir': pagesDir,
    'coverPath': coverPath,
    'pageCount': pageCount,
    'currentPage': currentPage,
    'progress': progress,
    'favorite': favorite,
    'series': series,
    'volume': volume,
    'collectionId': collectionId,
    'bookmarks': bookmarks,
    'addedAt': addedAt,
    'lastOpened': lastOpened,
  };

  factory Book.fromJson(Map<String, dynamic> json) {
    final String formatName = json['format'] as String? ?? 'cbz';
    final BookFormat format = BookFormat.values.firstWhere(
      (BookFormat value) => value.name == formatName,
      orElse: () => BookFormat.cbz,
    );
    final List<dynamic> rawBookmarks =
        (json['bookmarks'] as List<dynamic>?) ?? const <dynamic>[];
    return Book(
      id:
          json['id'] as String? ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      title: json['title'] as String? ?? 'Sin título',
      author: json['author'] as String?,
      format: format,
      dir: json['dir'] as String? ?? '',
      sourcePath: json['sourcePath'] as String? ?? '',
      pagesDir: json['pagesDir'] as String? ?? '',
      coverPath: json['coverPath'] as String?,
      pageCount: (json['pageCount'] as num?)?.toInt() ?? 0,
      currentPage: (json['currentPage'] as num?)?.toInt() ?? 0,
      progress: (json['progress'] as num?)?.toDouble() ?? 0,
      favorite: json['favorite'] == true,
      series: (json['series'] as String?)?.trim().isEmpty == true
          ? null
          : (json['series'] as String?)?.trim(),
      volume: (json['volume'] as num?)?.toInt(),
      collectionId: (json['collectionId'] as String?)?.trim().isEmpty == true
          ? null
          : (json['collectionId'] as String?)?.trim(),
      bookmarks: rawBookmarks
          .map((dynamic value) => (value as num).toInt())
          .toList(),
      addedAt: (json['addedAt'] as num?)?.toInt(),
      lastOpened: (json['lastOpened'] as num?)?.toInt(),
    );
  }
}
