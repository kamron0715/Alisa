import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart';
import 'light.dart';
import 'tv.dart';

const serverUrl = 'https://SIZNING-SERVERINGIZ.uz/chat'; // server.js manzili

void main() => runApp(const MaterialApp(home: Assistant()));

class Assistant extends StatefulWidget {
  const Assistant({super.key});
  @override
  State<Assistant> createState() => _AssistantState();
}

class _AssistantState extends State<Assistant> {
  final stt = SpeechToText();
  final tts = FlutterTts();
  final List<Map<String, String>> history = [];
  String status = "Tinglashni yoqing, keyin: Alisa, buyruq";
  bool ready = false;
  bool active = false;
  bool busy = false;
  bool awaiting = false;
  Timer? awaitTimer;

  @override
  void initState() {
    super.initState();
    tts.setLanguage('uz-UZ');
    tts.setSpeechRate(0.5);
    tts.awaitSpeakCompletion(true);
    setup();
  }

  Future<void> setup() async {
    ready = await stt.initialize(
      onStatus: (s) {
        if (s == 'done' || s == 'notListening') restartSoon();
      },
      onError: (e) => restartSoon(),
    );
    if (!ready && mounted) {
      setState(() => status = "Mikrofon ruxsati yo'q");
    }
  }

  void restartSoon() {
    Future.delayed(const Duration(milliseconds: 500), startListening);
  }

  Future<void> startListening() async {
    if (!mounted || !active || busy || !ready || stt.isListening) return;
    await stt.listen(
      localeId: 'uz_UZ',
      listenFor: const Duration(seconds: 30),
      pauseFor: const Duration(seconds: 3),
      onResult: (r) {
        if (r.finalResult) onHeard(r.recognizedWords);
      },
    );
  }

  Future<void> toggle() async {
    if (active) {
      active = false;
      await stt.stop();
      setState(() => status = "Tinglash o'chirildi");
    } else {
      active = true;
      setState(() => status = "Tinglayapman. Ayting: Alisa, ...");
      startListening();
    }
  }

  Future<void> onHeard(String raw) async {
    final t = raw.toLowerCase().trim();
    if (t.isEmpty) return;
    String cmd;
    final m = RegExp('alisa|elisa|alis').firstMatch(t);
    if (m != null) {
      cmd = t.substring(m.end).replaceFirst(RegExp(r'^[\s,.!?]+'), '');
      if (cmd.isEmpty) {
        awaiting = true;
        awaitTimer?.cancel();
        awaitTimer = Timer(const Duration(seconds: 8), () => awaiting = false);
        if (mounted) setState(() => status = "Eshitaman...");
        return;
      }
    } else if (awaiting) {
      cmd = t;
    } else {
      return;
    }
    awaiting = false;
    await run(cmd);
  }

  Future<void> run(String cmd) async {
    busy = true;
    await stt.stop();
    if (mounted) setState(() => status = cmd);
    final reply = await route(cmd);
    if (mounted) setState(() => status = reply);
    await tts.speak(reply);
    busy = false;
    restartSoon();
  }

  Future<String> route(String cmd) async {
    final t = cmd.toLowerCase();
    if (looksLikeTv(t)) {
      final r = await handleTv(t);
      if (r != null) return r;
    }
    final light = await handleLight(t);
    if (light != null) return light;
    return askServer(cmd);
  }

  Future<String> askServer(String text) async {
    history.add({'role': 'user', 'content': text});
    try {
      final res = await http.post(
        Uri.parse(serverUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'messages': history}),
      );
      final reply = jsonDecode(utf8.decode(res.bodyBytes))['reply'] as String;
      history.add({'role': 'assistant', 'content': reply});
      return reply;
    } catch (e) {
      return "Xatolik: $e";
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Yordamchi'),
        actions: [
          IconButton(
            icon: const Icon(Icons.tv),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const TvScreen())),
          ),
          IconButton(
            icon: const Icon(Icons.lightbulb),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const LightScreen())),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(status,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20)),
        ),
      ),
      floatingActionButton: FloatingActionButton.large(
        onPressed: toggle,
        child: Icon(active ? Icons.stop : Icons.mic),
      ),
    );
  }
}
