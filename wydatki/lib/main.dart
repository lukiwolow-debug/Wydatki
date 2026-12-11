import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

const googleWebClientId =
    '608797882461-1sue1igr2urtdc4adlfvkvoga2io5375.apps.googleusercontent.com';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  void Function(String? payload)? onSelectPayload;

  static const AndroidNotificationDetails _familyAndroidDetails =
      AndroidNotificationDetails(
    'family_expenses',
    'Wydatki rodziny',
    channelDescription: 'Powiadomienia o wydatkach dodanych przez rodzinę',
    importance: Importance.max,
    priority: Priority.high,
  );

  static const AndroidNotificationDetails _fixedAndroidDetails =
      AndroidNotificationDetails(
    'fixed_bills',
    'Stałe wydatki',
    channelDescription: 'Przypomnienia o nieopłaconych wydatkach stałych',
    importance: Importance.high,
    priority: Priority.high,
  );

  static const NotificationDetails _familyDetails = NotificationDetails(
    android: _familyAndroidDetails,
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  static const NotificationDetails _fixedDetails = NotificationDetails(
    android: _fixedAndroidDetails,
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    ),
  );

  Future<void> init() async {
    if (_initialized) return;
    try {
      tz.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        try {
          tz.setLocalLocation(tz.getLocation('Europe/Warsaw'));
        } catch (_) {
          tz.setLocalLocation(tz.UTC);
        }
      }

      const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );

      await _plugin.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          onSelectPayload?.call(response.payload);
        },
      );

      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          'family_expenses',
          'Wydatki rodziny',
          description: 'Powiadomienia o wydatkach dodanych przez rodzinę',
          importance: Importance.max,
        ),
      );
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          'fixed_bills',
          'Stałe wydatki',
          description: 'Przypomnienia o nieopłaconych wydatkach stałych',
          importance: Importance.high,
        ),
      );

      _initialized = true;
    } catch (_) {}
  }

  Future<String?> getInitialPayload() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp == true) {
        return details?.notificationResponse?.payload;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> requestPermissions() async {
    if (!_initialized) await init();
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final android = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        return await android?.requestNotificationsPermission() ?? true;
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final ios = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        return await ios?.requestPermissions(
              alert: true,
              badge: true,
              sound: true,
            ) ??
            true;
      }
    } catch (_) {}
    return true;
  }

  Future<void> showFamilyExpense({
    required String actorName,
    required String title,
    required double amount,
    String payload = 'tab:2',
  }) async {
    if (!_initialized) await init();
    try {
      final id = 1000 + (DateTime.now().millisecondsSinceEpoch % 90000);
      await _plugin.show(
        id: id,
        title: 'Nowy wydatek w rodzinie',
        body: '$actorName dodał(a): $title (${fmt(amount)})',
        notificationDetails: _familyDetails,
        payload: payload,
      );
    } catch (_) {}
  }

  Future<void> showFixedOverdueNow({
    required String title,
    required String body,
  }) async {
    if (!_initialized) await init();
    try {
      await _plugin.show(
        id: 19999,
        title: title,
        body: body,
        notificationDetails: _fixedDetails,
        payload: 'tab:1',
      );
    } catch (_) {}
  }

  Future<void> showTestNotification() async {
    await requestPermissions();
    try {
      await _plugin.show(
        id: 99999,
        title: 'Powiadomienia działają!',
        body: 'Przypomnienia o wydatkach są poprawnie skonfigurowane.',
        notificationDetails: _familyDetails,
      );
    } catch (_) {}
  }

  Future<void> scheduleFixedReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
  }) async {
    if (!_initialized) await init();
    try {
      final tzDate = tz.TZDateTime.from(scheduledDate, tz.local);
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tzDate,
        notificationDetails: _fixedDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'tab:1',
      );
    } catch (_) {}
  }

  Future<void> cancelIds(Iterable<int> ids) async {
    if (!_initialized) await init();
    for (final id in ids) {
      try {
        await _plugin.cancel(id: id);
      } catch (_) {}
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {}
  await NotificationService.instance.init();
  runApp(const ExpenseApp());
}

const monthNames = [
  'styczeń',
  'luty',
  'marzec',
  'kwiecień',
  'maj',
  'czerwiec',
  'lipiec',
  'sierpień',
  'wrzesień',
  'październik',
  'listopad',
  'grudzień',
];

const shortWeekdays = ['Pon', 'Wt', 'Śr', 'Czw', 'Pt', 'Sob', 'Niedz'];
const fullShortWeekdays = [
  'Pon.',
  'Wt.',
  'Śr.',
  'Czw.',
  'Pt.',
  'Sob.',
  'Niedz.'
];

const chartColors = [Color(0xFF7647A4), Color(0xFFFFA45B), Color(0xFF5B7CFA)];
const personColors = [
  Color(0xFF14B8A6),
  Color(0xFF5B7CFA),
  Color(0xFFF59E0B),
  Color(0xFFEC4899),
  Color(0xFF8B5CF6),
];

enum ExpenseCat {
  food('food', 'Jedzenie', Icons.restaurant_rounded, Color(0xFF10B981)),
  bakery('bakery', 'Piekarnia', Icons.bakery_dining_rounded, Color(0xFFF59E0B)),
  fuel('fuel', 'Paliwo', Icons.local_gas_station_rounded, Color(0xFFEF4444)),
  bills('bills', 'Rachunki', Icons.receipt_long_rounded, Color(0xFF7647A4)),
  kids('kids', 'Dzieci', Icons.child_care_rounded, Color(0xFFEC4899)),
  entertainment(
      'entertainment', 'Rozrywka', Icons.movie_rounded, Color(0xFF5B7CFA)),
  home('home', 'Dom', Icons.home_rounded, Color(0xFF0EA5E9)),
  health(
      'health', 'Zdrowie', Icons.medical_services_rounded, Color(0xFF14B8A6)),
  other('other', 'Inne', Icons.category_rounded, Color(0xFF64748B));

  const ExpenseCat(this.id, this.label, this.icon, this.color);
  final String id;
  final String label;
  final IconData icon;
  final Color color;

  static ExpenseCat? fromId(String? id) {
    if (id == null) return null;
    for (final c in values) {
      if (c.id == id) return c;
    }
    return null;
  }
}

ExpenseCat guessCategory(String text,
    {ExpenseCat fallback = ExpenseCat.other}) {
  final t = text.toLowerCase().trim();
  if (t.isEmpty) return fallback;

  bool hasAny(List<String> keys) => keys.any(t.contains);

  if (hasAny([
    'orlen',
    'bp',
    'shell',
    'lotos',
    'moya',
    'circle',
    'amic',
    'avia',
    'mol',
    'paliw',
    'benzyn',
    'diesel',
    'lpg',
    'tankow',
    'stacja',
    'myjnia',
  ])) {
    return ExpenseCat.fuel;
  }

  if (hasAny([
    'hert',
    'putka',
    'grzybki',
    'lubaszka',
    'piekarni',
    'pieczyw',
    'cukierni',
    'chleb',
    'bułk',
    'bulk',
    'drożdż',
    'drozdz',
    'pącz',
    'pacz',
    'bagietk',
    'ciast',
  ])) {
    return ExpenseCat.bakery;
  }

  if (hasAny([
    'smyk',
    'coccodrillo',
    '51015',
    '5.10.15',
    'przedszkol',
    'żłob',
    'zlob',
    'szkoł',
    'szkol',
    'dziec',
    'dzieck',
    'pieluch',
    'pampers',
    'zabawk',
    'lego',
    'zeszyt',
    'podręcznik',
    'wyprawk',
    'kieszonk',
  ])) {
    return ExpenseCat.kids;
  }

  if (hasAny([
    'czynsz',
    'prąd',
    'prad',
    'tauron',
    'energa',
    'pge',
    'enea',
    'eon',
    'innogy',
    'pgnig',
    'gaz',
    'woda',
    'ściek',
    'sciek',
    'śmieci',
    'smieci',
    'internet',
    'orange',
    'play',
    'plus',
    't-mobile',
    'tmobile',
    'vectra',
    'upc',
    'polsat',
    'canal',
    'telefon',
    'abonament',
    'kredyt',
    'rata',
    'ubezpiecz',
    'podatek',
    'rachun',
    'opłat',
    'oplat',
    'ogrzew',
  ])) {
    return ExpenseCat.bills;
  }

  if (hasAny([
    'aptek',
    'lek',
    'lekarz',
    'dentyst',
    'stomatolog',
    'okulist',
    'przychodni',
    'szpital',
    'badan',
    'wizyt',
    'zdrow',
    'suplement',
    'witamin',
  ])) {
    return ExpenseCat.health;
  }

  if (hasAny([
    'kino',
    'netflix',
    'spotify',
    'hbo',
    'disney',
    'youtube',
    'teatr',
    'koncert',
    'basen',
    'siłown',
    'silown',
    'fitness',
    'kręgl',
    'kregl',
    'bowling',
    'steam',
    'playstation',
    'xbox',
    'nintendo',
    'rozrywk',
    'imprez',
    'wycieczk',
    'hotel',
    'bilet',
    'pub',
  ])) {
    return ExpenseCat.entertainment;
  }

  if (hasAny([
    'ikea',
    'castorama',
    'leroy',
    'obi',
    'brico',
    'pepco',
    'action',
    'tedi',
    'kik',
    'rossmann',
    'hebe',
    'super-pharm',
    'allegro',
    'amazon',
    'media',
    'rtv',
    'meble',
    'chemia',
    'proszek',
    'sprząt',
    'sprzat',
    'remont',
    'dom',
  ])) {
    return ExpenseCat.home;
  }

  if (hasAny([
    'biedronk',
    'lidl',
    'dino',
    'żabk',
    'zabk',
    'kaufland',
    'auchan',
    'carrefour',
    'netto',
    'lewiatan',
    'stokrotk',
    'polo',
    'aldi',
    'intermarche',
    'delikates',
    'spożyw',
    'spozyw',
    'warzyw',
    'owoc',
    'mięs',
    'mies',
    'ryb',
    'zakupy',
    'obiad',
    'jedzen',
    'kebab',
    'pizza',
    'burger',
    'kfc',
    'mcdonald',
    'restaurac',
    'bistro',
    'sushi',
    'kawiarn',
    'kawa',
    'kolacj',
    'śniadan',
    'sniadan',
  ])) {
    return ExpenseCat.food;
  }

  return fallback;
}

class Entry {
  Entry(
    this.name,
    this.amount,
    this.date, [
    this.category = ExpenseCat.other,
    this.addedBy,
    this.locked = false,
    this.untilPeriod,
  ]);
  String name;
  double amount;
  DateTime date;
  ExpenseCat category;
  String? addedBy;
  bool locked;
  int? untilPeriod;
}

class FixedItem {
  FixedItem(
    this.id,
    this.name, [
    this.amount,
    this.locked = false,
    this.category = ExpenseCat.bills,
    this.paid = false,
    this.dueDay,
  ]);
  final int id;
  String name;
  double? amount;
  bool locked;
  ExpenseCat category;
  bool paid;
  int? dueDay;
}

class FixedDraft {
  FixedDraft(
    this.name,
    this.amount,
    this.locked,
    this.category,
    this.dueDay,
  );
  final String name;
  final double? amount;
  final bool locked;
  final ExpenseCat category;
  final int? dueDay;
}

class ShopItem {
  ShopItem(this.name);
  String name;
  bool done = false;
}

class ShopList {
  ShopList(this.store);
  String store;
  final List<ShopItem> items = [];
}

class PieSlice {
  PieSlice(
    this.label,
    this.value,
    this.color, {
    this.icon,
    this.category,
    this.sectionIdx,
    this.personName,
  });
  final String label;
  final double value;
  final Color color;
  final IconData? icon;
  final ExpenseCat? category;
  final int? sectionIdx;
  final String? personName;
}

class _DetailRow {
  _DetailRow({
    required this.name,
    required this.amount,
    required this.subtitle,
    required this.icon,
    required this.color,
  });
  final String name;
  final double amount;
  final String subtitle;
  final IconData icon;
  final Color color;
}

class PiePainter extends CustomPainter {
  PiePainter(this.slices, this.holeColor);
  final List<PieSlice> slices;
  final Color holeColor;

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold(0.0, (s, e) => s + e.value);
    if (total <= 0) return;
    final center = size.center(Offset.zero);
    final radius = min(size.width, size.height) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    double start = -pi / 2;
    for (final s in slices) {
      final sweep = 2 * pi * s.value / total;
      canvas.drawArc(rect, start, sweep, true, Paint()..color = s.color);
      start += sweep;
    }
    canvas.drawCircle(center, radius * 0.58, Paint()..color = holeColor);
  }

  @override
  bool shouldRepaint(covariant PiePainter old) => true;
}

