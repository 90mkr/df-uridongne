import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
void main() {
  test('probe', () async {
    for (final l in ['1호선', '2호선', '5호선', '수인분당선', '공항철도', '신분당선']) {
      try {
        final r = await http.get(Uri.parse('https://dongne-dari.dfmail.workers.dev/swp/${Uri.encodeComponent(l)}'), headers: {'X-App': 'dongne'});
        final b = utf8.decode(r.bodyBytes);
        print('RT $l ${r.statusCode} ${b.length} ${DateTime.now().toUtc()} ${b.length > 900 ? b.substring(0, 900) : b}');
      } catch (e) { print('RT $l $e'); }
    }
  });
}
