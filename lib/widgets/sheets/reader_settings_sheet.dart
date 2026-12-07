import 'package:flutter/material.dart';

import '../../models/book.dart';
import '../../models/reader_settings.dart';
import '../../services/native_bridge.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../segmented_control.dart';
import '../sheet_insets.dart';

class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({super.key, required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (BuildContext context, Widget? child) {
        final ReaderSettings settings = AppState.instance.settings;
        final TomoColors colors = TomoColors.of(context);
        final bool comic = book.format.isComic;
        return SafeArea(
          top: false,
          bottom: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.86,
            ),
            child: SingleChildScrollView(
              padding: sheetContentPadding(
                context,
                left: 24,
                top: 4,
                bottom: 28,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        'Lectura',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: colors.text,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: colors.secondary,
                        ),
                      ),
                    ],
                  ),
                  if (comic) ...<Widget>[
                    const _SectionLabel('Dirección de lectura'),
                    SegmentedControl<bool>(
                      value: settings.rightToLeft,
                      options: const <SegmentedOption<bool>>[
                        SegmentedOption<bool>(true, 'Manga (RTL)'),
                        SegmentedOption<bool>(false, 'Occidental (LTR)'),
                      ],
                      onChanged: (bool value) {
                        AppState.instance.updateSettings(
                          settings.copyWith(rightToLeft: value),
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    const _SectionLabel('Modo de página'),
                    SegmentedControl<bool>(
                      value: settings.verticalScroll,
                      options: const <SegmentedOption<bool>>[
                        SegmentedOption<bool>(false, 'Página a página'),
                        SegmentedOption<bool>(true, 'Tira vertical'),
                      ],
                      onChanged: (bool value) {
                        AppState.instance.updateSettings(
                          settings.copyWith(verticalScroll: value),
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    const _SectionLabel('Fondo del lector'),
                    Row(
                      children: <Widget>[
                        _Swatch(
                          color: Colors.black,
                          selected: settings.comicBackground == 0,
                          onTap: () => AppState.instance.updateSettings(
                            settings.copyWith(comicBackground: 0),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _Swatch(
                          color: const Color(0xFF1A1A1C),
                          selected: settings.comicBackground == 1,
                          onTap: () => AppState.instance.updateSettings(
                            settings.copyWith(comicBackground: 1),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _Swatch(
                          color: Colors.white,
                          selected: settings.comicBackground == 2,
                          onTap: () => AppState.instance.updateSettings(
                            settings.copyWith(comicBackground: 2),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _SliderRow(
                      label: 'Brillo',
                      valueLabel: '${(settings.brightness * 100).round()}%',
                      value: settings.brightness,
                      min: 0.35,
                      max: 1,
                      divisions: 13,
                      onChanged: (double value) => AppState.instance
                          .updateSettings(settings.copyWith(brightness: value)),
                    ),
                  ] else ...<Widget>[
                    const _SectionLabel('Tema de lectura'),
                    SegmentedControl<TextThemeMode>(
                      compact: true,
                      value: settings.textThemeMode,
                      options: const <SegmentedOption<TextThemeMode>>[
                        SegmentedOption<TextThemeMode>(
                          TextThemeMode.system,
                          'Auto',
                        ),
                        SegmentedOption<TextThemeMode>(
                          TextThemeMode.light,
                          'Claro',
                        ),
                        SegmentedOption<TextThemeMode>(
                          TextThemeMode.sepia,
                          'Sépia',
                        ),
                        SegmentedOption<TextThemeMode>(
                          TextThemeMode.dark,
                          'Oscuro',
                        ),
                      ],
                      onChanged: (TextThemeMode value) {
                        AppState.instance.updateSettings(
                          settings.copyWith(textThemeMode: value),
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    const _SectionLabel('Tipografía'),
                    SegmentedControl<bool>(
                      value: settings.serifFont,
                      options: const <SegmentedOption<bool>>[
                        SegmentedOption<bool>(false, 'Sans'),
                        SegmentedOption<bool>(true, 'Serif'),
                      ],
                      onChanged: (bool value) {
                        AppState.instance.updateSettings(
                          settings.copyWith(serifFont: value),
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    _SliderRow(
                      label: 'Tamaño de letra',
                      valueLabel: settings.fontSize.round().toString(),
                      value: settings.fontSize,
                      min: 14,
                      max: 30,
                      divisions: 16,
                      onChanged: (double value) => AppState.instance
                          .updateSettings(settings.copyWith(fontSize: value)),
                    ),
                    _SliderRow(
                      label: 'Interlineado',
                      valueLabel: settings.lineHeight.toStringAsFixed(2),
                      value: settings.lineHeight,
                      min: 1.3,
                      max: 2.2,
                      divisions: 18,
                      onChanged: (double value) => AppState.instance
                          .updateSettings(settings.copyWith(lineHeight: value)),
                    ),
                  ],
                  const SizedBox(height: 6),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Mantener pantalla encendida',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: colors.text,
                      ),
                    ),
                    subtitle: Text(
                      'Evita que la pantalla se apague mientras lees',
                      style: TextStyle(fontSize: 12, color: colors.secondary),
                    ),
                    value: settings.keepScreenOn,
                    onChanged: (bool value) {
                      NativeBridge.setKeepScreenOn(value);
                      AppState.instance.updateSettings(
                        settings.copyWith(keepScreenOn: value),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: TomoColors.of(context).secondary,
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? TomoTheme.accent : TomoColors.of(context).divider,
            width: selected ? 2.5 : 1,
          ),
        ),
      ),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: colors.text,
              ),
            ),
            const Spacer(),
            Text(
              valueLabel,
              style: TextStyle(fontSize: 12.5, color: colors.secondary),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
