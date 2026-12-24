import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
void main() {
  test('probe', () async {
    for (final l in ['신도림', '강남', '구로', '당산']) {
      try {
        final r = await http.get(Uri.parse('https://dongne-dari.dfmail.workers.dev/sw/${Uri.encodeComponent(l)}'), headers: {'X-App': 'dongne'});
        final b = utf8.decode(r.bodyBytes);
        print('RT $l ${r.statusCode} ${DateTime.now().toUtc()}'); for (final x in (jsonDecode(b)['realtimeArrivalList'] as List? ?? [])) { print('RT  ${x['subwayId']} ${x['updnLine']} ${x['btrainNo']} ${x['barvlDt']} ${x['arvlCd']} ${x['arvlMsg2']} ${x['recptnDt']} ${x['bstatnNm']}'); }
      } catch (e) { print('RT $l $e'); }
    }
  });
}
