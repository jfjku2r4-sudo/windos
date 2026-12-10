import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/local_db.dart';
import 'services/notification_service.dart';
import 'screens/auth_screen.dart';
import 'screens/home_shell.dart';

/// ألوان كل ثيم: الأساسي، الثانوي، الثالث، وهل هو داكن
class AppPalette {
  final String id;
  final String ar;
  final String en;
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final bool dark;
  const AppPalette(this.id, this.ar, this.en, this.primary, this.secondary, this.tertiary,
      {this.dark = false});
}

/// اسم التطبيق
const String kAppNameAr = 'ألمعي';
const String kAppNameEn = 'Almaei';

const List<AppPalette> kPalettes = [
  AppPalette('violet', '💜 بنفسجي', '💜 Violet', Color(0xFF6C2BD9), Color(0xFFFF6B35), Color(0xFF00B4D8)),
  AppPalette('calm', '🌿 هادئ', '🌿 Calm', Color(0xFF059669), Color(0xFFF59E0B), Color(0xFF0EA5E9)),
  AppPalette('night', '🌙 ليلي', '🌙 Night', Color(0xFF6366F1), Color(0xFF22D3EE), Color(0xFFA78BFA), dark: true),
  AppPalette('gold', '👑 ذهبي', '👑 Gold', Color(0xFFD97706), Color(0xFFDC2626), Color(0xFF0D9488)),
  AppPalette('fun', '🍬 مرح', '🍬 Fun', Color(0xFFDB2777), Color(0xFF7C3AED), Color(0xFFF97316)),
  AppPalette('ocean', '🌊 محيط', '🌊 Ocean', Color(0xFF0369A1), Color(0xFF06B6D4), Color(0xFFF59E0B)),
  AppPalette('sunset', '🌅 غروب', '🌅 Sunset', Color(0xFFEA580C), Color(0xFFDB2777), Color(0xFF7C3AED)),
  AppPalette('rose', '🌸 وردي', '🌸 Rose', Color(0xFFE11D48), Color(0xFFF97316), Color(0xFF8B5CF6)),
  AppPalette('mint', '🍃 نعناع', '🍃 Mint', Color(0xFF0D9488), Color(0xFF84CC16), Color(0xFF6366F1)),
  AppPalette('galaxy', '🌌 مجرة', '🌌 Galaxy', Color(0xFF8B5CF6), Color(0xFFEC4899), Color(0xFF38BDF8), dark: true),
  AppPalette('graphite', '🖤 فحمي', '🖤 Graphite', Color(0xFF94A3B8), Color(0xFFF59E0B), Color(0xFF34D399), dark: true),
  AppPalette('neon', '⚡ نيون', '⚡ Neon', Color(0xFF22C55E), Color(0xFF22D3EE), Color(0xFFFACC15), dark: true),
  AppPalette('coffee', '☕ قهوة', '☕ Coffee', Color(0xFF92400E), Color(0xFFB45309), Color(0xFF65A30D)),
];

AppPalette paletteById(String id) =>
    kPalettes.firstWhere((p) => p.id == id, orElse: () => kPalettes.first);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  await LocalDB.instance.init();
  await NotificationService.init();
  final user = await LocalDB.instance.getCurrentUser();
  String lang = 'ar';
  String theme = 'violet';
  bool dark = false;
  try {
    final prefs = await SharedPreferences.getInstance();
    lang = prefs.getString('lang') ?? 'ar';
    theme = prefs.getString('theme') ?? 'violet';
    dark = prefs.getBool('dark') ?? false;
  } catch (_) {}
  runApp(StudySparkApp(initialUser: user, lang: lang, theme: theme, dark: dark));
}

class StudySparkApp extends StatefulWidget {
  final Map<String, dynamic>? initialUser;
  final String lang;
  final String theme;
  final bool dark;
  const StudySparkApp({
    super.key,
    this.initialUser,
    this.lang = 'ar',
    this.theme = 'violet',
    this.dark = false,
  });

  static StudySparkAppState? of(BuildContext context) =>
      context.findAncestorStateOfType<StudySparkAppState>();

  @override
  State<StudySparkApp> createState() => StudySparkAppState();
}

class StudySparkAppState extends State<StudySparkApp> {
  late Locale _locale;
  late String _theme;
  late bool _dark;

  String get themeId => _theme;
  bool get darkMode => _dark;

  @override
  void initState() {
    super.initState();
    _locale = Locale(widget.lang);
    _theme = widget.theme;
    _dark = widget.dark;
  }

  Future<void> _save(String k, Object v) async {
    try {
      final p = await SharedPreferences.getInstance();
      if (v is String) await p.setString(k, v);
      if (v is bool) await p.setBool(k, v);
    } catch (_) {}
  }

  void setLocale(Locale loc) {
    setState(() => _locale = loc);
    _save('lang', loc.languageCode);
  }

  void setTheme(String id) {
    setState(() => _theme = id);
    _save('theme', id);
  }

  void toggleDark() {
    setState(() => _dark = !_dark);
    _save('dark', _dark);
  }

  ThemeData _build(AppPalette p, bool dark) {
    final scheme = ColorScheme.fromSeed(
      seedColor: p.primary,
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: dark ? Color.lerp(p.primary, Colors.white, 0.25) : p.primary,
      secondary: p.secondary,
      tertiary: p.tertiary,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    return base.copyWith(
      textTheme: GoogleFonts.cairoTextTheme(base.textTheme),
      scaffoldBackgroundColor: dark ? const Color(0xFF12101C) : const Color(0xFFF8F7FF),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.cairo(
            fontSize: 20, fontWeight: FontWeight.w800, color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: dark ? const Color(0xFF1C1A2B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: GoogleFonts.cairo(fontWeight: FontWeight.w700),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = paletteById(_theme);
    final useDark = _dark || p.dark;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (ctx) => Localizations.localeOf(ctx).languageCode == 'ar' ? kAppNameAr : kAppNameEn,
      locale: _locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: _build(p, false),
      darkTheme: _build(p, true),
      themeMode: useDark ? ThemeMode.dark : ThemeMode.light,
      home: widget.initialUser == null ? const AuthScreen() : const HomeShell(),
    );
  }
}
