import 'package:flutter_test/flutter_test.dart';
import 'package:masar_app/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Admin sees full 5-tab management workspace in RTL', (WidgetTester tester) async {
    await tester.pumpWidget(const MasarApp(enforceLocation: false));
    await tester.pumpAndSettle();

    expect(find.text('مسار'), findsOneWidget);
    expect(find.text('مستخدم جديد؟ طلب تسجيل حساب (بموافقة الإدارة)'), findsOneWidget);
    expect(Directionality.of(tester.element(find.text('مسار'))), TextDirection.rtl);

    await tester.ensureVisible(find.text('تجربة سريعة بدون خادم (بيانات تجريبية)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تجربة سريعة بدون خادم (بيانات تجريبية)'));
    await tester.pumpAndSettle();

    expect(find.text('مسار — لوحة القيادة'), findsOneWidget);
    expect(find.text('المهام'), findsOneWidget);
    expect(find.text('الخريطة'), findsOneWidget);
    expect(find.text('الحضور'), findsOneWidget);
    expect(find.text('المزيد'), findsOneWidget);

    await tester.tap(find.text('المهام'));
    await tester.pumpAndSettle();
    expect(find.text('المهام الميدانية'), findsOneWidget);
    expect(find.text('الطلبات الداخلية'), findsOneWidget);

    await tester.tap(find.text('الخريطة'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('خريطة تحركات الفنيين (OpenStreetMap)'),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('خريطة تحركات الفنيين (OpenStreetMap)'), findsOneWidget);

    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    expect(find.text('إعدادات الحضور والانصراف والنطاق الجغرافي'), findsOneWidget);
    expect(find.text('طلبات تسجيل الحسابات الجديدة'), findsNothing);
    expect(find.text('طلبات استعادة كلمة المرور'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('إدارة الصور والنسخ الاحتياطي'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('إدارة الصور والنسخ الاحتياطي'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('إعدادات واجهة البرنامج'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('إعدادات واجهة البرنامج'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('إدارة صلاحيات الموظفين'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('إدارة صلاحيات الموظفين'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('دليل الموظفين'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('دليل الموظفين'), findsOneWidget);
  });

  testWidgets('Regular employee sees only own tasks and personal attendance times', (WidgetTester tester) async {
    await tester.pumpWidget(const MasarApp(enforceLocation: false));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('فني دعم'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('فني دعم'));
    await tester.pump();

    await tester.ensureVisible(find.text('تجربة سريعة بدون خادم (بيانات تجريبية)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تجربة سريعة بدون خادم (بيانات تجريبية)'));
    await tester.pumpAndSettle();

    expect(find.text('مهامي اليومية'), findsOneWidget);
    expect(find.text('الطلبات'), findsOneWidget);
    expect(find.text('حضوري'), findsOneWidget);
    expect(find.text('حسابي'), findsOneWidget);
    expect(find.text('الخريطة'), findsNothing);
    expect(find.text('الرئيسية'), findsNothing);

    await tester.tap(find.text('الطلبات'));
    await tester.pumpAndSettle();
    expect(find.text('سجل طلباتي الخاصة فقط'), findsOneWidget);
    expect(find.text('موافقة'), findsNothing);
    expect(find.text('تحويل لقسم'), findsNothing);

    await tester.tap(find.text('حضوري'));
    await tester.pumpAndSettle();
    expect(find.text('الجدول'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('أوقات حضوري وانصرافي'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('أوقات حضوري وانصرافي'), findsOneWidget);
    expect(find.text('سجل حضور الفريق اليوم'), findsNothing);

    await tester.tap(find.text('حسابي'));
    await tester.pumpAndSettle();
    expect(find.text('إعدادات واجهة البرنامج'), findsNothing);
    expect(find.text('إدارة صلاحيات الموظفين'), findsNothing);
    expect(find.text('دليل الموظفين'), findsNothing);
  });

  testWidgets('Accountant inherits department attendance home screen and sees all users attendance', (WidgetTester tester) async {
    await tester.pumpWidget(const MasarApp(enforceLocation: false));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('محاسب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('محاسب'));
    await tester.pump();

    await tester.ensureVisible(find.text('تجربة سريعة بدون خادم (بيانات تجريبية)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تجربة سريعة بدون خادم (بيانات تجريبية)'));
    await tester.pumpAndSettle();

    expect(find.text('حضور وانصراف جميع المستخدمين'), findsOneWidget);
    expect(find.text('تسجيل الحضور داخل نطاق الشركة'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('سجل حضور الفريق اليوم'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('سجل حضور الفريق اليوم'), findsOneWidget);

    await tester.tap(find.text('حسابي'));
    await tester.pumpAndSettle();
    expect(find.text('إعدادات واجهة البرنامج'), findsNothing);
    expect(find.text('إدارة صلاحيات الموظفين'), findsNothing);
  });

  testWidgets('Client user sees dedicated Client Portal with branches and compressed photo maintenance form', (WidgetTester tester) async {
    await tester.pumpWidget(const MasarApp(enforceLocation: false));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('عميل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عميل'));
    await tester.pump();

    await tester.ensureVisible(find.text('تجربة سريعة بدون خادم (بيانات تجريبية)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تجربة سريعة بدون خادم (بيانات تجريبية)'));
    await tester.pumpAndSettle();

    expect(find.text('مسار العملاء — شركة النيل المالية'), findsOneWidget);
    expect(find.text('طلباتي'), findsOneWidget);
    expect(find.text('طلب صيانة'), findsOneWidget);
    expect(find.text('الفروع'), findsOneWidget);

    await tester.tap(find.text('طلب صيانة'));
    await tester.pumpAndSettle();
    expect(find.text('تصوير العطل (ضغط تلقائي واضح)'), findsOneWidget);

    await tester.tap(find.text('الفروع'));
    await tester.pumpAndSettle();
    expect(find.text('فرع وسط البلد'), findsOneWidget);
  });
}
