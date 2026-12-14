// 웹(needzkok.com)은 브라우저가 알아서 받아 둔 것을 쓰므로 따로 저장하지 않음
Future<(String, Duration)?> diskRead(String key) async => null;
Future<void> diskWrite(String key, String body) async {}
Future<void> diskPrune(Duration older) async {}
