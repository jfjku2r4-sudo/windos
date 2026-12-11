import 'package:flutter/material.dart';
import '../l10n.dart';
import '../services/ai_service.dart';
import '../services/local_db.dart';
import '../services/session.dart';
import '../widgets.dart';
import 'tool_hub_screen.dart';

/// فكرة فيديو -> مشاهد -> (برومبت لكل مشهد | برومبت كامل واحد) + مواقع مجانية لإنشاء الفيديو
class VideoIdeaScreen extends StatefulWidget {
  const VideoIdeaScreen({super.key});

  @override
  State<VideoIdeaScreen> createState() => _VideoIdeaScreenState();
}

class _VideoIdeaScreenState extends State<VideoIdeaScreen> {
  final _idea = TextEditingController();
  double _count = 5;
  double _secs = 5;
  String _style = '';
  bool _promptEnglish = true;
  bool _busy = false;
  List<Map<String, String>> _scenes = [];
  List<ResultBlock> _results = [];
  String _mode = '';

  static const _styles = [
    ['', 'تلقائي', 'Auto'],
    ['cinematic', '🎬 سينمائي', '🎬 Cinematic'],
    ['educational explainer', '📘 تعليمي', '📘 Educational'],
    ['3D animation', '🧊 أنيميشن 3D', '🧊 3D animation'],
    ['cartoon', '🎨 كرتوني', '🎨 Cartoon'],
    ['realistic documentary', '🎥 وثائقي', '🎥 Documentary'],
    ['anime', '🌸 أنمي', '🌸 Anime'],
  ];

  @override
  void dispose() {
    _idea.dispose();
    super.dispose();
  }

  Future<AiCfg?> _cfg() async {
    final cfg = await StudySession.cfg();
    if (cfg == null && mounted) {
      toast(context, tr(context, 'أدخل مفتاح API من صفحة الإعدادات أولاً', 'Add your API key in Settings first'));
    }
    return cfg;
  }

