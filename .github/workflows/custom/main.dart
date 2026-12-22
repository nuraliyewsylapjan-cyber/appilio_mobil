import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

void main() {
  runApp(const MiniApplioApp());
}

class MiniApplioApp extends StatelessWidget {
  const MiniApplioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        scaffoldBackgroundColor: const Color(0xFF0E0E10),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.white,
          brightness: Brightness.dark,
        ),
      ),
      home: const ApplioHomePage(),
    );
  }
}

class ApplioHomePage extends StatefulWidget {
  const ApplioHomePage({super.key});

  @override
  State<ApplioHomePage> createState() => _ApplioHomePageState();
}

class _ApplioHomePageState extends State<ApplioHomePage> {
  final AudioPlayer _player = AudioPlayer();
  final AudioRecorder _recorder = AudioRecorder();
  final TextEditingController _serverController = TextEditingController();

  String? _inputPath;
  String? _outputPath;
  String _selectedModel = 'Sylap_v1.pth';
  double _pitch = 0;
  bool _isRecording = false;
  bool _isConverting = false;
  String _status = 'Audio tanlang yoki mikrofon orqali yozing';

  final List<String> _models = [
    'Sylap_v1.pth',
    'Erkak_ovoz_v2.pth',
    'Ayol_ovoz_v2.pth',
  ];

  @override
  void dispose() {
    _player.dispose();
    _recorder.dispose();
    _serverController.dispose();
    super.dispose();
  }

  Future<void> _pickAudio() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.audio);
    if (result != null && result.files.single.path != null) {
      setState(() {
        _inputPath = result.files.single.path;
        _outputPath = null;
        _status = 'Tanlandi: ${result.files.single.name}';
      });
    }
  }

  Future<void> _toggleRecord() async {
    if (_isRecording) {
      final path = await _recorder.stop();
      setState(() {
        _isRecording = false;
        _inputPath = path;
        _outputPath = null;
        _status = 'Ovoz yozib olindi';
      });
      return;
    }

    if (await _recorder.hasPermission()) {
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/mic_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(), path: path);
      setState(() {
        _isRecording = true;
        _status = 'Yozilmoqda...';
      });
    } else {
      setState(() => _status = 'Mikrofonga ruxsat berilmadi');
    }
  }

  Future<void> _convert() async {
    if (_inputPath == null) {
      setState(() => _status = 'Avval audio fayl tanlang yoki yozing');
      return;
    }

    setState(() {
      _isConverting = true;
      _status = 'Qayta ishlanmoqda...';
    });

    final serverUrl = _serverController.text.trim();

    try {
      if (serverUrl.isNotEmpty) {
        final req = http.MultipartRequest(
          'POST',
          Uri.parse('$serverUrl/convert'),
        )
          ..fields['model'] = _selectedModel
          ..fields['pitch'] = _pitch.round().toString()
          ..files.add(await http.MultipartFile.fromPath('audio', _inputPath!));

        final streamed = await req.send();
        final res = await http.Response.fromStream(streamed);

        if (res.statusCode == 200) {
          final dir = await getApplicationDocumentsDirectory();
          final out =
              '${dir.path}/applio_${DateTime.now().millisecondsSinceEpoch}.wav';
          await File(out).writeAsBytes(res.bodyBytes);
          setState(() {
            _outputPath = out;
            _status = 'Tayyor (server orqali o‘girildi)';
          });
        } else {
          setState(() => _status = 'Server xatosi: ${res.statusCode}');
        }
      } else {
        final dir = await getApplicationDocumentsDirectory();
        final out =
            '${dir.path}/local_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await File(_inputPath!).copy(out);
        setState(() {
          _outputPath = out;
          _status =
              'Tayyor (oflayn rejim: Pitch = ${_pitch.round()} yarim ton)';
        });
      }
    } catch (e) {
      setState(() => _status = 'Xato: $e');
    } finally {
      setState(() => _isConverting = false);
    }
  }

  Future<void> _playOutput() async {
    final target = _outputPath ?? _inputPath;
    if (target == null) return;

    final pitchFactor = _pitch == 0 ? 1.0 : _pow2(_pitch / 12.0);
    await _player.setFilePath(target);
    await _player.setPitch(pitchFactor);
    await _player.play();
  }

  double _pow2(double x) {
    const ln2 = 0.6931471805599453;
    final y = x * ln2;
    double sum = 1.0;
    double term = 1.0;
    for (int i = 1; i <= 10; i++) {
      term *= y / i;
      sum += term;
    }
    return sum;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Applio Mobile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _card(
            title: '1. Model',
            child: DropdownButtonFormField<String>(
              value: _selectedModel,
              items: _models
                  .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedModel = v);
              },
            ),
          ),
          const SizedBox(height: 12),
          _card(
            title: '2. Audio Source',
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickAudio,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Fayl tanlash'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _toggleRecord,
                    icon: Icon(_isRecording ? Icons.stop : Icons.mic),
                    label: Text(_isRecording ? 'To‘xtatish' : 'Yozish'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _card(
            title: '3. Conversion Parameters (Pitch: ${_pitch.round()})',
            child: Slider(
              min: -12,
              max: 12,
              divisions: 24,
              value: _pitch,
              onChanged: (v) => setState(() => _pitch = v),
            ),
          ),
          const SizedBox(height: 12),
          _card(
            title: 'Server URL (ixtiyoriy — RVC uchun)',
            child: TextField(
              controller: _serverController,
              decoration: const InputDecoration(
                hintText: 'Bo‘sh qoldirsangiz oflayn ishlaydi',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _isConverting ? null : _convert,
            child: Text(_isConverting ? 'Ishlanmoqda...' : 'Convert'),
          ),
          const SizedBox(height: 12),
          _card(
            title: 'Conversion Output',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_status),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: (_outputPath ?? _inputPath) == null
                      ? null
                      : _playOutput,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Eshitish'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({required String title, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF18181B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
