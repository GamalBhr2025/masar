import 'package:flutter_test/flutter_test.dart';
import 'package:masar_app/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('MasarApp v2 renders Arabic RTL login and navigates all v2 tabs', (WidgetTester tester) async {
    await tester.pumpWidget(const MasarApp());
    await tester.pumpAndSettle();

    expect(find.text('مسار'), findsOneWidget);
    final dir = Directionality.of(tester.element(find.text('مسار')));
    expect(dir, TextDirection.rtl);

    await tester.ensureVisible(find.text('تجربة سريعة بدون خادم (بيانات تجريبية)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تجربة سريعة بدون خادم (بيانات تجريبية)'));
    await tester.pumpAndSettle();

    expect(find.text('مسار — لوحة القيادة'), findsOneWidget);
    expect(find.text('المهام'), findsOneWidget);
    expect(find.text('الخريطة'), findsOneWidget);
    expect(find.text('الحضور'), findsOneWidget);
    expect(find.text('المزيد'), findsOneWidget);

    await tester.tap(find.text('الخريطة'));
    await tester.pumpAndSettle();
    expect(find.text('خريطة تحركات الفنيين والمهام'), findsOneWidget);

    await tester.tap(find.text('الحضور'));
    await tester.pumpAndSettle();
    expect(find.text('الحضور بالزون'), findsOneWidget);

    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('الأقسام ومديروها'), findsOneWidget);
    expect(find.text('الطلبات الداخلية بين الأقسام'), findsOneWidget);
    expect(find.text('إدارة صلاحيات الموظفين'), findsOneWidget);
    expect(find.text('تقييم أداء الفنيين وأسباب الرفض'), findsOneWidget);
  });
}
