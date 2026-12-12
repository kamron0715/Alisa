import 'package:androidtv_direct/androidtv_direct.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp("[’ʻ`‘]"), "'");

bool _hasTv(String t) =>
    t.contains('televiz') || RegExp(r'\b(tv|tivi|teve)\b').hasMatch(t);

bool looksLikeTv(String raw) {
  final t = _norm(raw);
  return _hasTv(t) ||
      t.contains('ovoz') ||
      t.contains('youtube') ||
      t.contains('yutub') ||
      t.contains('you tube') ||
      t.contains('kanal') ||
      t.contains('play market') ||
      t.contains('bosh ekran');
}

class TvController {
  TvController._();
  static final TvController I = TvController._();

  TvClientIdentity? _identity;
  TvPairing? _pairing;

  Future<TvClientIdentity> _id() async {
    if (_identity != null) return _identity!;
    final p = await SharedPreferences.getInstance();
    final pem = p.getString('tv_identity');
    if (pem != null) {
      _identity = await TvClientIdentity.fromPem(pem);
    } else {
      final fresh = await TvClientIdentity.generate(now: DateTime.now());
      await p.setString('tv_identity', fresh.toPem());
      _identity = fresh;
    }
    return _identity!;
  }

  Future<void> startPairing(String host) async {
    _pairing = await TvPairing.start(host.trim(),
        identity: await _id(), clientName: 'Alisa');
  }

  Future<void> finishPairing(String host, String code) async {
    if (_pairing == null) throw 'Avval kod yuboring';
    final result = await _pairing!.finish(code.trim());
    final p = await SharedPreferences.getInstance();
    await p.setString('tv_host', host.trim());
    await p.setString('tv_fingerprint', result.fingerprint);
  }

  Future<void> _run(Future<void> Function(TvRemote r) action) async {
    final p = await SharedPreferences.getInstance();
    final host = p.getString('tv_host');
    final fp = p.getString('tv_fingerprint');
    if (host == null || fp == null) throw 'Televizor hali juftlanmagan';
    final r = await TvRemote.connect(host, identity: await _id(), fingerprint: fp);
    try {
      await action(r);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    } finally {
      await r.close();
    }
  }

  Future<void> press(List<TvKey> keys) => _run((r) async {
        for (final k in keys) {
          r.press(k);
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
      });

  Future<void> link(String url) => _run((r) async {
        r.openLink(url);
      });
}

Future<String?> handleTv(String raw) async {
  final t = _norm(raw);
  final tv = TvController.I;
  try {
    if (t.contains('youtube') || t.contains('yutub') || t.contains('you tube')) {
      await tv.link('https://www.youtube.com');
      return 'YouTube ochildi';
    }
    if (t.contains('play market') || t.contains('google play') || t.contains('plei')) {
      await tv.link('https://play.google.com/store/apps');
      return 'Google Play ochildi';
    }
    if (t.contains('bosh ekran') || t.contains('home')) {
      await tv.press([TvKey.home]);
      return 'Bosh ekran';
    }
    if (t.contains('orqaga')) {
      await tv.press([TvKey.back]);
      return 'Orqaga';
    }
    if (t.contains('ovoz')) {
      if (t.contains('balandlat') || t.contains("ko'tar") ||
          t.contains('oshir') || t.contains('baland')) {
        await tv.press([TvKey.volumeUp, TvKey.volumeUp, TvKey.volumeUp]);
        return 'Ovoz balandlashdi';
      }
      if (t.contains('pasaytir') || t.contains('pasay') ||
          t.contains('kamaytir') || t.contains('past')) {
        await tv.press([TvKey.volumeDown, TvKey.volumeDown, TvKey.volumeDown]);
        return 'Ovoz pasaydi';
      }
      if (t.contains("o'chir") || t.contains('ochir') || t.contains('ovozsiz')) {
        await tv.press([TvKey.volumeMute]);
        return "Ovoz o'chirildi";
      }
    }
    if (t.contains('kanal')) {
      if (t.contains('keyingi')) {
        await tv.press([TvKey.channelUp]);
        return 'Keyingi kanal';
      }
      if (t.contains('oldingi')) {
        await tv.press([TvKey.channelDown]);
        return 'Oldingi kanal';
      }
    }
    if (t.contains('pauza') || t.contains("to'xtat") || t.contains('davom')) {
      await tv.press([TvKey.mediaPlayPause]);
      return 'Bajarildi';
    }
    if (_hasTv(t)) {
      if (t.contains("o'chir") || t.contains('ochir')) {
        await tv.press([TvKey.power]);
        return "Televizor o'chirildi";
      }
      if (t.contains('yoq')) {
        await tv.press([TvKey.wakeup]);
        return 'Televizor yoqildi';
      }
    }
  } catch (e) {
    return 'Televizorda xatolik: $e';
  }
  return null;
}

class TvScreen extends StatefulWidget {
  const TvScreen({super.key});
  @override
  State<TvScreen> createState() => _TvScreenState();
}

class _TvScreenState extends State<TvScreen> {
  final host = TextEditingController();
  final code = TextEditingController();
  String msg = 'Televizor IP manzilini yozing';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      host.text = p.getString('tv_host') ?? '';
    });
  }

  Future<void> sendCode() async {
    setState(() => msg = 'Ulanyapman...');
    try {
      await TvController.I.startPairing(host.text);
      setState(() => msg = 'Televizor ekranidagi kodni pastga yozing');
    } catch (e) {
      setState(() => msg = 'Xatolik: $e');
    }
  }

  Future<void> confirm() async {
    try {
      await TvController.I.finishPairing(host.text, code.text);
      setState(() => msg = 'Juftlandi. Endi ovozdan boshqarsa bo\'ladi');
    } catch (e) {
      setState(() => msg = 'Xatolik: $e');
    }
  }

  Future<void> test() async {
    final r = await handleTv('televizor ovozni balandlat');
    setState(() => msg = r ?? 'Javob yo\'q');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Televizor')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Text(msg),
          const SizedBox(height: 12),
          TextField(
            controller: host,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'IP manzil, masalan 192.168.1.30'),
          ),
          const SizedBox(height: 8),
          ElevatedButton(onPressed: sendCode, child: const Text('Kod yuborish')),
          TextField(
            controller: code,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Televizordagi kod'),
          ),
          const SizedBox(height: 8),
          ElevatedButton(onPressed: confirm, child: const Text('Tasdiqlash')),
          ElevatedButton(onPressed: test, child: const Text('Sinab ko\'rish: ovoz balandlat')),
        ]),
      ),
    );
  }
}
