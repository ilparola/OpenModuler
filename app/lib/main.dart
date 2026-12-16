import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path_provider/path_provider.dart';

import 'app_state.dart';
import 'model/library.dart';
import 'ui/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final catalog = await loadBundledCatalog();
  // la libreria delle setlist: Documenti/OpenModuler/Setlist
  final docs = await getApplicationDocumentsDirectory();
  final sep = Platform.pathSeparator;
  final library = SetlistLibrary(Directory('${docs.path}${sep}OpenModuler${sep}Setlist'));
  final state = AppState(catalog, library: library);
  await state.init();
  state.startAutoConnect();
  runApp(OpenModulerApp(state: state));
}

class OpenModulerApp extends StatelessWidget {
  const OpenModulerApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF2F7DF6),
      brightness: Brightness.dark,
      surface: const Color(0xFF111316),
    );
    return MaterialApp(
      title: 'OpenModuler',
      debugShowCheckedModeBanner: false,
      locale: const Locale('it'),
      supportedLocales: const [Locale('it')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        colorScheme: scheme,
        useMaterial3: true,
        fontFamily: 'Inter',
        scaffoldBackgroundColor: const Color(0xFF0B0C0E),
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
      ),
      home: HomePage(state: state),
    );
  }
}
