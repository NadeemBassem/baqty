import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'api.dart';
import 'home_page.dart';
import 'onboarding.dart';
import 'theme.dart';

void main() {
  runApp(const BaqtyApp());
}

class BaqtyApp extends StatelessWidget {
  const BaqtyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData base = ThemeData.dark(useMaterial3: true);
    return MaterialApp(
      title: 'باقتي',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        scaffoldBackgroundColor: kBg,
        colorScheme: base.colorScheme.copyWith(
          primary: kLime,
          secondary: kLime,
          surface: kSurface,
          onPrimary: Colors.black,
          onSurface: kText,
          error: kWarn,
        ),
        textTheme: base.textTheme.apply(bodyColor: kText, displayColor: kText),
        appBarTheme: const AppBarTheme(
          backgroundColor: kBg,
          surfaceTintColor: kBg,
          elevation: 0,
          centerTitle: true,
        ),
        snackBarTheme: const SnackBarThemeData(
          backgroundColor: kSurface2,
          contentTextStyle: TextStyle(color: kText),
        ),
        dialogTheme: base.dialogTheme.copyWith(backgroundColor: kSurface),
      ),
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (BuildContext context, Widget? child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const RootPage(),
    );
  }
}

class RootPage extends StatefulWidget {
  const RootPage({super.key});

  @override
  State<RootPage> createState() => _RootPageState();
}

class _RootPageState extends State<RootPage> {
  QuotaState? _s;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final QuotaState s = await Baqty.state();
    if (mounted) setState(() => _s = s);
  }

  @override
  Widget build(BuildContext context) {
    final QuotaState? s = _s;
    if (s == null) {
      return const Scaffold(
        backgroundColor: kBg,
        body: Center(child: CircularProgressIndicator(color: kLime)),
      );
    }
    if (!s.onboarded) {
      return OnboardingPage(
        onFinish: () async {
          await Baqty.setOnboarded();
          await _load();
        },
      );
    }
    return const HomePage();
  }
}