  Future<void> _makeScenes() async {
    final idea = _idea.text.trim();
    if (idea.isEmpty || _busy) return;
    final ar = isAr(context);
    final cfg = await _cfg();
    if (cfg == null) return;
    setState(() {
      _busy = true;
      _results = [];
      _mode = '';
    });
    try {
      final sc = await ContentEngine.videoScenes(cfg, idea, _count.round(), _secs.round(), _style, ar);
      if (sc.isEmpty) throw Exception(ar ? 'لم يتم إنشاء مشاهد.' : 'No scenes generated.');
      if (mounted) setState(() => _scenes = sc);
      if (mounted) await _askKind();
    } catch (e) {
      if (mounted) toast(context, ContentEngine.errText(e, ar));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// يسأل المستخدم: برومبت لكل مشهد أم برومبت كامل واحد
  Future<void> _askKind() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr(ctx, 'تم تجهيز المشاهد ✅ — ماذا تريد الآن؟', 'Scenes are ready ✅ — what do you want now?'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, 'scenes'),
                icon: const Icon(Icons.view_list_rounded),
                label: Text(tr(ctx, 'برومبت لكل مشهد (${_scenes.length} برومبتات)', 'One prompt per scene (${_scenes.length})')),
              ),
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () => Navigator.pop(ctx, 'full'),
                icon: const Icon(Icons.movie_creation_rounded),
                label: Text(tr(ctx, 'برومبت كامل واحد للفيديو', 'One full prompt for the whole video')),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'both'),
                icon: const Icon(Icons.layers_rounded),
                label: Text(tr(ctx, 'الاثنان معًا', 'Both')),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice != null) await _makePrompts(choice);
  }

  Future<void> _makePrompts(String mode) async {
    final ar = isAr(context);
    final cfg = await _cfg();
    if (cfg == null || _busy) return;
    setState(() => _busy = true);
    try {
      final idea = _idea.text.trim();
      final blocks = <ResultBlock>[];
      if (mode == 'scenes' || mode == 'both') {
        final ps = await ContentEngine.videoScenePrompts(cfg, idea, _scenes, _style, _promptEnglish);
        for (var i = 0; i < _scenes.length; i++) {
          final t = _scenes[i]['title'] ?? '';
          final n = (_scenes[i]['narration'] ?? '').trim();
          blocks.add(ResultBlock(
              tr(context, 'مشهد ${i + 1}: $t', 'Scene ${i + 1}: $t'),
              (i < ps.length ? ps[i] : '') + (n.isEmpty ? '' : '\n\n🎙️ ${tr(context, 'التعليق الصوتي', 'Narration')}: $n')));
        }
      }
      if (mode == 'full' || mode == 'both') {
        final full = await ContentEngine.videoFullPrompt(
            cfg, idea, _scenes, _style, _promptEnglish, _scenes.length * _secs.round());
        blocks.insert(0, ResultBlock(tr(context, '🎬 البرومبت الكامل', '🎬 Full prompt'), full.trim()));
      }
      final title = idea.length > 40 ? '${idea.substring(0, 40)}…' : idea;
      await LocalDB.instance.saveOutput(tool: 'videoidea', title: title, body: encodeBlocks(blocks));
      if (mounted) {
        setState(() {
          _results = blocks;
          _mode = mode;
        });
      }
    } catch (e) {
      if (mounted) toast(context, ContentEngine.errText(e, ar));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'فكرة فيديو', 'Video idea')),
        actions: [
          IconButton(
            tooltip: tr(context, 'أفضل مواقع الفيديو المجانية', 'Best free video sites'),
            icon: const Icon(Icons.public_rounded),
            onPressed: () => showFreeVideoSites(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _idea,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: tr(context, 'اكتب فكرة الفيديو... (مثال: شرح دورة الماء في الطبيعة لطلاب الابتدائي)',
                  'Write your video idea... (e.g. the water cycle explained for kids)'),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 12),
          Text(tr(context, 'عدد المشاهد: ${_count.round()}', 'Scenes: ${_count.round()}')),
          Slider(value: _count, min: 2, max: 12, divisions: 10, onChanged: (v) => setState(() => _count = v)),
          Text(tr(context, 'مدة كل مشهد: ${_secs.round()} ثواني', 'Scene length: ${_secs.round()} s')),
          Slider(value: _secs, min: 3, max: 10, divisions: 7, onChanged: (v) => setState(() => _secs = v)),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final st in _styles)
                ChoiceChip(
                  label: Text(isAr(context) ? st[1] : st[2]),
                  selected: _style == st[0],
                  onSelected: (_) => setState(() => _style = st[0]),
                ),
            ],
          ),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _promptEnglish,
            onChanged: (v) => setState(() => _promptEnglish = v),
            title: Text(tr(context, 'البرومبت بالإنجليزية (أفضل نتيجة في مواقع الفيديو)', 'Prompts in English (best results)')),
          ),
          const SizedBox(height: 6),
          FilledButton.icon(
            onPressed: _busy ? null : _makeScenes,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: Text(tr(context, 'إنشاء المشاهد', 'Create scenes'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (_scenes.isNotEmpty) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(tr(context, '🎞️ المشاهد (${_scenes.length})', '🎞️ Scenes (${_scenes.length})'),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ),
                TextButton.icon(
                  onPressed: _busy ? null : _askKind,
                  icon: const Icon(Icons.edit_note_rounded),
                  label: Text(tr(context, 'اختر نوع البرومبت', 'Choose prompt type')),
                ),
              ],
            ),
            for (var i = 0; i < _scenes.length; i++)
              Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('${i + 1}')),
                  title: Text(_scenes[i]['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(_scenes[i]['visual'] ?? ''),
                ),
              ),
          ],
          if (_results.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(_mode == 'full' ? tr(context, '🎬 البرومبت الجاهز', '🎬 Ready prompt') : tr(context, '✨ البرومبتات الجاهزة', '✨ Ready prompts'),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            for (final b in _results)
              Card(
                color: cs.primaryContainer.withAlpha(90),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(b.title, style: const TextStyle(fontWeight: FontWeight.bold))),
                          IconButton(
                            tooltip: tr(context, 'نسخ', 'Copy'),
                            icon: const Icon(Icons.copy_rounded),
                            onPressed: () => copyText(context, b.text),
                          ),
                        ],
                      ),
                      SelectableText(b.text, style: const TextStyle(height: 1.5)),
                    ],
                  ),
                ),
              ),
            OutlinedButton.icon(
              onPressed: () => copyText(context, _results.map((b) => '${b.title}\n${b.text}').join('\n\n')),
              icon: const Icon(Icons.copy_all_rounded),
              label: Text(tr(context, 'نسخ الكل', 'Copy all')),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: () => showFreeVideoSites(context),
              icon: const Icon(Icons.public_rounded),
              label: Text(tr(context, 'أين أحوّلها لفيديو مجانًا؟', 'Where can I turn it into a video for free?')),
            ),
          ],
        ],
      ),
    );
  }
}

