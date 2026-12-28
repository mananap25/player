import 'dart:io';

import 'package:chewie/chewie.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'settings.dart';
import 'subtitles.dart';
import 'whisper_service.dart';

// ===== ألوان التطبيق: أسود داكن + أزرق (الأساسي) + أحمر (الثانوي) =====
class AppColors {
  static const black = Color(0xFF0A0A0F); // خلفية سوداء داكنة
  static const panel = Color(0xFF14141C); // خلفية البطاقات
  static const blue = Color(0xFF1E90FF); // أزرق — اللون الأساسي
  static const blueDark = Color(0xFF1565C0);
  static const red = Color(0xFFE50914); // أحمر — اللون الثانوي
  static const redDark = Color(0xFFB00610);
  static const text = Colors.white;
  static const muted = Color(0xFF9AA3B2);
}

void main() {
  runApp(const PlayerApp());
}

class PlayerApp extends StatelessWidget {
  const PlayerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Player',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: AppColors.black,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.blue, // أزرق أساسي
          secondary: AppColors.red, // أحمر ثانوي
          surface: AppColors.panel,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0B0B12),
          centerTitle: true,
          foregroundColor: Colors.white,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.blue,
            foregroundColor: Colors.white,
          ),
        ),
        sliderTheme: const SliderThemeData(
          activeTrackColor: AppColors.blue,
          thumbColor: AppColors.blue,
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

/// الشاشة الرئيسية: اختار فيلم من جهازك.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _settings = AppSettings();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _settings.load().then((_) => setState(() => _loading = false));
  }

  Future<void> _pickVideo() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.video,
      allowMultiple: false,
    );
    if (result == null || result.files.single.path == null) return;
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          videoFile: File(result.files.single.path!),
          settings: _settings,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🎬 Player',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings, color: AppColors.blue),
            tooltip: 'الإعدادات',
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => SettingsScreen(settings: _settings)),
              );
              setState(() {});
            },
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.blue))
          : Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  const Icon(Icons.movie, size: 90, color: AppColors.blue),
                  const SizedBox(height: 16),
                  const Text(
                    'شغّل أي فيلم من موبايلك\nولو مفيهوش ترجمة، التطبيق يعملهالك',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, height: 1.8),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton.icon(
                    onPressed: _pickVideo,
                    icon: const Icon(Icons.folder_open),
                    label: const Text('📂 اختار فيلم من الجهاز',
                        style: TextStyle(fontSize: 18)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.blue,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_settings.apiKey.isEmpty)
                    const Card(
                      color: AppColors.panel,
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          '⚠️ عشان زر "اعمل ترجمة" يشتغل، حط مفتاح OpenAI في الإعدادات الأول. من غيره تقدر تشغل الأفلام وتحمّل ملف ترجمة .srt عادي.',
                          textAlign: TextAlign.center,
                          style: TextStyle(height: 1.7),
                        ),
                      ),
                    ),
                  const Spacer(),
                  const Text(
                    'الترجمة التلقائية مش لحظية: الصوت بيتبعت لـ Whisper على أجزاء وبيتترجم، فبتاخد وقت قبل ما تظهر. المايك مش بيسمع صوت الفيلم.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: AppColors.muted, fontSize: 13, height: 1.7),
                  ),
                ],
              ),
            ),
    );
  }
}

/// شاشة التشغيل: فيديو + ترجمة + زر توليد الترجمة.
class PlayerScreen extends StatefulWidget {
  final File videoFile;
  final AppSettings settings;

