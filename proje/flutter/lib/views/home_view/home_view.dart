import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:camera/camera.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:trans_bridge/app/router.dart';
import 'package:trans_bridge/main.dart';
import 'package:collection/collection.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

class HomeView extends StatefulWidget {
  const HomeView({super.key});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  // Kamera ve işaret dili
  CameraController? _cameraController;
  bool _isCameraInitialized = false;
  bool _isSignLanguageMode = true;
  bool _isProcessingFrame = false;
  Timer? _timer;
  String _detectedText = ''; 
  String? _animationUrl; 
  final AudioPlayer _audioPlayer = AudioPlayer();
 String? _sceneGlbUrl; // Tek dosya olarak birleşmiş animasyon
  // Konuşma -> İşaret modu
  String _spokenText = '';
  String _avatarSignText = 'Avatar burada işaret dilini gösterecek...';
  List<dynamic> _animationList = [];
  int _currentAnimationIndex = 0;

  // Ses kaydı
 final _recorder = AudioRecorder();
  String? _audioFilePath;
  bool _isRecording = false;

  final String _backendUrl = 'http://127.0.0.1:5000';

  @override
  void initState() {
    super.initState();
    _initRecorder();
    _initializeCamera();
  }

  // Mikrofon izni
  Future<void> _initRecorder() async {
    final status = await Permission.microphone.request();
    if (status.isGranted) {
      debugPrint("🎙️ Mikrofon başarıyla açıldı!");
    } else {
      debugPrint("❌ Mikrofon izni verilmedi!");
      if (!mounted) return;
      setState(() {
        _spokenText = "Mikrofon izni gerekli!";
      });
    }
  }
// Kamera başlatma ve akışını yönetme
  Future<void> _initializeCamera() async {
    if (cameras.isEmpty) {
      debugPrint('Kamera bulunamadı.');
      return;
    }

    // Ön kamerayı bulmaya çalış
    final frontCamera = cameras.firstWhereOrNull(
      (camera) => camera.lensDirection == CameraLensDirection.front,
    );

    // Eğer ön kamera bulunamazsa, kullanıcıya bilgi ver ve işlemi durdur
    if (frontCamera == null) {
      debugPrint('Hata: Ön kamera bulunamadı. Lütfen ön kamerası olan bir cihazda deneyin.');
      return;
    }

    // Ön kamera bulundu, başlatma işlemine devam et
    _cameraController = CameraController(
      frontCamera,
      ResolutionPreset.medium,
      enableAudio: false,
    );

    try {
      await _cameraController!.initialize();
      if (!mounted) return;

      setState(() {
        _isCameraInitialized = true;
      });
      
      // Kamera başarılı bir şekilde başlatıldığında akışı başlat
      _startImageStreaming();
    } catch (e) {
      debugPrint('Kamera başlatılamadı: $e');
    }
  }
  
 


   // İşaret dili akışını başlatma
  void _startImageStreaming() {
    if (_isSignLanguageMode) {
      _timer?.cancel(); // Mevcut timer'ı durdur
      _timer = Timer.periodic(const Duration(milliseconds: 500), (timer) async {
        if (_isProcessingFrame || !_isCameraInitialized || _cameraController == null || !_cameraController!.value.isInitialized) {
          return;
        }
        _isProcessingFrame = true;
        try {
          final image = await _cameraController!.takePicture();
          final bytes = await image.readAsBytes();
          final base64Image = base64Encode(bytes);
          await _sendFrameToBackend(base64Image);
        } on CameraException catch (e) {
          debugPrint("takePicture hatası: $e");
        } finally {
          _isProcessingFrame = false;
        }
      });
    }
  }

  // Kareleri backend'e gönderme
  Future<void> _sendFrameToBackend(String base64Image) async {
    try {
      final response = await http.post(
        Uri.parse('http://127.0.0.1:5000/process_frame'),
        headers: {'Content-Type': 'application/json; charset=UTF-8'},
        body: jsonEncode({'image': base64Image}),
      );

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        setState(() {
          _detectedText = data['detected_text'] ?? 'Algılanan metin yok.';
        });
        if (data['audio_base64'] != null && _isSignLanguageMode) {
          _playAudio(data['audio_base64']);
        }
      } else {
        setState(() {
          _detectedText = 'API Hatası: ${response.statusCode} - ${response.body}';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _detectedText = 'Bağlantı hatası: ${e.toString()}';
      });
    }
  }

// Sesi oynatma (base64'ten)
  Future<void> _playAudio(String base64String) async {
    try {
      final Uint8List audioBytes = base64Decode(base64String);
      await _audioPlayer.play(BytesSource(audioBytes));
    } catch (e) {
      debugPrint('Ses oynatma hatası: $e');
    }
  }


// Ses kaydını başlat
Future<void> _startRecording() async {
    final dir = await getTemporaryDirectory();
    _audioFilePath = '${dir.path}/audio.wav';
    if (await _recorder.hasPermission()) {
      await _recorder.start(
        RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          bitRate: 16000,
        ),
        path: _audioFilePath!,
      );
      setState(() {
        _isRecording = true;
        _spokenText = 'Dinliyorum...';
      });
    }
  }

