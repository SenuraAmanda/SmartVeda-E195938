import 'package:flutter_test/flutter_test.dart';
import 'package:smartveda/main.dart';
void main() {
  testWidgets('Dashboard displays the user name', (tester) async {
    await tester.pumpWidget(const SmartVeda());
    expect(find.text('Senura'), findsOneWidget);
    expect(find.text('DAILY ACTIVITY'), findsOneWidget);
  });
}
