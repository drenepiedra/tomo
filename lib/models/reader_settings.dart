import 'package:flutter/material.dart';

enum TextThemeMode { system, light, sepia, dark }

class ReaderSettings {
  ReaderSettings({
    required this.themeMode,
    required this.rightToLeft,
    required this.verticalScroll,
    required this.keepScreenOn,
    required this.brightness,
    required this.fontSize,
    required this.lineHeight,
    required this.serifFont,
    required this.textThemeMode,
    required this.sortMode,
    required this.comicBackground,
    required this.libraryView,
  });

  final ThemeMode themeMode;
  final bool rightToLeft;
  final bool verticalScroll;
  final bool keepScreenOn;
  final double brightness;
  final double fontSize;
  final double lineHeight;
  final bool serifFont;
  final TextThemeMode textThemeMode;
  final int sortMode;
  final int comicBackground;
  final int libraryView;

  bool get libraryAsList => libraryView == 1;

  factory ReaderSettings.defaults() => ReaderSettings(
    themeMode: ThemeMode.system,
    rightToLeft: true,
    verticalScroll: false,
    keepScreenOn: true,
    brightness: 1.0,
    fontSize: 18,
    lineHeight: 1.65,
    serifFont: true,
    textThemeMode: TextThemeMode.system,
    sortMode: 0,
    comicBackground: 0,
    libraryView: 0,
  );

  ReaderSettings copyWith({
    ThemeMode? themeMode,
    bool? rightToLeft,
    bool? verticalScroll,
    bool? keepScreenOn,
    double? brightness,
    double? fontSize,
    double? lineHeight,
    bool? serifFont,
    TextThemeMode? textThemeMode,
    int? sortMode,
    int? comicBackground,
    int? libraryView,
  }) {
    return ReaderSettings(
      themeMode: themeMode ?? this.themeMode,
      rightToLeft: rightToLeft ?? this.rightToLeft,
      verticalScroll: verticalScroll ?? this.verticalScroll,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      brightness: brightness ?? this.brightness,
      fontSize: fontSize ?? this.fontSize,
      lineHeight: lineHeight ?? this.lineHeight,
      serifFont: serifFont ?? this.serifFont,
      textThemeMode: textThemeMode ?? this.textThemeMode,
      sortMode: sortMode ?? this.sortMode,
      comicBackground: comicBackground ?? this.comicBackground,
      libraryView: libraryView ?? this.libraryView,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'themeMode': themeMode.index,
    'rightToLeft': rightToLeft,
    'verticalScroll': verticalScroll,
    'keepScreenOn': keepScreenOn,
    'brightness': brightness,
    'fontSize': fontSize,
    'lineHeight': lineHeight,
    'serifFont': serifFont,
    'textThemeMode': textThemeMode.name,
    'sortMode': sortMode,
    'comicBackground': comicBackground,
    'libraryView': libraryView,
  };

  factory ReaderSettings.fromJson(Map<String, dynamic> json) {
    final ReaderSettings base = ReaderSettings.defaults();
    final int themeIndex =
        (json['themeMode'] as num?)?.toInt() ?? base.themeMode.index;
    final int safeThemeIndex = themeIndex < 0
        ? 0
        : (themeIndex >= ThemeMode.values.length
              ? ThemeMode.values.length - 1
              : themeIndex);
    final String textThemeName =
        json['textThemeMode'] as String? ?? base.textThemeMode.name;
    return ReaderSettings(
      themeMode: ThemeMode.values[safeThemeIndex],
      rightToLeft: json['rightToLeft'] as bool? ?? base.rightToLeft,
      verticalScroll: json['verticalScroll'] as bool? ?? base.verticalScroll,
      keepScreenOn: json['keepScreenOn'] as bool? ?? base.keepScreenOn,
      brightness: (json['brightness'] as num?)?.toDouble() ?? base.brightness,
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? base.fontSize,
      lineHeight: (json['lineHeight'] as num?)?.toDouble() ?? base.lineHeight,
      serifFont: json['serifFont'] as bool? ?? base.serifFont,
      textThemeMode: TextThemeMode.values.firstWhere(
        (TextThemeMode mode) => mode.name == textThemeName,
        orElse: () => base.textThemeMode,
      ),
      sortMode: (json['sortMode'] as num?)?.toInt() ?? base.sortMode,
      comicBackground:
          (json['comicBackground'] as num?)?.toInt() ?? base.comicBackground,
      libraryView: (json['libraryView'] as num?)?.toInt() ?? base.libraryView,
    );
  }
}
