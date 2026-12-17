// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

final Set<String> _made = {};

class Bus3dView extends StatelessWidget {
  final String url;
  const Bus3dView({super.key, required this.url});
  @override
  Widget build(BuildContext context) {
    final id = 'bus3d-${url.hashCode}';
    if (_made.add(id)) {
      ui_web.platformViewRegistry.registerViewFactory(id, (int _) {
        final f = html.IFrameElement()
          ..src = url
          ..style.border = '0'
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.pointerEvents = 'none'; // 누르기는 위에 덮인 「크게 보기」가 받음
        return f;
      });
    }
    return IgnorePointer(child: HtmlElementView(viewType: id));
  }
}