Future<void> _stopRecordingAndSend() async {
    final path = await _recorder.stop();
    setState(() => _isRecording = false);

    if (path != null) {
      final audioFile = File(path);
      if (await audioFile.exists() && await audioFile.length() > 0) {
        await _sendToServer(audioFile);
      } else {
        setState(() => _spokenText = 'Ses dosyası boş!');
      }
    }
  }

   Future<void> _sendToServer(File audioFile) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$_backendUrl/process_audio'),
      );
      request.files.add(await http.MultipartFile.fromPath('audio', audioFile.path));
      final response = await request.send();
      final respStr = await response.stream.bytesToString();
      final decoded = jsonDecode(respStr);

      if (response.statusCode == 200) {
        final text = decoded['text'] ?? '';
        final animations = decoded['animations'] ?? [];
        setState(() {
          _spokenText = text;
        });

        // Eğer backend scene.glb oluşturduysa onu al
        final scenePath = '$_backendUrl/animations/scene.glb';
        setState(() {
          _sceneGlbUrl = scenePath;
        });
      } else {
        setState(() => _spokenText = "Sunucu hatası: ${response.statusCode}");
      }
    } catch (e) {
      setState(() => _spokenText = "Bağlantı hatası: $e");
    }
  }



  
  @override
  void dispose() {
    _timer?.cancel();
    _cameraController?.dispose();
    _audioPlayer.dispose();
    _recorder.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        color: const Color(0xFF6E21B5),
        child: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 8),
              _buildModeSwitch(),
              const SizedBox(height: 8),
              _buildMainCard(),
              const SizedBox(height: 16),
              _buildChatBotButton(context),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeSwitch() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text('SES → İŞARET DİLİ', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
        const SizedBox(width: 16),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(25),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
          child: Switch(
            value: _isSignLanguageMode,
            onChanged: (val) {
              setState(() {
                _isSignLanguageMode = val;
                if (_isSignLanguageMode) {
                  _startImageStreaming();
                  _spokenText = '';
                  _avatarSignText = 'Avatar burada işaret dilini gösterecek...';
                  _isRecording = false;
                } else {
                  _timer?.cancel();
                  _detectedText = '';
                  _audioPlayer.stop();
                }
              });
            },
            activeColor: const Color(0xFF6E21B5),
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: Colors.white,
          ),
        ),
        const SizedBox(width: 16),
        const Text('İŞARET DİLİ → SES', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
      ],
    );
  }

  Widget _buildMainCard() {
    return Center(
      child: Container(
        width: 365,
        padding: const EdgeInsets.all(16.0),
        decoration: BoxDecoration(
          color: const Color(0xFF232B36),
          borderRadius: BorderRadius.circular(24),
        ),
        child: _isSignLanguageMode ? _buildSignLanguageView() : _buildSpeechView(),
      ),
    );
  }

  Widget _buildSignLanguageView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.camera_alt, color: Colors.red),
            SizedBox(width: 8),
            Text('KAMERA', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          height: 250,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.black),
          ),
          child: _isCameraInitialized && _cameraController!.value.isInitialized
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: AspectRatio(
                    aspectRatio: _cameraController!.value.aspectRatio,
                    child: CameraPreview(_cameraController!),
                  ),
                )
              : const Center(child: CircularProgressIndicator(color: Color(0xFF6E21B5))),
        ),
        const SizedBox(height: 20),
        const Text('ALGILANAN METİN', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white)),
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(10),
          constraints: const BoxConstraints(minHeight: 80, maxHeight: 120),
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.black),
          ),
          child: SingleChildScrollView(
            child: Text(_detectedText, style: const TextStyle(fontSize: 16, color: Colors.black)),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              icon: const Icon(Icons.play_arrow),
              iconSize: 40,
              color: Colors.black,
              style: IconButton.styleFrom(backgroundColor: Colors.white, shape: const CircleBorder()),
              onPressed: () {},
            ),
            IconButton(
              icon: const Icon(Icons.stop),
              iconSize: 40,
              color: Colors.black,
              style: IconButton.styleFrom(backgroundColor: Colors.white, shape: const CircleBorder()),
              onPressed: () => _audioPlayer.stop(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSpeechView() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(_isRecording ? Icons.mic : Icons.mic_none, size: 80, color: _isRecording ? Colors.red : Colors.white),
          onPressed: () async {
            if (_isRecording) {
              await _stopRecordingAndSend();
            } else {
              await _startRecording();
            }
          },
        ),
        const SizedBox(height: 20),
        _buildTextDisplay('KONUŞULAN METİN', _spokenText),
        const SizedBox(height: 20),
        _buildTextDisplay('AVATAR İŞARET DİLİ', _animationUrl != null ? '' : _avatarSignText, height: 180, child: _sceneGlbUrl != null
           
          
            ? ModelViewer(
                src: _sceneGlbUrl!,
                alt: "birleşmiş animasyon.",
                ar: false,
                autoRotate: false,
                cameraControls: true,
                autoPlay: true,
                shadowIntensity: 1,
                disableZoom: false,
              )
            : null),
      ],
    );
  }

  Widget _buildTextDisplay(String title, String text, {double? height, Widget? child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white)),
        const SizedBox(height: 10),
        Container(
          height: height,
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.black),
          ),
          child: child ?? SingleChildScrollView(child: Text(text, style: const TextStyle(fontSize: 16, color: Colors.black))),
        ),
      ],
    );
  }

  Widget _buildChatBotButton(BuildContext context) {
    return Center(
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF6E21B5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
        ),
        onPressed: () => context.go(AppRoutes.livesupport),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.chat_bubble_outline, size: 20, color: Color(0xFF6E21B5)),
            SizedBox(width: 8),
            Text('Chat Bot', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF6E21B5))),
          ],
        ),
      ),
    );
  }
}
