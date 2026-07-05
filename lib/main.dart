import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

void main() {
  runApp(const MorseApp());
}

class MorseApp extends StatelessWidget {
  const MorseApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Morse Decoder',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        brightness: Brightness.light,
      ),
      home: const MorseScreen(),
    );
  }
}

class MorseScreen extends StatefulWidget {
  const MorseScreen({Key? key}) : super(key: key);

  @override
  State<MorseScreen> createState() => _MorseScreenState();
}

class _MorseScreenState extends State<MorseScreen> {
  String _receivedMorseLog = ""; // 送られてきたモールス信号そのままの履歴
  String _currentMorseWord = ""; // 現在組み立て中のモールス信号（例: "・ー"）
  String _translatedText = "";   // 翻訳された英語（アルファベット）のテキスト
  
  BluetoothDevice? _targetDevice;
  StreamSubscription? _scanSubscription;

  final String targetDeviceName = "MorseXIAO"; 
  final Guid serviceUuid = Guid("4fafc201-1fb5-459e-8fcc-c5c9c331914b");
  final Guid charUuid = Guid("beb5483e-36e1-4688-b7f5-ea07361b26a8");

  // モールス信号からアルファベットへの変換辞書
  final Map<String, String> _morseDictionary = {
    "・ー": "A", "ー・・・": "B", "ー・ー・": "C", "ー・・": "D", "・": "E",
    "・・ー・": "F", "ーー・": "G", "・・・・": "H", "・・": "I", "・ーーー": "J",
    "ー・ー": "K", "・ー・・": "L", "ーー": "M", "ー・": "N", "ーーー": "O",
    "・ーー・": "P", "ーー・ー": "Q", "・ー・": "R", "・・・": "S", "ー": "T",
    "・・ー": "U", "・・・ー": "V", "・ーー": "W", "ー・・ー": "X", "ー・ーー": "Y",
    "ーー・・": "Z",
    "・ーーーー": "1", "・・ーーー": "2", "・・・ーー": "3", "・・・・ー": "4", 
    "・・・・・": "5", // ★ ここを修正（"ーーーーー" から "・・・・・" に変更）
    "ー・・・・": "6", "ーー・・・": "7", "ーーー・・": "8", "ーーーー・": "9", "ーーーーー": "0"
  };

  @override
  void initState() {
    super.initState();
    _startScan();
  }

  void _startScan() async {
    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 10));
    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      for (ScanResult r in results) {
        if (r.device.platformName == targetDeviceName) {
          FlutterBluePlus.stopScan();
          _connectToDevice(r.device);
          break;
        }
      }
    });
  }

  Future<void> _connectToDevice(BluetoothDevice device) async {
    setState(() => _targetDevice = device);
    await device.connect(license: License.free);

    List<BluetoothService> services = await device.discoverServices();
    for (BluetoothService service in services) {
      if (service.uuid == serviceUuid) {
        for (BluetoothCharacteristic characteristic in service.characteristics) {
          if (characteristic.uuid == charUuid) {
            await characteristic.setNotifyValue(true);
            characteristic.onValueReceived.listen((value) {
              String receivedStr = utf8.decode(value);
              _handleIncomingData(receivedStr);
            });
          }
        }
      }
    }
  }

  // 受信したデータ（・、ー、空白）を処理するロジック
  void _handleIncomingData(String data) {
    setState(() {
      _receivedMorseLog += data; // 履歴用にそのまま追加

      if (data == "・" || data == "ー") {
        // トン・ツーなら、現在入力中の文字として組み立てる
        _currentMorseWord += data;
      } else if (data == " ") {
        // 空白（1秒無入力）が来たら、現在の文字を翻訳して確定させる
        if (_currentMorseWord.isNotEmpty) {
          // 辞書にあればアルファベットに変換、なければ「?」
          String letter = _morseDictionary[_currentMorseWord] ?? "?";
          _translatedText += letter;
          _currentMorseWord = ""; // 次の文字のためにリセット
        } else {
          // すでに文字が確定している状態でさらに空白が来たら、単語の区切り（スペース）を入れる
          if (_translatedText.isNotEmpty && !_translatedText.endsWith(" ")) {
            _translatedText += " ";
          }
        }
      }
    });
  }

  // 画面クリア処理
  void _clearAll() {
    setState(() {
      _receivedMorseLog = "";
      _currentMorseWord = "";
      _translatedText = "";
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('モールス信号 翻訳アプリ')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        key: const Key('main_padding'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 接続状態表示
            Text(
              _targetDevice != null ? "ESP32に接続中 🟢" : "スキャン中... 🔍",
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 30),

            // 【1】モールス信号のリアルタイム入力状態・履歴
            const Text("🟢 受信モールス信号", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
            Container(
              margin: const EdgeInsets.only(top: 8, bottom: 24),
              padding: const EdgeInsets.all(16),
              constraints: const BoxConstraints(minHeight: 80),
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _receivedMorseLog.isEmpty ? "（ここに・ーが表示されます）" : _receivedMorseLog,
                style: const TextStyle(fontSize: 20, letterSpacing: 1.5, fontFamily: 'monospace'),
              ),
            ),

            // 【2】翻訳された英語（アルファベット）の表示
            const Text("🔤 翻訳されたテキスト (英語)", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)),
            Expanded(
              child: Container(
                margin: const EdgeInsets.only(top: 8, bottom: 24),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.blue.shade200, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SingleChildScrollView(
                  child: Text(
                    _translatedText.isEmpty ? "TRANSLATION" : _translatedText,
                    style: TextStyle(
                      fontSize: 32, 
                      fontWeight: FontWeight.bold, 
                      color: _translatedText.isEmpty ? Colors.grey[400] : Colors.black
                    ),
                  ),
                ),
              ),
            ),

            // クリアボタン
            ElevatedButton.icon(
              onPressed: _clearAll,
              icon: const Icon(Icons.delete),
              label: const Text("データをクリア", style: TextStyle(fontSize: 18)),
              style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 12)),
            )
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _scanSubscription?.cancel();
    _targetDevice?.disconnect();
    super.dispose();
  }
}