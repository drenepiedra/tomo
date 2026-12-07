import 'package:flutter/material.dart';

import '../../theme.dart';
import '../sheet_insets.dart';

class TocSheet extends StatelessWidget {
  const TocSheet({super.key, required this.titles, required this.currentIndex});

  final List<String> titles;
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    final TomoColors colors = TomoColors.of(context);
    return SafeArea(
      top: false,
      bottom: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 12, 8),
              child: Row(
                children: <Widget>[
                  Text(
                    'Índice',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: colors.text,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${titles.length} capítulos',
                    style: TextStyle(fontSize: 12, color: colors.secondary),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: colors.secondary),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.only(
                  bottom: 20 + sheetBottomInset(context),
                ),
                itemCount: titles.length,
                itemBuilder: (BuildContext context, int index) {
                  final bool selected = index == currentIndex;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 2,
                    ),
                    title: Text(
                      titles[index],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.3,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: selected ? TomoTheme.accent : colors.text,
                      ),
                    ),
                    trailing: selected
                        ? const Icon(
                            Icons.play_arrow_rounded,
                            size: 20,
                            color: TomoTheme.accent,
                          )
                        : null,
                    onTap: () => Navigator.of(context).pop(index),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
