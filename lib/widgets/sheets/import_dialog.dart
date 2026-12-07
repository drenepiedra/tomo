import 'package:flutter/material.dart';

import '../../models/import_candidate.dart';
import '../../state/app_state.dart';
import '../../theme.dart';

class ImportDialog extends StatefulWidget {
  const ImportDialog({
    super.key,
    required this.candidates,
    this.collectionName,
    this.collectionSourceUri,
  });

  final List<ImportCandidate> candidates;
  final String? collectionName;
  final String? collectionSourceUri;

  @override
  State<ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<ImportDialog> {
  double _progress = 0;
  String _label = 'Preparando archivos…';
  bool _done = false;
  ImportResult? _result;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _run();
    });
  }

  Future<void> _run() async {
    final ImportResult result = await AppState.instance.importCandidates(
      widget.candidates,
      collectionName: widget.collectionName,
      collectionSourceUri: widget.collectionSourceUri,
      onProgress: (double progress, String label) {
        if (!mounted) return;
        setState(() {
          _progress = progress;
          _label = label;
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _done = true;
      _result = result;
      _progress = 1;
    });
    // Keep the dialog open when there is something to read: errors or the
    // CBR diagnostic (format, entries, images, free space).
    if (result.failed > 0 || result.notes.isNotEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    final ImportResult? result = _result;
    final bool hasDetails =
        _done &&
        result != null &&
        (result.errors.isNotEmpty || result.notes.isNotEmpty);
    final bool hasErrors = _done && result != null && result.failed > 0;

    return PopScope(
      canPop: _done,
      child: Dialog(
        backgroundColor: colors.card,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color:
                      (hasErrors ? const Color(0xFFFF6B6B) : TomoTheme.accent)
                          .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  _done
                      ? (hasErrors
                            ? Icons.error_outline_rounded
                            : Icons.check_rounded)
                      : Icons.auto_stories_rounded,
                  color: hasErrors ? const Color(0xFFFF6B6B) : TomoTheme.accent,
                  size: 30,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                _done
                    ? (hasErrors ? 'Importación con incidencias' : 'Listo')
                    : 'Añadiendo a la biblioteca',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: colors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _done ? _summary(result) : _label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: colors.secondary),
              ),
              const SizedBox(height: 20),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _progress <= 0 ? null : _progress,
                  minHeight: 5,
                  backgroundColor: colors.chip,
                  color: TomoTheme.accent,
                ),
              ),
              if (hasDetails) ...<Widget>[
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'DIAGNÓSTICO',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: colors.secondary,
                    ),
                  ),
                ),
                const SizedBox(height: 7),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 190),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: colors.chip,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        for (final String note in result.notes)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 7),
                            child: Text(
                              note,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colors.text,
                                height: 1.35,
                              ),
                            ),
                          ),
                        for (final String error in result.errors)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 7),
                            child: Text(
                              error,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: Color(0xFFFF6B6B),
                                height: 1.35,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_done) ...<Widget>[
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(result),
                    child: const Text('Cerrar'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _summary(ImportResult? result) {
    if (result == null) return '';
    if (result.failed == 0) {
      if (result.imported == 1) return '1 archivo añadido a tu biblioteca';
      return '${result.imported} archivos añadidos a tu biblioteca';
    }
    if (result.imported == 0) {
      return result.failed == 1
          ? 'No se pudo añadir el archivo'
          : 'No se pudo añadir ningún archivo';
    }
    return '${result.imported} añadidos · ${result.failed} con errores';
  }
}
