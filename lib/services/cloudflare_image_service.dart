import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// توليد صور مجانيًا عبر Cloudflare Workers AI (نموذج FLUX.1 schnell) — حصة مجانية يومية
class CloudflareImageService {
  static const _kAcc = 'cf_account_id';
  static const _kTok = 'cf_api_token';
  static const model = '@cf/black-forest-labs/flux-1-schnell';

  static Future<String> getAccount() async => _get(_kAcc);
  static Future<String> getToken() async => _get(_kTok);

  static Future<String> _get(String k) async {
    try {
      return ((await SharedPreferences.getInstance()).getString(k) ?? '').trim();
    } catch (_) {
      return '';
    }
  }

  static Future<void> save(String account, String token) async {
    final p = await SharedPreferences.getInstance();
    if (account.trim().isEmpty || token.trim().isEmpty) {
      await p.remove(_kAcc);
      await p.remove(_kTok);
    } else {
      await p.setString(_kAcc, account.trim());
      await p.setString(_kTok, token.trim());
    }
  }

  static Future<bool> isConfigured() async => (await getAccount()).isNotEmpty && (await getToken()).isNotEmpty;

  /// يرمي Exception برمز CF_AUTH أو CF_LIMIT أو CF_FAILED
  static Future<Uint8List> generate(String prompt) async {
    final acc = await getAccount();
    final tok = await getToken();
    if (acc.isEmpty || tok.isEmpty) throw Exception('CF_AUTH: missing');
    final res = await http
        .post(Uri.parse('https://api.cloudflare.com/client/v4/accounts/$acc/ai/run/$model'),
            headers: {'Authorization': 'Bearer $tok', 'Content-Type': 'application/json'},
            body: jsonEncode({'prompt': prompt.length > 2000 ? prompt.substring(0, 2000) : prompt, 'steps': 4}))
        .timeout(const Duration(minutes: 2));
    final body = utf8.decode(res.bodyBytes);
    if (res.statusCode == 401 || res.statusCode == 403) throw Exception('CF_AUTH: $body');
    if (res.statusCode == 429) throw Exception('CF_LIMIT: $body');
    if (res.statusCode != 200) {
      final low = body.toLowerCase();
      if (low.contains('neurons') || low.contains('limit') || low.contains('quota')) throw Exception('CF_LIMIT: $body');
      throw Exception('CF_FAILED: ${res.statusCode} $body');
    }
    final j = jsonDecode(body);
    final img = (j['result'] is Map ? j['result']['image'] : null) ?? j['image'];
    if (img is String && img.isNotEmpty) return base64Decode(img);
    throw Exception('CF_FAILED: no image in response');
  }
}
