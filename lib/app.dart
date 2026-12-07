import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'state/app_state.dart';
import 'theme.dart';

class TomoApp extends StatelessWidget {
  const TomoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.instance,
      builder: (BuildContext context, Widget? child) {
        return MaterialApp(
          title: 'Tomo',
          debugShowCheckedModeBanner: false,
          theme: TomoTheme.light(),
          darkTheme: TomoTheme.dark(),
          themeMode: AppState.instance.settings.themeMode,
          home: const HomeScreen(),
        );
      },
    );
  }
}
