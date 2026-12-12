import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import '../l10n.dart';
import '../services/ai_service.dart';
import '../services/fal_service.dart';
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
  List<String> _scenePrompts = [];
  String _fullPrompt = '';
  String? _filmKey;
  String _filmStatus = '';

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

  String _sceneText(int i, String prompt) {
    final sc = _scenes[i];
    String sec(String icon, String ar, String en, String key) {
      final v = (sc[key] ?? '').trim();
      return v.isEmpty ? '' : '\n\n$icon ${tr(context, ar, en)}: $v';
    }

    return prompt +
        sec('🎥', 'الكاميرا', 'Camera', 'camera') +
        sec('✨', 'المؤثرات', 'Effects', 'effects') +
        sec('🔊', 'الصوت والموسيقى', 'Sound & music', 'sound') +
        sec('🎙️', 'التعليق الصوتي', 'Voice-over', 'voiceover');
  }

  /// إعدادات fal.ai: المفتاح (يُغيَّر متى شئت) ونموذج الفيديو
  Future<void> _falSettings() async {
    final keyCtrl = TextEditingController(text: await FalService.getKey());
    final modelCtrl = TextEditingController(text: await FalService.getModel());
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(tr(ctx, '⚙️ إعدادات fal.ai للفيديو', '⚙️ fal.ai video settings')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(ctx,
                      'سجّل في fal.ai (يعطيك رصيد تجريبي عند التسجيل)، ثم أنشئ مفتاحًا من لوحة التحكم > Keys والصقه هنا. بعد انتهاء الرصيد ضع مفتاح حساب جديد أو اشحن رصيدًا. كل فيديو يستهلك من رصيدك.',
                      'Sign up at fal.ai (trial credit on signup), create a key under Dashboard > Keys and paste it here. When the credit ends, paste a new account key or top up. Each video uses your credit.'),
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyCtrl,
                  obscureText: true,
                  decoration: InputDecoration(labelText: tr(ctx, 'مفتاح fal.ai', 'fal.ai key')),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: FalService.presets.any((p) => p[0] == modelCtrl.text) ? modelCtrl.text : null,
                  hint: Text(tr(ctx, 'اختر نموذجًا', 'Pick a model')),
                  items: [
                    for (final p in FalService.presets) DropdownMenuItem(value: p[0], child: Text(p[1], overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setD(() => modelCtrl.text = v ?? modelCtrl.text),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: modelCtrl,
                  decoration: InputDecoration(
                    labelText: tr(ctx, 'معرّف النموذج (يمكن تعديله)', 'Model ID (editable)'),
                  ),
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => openLink(ctx, 'https://fal.ai/dashboard/keys'),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: Text(tr(ctx, 'فتح صفحة المفاتيح', 'Open keys page')),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(ctx, 'إلغاء', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(ctx, 'حفظ', 'Save'))),
          ],
        ),
      ),
    );
    if (ok == true) {
      await FalService.save(keyCtrl.text, modelCtrl.text);
      if (mounted) toast(context, tr(context, '✅ تم حفظ إعدادات الفيديو', '✅ Video settings saved'));
    }
  }

  /// ينشئ فيديو فعليًا عبر fal.ai من برومبت (مشهد أو الفيديو كامل)
  Future<void> _makeFilm(String key, String prompt) async {
    if (prompt.trim().isEmpty || _filmKey != null) return;
    final ar = isAr(context);
    if ((await FalService.getKey()).isEmpty) {
      toast(context, tr(context, 'أضف مفتاح fal.ai أولًا', 'Add your fal.ai key first'));
      await _falSettings();
      if ((await FalService.getKey()).isEmpty) return;
    }
    if (!mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'إنشاء فيديو عبر fal.ai', 'Create video via fal.ai')),
        content: Text(tr(ctx, 'سيتم خصم تكلفة هذا الفيديو من رصيد حسابك في fal.ai. قد يستغرق عدة دقائق. متابعة؟',
            'This video will use credit from your fal.ai account and may take a few minutes. Continue?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(ctx, 'إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(ctx, 'ابدأ', 'Start'))),
        ],
      ),
    );
    if (go != true || !mounted) return;
    setState(() {
      _filmKey = key;
      _filmStatus = '';
    });
    try {
      final path = await FalService.generateVideo(prompt, onStatus: (s) {
        if (mounted) setState(() => _filmStatus = s);
      });
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', path]);
      }
      if (mounted) toast(context, tr(context, '🎬 تم إنشاء الفيديو. محفوظ في: $path', '🎬 Video created. Saved at: $path'));
    } catch (e) {
      if (mounted) toast(context, ContentEngine.errText(e, ar));
    } finally {
      if (mounted) setState(() => _filmKey = null);
    }
  }

  /// النص المرسل لـ fal.ai: البرومبت فقط بدون أقسام الكاميرا والصوت الإضافية
  String _promptFor(ResultBlock b) {
    final i = _results.indexOf(b);
    final hasFull = _fullPrompt.isNotEmpty && (_mode == 'full' || _mode == 'both');
    if (hasFull && i == 0) return _fullPrompt;
    final si = hasFull ? i - 1 : i;
    if (si >= 0 && si < _scenePrompts.length) {
      final cam = (_scenes[si]['camera'] ?? '').trim();
      return cam.isEmpty ? _scenePrompts[si] : '${_scenePrompts[si]} Camera: $cam';
    }
    return b.text.split('\n\n').first;
  }

  String _voice = 'Kore';
  String? _speakingKey;

  /// يولّد تعليقًا صوتيًا ويفتحه بمشغّل الصوت في الجهاز
  Future<void> _speak(String key, String text) async {
    if (text.trim().isEmpty || _speakingKey != null) return;
    final ar = isAr(context);
    final cfg = await _cfg();
    if (cfg == null) return;
    setState(() => _speakingKey = key);
    try {
      final wav = await ContentEngine.generateSpeech(cfg, text, voice: _voice);
      final dir = await getApplicationDocumentsDirectory();
      final path = '${dir.path}${Platform.pathSeparator}voice_${DateTime.now().millisecondsSinceEpoch}.wav';
      await File(path).writeAsBytes(wav);
      if (Platform.isWindows) {
        await Process.run('cmd', ['/c', 'start', '', path]);
      } else if (mounted) {
        await openLink(context, Uri.file(path).toString());
      }
      if (mounted) toast(context, tr(context, '🎙️ تم إنشاء الصوت وتشغيله. محفوظ في: $path', '🎙️ Voice created and playing. Saved at: $path'));
    } catch (e) {
      if (mounted) toast(context, ContentEngine.errText(e, ar));
    } finally {
      if (mounted) setState(() => _speakingKey = null);
    }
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
        _scenePrompts = ps;
        for (var i = 0; i < _scenes.length; i++) {
          final t = _scenes[i]['title'] ?? '';
          blocks.add(ResultBlock(
              tr(context, 'مشهد ${i + 1}: $t', 'Scene ${i + 1}: $t'),
              _sceneText(i, i < ps.length ? ps[i] : '')));
        }
      }
      if (mode == 'full' || mode == 'both') {
        final full = await ContentEngine.videoFullPrompt(
            cfg, idea, _scenes, _style, _promptEnglish, _scenes.length * _secs.round());
        _fullPrompt = full.trim();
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
            tooltip: tr(context, 'إعدادات fal.ai للفيديو', 'fal.ai video settings'),
            icon: const Icon(Icons.vpn_key_rounded),
            onPressed: _falSettings,
          ),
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
            Row(
              children: [
                Text(tr(context, 'الصوت: ', 'Voice: ')),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: Text(tr(context, 'أنثى', 'Female')),
                  selected: _voice == 'Kore',
                  onSelected: (_) => setState(() => _voice = 'Kore'),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: Text(tr(context, 'ذكر', 'Male')),
                  selected: _voice == 'Charon',
                  onSelected: (_) => setState(() => _voice = 'Charon'),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _speakingKey != null
                      ? null
                      : () => _speak('all', _scenes.map((e) => e['voiceover'] ?? '').where((t) => t.trim().isNotEmpty).join('\n')),
                  icon: const Icon(Icons.record_voice_over_rounded),
                  label: Text(tr(context, 'كل التعليق', 'Full voice-over')),
                ),
              ],
            ),
            for (var i = 0; i < _scenes.length; i++)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 13))),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_scenes[i]['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold))),
                          _speakingKey == 's$i'
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                              : IconButton(
                                  tooltip: tr(context, 'اسمع التعليق الصوتي', 'Play voice-over'),
                                  icon: const Icon(Icons.volume_up_rounded),
                                  onPressed: () => _speak('s$i', _scenes[i]['voiceover'] ?? ''),
                                ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(_scenes[i]['visual'] ?? ''),
                      if ((_scenes[i]['camera'] ?? '').isNotEmpty) Text('🎥 ${_scenes[i]['camera']}', style: const TextStyle(color: Colors.grey)),
                      if ((_scenes[i]['effects'] ?? '').isNotEmpty) Text('✨ ${_scenes[i]['effects']}', style: const TextStyle(color: Colors.grey)),
                      if ((_scenes[i]['sound'] ?? '').isNotEmpty) Text('🔊 ${_scenes[i]['sound']}', style: const TextStyle(color: Colors.grey)),
                      if ((_scenes[i]['voiceover'] ?? '').isNotEmpty) Text('🎙️ ${_scenes[i]['voiceover']}'),
                    ],
                  ),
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
                          if (_filmKey == 'b${_results.indexOf(b)}')
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Row(children: [
                                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2)),
                                const SizedBox(width: 6),
                                Text(_filmStatus, style: const TextStyle(fontSize: 11)),
                              ]),
                            )
                          else
                            IconButton(
                              tooltip: tr(context, 'أنشئ فيديو من هذا البرومبت (fal.ai)', 'Create a video from this prompt (fal.ai)'),
                              icon: const Icon(Icons.movie_filter_rounded),
                              onPressed: () => _makeFilm('b${_results.indexOf(b)}', _promptFor(b)),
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
