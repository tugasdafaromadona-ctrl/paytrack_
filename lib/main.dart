import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart'; // dibuat otomatis oleh: flutterfire configure
import 'l10n.dart';
import 'notif.dart';
import 'theme.dart';
import 'screens/auth.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await initializeDateFormatting();
  final p = await SharedPreferences.getInstance();
  themeMode.value = p.getBool('dark') == true ? ThemeMode.dark : ThemeMode.light;
  langNotifier.value = p.getString('lang') == 'en' ? 'en' : 'id';
  FirebaseAuth.instance.setLanguageCode(langNotifier.value);
  await Notif.init();
  runApp(const PayTrackApp());
}

class PayTrackApp extends StatefulWidget {
  const PayTrackApp({super.key});
  @override
  State<PayTrackApp> createState() => _PayTrackAppState();
}

class _PayTrackAppState extends State<PayTrackApp> {
  @override
  void initState() {
    super.initState();
    langNotifier.addListener(_onLang);
  }

  @override
  void dispose() {
    langNotifier.removeListener(_onLang);
    super.dispose();
  }

  // Ganti bahasa: bangun ulang seluruh tampilan agar semua teks ikut berganti.
  void _onLang() {
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      void rebuild(Element e) {
        e.markNeedsBuild();
        e.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    });
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Color>(
        valueListenable: rewardThemeSeed,
        builder: (_, __, ___) => ValueListenableBuilder<ThemeMode>(
        valueListenable: themeMode,
        builder: (_, m, __) => MaterialApp(
          title: 'PayTrack',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: m,
          locale: Locale(langNotifier.value),
          supportedLocales: const [Locale('id'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const SplashScreen(),
        ),
      ));
}
