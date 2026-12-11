// pubspec.yaml ga qo'shing: flutter_blue_plus, permission_handler, shared_preferences
// AndroidManifest.xml ga qo'shing:
//   <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>
//   <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
//
// main.dart da ishlatish: AppBar actions ichiga
//   IconButton(icon: Icon(Icons.lightbulb), onPressed: () => Navigator.push(context,
//     MaterialPageRoute(builder: (_) => const LightScreen())))
// Ovozli buyruqlar uchun: LightController.I.on() / off() / color(r,g,b) / brightness(0-100)

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LightController {
  LightController._();
  static final LightController I = LightController._();

  BluetoothDevice? _dev;
  BluetoothCharacteristic? _char;

  Future<void> connect(String id) async {
    _dev = BluetoothDevice.fromId(id);
    await _dev!.connect(license: License.free, timeout: const Duration(seconds: 10));
    _char = null;
    for (final s in await _dev!.discoverServices()) {
      for (final c in s.characteristics) {
        final u = c.uuid.str128.toLowerCase();
        if (u.contains('fff3') || u.contains('ffe1')) _char = c;
      }
    }
    if (_char == null) throw "Chiroqning yozish kanali topilmadi";
  }

  Future<void> _send(List<int> bytes) async {
    if (_dev == null || !_dev!.isConnected || _char == null) {
      final id = (await SharedPreferences.getInstance()).getString('light_id');
      if (id == null) throw "Avval chiroqni tanlang";
      await connect(id);
    }
    await _char!.write(bytes,
        withoutResponse: _char!.properties.writeWithoutResponse);
  }

  // ELK-BLEDOM buyruqlari. Ishlamasa, boshqa variantni sinab ko'ramiz.
  Future<void> on() => _send([0x7e, 0x00, 0x04, 0xf0, 0x00, 0x01, 0xff, 0x00, 0xef]);
  Future<void> off() => _send([0x7e, 0x00, 0x04, 0x00, 0x00, 0x00, 0xff, 0x00, 0xef]);
  Future<void> color(int r, int g, int b) =>
      _send([0x7e, 0x00, 0x05, 0x03, r, g, b, 0x00, 0xef]);
  Future<void> brightness(int percent) =>
      _send([0x7e, 0x00, 0x01, percent.clamp(0, 100), 0x00, 0x00, 0x00, 0x00, 0xef]);
}

class LightScreen extends StatefulWidget {
  const LightScreen({super.key});
  @override
  State<LightScreen> createState() => _LightScreenState();
}

class _LightScreenState extends State<LightScreen> {
  String msg = "Qidirish uchun tugmani bosing";
  bool scanning = false;

  Future<void> scan() async {
    setState(() {
      scanning = true;
      msg = "Qidirilmoqda...";
    });
    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 8));
    if (mounted) setState(() => scanning = false);
  }

  String nameOf(ScanResult r) =>
      r.device.platformName.isNotEmpty ? r.device.platformName : r.advertisementData.advName;

  Future<void> pick(ScanResult r) async {
    try {
      await FlutterBluePlus.stopScan();
      await LightController.I.connect(r.device.remoteId.str);
      (await SharedPreferences.getInstance()).setString('light_id', r.device.remoteId.str);
      setState(() => msg = "Ulandi: ${nameOf(r)}");
    } catch (e) {
      setState(() => msg = "Ulanmadi: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chiroq')),
      body: Column(children: [
        Padding(padding: const EdgeInsets.all(12), child: Text(msg)),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          ElevatedButton(onPressed: scanning ? null : scan, child: const Text('Qidirish')),
          const SizedBox(width: 8),
          ElevatedButton(onPressed: () => LightController.I.on(), child: const Text('Yoq')),
          const SizedBox(width: 8),
          ElevatedButton(onPressed: () => LightController.I.off(), child: const Text("O'chir")),
        ]),
        Expanded(
          child: StreamBuilder<List<ScanResult>>(
            stream: FlutterBluePlus.scanResults,
            builder: (c, snap) {
              final list = (snap.data ?? []).where((r) => nameOf(r).isNotEmpty).toList()
                ..sort((a, b) {
                  int w(ScanResult r) => nameOf(r).toUpperCase().startsWith('ELK') ? 0 : 1;
                  return w(a) != w(b) ? w(a) - w(b) : b.rssi - a.rssi;
                });
              return ListView(
                children: [
                  for (final r in list)
                    ListTile(
                      title: Text(nameOf(r)),
                      subtitle: Text('${r.device.remoteId.str}  •  ${r.rssi} dBm'),
                      onTap: () => pick(r),
                    )
                ],
              );
            },
          ),
        ),
      ]),
    );
  }
}
Future<String?> handleLight(String raw) async {
  final t = raw.toLowerCase().replaceAll(RegExp("[’ʻ`‘]"), "'");
  final L = LightController.I;
  try {
    // 1. O'chirish
    if (t.contains("o'chir") || t.contains('ochir')) {
      await L.off();
      return "Chiroq o'chirildi";
    }

    // 2. Yorqinlik: "yorqinlik 50"
    final n = RegExp(r'\d+').firstMatch(t);
    if (n != null && t.contains('yorqin')) {
      await L.brightness(int.parse(n.group(0)!));
      return 'Yorqinlik ${n.group(0)} foiz';
    }

    // 3. Rang
    const colors = {
      'qizil': [255, 0, 0],
      'yashil': [0, 255, 0],
      "ko'k": [0, 0, 255],
      'zangori': [0, 180, 255],
      "to'q sariq": [255, 90, 0],
      'sariq': [255, 200, 0],
      'pushti': [255, 60, 150],
      'siyoh': [150, 0, 255],
      'binafsha': [150, 0, 255],
      'oq': [255, 255, 255],
    };
    final hasRang = t.contains('rang');
    final keys = colors.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    String? name;
    for (final k in keys) {
      if (k == 'oq' && !hasRang) continue;
      if (t.contains(k)) {
        name = k;
        break;
      }
    }
    if (name != null) {
      var r = colors[name]![0];
      var g = colors[name]![1];
      var b = colors[name]![2];
      if (t.contains('och ')) {
        r = r + ((255 - r) * 0.5).round();
        g = g + ((255 - g) * 0.5).round();
        b = b + ((255 - b) * 0.5).round();
      } else if (t.contains("to'q ") && name != "to'q sariq") {
        r = (r * 0.5).round();
        g = (g * 0.5).round();
        b = (b * 0.5).round();
      }
      await L.color(r, g, b);
      return 'Chiroq $name bo\'ldi';
    }

    // 4. Yoqish
    if (t.contains('yoq') || t.contains('chiroq')) {
      await L.on();
      return 'Chiroq yoqildi';
    }
  } catch (e) {
    return 'Chiroqda xatolik: $e';
  }
  return null;
}
