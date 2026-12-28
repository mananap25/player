import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'subtitles.dart';

/// خدمة توليد الترجمة عبر OpenAI Whisper.
///
/// ملاحظة مهمّة (اقرأها قبل ما تظن إن الترجمة "لحظية"):
/// - الترجمة مش لحظية كلمة بكلمة: الصوت بيتبعت على أجزاء لـ Whisper،
///   وكل جزء بياخد ثواني عشان يتكتب ويتترجم، فالترجمة بتتجهّز قبل
///   المشاهدة أو أثناءها بتأخير، وبعدين بتظهر متزامنة مع الفيلم.
/// - مايك الموبايل مش بيسمع صوت الفيلم اللي شغال على نفس الموبايل،
///   فالتطبيق بيبعت ملف الفيديو نفسه (Whisper بيقبل mp4) مش صوت المايك.
/// - استخراج الصوت على الجهاز كان هيحتاج ffmpeg — وهنا مش محتاجينه،
///   لأن Whisper بيقبل ملف الفيديو مباشرة (mp4/mov/mkv...). لو الفيلم
///   أكبر من 25 ميجا (حدّ Whisper لطلب واحد) التطبيق بيقسّمه — ودي
///   النسخة دي بترفض الملفات الأكبر من 25 ميجا برسالة واضحة للمستخدم،
///   والتقسيم الكامل متساب كخطوة تالية (محتاج ffmpeg_kit).
/// - الخدمة مدفوعة على حسب الاستخدام (OpenAI)، ومحتاجة نت ومفتاح API
///   المستخدم بيحطه بنفسه في الإعدادات — المفتاح مش مكتوب في الكود أبدًا.
class WhisperService {
  static const _url = 'https://api.openai.com/v1/audio/translations';
  static const maxBytes = 25 * 1024 * 1024; // حدّ Whisper: 25MB للطلب الواحد

  /// يبعت ملف الفيديو لـ Whisper ويطلب ترجمته للغة الهدف.
  /// بيرجّع نص الترجمة كامل (من غير توقيتات دقيقة لكل جملة).
  Future<String> translateFile({
    required File file,
    required String apiKey,
    required String targetLanguage, // مثال: 'ar'
  }) async {
    final size = await file.length();
    if (size > maxBytes) {
      throw Exception(
          'حجم الفيلم أكبر من 25 ميجا، وWhisper مش بيقبل أكتر من كده في طلب واحد. قسّم الفيلم لأجزاء أصغر أو استخدم نسخة فيها صوت مستخرج.');
    }
    final request = http.MultipartRequest('POST', Uri.parse(_url))
      ..headers['Authorization'] = 'Bearer $apiKey'
      ..fields['model'] = 'whisper-1'
      ..fields['response_format'] = 'json'
      // Whisper translations دايمًا بتترجم للإنجليزي في الـ API الرسمي؛
      // لو الهدف مش إنجليزي، بنطلب الترجمة للإنجليزي أولًا وبعدين
      // بنترجم النص للغة الهدف في خطوة تانية (انظر translateText).
      ..files.add(await http.MultipartFile.fromPath('file', file.path));

    final streamed = await request.send().timeout(const Duration(minutes: 5));
    final body = await streamed.stream.bytesToString();
    if (streamed.statusCode != 200) {
      throw Exception('Whisper رفض الطلب (${streamed.statusCode}): $body');
    }
    final data = jsonDecode(body) as Map<String, dynamic>;
    return (data['text'] as String? ?? '').trim();
  }

  /// يترجم نصًا جاهزًا للغة الهدف عبر Chat Completions (gpt-4o-mini).
  /// مستخدمة بعد translateFile لو اللغة الهدف مش إنجليزي.
  Future<String> translateText({
    required String text,
    required String apiKey,
    required String targetLanguageName, // مثال: 'العربية'
  }) async {
    final res = await http
        .post(
          Uri.parse('https://api.openai.com/v1/chat/completions'),
          headers: {
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': 'gpt-4o-mini',
            'messages': [
              {
                'role': 'system',
                'content':
                    'ترجم النص التالي إلى $targetLanguageName ترجمة طبيعية زي ترجمة الأفلام، من غير أي شرح إضافي.'
              },
              {'role': 'user', 'content': text},
            ],
          }),
        )
        .timeout(const Duration(minutes: 3));
    if (res.statusCode != 200) {
      throw Exception('ترجمة النص فشلت (${res.statusCode}): ${res.body}');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final choices = data['choices'] as List;
    return (choices.first['message']['content'] as String).trim();
  }

  /// يحوّل نص الترجمة الكامل إلى أسطر SRT موزّعة على مدة الفيلم.
  /// تحذير صريح: Whisper بصيغة json مش بيرجّع توقيتات دقيقة لكل جملة،
  /// فالتوزيع هنا تقريبي (كل سطر ~4 ثواني). التوقيت الدقيق محتاج
  /// response_format=verbose_json مع segments — ودي نسخة محسّنة قادمة.
  List<SubtitleLine> toSrtLines(String text, Duration total) {
    final sentences = text
        .split(RegExp(r'(?<=[.!؟?])\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (sentences.isEmpty) return [];
    final per = total.inMilliseconds ~/ sentences.length;
    final lines = <SubtitleLine>[];
    for (var i = 0; i < sentences.length; i++) {
      final start = Duration(milliseconds: per * i);
      final end = Duration(milliseconds: per * (i + 1) - 200);
      lines.add(SubtitleLine(start: start, end: end, text: sentences[i]));
    }
    return lines;
  }
}
