/// يحوّل رقمًا صحيحًا إلى أرقام هندية (شرقية) كما تُكتب في المصحف
String toEasternArabicDigits(int number) {
  const western = '0123456789';
  const eastern = '٠١٢٣٤٥٦٧٨٩';
  return number.toString().split('').map((ch) {
    final i = western.indexOf(ch);
    return i == -1 ? ch : eastern[i];
  }).join();
}
