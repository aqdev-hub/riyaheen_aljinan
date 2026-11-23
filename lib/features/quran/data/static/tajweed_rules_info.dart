/// شرح أحكام التجويد التي يلوّنها التطبيق (18 حكمًا) — محتوى ثابت منفصل عن
/// واجهة العرض. الأوصاف من تأليفي (ملخصات تعليمية مبنية على المعروف في علم
/// التجويد برواية حفص)، وتحتاج مراجعة معلّم متخصص قبل النشر. المثال الحيّ لكل
/// حكم يُستخرج وقت التشغيل من نص القرآن وبيانات التجويد الفعلية (لا نص مكتوب
/// يدويًا)، فيظهر بألوان المستخدم نفسها.
class TajweedRuleGroup {
  final String id;
  final String title;
  const TajweedRuleGroup(this.id, this.title);
}

class TajweedRuleInfo {
  /// مفتاح الحكم كما هو في بيانات التجويد (نفس مفتاح الألوان)
  final String key;
  final String groupId;
  final String title;
  final String description;

  /// آية فيها مثال حقيقي لهذا الحكم، ويُستخرج منها أول موضع له
  final int exampleSurah;
  final int exampleAyah;

  /// لأحكام تمتد عبر كلمتين تُعرض الكلمة التالية أيضًا (مثل المد المنفصل)
  final bool includeNextWord;

  const TajweedRuleInfo({
    required this.key,
    required this.groupId,
    required this.title,
    required this.description,
    required this.exampleSurah,
    required this.exampleAyah,
    this.includeNextWord = false,
  });
}

const List<TajweedRuleGroup> tajweedRuleGroups = [
  TajweedRuleGroup('noon', 'أحكام النون الساكنة والتنوين'),
  TajweedRuleGroup('meem', 'أحكام الميم الساكنة'),
  TajweedRuleGroup('idgham', 'إدغام الحرفين المتجانسين والمتقاربين'),
  TajweedRuleGroup('ghunnah', 'الغنة'),
  TajweedRuleGroup('madd', 'أحكام المدود'),
  TajweedRuleGroup('other', 'أحكام أخرى'),
];

