import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n.dart';

/// ثيم محادثة: خلفية متدرجة + ألوان الفقاعات
class ChatTheme {
  final String id;
  final String ar;
  final String en;
  final List<Color>? bg;
  final Color? mine;
  final Color? theirs;
  final Color? mineText;
  final Color? theirsText;
  final bool dark;
  const ChatTheme(this.id, this.ar, this.en, this.bg, this.mine, this.theirs, this.mineText, this.theirsText,
      {this.dark = false});
}

const List<ChatTheme> kChatThemes = [
  ChatTheme('default', 'الافتراضي', 'Default', null, null, null, null, null),
  ChatTheme('ocean', '🌊 محيط', '🌊 Ocean', [Color(0xFFE0F2FE), Color(0xFFBAE6FD)], Color(0xFF0EA5E9),
      Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFF0F172A)),
  ChatTheme('sunset', '🌅 غروب', '🌅 Sunset', [Color(0xFFFFEDD5), Color(0xFFFECACA)], Color(0xFFF97316),
      Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFF1F2937)),
  ChatTheme('forest', '🌿 غابة', '🌿 Forest', [Color(0xFFDCFCE7), Color(0xFFBBF7D0)], Color(0xFF16A34A),
      Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFF14532D)),
  ChatTheme('rose', '🌸 وردي', '🌸 Rose', [Color(0xFFFCE7F3), Color(0xFFFBCFE8)], Color(0xFFDB2777),
      Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFF500724)),
  ChatTheme('night', '🌙 ليلي', '🌙 Night', [Color(0xFF0F172A), Color(0xFF1E1B4B)], Color(0xFF6366F1),
      Color(0xFF334155), Color(0xFFFFFFFF), Color(0xFFF8FAFC), dark: true),
  ChatTheme('lavender', '💜 لافندر', '💜 Lavender', [Color(0xFFEDE9FE), Color(0xFFDDD6FE)], Color(0xFF7C3AED),
      Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFF2E1065)),
  ChatTheme('mint', '🍃 نعناع', '🍃 Mint', [Color(0xFFCCFBF1), Color(0xFFA7F3D0)], Color(0xFF0D9488),
      Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFF134E4A)),
  ChatTheme('sand', '🏜️ رمال', '🏜️ Sand', [Color(0xFFFEF3C7), Color(0xFFFDE68A)], Color(0xFFB45309),
      Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFF451A03)),
  ChatTheme('galaxy', '🌌 مجرة', '🌌 Galaxy', [Color(0xFF1E1B4B), Color(0xFF4C1D95), Color(0xFF0F172A)], Color(0xFFA855F7),
      Color(0xFF312E81), Color(0xFFFFFFFF), Color(0xFFEEF2FF), dark: true),
  ChatTheme('neon', '⚡ نيون', '⚡ Neon', [Color(0xFF020617), Color(0xFF052E16)], Color(0xFF22C55E),
      Color(0xFF1E293B), Color(0xFF052E16), Color(0xFFD1FAE5), dark: true),
  ChatTheme('coffee', '☕ قهوة', '☕ Coffee', [Color(0xFF3F2A1D), Color(0xFF2B1B12)], Color(0xFFD97706),
      Color(0xFF57402F), Color(0xFFFFFFFF), Color(0xFFFEF3C7), dark: true),
  ChatTheme('cherry', '🍒 كرزي', '🍒 Cherry', [Color(0xFFFFE4E6), Color(0xFFFECDD3)], Color(0xFFE11D48),
      Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFF4C0519)),
  ChatTheme('sky', '☁️ سماء', '☁️ Sky', [Color(0xFFF0F9FF), Color(0xFFE0F2FE), Color(0xFFDBEAFE)], Color(0xFF2563EB),
      Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0xFF0F172A)),
  ChatTheme('graphite', '🖤 فحمي', '🖤 Graphite', [Color(0xFF18181B), Color(0xFF27272A)], Color(0xFF71717A),
      Color(0xFF3F3F46), Color(0xFFFFFFFF), Color(0xFFF4F4F5), dark: true),
];

/// يحفظ ويقرأ ثيم المحادثة وصورة الخلفية لكل محادثة (بمفتاح مثل رقم الصديق أو "ai")
class ChatStyleController extends ChangeNotifier {
  final String key;
  String themeId = 'default';
  String? bgPath;

  ChatStyleController(this.key) {
    _load();
  }