class _Site {
  final String name;
  final String url;
  final String ar;
  final String en;
  const _Site(this.name, this.url, this.ar, this.en);
}

const _sites = [
  _Site('Google Flow (Veo)', 'https://labs.google/fx/tools/flow',
      '⭐ الأفضل مجانًا: حوالي 50 كريديت يوميًا (≈5 مقاطع 8 ثواني مع صوت). قد يكون مزدحمًا أحيانًا.',
      '⭐ Best free overall: ~50 credits/day (≈5 clips of 8s with sound). Can be busy at times.'),
  _Site('Kling AI', 'https://klingai.com',
      'كريديت يومي مجاني (≈2 مقطع/يوم)، جودة سينمائية ممتازة، علامة مائية وطابور أبطأ.',
      'Daily free credits (~2 clips/day), great cinematic quality, watermark and slower queue.'),
  _Site('PixVerse', 'https://pixverse.ai',
      'كريديت يومي مجاني، نص إلى فيديو وصورة إلى فيديو، دقة حتى 540p، علامة مائية.',
      'Daily free credits, text-to-video and image-to-video, up to 540p, watermark.'),
  _Site('Hailuo AI', 'https://hailuoai.video',
      'حركة واقعية جدًا، لكن الكريديت المجاني ترحيبي ومحدود المدة.',
      'Very realistic motion, but free credits are a limited welcome bonus.'),
  _Site('Meta AI', 'https://www.meta.ai',
      'مجاني بدون كريديت (يختلف حسب البلد) ويحتاج حساب Meta.',
      'Free with no credits (varies by country), needs a Meta account.'),
  _Site('Adobe Firefly', 'https://firefly.adobe.com',
      'عدد محدود يوميًا من مقاطع 5 ثواني، مناسب للاستخدام الآمن.',
      'Limited daily 5-second clips, good for safe use.'),
  _Site('Runway', 'https://runwayml.com',
      'تجربة لمرة واحدة (125 كريديت لا تتجدد) لتجربة الأدوات الاحترافية.',
      'One-time 125 credits (no refresh), to try pro tools.'),
  _Site('Wan 2.2 (مفتوح المصدر)', 'https://github.com/Wan-Video/Wan2.2',
      'بلا حدود ولا علامة مائية، لكن يحتاج كرت شاشة قوي (≈24GB VRAM) على جهازك.',
      'Unlimited, no watermark, but needs a strong GPU (~24GB VRAM) on your PC.'),
];

/// قائمة أفضل مواقع إنشاء الفيديو المجانية (الحدود تتغير، تحقق من الموقع نفسه)
void showFreeVideoSites(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (ctx, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(tr(ctx, '🌐 أفضل مواقع إنشاء الفيديو مجانًا', '🌐 Best free AI video sites'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
            tr(ctx, 'انسخ البرومبت من التطبيق والصقه في الموقع. الحدود المجانية تتغير باستمرار، فتأكد من الموقع نفسه.',
                'Copy the prompt from the app and paste it into the site. Free limits change often, so check the site.'),
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
          const SizedBox(height: 10),
          for (final s in _sites)
            Card(
              child: ListTile(
                title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(isAr(ctx) ? s.ar : s.en),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () => openLink(ctx, s.url),
              ),
            ),
        ],
      ),
    ),
  );
}
