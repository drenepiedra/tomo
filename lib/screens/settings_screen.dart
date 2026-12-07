import 'package:flutter/material.dart';

import '../models/reader_settings.dart';
import '../services/native_bridge.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/segmented_control.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (BuildContext context, Widget? child) {
        final ReaderSettings settings = AppState.instance.settings;
        final TomoColors colors = TomoColors.of(context);
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.chevron_left_rounded, size: 26),
            ),
            title: const Text('Ajustes'),
          ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              48 + MediaQuery.of(context).viewPadding.bottom,
            ),
            children: <Widget>[
              const _SectionTitle('Apariencia'),
              _Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const _BlockTitle(
                      'Tema de la aplicación',
                      'Se aplica a toda la interfaz',
                    ),
                    const SizedBox(height: 10),
                    SegmentedControl<ThemeMode>(
                      value: settings.themeMode,
                      options: const <SegmentedOption<ThemeMode>>[
                        SegmentedOption<ThemeMode>(ThemeMode.system, 'Sistema'),
                        SegmentedOption<ThemeMode>(ThemeMode.light, 'Claro'),
                        SegmentedOption<ThemeMode>(ThemeMode.dark, 'Oscuro'),
                      ],
                      onChanged: (ThemeMode value) {
                        AppState.instance.updateSettings(
                          settings.copyWith(themeMode: value),
                        );
                      },
                    ),
                    const SizedBox(height: 20),
                    const _BlockTitle(
                      'Vista de la biblioteca',
                      'Cuadrícula con portadas o lista compacta',
                    ),
                    const SizedBox(height: 10),
                    SegmentedControl<int>(
                      value: settings.libraryView,
                      options: const <SegmentedOption<int>>[
                        SegmentedOption<int>(0, 'Cuadrícula'),
                        SegmentedOption<int>(1, 'Lista'),
                      ],
                      onChanged: (int value) {
                        AppState.instance.updateSettings(
                          settings.copyWith(libraryView: value),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const _SectionTitle('Lectura'),
              _Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const _BlockTitle(
                      'Dirección de lectura',
                      'Manga se lee de derecha a izquierda',
                    ),
                    const SizedBox(height: 10),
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
                    const SizedBox(height: 20),
                    const _BlockTitle(
                      'Modo de página',
                      'Página a página o tira continua',
                    ),
                    const SizedBox(height: 10),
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
                    const SizedBox(height: 20),
                    const _BlockTitle('Fondo del lector', 'Para comics y PDF'),
                    const SizedBox(height: 10),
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
                    const SizedBox(height: 8),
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
              const _SectionTitle('Texto'),
              _Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const _BlockTitle(
                      'Tema de lectura',
                      'Solo para EPUB y documentos de Word',
                    ),
                    const SizedBox(height: 10),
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
                    const SizedBox(height: 20),
                    const _BlockTitle('Tipografía', 'Fuente del texto'),
                    const SizedBox(height: 10),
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
                    const SizedBox(height: 6),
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
                ),
              ),
              const _SectionTitle('Biblioteca'),
              _Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const _BlockTitle(
                      'Orden por defecto',
                      'Cómo se muestran tus títulos',
                    ),
                    const SizedBox(height: 10),
                    SegmentedControl<int>(
                      value: settings.sortMode,
                      options: const <SegmentedOption<int>>[
                        SegmentedOption<int>(0, 'Recientes'),
                        SegmentedOption<int>(1, 'Título'),
                        SegmentedOption<int>(2, 'Añadidos'),
                      ],
                      onChanged: (int value) {
                        AppState.instance.updateSettings(
                          settings.copyWith(sortMode: value),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const _SectionTitle('Formatos compatibles'),
              _Card(
                child: Column(
                  children: const <Widget>[
                    _FormatRow(
                      code: 'CBZ',
                      title: 'Comics en ZIP',
                      detail: 'Carpetas de imágenes, orden natural de páginas',
                    ),
                    _FormatRow(
                      code: 'CBR',
                      title: 'Comics en RAR',
                      detail: 'RAR 4 y RAR 5 con el motor integrado',
                    ),
                    _FormatRow(
                      code: 'PDF',
                      title: 'Documentos PDF',
                      detail: 'Renderizado nativo con zoom y modo tira',
                    ),
                    _FormatRow(
                      code: 'EPUB',
                      title: 'Libros electrónicos',
                      detail: 'Índice, capítulos e imágenes',
                    ),
                    _FormatRow(
                      code: 'DOCX',
                      title: 'Word moderno',
                      detail: 'Texto, títulos e imágenes del documento',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Los archivos con DRM, contraseña o el formato antiguo .doc no se pueden abrir. Todo se procesa en tu dispositivo.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: colors.secondary,
                ),
              ),
              const _SectionTitle('Acerca de'),
              _Card(
                child: Column(
                  children: <Widget>[
                    _InfoRow(label: 'Aplicación', value: 'Tomo'),
                    Divider(color: colors.divider),
                    _InfoRow(label: 'Versión', value: '1.0.0'),
                    Divider(color: colors.divider),
                    _InfoRow(label: 'Motor', value: 'Flutter'),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: TomoColors.of(context).secondary,
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.divider, width: 0.6),
      ),
      child: child,
    );
  }
}

class _BlockTitle extends StatelessWidget {
  const _BlockTitle(this.title, this.subtitle);

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Column(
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

class _FormatRow extends StatelessWidget {
  const _FormatRow({
    required this.code,
    required this.title,
    required this.detail,
  });

  final String code;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: <Widget>[
          Container(
            width: 44,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.chip,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              code,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.4,
                color: colors.text,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.text,
                  ),
                ),
                Text(
                  detail,
                  style: TextStyle(fontSize: 11, color: colors.secondary),
                ),
              ],
            ),
          ),
          const Icon(
            Icons.check_circle_rounded,
            size: 18,
            color: TomoTheme.accent,
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: <Widget>[
          Text(label, style: TextStyle(fontSize: 13, color: colors.secondary)),
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: colors.text,
            ),
          ),
        ],
      ),
    );
  }
}