const List<TajweedRuleInfo> tajweedRules = [
  TajweedRuleInfo(
    key: 'ikhfa',
    groupId: 'noon',
    title: 'الإخفاء الحقيقي',
    description:
        'النطق بالنون الساكنة أو التنوين بصفة بين الإظهار والإدغام، بلا تشديد وبغنة، إذا جاء بعدهما أحد خمسة عشر حرفًا: ت ث ج د ذ ز س ش ص ض ط ظ ف ق ك.',
    exampleSurah: 74,
    exampleAyah: 2,
  ),
  TajweedRuleInfo(
    key: 'iqlab',
    groupId: 'noon',
    title: 'الإقلاب',
    description: 'قلب النون الساكنة أو التنوين ميمًا مخفاة مع الغنة، إذا جاء بعدهما حرف الباء.',
    exampleSurah: 80,
    exampleAyah: 16,
  ),
  TajweedRuleInfo(
    key: 'idghaam_ghunnah',
    groupId: 'noon',
    title: 'الإدغام بغنة',
    description:
        'إدخال النون الساكنة أو التنوين في الحرف الذي بعده مع بقاء الغنة، وحروفه مجموعة في كلمة «ينمو»: ي ن م و، ويكون في كلمتين.',
    exampleSurah: 78,
    exampleAyah: 26,
  ),
  TajweedRuleInfo(
    key: 'idghaam_no_ghunnah',
    groupId: 'noon',
    title: 'الإدغام بغير غنة',
    description: 'إدخال النون الساكنة أو التنوين في اللام أو الراء إدغامًا كاملًا بلا غنة.',
    exampleSurah: 56,
    exampleAyah: 3,
  ),
  TajweedRuleInfo(
    key: 'ikhfa_shafawi',
    groupId: 'meem',
    title: 'الإخفاء الشفوي',
    description: 'إخفاء الميم الساكنة مع الغنة إذا جاء بعدها حرف الباء.',
    exampleSurah: 79,
    exampleAyah: 14,
  ),
  TajweedRuleInfo(
    key: 'idghaam_shafawi',
    groupId: 'meem',
    title: 'الإدغام الشفوي',
    description: 'إدغام الميم الساكنة في ميم بعدها مع الغنة.',
    exampleSurah: 26,
    exampleAyah: 60,
  ),
  TajweedRuleInfo(
    key: 'idghaam_mutajanisayn',
    groupId: 'idgham',
    title: 'إدغام المتجانسين',
    description:
        'إدغام حرفين اتفقا في المخرج واختلفا في الصفة، الأول ساكن والثاني متحرك: الدال والتاء، والطاء والتاء، والذال والظاء، والباء والميم.',
    exampleSurah: 74,
    exampleAyah: 14,
  ),
  TajweedRuleInfo(
    key: 'idghaam_mutaqaribayn',
    groupId: 'idgham',
    title: 'إدغام المتقاربين',
    description: 'إدغام حرفين تقاربا في المخرج أو في الصفة أو فيهما، مثل القاف في الكاف، واللام في الراء.',
    exampleSurah: 77,
    exampleAyah: 20,
  ),
  TajweedRuleInfo(
    key: 'ghunnah',
    groupId: 'ghunnah',
    title: 'الغنة',
    description: 'صوت يخرج من الخيشوم يصحب النون والميم المشددتين، ومقداره حركتان.',
    exampleSurah: 74,
    exampleAyah: 21,
  ),
  TajweedRuleInfo(
    key: 'madd_2',
    groupId: 'madd',
    title: 'المد الطبيعي',
    description: 'مدّ حرف المد (الألف أو الواو أو الياء) بمقدار حركتين إذا لم يأتِ بعده همز ولا سكون.',
    exampleSurah: 20,
    exampleAyah: 30,
  ),
  TajweedRuleInfo(
    key: 'madd_246',
    groupId: 'madd',
    title: 'المد العارض للسكون',
    description:
        'يكون عند الوقف على كلمة آخرها حرف متحرك قبله حرف مد أو لين، فيسكن الحرف للوقف ويجوز مدّه حركتين أو أربعًا أو ستًّا.',
    exampleSurah: 52,
    exampleAyah: 1,
  ),
  TajweedRuleInfo(
    key: 'madd_6',
    groupId: 'madd',
    title: 'المد اللازم',
    description: 'إذا جاء بعد حرف المد سكون أصلي لازم في الكلمة، يُمدّ ست حركات وجوبًا.',
    exampleSurah: 36,
    exampleAyah: 1,
  ),
  TajweedRuleInfo(
    key: 'madd_munfasil',
    groupId: 'madd',
    title: 'المد المنفصل',
    description:
        'أن يقع حرف المد في آخر كلمة وبعده همزة في أول الكلمة التالية، ويُمدّ على المشهور أربع أو خمس حركات في رواية حفص.',
    exampleSurah: 55,
    exampleAyah: 48,
    includeNextWord: true,
  ),
  TajweedRuleInfo(
    key: 'madd_muttasil',
    groupId: 'madd',
    title: 'المد المتصل',
    description:
        'أن يقع بعد حرف المد همزة في الكلمة نفسها، ويُمدّ وجوبًا على المشهور أربع أو خمس حركات في رواية حفص.',
    exampleSurah: 78,
    exampleAyah: 26,
  ),
  TajweedRuleInfo(
    key: 'qalqalah',
    groupId: 'other',
    title: 'القلقلة',
    description: 'اضطراب المخرج عند النطق بحرف ساكن من حروف «قطب جد» (ق ط ب ج د) حتى يُسمع له نبرة قوية.',
    exampleSurah: 89,
    exampleAyah: 1,
  ),
  TajweedRuleInfo(
    key: 'hamzat_wasl',
    groupId: 'other',
    title: 'همزة الوصل',
    description: 'همزة تُنطق عند ابتداء الكلام وتسقط عند الوصل بما قبلها، كألف «ال» التعريف وألف بعض الأفعال.',
    exampleSurah: 52,
    exampleAyah: 1,
  ),
  TajweedRuleInfo(
    key: 'lam_shamsiyyah',
    groupId: 'other',
    title: 'اللام الشمسية',
    description: 'لام «ال» التعريف التي تُدغم في الحرف الشمسي بعدها فلا تُنطق، ويُشدَّد الحرف الذي بعدها.',
    exampleSurah: 52,
    exampleAyah: 1,
  ),
  TajweedRuleInfo(
    key: 'silent',
    groupId: 'other',
    title: 'الحرف الساكت',
    description: 'حرف يُكتب في المصحف ولا يُنطق، كالألف بعد واو الجماعة في آخر بعض الأفعال.',
    exampleSurah: 20,
    exampleAyah: 28,
  ),
];
