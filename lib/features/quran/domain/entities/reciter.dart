/// قارئ متاح للاستماع آية بآية من everyayah.com.
///
/// [folder] هو اسم المجلد في المصدر (يدخل في الرابط). [verified] = تحقّقتُ من
/// وجود المجلد بهذا الاسم من مصادر منشورة؛ غير المؤكَّد يُعرض أيضًا، فإن لم
/// يوجد المجلد يظهر للمستخدم خطأ واضح عند أول محاولة بدل أن يفشل بصمت.
class Reciter {
  final String id;
  final String name;
  final String folder;
  final bool verified;

  const Reciter(this.id, this.name, this.folder, {this.verified = true});
}

/// الترتيب كما في التصميم المرجعي، ثم العفاسي (القارئ الافتراضي السابق)
const List<Reciter> kReciters = [
  Reciter('ajamy', 'أحمد العجمي', 'ahmed_ibn_ali_al_ajamy_128kbps'),
  Reciter('ghamdi', 'سعد الغامدي', 'Ghamadi_40kbps'),
  Reciter('shuraym', 'سعود الشريم', 'Saood_ash-Shuraym_128kbps'),
  Reciter('basit_murattal', 'عبدالباسط عبدالصمد - مرتل', 'Abdul_Basit_Murattal_192kbps'),
  Reciter('basit_mujawwad', 'عبدالباسط عبدالصمد - مجود', 'Abdul_Basit_Mujawwad_128kbps'),
  Reciter('sudais', 'عبدالرحمن السديس', 'Abdurrahmaan_As-Sudais_192kbps'),
  Reciter('hudhaify', 'علي الحذيفي', 'Hudhaify_128kbps', verified: false),
  Reciter('fares', 'فارس عباد', 'Fares_Abbad_64kbps', verified: false),
  Reciter('maher', 'ماهر المعيقلي', 'MaherAlMuaiqly128kbps'),
  Reciter('ayyoub', 'محمد أيوب', 'Muhammad_Ayyoub_128kbps', verified: false),
  Reciter('jibreel', 'محمد جبريل', 'Muhammad_Jibreel_128kbps', verified: false),
  Reciter('minshawy_murattal', 'محمد صديق المنشاوي - مرتل', 'Minshawy_Murattal_128kbps'),
  Reciter('minshawy_mujawwad', 'محمد صديق المنشاوي - مجود', 'Minshawy_Mujawwad_192kbps'),
  Reciter('alafasy', 'مشاري العفاسي', 'Alafasy_128kbps'),
  // الشيخ محمود خليل الحصري (يُستعمل في حلقة التسميع؛ ويظهر في لوحة الاستماع أيضًا)
  Reciter('husary', 'محمود خليل الحصري - مرتل', 'Husary_128kbps'),
  Reciter('husary_mujawwad', 'محمود خليل الحصري - مجود', 'Husary_128kbps_Mujawwad'),
  Reciter('husary_muallim', 'محمود خليل الحصري - المعلّم', 'Husary_Muallim_128kbps', verified: false),
];

const String kDefaultReciterId = 'alafasy';

Reciter reciterById(String id) {
  for (final r in kReciters) {
    if (r.id == id) return r;
  }
  return kReciters.firstWhere((r) => r.id == kDefaultReciterId);
}

/// اسم عرض لمجلد قارئ (للمجلدات غير المعروفة في القائمة تُعرض كما هي)
String reciterNameForFolder(String folder) {
  for (final r in kReciters) {
    if (r.folder == folder) return r.name;
  }
  return folder;
}
