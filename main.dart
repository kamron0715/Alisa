// pubspec.yaml dependencies: speech_to_text, flutter_tts, http
// Android: AndroidManifest.xml ga RECORD_AUDIO va INTERNET ruxsatlarini qo'shing.
// iOS: Info.plist ga NSMicrophoneUsageDescription va NSSpeechRecognitionUsageDescription qo'shing.

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart';
import 'light.dart';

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
  String status = "Gapirish uchun tugmani bosing";
  bool listening = false;

  @override
  void initState() {
    super.initState();
    tts.setLanguage('uz-UZ');
    tts.setSpeechRate(0.5);
  }

  Future<void> listen() async {
    final ok = await stt.initialize();
    if (!ok) {
      setState(() => status = "Mikrofon ruxsati yo'q");
      return;
    }
    setState(() {
      listening = true;
      status = "Tinglayapman...";
    });
    await stt.listen(
      localeId: 'uz_UZ',
      onResult: (r) {
        setState(() => status = r.recognizedWords);
        if (r.finalResult) {
          setState(() => listening = false);
          ask(r.recognizedWords);
        }
      },
    );
  }

  Future<void> ask(String text) async {
    if (text.trim().isEmpty) return;
    final local = await handleLight(text);
if (local != null) {
  setState(() => status = local);
  await tts.speak(local);
  return;
}
    history.add({'role': 'user', 'content': text});
    setState(() => status = "O'ylayapman...");
    try {
      final res = await http.post(
        Uri.parse(serverUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'messages': history}),
      );
      final reply = jsonDecode(utf8.decode(res.bodyBytes))['reply'] as String;
      history.add({'role': 'assistant', 'content': reply});
      setState(() => status = reply);
      await tts.speak(reply);
    } catch (e) {
      setState(() => status = "Xatolik: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Yordamchi'),
        actions: [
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
        onPressed: listening ? stt.stop : listen,
        child: Icon(listening ? Icons.stop : Icons.mic),
      ),
    );
  }
}
