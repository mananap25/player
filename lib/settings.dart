import 'package:shared_preferences/shared_preferences.dart';

/// لغات العالم المتاحة للترجمة (الاسم المعروض + كود Whisper).
const Map<String, String> kLanguages = {
  'العربية': 'ar',
  'الإنجليزية': 'en',
  'الفرنسية': 'fr',
  'الإسبانية': 'es',
  'الألمانية': 'de',
  'الإيطالية': 'it',
  'البرتغالية': 'pt',
  'الروسية': 'ru',
  'التركية': 'tr',
  'الهندية': 'hi',
  'الأردية': 'ur',
  'الفارسية': 'fa',
  'الصينية': 'zh',
  'اليابانية': 'ja',
  'الكورية': 'ko',
  'الهولندية': 'nl',
  'السويدية': 'sv',
  'اليونانية': 'el',
  'البولندية': 'pl',
  'الإندونيسية': 'id',
};

/// إعدادات التطبيق المحفوظة على الجهاز (المفتاح مش بيتبعت لأي حد).
class AppSettings {
  static const _keyApi = 'openai_api_key';
  static const _keyLang = 'target_language';
  static const _keyFont = 'subtitle_font_size';

  String apiKey = '';
  String targetLanguage = 'ar'; // عربي افتراضي
  double subtitleFontSize = 18;

  String get targetLanguageName =>
      kLanguages.entries.firstWhere((e) => e.value == targetLanguage,
          orElse: () => const MapEntry('العربية', 'ar')).key;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    apiKey = p.getString(_keyApi) ?? '';
    targetLanguage = p.getString(_keyLang) ?? 'ar';
    subtitleFontSize = p.getDouble(_keyFont) ?? 18;
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_keyApi, apiKey);
    await p.setString(_keyLang, targetLanguage);
    await p.setDouble(_keyFont, subtitleFontSize);
  }
}
