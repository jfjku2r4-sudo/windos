import 'dart:convert';
import 'package:flutter/material.dart';
import '../chat_style.dart';
import '../l10n.dart';
import '../services/ai_service.dart';
import '../services/local_db.dart';
import '../services/session.dart';
import '../widgets.dart';

/// محادثة ذكية عن الملف الحالي (بذاكرة للمحادثة)
class AiChatScreen extends StatefulWidget {
  const AiChatScreen({super.key});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _ss = StudySession.I;
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  final ChatStyleController _style = ChatStyleController('ai_file');
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    _style.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send() async {
    final q = _ctrl.text.trim();
    if (q.isEmpty || _sending) return;
    final ar = isAr(context);
    final cfg = await StudySession.cfg();
    if (!mounted) return;
    if (cfg == null) {
      toast(context, tr(context, 'أدخل مفتاح API من صفحة الإعدادات أولاً', 'Add your API key in Settings first'));
      return;
    }
    _ctrl.clear();
    setState(() => _sending = true);
    final future = ContentEngine.chatReply(cfg, _ss.content, _ss.chat, q);
    setState(() {}); // يظهر سؤال المستخدم فورًا
    _toBottom();
    try {
      await future;
      await _persist(q);
    } catch (e) {
      if (mounted) {
        _ctrl.text = q;
        toast(context, ContentEngine.errText(e, ar));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
      _toBottom();
    }
  }

  /// يحفظ المحادثة في قاعدة البيانات (تُحدَّث نفس المحادثة بدل إنشاء نسخة جديدة)
  Future<void> _persist(String firstQuestion) async {
    final body = jsonEncode(_ss.chat);
    final id = _ss.chatOutputId;
    if (id == null) {
      final t = firstQuestion.length > 50 ? '${firstQuestion.substring(0, 50)}…' : firstQuestion;
      _ss.chatOutputId = await LocalDB.instance.saveOutput(
        tool: 'chat',
        title: t,
        body: body,
        contentId: _ss.contentId,
        contentTitle: _ss.contentTitle,
      );
    } else {
      await LocalDB.instance.updateOutput(id, body: body);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final msgs = _ss.chat;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'اسأل عن الملف', 'Ask about the file')),
        actions: [
          IconButton(tooltip: tr(context, 'الثيم والخلفية', 'Theme & background'), onPressed: () => _style.showPicker(context), icon: const Icon(Icons.palette_outlined)),
          IconButton(
            tooltip: tr(context, 'محادثة جديدة', 'New chat'),
            icon: const Icon(Icons.delete_sweep_rounded),
            onPressed: _sending
                ? null
                : () => setState(() {
                      _ss.chat = [];
                      _ss.chatOutputId = null;
                    }),
          ),
        ],
      ),
      body: ChatBackdrop(
        style: _style,
        child: Column(
        children: [
          Expanded(
            child: msgs.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        tr(context, 'اكتب سؤالك عن المحتوى وسأجيبك. يمكنك المتابعة بأسئلة أخرى في نفس المحادثة.',
                            'Ask anything about the content. You can keep asking follow-up questions.'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: msgs.length + (_sending ? 1 : 0),
                    itemBuilder: (_, i) {
                      if (i >= msgs.length) {
                        return const Padding(
                          padding: EdgeInsets.all(12),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
                          ),
                        );
                      }
                      final m = msgs[i];
                      final mine = m['role'] == 'user';
                      return ChatBubble(
                        style: _style,
                        mine: mine,
                        builder: (fg) => SelectableText(m['text'] ?? '', style: TextStyle(color: fg, height: 1.6)),
                      );
                    },
                  ),
          ),
          ChatInputBar(
            style: _style,
            controller: _ctrl,
            hint: tr(context, 'اكتب سؤالك...', 'Type your question...'),
            sending: _sending,
            onSend: _send,
          ),
        ],
        ),
      ),
    );
  }
}
