import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Журнал ядра: последние строки, копирование одной кнопкой.
class LogPage extends StatefulWidget {
  const LogPage({super.key, required this.path});
  final String path;

  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  String _text = '';
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _read();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _read());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _read() {
    final f = File(widget.path);
    final s = f.existsSync() ? f.readAsStringSync() : '';
    final lines = s.trimRight().split('\n');
    final tail = lines.length <= 300 ? lines : lines.sublist(lines.length - 300);
    if (mounted) setState(() => _text = tail.map(_short).join('\n'));
  }

  /// time="2026-12-14T19:53:10.18+05:00" level=info msg="…" → 19:53:10 INFO …
  static String _short(String line) {
    final m = RegExp(r'time="[^T]*T(\d\d:\d\d:\d\d)[^"]*"\s+level=(\w+)\s+msg="(.*)"$').firstMatch(line);
    if (m == null) return line;
    final msg = m.group(3)!.replaceAll(r'\"', '"');
    return '${m.group(1)} ${m.group(2)!.toUpperCase().padRight(5)} $msg';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Журнал', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: 'Скопировать',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _text));
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('Журнал скопирован')));
              }
            },
          ),
        ],
      ),
      body: _text.isEmpty
          ? const Center(child: Text('Журнал пуст', style: TextStyle(color: Fx.muted)))
          : ListView(
              reverse: true,
              padding: const EdgeInsets.all(16),
              children: [
                SelectableText(
                  _text,
                  style: const TextStyle(
                      fontFamily: 'monospace', fontSize: 11.5, height: 1.45, color: Fx.text),
                ),
              ],
            ),
    );
  }
}
