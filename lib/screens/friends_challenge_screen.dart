import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../chat_style.dart';
import '../l10n.dart';
import '../services/ai_service.dart';
import '../services/local_db.dart';
import '../services/session.dart';
import '../services/sync_service.dart';
import '../widgets.dart';
import 'quiz_screens.dart';

/// يعرض إما الأصدقاء (challenges=false) أو صفحة التحديات المستقلة (challenges=true)
class FriendsChallengeScreen extends StatefulWidget {
  final bool challenges;
  const FriendsChallengeScreen({super.key, this.challenges = false});

  @override
  State<FriendsChallengeScreen> createState() => _FriendsChallengeScreenState();
}

class _FriendsChallengeScreenState extends State<FriendsChallengeScreen> {
  Map<String, dynamic>? _me;
  List<Map<String, dynamic>> _friends = [];
  List<Map<String, dynamic>> _challenges = [];
  final _codeCtrl = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    OnlineSyncService.changes.addListener(_refresh);
    OnlineSyncService.refreshVerified();
    OnlineSyncService.refreshFriendAvatars().then((changed) {
      if (changed) _refresh();
    });
  }

  @override
  void dispose() {
    OnlineSyncService.changes.removeListener(_refresh);
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final u = await LocalDB.instance.getCurrentUser();
    final f = await LocalDB.instance.getFriends();
    final c = await LocalDB.instance.getChallenges();
    if (!mounted) return;
    setState(() {
      _me = u;
      _friends = f;
      _challenges = c;
    });
  }

  String get _myCode => (_me?['unique_code'] ?? '').toString();

  Future<void> _confirmDeleteFriend(Map<String, dynamic> f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'حذف الصديق؟', 'Remove friend?')),
        content: Text(tr(ctx, 'سيتم حذف المحادثة من هاتفك فقط.', 'The chat will be deleted from your phone only.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(ctx, 'إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(ctx, 'حذف', 'Delete'))),
        ],
      ),
    );
    if (ok == true) {
      await LocalDB.instance.deleteFriend(f['friend_code'].toString());
      await _refresh();
    }
  }

  Future<void> _addFriend() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (!OnlineSyncService.codePattern.hasMatch(code)) {
      toast(context, tr(context, 'الرقم غير صحيح. الصيغة: حرفان ثم شرطة ثم 6 أرقام (مثال: AB-492011)',
          'Invalid number. Format: two letters, a dash, 6 digits (e.g. AB-492011)'));
      return;
    }
    if (code == _myCode) {
      toast(context, tr(context, 'ده رقمك أنت 😄', 'That is your own number 😄'));
      return;
    }
    if (_friends.any((f) => f['friend_code'].toString() == code)) {
      toast(context, tr(context, 'هذا الصديق مضاف بالفعل', 'Already in your friends'));
      return;
    }
    var name = code;
    if (OnlineSyncService.isConfigured) {
      setState(() => _busy = true);
      try {
        final profile = await OnlineSyncService.lookupUserByCode(code);
        if (!mounted) return;
        if (profile == null) {
          toast(context, tr(context, 'هذا الرقم غير مسجل. تأكد منه مع صديقك.', 'This number is not registered. Check it with your friend.'));
          return;
        }
        final n = (profile['name'] ?? '').toString().trim();
        if (n.isNotEmpty) name = n;
      } catch (_) {
        if (mounted) toast(context, tr(context, 'تعذر الاتصال بالإنترنت، حاول مرة أخرى.', 'No connection, please try again.'));
        return;
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
    await LocalDB.instance.addFriend(code, name);
    _codeCtrl.clear();
    FocusScope.of(context).unfocus();
    await _refresh();
    OnlineSyncService.refreshFriendAvatars().then((c) {
      if (c) _refresh();
    });
    if (mounted) toast(context, tr(context, '✅ تمت إضافة $name', '✅ Added $name'));
  }

  /// يسأل عن عدد أسئلة التحدي
  Future<int?> _askCount({required int max, required int initial}) async {
    if (max <= 1) return 1;
    var n = initial.clamp(1, max).toDouble();
    return showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(tr(ctx, 'عدد أسئلة التحدي', 'Number of questions')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${n.round()}', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold)),
              Slider(
                value: n,
                min: 1,
                max: max.toDouble(),
                divisions: max - 1,
                label: '${n.round()}',
                onChanged: (v) => setD(() => n = v),
              ),
              Text(tr(ctx, 'من 1 إلى $max', 'From 1 to $max'), style: const TextStyle(color: Colors.grey)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(ctx, 'إلغاء', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, n.round()), child: Text(tr(ctx, 'متابعة', 'Continue'))),
          ],
        ),
      ),
    );
  }

  /// يختار أسئلة التحدي: آخر اختبار تم إنشاؤه، أو إنشاء أسئلة جديدة من المحتوى الحالي
  Future<List<Map<String, dynamic>>?> _pickChallengeQuestions() async {
    final ss = StudySession.I;
    final hasQuiz = ss.quizzes.isNotEmpty;
    final hasContent = ss.hasContent;
    if (!hasQuiz && !hasContent) {
      toast(context, tr(context, 'أنشئ اختبارًا أو استخرج محتوى من الاستوديو أولاً', 'Create a quiz or extract content in the Studio first'));
      return null;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              enabled: hasQuiz,
              leading: const Icon(Icons.history_edu_rounded),
              title: Text(tr(ctx, 'من آخر اختبار أنشأته', 'From the last quiz I created')),
              onTap: hasQuiz ? () => Navigator.pop(ctx, 'quiz') : null,
            ),
            ListTile(
              enabled: hasContent,
              leading: const Icon(Icons.auto_awesome_rounded),
              title: Text(tr(ctx, 'أسئلة جديدة من المحتوى الحالي', 'New questions from current content')),
              onTap: hasContent ? () => Navigator.pop(ctx, 'new') : null,
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return null;
    if (choice == 'quiz') {
      final all = ss.quizzes.values.expand((x) => x).toList();
      final maxN = all.length > 30 ? 30 : all.length;
      final n = await _askCount(max: maxN, initial: maxN < 5 ? maxN : 5);
      if (n == null) return null;
      final pool = List<Map<String, dynamic>>.from(all)..shuffle();
      return pool.take(n).toList();
    }
    final n = await _askCount(max: 30, initial: 5);
    if (n == null || !mounted) return null;
    final cfg = await StudySession.cfg();
    if (!mounted) return null;
    if (cfg == null) {
      toast(context, tr(context, 'أدخل مفتاح API من صفحة الإعدادات أولاً', 'Add your API key in Settings first'));
      return null;
    }
    return ContentEngine.genQuiz(cfg, ss.content, 'medium', n, ss.history);
  }

  Future<void> _createChallenge(String friendCode) async {
    final ar = isAr(context);
    setState(() => _busy = true);
    try {
      final qs = await _pickChallengeQuestions();
      if (qs == null || qs.isEmpty || !mounted) return;
      final challengeCode = 'CH-${1000 + Random().nextInt(9000)}';
      final payload = jsonEncode(qs);
      final title = ar ? 'تحدي مراجعة' : 'Review challenge';
      final body = ar
          ? '⚔️ أرسلت لك تحدياً في الاختبارات! كود التحدي: $challengeCode'
          : '⚔️ I sent you a quiz challenge! Challenge code: $challengeCode';
      try {
        await OnlineSyncService.pushMessage(
          toCode: friendCode,
          fromCode: _myCode,
          body: body,
          type: 'challenge',
          payload: payload,
          challengeCode: challengeCode,
          title: title,
        );
      } catch (_) {
        if (mounted) toast(context, tr(context, 'تعذر إرسال التحدي. تأكد من الإنترنت وحاول مرة أخرى.', 'Could not send the challenge. Check your connection.'));
        return;
      }
      await LocalDB.instance.saveChallenge(challengeCode, title, payload, 0, friendCode);
      await LocalDB.instance.sendMessage(
        friendCode: friendCode,
        senderCode: _myCode,
        body: body,
        msgType: 'challenge',
        challengePayload: payload,
      );
      await _refresh();
      if (mounted) toast(context, tr(context, 'تم إرسال التحدي ($challengeCode) إلى الصديق!', 'Challenge ($challengeCode) sent!'));
    } catch (e) {
      if (mounted) toast(context, ContentEngine.errText(e, ar));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _playChallenge(Map<String, dynamic> ch) async {
    final ar = isAr(context);
    final decoded = jsonDecode(ch['quiz_json'].toString()) as List;
    final qs = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final code = ch['challenge_code'].toString();
    final opponent = ch['opponent_code'].toString();
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => QuizPlayerScreen(
        questions: qs,
        title: ch['title'].toString(),
        maxHints: 1,
        onFinished: (score) async {
          await LocalDB.instance.updateChallenge(code, myScore: score, status: 'played');
          try {
            await OnlineSyncService.pushMessage(
              toCode: opponent,
              fromCode: _myCode,
              body: ar
                  ? '🏁 أنهيت التحدي $code بنتيجة $score/${qs.length}'
                  : '🏁 I finished challenge $code with $score/${qs.length}',
              type: 'challenge_result',
              payload: '$score',
              challengeCode: code,
            );
          } catch (_) {}
          await _refresh();
        },
      ),
    ));
    await _refresh();
  }

  Widget _challengesPage(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final done = _challenges.where((c) => c['status'] == 'done' || (c['opponent_score'] ?? 0) > 0).toList();
    var wins = 0, losses = 0;
    for (final c in done) {
      final a = (c['my_score'] ?? 0) as int, b = (c['opponent_score'] ?? 0) as int;
      if (a > b) wins++;
      if (a < b) losses++;
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'التحديات', 'Challenges'), style: const TextStyle(fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!OnlineSyncService.isConfigured) const _OfflineBanner(),
          GradientCard(
            colors: [const Color(0xFFEF4444), cs.primary],
            child: Row(
              children: [
                const Icon(Icons.emoji_events_rounded, color: Colors.white, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr(context, 'ساحة التحدي ⚔️', 'Challenge arena ⚔️'),
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(tr(context, 'فوز: $wins   •   خسارة: $losses   •   الإجمالي: ${_challenges.length}',
                              'Wins: $wins  •  Losses: $losses  •  Total: ${_challenges.length}'),
                          style: const TextStyle(color: Colors.white70)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(tr(context, '⚔️ تحدَّ صديقًا (اضغط على اسمه)', '⚔️ Challenge a friend (tap a name)'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          if (_friends.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr(context, 'أضف أصدقاء أولًا من تبويب الأصدقاء.', 'Add friends first from the Friends tab.'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
            ),
          if (_friends.isNotEmpty)
            SizedBox(
              height: 104,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final f in _friends)
                    InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: _busy ? null : () => _createChallenge(f['friend_code'].toString()),
                      child: Container(
                        width: 86,
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          children: [
                            UserAvatar(
                              name: f['friend_name'].toString(),
                              b64: (f['avatar'] ?? '').toString(),
                              verified: OnlineSyncService.isVerified(f['friend_code'].toString()),
                              radius: 26,
                            ),
                            const SizedBox(height: 6),
                            Text(f['friend_name'].toString(),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (_busy) const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator()),
          const SizedBox(height: 8),
          Text(tr(context, '🏆 سجل التحديات', '🏆 Challenges'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          for (final ch in _challenges)
            Card(
              child: ListTile(
                onLongPress: () => copyText(context, ch['challenge_code'].toString()),
                leading: const Icon(Icons.emoji_events, color: Colors.amber),
                title: Text('${ch['title']} (${ch['challenge_code']})'),
                subtitle: Text(
                    '${tr(context, 'ضد', 'vs')}: ${ch['opponent_code']}\n${tr(context, 'نتيجتك', 'You')}: ${ch['my_score']}  |  ${tr(context, 'نتيجته', 'Them')}: ${ch['status'] == 'done' || ch['opponent_score'] > 0 ? ch['opponent_score'] : '—'}'),
                isThreeLine: true,
                trailing: FilledButton(
                  onPressed: () => _playChallenge(ch),
                  child: Text(tr(context, 'ابدأ', 'Play')),
                ),
              ),
            ),
          if (_challenges.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(tr(context, 'لا توجد تحديات بعد. اختر صديقًا وابدأ!', 'No challenges yet. Pick a friend and start!'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.challenges) return _challengesPage(context);
    final myCode = _myCode.isEmpty ? '---' : _myCode;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'الأصدقاء', 'Friends'), style: const TextStyle(fontWeight: FontWeight.bold)), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!OnlineSyncService.isConfigured) const _OfflineBanner(),
          GradientCard(
            colors: [cs.secondary, cs.primary],
            child: Row(
              children: [
                const Icon(Icons.qr_code_2, color: Colors.white, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr(context, 'رقمك الفريد للتواصل مع الأصدقاء:', 'Your unique number for friends:'),
                          style: const TextStyle(color: Colors.white70)),
                      Text(
                        myCode,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: 1.5),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: myCode));
                    toast(context, tr(context, 'تم نسخ رقمك الخاص', 'Your number was copied'));
                  },
                  icon: const Icon(Icons.copy, color: Colors.white),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr(context, '➕ أضف صديقًا بكتابة رقمه فقط — سيظهر اسمه تلقائيًا', '➕ Add a friend by number only — their name appears automatically'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeCtrl,
                          textCapitalization: TextCapitalization.characters,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(hintText: 'AB-492011'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(onPressed: _addFriend, icon: const Icon(Icons.person_add)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(tr(context, '💬 قائمة الأصدقاء', '💬 Friends'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          if (_friends.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(tr(context, 'أضف صديقك برقمه وابدأ المحادثة والتحدي.', 'Add a friend by number to chat and challenge.'),
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
            ),
          for (final f in _friends)
            Card(
              child: ListTile(
                onLongPress: () => _confirmDeleteFriend(f),
                leading: UserAvatar(
                  name: f['friend_name'].toString(),
                  b64: (f['avatar'] ?? '').toString(),
                  verified: OnlineSyncService.isVerified(f['friend_code'].toString()),
                ),
                title: NameWithBadge(
                  name: f['friend_name'].toString(),
                  verified: OnlineSyncService.isVerified(f['friend_code'].toString()),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('${f['friend_code']}', textDirection: TextDirection.ltr),
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    IconButton(
                      tooltip: tr(context, 'محادثة', 'Chat'),
                      icon: const Icon(Icons.chat, color: Colors.teal),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FriendChatScreen(
                            friendCode: f['friend_code'].toString(),
                            friendName: f['friend_name'].toString(),
                            friendAvatar: (f['avatar'] ?? '').toString(),
                            myCode: _myCode,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_busy) const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator()),
        ],
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.withAlpha(70),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(tr(
        context,
        '⚠️ الاتصال الأونلاين غير مفعّل في هذه النسخة، فالرسائل لن تصل للأصدقاء. راجع README_AR.md لإعداد السيرفر.',
        '⚠️ Online mode is not enabled in this build, so messages will not reach friends. See README_AR.md to set up the server.',
      )),
    );
  }
}

class FriendChatScreen extends StatefulWidget {
  final String friendCode;
  final String friendName;
  final String friendAvatar;
  final String myCode;
  const FriendChatScreen({
    super.key,
    required this.friendCode,
    required this.friendName,
    this.friendAvatar = '',
    required this.myCode,
  });

  @override
  State<FriendChatScreen> createState() => _FriendChatScreenState();
}

class _FriendChatScreenState extends State<FriendChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _msgs = [];
  late final ChatStyleController _style = ChatStyleController(widget.friendCode);

  @override
  void initState() {
    super.initState();
    _load();
    OnlineSyncService.changes.addListener(_load);
  }

  void _messageMenu(Map<String, dynamic> m) {
    final text = m['body'].toString();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.copy_rounded),
              title: Text(tr(ctx, 'نسخ النص', 'Copy text')),
              onTap: () {
                Navigator.pop(ctx);
                copyText(context, text);
              },
            ),
            ListTile(
              leading: const Icon(Icons.select_all_rounded),
              title: Text(tr(ctx, 'تحديد جزء من النص', 'Select part of the text')),
              onTap: () {
                Navigator.pop(ctx);
                showDialog<void>(
                  context: context,
                  builder: (dctx) => AlertDialog(
                    content: SingleChildScrollView(child: SelectableText(text)),
                    actions: [
                      TextButton(
                        onPressed: () {
                          Navigator.pop(dctx);
                          copyText(context, text);
                        },
                        child: Text(tr(dctx, 'نسخ الكل', 'Copy all')),
                      ),
                      TextButton(onPressed: () => Navigator.pop(dctx), child: Text(tr(dctx, 'إغلاق', 'Close'))),
                    ],
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Colors.red),
              title: Text(tr(ctx, 'حذف من عندي', 'Delete for me'), style: const TextStyle(color: Colors.red)),
              onTap: () async {
                Navigator.pop(ctx);
                await LocalDB.instance.deleteMessage(m['id'] as int);
                await _load();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    OnlineSyncService.changes.removeListener(_load);
    _msgCtrl.dispose();
    _scroll.dispose();
    _style.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final m = await LocalDB.instance.getMessages(widget.friendCode);
    if (!mounted) return;
    setState(() => _msgs = m);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _send() async {
    final txt = _msgCtrl.text.trim();
    if (txt.isEmpty) return;
    // الرسالة تظهر فورًا، ثم تُرسل في الخلفية؛ لو فشلت تُحذف ويعود النص للخانة
    _msgCtrl.clear();
    final id = await LocalDB.instance.sendMessage(
      friendCode: widget.friendCode,
      senderCode: widget.myCode,
      body: txt,
    );
    await _load();
    try {
      await OnlineSyncService.pushMessage(
        toCode: widget.friendCode,
        fromCode: widget.myCode,
        body: txt,
      );
    } catch (_) {
      await LocalDB.instance.deleteMessage(id);
      if (mounted) {
        _msgCtrl.text = txt;
        toast(context, tr(context, 'تعذر إرسال الرسالة. تأكد من الإنترنت وحاول مرة أخرى.', 'Could not send. Check your connection and try again.'));
        await _load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final verified = OnlineSyncService.isVerified(widget.friendCode);
    final content = Column(
      children: [
        if (!OnlineSyncService.isConfigured)
          const Padding(padding: EdgeInsets.all(12), child: _OfflineBanner()),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(12),
            itemCount: _msgs.length,
            itemBuilder: (_, i) {
              final m = _msgs[i];
              final isMine = m['sender_code'] == widget.myCode;
              return ChatBubble(
                style: _style,
                mine: isMine,
                onLongPress: () => _messageMenu(m),
                builder: (fg) => Text(m['body'].toString(), style: TextStyle(color: fg, height: 1.45)),
              );
            },
          ),
        ),
        ChatInputBar(
          style: _style,
          controller: _msgCtrl,
          hint: tr(context, 'اكتب رسالتك...', 'Type a message...'),
          sending: false,
          onSend: _send,
        ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            UserAvatar(name: widget.friendName, b64: widget.friendAvatar, radius: 17, verified: verified),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  NameWithBadge(name: widget.friendName, verified: verified, style: const TextStyle(fontSize: 17)),
                  Text(widget.friendCode,
                      textDirection: TextDirection.ltr, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.normal)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: tr(context, 'الثيم والخلفية', 'Theme & background'),
            onPressed: () => _style.showPicker(context),
            icon: const Icon(Icons.palette_outlined),
          ),
        ],
      ),
      body: ChatBackdrop(style: _style, child: content),
    );
  }
}
