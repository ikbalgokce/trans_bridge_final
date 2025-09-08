import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class SpeechToTextPage extends StatefulWidget {
  @override
  _SpeechToTextPageState createState() => _SpeechToTextPageState();
}

class _SpeechToTextPageState extends State<SpeechToTextPage> {
  String _spokenText = '';
  bool _isRecording = false;
  late final RecordPlatform _recorder;
  String? _audioFilePath;

  @override
  void initState() {
    super.initState();
    _initRecorder();
  }

  Future<void> _initRecorder() async {
    final hasPermission = await _recorder.hasPermission('main');
    if (!hasPermission) {
      setState(() {
        _spokenText = 'Mikrofon izni verilmedi!';
      });
    }
  }

  Future<void> _startRecording() async {
  try {
    final dir = await getTemporaryDirectory();
    _audioFilePath = '${dir.path}/audio.wav';

    final config = RecordConfig(
      encoder: AudioEncoder.wav,
      sampleRate: 16000,
      bitRate: 16000,
    );

    if (await _recorder.hasPermission('main')) {
      await _recorder.start('main', config, path: _audioFilePath!);

      setState(() {
        _isRecording = true;
        _spokenText = 'Dinliyorum...';
      });
    } else {
      setState(() {
        _spokenText = 'Ses dosyası yolu oluşturulamadı.';
      });
    }
  } catch (e) {
    setState(() {
      _spokenText = 'Kayıt başlatılamadı: $e';
    });
  }
}


  Future<void> _stopRecordingAndSend() async {
    try {
      //final path = await _recorder.stop('main');

      setState(() {
        _isRecording = false;
        _spokenText = 'Ses kaydı durduruldu. Gönderiliyor...';
      });

      if (_audioFilePath != null) {
        final audioFile = File(_audioFilePath!);
        if (await audioFile.exists()) {
          await _sendToServer(audioFile);
        } else {
          setState(() {
            _spokenText = 'Ses dosyası bulunamadı.';
          });
        }
      }
    } catch (e) {
      setState(() {
        _spokenText = 'Kayıt durdurulamadı: $e';
      });
    }
  }

  Future<void> _sendToServer(File audioFile) async {
    setState(() {
      _spokenText = "Sunucuya ses dosyası gönderiliyor...";
    });

    try {
      var request = http.MultipartRequest(
        'POST',
        Uri.parse('http://192.168.1.11:5000/process_audio'), // IP'yi kendi backend IP'nizle güncelleyin
      );

      request.files.add(await http.MultipartFile.fromPath('audio', audioFile.path));

      var response = await request.send();

      if (response.statusCode == 200) {
        final respStr = await response.stream.bytesToString();
        final decoded = jsonDecode(respStr);
        final spokenTextResult = decoded['text'] ?? 'Metin alınamadı.';
        setState(() {
          _spokenText = spokenTextResult;
        });
      } else {
        setState(() {
          _spokenText = "Hata oluştu! (${response.statusCode})";
        });
      }
    } catch (e) {
      setState(() {
        _spokenText = "Bağlantı hatası: $e";
      });
    }
  }

  @override
  void dispose() {
    // _recorder.dispose(); // Eğer dispose destekliyorsa açılabilir
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Konuşmayı Metne Çevir')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_spokenText),
            SizedBox(height: 20),
            _isRecording
                ? ElevatedButton(
                    onPressed: _stopRecordingAndSend,
                    child: Text('Kaydı Durdur ve Gönder'),
                  )
                : ElevatedButton(
                    onPressed: _startRecording,
                    child: Text('Kaydı Başlat'),
                  ),
          ],
        ),
      ),
    );
  }
}






















