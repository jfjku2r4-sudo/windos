import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// توليد فيديو عبر fal.ai (المستخدم يضع مفتاحه ويغيّره متى شاء بعد انتهاء الرصيد)
class FalService {
  static const _kKey = 'fal_key';
  static const _kModel = 'fal_model';

  /// نماذج مقترحة (يمكن للمستخدم كتابة أي معرّف نموذج آخر من fal.ai)
  static const List<List<String>> presets = [
    ['fal-ai/kling-video/v2.5-turbo/pro/text-to-video', 'Kling 2.5 Turbo Pro (~\$0.07/s)'],
    ['fal-ai/kling-video/v3/standard/text-to-video', 'Kling 3.0 Standard'],
    ['fal-ai/pixverse/v6/text-to-video', 'PixVerse v6'],
    ['alibaba/wan-3.0/text-to-video', 'Wan 3.0'],
    ['bytedance/seedance-2.0/fast/text-to-video', 'Seedance 2.0 Fast'],
    ['fal-ai/veo3.1', 'Veo 3.1 (~\$0.40/s)'],
  ];
  static const defaultModel = 'fal-ai/kling-video/v2.5-turbo/pro/text-to-video';

  static Future<String> getKey() async {
    try {
      return ((await SharedPreferences.getInstance()).getString(_kKey) ?? '').trim();
    } catch (_) {
      return '';
    }
  }

  static Future<String> getModel() async {
    try {
      final m = ((await SharedPreferences.getInstance()).getString(_kModel) ?? '').trim();
      return m.isEmpty ? defaultModel : m;
    } catch (_) {
      return defaultModel;
    }
  }

  static Future<void> save(String key, String model) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kKey, key.trim());
    await p.setString(_kModel, model.trim().isEmpty ? defaultModel : model.trim());
  }

  static String? _findVideoUrl(dynamic d) {
    if (d is String) {
      final l = d.toLowerCase();
      if (l.startsWith('http') && (l.contains('.mp4') || l.contains('.webm') || l.contains('.mov'))) return d;
      return null;
    }
    if (d is Map) {
      final v = d['video'];
      if (v is Map && v['url'] is String) return v['url'] as String;
      for (final e in d.values) {
        final r = _findVideoUrl(e);
        if (r != null) return r;
      }
    }
    if (d is List) {
      for (final e in d) {
        final r = _findVideoUrl(e);
        if (r != null) return r;
      }
    }
    return null;
  }

  /// يرسل الطلب وينتظر حتى يجهز الفيديو، ثم ينزّله ويرجع مساره. يرمي Exception برموز: FAL_NOKEY / FAL_AUTH / FAL_FAILED
  static Future<String> generateVideo(String prompt, {void Function(String status)? onStatus}) async {
    final key = await getKey();
    if (key.isEmpty) throw Exception('FAL_NOKEY');
    final model = await getModel();
    final headers = {'Authorization': 'Key $key', 'Content-Type': 'application/json'};

    final sub = await http
        .post(Uri.parse('https://queue.fal.run/$model'), headers: headers, body: jsonEncode({'prompt': prompt}))
        .timeout(const Duration(seconds: 40));
    if (sub.statusCode == 401 || sub.statusCode == 403) throw Exception('FAL_AUTH: ${utf8.decode(sub.bodyBytes)}');
    if (sub.statusCode != 200 && sub.statusCode != 201) {
      throw Exception('FAL_FAILED: ${sub.statusCode} ${utf8.decode(sub.bodyBytes)}');
    }
    final sj = jsonDecode(utf8.decode(sub.bodyBytes));
    final statusUrl = (sj['status_url'] ?? '').toString();
    final responseUrl = (sj['response_url'] ?? '').toString();
    if (statusUrl.isEmpty || responseUrl.isEmpty) throw Exception('FAL_FAILED: no status url');

    final deadline = DateTime.now().add(const Duration(minutes: 12));
    while (true) {
      await Future.delayed(const Duration(seconds: 5));
      if (DateTime.now().isAfter(deadline)) throw Exception('FAL_FAILED: timeout');
      final st = await http.get(Uri.parse(statusUrl), headers: headers).timeout(const Duration(seconds: 30));
      if (st.statusCode == 401 || st.statusCode == 403) throw Exception('FAL_AUTH');
      if (st.statusCode != 200 && st.statusCode != 202) continue;
      final j = jsonDecode(utf8.decode(st.bodyBytes));
      final status = (j['status'] ?? '').toString();
      onStatus?.call(status == 'IN_QUEUE' ? 'queue ${j['queue_position'] ?? ''}' : status);
      if (status == 'COMPLETED') {
        if (j['error'] != null) throw Exception('FAL_FAILED: ${j['error']}');
        break;
      }
    }

    final res = await http.get(Uri.parse(responseUrl), headers: headers).timeout(const Duration(seconds: 60));
    final body = utf8.decode(res.bodyBytes);
    if (res.statusCode != 200) throw Exception('FAL_FAILED: ${res.statusCode} $body');
    final url = _findVideoUrl(jsonDecode(body));
    if (url == null) throw Exception('FAL_FAILED: no video in result');

    final vid = await http.get(Uri.parse(url)).timeout(const Duration(minutes: 3));
    if (vid.statusCode != 200) throw Exception('FAL_FAILED: download ${vid.statusCode}');
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}${Platform.pathSeparator}video_${DateTime.now().millisecondsSinceEpoch}.mp4';
    await File(path).writeAsBytes(vid.bodyBytes);
    return path;
  }
}
