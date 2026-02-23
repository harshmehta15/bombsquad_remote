import 'package:flutter_test/flutter_test.dart';

import 'package:bombsquad_remote/main.dart';

void main() {
  testWidgets('App starts up', (WidgetTester tester) async {
    await tester.pumpWidget(const BombSquadRemoteApp());
    expect(find.text('BombSquad Remote'), findsOneWidget);
  });
}
