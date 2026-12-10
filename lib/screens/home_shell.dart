import 'package:flutter/material.dart';
import '../l10n.dart';
import '../services/local_db.dart';
import '../services/notification_service.dart';
import '../services/sync_service.dart';
import '../services/update_service.dart';
import 'studio_screen.dart';
import 'pomodoro_schedule_screen.dart';
import 'friends_challenge_screen.dart';
import 'settings_developer_screen.dart';
import 'assistant_screen.dart';
import 'posts_screen.dart';
import 'developer_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startSync();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) UpdateService.check(context);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _startSync() async {
    final u = await LocalDB.instance.getCurrentUser();
    if (u == null) return;
    OnlineSyncService.start(u['unique_code'].toString(), u['name'].toString());
    // إشعارات حقيقية: إذن الإشعارات + الفحص الدوري في الخلفية + تذكير الجدول
    await NotificationService.init();
    await NotificationService.requestPermission();
    await NotificationService.rescheduleStudyReminders();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // عند الرجوع للتطبيق نسحب الرسائل الجديدة فوراً
    OnlineSyncService.appForeground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      OnlineSyncService.pollOnce();
      OnlineSyncService.restartStream();
    }
  }

  final _pages = const [
    StudioScreen(),
    AssistantHub(),
    PomodoroScheduleScreen(),
    FriendsChallengeScreen(),
    FriendsChallengeScreen(challenges: true),
    PostsScreen(),
    SettingsDeveloperScreen(),
    DeveloperScreen(),
  ];

  final _visited = <int>{0};

  static const _items = [
    [Icons.auto_stories_outlined, Icons.auto_stories, 'الاستوديو', 'Studio'],
    [Icons.smart_toy_outlined, Icons.smart_toy, 'المساعد', 'Assistant'],
    [Icons.timer_outlined, Icons.timer, 'التركيز', 'Focus'],
    [Icons.groups_outlined, Icons.groups, 'الأصدقاء', 'Friends'],
    [Icons.emoji_events_outlined, Icons.emoji_events, 'التحديات', 'Challenges'],
    [Icons.forum_outlined, Icons.forum, 'المنشورات', 'Posts'],
    [Icons.settings_outlined, Icons.settings, 'الإعدادات', 'Settings'],
    [Icons.verified_outlined, Icons.verified, 'المطور', 'Developer'],
  ];

  Widget _navBar(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1C1A2B) : Colors.white,
      elevation: 12,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            itemCount: _items.length,
            itemBuilder: (_, i) {
              final it = _items[i];
              final sel = i == _index;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  _index = i;
                  _visited.add(i);
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 80,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: sel ? cs.primary.withAlpha(30) : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(sel ? it[1] as IconData : it[0] as IconData,
                          color: sel ? cs.primary : Colors.grey, size: 24),
                      const SizedBox(height: 2),
                      Text(
                        tr(context, it[2] as String, it[3] as String),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                          color: sel ? cs.primary : Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack يحافظ على حالة كل تبويب، وكل تبويب يُبنى عند أول زيارة فقط (فتح أسرع)
      body: IndexedStack(
        index: _index,
        children: [
          for (var i = 0; i < _pages.length; i++) _visited.contains(i) ? _pages[i] : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: _navBar(context),
    );
  }
}