bool sameMonth(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;
bool sameDay(DateTime a, DateTime b) => sameMonth(a, b) && a.day == b.day;
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
String two(int n) => n.toString().padLeft(2, '0');
String fmt(double v) => '${v.toStringAsFixed(2)} zł';
String fmtDate(DateTime d) => '${two(d.day)}.${two(d.month)}.${d.year}';
String fmtDateTime(DateTime d) =>
    '${two(d.day)}.${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
String fmtSlashDate(DateTime d) => '${two(d.day)}/${two(d.month)}/${d.year}';
String monthKey(DateTime d) => '${d.year}-${d.month}';
int mIdx(DateTime d) => d.year * 12 + d.month - 1;
double sum(Iterable<Entry> l) => l.fold(0.0, (s, e) => s + e.amount);

int clampPeriodDay(int year, int m, int d) {
  final maxD = DateTime(year, m + 1, 0).day;
  return d.clamp(1, maxD);
}

DateTime calcPeriodStart(DateTime period, int billingStartDay) => DateTime(
      period.year,
      period.month,
      clampPeriodDay(period.year, period.month, billingStartDay),
    );

DateTime calcPeriodNextStart(DateTime period, int billingStartDay) {
  final ny = period.month == 12 ? period.year + 1 : period.year;
  final nm = period.month == 12 ? 1 : period.month + 1;
  return DateTime(ny, nm, clampPeriodDay(ny, nm, billingStartDay));
}

DateTime calcPeriodEndInclusive(DateTime period, int billingStartDay) {
  final ns = calcPeriodNextStart(period, billingStartDay);
  return DateTime(ns.year, ns.month, ns.day - 1);
}

DateTime calcPeriodForDate(DateTime date, int billingStartDay) {
  final d = dateOnly(date);
  final curStart = calcPeriodStart(DateTime(d.year, d.month), billingStartDay);
  if (!d.isBefore(curStart)) {
    return DateTime(d.year, d.month);
  }
  final prev = DateTime(d.year, d.month - 1);
  return DateTime(prev.year, prev.month);
}

DateTime calcDateInPeriod(DateTime period, int targetDay, int billingStartDay) {
  if (billingStartDay == 1 || targetDay >= billingStartDay) {
    return DateTime(
      period.year,
      period.month,
      clampPeriodDay(period.year, period.month, targetDay),
    );
  }
  final ny = period.month == 12 ? period.year + 1 : period.year;
  final nm = period.month == 12 ? 1 : period.month + 1;
  final candidate = DateTime(ny, nm, clampPeriodDay(ny, nm, targetDay));
  final endInc = calcPeriodEndInclusive(period, billingStartDay);
  return candidate.isAfter(endInc) ? endInc : candidate;
}

bool entryActiveInPeriod(Entry e, DateTime period, int billingStartDay) {
  if (!e.locked) {
    final d = dateOnly(e.date);
    return !d.isBefore(calcPeriodStart(period, billingStartDay)) &&
        d.isBefore(calcPeriodNextStart(period, billingStartDay));
  }
  final curIdx = mIdx(period);
  final startIdx = mIdx(calcPeriodForDate(e.date, billingStartDay));
  if (curIdx < startIdx) return false;
  if (e.untilPeriod != null && curIdx >= e.untilPeriod!) return false;
  return true;
}

DateTime effectiveEntryDate(Entry e, DateTime period, int billingStartDay) {
  if (!e.locked) return e.date;
  final curIdx = mIdx(period);
  final startIdx = mIdx(calcPeriodForDate(e.date, billingStartDay));
  if (curIdx <= startIdx) return e.date;
  return calcDateInPeriod(period, e.date.day, billingStartDay);
}

String fmtCompact(double v) {
  final neg = v < 0;
  final parts = v.abs().toStringAsFixed(2).split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (int i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(' ');
    buf.write(intPart[i]);
  }
  return '${neg ? '-' : ''}$buf,${parts[1]}';
}

class ExpenseApp extends StatelessWidget {
  const ExpenseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Planer wydatków',
      debugShowCheckedModeBanner: false,
      locale: const Locale('pl'),
      supportedLocales: const [Locale('pl'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF14B8A6),
          brightness: Brightness.light,
          surface: Colors.white,
        ),
        scaffoldBackgroundColor: const Color(0xFFF3F6FB),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF101C3A),
          foregroundColor: Colors.white,
          elevation: 0,
          toolbarHeight: 72,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          iconTheme: IconThemeData(color: Colors.white),
        ),
        textTheme: const TextTheme(
          titleLarge:
              TextStyle(color: Color(0xFF14213D), fontWeight: FontWeight.w800),
          titleMedium: TextStyle(
              color: Color(0xFF14213D),
              fontWeight: FontWeight.w800,
              fontSize: 18),
          titleSmall:
              TextStyle(color: Color(0xFF263653), fontWeight: FontWeight.w700),
          bodyLarge: TextStyle(color: Color(0xFF263653), fontSize: 15),
          bodyMedium: TextStyle(color: Color(0xFF71809A), fontSize: 13),
          bodySmall: TextStyle(color: Color(0xFF91A0B8), fontSize: 12),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: const BorderSide(color: Color(0xFFE8EDF5)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF5F7FB),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          labelStyle: const TextStyle(color: Color(0xFF71809A)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFE7ECF4)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF14B8A6), width: 1.8),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF14B8A6),
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            textStyle: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: Color(0xFF14B8A6),
          foregroundColor: Colors.white,
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(19)),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: const Color(0xFFD9F7F2),
          elevation: 12,
          height: 72,
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontSize: 10,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color:
                  selected ? const Color(0xFF0F9488) : const Color(0xFF94A3B8),
            );
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return IconThemeData(
              color:
                  selected ? const Color(0xFF0F9488) : const Color(0xFF94A3B8),
              size: 22,
            );
          }),
        ),
        dividerTheme:
            const DividerThemeData(color: Color(0xFFEEF1F6), thickness: 1),
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  int tab = 0;
  int shopSegment = 0;
  int sumMode = 0;
  int sumChartType = 0;
  bool calendarHeatmap = true;
  int billingStartDay = 1;

  bool notifyFamilyExpenses = true;
  bool notifyFixedDue = true;
  int? defaultFixedDueDay;
  int fixedReminderHour = 9;
  int fixedReminderMinute = 0;
  String? _lastHandledEventId;
  Set<String> _overdueNotifiedKeys = {};
  Map<String, dynamic>? _pendingCloudEvent;

  late DateTime month;
  late DateTime day;
  late DateTime sumDay;
  bool _loaded = false;
  bool _canSave = false;

  final Map<String, double> salaries = {};
  final Map<int, List<FixedItem>> fixedByMonth = {};
  int nextFixedId = 1;
  final List<Entry> extraIncome = [];
  final List<Entry> shopping = [];
  final List<Entry> extraExpense = [];
  final List<ShopList> shopLists = [];
  final incomeController = TextEditingController();

  bool _googleInit = false;
  bool _syncBusy = false;
  String? _householdId;
  String? _lastSyncedHouseholdId;
  String _lastCloudJson = '';
  List<String> _memberNames = [];
  List<String> _memberUids = [];
  String? _syncError;
  final ValueNotifier<int> _syncTick = ValueNotifier<int>(0);
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _householdSub;

  // Prośby o dołączenie (akceptacja drugiej strony)
  String? _pendingJoinCode;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _joinRequests = [];
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _joinRequestsSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _pendingJoinSub;

  // Powiadomienia w aplikacji (dzwoneczek + historia)
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _notifications = [];
  final ValueNotifier<int> _notifTick = ValueNotifier<int>(0);
  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _notifSub;
  bool _firstNotifSnapshot = true;
  bool _didPruneOldNotifs = false;
  final Set<String> _shownNotifIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final n = DateTime.now();
    month = DateTime(n.year, n.month);
    day = DateTime(n.year, n.month, n.day);
    sumDay = day;
    NotificationService.instance.onSelectPayload = _handleNotificationPayload;
    _load();
    _initAuthListener();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    _notifSub?.cancel();
    _householdSub?.cancel();
    _joinRequestsSub?.cancel();
    _pendingJoinSub?.cancel();
    _syncTick.dispose();
    _notifTick.dispose();
    incomeController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _loaded) {
      _rescheduleFixedNotifications();
      _checkOverdueFixedNow();
    }
  }

  void _handleNotificationPayload(String? payload) {
    if (!mounted || payload == null) return;
    if (payload == 'settings') {
      openSettings();
      return;
    }
    if (payload == 'tab:2:lists') {
      super.setState(() {
        tab = 2;
        shopSegment = 1;
      });
      return;
    }
    if (payload.startsWith('tab:')) {
      final idx = int.tryParse(payload.substring(4));
      if (idx != null && idx >= 0 && idx <= 4) {
        super.setState(() => tab = idx);
      }
    }
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _save();
  }

  // ---------- Powiadomienia w aplikacji (Firestore In-App + Dzwoneczek) ----------
  void _initAuthListener() {
    if (Firebase.apps.isEmpty) return;
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null) {
        _notifSub?.cancel();
        _notifSub = null;
        _joinRequestsSub?.cancel();
        _joinRequestsSub = null;
        _pendingJoinSub?.cancel();
        _pendingJoinSub = null;
        _notifications = [];
        _joinRequests = [];
        _shownNotifIds.clear();
        _firstNotifSnapshot = true;
        _didPruneOldNotifs = false;
        _notifTick.value++;
        _syncTick.value++;
        if (mounted) super.setState(() {});
      } else {
        _listenNotifications(user.uid);
      }
    });
  }

  void _listenNotifications(String uid) {
    _notifSub?.cancel();
    _firstNotifSnapshot = true;
    _didPruneOldNotifs = false;
    _shownNotifIds.clear();

    _notifSub = FirebaseFirestore.instance
        .collection('notifications')
        .where('toUserId', isEqualTo: uid)
        .snapshots()
        .listen((snapshot) {
      final docs = snapshot.docs.toList()
        ..sort((a, b) {
          final ta = a.data()['createdAt'] as Timestamp?;
          final tb = b.data()['createdAt'] as Timestamp?;
          final da = ta?.toDate() ?? DateTime.now();
          final db = tb?.toDate() ?? DateTime.now();
          return db.compareTo(da);
        });

      // Auto-czyszczenie starych przeczytanych powiadomień (> 14 dni)
      if (!_didPruneOldNotifs) {
        _didPruneOldNotifs = true;
        final cutoff = DateTime.now().subtract(const Duration(days: 14));
        final oldRead = docs.where((d) {
          final isRead = (d.data()['isRead'] as bool?) ?? false;
          final ts = d.data()['createdAt'] as Timestamp?;
          return isRead && ts != null && ts.toDate().isBefore(cutoff);
        }).toList();
        if (oldRead.isNotEmpty) {
          final batch = FirebaseFirestore.instance.batch();
          for (final d in oldRead) {
            batch.delete(d.reference);
          }
          batch.commit().catchError((_) {});
        }
      }

      if (_firstNotifSnapshot) {
        _firstNotifSnapshot = false;
        for (final d in docs) {
          _shownNotifIds.add(d.id);
        }
      } else {
        for (final change in snapshot.docChanges) {
          if (change.type == DocumentChangeType.added &&
              !_shownNotifIds.contains(change.doc.id)) {
            _shownNotifIds.add(change.doc.id);
            final data = change.doc.data();
            if (data != null &&
                (data['isRead'] as bool? ?? false) == false &&
                mounted) {
              _showLiveNotificationSnack(data);
            }
          }
        }
      }

      _notifications = docs;
      _notifTick.value++;
      if (mounted) super.setState(() {});
    }, onError: (_) {});
  }

  void _showLiveNotificationSnack(Map<String, dynamic> data) {
    final from = (data['fromName'] ?? 'Domownik').toString();
    final title = (data['title'] ?? 'Nowa zmiana').toString();
    final msg = (data['message'] ?? '').toString();

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF101C3A),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Row(
            children: [
              const Icon(Icons.notifications_active_rounded,
                  color: Color(0xFFF59E0B), size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$from • $title',
                      style: const TextStyle(
                        color: Color(0xFF5EEAD4),
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    if (msg.isNotEmpty)
                      Text(
                        msg,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: 'ZOBACZ',
            textColor: const Color(0xFFF59E0B),
            onPressed: openNotifications,
          ),
        ),
      );
  }

  Future<void> _sendNotificationToUid({
    required String toUid,
    required String title,
    required String message,
    String payload = 'tab:0',
    String? householdIdOverride,
  }) async {
    if (Firebase.apps.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final author = _currentAuthorName() ?? 'Domownik';
    try {
      await FirebaseFirestore.instance.collection('notifications').add({
        'toUserId': toUid,
        'fromUserId': user.uid,
        'fromName': author,
        'householdId': householdIdOverride ?? _householdId,
        'title': title,
        'message': message,
        'payload': payload,
        'isRead': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Future<void> _notifyMembers(
    String title,
    String message, {
    String payload = 'tab:0',
  }) async {
    if (Firebase.apps.isEmpty || _householdId == null) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final others = _memberUids.where((id) => id != user.uid).toList();
    if (others.isEmpty) return;

    for (final toUid in others) {
      await _sendNotificationToUid(
        toUid: toUid,
        title: title,
        message: message,
        payload: payload,
      );
    }
  }

  Future<void> _markNotifRead(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    try {
      await doc.reference.update({'isRead': true});
    } catch (_) {}
  }

  Future<void> _markAllNotifsRead() async {
    final unread = _notifications
        .where((d) => (d.data()['isRead'] as bool? ?? false) == false)
        .toList();
    if (unread.isEmpty) return;
    try {
      final batch = FirebaseFirestore.instance.batch();
      for (final d in unread) {
        batch.update(d.reference, {'isRead': true});
      }
      await batch.commit();
    } catch (_) {}
  }

  Future<void> _deleteNotif(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    try {
      await doc.reference.delete();
    } catch (_) {}
  }

  Future<void> _clearReadNotifs() async {
    final read = _notifications
        .where((d) => (d.data()['isRead'] as bool? ?? false) == true)
        .toList();
    if (read.isEmpty) return;
    try {
      final batch = FirebaseFirestore.instance.batch();
      for (final d in read) {
        batch.delete(d.reference);
      }
      await batch.commit();
    } catch (_) {}
  }

  int get _unreadNotifCount => _notifications
      .where((d) => (d.data()['isRead'] as bool? ?? false) == false)
      .length;

  void openNotifications() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _NotificationsSheet(
        notifTick: _notifTick,
        getNotifications: () => _notifications,
        isLoggedIn: () => Firebase.apps.isEmpty
            ? false
            : FirebaseAuth.instance.currentUser != null,
        onMarkRead: _markNotifRead,
        onMarkAllRead: _markAllNotifsRead,
        onDelete: _deleteNotif,
        onClearRead: _clearReadNotifs,
        onOpenPayload: (payload) {
          Navigator.pop(ctx);
          _handleNotificationPayload(payload);
        },
        onOpenSettings: () {
          Navigator.pop(ctx);
          openSettings();
        },
      ),
    );
  }

  // ---------- Okres rozliczeniowy ----------
  DateTime periodStart(DateTime period) =>
      calcPeriodStart(period, billingStartDay);

  DateTime periodNextStart(DateTime period) =>
      calcPeriodNextStart(period, billingStartDay);

  DateTime periodEndInclusive(DateTime period) =>
      calcPeriodEndInclusive(period, billingStartDay);

  DateTime periodForDate(DateTime date) =>
      calcPeriodForDate(date, billingStartDay);

  bool inPeriod(DateTime date, DateTime period) {
    final d = dateOnly(date);
    return !d.isBefore(periodStart(period)) &&
        d.isBefore(periodNextStart(period));
  }

  DateTime dueDateInPeriod(DateTime period, int dueDay) =>
      calcDateInPeriod(period, dueDay, billingStartDay);

  String? _currentAuthorName() {
    if (Firebase.apps.isEmpty) return null;
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return null;
    final dn = (u.displayName ?? '').trim();
    if (dn.isNotEmpty) return dn.split(RegExp(r'\s+')).first;
    final em = (u.email ?? '').trim();
    if (em.contains('@')) return em.split('@').first;
    return null;
  }

  void _queueFamilyExpenseEvent(String name, double amount, String payload) {
    if (Firebase.apps.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _householdId == null) return;
    final id =
        '${DateTime.now().millisecondsSinceEpoch}_${user.uid}_${Random().nextInt(9999)}';
    _lastHandledEventId = id;
    _pendingCloudEvent = {
      'id': id,
      'actorUid': user.uid,
      'actorName': _currentAuthorName() ?? _userLabel(user),
      'name': name,
      'amount': amount,
      'payload': payload,
      'createdAt': DateTime.now().millisecondsSinceEpoch,
    };
  }

  Map<String, dynamic> _entryJson(Entry e) => {
        'name': e.name,
        'amount': e.amount,
        'date': e.date.toIso8601String(),
        'cat': e.category.id,
        if (e.addedBy != null) 'by': e.addedBy,
        if (e.locked) 'locked': true,
        if (e.untilPeriod != null) 'until': e.untilPeriod,
      };

  Map<String, dynamic> _plannerJson() => {
        'billingStartDay': billingStartDay,
        'salaries': salaries,
        'fixed': fixedByMonth.map((k, v) => MapEntry(k.toString(), [
              for (final f in v)
                {
                  'id': f.id,
                  'name': f.name,
                  'amount': f.amount,
                  'locked': f.locked,
                  'cat': f.category.id,
                  'paid': f.paid,
                  if (f.dueDay != null) 'dueDay': f.dueDay,
                }
            ])),
        'nextFixedId': nextFixedId,
        'extraIncome': [for (final e in extraIncome) _entryJson(e)],
        'shopping': [for (final e in shopping) _entryJson(e)],
        'extraExpense': [for (final e in extraExpense) _entryJson(e)],
        'shopLists': [
          for (final l in shopLists)
            {
              'store': l.store,
              'items': [
                for (final i in l.items) {'name': i.name, 'done': i.done}
              ],
            }
        ],
      };

  Map<String, dynamic> _toLocalJson() => {
        ..._plannerJson(),
        'calendarHeatmap': calendarHeatmap,
        'lastHouseholdId': _lastSyncedHouseholdId,
      };

  Future<void> _saveNotificationPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('notify_family_expenses', notifyFamilyExpenses);
      await prefs.setBool('notify_fixed_due', notifyFixedDue);
      if (defaultFixedDueDay != null) {
        await prefs.setInt('default_fixed_due_day', defaultFixedDueDay!);
      } else {
        await prefs.remove('default_fixed_due_day');
      }
      await prefs.setInt('fixed_reminder_hour', fixedReminderHour);
      await prefs.setInt('fixed_reminder_minute', fixedReminderMinute);
      if (_lastHandledEventId != null) {
        await prefs.setString('last_handled_event_id', _lastHandledEventId!);
      }
      await prefs.setStringList(
          'overdue_notified_keys', _overdueNotifiedKeys.toList());
    } catch (_) {}
  }

  Future<void> _savePendingJoinPref(String? code) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (code == null || code.isEmpty) {
        await prefs.remove('pending_join_code');
      } else {
        await prefs.setString('pending_join_code', code);
      }
    } catch (_) {}
  }

  Future<void> _saveLocalOnly() async {
    if (!_loaded || !_canSave) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('planner_v1', jsonEncode(_toLocalJson()));
    } catch (_) {}
  }

  Future<void> _save() async {
    await _saveLocalOnly();
    await _saveNotificationPrefs();
    await _pushCloudIfChanged();
  }

  List<Entry> _entries(dynamic raw, {ExpenseCat fallback = ExpenseCat.other}) =>
      [
        for (final m in (raw as List? ?? []))
          Entry(
            m['name'] as String,
            (m['amount'] as num).toDouble(),
            DateTime.parse(m['date'] as String),
            ExpenseCat.fromId(m['cat'] as String?) ??
                guessCategory(m['name'] as String, fallback: fallback),
            m['by'] as String?,
            (m['locked'] as bool?) ?? false,
            (m['until'] as num?)?.toInt(),
          ),
      ];

  void _clearPlannerData() {
    salaries.clear();
    fixedByMonth.clear();
    nextFixedId = 1;
    extraIncome.clear();
    shopping.clear();
    extraExpense.clear();
    shopLists.clear();
  }

  void _applyPlannerMap(Map<String, dynamic> j) {
    _clearPlannerData();
    billingStartDay =
        ((j['billingStartDay'] as num?)?.toInt() ?? 1).clamp(1, 31);
    (j['salaries'] as Map? ?? {}).forEach((k, v) {
      salaries[k as String] = (v as num).toDouble();
    });
    (j['fixed'] as Map? ?? {}).forEach((k, v) {
      fixedByMonth[int.parse(k as String)] = [
        for (final f in v as List)
          FixedItem(
            (f['id'] as num).toInt(),
            f['name'] as String,
            (f['amount'] as num?)?.toDouble(),
            (f['locked'] as bool?) ?? false,
            ExpenseCat.fromId(f['cat'] as String?) ??
                guessCategory(f['name'] as String, fallback: ExpenseCat.bills),
            (f['paid'] as bool?) ?? false,
            (f['dueDay'] as num?)?.toInt(),
          ),
      ];
    });
    nextFixedId = (j['nextFixedId'] as num?)?.toInt() ?? 1;
    extraIncome.addAll(_entries(j['extraIncome']));
    shopping.addAll(_entries(j['shopping'], fallback: ExpenseCat.food));
    extraExpense.addAll(_entries(j['extraExpense']));
    for (final l in (j['shopLists'] as List? ?? [])) {
      final sl = ShopList(l['store'] as String);
      for (final i in (l['items'] as List)) {
        final it = ShopItem(i['name'] as String);
        it.done = (i['done'] as bool?) ?? false;
        sl.items.add(it);
      }
      shopLists.add(sl);
    }
  }

  void _applyLocalJson(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    _applyPlannerMap(j);
    calendarHeatmap = (j['calendarHeatmap'] as bool?) ?? true;
    _lastSyncedHouseholdId = j['lastHouseholdId'] as String?;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      notifyFamilyExpenses = prefs.getBool('notify_family_expenses') ?? true;
      notifyFixedDue = prefs.getBool('notify_fixed_due') ?? true;
      defaultFixedDueDay = prefs.getInt('default_fixed_due_day');
      fixedReminderHour = prefs.getInt('fixed_reminder_hour') ?? 9;
      fixedReminderMinute = prefs.getInt('fixed_reminder_minute') ?? 0;
      _lastHandledEventId = prefs.getString('last_handled_event_id');
      _pendingJoinCode = prefs.getString('pending_join_code');
      _overdueNotifiedKeys =
          (prefs.getStringList('overdue_notified_keys') ?? []).toSet();

      final raw = prefs.getString('planner_v1');
      if (raw != null) {
        try {
          _applyLocalJson(raw);
        } catch (_) {
          _clearPlannerData();
          await prefs.setString(
              'planner_v1_backup_${DateTime.now().millisecondsSinceEpoch}',
              raw);
        }
      }
      _canSave = true;
    } catch (_) {
      _canSave = false;
    }
    if (!mounted) return;
    _loaded = true;
    super.setState(() {
      month = periodForDate(DateTime.now());
      final s = salaries[monthKey(month)];
      incomeController.text = s == null ? '' : s.toStringAsFixed(2);
    });

    final initialPayload =
        await NotificationService.instance.getInitialPayload();
    if (initialPayload != null) {
      _handleNotificationPayload(initialPayload);
    }

    await _rescheduleFixedNotifications();
    await _checkOverdueFixedNow();
    _resumeCloudSession();
  }

  // ---------- Powiadomienia o wydatkach stałych ----------
  Future<void> _rescheduleFixedNotifications() async {
    if (!_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final oldIds = (prefs.getStringList('scheduled_fixed_notif_ids') ?? [])
          .map((e) => int.tryParse(e))
          .whereType<int>()
          .toList();
      await NotificationService.instance.cancelIds(oldIds);

      if (!notifyFixedDue) {
        await prefs.setStringList('scheduled_fixed_notif_ids', []);
        return;
      }

      final now = DateTime.now();
      final curP = periodForDate(now);
      final nextP = DateTime(curP.year, curP.month + 1);
      final Map<DateTime, List<FixedItem>> byDate = {};

      for (final p in [curP, nextP]) {
        final idx = mIdx(p);
        for (final f in fixedFor(idx)) {
          if (f.paid) continue;
          final effDay = f.dueDay ?? defaultFixedDueDay;
          if (effDay == null || effDay < 1 || effDay > 31) continue;
          final d = dueDateInPeriod(p, effDay);
          final dt = DateTime(
              d.year, d.month, d.day, fixedReminderHour, fixedReminderMinute);
          if (dt.isAfter(now)) {
            byDate.putIfAbsent(dt, () => []).add(f);
          }
        }
      }

      final sortedDates = byDate.keys.toList()..sort();
      final List<String> newIds = [];
      int nextId = 20000;
      for (final dt in sortedDates.take(20)) {
        final list = byDate[dt]!;
        final id = nextId++;
        newIds.add(id.toString());
        final String title = list.length == 1
            ? 'Nieopłacony wydatek stały: ${list.first.name}'
            : 'Nieopłacone wydatki stałe (${list.length})';
        final String body = list.length == 1
            ? (list.first.amount != null
                ? 'Kwota ${fmt(list.first.amount!)} – termin płatności do dziś!'
                : 'Pamiętaj o opłaceniu tego wydatku dziś!')
            : '${list.map((e) => e.name).take(4).join(', ')}${list.length > 4 ? '…' : ''} – mija termin płatności!';
        await NotificationService.instance.scheduleFixedReminder(
          id: id,
          title: title,
          body: body,
          scheduledDate: dt,
        );
      }
      await prefs.setStringList('scheduled_fixed_notif_ids', newIds);
    } catch (_) {}
  }

  Future<void> _checkOverdueFixedNow() async {
    if (!_loaded || !notifyFixedDue) return;
    final now = DateTime.now();
    final today = dateOnly(now);
    final curP = periodForDate(now);
    final items = fixedFor(mIdx(curP));
    final List<FixedItem> overdue = [];
    final List<String> newKeys = [];

    for (final f in items) {
      if (f.paid) continue;
      final effDay = f.dueDay ?? defaultFixedDueDay;
      if (effDay == null || effDay < 1 || effDay > 31) continue;
      final d = dueDateInPeriod(curP, effDay);
      final dueTime = DateTime(
          d.year, d.month, d.day, fixedReminderHour, fixedReminderMinute);
      if (!today.isBefore(d) && !now.isBefore(dueTime)) {
        final key = '${monthKey(curP)}_${f.id}_$effDay';
        if (!_overdueNotifiedKeys.contains(key)) {
          overdue.add(f);
          newKeys.add(key);
        }
      }
    }

    if (overdue.isEmpty) return;
    _overdueNotifiedKeys.addAll(newKeys);
    if (_overdueNotifiedKeys.length > 100) {
      _overdueNotifiedKeys = _overdueNotifiedKeys.skip(50).toSet();
    }
    await _saveNotificationPrefs();

    final title = overdue.length == 1
        ? 'Zaległy wydatek stały: ${overdue.first.name}'
        : 'Nieopłacone wydatki stałe (${overdue.length})';
    final body = overdue.length == 1
        ? 'Nie został jeszcze oznaczony jako opłacony w tym okresie.'
        : '${overdue.map((e) => e.name).take(4).join(', ')}${overdue.length > 4 ? '…' : ''} – nadal nieopłacone.';
    await NotificationService.instance.showFixedOverdueNow(
      title: title,
      body: body,
    );
  }

  bool _hasLocalData() =>
      salaries.isNotEmpty ||
      fixedByMonth.isNotEmpty ||
      extraIncome.isNotEmpty ||
      shopping.isNotEmpty ||
      extraExpense.isNotEmpty ||
      shopLists.isNotEmpty;

  String _genHouseholdCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    final suffix =
        List.generate(5, (_) => chars[r.nextInt(chars.length)]).join();
    return 'DOM-$suffix';
  }

  String _userLabel(User u) {
    final n = (u.displayName ?? '').trim();
    final e = (u.email ?? '').trim();
    if (n.isNotEmpty && e.isNotEmpty) return '$n ($e)';
    if (e.isNotEmpty) return e;
    if (n.isNotEmpty) return n;
    return 'Użytkownik';
  }

  void _notifySyncUi() {
    _syncTick.value++;
    if (mounted) super.setState(() {});
  }

  Future<void> _resumeCloudSession() async {
    if (Firebase.apps.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final hid = userDoc.data()?['householdId'] as String?;
      if (hid != null && hid.isNotEmpty) {
        _householdId = hid;
        _lastSyncedHouseholdId = hid;
        _listenHousehold(hid);
        _listenJoinRequests(hid);
        _notifySyncUi();
      }
      if (_pendingJoinCode != null && _pendingJoinCode!.isNotEmpty) {
        _listenPendingJoin(_pendingJoinCode!, user.uid);
      }
    } catch (_) {}
  }

  Future<void> _pushCloudIfChanged() async {
    if (!_loaded || Firebase.apps.isEmpty) return;
    final hid = _householdId;
    final user = FirebaseAuth.instance.currentUser;
    if (hid == null || user == null) return;

    final map = _plannerJson();
    final encoded = jsonEncode(map);
    final pendingEvent = _pendingCloudEvent;
    if (encoded == _lastCloudJson && pendingEvent == null) return;
    _lastCloudJson = encoded;
    _pendingCloudEvent = null;

    try {
      await FirebaseFirestore.instance.collection('households').doc(hid).set({
        'planner': map,
        'updatedBy': user.uid,
        'clientUpdatedAt': DateTime.now().millisecondsSinceEpoch,
        'updatedAt': FieldValue.serverTimestamp(),
        if (pendingEvent != null) 'lastEvent': pendingEvent,
      }, SetOptions(merge: true));
      _syncError = null;
    } catch (_) {
      _syncError = 'Błąd zapisu do chmury';
      _notifySyncUi();
    }
  }

  void _handleIncomingFamilyEvent(Map<String, dynamic> data, String myUid) {
    final ev = data['lastEvent'];
    if (ev is! Map) return;
    final evId = ev['id'] as String?;
    final actorUid = ev['actorUid'] as String?;
    final createdAt = (ev['createdAt'] as num?)?.toInt() ?? 0;
    if (evId == null || evId == _lastHandledEventId) return;

    _lastHandledEventId = evId;
    _saveNotificationPrefs();

    final ageMs = DateTime.now().millisecondsSinceEpoch - createdAt;
    if (notifyFamilyExpenses &&
        actorUid != null &&
        actorUid != myUid &&
        ageMs < 1000 * 60 * 60 * 24) {
      final actorName = (ev['actorName'] as String?) ?? 'Ktoś z rodziny';
      final name = (ev['name'] as String?) ?? 'Wydatek';
      final amount = (ev['amount'] as num?)?.toDouble() ?? 0;
      final payload = (ev['payload'] as String?) ?? 'tab:2';
      NotificationService.instance.showFamilyExpense(
        actorName: actorName,
        title: name,
        amount: amount,
        payload: payload,
      );
    }
  }

  Future<void> _ensureHouseholdCodeIndex(
      String hid, Map<String, dynamic> data) async {
    try {
      final codeDoc =
          FirebaseFirestore.instance.collection('householdCodes').doc(hid);
      final snap = await codeDoc.get();
      if (!snap.exists) {
        final owner = (data['ownerUid'] as String?) ??
            FirebaseAuth.instance.currentUser?.uid;
        if (owner != null) {
          await codeDoc.set({
            'code': hid,
            'ownerUid': owner,
            'createdAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
        }
      }
    } catch (_) {}
  }

  void _listenHousehold(String hid) {
    _householdSub?.cancel();
    _householdSub = FirebaseFirestore.instance
        .collection('households')
        .doc(hid)
        .snapshots()
        .listen((doc) {
      if (!doc.exists || !mounted) return;
      final data = doc.data();
      if (data == null) return;

      _ensureHouseholdCodeIndex(hid, data);

      final membersRaw = data['members'];
      if (membersRaw is List) {
        _memberUids = [for (final m in membersRaw) m.toString()];
      }

      final namesMap = data['memberNames'] as Map?;
      if (namesMap != null) {
        _memberNames = [
          for (final v in namesMap.values) v.toString(),
        ];
      }

      if (doc.metadata.hasPendingWrites) {
        _syncTick.value++;
        return;
      }

      final myUid = FirebaseAuth.instance.currentUser?.uid;
      if (myUid != null) {
        _handleIncomingFamilyEvent(data, myUid);
      }

      final plannerRaw = data['planner'];
      if (plannerRaw is Map) {
        final plannerMap = Map<String, dynamic>.from(plannerRaw);
        final incoming = jsonEncode(plannerMap);
        if (incoming != _lastCloudJson) {
          final oldStartDay = billingStartDay;
          _lastCloudJson = incoming;
          super.setState(() {
            _applyPlannerMap(plannerMap);
            if (billingStartDay != oldStartDay) {
              month = periodForDate(DateTime.now());
            }
            final s = salaries[monthKey(month)];
            incomeController.text = s == null ? '' : s.toStringAsFixed(2);
          });
          _saveLocalOnly();
          _rescheduleFixedNotifications();
        }
      }
      _syncError = null;
      _syncTick.value++;
    }, onError: (_) {
      _syncError = 'Brak połączenia z synchronizacją';
      _syncTick.value++;
    });
  }

  // Nasłuchiwanie przychodzących próśb o dołączenie do obecnego budżetu
  void _listenJoinRequests(String hid) {
    _joinRequestsSub?.cancel();
    _joinRequestsSub = FirebaseFirestore.instance
        .collection('households')
        .doc(hid)
        .collection('joinRequests')
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .listen((snap) {
      _joinRequests = snap.docs;
      _syncTick.value++;
      if (mounted) super.setState(() {});
    }, onError: (_) {});
  }

  // Nasłuchiwanie statusu naszej wysłanej prośby o dołączenie
  void _listenPendingJoin(String code, String uid) {
    _pendingJoinSub?.cancel();
    _pendingJoinSub = FirebaseFirestore.instance
        .collection('households')
        .doc(code)
        .collection('joinRequests')
        .doc(uid)
        .snapshots()
        .listen((doc) async {
      if (!doc.exists || !mounted) return;
      final status = doc.data()?['status'] as String?;
      if (status == 'approved') {
        _pendingJoinSub?.cancel();
        _pendingJoinSub = null;
        await _completeApprovedJoin(code, uid, doc.reference);
      } else if (status == 'rejected') {
        _pendingJoinSub?.cancel();
        _pendingJoinSub = null;
        _pendingJoinCode = null;
        await _savePendingJoinPref(null);
        try {
          await doc.reference.delete();
        } catch (_) {}
        _notifySyncUi();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  'Prośba o dołączenie do budżetu $code została odrzucona.'),
            ),
          );
        }
      }
    }, onError: (_) {});
  }

  Future<void> _completeApprovedJoin(
    String code,
    String uid,
    DocumentReference<Map<String, dynamic>> reqRef,
  ) async {
    final db = FirebaseFirestore.instance;
    final oldHid = _householdId;

    // Jeśli wcześniej byliśmy w innym współdzielonym budżecie, wypiszmy się z niego
    if (oldHid != null && oldHid != code && _memberUids.length > 1) {
      try {
        await db.collection('households').doc(oldHid).update({
          'members': FieldValue.arrayRemove([uid]),
          'memberNames.$uid': FieldValue.delete(),
        });
      } catch (_) {}
    }

    try {
      final hSnap = await db.collection('households').doc(code).get();
      if (!hSnap.exists) return;

      final existingEv = hSnap.data()?['lastEvent'];
      if (existingEv is Map && existingEv['id'] is String) {
        _lastHandledEventId = existingEv['id'] as String;
        await _saveNotificationPrefs();
      }

      await db.collection('users').doc(uid).set({
        'householdId': code,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _householdId = code;
      _lastSyncedHouseholdId = code;
      _pendingJoinCode = null;
      await _savePendingJoinPref(null);

      try {
        await reqRef.delete();
      } catch (_) {}

      final plannerRaw = hSnap.data()?['planner'];
      if (plannerRaw is Map) {
        final plannerMap = Map<String, dynamic>.from(plannerRaw);
        _lastCloudJson = jsonEncode(plannerMap);
        if (mounted) {
          super.setState(() {
            _applyPlannerMap(plannerMap);
            month = periodForDate(DateTime.now());
            final s = salaries[monthKey(month)];
            incomeController.text = s == null ? '' : s.toStringAsFixed(2);
          });
        }
      }
      await _saveLocalOnly();
      await _rescheduleFixedNotifications();
      _listenHousehold(code);
      _listenJoinRequests(code);
      _notifySyncUi();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF0F9488),
            content: Text('Zaakceptowano! Połączono z budżetem $code.'),
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _approveJoinRequest(
      QueryDocumentSnapshot<Map<String, dynamic>> reqDoc) async {
    final hid = _householdId;
    if (hid == null) return;
    final data = reqDoc.data();
    final reqUid = (data['uid'] as String?) ?? reqDoc.id;
    final reqLabel = (data['label'] as String?) ?? 'Użytkownik';

    try {
      final db = FirebaseFirestore.instance;
      await db.collection('households').doc(hid).set({
        'members': FieldValue.arrayUnion([reqUid]),
        'memberNames': {reqUid: reqLabel},
      }, SetOptions(merge: true));

      await reqDoc.reference.update({
        'status': 'approved',
        'resolvedAt': FieldValue.serverTimestamp(),
      });

      await _sendNotificationToUid(
        toUid: reqUid,
        title: 'Zaakceptowano prośbę',
        message: 'Możesz już korzystać ze wspólnego budżetu $hid.',
        payload: 'tab:0',
        householdIdOverride: hid,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Błąd akceptacji: $e')),
        );
      }
    }
  }

  Future<void> _rejectJoinRequest(
      QueryDocumentSnapshot<Map<String, dynamic>> reqDoc) async {
    final hid = _householdId;
    if (hid == null) return;
    final data = reqDoc.data();
    final reqUid = (data['uid'] as String?) ?? reqDoc.id;

    try {
      await reqDoc.reference.update({
        'status': 'rejected',
        'resolvedAt': FieldValue.serverTimestamp(),
      });

      await _sendNotificationToUid(
        toUid: reqUid,
        title: 'Odrzucono prośbę',
        message: 'Prośba o dołączenie do budżetu $hid została odrzucona.',
        payload: 'settings',
        householdIdOverride: hid,
      );
    } catch (_) {}
  }

  Future<void> _cancelPendingJoin() async {
    final code = _pendingJoinCode;
    final uid = FirebaseAuth.instance.currentUser?.uid;
    _pendingJoinSub?.cancel();
    _pendingJoinSub = null;
    _pendingJoinCode = null;
    await _savePendingJoinPref(null);
    if (code != null && uid != null) {
      try {
        await FirebaseFirestore.instance
            .collection('households')
            .doc(code)
            .collection('joinRequests')
            .doc(uid)
            .delete();
      } catch (_) {}
    }
    _notifySyncUi();
  }

  Future<bool?> _askCloudConflictChoice(String code) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Dane lokalne i w chmurze'),
        content: Text(
          'Twoje konto ma już zapisany budżet ($code), ale na tym telefonie też są wpisane dane.\n\nCo chcesz zrobić?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Wyślij z telefonu'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Pobierz z chmury'),
          ),
        ],
      ),
    );
  }

  Future<void> _signInWithGoogle() async {
    if (Firebase.apps.isEmpty) {
      _syncError = 'Firebase nie jest skonfigurowany w tym buildzie';
      _notifySyncUi();
      return;
    }
    _syncBusy = true;
    _syncError = null;
    _notifySyncUi();

    try {
      if (!_googleInit) {
        await GoogleSignIn.instance.initialize(
          serverClientId: googleWebClientId,
        );
        _googleInit = true;
      }

      final GoogleSignInAccount googleUser =
          await GoogleSignIn.instance.authenticate();
      final String? idToken = googleUser.authentication.idToken;
      if (idToken == null) {
        throw Exception(
            'Brak idToken z Google (sprawdź SHA-1 i Web Client ID).');
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCred =
          await FirebaseAuth.instance.signInWithCredential(credential);
      final user = userCred.user;
      if (user == null) {
        throw Exception('Logowanie Firebase nie zwróciło użytkownika.');
      }

      await _attachUserToHousehold(user);
      await NotificationService.instance.requestPermissions();
    } on GoogleSignInException catch (e) {
      final desc = e.description ?? '';
      if (e.code.name == 'canceled' && !desc.contains('16')) {
        // Użytkownik zamknął okno logowania.
      } else if (desc.contains('16') || desc.toLowerCase().contains('reauth')) {
        _syncError =
            'Błąd [16]: Sprawdź odcisk SHA-1 w Firebase oraz plik google-services.json.';
      } else {
        _syncError =
            'Błąd Google Sign-In: ${desc.isNotEmpty ? desc : e.code.name}';
      }
    } catch (e) {
      _syncError = 'Nie udało się zalogować: $e';
    } finally {
      _syncBusy = false;
      _notifySyncUi();
    }
  }

  Future<void> _createPersonalHousehold(User user,
      {bool keepData = true}) async {
    final db = FirebaseFirestore.instance;
    if (!keepData) {
      _clearPlannerData();
    }

    String newCode = _genHouseholdCode();
    for (int i = 0; i < 5; i++) {
      final exists =
          (await db.collection('householdCodes').doc(newCode).get()).exists;
      if (!exists) break;
      newCode = _genHouseholdCode();
    }

    final map = _plannerJson();
    _lastCloudJson = jsonEncode(map);
    await db.collection('households').doc(newCode).set({
      'code': newCode,
      'ownerUid': user.uid,
      'members': [user.uid],
      'memberNames': {user.uid: _userLabel(user)},
      'planner': map,
      'updatedBy': user.uid,
      'clientUpdatedAt': DateTime.now().millisecondsSinceEpoch,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await db.collection('householdCodes').doc(newCode).set({
      'code': newCode,
      'ownerUid': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await db.collection('users').doc(user.uid).set({
      'email': user.email,
      'displayName': user.displayName,
      'householdId': newCode,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    _householdId = newCode;
    _lastSyncedHouseholdId = newCode;
    _memberUids = [user.uid];
    _memberNames = [_userLabel(user)];
    _joinRequests = [];

    if (!keepData && mounted) {
      super.setState(() {
        incomeController.clear();
      });
    }

    await _saveLocalOnly();
    await _rescheduleFixedNotifications();
    _listenHousehold(newCode);
    _listenJoinRequests(newCode);
  }

  Future<void> _attachUserToHousehold(User user) async {
    final db = FirebaseFirestore.instance;
    final userRef = db.collection('users').doc(user.uid);
    final userSnap = await userRef.get();
    String? hid = userSnap.data()?['householdId'] as String?;

    if (hid != null && hid.isNotEmpty) {
      try {
        final hRef = db.collection('households').doc(hid);
        final hSnap = await hRef.get();
        if (hSnap.exists) {
          final cloudPlannerRaw = hSnap.data()?['planner'];
          bool useCloud = true;

          final existingEv = hSnap.data()?['lastEvent'];
          if (existingEv is Map && existingEv['id'] is String) {
            _lastHandledEventId = existingEv['id'] as String;
            await _saveNotificationPrefs();
          }

          if (cloudPlannerRaw is Map &&
              _hasLocalData() &&
              _lastSyncedHouseholdId != hid) {
            final cloudStr =
                jsonEncode(Map<String, dynamic>.from(cloudPlannerRaw));
            final localStr = jsonEncode(_plannerJson());
            if (cloudStr != localStr && mounted) {
              useCloud = await _askCloudConflictChoice(hid) ?? true;
            }
          }

          await hRef.set({
            'members': FieldValue.arrayUnion([user.uid]),
            'memberNames': {user.uid: _userLabel(user)},
          }, SetOptions(merge: true));

          await userRef.set({
            'email': user.email,
            'displayName': user.displayName,
            'householdId': hid,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));

          _householdId = hid;
          _lastSyncedHouseholdId = hid;

          if (useCloud && cloudPlannerRaw is Map) {
            final plannerMap = Map<String, dynamic>.from(cloudPlannerRaw);
            _lastCloudJson = jsonEncode(plannerMap);
            if (mounted) {
              super.setState(() {
                _applyPlannerMap(plannerMap);
                month = periodForDate(DateTime.now());
                final s = salaries[monthKey(month)];
                incomeController.text = s == null ? '' : s.toStringAsFixed(2);
              });
            }
            await _saveLocalOnly();
            await _rescheduleFixedNotifications();
          } else {
            _lastCloudJson = '';
            await _save();
          }

          _listenHousehold(hid);
          _listenJoinRequests(hid);
          if (_pendingJoinCode != null && _pendingJoinCode!.isNotEmpty) {
            _listenPendingJoin(_pendingJoinCode!, user.uid);
          }
          return;
        }
      } catch (_) {
        // Np. brak dostępu do starego budżetu (usunięty/opuszczony) -> utwórz nowy
      }
    }

    await _createPersonalHousehold(user, keepData: true);
    if (_pendingJoinCode != null && _pendingJoinCode!.isNotEmpty) {
      _listenPendingJoin(_pendingJoinCode!, user.uid);
    }
  }

  // Wysłanie prośby o dołączenie zamiast bezpośredniego wejścia
  Future<String?> _requestJoinHousehold(String rawCode) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'Najpierw zaloguj się przez Google.';

    String code = rawCode.trim().toUpperCase();
    if (code.isEmpty) return 'Wpisz kod budżetu.';
    if (!code.contains('-') && code.length == 5) {
      code = 'DOM-$code';
    }
    if (code == _householdId) return 'Już korzystasz z tego budżetu.';

    _syncBusy = true;
    _syncError = null;
    _notifySyncUi();

    try {
      final db = FirebaseFirestore.instance;
      final codeSnap = await db.collection('householdCodes').doc(code).get();
      if (!codeSnap.exists) {
        return 'Nie znaleziono budżetu o kodzie $code.';
      }

      final ownerUid = codeSnap.data()?['ownerUid'] as String?;

      await db
          .collection('households')
          .doc(code)
          .collection('joinRequests')
          .doc(user.uid)
          .set({
        'uid': user.uid,
        'label': _userLabel(user),
        'email': user.email,
        'displayName': user.displayName,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (ownerUid != null && ownerUid != user.uid) {
        await _sendNotificationToUid(
          toUid: ownerUid,
          title: 'Prośba o dołączenie',
          message:
              '${_userLabel(user)} chce dołączyć do budżetu $code. Otwórz Ustawienia, aby zaakceptować.',
          payload: 'settings',
          householdIdOverride: code,
        );
      }

      _pendingJoinCode = code;
      await _savePendingJoinPref(code);
      _listenPendingJoin(code, user.uid);
      return null;
    } catch (e) {
      return 'Nie udało się wysłać prośby: $e';
    } finally {
      _syncBusy = false;
      _notifySyncUi();
    }
  }

  // Opuszczenie wspólnego budżetu i utworzenie nowego prywatnego
  Future<void> _leaveHousehold({required bool keepData}) async {
    final user = FirebaseAuth.instance.currentUser;
    final oldHid = _householdId;
    if (user == null || oldHid == null) return;

    _syncBusy = true;
    _notifySyncUi();

    try {
      final db = FirebaseFirestore.instance;
      final remaining = _memberUids.where((id) => id != user.uid).toList();
      final hRef = db.collection('households').doc(oldHid);

      if (remaining.isNotEmpty) {
        final hSnap = await hRef.get();
        final currentOwner = hSnap.data()?['ownerUid'] as String?;
        final nextOwner = remaining.first;

        if (currentOwner == user.uid) {
          await db.collection('householdCodes').doc(oldHid).set({
            'ownerUid': nextOwner,
          }, SetOptions(merge: true));
        }

        await hRef.update({
          if (currentOwner == user.uid) 'ownerUid': nextOwner,
          'members': FieldValue.arrayRemove([user.uid]),
          'memberNames.${user.uid}': FieldValue.delete(),
        });

        for (final otherUid in remaining) {
          await _sendNotificationToUid(
            toUid: otherUid,
            title: 'Zmiana w budżecie',
            message: '${_userLabel(user)} opuścił(a) wspólny budżet $oldHid.',
            payload: 'settings',
            householdIdOverride: oldHid,
          );
        }
      }

      await _householdSub?.cancel();
      _householdSub = null;
      await _joinRequestsSub?.cancel();
      _joinRequestsSub = null;

      await _createPersonalHousehold(user, keepData: keepData);
    } catch (e) {
      _syncError = 'Nie udało się opuścić budżetu: $e';
    } finally {
      _syncBusy = false;
      _notifySyncUi();
    }
  }

  Future<void> _signOutGoogle() async {
    _syncBusy = true;
    _notifySyncUi();
    try {
      await _householdSub?.cancel();
      _householdSub = null;
      await _joinRequestsSub?.cancel();
      _joinRequestsSub = null;
      await _pendingJoinSub?.cancel();
      _pendingJoinSub = null;
      _householdId = null;
      _memberUids = [];
      _memberNames = [];
      _joinRequests = [];
      _lastCloudJson = '';
      _syncError = null;
      await FirebaseAuth.instance.signOut();
      if (_googleInit) {
        await GoogleSignIn.instance.signOut();
      }
    } catch (_) {
    } finally {
      _syncBusy = false;
      _notifySyncUi();
    }
  }

  Future<void> _deleteAccount({required bool clearLocalData}) async {
    if (Firebase.apps.isEmpty) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    _syncBusy = true;
    _syncError = null;
    _notifySyncUi();

    try {
      final db = FirebaseFirestore.instance;
      final uid = user.uid;
      final hid = _householdId;

      // 1. Anuluj ewentualną oczekującą prośbę o dołączenie
      if (_pendingJoinCode != null && _pendingJoinCode!.isNotEmpty) {
        await _cancelPendingJoin();
      }

      // 2. Usuń powiadomienia skierowane do użytkownika
      try {
        final notifSnap = await db
            .collection('notifications')
            .where('toUserId', isEqualTo: uid)
            .get();
        if (notifSnap.docs.isNotEmpty) {
          final batch = db.batch();
          for (final d in notifSnap.docs) {
            batch.delete(d.reference);
          }
          await batch.commit();
        }
      } catch (_) {}

      // 3. Opuść wspólny budżet lub usuń prywatny budżet, jeśli jesteś jedynym członkiem
      if (hid != null && hid.isNotEmpty) {
        final hRef = db.collection('households').doc(hid);
        final remaining = _memberUids.where((id) => id != uid).toList();
        try {
          if (remaining.isNotEmpty) {
            final hSnap = await hRef.get();
            final currentOwner = hSnap.data()?['ownerUid'] as String?;
            final nextOwner = remaining.first;
            if (currentOwner == uid) {
              await db.collection('householdCodes').doc(hid).set({
                'ownerUid': nextOwner,
              }, SetOptions(merge: true));
            }
            await hRef.update({
              if (currentOwner == uid) 'ownerUid': nextOwner,
              'members': FieldValue.arrayRemove([uid]),
              'memberNames.$uid': FieldValue.delete(),
            });
          } else {
            try {
              await db.collection('householdCodes').doc(hid).delete();
            } catch (_) {}
            try {
              await hRef.delete();
            } catch (_) {}
          }
        } catch (_) {}
      }

      // 4. Usuń dokument profilu użytkownika
      try {
        await db.collection('users').doc(uid).delete();
      } catch (_) {}

      // 5. Usuń konto Firebase Auth (z ponownym logowaniem Google, jeśli wymagane)
      try {
        await user.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code == 'requires-recent-login') {
          if (!_googleInit) {
            await GoogleSignIn.instance.initialize(
              serverClientId: googleWebClientId,
            );
            _googleInit = true;
          }
          final googleUser = await GoogleSignIn.instance.authenticate();
          final idToken = googleUser.authentication.idToken;
          if (idToken == null) {
            throw Exception('Ponowne uwierzytelnienie nie powiodło się.');
          }
          final cred = GoogleAuthProvider.credential(idToken: idToken);
          await user.reauthenticateWithCredential(cred);
          await user.delete();
        } else {
          rethrow;
        }
      }

      await _householdSub?.cancel();
      _householdSub = null;
      await _joinRequestsSub?.cancel();
      _joinRequestsSub = null;
      await _pendingJoinSub?.cancel();
      _pendingJoinSub = null;
      await _notifSub?.cancel();
      _notifSub = null;

      _householdId = null;
      _lastSyncedHouseholdId = null;
      _memberUids = [];
      _memberNames = [];
      _joinRequests = [];
      _notifications = [];
      _lastCloudJson = '';

      if (clearLocalData && mounted) {
        super.setState(() {
          _clearPlannerData();
          incomeController.clear();
        });
        await _saveLocalOnly();
        await _rescheduleFixedNotifications();
      }

      if (_googleInit) {
        await GoogleSignIn.instance.signOut();
      }
    } catch (e) {
      _syncError = 'Nie udało się usunąć konta: $e';
      rethrow;
    } finally {
      _syncBusy = false;
      _notifySyncUi();
    }
  }

  // ---------- Stałe wydatki per okres ----------
  List<FixedItem> fixedFor(int idx) {
    final own = fixedByMonth[idx];
    if (own != null) return own;
    int? best;
    for (final k in fixedByMonth.keys) {
      if (k < idx && (best == null || k > best)) best = k;
    }
    if (best == null) return [];
    return fixedByMonth[best]!
        .map((f) => FixedItem(
              f.id,
              f.name,
              f.locked ? f.amount : null,
              f.locked,
              f.category,
              false,
              f.dueDay,
            ))
        .toList();
  }

  List<FixedItem> materialize(int idx) =>
      fixedByMonth.putIfAbsent(idx, () => fixedFor(idx));

  double fixedTotal(int idx) =>
      fixedFor(idx).fold(0.0, (s, f) => s + (f.amount ?? 0));

  Future<FixedDraft?> askFixed({
    required String title,
    String? name,
    double? amount,
    bool locked = false,
    ExpenseCat category = ExpenseCat.bills,
    int? dueDay,
  }) {
    final nameC = TextEditingController(text: name ?? '');
    final amountC = TextEditingController(
        text: amount == null ? '' : amount.toStringAsFixed(2));
    final dueC = TextEditingController(text: dueDay?.toString() ?? '');
    bool isLocked = locked;
    ExpenseCat selectedCat = category;
    bool manualCat = name != null && name.isNotEmpty;
    String? nameError;
    String? amountError;
    String? dueError;

    return showDialog<FixedDraft>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameC,
                  decoration: InputDecoration(
                    labelText: 'Nazwa',
                    errorText: nameError,
                  ),
                  onChanged: (val) {
                    if (!manualCat) {
                      final g = guessCategory(val, fallback: ExpenseCat.bills);
                      if (g != selectedCat) setD(() => selectedCat = g);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountC,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Kwota (zł)',
                    helperText: isLocked
                        ? 'Zablokowana na ${monthLabel()} i kolejne okresy'
                        : 'Kwota tylko dla: ${monthLabel()}',
                    errorText: amountError,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: dueC,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText:
                        'Termin płatności – dzień miesiąca (opcjonalnie)',
                    hintText: 'np. 10',
                    helperText: defaultFixedDueDay != null
                        ? 'Puste = użyj domyślnego dnia z ustawień (${defaultFixedDueDay}.)'
                        : 'Przypomnienie o ${two(fixedReminderHour)}:${two(fixedReminderMinute)}, jeśli nieopłacone',
                    errorText: dueError,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final d in [5, 10, 15, 20, 25])
                      ActionChip(
                        label: Text('$d.',
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700)),
                        backgroundColor: dueC.text.trim() == '$d'
                            ? const Color(0xFFD9F7F2)
                            : const Color(0xFFF5F7FB),
                        side: BorderSide(
                          color: dueC.text.trim() == '$d'
                              ? teal
                              : const Color(0xFFE7ECF4),
                        ),
                        onPressed: () => setD(() {
                          dueC.text = '$d';
                          dueError = null;
                        }),
                      ),
                    if (dueC.text.isNotEmpty)
                      ActionChip(
                        label: const Text('Wyczyść',
                            style: TextStyle(fontSize: 11, color: muted)),
                        onPressed: () => setD(() {
                          dueC.clear();
                          dueError = null;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setD(() => isLocked = !isLocked),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: isLocked
                          ? const Color(0xFFEAFBF8)
                          : const Color(0xFFF5F7FB),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isLocked
                            ? teal.withValues(alpha: 0.45)
                            : const Color(0xFFE7ECF4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isLocked
                              ? Icons.lock_rounded
                              : Icons.lock_open_rounded,
                          color: isLocked ? teal : muted,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Zablokuj kwotę na kolejne okresy',
                                style: TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isLocked
                                    ? 'Kwota skopiuje się automatycznie (możesz edytować)'
                                    : 'W kolejnych okresach kwota będzie pusta',
                                style:
                                    const TextStyle(color: muted, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: isLocked,
                          activeThumbColor: teal,
                          onChanged: (v) => setD(() => isLocked = v),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Kategoria',
                    style: TextStyle(
                        color: muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                _categoryPicker(
                  selected: selectedCat,
                  onSelected: (c) => setD(() {
                    selectedCat = c;
                    manualCat = true;
                  }),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () {
                final n = nameC.text.trim();
                final txt = amountC.text.trim().replaceAll(',', '.');
                double? v;
                if (txt.isNotEmpty) v = double.tryParse(txt);
                final dueTxt = dueC.text.trim();
                int? parsedDue;
                if (dueTxt.isNotEmpty) {
                  parsedDue = int.tryParse(dueTxt);
                }
                final badName = n.isEmpty;
                final badAmount = txt.isNotEmpty && v == null;
                final badDue = dueTxt.isNotEmpty &&
                    (parsedDue == null || parsedDue < 1 || parsedDue > 31);
                if (badName || badAmount || badDue) {
                  setD(() {
                    nameError = badName ? 'Wpisz nazwę' : null;
                    amountError = badAmount ? 'Wpisz poprawną kwotę' : null;
                    dueError = badDue ? 'Wpisz dzień od 1 do 31' : null;
                  });
                  return;
                }
                Navigator.pop(
                    ctx, FixedDraft(n, v, isLocked, selectedCat, parsedDue));
              },
              child: const Text('Zapisz'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> addFixed() async {
    final d = await askFixed(title: 'Nowy stały wydatek');
    if (d == null) return;
    final idx = mIdx(month);
    final id = nextFixedId++;
    if ((d.amount ?? 0) > 0) {
      _queueFamilyExpenseEvent(d.name, d.amount!, 'tab:1');
    }
    setState(() {
      materialize(idx).add(FixedItem(
        id,
        d.name,
        d.amount,
        d.locked,
        d.category,
        false,
        d.dueDay,
      ));
      for (final e in fixedByMonth.entries) {
        if (e.key > idx) {
          e.value.add(FixedItem(
            id,
            d.name,
            d.locked ? d.amount : null,
            d.locked,
            d.category,
            false,
            d.dueDay,
          ));
        }
      }
    });
    _notifyMembers(
      'Nowy stały wydatek',
      '${d.name}${d.amount != null ? ' (${fmt(d.amount!)})' : ''}',
      payload: 'tab:1',
    );
    await _rescheduleFixedNotifications();
    if (d.dueDay != null || defaultFixedDueDay != null) {
      await NotificationService.instance.requestPermissions();
    }
  }

  Future<void> editFixed(FixedItem f) async {
    final oldAmount = f.amount;
    final wasLocked = f.locked;
    final d = await askFixed(
      title: 'Edytuj stały wydatek',
      name: f.name,
      amount: f.amount,
      locked: f.locked,
      category: f.category,
      dueDay: f.dueDay,
    );
    if (d == null) return;
    final idx = mIdx(month);
    setState(() {
      final cur = materialize(idx).firstWhere((x) => x.id == f.id);
      cur.amount = d.amount;
      cur.locked = d.locked;
      cur.name = d.name;
      cur.category = d.category;
      cur.dueDay = d.dueDay;

      for (final e in fixedByMonth.entries) {
        if (e.key > idx) {
          for (final x in e.value) {
            if (x.id == f.id) {
              x.name = d.name;
              x.category = d.category;
              x.dueDay = d.dueDay;
              if (d.locked) {
                if (x.locked || x.amount == null) {
                  x.locked = true;
                  x.amount = d.amount;
                }
              } else if (wasLocked && x.locked && x.amount == oldAmount) {
                x.locked = false;
                x.amount = null;
              }
            }
          }
        }
      }
    });
    _notifyMembers(
      'Zmiana w stałym wydatku',
      '${d.name}${d.amount != null ? ' (${fmt(d.amount!)})' : ''}',
      payload: 'tab:1',
    );
    await _rescheduleFixedNotifications();
    if (d.dueDay != null) {
      await NotificationService.instance.requestPermissions();
    }
  }

  void toggleFixedPaid(FixedItem f) {
    final idx = mIdx(month);
    late bool nowPaid;
    setState(() {
      final cur = materialize(idx).firstWhere((x) => x.id == f.id);
      cur.paid = !cur.paid;
      nowPaid = cur.paid;
    });
    _notifyMembers(
      nowPaid ? 'Opłacono rachunek' : 'Cofnięto opłacenie',
      '${f.name}${f.amount != null ? ' (${fmt(f.amount!)})' : ''}',
      payload: 'tab:1',
    );
    _rescheduleFixedNotifications();
  }

  void deleteFixedWithUndo(FixedItem f) {
    final idx = mIdx(month);
    final Map<int, ({int index, FixedItem item})> removed = {};
    setState(() {
      materialize(idx);
      for (final e in fixedByMonth.entries) {
        if (e.key >= idx) {
          final pos = e.value.indexWhere((x) => x.id == f.id);
          if (pos != -1) {
            removed[e.key] = (index: pos, item: e.value.removeAt(pos));
          }
        }
      }
    });
    _notifyMembers('Usunięto stały wydatek', f.name, payload: 'tab:1');
    _rescheduleFixedNotifications();
    _showUndoSnackBar(
      'Usunięto „${f.name}”',
      () {
        setState(() {
          for (final r in removed.entries) {
            final list = fixedByMonth[r.key];
            if (list != null) {
              list.insert(r.value.index.clamp(0, list.length), r.value.item);
            }
          }
        });
        _notifyMembers('Przywrócono stały wydatek', f.name, payload: 'tab:1');
        _rescheduleFixedNotifications();
      },
    );
  }

  void deleteEntryWithUndo(List<Entry> source, Entry e) {
    final pos = source.indexOf(e);
    if (pos == -1) return;
    final curIdx = mIdx(month);
    final startIdx = mIdx(periodForDate(e.date));
    final splitHere = e.locked && curIdx > startIdx;
    final prevUntil = e.untilPeriod;
    setState(() {
      if (splitHere) {
        e.untilPeriod = curIdx;
      } else {
        source.removeAt(pos);
      }
    });
    final isInc = identical(source, extraIncome);
    final payload =
        isInc ? 'tab:0' : (identical(source, shopping) ? 'tab:2' : 'tab:3');
    _notifyMembers(
      isInc ? 'Usunięto wpływ' : 'Usunięto wydatek',
      '${e.name} (${fmt(e.amount)})',
      payload: payload,
    );
    _showUndoSnackBar(
      splitHere
          ? 'Zatrzymano „${e.name}” od tego okresu'
          : 'Usunięto „${e.name}”',
      () {
        setState(() {
          if (splitHere) {
            e.untilPeriod = prevUntil;
          } else {
            source.insert(pos.clamp(0, source.length), e);
          }
        });
        _notifyMembers(
          isInc ? 'Przywrócono wpływ' : 'Przywrócono wydatek',
          '${e.name} (${fmt(e.amount)})',
          payload: payload,
        );
      },
    );
  }

  void deleteShopItemWithUndo(ShopList list, ShopItem item) {
    final pos = list.items.indexOf(item);
    if (pos == -1) return;
    setState(() => list.items.removeAt(pos));
    _showUndoSnackBar(
      'Usunięto „${item.name}”',
      () => setState(
          () => list.items.insert(pos.clamp(0, list.items.length), item)),
    );
  }

  void clearDoneShopItemsWithUndo(ShopList list) {
    final removed = <({int index, ShopItem item})>[];
    for (int i = 0; i < list.items.length; i++) {
      if (list.items[i].done) {
        removed.add((index: i, item: list.items[i]));
      }
    }
    if (removed.isEmpty) return;

    setState(() {
      list.items.removeWhere((it) => it.done);
    });
    _notifyMembers(
      'Wyczyszczono kupione – ${list.store}',
      'Usunięto ${removed.length} pozycji',
      payload: 'tab:2:lists',
    );
    _showUndoSnackBar(
      'Usunięto kupione produkty (${removed.length})',
      () {
        setState(() {
          for (final r in removed) {
            list.items.insert(r.index.clamp(0, list.items.length), r.item);
          }
        });
      },
    );
  }

  void _showUndoSnackBar(String text, VoidCallback onUndo) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'COFNIJ',
            textColor: const Color(0xFF5EEAD4),
            onPressed: onUndo,
          ),
        ),
      );
  }

  // ---------- Obliczenia ----------
  List<Entry> inMonth(List<Entry> l) =>
      l.where((e) => entryActiveInPeriod(e, month, billingStartDay)).toList()
        ..sort((a, b) => effectiveEntryDate(a, month, billingStartDay)
            .compareTo(effectiveEntryDate(b, month, billingStartDay)));

  double get salary => salaries[monthKey(month)] ?? 0;

  double get extraIncomeSum => sum(inMonth(extraIncome));

  double get totalIncome => salary + extraIncomeSum;

  double get totalExpenses =>
      fixedTotal(mIdx(month)) +
      sum(inMonth(shopping)) +
      sum(inMonth(extraExpense));

  double get available => totalIncome - totalExpenses;

  String monthLabel([DateTime? m]) {
    final target = m ?? month;
    if (billingStartDay == 1) {
      return '${monthNames[target.month - 1]} ${target.year}';
    }
    final s = periodStart(target);
    final e = periodEndInclusive(target);
    if (s.year == e.year) {
      return '${two(s.day)}.${two(s.month)} – ${two(e.day)}.${two(e.month)}.${e.year}';
    }
    return '${two(s.day)}.${two(s.month)}.${s.year} – ${two(e.day)}.${two(e.month)}.${e.year}';
  }

  void _commitSalary() {
    final t = incomeController.text.trim().replaceAll(',', '.');
    if (t.isEmpty) return;
    final v = double.tryParse(t);
    if (v != null) salaries[monthKey(month)] = v;
  }

  void setMonth(DateTime m) {
    setState(() {
      _commitSalary();
      month = DateTime(m.year, m.month);
      final s = salaries[monthKey(month)];
      incomeController.text = s == null ? '' : s.toStringAsFixed(2);
    });
  }

  DateTime defaultDate() {
    final now = DateTime.now();
    return inPeriod(now, month) ? now : periodStart(month);
  }

  // ---------- Okna dialogowe ----------
  Widget _categoryPicker({
    required ExpenseCat selected,
    required ValueChanged<ExpenseCat> onSelected,
  }) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final c in ExpenseCat.values)
          ChoiceChip(
            selected: c == selected,
            showCheckmark: false,
            avatar: Icon(
              c.icon,
              size: 16,
              color: c == selected ? Colors.white : c.color,
            ),
            label: Text(
              c.label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: c == selected ? Colors.white : ink,
              ),
            ),
            selectedColor: c.color,
            backgroundColor: const Color(0xFFF5F7FB),
            side: BorderSide(
              color: c == selected ? c.color : const Color(0xFFE7ECF4),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            onSelected: (_) => onSelected(c),
          ),
      ],
    );
  }

  Future<Entry?> askEntry(
    String title, {
    required DateTime date,
    Entry? initial,
    String? initialName,
    bool showCategory = true,
    ExpenseCat defaultCategory = ExpenseCat.other,
    bool allowLock = false,
  }) {
    final startName = initial?.name ?? initialName ?? '';
    final nameC = TextEditingController(text: startName);
    final amountC = TextEditingController(
        text: initial == null ? '' : initial.amount.toStringAsFixed(2));
    DateTime picked = date;
    ExpenseCat selectedCat = initial?.category ??
        (initialName != null
            ? guessCategory(initialName, fallback: defaultCategory)
            : defaultCategory);
    bool manualCat = initial != null;
    bool isLocked = allowLock && (initial?.locked ?? false);
    String? amountError;

    return showDialog<Entry>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameC,
                  autofocus: initial == null && initialName == null,
                  decoration: InputDecoration(
                    labelText: showCategory
                        ? 'Opis (np. Orlen, Hert, Biedronka)'
                        : 'Opis (np. Premia, Zwrot, Sprzedaż)',
                  ),
                  onChanged: (val) {
                    if (showCategory && !manualCat) {
                      final g = guessCategory(val, fallback: defaultCategory);
                      if (g != selectedCat) setD(() => selectedCat = g);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountC,
                  autofocus: initialName != null,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Kwota (zł)',
                    errorText: amountError,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today),
                    label: Text(fmtDate(picked)),
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: ctx,
                        initialDate: picked,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (d != null) setD(() => picked = d);
                    },
                  ),
                ),
                if (allowLock) ...[
                  const SizedBox(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setD(() => isLocked = !isLocked),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: isLocked
                            ? const Color(0xFFEAFBF8)
                            : const Color(0xFFF5F7FB),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isLocked
                              ? teal.withValues(alpha: 0.45)
                              : const Color(0xFFE7ECF4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            isLocked
                                ? Icons.lock_rounded
                                : Icons.lock_open_rounded,
                            color: isLocked ? teal : muted,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Zablokuj wpływ na kolejne okresy',
                                  style: TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isLocked
                                      ? 'Wpływ przeniesie się automatycznie (możesz edytować)'
                                      : 'Wpływ jednorazowy tylko dla: ${monthLabel(periodForDate(picked))}',
                                  style: const TextStyle(
                                      color: muted, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: isLocked,
                            activeThumbColor: teal,
                            onChanged: (v) => setD(() => isLocked = v),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (showCategory) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Text('Kategoria',
                          style: TextStyle(
                              color: muted,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                      const Spacer(),
                      if (!manualCat && nameC.text.trim().isNotEmpty)
                        const Text('Auto',
                            style: TextStyle(
                                color: teal,
                                fontSize: 11,
                                fontWeight: FontWeight.w800)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _categoryPicker(
                    selected: selectedCat,
                    onSelected: (c) => setD(() {
                      selectedCat = c;
                      manualCat = true;
                    }),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () {
                final v =
                    double.tryParse(amountC.text.trim().replaceAll(',', '.'));
                if (v == null || v <= 0) {
                  setD(() => amountError = 'Wpisz poprawną kwotę');
                  return;
                }
                final name =
                    nameC.text.trim().isEmpty ? 'Bez opisu' : nameC.text.trim();
                final finalCat = showCategory
                    ? (manualCat
                        ? selectedCat
                        : guessCategory(name, fallback: defaultCategory))
                    : ExpenseCat.other;
                final author =
                    initial != null ? initial.addedBy : _currentAuthorName();
                Navigator.pop(
                  ctx,
                  Entry(
                    name,
                    v,
                    picked,
                    finalCat,
                    author,
                    allowLock ? isLocked : false,
                    initial?.untilPeriod,
                  ),
                );
              },
              child: Text(initial == null ? 'Dodaj' : 'Zapisz'),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> askName(String title) {
    final c = TextEditingController();
    String? nameError;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: c,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Nazwa',
              errorText: nameError,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () {
                if (c.text.trim().isEmpty) {
                  setD(() => nameError = 'Wpisz nazwę');
                  return;
                }
                Navigator.pop(ctx, c.text.trim());
              },
              child: const Text('Dodaj'),
            ),
          ],
        ),
      ),
    );
  }

  Future<ShopList?> askNewList() {
    final storeC = TextEditingController();
    final itemsC = TextEditingController();
    String? storeError;
    return showDialog<ShopList>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Nowa lista zakupów'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: storeC,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Nagłówek (np. nazwa sklepu)',
                    errorText: storeError,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: itemsC,
                  keyboardType: TextInputType.multiline,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Produkty (każdy w nowej linii, opcjonalnie)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () {
                final s = storeC.text.trim();
                if (s.isEmpty) {
                  setD(() => storeError = 'Wpisz nagłówek listy');
                  return;
                }
                final l = ShopList(s);
                for (final line in itemsC.text.split('\n')) {
                  final t = line.trim();
                  if (t.isNotEmpty) l.items.add(ShopItem(t));
                }
                Navigator.pop(ctx, l);
              },
              child: const Text('Utwórz'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> confirmDeleteList(ShopList l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Usunąć listę „${l.store}”?'),
        content: const Text('Usunięta zostanie cała lista wraz z produktami.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      setState(() => shopLists.remove(l));
      _notifyMembers('Usunięto listę zakupów', l.store, payload: 'tab:2:lists');
    }
  }

  Future<void> addMonthly(
    List<Entry> list,
    String title, {
    bool showCategory = true,
    bool allowLock = false,
    ExpenseCat defaultCategory = ExpenseCat.other,
    bool notifyFamily = false,
    String payload = 'tab:3',
  }) async {
    final e = await askEntry(
      title,
      date: defaultDate(),
      showCategory: showCategory,
      defaultCategory: defaultCategory,
      allowLock: allowLock,
    );
    if (e == null) return;
    if (notifyFamily) {
      _queueFamilyExpenseEvent(e.name, e.amount, payload);
    }
    list.add(e);
    setMonth(periodForDate(e.date));
    _notifyMembers(
      title,
      '${e.name} (${fmt(e.amount)})${e.locked ? ' • zablokowany' : ''}',
      payload: payload,
    );
  }

  Future<void> editEntry(
    Entry e, {
    required String title,
    List<Entry>? source,
    bool showCategory = true,
    bool allowLock = false,
    bool syncDay = false,
    String payload = 'tab:0',
  }) async {
    final res = await askEntry(
      title,
      date: effectiveEntryDate(e, month, billingStartDay),
      initial: e,
      showCategory: showCategory,
      defaultCategory: e.category,
      allowLock: allowLock,
    );
    if (res == null || !mounted) return;
    final curIdx = mIdx(month);
    final startIdx = mIdx(periodForDate(e.date));
    setState(() {
      if (allowLock && e.locked && curIdx > startIdx && source != null) {
        final prevUntil = e.untilPeriod;
        e.untilPeriod = curIdx;
        source.add(Entry(
          res.name,
          res.amount,
          res.date,
          res.category,
          res.addedBy,
          res.locked,
          res.locked ? prevUntil : null,
        ));
      } else {
        e.name = res.name;
        e.amount = res.amount;
        e.date = res.date;
        e.category = res.category;
        e.locked = allowLock && res.locked;
        if (!e.locked) {
          e.untilPeriod = null;
        }
      }
      if (syncDay) {
        day = DateTime(res.date.year, res.date.month, res.date.day);
      }
    });
    _notifyMembers(
      'Edytowano wpis',
      '${res.name} (${fmt(res.amount)})${res.locked ? ' • zablokowany' : ''}',
      payload: payload,
    );
  }

  Future<void> onAdd() async {
    switch (tab) {
      case 0:
        await addMonthly(
          extraIncome,
          'Dodatkowy wpływ',
          showCategory: false,
          allowLock: true,
          payload: 'tab:0',
        );
        break;
      case 1:
        await addFixed();
        break;
      case 2:
        if (shopSegment == 1) {
          final l = await askNewList();
          if (l != null && mounted) {
            setState(() => shopLists.add(l));
            _notifyMembers(
              'Nowa lista zakupów',
              '${l.store} (${l.items.length} poz.)',
              payload: 'tab:2:lists',
            );
          }
        } else {
          final e = await askEntry(
            'Wydatek zakupowy',
            date: day,
            defaultCategory: ExpenseCat.food,
          );
          if (e != null && mounted) {
            _queueFamilyExpenseEvent(e.name, e.amount, 'tab:2');
            setState(() {
              shopping.add(e);
              day = DateTime(e.date.year, e.date.month, e.date.day);
            });
            _notifyMembers(
              'Wydatek zakupowy',
              '${e.name} (${fmt(e.amount)})',
              payload: 'tab:2',
            );
          }
        }
        break;
      case 3:
        await addMonthly(
          extraExpense,
          'Wydatek dodatkowy',
          notifyFamily: true,
          payload: 'tab:3',
        );
        break;
    }
  }

  Future<void> openExpenseCalendar(
      DateTime initialDay, ValueChanged<DateTime> onSelected) async {
    final chosen = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _CalendarModal(
        initialDay: initialDay,
        extraIncome: extraIncome,
        shopping: shopping,
        extraExpense: extraExpense,
        heatmap: calendarHeatmap,
        billingStartDay: billingStartDay,
        activePeriodStart: periodStart(month),
        activePeriodEnd: periodEndInclusive(month),
      ),
    );
    if (chosen != null && mounted) {
      onSelected(chosen);
    }
  }

  void openPeriodCalendar() {
    final now = DateTime.now();
    final initial = inPeriod(now, month) ? dateOnly(now) : periodStart(month);
    openExpenseCalendar(initial, (chosen) {
      setState(() {
        _commitSalary();
        day = chosen;
        sumDay = chosen;
        month = periodForDate(chosen);
        final s = salaries[monthKey(month)];
        incomeController.text = s == null ? '' : s.toStringAsFixed(2);
      });
    });
  }

  void openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => _SettingsPage(
          calendarHeatmap: calendarHeatmap,
          onHeatmapChanged: (v) => setState(() => calendarHeatmap = v),
          billingStartDay: billingStartDay,
          onBillingStartDayChanged: (d) {
            setState(() {
              _commitSalary();
              billingStartDay = d;
              month = periodForDate(DateTime.now());
              final s = salaries[monthKey(month)];
              incomeController.text = s == null ? '' : s.toStringAsFixed(2);
            });
            _rescheduleFixedNotifications();
          },
          notifyFamilyExpenses: notifyFamilyExpenses,
          onNotifyFamilyChanged: (v) async {
            if (v) await NotificationService.instance.requestPermissions();
            setState(() => notifyFamilyExpenses = v);
          },
          notifyFixedDue: notifyFixedDue,
          onNotifyFixedChanged: (v) async {
            if (v) await NotificationService.instance.requestPermissions();
            setState(() => notifyFixedDue = v);
            await _rescheduleFixedNotifications();
          },
          defaultFixedDueDay: defaultFixedDueDay,
          onDefaultFixedDueDayChanged: (d) async {
            setState(() => defaultFixedDueDay = d);
            await _rescheduleFixedNotifications();
          },
          fixedReminderHour: fixedReminderHour,
          fixedReminderMinute: fixedReminderMinute,
          onFixedReminderTimeChanged: (time) async {
            setState(() {
              fixedReminderHour = time.hour;
              fixedReminderMinute = time.minute;
            });
            await _rescheduleFixedNotifications();
          },
          onTestNotification: () =>
              NotificationService.instance.showTestNotification(),
          syncTick: _syncTick,
          getUser: () =>
              Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser,
          getHouseholdId: () => _householdId,
          getMemberNames: () => _memberNames,
          getMemberUids: () => _memberUids,
          getJoinRequests: () => _joinRequests,
          getPendingJoinCode: () => _pendingJoinCode,
          getSyncBusy: () => _syncBusy,
          getSyncError: () => _syncError,
          onSignIn: _signInWithGoogle,
          onSignOut: _signOutGoogle,
          onRequestJoinHousehold: _requestJoinHousehold,
          onApproveJoinRequest: _approveJoinRequest,
          onRejectJoinRequest: _rejectJoinRequest,
          onCancelPendingJoin: _cancelPendingJoin,
          onLeaveHousehold: (keepData) => _leaveHousehold(keepData: keepData),
          onDeleteAccount: ({required clearLocal}) =>
              _deleteAccount(clearLocalData: clearLocal),
        ),
      ),
    );
  }

  static const Color ink = Color(0xFF14213D);
  static const Color muted = Color(0xFF71809A);
  static const Color teal = Color(0xFF14B8A6);

  Widget header(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
        child: Row(
          children: [
            Container(
              width: 5,
              height: 23,
              decoration: BoxDecoration(
                color: teal,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                t,
                style: const TextStyle(
                  color: ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.3,
                ),
              ),
            ),
          ],
        ),
      );

  Widget totalTile(String label, double value, {String? subtitle}) => Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF14213D), Color(0xFF243B67)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF14213D).withValues(alpha: 0.14),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.functions_rounded,
                  color: Color(0xFF5EEAD4), size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: const TextStyle(
                          color: Colors.white70, fontWeight: FontWeight.w600)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Color(0xFF5EEAD4),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Text(fmt(value),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900)),
          ],
        ),
      );

  Widget emptyText(String t, {String? actionLabel, VoidCallback? onAction}) =>
      Container(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE8EDF5)),
        ),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                  color: const Color(0xFFEAFBF8),
                  borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.inbox_rounded, color: teal, size: 23),
            ),
            const SizedBox(height: 10),
            Text(t,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: muted, height: 1.4, fontWeight: FontWeight.w500)),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0F9488),
                  side: BorderSide(color: teal.withValues(alpha: 0.45)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800),
                ),
                onPressed: onAction,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(actionLabel),
              ),
            ],
          ],
        ),
      );

  Widget dayBar(DateTime d, ValueChanged<DateTime> onChanged,
      {String? subtitle}) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE8EDF5))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded),
            color: teal,
            onPressed: () => onChanged(DateTime(d.year, d.month, d.day - 1)),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => openExpenseCalendar(d, onChanged),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.calendar_month_rounded,
                            size: 18, color: teal),
                        const SizedBox(width: 8),
                        Text(fmtDate(d),
                            style: const TextStyle(
                                color: ink, fontWeight: FontWeight.w800)),
                        const SizedBox(width: 4),
                        const Icon(Icons.arrow_drop_down_rounded,
                            size: 18, color: muted),
                      ],
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: muted,
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded),
            color: teal,
            onPressed: () => onChanged(DateTime(d.year, d.month, d.day + 1)),
          ),
        ],
      ),
    );
  }

  List<Widget> entryTiles(
    List<Entry> shown,
    List<Entry> source, {
    bool showDate = true,
    bool showCategory = true,
    bool allowLock = false,
    String editTitle = 'Edytuj wpis',
    bool syncDay = false,
    String payload = 'tab:0',
  }) {
    return [
      for (final e in shown)
        Dismissible(
          key: ObjectKey(e),
          background: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            decoration: BoxDecoration(
                color: const Color(0xFFFFE7E7),
                borderRadius: BorderRadius.circular(18)),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.only(left: 22),
            child: const Icon(Icons.delete_outline_rounded, color: Colors.red),
          ),
          secondaryBackground: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            decoration: BoxDecoration(
                color: const Color(0xFFFFE7E7),
                borderRadius: BorderRadius.circular(18)),
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 22),
            child: const Icon(Icons.delete_outline_rounded, color: Colors.red),
          ),
          onDismissed: (_) => deleteEntryWithUndo(source, e),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
            child: Material(
              color: Colors.white,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: Color(0xFFE9EEF5)),
              ),
              child: InkWell(
                onTap: () => editEntry(
                  e,
                  title: editTitle,
                  source: source,
                  showCategory: showCategory,
                  allowLock: allowLock,
                  syncDay: syncDay,
                  payload: payload,
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: showCategory
                              ? e.category.color.withValues(alpha: 0.13)
                              : const Color(0xFFEAFBF8),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          showCategory
                              ? e.category.icon
                              : Icons.south_west_rounded,
                          color: showCategory ? e.category.color : teal,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(e.name,
                                      style: const TextStyle(
                                          color: ink,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14)),
                                ),
                                if (e.locked) ...[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.lock_rounded,
                                      size: 14, color: teal),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (showCategory) ...[
                                  Text(
                                    e.category.label,
                                    style: TextStyle(
                                      color: e.category.color,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (showDate || e.locked || e.addedBy != null)
                                    const Text(' • ',
                                        style: TextStyle(
                                            color: muted, fontSize: 11)),
                                ],
                                if (showDate) ...[
                                  Text(
                                      fmtDate(effectiveEntryDate(
                                          e, month, billingStartDay)),
                                      style: const TextStyle(
                                          color: muted, fontSize: 11)),
                                  if (e.locked || e.addedBy != null)
                                    const Text(' • ',
                                        style: TextStyle(
                                            color: muted, fontSize: 11)),
                                ],
                                if (e.locked) ...[
                                  const Text(
                                    'Zablokowany',
                                    style: TextStyle(
                                      color: teal,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (e.addedBy != null)
                                    const Text(' • ',
                                        style: TextStyle(
                                            color: muted, fontSize: 11)),
                                ],
                                if (e.addedBy != null)
                                  Text(
                                    e.addedBy!,
                                    style: const TextStyle(
                                      color: muted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(fmt(e.amount),
                          style: const TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w900,
                              fontSize: 14)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
  }

  Widget monthlyListTab(
    String title,
    List<Entry> source,
    String empty,
    String totalLabel, {
    List<Widget> top = const [],
    bool showCategory = true,
    bool allowLock = false,
    String editTitle = 'Edytuj wpis',
    String? emptyActionLabel,
    VoidCallback? onEmptyAction,
    String payload = 'tab:0',
  }) {
    final shown = inMonth(source);
    return ListView(
      padding: const EdgeInsets.only(bottom: 100),
      children: [
        ...top,
        header(title),
        if (shown.isEmpty)
          emptyText(
            empty,
            actionLabel: emptyActionLabel,
            onAction: onEmptyAction,
          ),
        ...entryTiles(
          shown,
          source,
          showCategory: showCategory,
          allowLock: allowLock,
          editTitle: editTitle,
          payload: payload,
        ),
        if (shown.isNotEmpty) totalTile(totalLabel, sum(shown)),
      ],
    );
  }

  // ---------- Karta postępu budżetu ----------
  Widget budgetProgressCard() {
    final inc = totalIncome;
    final exp = totalExpenses;
    final rem = available;
    final double ratio =
        inc <= 0 ? (exp > 0 ? 1.0 : 0.0) : (exp / inc).clamp(0.0, 1.0);
    final double pct = inc <= 0 ? (exp > 0 ? 100.0 : 0.0) : (exp / inc * 100);
    final overBudget = exp > inc && (inc > 0 || exp > 0);
    final Color barColor = overBudget
        ? const Color(0xFFEF4444)
        : (pct >= 75 ? const Color(0xFFF59E0B) : teal);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 2, 16, 2),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE8EDF5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'WYKORZYSTANIE BUDŻETU',
                style: TextStyle(
                  color: muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  overBudget
                      ? 'Przekroczono (${pct.toStringAsFixed(0)}%)'
                      : '${pct.toStringAsFixed(0)}% wydano',
                  style: TextStyle(
                    color: barColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 10,
              backgroundColor: const Color(0xFFEDF2F7),
              color: barColor,
            ),
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F9FC),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Wydano',
                          style: TextStyle(color: muted, fontSize: 11)),
                      const SizedBox(height: 2),
                      Text(
                        fmt(exp),
                        style: const TextStyle(
                          color: ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: rem < 0
                        ? const Color(0xFFFEF2F2)
                        : const Color(0xFFEAFBF8),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rem < 0 ? 'Brakuje' : 'Zostało',
                        style: TextStyle(
                          color: rem < 0
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF0F9488),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        fmt(rem),
                        style: TextStyle(
                          color: rem < 0
                              ? const Color(0xFFDC2626)
                              : const Color(0xFF0F9488),
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------- Zakładka: Wypłata ----------
  Widget incomeTab() {
    Future<void> addExtra() => addMonthly(
          extraIncome,
          'Dodatkowy wpływ',
          showCategory: false,
          allowLock: true,
          payload: 'tab:0',
        );

    final extraSum = extraIncomeSum;

    final salaryBox = Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF14213D), Color(0xFF176B70)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF14213D).withValues(alpha: 0.14),
              blurRadius: 18,
              offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.account_balance_wallet_rounded,
                    color: Color(0xFF5EEAD4), size: 20),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('TWOJA WYPŁATA',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1)),
                    const SizedBox(height: 2),
                    Text(monthLabel(),
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 15)),
                  ],
                ),
              ),
              const Icon(Icons.trending_up_rounded, color: Color(0xFF5EEAD4)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: incomeController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900),
                  cursorColor: const Color(0xFF5EEAD4),
                  decoration: InputDecoration(
                    hintText: '0,00',
                    hintStyle:
                        TextStyle(color: Colors.white.withValues(alpha: 0.45)),
                    suffixText: 'zł',
                    suffixStyle: const TextStyle(
                        color: Colors.white70, fontWeight: FontWeight.w700),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.12),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: 0.12))),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                            color: Color(0xFF5EEAD4), width: 1.5)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF5EEAD4),
                      foregroundColor: const Color(0xFF10233D),
                      padding: const EdgeInsets.symmetric(horizontal: 16)),
                  onPressed: () {
                    final v = double.tryParse(
                        incomeController.text.replaceAll(',', '.'));
                    if (v == null) return;
                    setState(() => salaries[monthKey(month)] = v);
                    FocusScope.of(context).unfocus();
                    _notifyMembers(
                      'Zaktualizowano wypłatę',
                      '${monthLabel()}: ${fmt(v)}',
                      payload: 'tab:0',
                    );
                  },
                  child: const Text('Zapisz'),
                ),
              ),
            ],
          ),
          if (extraSum > 0) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.add_circle_outline_rounded,
                      color: Color(0xFF5EEAD4), size: 16),
                  const SizedBox(width: 6),
                  Text(
                    'Dodatkowe: ${fmt(extraSum)}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Łącznie: ${fmt(totalIncome)}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    return monthlyListTab(
      'Dodatkowe wpływy',
      extraIncome,
      'Premia, zwrot lub sprzedaż? Dodaj je tutaj, aby powiększyć budżet.',
      'Razem dodatkowe wpływy',
      top: [salaryBox, budgetProgressCard()],
      showCategory: false,
      allowLock: true,
      editTitle: 'Edytuj dodatkowy wpływ',
      emptyActionLabel: 'Dodaj dodatkowy wpływ',
      onEmptyAction: addExtra,
      payload: 'tab:0',
    );
  }

  // ---------- Zakładka: Stałe wydatki ----------
  Widget fixedTab() {
    final idx = mIdx(month);
    final items = fixedFor(idx);
    final paidCount = items.where((f) => f.paid).length;
    final unpaidTotal =
        items.where((f) => !f.paid).fold(0.0, (s, f) => s + (f.amount ?? 0));
    final today = dateOnly(DateTime.now());

    return ListView(
      padding: const EdgeInsets.only(bottom: 100),
      children: [
        header('Stałe wydatki'),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text('Kontroluj cykliczne opłaty • ${monthLabel()}',
              style: const TextStyle(color: muted, fontSize: 12)),
        ),
        if (items.isEmpty)
          emptyText('Brak stałych wydatków w tym okresie. Dodaj przyciskiem +'),
        for (final f in items)
          Builder(builder: (context) {
            final effDue = f.dueDay ?? defaultFixedDueDay;
            final DateTime? dueDate =
                effDue == null ? null : dueDateInPeriod(month, effDue);
            final bool isDueToday =
                !f.paid && dueDate != null && sameDay(dueDate, today);
            final bool isOverdue =
                !f.paid && dueDate != null && today.isAfter(dueDate);

            final List<String> subParts = [
              f.category.label,
              if (f.paid) 'Opłacone ✓' else 'Do zapłaty',
              if (f.dueDay != null)
                'Termin: ${f.dueDay}.'
              else if (defaultFixedDueDay != null && !f.paid)
                'Domyślnie: $defaultFixedDueDay.',
              if (f.locked && !f.paid) 'Zablokowana',
            ];

            return Dismissible(
              key: ValueKey('$idx-${f.id}'),
              background: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                decoration: BoxDecoration(
                    color: const Color(0xFFFFE7E7),
                    borderRadius: BorderRadius.circular(18)),
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.only(left: 22),
                child:
                    const Icon(Icons.delete_outline_rounded, color: Colors.red),
              ),
              secondaryBackground: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                decoration: BoxDecoration(
                    color: const Color(0xFFFFE7E7),
                    borderRadius: BorderRadius.circular(18)),
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 22),
                child:
                    const Icon(Icons.delete_outline_rounded, color: Colors.red),
              ),
              onDismissed: (_) => deleteFixedWithUndo(f),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                child: Material(
                  color: f.paid
                      ? const Color(0xFFF9FCFB)
                      : (isOverdue ? const Color(0xFFFFF8F8) : Colors.white),
                  clipBehavior: Clip.antiAlias,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                    side: BorderSide(
                      color: f.paid
                          ? const Color(0xFFB7ECE3)
                          : (isOverdue
                              ? const Color(0xFFFECACA)
                              : (isDueToday
                                  ? const Color(0xFFFDE68A)
                                  : const Color(0xFFE8EDF5))),
                    ),
                  ),
                  child: InkWell(
                    onTap: () => editFixed(f),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 10, 14, 10),
                      child: Row(
                        children: [
                          Checkbox(
                            value: f.paid,
                            activeColor: const Color(0xFF16A34A),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6),
                            ),
                            onChanged: (_) => toggleFixedPaid(f),
                          ),
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                                color: f.category.color.withValues(alpha: 0.13),
                                borderRadius: BorderRadius.circular(12)),
                            child: Icon(f.category.icon,
                                color: f.category.color, size: 19),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        f.name,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: f.paid ? muted : ink,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                          decoration: f.paid
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                    ),
                                    if (f.locked) ...[
                                      const SizedBox(width: 6),
                                      const Icon(Icons.lock_rounded,
                                          size: 14, color: teal),
                                    ],
                                    if (isOverdue || isDueToday) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: isOverdue
                                              ? const Color(0xFFFEE2E2)
                                              : const Color(0xFFFEF3C7),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          isOverdue ? 'Po terminie' : 'Dziś',
                                          style: TextStyle(
                                            color: isOverdue
                                                ? const Color(0xFFDC2626)
                                                : const Color(0xFFD97706),
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 3),
                                f.amount == null
                                    ? const Text('Uzupełnij kwotę',
                                        style: TextStyle(
                                            color: Color(0xFFEA9B36),
                                            fontSize: 11))
                                    : Text(
                                        subParts.join(' • '),
                                        style: TextStyle(
                                          color: f.paid
                                              ? const Color(0xFF16A34A)
                                              : (isOverdue
                                                  ? const Color(0xFFDC2626)
                                                  : muted),
                                          fontSize: 11,
                                          fontWeight: f.paid
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                      ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            f.amount == null ? '—' : fmt(f.amount!),
                            style: TextStyle(
                              color: f.paid ? muted : ink,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(Icons.edit_rounded, size: 16, color: teal),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        if (items.isNotEmpty)
          totalTile(
            'Suma stałych wydatków',
            fixedTotal(idx),
            subtitle:
                'Opłacone $paidCount/${items.length} • Do zapłaty: ${fmt(unpaidTotal)}',
          ),
      ],
    );
  }

  // ---------- Zakładka: Zakupy ----------
  List<Widget> shoppingExpenses() {
    final items = shopping.where((e) => sameDay(e.date, day)).toList();
    return [
      dayBar(
        day,
        (d) => setState(() => day = d),
        subtitle: 'Wybierz datę, aby sprawdzić szczegóły',
      ),
      header('Wydatki z dnia'),
      if (items.isEmpty)
        emptyText('Brak wydatków tego dnia. Dodaj przyciskiem +'),
      ...entryTiles(
        items,
        shopping,
        showDate: false,
        editTitle: 'Edytuj wydatek zakupowy',
        syncDay: true,
        payload: 'tab:2',
      ),
      if (items.isNotEmpty) totalTile('Suma dnia', sum(items)),
    ];
  }

  Future<void> _saveListAsExpense(ShopList l) async {
    final e = await askEntry(
      'Wydatek z listy',
      date: day,
      initialName: l.store,
      defaultCategory: guessCategory(l.store, fallback: ExpenseCat.food),
    );
    if (e != null && mounted) {
      _queueFamilyExpenseEvent(e.name, e.amount, 'tab:2');
      setState(() {
        shopping.add(e);
        day = DateTime(e.date.year, e.date.month, e.date.day);
      });
      _notifyMembers(
        'Wydatek z listy ${l.store}',
        '${e.name} (${fmt(e.amount)})',
        payload: 'tab:2',
      );
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text('Dodano wydatek „${e.name}” (${fmt(e.amount)})'),
            action: SnackBarAction(
              label: 'POKAŻ',
              textColor: const Color(0xFF5EEAD4),
              onPressed: () {
                if (mounted) super.setState(() => shopSegment = 0);
              },
            ),
          ),
        );
    }
  }

  Widget listCard(ShopList l) {
    final done = l.items.where((i) => i.done).length;
    final progress = l.items.isEmpty ? 0.0 : done / l.items.length;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 7, 16, 9),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 10, 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                      color: const Color(0xFFEAFBF8),
                      borderRadius: BorderRadius.circular(14)),
                  child: const Icon(Icons.shopping_basket_rounded, color: teal),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l.store,
                          style: const TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w900,
                              fontSize: 15)),
                      const SizedBox(height: 3),
                      Text('$done z ${l.items.length} kupione',
                          style: const TextStyle(color: muted, fontSize: 11)),
                    ],
                  ),
                ),
                if (done > 0)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 6),
                      textStyle: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    icon: const Icon(Icons.playlist_remove_rounded, size: 17),
                    label: Text('Usuń kupione ($done)'),
                    onPressed: () => clearDoneShopItemsWithUndo(l),
                  ),
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded,
                      color: Color(0xFFB6C0D0)),
                  tooltip: 'Usuń całą listę',
                  onPressed: () => confirmDeleteList(l),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 5,
                  backgroundColor: const Color(0xFFEDF2F7),
                  color: teal),
            ),
          ),
          const SizedBox(height: 7),
          for (final item in l.items)
            Dismissible(
              key: ObjectKey(item),
              background: Container(color: const Color(0xFFFFE7E7)),
              onDismissed: (_) => deleteShopItemWithUndo(l, item),
              child: CheckboxListTile(
                value: item.done,
                activeColor: teal,
                controlAffinity: ListTileControlAffinity.leading,
                onChanged: (v) => setState(() => item.done = v ?? false),
                title: Text(
                  item.name,
                  style: TextStyle(
                    color: item.done ? const Color(0xFF9AA6B8) : ink,
                    fontWeight: FontWeight.w600,
                    decoration: item.done ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(9, 2, 12, 9),
            child: Row(
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                  label: const Text('Dodaj produkt'),
                  onPressed: () async {
                    final n = await askName('Nowy produkt – ${l.store}');
                    if (n != null && mounted) {
                      setState(() => l.items.add(ShopItem(n)));
                      _notifyMembers(
                        'Dodano do listy ${l.store}',
                        n,
                        payload: 'tab:2:lists',
                      );
                    }
                  },
                ),
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    backgroundColor: const Color(0xFFEAFBF8),
                    foregroundColor: const Color(0xFF0F9488),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11)),
                    textStyle: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                  icon: const Icon(Icons.receipt_long_rounded, size: 16),
                  label: const Text('Dodaj wydatek'),
                  onPressed: () => _saveListAsExpense(l),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> shoppingLists() {
    if (shopLists.isEmpty) {
      return [emptyText('Brak list zakupów. Dodaj listę przyciskiem +')];
    }
    return [for (final l in shopLists) listCard(l)];
  }

  Widget shoppingTab() {
    return ListView(
      padding: const EdgeInsets.only(bottom: 100),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: SegmentedButton<int>(
            style: SegmentedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: muted,
              selectedForegroundColor: const Color(0xFF087F75),
              selectedBackgroundColor: const Color(0xFFDDF8F3),
              side: const BorderSide(color: Color(0xFFE8EDF5)),
              textStyle:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
            segments: const [
              ButtonSegment(
                  value: 0,
                  label: Text('Wydatki'),
                  icon: Icon(Icons.receipt_long_rounded)),
              ButtonSegment(
                  value: 1,
                  label: Text('Listy zakupów'),
                  icon: Icon(Icons.checklist_rounded)),
            ],
            selected: {shopSegment},
            onSelectionChanged: (s) =>
                super.setState(() => shopSegment = s.first),
          ),
        ),
        if (shopSegment == 0) ...shoppingExpenses() else ...shoppingLists(),
      ],
    );
  }

  Widget extraExpenseTab() {
    return monthlyListTab(
      'Wydatki dodatkowe',
      extraExpense,
      'Brak wydatków dodatkowych w tym okresie. Dodaj przyciskiem +',
      'Razem wydatki dodatkowe',
      editTitle: 'Edytuj wydatek dodatkowy',
      payload: 'tab:3',
    );
  }

  // ---------- Zakładka: Podsumowanie ----------
  List<PieSlice> _categorySlices(bool byDay) {
    final Map<ExpenseCat, double> totals = {};
    void addVal(ExpenseCat c, double v) {
      if (v <= 0) return;
      totals[c] = (totals[c] ?? 0) + v;
    }

    if (byDay) {
      for (final e in shopping.where((e) => sameDay(e.date, sumDay))) {
        addVal(e.category, e.amount);
      }
      for (final e in extraExpense.where((e) => sameDay(e.date, sumDay))) {
        addVal(e.category, e.amount);
      }
    } else {
      for (final f in fixedFor(mIdx(month))) {
        addVal(f.category, f.amount ?? 0);
      }
      for (final e in inMonth(shopping)) {
        addVal(e.category, e.amount);
      }
      for (final e in inMonth(extraExpense)) {
        addVal(e.category, e.amount);
      }
    }

    final list = [
      for (final entry in totals.entries)
        PieSlice(
          entry.key.label,
          entry.value,
          entry.key.color,
          icon: entry.key.icon,
          category: entry.key,
        ),
    ]..sort((a, b) => b.value.compareTo(a.value));
    return list;
  }

  List<PieSlice> _personSlices(bool byDay) {
    final Map<String, double> totals = {};
    void addPerson(String? who, double v) {
      if (v <= 0) return;
      final name =
          (who != null && who.trim().isNotEmpty) ? who : 'Nieprzypisane';
      totals[name] = (totals[name] ?? 0) + v;
    }

    final shopList = byDay
        ? shopping.where((e) => sameDay(e.date, sumDay))
        : inMonth(shopping);
    for (final e in shopList) {
      addPerson(e.addedBy, e.amount);
    }

    final extraList = byDay
        ? extraExpense.where((e) => sameDay(e.date, sumDay))
        : inMonth(extraExpense);
    for (final e in extraList) {
      addPerson(e.addedBy, e.amount);
    }

    final double fixedV = byDay ? 0 : fixedTotal(mIdx(month));

    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final List<PieSlice> list = [];
    for (int i = 0; i < entries.length; i++) {
      final e = entries[i];
      final color = e.key == 'Nieprzypisane'
          ? const Color(0xFF64748B)
          : personColors[i % personColors.length];
      list.add(PieSlice(
        e.key,
        e.value,
        color,
        icon: Icons.person_rounded,
        personName: e.key,
      ));
    }

    if (fixedV > 0) {
      list.add(PieSlice(
        'Stałe (wspólne)',
        fixedV,
        const Color(0xFF7647A4),
        icon: Icons.home_work_rounded,
        personName: 'Stałe (wspólne)',
      ));
    }

    list.sort((a, b) => b.value.compareTo(a.value));
    return list;
  }

  void _showSliceDetails(PieSlice slice, bool byDay) {
    final List<_DetailRow> rows = [];

    String entrySub(Entry e, String src) {
      final parts = <String>[src, fmtDate(e.date)];
      if (e.addedBy != null) parts.add(e.addedBy!);
      return parts.join(' • ');
    }

    if (slice.category != null) {
      final cat = slice.category!;
      if (!byDay) {
        for (final f in fixedFor(mIdx(month))) {
          if (f.category == cat && (f.amount ?? 0) > 0) {
            rows.add(_DetailRow(
              name: f.name,
              amount: f.amount!,
              subtitle: f.paid ? 'Stały wydatek • Opłacone ✓' : 'Stały wydatek',
              icon: cat.icon,
              color: cat.color,
            ));
          }
        }
      }
      final shopList = byDay
          ? shopping.where((e) => sameDay(e.date, sumDay))
          : inMonth(shopping);
      for (final e in shopList) {
        if (e.category == cat) {
          rows.add(_DetailRow(
            name: e.name,
            amount: e.amount,
            subtitle: entrySub(e, 'Zakupy'),
            icon: cat.icon,
            color: cat.color,
          ));
        }
      }
      final extraList = byDay
          ? extraExpense.where((e) => sameDay(e.date, sumDay))
          : inMonth(extraExpense);
      for (final e in extraList) {
        if (e.category == cat) {
          rows.add(_DetailRow(
            name: e.name,
            amount: e.amount,
            subtitle: entrySub(e, 'Dodatkowe'),
            icon: cat.icon,
            color: cat.color,
          ));
        }
      }
    } else if (slice.personName != null) {
      final person = slice.personName!;
      if (person == 'Stałe (wspólne)' && !byDay) {
        for (final f in fixedFor(mIdx(month))) {
          if ((f.amount ?? 0) > 0) {
            rows.add(_DetailRow(
              name: f.name,
              amount: f.amount!,
              subtitle: '${f.category.label}${f.paid ? ' • Opłacone ✓' : ''}',
              icon: f.category.icon,
              color: f.category.color,
            ));
          }
        }
      } else {
        final shopList = byDay
            ? shopping.where((e) => sameDay(e.date, sumDay))
            : inMonth(shopping);
        for (final e in shopList) {
          final who = (e.addedBy != null && e.addedBy!.trim().isNotEmpty)
              ? e.addedBy!
              : 'Nieprzypisane';
          if (who == person) {
            rows.add(_DetailRow(
              name: e.name,
              amount: e.amount,
              subtitle: '${e.category.label} • Zakupy • ${fmtDate(e.date)}',
              icon: e.category.icon,
              color: e.category.color,
            ));
          }
        }
        final extraList = byDay
            ? extraExpense.where((e) => sameDay(e.date, sumDay))
            : inMonth(extraExpense);
        for (final e in extraList) {
          final who = (e.addedBy != null && e.addedBy!.trim().isNotEmpty)
              ? e.addedBy!
              : 'Nieprzypisane';
          if (who == person) {
            rows.add(_DetailRow(
              name: e.name,
              amount: e.amount,
              subtitle: '${e.category.label} • Dodatkowe • ${fmtDate(e.date)}',
              icon: e.category.icon,
              color: e.category.color,
            ));
          }
        }
      }
    } else if (slice.sectionIdx != null) {
      if (slice.sectionIdx == 0 && !byDay) {
        for (final f in fixedFor(mIdx(month))) {
          if ((f.amount ?? 0) > 0) {
            rows.add(_DetailRow(
              name: f.name,
              amount: f.amount!,
              subtitle: '${f.category.label}${f.paid ? ' • Opłacone ✓' : ''}',
              icon: f.category.icon,
              color: f.category.color,
            ));
          }
        }
      } else if (slice.sectionIdx == 1) {
        final list = byDay
            ? shopping.where((e) => sameDay(e.date, sumDay))
            : inMonth(shopping);
        for (final e in list) {
          rows.add(_DetailRow(
            name: e.name,
            amount: e.amount,
            subtitle: entrySub(e, e.category.label),
            icon: e.category.icon,
            color: e.category.color,
          ));
        }
      } else if (slice.sectionIdx == 2) {
        final list = byDay
            ? extraExpense.where((e) => sameDay(e.date, sumDay))
            : inMonth(extraExpense);
        for (final e in list) {
          rows.add(_DetailRow(
            name: e.name,
            amount: e.amount,
            subtitle: entrySub(e, e.category.label),
            icon: e.category.icon,
            color: e.category.color,
          ));
        }
      }
    }

    rows.sort((a, b) => b.amount.compareTo(a.amount));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.72,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFFF3F6FB),
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                border: Border(bottom: BorderSide(color: Color(0xFFE8EDF5))),
              ),
              child: Column(
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDDE3EE),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: slice.color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          slice.icon ?? Icons.pie_chart_rounded,
                          color: slice.color,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              slice.label,
                              style: const TextStyle(
                                color: ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              '${rows.length} pozycji • ${byDay ? fmtDate(sumDay) : monthLabel()}',
                              style:
                                  const TextStyle(color: muted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        fmt(slice.value),
                        style: const TextStyle(
                          color: ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  24 + MediaQuery.paddingOf(ctx).bottom,
                ),
                children: [
                  for (final r in rows)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE8EDF5)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: r.color.withValues(alpha: 0.13),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(r.icon, color: r.color, size: 18),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.name,
                                  style: const TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  r.subtitle,
                                  style: const TextStyle(
                                      color: muted, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            fmt(r.amount),
                            style: const TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget summaryTab() {
    final byDay = sumMode == 1;
    final double fixedV = byDay ? 0 : fixedTotal(mIdx(month));
    final double shopV = byDay
        ? sum(shopping.where((e) => sameDay(e.date, sumDay)))
        : sum(inMonth(shopping));
    final double extraV = byDay
        ? sum(extraExpense.where((e) => sameDay(e.date, sumDay)))
        : sum(inMonth(extraExpense));

    final sectionSlices = <PieSlice>[
      if (fixedV > 0)
        PieSlice('Stałe wydatki', fixedV, chartColors[0], sectionIdx: 0),
      if (shopV > 0) PieSlice('Zakupy', shopV, chartColors[1], sectionIdx: 1),
      if (extraV > 0)
        PieSlice('Wydatki dodatkowe', extraV, chartColors[2], sectionIdx: 2),
    ];
    final catSlices = _categorySlices(byDay);
    final personSlices = _personSlices(byDay);
    final slices = sumChartType == 0
        ? catSlices
        : (sumChartType == 1 ? sectionSlices : personSlices);

    final total = fixedV + shopV + extraV;
    final income = salary + sum(inMonth(extraIncome));

    return ListView(
      padding: const EdgeInsets.only(bottom: 30),
      children: [
        header('Twoje finanse'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: SegmentedButton<int>(
            style: SegmentedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: muted,
              selectedForegroundColor: const Color(0xFF087F75),
              selectedBackgroundColor: const Color(0xFFDDF8F3),
              side: const BorderSide(color: Color(0xFFE8EDF5)),
              textStyle:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
            segments: [
              ButtonSegment(
                  value: 0,
                  label: Text(billingStartDay == 1 ? 'Miesiąc' : 'Okres'),
                  icon: const Icon(Icons.calendar_month_rounded)),
              const ButtonSegment(
                  value: 1,
                  label: Text('Dzień'),
                  icon: Icon(Icons.today_rounded)),
            ],
            selected: {sumMode},
            onSelectionChanged: (s) => super.setState(() => sumMode = s.first),
          ),
        ),
        if (byDay)
          dayBar(sumDay, (d) => super.setState(() => sumDay = d))
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text('Zestawienie za ${monthLabel()}',
                style: const TextStyle(color: muted, fontSize: 12)),
          ),
        if (total == 0)
          emptyText(byDay
              ? 'Brak wydatków tego dnia.'
              : 'Brak wydatków w tym okresie.')
        else ...[
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 14),
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFE8EDF5))),
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text('STRUKTURA WYDATKÓW',
                          style: TextStyle(
                              color: muted,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.0)),
                    ),
                    _miniToggle(
                      labels: const ['Kategorie', 'Sekcje', 'Osoby'],
                      selected: sumChartType,
                      onChanged: (i) => super.setState(() => sumChartType = i),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Center(
                  child: SizedBox(
                    width: 218,
                    height: 218,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(218, 218),
                          painter: PiePainter(slices, Colors.white),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('ŁĄCZNIE',
                                style: TextStyle(
                                    color: muted,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1)),
                            const SizedBox(height: 5),
                            Text(fmt(total),
                                style: const TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 19)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Dotknij pozycję, aby zobaczyć szczegóły',
                    style: TextStyle(color: muted, fontSize: 10),
                  ),
                ),
                const SizedBox(height: 6),
                for (final s in slices)
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _showSliceDetails(s, byDay),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 7, horizontal: 4),
                      child: Row(
                        children: [
                          if (s.icon != null) ...[
                            Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: s.color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(s.icon, size: 15, color: s.color),
                            ),
                            const SizedBox(width: 9),
                          ] else ...[
                            Container(
                                width: 11,
                                height: 11,
                                decoration: BoxDecoration(
                                    color: s.color,
                                    borderRadius: BorderRadius.circular(4))),
                            const SizedBox(width: 9),
                          ],
                          Expanded(
                              child: Text(s.label,
                                  style: const TextStyle(
                                      color: ink,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12))),
                          Text(fmt(s.value),
                              style: const TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 12)),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 42,
                            child: Text(
                                '${(s.value / total * 100).toStringAsFixed(1)}%',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                    color: muted, fontSize: 11)),
                          ),
                          const SizedBox(width: 2),
                          const Icon(Icons.chevron_right_rounded,
                              size: 16, color: Color(0xFFB6C0D0)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (byDay)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Text(
                'Stałe wydatki są przypisane do okresu rozliczeniowego, więc w widoku dnia ich nie ma.',
                style: TextStyle(color: muted, fontSize: 11, height: 1.4)),
          )
        else ...[
          Container(
            margin: const EdgeInsets.fromLTRB(16, 2, 16, 12),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE8EDF5))),
            child: Column(
              children: [
                _summaryLine('Wpływy', income, Icons.south_west_rounded,
                    const Color(0xFF0F9D8A)),
                const Divider(height: 22),
                _summaryLine('Wydatki', total, Icons.north_east_rounded,
                    const Color(0xFFF59E0B)),
                const Divider(height: 22),
                Row(
                  children: [
                    Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                            color: const Color(0xFFEAFBF8),
                            borderRadius: BorderRadius.circular(11)),
                        child: const Icon(Icons.account_balance_wallet_rounded,
                            color: teal, size: 18)),
                    const SizedBox(width: 10),
                    const Expanded(
                        child: Text('Pozostało',
                            style: TextStyle(
                                color: ink, fontWeight: FontWeight.w900))),
                    Text(fmt(available),
                        style: TextStyle(
                            color: available < 0
                                ? Colors.red
                                : const Color(0xFF0F9488),
                            fontSize: 17,
                            fontWeight: FontWeight.w900)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _miniToggle({
    required List<String> labels,
    required int selected,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F6FB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < labels.length; i++)
            GestureDetector(
              onTap: () => onChanged(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: selected == i ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: selected == i
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          )
                        ]
                      : null,
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight:
                        selected == i ? FontWeight.w800 : FontWeight.w600,
                    color: selected == i ? ink : muted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _summaryLine(String label, double value, IconData icon, Color color) {
    return Row(
      children: [
        Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, color: color, size: 18)),
        const SizedBox(width: 10),
        Expanded(
            child: Text(label,
                style:
                    const TextStyle(color: ink, fontWeight: FontWeight.w700))),
        Text(fmt(value),
            style: const TextStyle(color: ink, fontWeight: FontWeight.w900)),
      ],
    );
  }

  Widget monthBar() {
    return Container(
      height: 48,
      color: const Color(0xFF101C3A),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded),
            color: Colors.white70,
            onPressed: () => setMonth(DateTime(month.year, month.month - 1)),
          ),
          Flexible(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: openPeriodCalendar,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.calendar_month_rounded,
                        size: 16, color: Color(0xFF5EEAD4)),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        monthLabel(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(Icons.arrow_drop_down_rounded,
                        size: 18, color: Colors.white70),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right_rounded),
            color: Colors.white70,
            onPressed: () => setMonth(DateTime(month.year, month.month + 1)),
          ),
        ],
      ),
    );
  }

  Widget currentPage() {
    switch (tab) {
      case 0:
        return incomeTab();
      case 1:
        return fixedTab();
      case 2:
        return shoppingTab();
      case 3:
        return extraExpenseTab();
      default:
        return summaryTab();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isSynced = _householdId != null;
    final unreadCount = _unreadNotifCount;
    final hasJoinRequests = _joinRequests.isNotEmpty;

    return PopScope(
      canPop: tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && tab != 0) {
          super.setState(() => tab = 0);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.wallet_rounded,
                    color: Color(0xFF5EEAD4), size: 22),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('PLANER WYDATKÓW',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.1)),
                    const SizedBox(height: 3),
                    Text(
                      fmt(available),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: available < 0
                              ? const Color(0xFFFF8B8B)
                              : Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: available < 0
                      ? const Color(0xFF6B2638)
                      : const Color(0xFF164E55),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(available < 0 ? 'MINUS' : 'SALDO',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.7)),
              ),
            ],
          ),
          actions: [
            _NotificationBellButton(
              unreadCount: unreadCount,
              onPressed: openNotifications,
            ),
            Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.settings_rounded),
                  tooltip: 'Ustawienia',
                  onPressed: openSettings,
                ),
                if (hasJoinRequests)
                  Positioned(
                    right: 9,
                    top: 9,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: const Color(0xFF101C3A), width: 1.5),
                      ),
                    ),
                  )
                else if (isSynced)
                  Positioned(
                    right: 10,
                    top: 10,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFF22C55E),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 4),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(48),
            child: monthBar(),
          ),
        ),
        body: _loaded
            ? currentPage()
            : const Center(child: CircularProgressIndicator()),
        floatingActionButton: tab == 4
            ? null
            : FloatingActionButton(
                onPressed: onAdd,
                child: const Icon(Icons.add),
              ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => super.setState(() => tab = i),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.payments_rounded), label: 'Wypłata'),
            NavigationDestination(
                icon: Icon(Icons.home_work_rounded), label: 'Stałe'),
            NavigationDestination(
                icon: Icon(Icons.shopping_cart_rounded), label: 'Zakupy'),
            NavigationDestination(
                icon: Icon(Icons.add_card_rounded), label: 'Dodatkowe'),
            NavigationDestination(
                icon: Icon(Icons.pie_chart_rounded), label: 'Podsumowanie'),
          ],
        ),
      ),
    );
  }
}

