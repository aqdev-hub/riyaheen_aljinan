/// نوع التفسير المتاح للتبديل (الترتيب ثابت لأن فهرسه محفوظ في الإعدادات)
enum TafsirType { muyassar, ibnKathir, baghawi }

extension TafsirTypeExtension on TafsirType {
  String get label {
    switch (this) {
      case TafsirType.muyassar:
        return 'التفسير الميسر';
      case TafsirType.ibnKathir:
        return 'تفسير ابن كثير';
      case TafsirType.baghawi:
        return 'تفسير البغوي';
    }
  }

  /// تسمية قصيرة لأزرار التبديل
  String get shortLabel {
    switch (this) {
      case TafsirType.muyassar:
        return 'الميسر';
      case TafsirType.ibnKathir:
        return 'ابن كثير';
      case TafsirType.baghawi:
        return 'البغوي';
    }
  }

  /// المفتاح المخزَّن في عمود type بجدول tafsir داخل قاعدة البيانات
  String get dbKey {
    switch (this) {
      case TafsirType.muyassar:
        return 'muyassar';
      case TafsirType.ibnKathir:
        return 'ibn_kathir';
      case TafsirType.baghawi:
        return 'baghawi';
    }
  }
}

/// إشارة إلى آية (سورة، آية)
class AyahRef implements Comparable<AyahRef> {
  final int surah;
  final int ayah;
  const AyahRef(this.surah, this.ayah);

  /// "2:255" → AyahRef(2, 255)
  factory AyahRef.parse(String key) {
    final parts = key.split(':');
    return AyahRef(int.parse(parts[0]), int.parse(parts[1]));
  }

  @override
  int compareTo(AyahRef other) => surah != other.surah ? surah.compareTo(other.surah) : ayah.compareTo(other.ayah);

  @override
  bool operator ==(Object other) => other is AyahRef && other.surah == surah && other.ayah == ayah;

  @override
  int get hashCode => Object.hash(surah, ayah);

  @override
  String toString() => '$surah:$ayah';
}

/// تفسير آية: النص دائمًا هو نص المجموعة التي تنتمي إليها الآية (محلول من
/// صف رأس المجموعة). [isLead] = هل هذه الآية هي رأس المجموعة (تحمل النص)،
/// [rangeStart]/[rangeEnd] نطاق الآيات التي يشرحها هذا النص معًا.
class Tafsir {
  final int surah;
  final int ayah;
  final TafsirType type;
  final String text;
  final AyahRef rangeStart;
  final AyahRef rangeEnd;
  final bool isLead;

  const Tafsir({
    required this.surah,
    required this.ayah,
    required this.type,
    required this.text,
    required this.rangeStart,
    required this.rangeEnd,
    required this.isLead,
  });

  bool get isGrouped => rangeStart != rangeEnd;
}
