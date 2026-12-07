import 'package:flutter/material.dart';

double sheetBottomInset(BuildContext context) {
  return MediaQuery.of(context).viewPadding.bottom;
}

EdgeInsets sheetContentPadding(
  BuildContext context, {
  double left = 24,
  double top = 4,
  double right = 24,
  double bottom = 28,
}) {
  return EdgeInsets.fromLTRB(
    left,
    top,
    right,
    bottom + sheetBottomInset(context),
  );
}
