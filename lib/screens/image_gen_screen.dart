import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../l10n.dart';
import '../services/ai_service.dart';
import '../services/cloudflare_image_service.dart';
import '../services/local_db.dart';
import '../services/meta_image_service.dart';
import '../widgets.dart';

/// إنشاء صور بالذكاء الاصطناعي (يعمل لو مفتاحك يدعم نماذج الصور)
class ImageGenScreen extends StatefulWidget {
  const ImageGenScreen({super.key});

  @override
  State<ImageGenScreen> createState() => _ImageGenScreenState();
}

class _ImageGenScreenState extends State<ImageGenScreen> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _path;
  String _style = '';

  static const _styles = [
    ['', 'تلقائي', 'Auto'],
    ['educational diagram, clean, labeled, white background', '📘 تعليمي', '📘 Educational'],
    ['realistic photo, high detail', '📷 واقعي', '📷 Realistic'],
    ['cartoon illustration, colorful', '🎨 كرتوني', '🎨 Cartoon'],
    ['3D render, soft lighting', '🧊 ثلاثي الأبعاد', '🧊 3D'],
    ['minimal flat vector illustration', '✏️ مبسّط', '✏️ Flat'],
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _metaSettings() async {
    final accCtrl = TextEditingController(text: await CloudflareImageService.getAccount());
    final tokCtrl = TextEditingController(text: await CloudflareImageService.getToken());
    final metaCtrl = TextEditingController(text: await MetaImageService.getKey());
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, '🔑 مفاتيح إنشاء الصور', '🔑 Image keys')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(ctx, '1) Cloudflare (مجاني يوميًا ≈ 150 صورة، نموذج FLUX)', '1) Cloudflare (free daily quota, ~150 images, FLUX)'),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(
                tr(ctx,
                    'سجّل حسابًا مجانيًا في Cloudflare > Workers AI > Use REST API: انسخ Account ID وأنشئ API Token بصلاحية Workers AI والصقهما هنا.',
                    'Create a free Cloudflare account > Workers AI > Use REST API: copy your Account ID and create an API token with Workers AI permission.'),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              TextField(controller: accCtrl, decoration: const InputDecoration(labelText: 'Account ID')),
              TextField(controller: tokCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'API Token')),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => openLink(ctx, 'https://dash.cloudflare.com/?to=/:account/ai/workers-ai'),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: Text(tr(ctx, 'فتح Cloudflare', 'Open Cloudflare')),
                ),
              ),
              const Divider(),
              Text(tr(ctx, '2) Meta Muse Image (مدفوع ≈ 0.01\$ للصورة)', '2) Meta Muse Image (paid, ~\$0.01/image)'),
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              TextField(controller: metaCtrl, obscureText: true, decoration: InputDecoration(labelText: tr(ctx, 'مفتاح Meta', 'Meta key'))),
              const SizedBox(height: 6),
              Text(
                tr(ctx, 'الأولوية: Cloudflare ثم Meta. لو تركت الكل فارغًا تُستخدم الخدمة المجانية بدون مفتاح.',
                    'Priority: Cloudflare, then Meta. Leave all empty to use the keyless free service.'),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr(ctx, 'إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(ctx, 'حفظ', 'Save'))),
        ],
      ),
    );
    if (ok == true) {
      await CloudflareImageService.save(accCtrl.text, tokCtrl.text);
      await MetaImageService.saveKey(metaCtrl.text);
      if (mounted) toast(context, tr(context, '✅ تم الحفظ', '✅ Saved'));
    }
  }

  Future<void> _generate() async {
    final prompt = _ctrl.text.trim();
    if (prompt.isEmpty || _busy) return;
    final ar = isAr(context);
    setState(() => _busy = true);
    try {
      final full = _style.isEmpty ? prompt : '$prompt. Style: $_style';
      // لو وُضع مفتاح Meta تُستخدم Muse Image، وإلا الخدمة المجانية (بدون Gemini في الحالتين)
      // الأولوية: Cloudflare (مجاني بمفتاح) ثم Meta (مدفوع) ثم الخدمة المجانية بدون مفتاح
      final Uint8List bytes;
      if (await CloudflareImageService.isConfigured()) {
        bytes = await CloudflareImageService.generate(full);
      } else if ((await MetaImageService.getKey()).isNotEmpty) {
        bytes = await MetaImageService.generate(full);
      } else {
        bytes = await ContentEngine.generateImageFree(full);
      }
      final dir = await getApplicationDocumentsDirectory();
      final path = '${dir.path}/gen_${DateTime.now().millisecondsSinceEpoch}.png';
      await File(path).writeAsBytes(bytes);
      await LocalDB.instance.saveOutput(
        tool: 'imagegen',
        title: prompt.length > 50 ? '${prompt.substring(0, 50)}…' : prompt,
        body: jsonEncode({'prompt': prompt, 'path': path}),
      );
      if (mounted) setState(() => _path = path);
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
        title: Text(tr(context, 'إنشاء صورة', 'Create an image')),
        actions: [IconButton(tooltip: tr(context, 'مفاتيح الصور', 'Image keys'), icon: const Icon(Icons.vpn_key_rounded), onPressed: _metaSettings)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _ctrl,
            minLines: 3,
            maxLines: 6,
            decoration: InputDecoration(
              hintText: tr(context, 'صف الصورة التي تريدها... (الإنجليزية تعطي نتيجة أفضل، مثال: water cycle diagram)',
                  'Describe the image... (e.g. diagram of the water cycle)'),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 10),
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
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _busy ? null : _generate,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: Text(tr(context, 'إنشاء الصورة', 'Generate'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          if (_busy) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text(tr(context, 'جارٍ الرسم... قد يستغرق دقيقة', 'Drawing... may take a minute'), textAlign: TextAlign.center),
          ],
          if (_path != null) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: GestureDetector(
                onTap: () => showImageViewer(context, FileImage(File(_path!))),
                child: Image.file(File(_path!)),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => Share.shareXFiles([XFile(_path!)]),
              icon: Icon(Icons.ios_share_rounded, color: cs.primary),
              label: Text(tr(context, 'مشاركة / حفظ الصورة', 'Share / save image')),
            ),
          ],
        ],
      ),
    );
  }
}

/// يفتح صورة محفوظة من السجل
Future<void> openSavedGenImage(BuildContext context, Map<String, dynamic> row) async {
  try {
    final d = jsonDecode(row['body'].toString()) as Map;
    final path = d['path'].toString();
    if (!File(path).existsSync()) {
      toast(context, tr(context, 'ملف الصورة غير موجود', 'Image file not found'));
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(row['title'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text((d['prompt'] ?? '').toString()),
            const SizedBox(height: 12),
            ClipRRect(borderRadius: BorderRadius.circular(18), child: Image.file(File(path))),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => Share.shareXFiles([XFile(path)]),
              icon: const Icon(Icons.ios_share_rounded),
              label: Text(tr(context, 'مشاركة / حفظ الصورة', 'Share / save image')),
            ),
          ],
        ),
      ),
    ));
  } catch (_) {}
}
