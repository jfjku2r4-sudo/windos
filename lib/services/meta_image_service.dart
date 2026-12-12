import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// توليد صور عبر Meta Model API (نموذج Muse Image) — واجهة متوافقة مع OpenAI Images
class MetaImageService {
  static const _kKey = 'meta_image_key';
  static const _base = 'https://api.meta.ai/v1';
  static const model = 'muse-image-1.0';

  static Future<String> getKey() async {
    try {
      return ((await SharedPreferences.getInstance()).getString(_kKey) ?? '').trim();
    } catch (_) {
      return '';
    }
  }

  static Future<void> saveKey(String key) async {
    final p = await SharedPreferences.getInstance();
    if (key.trim().isEmpty) {
      await p.remove(_kKey);
    } else {
      await p.setString(_kKey, key.trim());
    }
  }

  /// يرمي Exception برمز META_AUTH أو META_FAILED
  static Future<Uint8List> generate(String prompt, {String size = '1024x1024'}) async {
    final key = await getKey();
    if (key.isEmpty) throw Exception('META_NOKEY');
    final res = await http
        .post(Uri.parse('$_base/images/generations'),
            headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
            body: jsonEncode({'model': model, 'prompt': prompt, 'size': size, 'n': 1}))
        .timeout(const Duration(minutes: 2));
    final body = utf8.decode(res.bodyBytes);
    if (res.statusCode == 401 || res.statusCode == 403) throw Exception('META_AUTH: $body');
    if (res.statusCode != 200) throw Exception('META_FAILED: ${res.statusCode} $body');
    final j = jsonDecode(body);
    final d = (j['data'] is List && (j['data'] as List).isNotEmpty) ? j['data'][0] : null;
    if (d is Map) {
      if (d['b64_json'] is String) return base64Decode(d['b64_json'] as String);
      if (d['url'] is String) {
        final img = await http.get(Uri.parse(d['url'] as String)).timeout(const Duration(minutes: 2));
        if (img.statusCode == 200) return img.bodyBytes;
      }
    }
    throw Exception('META_FAILED: no image in response');
  }
}
