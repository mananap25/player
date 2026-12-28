/// نموذج سطر ترجمة واحد (من ملف SRT).
class SubtitleLine {
  final Duration start;
  final Duration end;
  final String text;

  const SubtitleLine({required this.start, required this.end, required this.text});
}

/// يقرأ ملف SRT ويرجّع قائمة أسطر الترجمة.
List<SubtitleLine> parseSrt(String content) {
  final lines = <SubtitleLine>[];
  // كل مقطع مفصول بسطر فاضي.
  final blocks = content.replaceAll('\r\n', '\n').split(RegExp(r'\n\s*\n'));
  for (final block in blocks) {
    final parts = block.trim().split('\n');
    if (parts.length < 2) continue;
    // السطر الأول رقم، والثاني التوقيت. لو مفيش رقم، التوقيت هو الأول.
    var timeLine = parts[0];
    var textStart = 1;
    if (parts.length >= 3 && int.tryParse(parts[0].trim()) != null) {
      timeLine = parts[1];
      textStart = 2;
    }
    final m = RegExp(r'(\d+):(\d+):(\d+)[,.](\d+)\s*-->\s*(\d+):(\d+):(\d+)[,.](\d+)')
        .firstMatch(timeLine);
    if (m == null) continue;
    Duration d(int h, int mi, int s, int ms) =>
        Duration(hours: h, minutes: mi, seconds: s, milliseconds: ms);
    final start = d(int.parse(m.group(1)!), int.parse(m.group(2)!),
        int.parse(m.group(3)!), int.parse(m.group(4)!));
    final end = d(int.parse(m.group(5)!), int.parse(m.group(6)!),
        int.parse(m.group(7)!), int.parse(m.group(8)!));
    final text = parts.sublist(textStart).join('\n').trim();
    if (text.isNotEmpty) {
      lines.add(SubtitleLine(start: start, end: end, text: text));
    }
  }
  lines.sort((a, b) => a.start.compareTo(b.start));
  return lines;
}

/// يحوّل قائمة أسطر إلى نص SRT (لحفظ الترجمة المولّدة).
String buildSrt(List<SubtitleLine> lines) {
  String fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    String three(int n) => n.toString().padLeft(3, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)},${three(d.inMilliseconds % 1000)}';
  }

  final buf = StringBuffer();
  for (var i = 0; i < lines.length; i++) {
    buf.writeln(i + 1);
    buf.writeln('${fmt(lines[i].start)} --> ${fmt(lines[i].end)}');
    buf.writeln(lines[i].text);
    buf.writeln();
  }
  return buf.toString();
}

/// يلاقي سطر الترجمة المناسب لوقت التشغيل الحالي.
String? subtitleAt(List<SubtitleLine> lines, Duration position) {
  for (final line in lines) {
    if (position >= line.start && position <= line.end) return line.text;
  }
  return null;
}
