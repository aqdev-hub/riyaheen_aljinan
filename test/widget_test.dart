import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riyaheen_aljinan/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    // التطبيق يحتاج ProviderScope لأن قسم القرآن يعتمد Riverpod
    await tester.pumpWidget(const ProviderScope(child: RiyaheenApp()));
    expect(find.byType(MaterialApp), findsOneWidget);

    // نترك حركات flutter_animate تنتهي (مؤقتاتها تُنشأ بالتأخير) ثم نفكّ الشجرة،
    // وإلا يشكو الاختبار من «Timer is still pending».
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