  ChatTheme get theme => kChatThemes.firstWhere((t) => t.id == themeId, orElse: () => kChatThemes.first);
  bool get hasStyle => theme.bg != null || bgPath != null;
  bool get dark => theme.dark && bgPath == null || (bgPath != null && theme.dark);

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      themeId = p.getString('chat_theme_$key') ?? 'default';
      final path = p.getString('chat_bg_$key');
      bgPath = (path != null && File(path).existsSync()) ? path : null;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setTheme(String id) async {
    themeId = id;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('chat_theme_$key', id);
    } catch (_) {}
  }

  Future<bool> pickBackground() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 82);
      if (x == null) return false;
      final dir = await getApplicationDocumentsDirectory();
      final dest = '${dir.path}/chat_bg_${key.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await File(x.path).copy(dest);
      final old = bgPath;
      bgPath = dest;
      notifyListeners();
      final p = await SharedPreferences.getInstance();
      await p.setString('chat_bg_$key', dest);
      if (old != null) {
        try {
          await File(old).delete();
        } catch (_) {}
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> clearBackground() async {
    final old = bgPath;
    bgPath = null;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove('chat_bg_$key');
      if (old != null) await File(old).delete();
    } catch (_) {}
  }

  /// لوحة اختيار الثيم والخلفية
  void showPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: this,
        builder: (ctx, _) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(ctx, '🎨 ثيم المحادثة', '🎨 Chat theme'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in kChatThemes)
                      ChoiceChip(
                        avatar: CircleAvatar(
                          radius: 9,
                          backgroundColor: t.mine ?? Theme.of(ctx).colorScheme.primary,
                        ),
                        label: Text(isAr(ctx) ? t.ar : t.en),
                        selected: themeId == t.id,
                        onSelected: (_) => setTheme(t.id),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(tr(ctx, '🖼️ صورة الخلفية', '🖼️ Background image'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: pickBackground,
                        icon: const Icon(Icons.add_photo_alternate_rounded),
                        label: Text(bgPath == null
                            ? tr(ctx, 'اختر صورة من المعرض', 'Pick from gallery')
                            : tr(ctx, 'تغيير الصورة', 'Change image')),
                      ),
                    ),
                    if (bgPath != null) ...[
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: tr(ctx, 'إزالة الصورة', 'Remove image'),
                        onPressed: clearBackground,
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// خلفية المحادثة (صورة أو تدرّج لوني) حول المحتوى
class ChatBackdrop extends StatelessWidget {
  final ChatStyleController style;
  final Widget child;
  const ChatBackdrop({super.key, required this.style, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: style,
      builder: (context, _) {
        final t = style.theme;
        if (style.bgPath != null) {
          return Stack(
            fit: StackFit.expand,
            children: [
              Image.file(File(style.bgPath!), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
              Container(color: Colors.black.withAlpha(60)),
              DefaultTextStyle.merge(style: const TextStyle(color: Colors.white), child: child),
            ],
          );
        }
        if (t.bg == null) return child;
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: t.bg!, begin: Alignment.topCenter, end: Alignment.bottomCenter),
          ),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: t.dark ? Colors.white : const Color(0xFF111827)),
            child: child,
          ),
        );
      },
    );
  }
}

/// فقاعة رسالة بألوان الثيم
class ChatBubble extends StatelessWidget {
  final ChatStyleController style;
  final bool mine;
  final Widget Function(Color? textColor) builder;
  final VoidCallback? onLongPress;
  const ChatBubble({super.key, required this.style, required this.mine, required this.builder, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = style.theme;
    final withImage = style.bgPath != null;
    var bubble = mine ? (t.mine ?? cs.primaryContainer) : (t.theirs ?? cs.surfaceContainerHighest);
    Color? fg = mine ? t.mineText : t.theirsText;
    if (withImage) {
      bubble = bubble.withAlpha(235);
    }
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bubble,
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(18),
              topEnd: const Radius.circular(18),
              bottomStart: Radius.circular(mine ? 18 : 4),
              bottomEnd: Radius.circular(mine ? 4 : 18),
            ),
          ),
          child: builder(fg),
        ),
      ),
    );
  }
}

/// شريط إدخال الرسالة المتناسق مع الثيم
class ChatInputBar extends StatelessWidget {
  final ChatStyleController style;
  final TextEditingController controller;
  final String hint;
  final bool sending;
  final VoidCallback onSend;
  const ChatInputBar({
    super.key,
    required this.style,
    required this.controller,
    required this.hint,
    required this.sending,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: style,
      builder: (context, _) {
        final styled = style.hasStyle;
        final darkField = styled && (style.theme.dark || style.bgPath != null);
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSend(),
                    style: darkField ? const TextStyle(color: Colors.white) : null,
                    decoration: InputDecoration(
                      hintText: hint,
                      hintStyle: darkField ? const TextStyle(color: Colors.white60) : null,
                      filled: styled,
                      fillColor: darkField ? Colors.black.withAlpha(110) : Colors.white.withAlpha(230),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none),
                      enabledBorder: styled
                          ? OutlineInputBorder(borderRadius: BorderRadius.circular(26), borderSide: BorderSide.none)
                          : OutlineInputBorder(borderRadius: BorderRadius.circular(26)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: style.theme.mine ?? cs.primary,
                    foregroundColor: style.theme.id == 'neon' ? Colors.black : Colors.white,
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: sending ? null : onSend,
                  icon: sending
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