  const PlayerScreen(
      {super.key, required this.videoFile, required this.settings});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  VideoPlayerController? _video;
  ChewieController? _chewie;
  List<SubtitleLine> _subs = [];
  String? _currentSub;
  String _status = '';
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    _initPlayer();
    _loadSidecarSrt();
  }

  Future<void> _initPlayer() async {
    final controller = VideoPlayerController.file(widget.videoFile);
    await controller.initialize();
    final chewie = ChewieController(
      videoPlayerController: controller,
      autoPlay: true,
      allowFullScreen: true,
      allowMuting: true,
      showControls: true,
      materialProgressColors: ChewieProgressColors(
        playedColor: AppColors.blue,
        handleColor: AppColors.blue,
        backgroundColor: Colors.white24,
        bufferedColor: Colors.white38,
      ),
    );
    controller.addListener(_onPosition);
    if (mounted) {
      setState(() {
        _video = controller;
        _chewie = chewie;
      });
    }
  }

  void _onPosition() {
    final v = _video;
    if (v == null || !v.value.isInitialized) return;
    final text = subtitleAt(_subs, v.value.position);
    if (text != _currentSub) setState(() => _currentSub = text);
  }

  String get _srtPath {
    final p = widget.videoFile.path;
    return p.replaceAll(RegExp(r'\.[^.]+$'), '.srt');
  }

  Future<void> _loadSidecarSrt() async {
    final f = File(_srtPath);
    if (await f.exists()) {
      final lines = parseSrt(await f.readAsString());
      if (mounted) {
        setState(() {
          _subs = lines;
          _status = 'تم تحميل الترجمة من ملف .srt ✅';
        });
      }
    }
  }

  Future<void> _generateSubtitles() async {
    if (widget.settings.apiKey.isEmpty) {
      setState(() => _status = 'حط مفتاح OpenAI في الإعدادات الأول ⚠️');
      return;
    }
    setState(() {
      _generating = true;
      _status =
          '⏳ بيبعت الفيلم لـ Whisper... دي ممكن تاخد دقايق على حسب حجم الفيلم';
    });
    try {
      final service = WhisperService();
      final size = await widget.videoFile.length();
      if (size > WhisperService.maxBytes) {
        throw Exception(
            'حجم الفيلم أكبر من 25 ميجا — Whisper مش بيقبل أكتر من كده في طلب واحد.');
      }
      var text = await service.translateFile(
        file: widget.videoFile,
        apiKey: widget.settings.apiKey,
        targetLanguage: widget.settings.targetLanguage,
      );
      // ترجمة Whisper الرسمية بترجّع إنجليزي؛ لو الهدف لغة تانية نترجم النص.
      if (widget.settings.targetLanguage != 'en') {
        setState(() => _status =
            '⏳ بيترجم النص لـ ${widget.settings.targetLanguageName}...');
        text = await service.translateText(
          text: text,
          apiKey: widget.settings.apiKey,
          targetLanguageName: widget.settings.targetLanguageName,
        );
      }
      final total = _video?.value.duration ?? const Duration(minutes: 90);
      final lines = service.toSrtLines(text, total);
      await File(_srtPath).writeAsString(buildSrt(lines));
      if (mounted) {
        setState(() {
          _subs = lines;
          _generating = false;
          _status =
              '✅ الترجمة جاهزة واتحفظت جنب الفيلم (${lines.length} سطر)';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _generating = false;
          _status = '❌ فشل توليد الترجمة: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _video?.removeListener(_onPosition);
    _chewie?.dispose();
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.videoFile.path.split('/').last;
    return Scaffold(
      appBar: AppBar(title: Text(name, style: const TextStyle(fontSize: 15))),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                if (_chewie != null)
                  Chewie(controller: _chewie!)
                else
                  const Center(
                      child: CircularProgressIndicator(color: AppColors.blue)),
                if (_currentSub != null)
                  Padding(
                    padding:
                        const EdgeInsets.only(bottom: 64, left: 16, right: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.65),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.blue, width: 1),
                      ),
                      child: Text(
                        _currentSub!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: widget.settings.subtitleFontSize,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ElevatedButton.icon(
                  onPressed: _generating ? null : _generateSubtitles,
                  icon: const Icon(Icons.subtitles),
                  label: Text(
                      _generating
                          ? 'جارٍ توليد الترجمة...'
                          : '🎬 اعمل ترجمة للفيلم ده',
                      style: const TextStyle(fontSize: 17)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.red, // أحمر ثانوي للزر المميز
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                if (_status.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(_status,
                      textAlign: TextAlign.center,
                      style: const TextStyle(height: 1.6)),
                ],
                const SizedBox(height: 6),
                Text(
                  'الترجمة للغة: ${widget.settings.targetLanguageName} — غيّرها من الإعدادات',
                  textAlign: TextAlign.center,
                  style:
                      const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// شاشة الإعدادات: مفتاح OpenAI + اللغة + حجم الخط.
class SettingsScreen extends StatefulWidget {
  final AppSettings settings;
  const SettingsScreen({super.key, required this.settings});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _keyCtrl;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _keyCtrl = TextEditingController(text: widget.settings.apiKey);
  }

  @override
  void dispose() {
    _keyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('⚙️ الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('مفتاح OpenAI (Whisper)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 6),
          const Text(
            'هاته من platform.openai.com ← API keys. المفتاح بيتحفظ على موبايلك بس، ومش بيتبعت لأي حد غير OpenAI وقت توليد الترجمة. الخدمة مدفوعة على حسب الاستخدام.',
            style: TextStyle(color: AppColors.muted, height: 1.7),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _keyCtrl,
            obscureText: _obscure,
            decoration: InputDecoration(
              hintText: 'sk-...',
              border: const OutlineInputBorder(),
              focusedBorder: const OutlineInputBorder(
                  borderSide: BorderSide(color: AppColors.blue, width: 2)),
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off,
                    color: AppColors.blue),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            onChanged: (v) => widget.settings.apiKey = v.trim(),
          ),
          const SizedBox(height: 24),
          const Text('لغة الترجمة',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: widget.settings.targetLanguage,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              focusedBorder: OutlineInputBorder(
                  borderSide: BorderSide(color: AppColors.blue, width: 2)),
            ),
            dropdownColor: AppColors.panel,
            items: kLanguages.entries
                .map((e) =>
                    DropdownMenuItem(value: e.value, child: Text(e.key)))
                .toList(),
            onChanged: (v) {
              if (v != null) {
                setState(() => widget.settings.targetLanguage = v);
              }
            },
          ),
          const SizedBox(height: 24),
          Text(
              'حجم خط الترجمة: ${widget.settings.subtitleFontSize.round()}',
              style:
                  const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          Slider(
            min: 12,
            max: 28,
            divisions: 16,
            value: widget.settings.subtitleFontSize,
            onChanged: (v) =>
                setState(() => widget.settings.subtitleFontSize = v),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () async {
              await widget.settings.save();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('✅ اتحفظت الإعدادات')));
                Navigator.pop(context);
              }
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.blue,
                padding: const EdgeInsets.symmetric(vertical: 14)),
            child: const Text('حفظ', style: TextStyle(fontSize: 17)),
          ),
          const SizedBox(height: 16),
          const Text(
            '🎨 التصميم: خلفية سوداء داكنة، أزرق هو اللون الأساسي، وأحمر هو اللون الثانوي.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, height: 1.7),
          ),
        ],
      ),
    );
  }
}
