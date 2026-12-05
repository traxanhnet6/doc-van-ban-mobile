import 'package:doc_van_ban/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('App khoi dong duoc', (WidgetTester tester) async {
    await tester.pumpWidget(const DocVanBanApp());
    await tester.pump();
    expect(find.text('Doc Van Ban — Offline'), findsOneWidget);
  });
}
