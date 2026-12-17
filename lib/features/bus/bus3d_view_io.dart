import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class Bus3dView extends StatefulWidget {
  final String url;
  const Bus3dView({super.key, required this.url});
  @override
  State<Bus3dView> createState() => _Bus3dViewState();
}

class _Bus3dViewState extends State<Bus3dView> {
  late final WebViewController _c = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setBackgroundColor(const Color(0xFFEEEFEB))
    ..loadRequest(Uri.parse(widget.url));
  @override
  Widget build(BuildContext context) => IgnorePointer(child: WebViewWidget(controller: _c));
}