class _NotificationBellButton extends StatefulWidget {
  const _NotificationBellButton({
    required this.unreadCount,
    required this.onPressed,
  });

  final int unreadCount;
  final VoidCallback onPressed;

  @override
  State<_NotificationBellButton> createState() =>
      _NotificationBellButtonState();
}

class _NotificationBellButtonState extends State<_NotificationBellButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final Animation<double> _scaleAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    _scaleAnim = Tween<double>(begin: 1.0, end: 1.14).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
    if (widget.unreadCount > 0) {
      _pulseCtrl.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant _NotificationBellButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.unreadCount > 0 && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat(reverse: true);
    } else if (widget.unreadCount == 0 && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
      _pulseCtrl.reset();
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = widget.unreadCount > 0;
    final labelCount =
        widget.unreadCount > 99 ? '99+' : '${widget.unreadCount}';

    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: ScaleTransition(
        scale: hasUnread ? _scaleAnim : const AlwaysStoppedAnimation(1.0),
        child: Container(
          decoration: hasUnread
              ? BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.8),
                    width: 1.2,
                  ),
                )
              : null,
          child: IconButton(
            tooltip: 'Powiadomienia',
            onPressed: widget.onPressed,
            icon: Badge(
              isLabelVisible: hasUnread,
              backgroundColor: const Color(0xFFEF4444),
              textColor: Colors.white,
              label: Text(
                labelCount,
                style:
                    const TextStyle(fontSize: 10, fontWeight: FontWeight.w900),
              ),
              child: Icon(
                hasUnread
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                color: hasUnread ? const Color(0xFFFBBF24) : Colors.white70,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationsSheet extends StatelessWidget {
  const _NotificationsSheet({
    required this.notifTick,
    required this.getNotifications,
    required this.isLoggedIn,
    required this.onMarkRead,
    required this.onMarkAllRead,
    required this.onDelete,
    required this.onClearRead,
    required this.onOpenPayload,
    required this.onOpenSettings,
  });

  final ValueNotifier<int> notifTick;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> Function()
      getNotifications;
  final bool Function() isLoggedIn;
  final Future<void> Function(QueryDocumentSnapshot<Map<String, dynamic>> doc)
      onMarkRead;
  final Future<void> Function() onMarkAllRead;
  final Future<void> Function(QueryDocumentSnapshot<Map<String, dynamic>> doc)
      onDelete;
  final Future<void> Function() onClearRead;
  final void Function(String? payload) onOpenPayload;
  final VoidCallback onOpenSettings;

  static const Color ink = Color(0xFF14213D);
  static const Color muted = Color(0xFF71809A);
  static const Color teal = Color(0xFF14B8A6);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: notifTick,
      builder: (context, _, __) {
        final loggedIn = isLoggedIn();
        final list = getNotifications();
        final unreadCount = list
            .where((d) => (d.data()['isRead'] as bool? ?? false) == false)
            .length;
        final readCount = list.length - unreadCount;

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.78,
          ),
          decoration: const BoxDecoration(
            color: Color(0xFFF3F6FB),
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                  border: Border(bottom: BorderSide(color: Color(0xFFE8EDF5))),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDDE3EE),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: unreadCount > 0
                                ? const Color(0xFFFEF3C7)
                                : const Color(0xFFEAFBF8),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            unreadCount > 0
                                ? Icons.notifications_active_rounded
                                : Icons.notifications_rounded,
                            color: unreadCount > 0
                                ? const Color(0xFFD97706)
                                : teal,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Powiadomienia',
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              Text(
                                unreadCount > 0
                                    ? 'Nowe powiadomienia: $unreadCount'
                                    : 'Wszystko przeczytane',
                                style: TextStyle(
                                  color: unreadCount > 0
                                      ? const Color(0xFFD97706)
                                      : muted,
                                  fontSize: 11,
                                  fontWeight: unreadCount > 0
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (unreadCount > 0)
                          TextButton(
                            onPressed: onMarkAllRead,
                            child: const Text(
                              'Oznacz przeczytane',
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          )
                        else if (readCount > 0)
                          TextButton(
                            onPressed: onClearRead,
                            child: const Text(
                              'Wyczyść',
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (!loggedIn)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(Icons.cloud_off_rounded,
                          size: 42, color: muted),
                      const SizedBox(height: 10),
                      const Text(
                        'Zaloguj się przez Google w Ustawieniach i połącz z drugą osobą, aby otrzymywać powiadomienia o zmianach.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: onOpenSettings,
                        icon: const Icon(Icons.settings_rounded, size: 18),
                        label: const Text('Przejdź do ustawień'),
                      ),
                    ],
                  ),
                )
              else if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 24, vertical: 34),
                  child: Column(
                    children: [
                      Icon(Icons.notifications_paused_rounded,
                          size: 42, color: teal),
                      SizedBox(height: 10),
                      Text(
                        'Brak powiadomień.\nGdy druga osoba doda lub zmieni wpis we wspólnym budżecie, zobaczysz to tutaj.',
                        textAlign: TextAlign.center,
                        style:
                            TextStyle(color: muted, fontSize: 13, height: 1.4),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      12,
                      16,
                      24 + MediaQuery.paddingOf(context).bottom,
                    ),
                    itemCount: list.length,
                    itemBuilder: (ctx, i) {
                      final doc = list[i];
                      final data = doc.data();
                      final isRead = (data['isRead'] as bool?) ?? false;
                      final from = (data['fromName'] ?? 'Domownik').toString();
                      final title = (data['title'] ?? 'Zmiana').toString();
                      final msg = (data['message'] ?? '').toString();
                      final payload = data['payload'] as String?;
                      final ts = data['createdAt'] as Timestamp?;
                      final timeText = ts != null
                          ? fmtDateTime(ts.toDate())
                          : 'Przed chwilą';

                      return Dismissible(
                        key: ValueKey(doc.id),
                        background: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFE7E7),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 18),
                          child: const Icon(Icons.delete_outline_rounded,
                              color: Colors.red),
                        ),
                        direction: DismissDirection.endToStart,
                        onDismissed: (_) => onDelete(doc),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color:
                                isRead ? Colors.white : const Color(0xFFFFFBEB),
                            clipBehavior: Clip.antiAlias,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: isRead
                                    ? const Color(0xFFE8EDF5)
                                    : const Color(0xFFFDE68A),
                              ),
                            ),
                            child: InkWell(
                              onTap: () {
                                if (!isRead) onMarkRead(doc);
                                onOpenPayload(payload);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: isRead
                                            ? const Color(0xFFF1F5F9)
                                            : const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(11),
                                      ),
                                      child: Icon(
                                        isRead
                                            ? Icons.done_all_rounded
                                            : Icons
                                                .notifications_active_rounded,
                                        color: isRead
                                            ? muted
                                            : const Color(0xFFD97706),
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '$from • $title',
                                                  style: TextStyle(
                                                    color: ink,
                                                    fontWeight: isRead
                                                        ? FontWeight.w700
                                                        : FontWeight.w900,
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              ),
                                              if (!isRead)
                                                Container(
                                                  width: 8,
                                                  height: 8,
                                                  decoration:
                                                      const BoxDecoration(
                                                    color: Color(0xFFEF4444),
                                                    shape: BoxShape.circle,
                                                  ),
                                                ),
                                            ],
                                          ),
                                          if (msg.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              msg,
                                              style: TextStyle(
                                                color: isRead ? muted : ink,
                                                fontSize: 12,
                                                fontWeight: isRead
                                                    ? FontWeight.w400
                                                    : FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Text(
                                                timeText,
                                                style: const TextStyle(
                                                    color: muted, fontSize: 10),
                                              ),
                                              if (payload != null) ...[
                                                const Spacer(),
                                                const Text(
                                                  'Przejdź →',
                                                  style: TextStyle(
                                                    color: teal,
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CalendarItem {
  _CalendarItem(this.entry, this.isIncome, this.sourceLabel);
  final Entry entry;
  final bool isIncome;
  final String sourceLabel;
}

class _CalendarModal extends StatefulWidget {
  const _CalendarModal({
    required this.initialDay,
    required this.extraIncome,
    required this.shopping,
    required this.extraExpense,
    required this.heatmap,
    this.billingStartDay = 1,
    this.activePeriodStart,
    this.activePeriodEnd,
  });

  final DateTime initialDay;
  final List<Entry> extraIncome;
  final List<Entry> shopping;
  final List<Entry> extraExpense;
  final bool heatmap;
  final int billingStartDay;
  final DateTime? activePeriodStart;
  final DateTime? activePeriodEnd;

  @override
  State<_CalendarModal> createState() => _CalendarModalState();
}

class _CalendarModalState extends State<_CalendarModal> {
  late DateTime calMonth;
  late DateTime selectedDay;

  static const Color ink = Color(0xFF14213D);
  static const Color muted = Color(0xFF71809A);
  static const Color teal = Color(0xFF14B8A6);
  static const Color expenseRed = Color(0xFFDC2626);
  static const Color incomeGreen = Color(0xFF16A34A);

  @override
  void initState() {
    super.initState();
    selectedDay = DateTime(
      widget.initialDay.year,
      widget.initialDay.month,
      widget.initialDay.day,
    );
    calMonth = DateTime(selectedDay.year, selectedDay.month);
  }

  bool _extraIncomeOnDay(Entry e, DateTime d) {
    if (!e.locked) return sameDay(e.date, d);
    final p = calcPeriodForDate(d, widget.billingStartDay);
    return entryActiveInPeriod(e, p, widget.billingStartDay) &&
        sameDay(effectiveEntryDate(e, p, widget.billingStartDay), d);
  }

  double _dayIncome(DateTime d) =>
      sum(widget.extraIncome.where((e) => _extraIncomeOnDay(e, d)));

  double _dayExpense(DateTime d) =>
      sum(widget.shopping.where((e) => sameDay(e.date, d))) +
      sum(widget.extraExpense.where((e) => sameDay(e.date, d)));

  List<_CalendarItem> _dayItems(DateTime d) {
    return <_CalendarItem>[
      for (final e in widget.extraIncome.where((e) => _extraIncomeOnDay(e, d)))
        _CalendarItem(
          e,
          true,
          e.locked ? 'Dodatkowy wpływ • stały' : 'Dodatkowy wpływ',
        ),
      for (final e in widget.shopping.where((e) => sameDay(e.date, d)))
        _CalendarItem(e, false, 'Zakupy'),
      for (final e in widget.extraExpense.where((e) => sameDay(e.date, d)))
        _CalendarItem(e, false, 'Wydatek dodatkowy'),
    ];
  }

  String _capMonth(DateTime m) {
    final name = monthNames[m.month - 1];
    return '${name[0].toUpperCase()}${name.substring(1)} ${m.year}';
  }

  bool _inActivePeriod(DateTime d) {
    final s = widget.activePeriodStart;
    final e = widget.activePeriodEnd;
    if (s == null || e == null) return false;
    return !d.isBefore(s) && !d.isAfter(e);
  }

  @override
  Widget build(BuildContext context) {
    final firstOfMonth = DateTime(calMonth.year, calMonth.month, 1);
    final daysInMonth = DateTime(calMonth.year, calMonth.month + 1, 0).day;
    final leadingEmpty = firstOfMonth.weekday - 1;
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;

    double maxExp = 0;
    for (int d = 1; d <= daysInMonth; d++) {
      final exp = _dayExpense(DateTime(calMonth.year, calMonth.month, d));
      if (exp > maxExp) maxExp = exp;
    }

    final selInc = _dayIncome(selectedDay);
    final selExp = _dayExpense(selectedDay);
    final selNet = selInc - selExp;
    final selItems = _dayItems(selectedDay);
    final weekdayName = fullShortWeekdays[selectedDay.weekday - 1];

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: const BoxDecoration(
        color: Color(0xFFF3F6FB),
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            decoration: const BoxDecoration(
              color: Color(0xFF101C3A),
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      icon:
                          const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Kalendarz',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (widget.billingStartDay > 1 &&
                              widget.activePeriodStart != null &&
                              widget.activePeriodEnd != null)
                            Text(
                              'Okres: ${two(widget.activePeriodStart!.day)}.${two(widget.activePeriodStart!.month)} – ${two(widget.activePeriodEnd!.day)}.${two(widget.activePeriodEnd!.month)}',
                              style: const TextStyle(
                                color: Color(0xFF5EEAD4),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF5EEAD4),
                        foregroundColor: const Color(0xFF10233D),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                      ),
                      onPressed: () => Navigator.pop(context, selectedDay),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: Text(
                          'Wybierz ${two(selectedDay.day)}.${two(selectedDay.month)}'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left_rounded,
                          color: Colors.white, size: 28),
                      onPressed: () => setState(() {
                        calMonth = DateTime(calMonth.year, calMonth.month - 1);
                      }),
                    ),
                    Text(
                      _capMonth(calMonth),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right_rounded,
                          color: Colors.white, size: 28),
                      onPressed: () => setState(() {
                        calMonth = DateTime(calMonth.year, calMonth.month + 1);
                      }),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
            child: Column(
              children: [
                Row(
                  children: [
                    for (final w in shortWeekdays)
                      Expanded(
                        child: Text(
                          w,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: muted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                const Divider(height: 1),
                const SizedBox(height: 6),
                for (int row = 0; row < totalCells ~/ 7; row++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        for (int col = 0; col < 7; col++)
                          Expanded(
                            child: _buildDayCell(
                              cellDate: DateTime(
                                calMonth.year,
                                calMonth.month,
                                row * 7 + col - leadingEmpty + 1,
                              ),
                              inCurrentMonth:
                                  (row * 7 + col - leadingEmpty + 1) >= 1 &&
                                      (row * 7 + col - leadingEmpty + 1) <=
                                          daysInMonth,
                              maxExp: maxExp,
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFE8EDF5)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Text(
                            '$weekdayName ${fmtSlashDate(selectedDay)}',
                            style: const TextStyle(
                              color: ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            selNet == 0
                                ? fmt(0)
                                : (selNet > 0
                                    ? '+${fmt(selNet)}'
                                    : '-${fmt(selNet.abs())}'),
                            style: TextStyle(
                              color: selNet > 0
                                  ? incomeGreen
                                  : (selNet < 0 ? expenseRed : ink),
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: incomeGreen,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text('Dochody',
                              style: TextStyle(color: ink, fontSize: 13)),
                          const Spacer(),
                          Text(fmt(selInc),
                              style: const TextStyle(
                                  color: ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: const BoxDecoration(
                              color: expenseRed,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text('Wydatki',
                              style: TextStyle(color: ink, fontSize: 13)),
                          const Spacer(),
                          Text(
                            selExp > 0 ? '-${fmt(selExp)}' : fmt(0),
                            style: const TextStyle(
                                color: ink,
                                fontSize: 13,
                                fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                if (selItems.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE8EDF5)),
                    ),
                    child: const Text(
                      'Brak transakcji w tym dniu.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                  )
                else
                  for (final item in selItems)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFE8EDF5)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: item.isIncome
                                  ? incomeGreen.withValues(alpha: 0.13)
                                  : item.entry.category.color
                                      .withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              item.isIncome
                                  ? Icons.south_west_rounded
                                  : item.entry.category.icon,
                              color: item.isIncome
                                  ? incomeGreen
                                  : item.entry.category.color,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.entry.name,
                                  style: const TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    if (item.isIncome)
                                      item.sourceLabel
                                    else
                                      '${item.entry.category.label} • ${item.sourceLabel}',
                                    if (item.entry.addedBy != null)
                                      item.entry.addedBy!,
                                  ].join(' • '),
                                  style: const TextStyle(
                                      color: muted, fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            item.isIncome
                                ? '+${fmt(item.entry.amount)}'
                                : '-${fmt(item.entry.amount)}',
                            style: TextStyle(
                              color: item.isIncome ? incomeGreen : expenseRed,
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayCell({
    required DateTime cellDate,
    required bool inCurrentMonth,
    required double maxExp,
  }) {
    if (!inCurrentMonth) {
      return SizedBox(
        height: 48,
        child: Center(
          child: Text(
            '${cellDate.day}',
            style: const TextStyle(
              color: Color(0xFFCBD5E1),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    final inc = _dayIncome(cellDate);
    final exp = _dayExpense(cellDate);
    final net = inc - exp;
    final hasAny = inc > 0 || exp > 0;
    final isSelected = sameDay(cellDate, selectedDay);
    final isToday = sameDay(cellDate, DateTime.now());
    final inCycle = widget.billingStartDay > 1 && _inActivePeriod(cellDate);

    Color bg = Colors.transparent;
    if (isSelected) {
      bg = const Color(0xFFD9F7F2);
    } else if (widget.heatmap && exp > 0 && maxExp > 0) {
      final ratio = (exp / maxExp).clamp(0.0, 1.0);
      bg = expenseRed.withValues(alpha: 0.05 + ratio * 0.17);
    } else if (inCycle) {
      bg = teal.withValues(alpha: 0.045);
    }

    String amountText = '';
    Color amountColor = muted;
    if (hasAny) {
      if (inc > 0 && exp == 0) {
        amountText = fmtCompact(inc);
        amountColor = incomeGreen;
      } else if (exp > 0 && inc == 0) {
        amountText = fmtCompact(-exp);
        amountColor = expenseRed;
      } else {
        amountText = fmtCompact(net);
        amountColor = net >= 0 ? incomeGreen : expenseRed;
      }
    }

    return GestureDetector(
      onTap: () => setState(() => selectedDay = cellDate),
      child: Container(
        height: 48,
        margin: const EdgeInsets.symmetric(horizontal: 1.5),
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: isSelected
              ? Border.all(color: teal, width: 1.6)
              : (isToday
                  ? Border.all(color: const Color(0xFF94A3B8), width: 1)
                  : null),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            SizedBox(
              height: 6,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (inc > 0)
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.only(right: 2),
                      decoration: const BoxDecoration(
                        color: incomeGreen,
                        shape: BoxShape.circle,
                      ),
                    ),
                  if (exp > 0)
                    Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: expenseRed,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              '${cellDate.day}',
              style: TextStyle(
                color: ink,
                fontSize: 13,
                fontWeight:
                    isSelected || isToday ? FontWeight.w900 : FontWeight.w600,
              ),
            ),
            SizedBox(
              height: 12,
              child: hasAny
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        amountText,
                        style: TextStyle(
                          color: amountColor,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsPage extends StatefulWidget {
  const _SettingsPage({
    required this.calendarHeatmap,
    required this.onHeatmapChanged,
    required this.billingStartDay,
    required this.onBillingStartDayChanged,
    required this.notifyFamilyExpenses,
    required this.onNotifyFamilyChanged,
    required this.notifyFixedDue,
    required this.onNotifyFixedChanged,
    required this.defaultFixedDueDay,
    required this.onDefaultFixedDueDayChanged,
    required this.fixedReminderHour,
    required this.fixedReminderMinute,
    required this.onFixedReminderTimeChanged,
    required this.onTestNotification,
    required this.syncTick,
    required this.getUser,
    required this.getHouseholdId,
    required this.getMemberNames,
    required this.getMemberUids,
    required this.getJoinRequests,
    required this.getPendingJoinCode,
    required this.getSyncBusy,
    required this.getSyncError,
    required this.onSignIn,
    required this.onSignOut,
    required this.onRequestJoinHousehold,
    required this.onApproveJoinRequest,
    required this.onRejectJoinRequest,
    required this.onCancelPendingJoin,
    required this.onLeaveHousehold,
    required this.onDeleteAccount,
  });

  final bool calendarHeatmap;
  final ValueChanged<bool> onHeatmapChanged;
  final int billingStartDay;
  final ValueChanged<int> onBillingStartDayChanged;
  final bool notifyFamilyExpenses;
  final ValueChanged<bool> onNotifyFamilyChanged;
  final bool notifyFixedDue;
  final ValueChanged<bool> onNotifyFixedChanged;
  final int? defaultFixedDueDay;
  final ValueChanged<int?> onDefaultFixedDueDayChanged;
  final int fixedReminderHour;
  final int fixedReminderMinute;
  final ValueChanged<TimeOfDay> onFixedReminderTimeChanged;
  final Future<void> Function() onTestNotification;
  final ValueNotifier<int> syncTick;
  final User? Function() getUser;
  final String? Function() getHouseholdId;
  final List<String> Function() getMemberNames;
  final List<String> Function() getMemberUids;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> Function()
      getJoinRequests;
  final String? Function() getPendingJoinCode;
  final bool Function() getSyncBusy;
  final String? Function() getSyncError;
  final Future<void> Function() onSignIn;
  final Future<void> Function() onSignOut;
  final Future<String?> Function(String code) onRequestJoinHousehold;
  final Future<void> Function(QueryDocumentSnapshot<Map<String, dynamic>> req)
      onApproveJoinRequest;
  final Future<void> Function(QueryDocumentSnapshot<Map<String, dynamic>> req)
      onRejectJoinRequest;
  final Future<void> Function() onCancelPendingJoin;
  final Future<void> Function(bool keepData) onLeaveHousehold;
  final Future<void> Function({required bool clearLocal}) onDeleteAccount;

  @override
  State<_SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<_SettingsPage> {
  late bool heatmap;
  late int billingDay;
  late bool notifyFamily;
  late bool notifyFixed;
  int? defDueDay;
  late TimeOfDay reminderTime;
  final codeController = TextEditingController();

  static const Color ink = Color(0xFF14213D);
  static const Color muted = Color(0xFF71809A);
  static const Color teal = Color(0xFF14B8A6);

  @override
  void initState() {
    super.initState();
    heatmap = widget.calendarHeatmap;
    billingDay = widget.billingStartDay;
    notifyFamily = widget.notifyFamilyExpenses;
    notifyFixed = widget.notifyFixedDue;
    defDueDay = widget.defaultFixedDueDay;
    reminderTime = TimeOfDay(
        hour: widget.fixedReminderHour, minute: widget.fixedReminderMinute);
  }

  @override
  void dispose() {
    codeController.dispose();
    super.dispose();
  }

  String _previewPeriod(int startDay) {
    final now = DateTime.now();
    if (startDay == 1) {
      return 'Miesiąc kalendarzowy (${monthNames[now.month - 1]} ${now.year})';
    }
    int clamp(int y, int m, int d) => d.clamp(1, DateTime(y, m + 1, 0).day);
    final curStart =
        DateTime(now.year, now.month, clamp(now.year, now.month, startDay));
    final p = !dateOnly(now).isBefore(curStart)
        ? DateTime(now.year, now.month)
        : DateTime(now.year, now.month - 1);
    final s = DateTime(p.year, p.month, clamp(p.year, p.month, startDay));
    final ny = p.month == 12 ? p.year + 1 : p.year;
    final nm = p.month == 12 ? 1 : p.month + 1;
    final ns = DateTime(ny, nm, clamp(ny, nm, startDay));
    final e = DateTime(ns.year, ns.month, ns.day - 1);
    return 'Aktualny okres: ${two(s.day)}.${two(s.month)} – ${two(e.day)}.${two(e.month)}.${e.year}';
  }

  Future<int?> _pickDayOfMonth({
    required String title,
    required int? initial,
    bool allowClear = false,
  }) {
    final c = TextEditingController(text: initial?.toString() ?? '');
    String? err;
    return showDialog<int?>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: c,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelText: 'Dzień miesiąca (1–31)',
                  errorText: err,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final d in [1, 5, 10, 15, 20, 25])
                    ActionChip(
                      label: Text('$d.'),
                      onPressed: () => setD(() {
                        c.text = '$d';
                        err = null;
                      }),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            if (allowClear)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 0),
                child: const Text('Wyłącz domyślny'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () {
                final v = int.tryParse(c.text.trim());
                if (v == null || v < 1 || v > 31) {
                  setD(() => err = 'Wpisz liczbę od 1 do 31');
                  return;
                }
                Navigator.pop(ctx, v);
              },
              child: const Text('Zapisz'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleJoin() async {
    final code = codeController.text.trim();
    if (code.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Wysłać prośbę do ${code.toUpperCase()}?'),
        content: const Text(
          'Druga osoba otrzyma prośbę o akceptację. Dopiero po jej zatwierdzeniu połączysz się ze wspólnym budżetem.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Wyślij prośbę'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    final err = await widget.onRequestJoinHousehold(code);
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    } else {
      codeController.clear();
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wysłano prośbę! Czekaj na akceptację drugiej osoby.'),
        ),
      );
    }
  }

  Future<void> _handleLeaveHousehold(String hid) async {
    final choice = await showDialog<bool?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Opuścić budżet $hid?'),
        content: const Text(
          'Zostaniesz odłączony od obecnej grupy i dostaniesz własny kod budżetu.\n\nCzy chcesz przenieść obecne wpisy do swojego nowego budżetu, czy zacząć od zera?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('Anuluj'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Zacznij od zera'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Zachowaj wpisy'),
          ),
        ],
      ),
    );

    if (choice == null || !mounted) return;
    await widget.onLeaveHousehold(choice);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Utworzono nowy, prywatny budżet.')),
    );
  }

  Future<void> _handleDeleteAccount() async {
    bool clearLocal = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Usunąć konto na stałe?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Spowoduje to trwałe usunięcie Twojego konta logowania, profilu, powiadomień oraz prywatnego budżetu z chmury. Tej operacji nie można cofnąć.',
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: clearLocal,
                activeColor: const Color(0xFFDC2626),
                title: const Text(
                  'Usuń też lokalne wpisy z tego telefonu',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                onChanged: (v) => setD(() => clearLocal = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Usuń konto'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    try {
      await widget.onDeleteAccount(clearLocal: clearLocal);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Konto zostało trwale usunięte.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nie udało się usunąć konta. Spróbuj ponownie.'),
        ),
      );
    }
  }

  void _showPrivacyDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Polityka prywatności'),
        content: const SingleChildScrollView(
          child: Text(
            'Aplikacja Planer wydatków przechowuje dane lokalnie na urządzeniu. '
            'Po dobrowolnym zalogowaniu przez Google adres e-mail, nazwa profilu oraz wpisy budżetu '
            'są synchronizowane w Google Firebase wyłącznie na potrzeby współdzielenia budżetu z domownikami.\n\n'
            'Powiadomienia służą tylko do przypomnień o rachunkach i wpisach rodziny. '
            'Dane nie są sprzedawane ani udostępniane podmiotom trzecim.\n\n'
            'Konto i dane w chmurze możesz usunąć w każdej chwili przyciskiem „Usuń konto” w Ustawieniach.\n\n'
            'Kontakt: Lukiwolow@gmail.com',
            style: TextStyle(fontSize: 13, height: 1.45),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Zamknij'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ustawienia'),
      ),
      body: ValueListenableBuilder<int>(
        valueListenable: widget.syncTick,
        builder: (context, _, __) {
          final user = widget.getUser();
          final hid = widget.getHouseholdId();
          final members = widget.getMemberNames();
          final memberUids = widget.getMemberUids();
          final joinRequests = widget.getJoinRequests();
          final pendingJoinCode = widget.getPendingJoinCode();
          final busy = widget.getSyncBusy();
          final err = widget.getSyncError();

          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              24 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'OKRES ROZLICZENIOWY',
                  style: TextStyle(
                    color: muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE8EDF5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFFEAFBF8),
                            borderRadius: BorderRadius.circular(13),
                          ),
                          child:
                              const Icon(Icons.date_range_rounded, color: teal),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                billingDay == 1
                                    ? 'Start okresu: 1. dzień miesiąca'
                                    : 'Start okresu: $billingDay. dzień miesiąca',
                                style: const TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _previewPeriod(billingDay),
                                style:
                                    const TextStyle(color: muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final d in [1, 5, 10, 15, 20, 25])
                          ChoiceChip(
                            label: Text(d == 1 ? '1. (kalendarzowy)' : '$d.'),
                            selected: billingDay == d,
                            showCheckmark: false,
                            selectedColor: const Color(0xFFD9F7F2),
                            backgroundColor: const Color(0xFFF5F7FB),
                            labelStyle: TextStyle(
                              color: billingDay == d
                                  ? const Color(0xFF0F9488)
                                  : ink,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                            side: BorderSide(
                              color: billingDay == d
                                  ? teal
                                  : const Color(0xFFE7ECF4),
                            ),
                            onSelected: (_) {
                              setState(() => billingDay = d);
                              widget.onBillingStartDayChanged(d);
                            },
                          ),
                        ActionChip(
                          avatar: const Icon(Icons.edit_rounded,
                              size: 15, color: teal),
                          label: Text(
                            [1, 5, 10, 15, 20, 25].contains(billingDay)
                                ? 'Inny dzień'
                                : 'Inny ($billingDay.)',
                            style: const TextStyle(
                                color: ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w700),
                          ),
                          backgroundColor: const Color(0xFFF5F7FB),
                          side: const BorderSide(color: Color(0xFFE7ECF4)),
                          onPressed: () async {
                            final picked = await _pickDayOfMonth(
                              title: 'Początek okresu rozliczeniowego',
                              initial: billingDay,
                            );
                            if (picked != null && picked >= 1 && picked <= 31) {
                              setState(() => billingDay = picked);
                              widget.onBillingStartDayChanged(picked);
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'POWIADOMIENIA',
                  style: TextStyle(
                    color: muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE8EDF5)),
                ),
                child: Column(
                  children: [
                    SwitchListTile(
                      title: const Text(
                        'Wydatki dodane przez rodzinę',
                        style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 14),
                      ),
                      subtitle: const Text(
                        'Powiadomienie, gdy inny domownik doda wydatek',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      activeThumbColor: teal,
                      value: notifyFamily,
                      onChanged: (v) {
                        setState(() => notifyFamily = v);
                        widget.onNotifyFamilyChanged(v);
                      },
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: const Text(
                        'Nieopłacone wydatki stałe',
                        style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 14),
                      ),
                      subtitle: const Text(
                        'Przypomnienie, gdy wydatek stały nie jest opłacony do dnia terminu',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      activeThumbColor: teal,
                      value: notifyFixed,
                      onChanged: (v) {
                        setState(() => notifyFixed = v);
                        widget.onNotifyFixedChanged(v);
                      },
                    ),
                    if (notifyFixed) ...[
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.event_rounded, color: teal),
                        title: const Text(
                          'Domyślny termin (dzień X)',
                          style: TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 13),
                        ),
                        subtitle: Text(
                          defDueDay == null
                              ? 'Tylko wydatki z indywidualnie ustawionym terminem'
                              : 'Dla wydatków bez własnego terminu: do $defDueDay. dnia',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                        trailing: Text(
                          defDueDay == null ? 'Brak' : '$defDueDay.',
                          style: const TextStyle(
                              color: teal, fontWeight: FontWeight.w900),
                        ),
                        onTap: () async {
                          final res = await _pickDayOfMonth(
                            title: 'Domyślny termin płatności',
                            initial: defDueDay ?? 10,
                            allowClear: true,
                          );
                          if (res == null) return;
                          final next = res == 0 ? null : res;
                          setState(() => defDueDay = next);
                          widget.onDefaultFixedDueDayChanged(next);
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading:
                            const Icon(Icons.access_time_rounded, color: teal),
                        title: const Text(
                          'Godzina przypomnienia',
                          style: TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 13),
                        ),
                        trailing: Text(
                          '${two(reminderTime.hour)}:${two(reminderTime.minute)}',
                          style: const TextStyle(
                              color: teal,
                              fontWeight: FontWeight.w900,
                              fontSize: 14),
                        ),
                        onTap: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: reminderTime,
                          );
                          if (picked != null) {
                            setState(() => reminderTime = picked);
                            widget.onFixedReminderTimeChanged(picked);
                          }
                        },
                      ),
                    ],
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.notifications_active_rounded,
                          color: teal),
                      title: const Text(
                        'Wyślij testowe powiadomienie',
                        style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w700,
                            fontSize: 13),
                      ),
                      subtitle: const Text(
                        'Sprawdź uprawnienia i wygląd alertu na telefonie',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                      onTap: widget.onTestNotification,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'WSPÓLNY BUDŻET DOMOWY',
                  style: TextStyle(
                    color: muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              if (user != null && joinRequests.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFFCD34D)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.person_add_alt_1_rounded,
                              color: Color(0xFFD97706), size: 20),
                          SizedBox(width: 8),
                          Text(
                            'PROŚBY O DOŁĄCZENIE',
                            style: TextStyle(
                              color: Color(0xFFB45309),
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (final req in joinRequests) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (req.data()['label'] as String?) ??
                                    'Nowy użytkownik',
                                style: const TextStyle(
                                  color: ink,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              const Text(
                                'Chce uzyskać dostęp do Twojego budżetu.',
                                style: TextStyle(color: muted, fontSize: 11),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: const Color(0xFFDC2626),
                                      side: const BorderSide(
                                          color: Color(0xFFFECACA)),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 8),
                                    ),
                                    onPressed: () =>
                                        widget.onRejectJoinRequest(req),
                                    child: const Text('Odrzuć'),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 8),
                                    ),
                                    onPressed: () =>
                                        widget.onApproveJoinRequest(req),
                                    child: const Text('Akceptuj'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE8EDF5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: user != null
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFEAFBF8),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            user != null
                                ? Icons.cloud_done_rounded
                                : Icons.cloud_sync_rounded,
                            color:
                                user != null ? const Color(0xFF16A34A) : teal,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user == null
                                    ? 'Konto Google i synchronizacja'
                                    : (user.displayName ?? 'Zalogowano'),
                                style: const TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                user == null
                                    ? 'Tryb lokalny – dane tylko na tym telefonie'
                                    : (user.email ?? 'Synchronizacja aktywna'),
                                style:
                                    const TextStyle(color: muted, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (err != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          err,
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    if (user == null)
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          icon: busy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.login_rounded),
                          label: Text(
                            busy ? 'Logowanie...' : 'Zaloguj przez Google',
                          ),
                          onPressed: busy ? null : widget.onSignIn,
                        ),
                      )
                    else ...[
                      if (hid != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF3F6FB),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'KOD TWOJEGO BUDŻETU',
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      hid,
                                      style: const TextStyle(
                                        color: ink,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 0.8,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon:
                                    const Icon(Icons.copy_rounded, color: teal),
                                tooltip: 'Kopiuj kod',
                                onPressed: () async {
                                  await Clipboard.setData(
                                      ClipboardData(text: hid));
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                          'Skopiowano kod $hid — wyślij go drugiej osobie!'),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                        if (members.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          const Text(
                            'Osoby w tym budżecie:',
                            style: TextStyle(
                              color: muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (final m in members)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  const Icon(Icons.person_rounded,
                                      size: 15, color: teal),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      m,
                                      style: const TextStyle(
                                          color: ink,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                        const Divider(height: 24),
                      ],
                      if (pendingJoinCode != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFFDE68A)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.hourglass_top_rounded,
                                  color: Color(0xFFD97706), size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Wysłano prośbę do $pendingJoinCode. Oczekiwanie na akceptację…',
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: widget.onCancelPendingJoin,
                                child: const Text('Anuluj'),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ] else ...[
                        const Text(
                          'Dołącz do budżetu innej osoby',
                          style: TextStyle(
                            color: ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: codeController,
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: const InputDecoration(
                                  hintText: 'np. DOM-7K9M2',
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 12),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: busy ? null : _handleJoin,
                              child: const Text('Poproś'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (hid != null && memberUids.length > 1) ...[
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFDC2626),
                              side: const BorderSide(color: Color(0xFFFECACA)),
                            ),
                            icon: const Icon(Icons.group_remove_rounded),
                            label: const Text('Opuść wspólny budżet'),
                            onPressed:
                                busy ? null : () => _handleLeaveHousehold(hid),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Wyloguj z Google'),
                          onPressed: busy ? null : widget.onSignOut,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
                          ),
                          icon: const Icon(Icons.delete_forever_rounded),
                          label: const Text('Usuń konto i dane z chmury'),
                          onPressed: busy ? null : _handleDeleteAccount,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'KALENDARZ',
                  style: TextStyle(
                    color: muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE8EDF5)),
                ),
                child: SwitchListTile(
                  title: const Text(
                    'Podświetlanie dni wg wydatków',
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Im więcej wydasz danego dnia, tym wyraźniejszy czerwony odcień kafelka',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  activeThumbColor: teal,
                  value: heatmap,
                  onChanged: (v) {
                    setState(() => heatmap = v);
                    widget.onHeatmapChanged(v);
                  },
                ),
              ),
              const SizedBox(height: 20),
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'WBUDOWANE KATEGORIE',
                  style: TextStyle(
                    color: muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE8EDF5)),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in ExpenseCat.values)
                      Chip(
                        avatar: Icon(c.icon, size: 16, color: c.color),
                        label: Text(c.label,
                            style: const TextStyle(
                                color: ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w700)),
                        backgroundColor: c.color.withValues(alpha: 0.10),
                        side: BorderSide.none,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE8EDF5)),
                ),
                child: ListTile(
                  leading: const Icon(Icons.privacy_tip_rounded, color: teal),
                  title: const Text(
                    'Polityka prywatności',
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Zasady przetwarzania danych i usuwania konta',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  trailing:
                      const Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: _showPrivacyDialog,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
