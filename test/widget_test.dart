import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:challenge/main.dart';
import 'package:challenge/screens/login_screen.dart';
import 'package:challenge/screens/vessel_dashboard_screen.dart';

void main() {
  testWidgets('Splash screen displays branding and transitions to Login', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MarineInspectApp(
        splashDuration: Duration(milliseconds: 300),
      ),
    );

    expect(find.text('v2.4.0'), findsOneWidget);
    expect(find.text('3D TWIN READY'), findsOneWidget);
    expect(find.text('MarineInspect 3D'), findsOneWidget);
    expect(find.text('Vessel & Engine Room Inspector'), findsOneWidget);
    expect(
      find.text('Loading vessel telemetry & 3D models...'),
      findsOneWidget,
    );

    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Sign in to access vessel digital twins'), findsOneWidget);
  });

  testWidgets('Login screen verifies fleet domain and validates password', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: LoginScreen()),
    );

    expect(find.text('Surveyor Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Minimum 8 characters required'), findsOneWidget);
    expect(find.text('Valid fleet domain verified'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('email_field')),
      'arjun.menon@marineinspect.io',
    );
    await tester.pump();

    expect(find.text('Valid fleet domain verified'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('password_field')), 'short');
    await tester.tap(find.byKey(const Key('sign_in_button')));
    await tester.pump();

    expect(find.byType(VesselDashboardScreen), findsNothing);

    await tester.enterText(
      find.byKey(const Key('password_field')),
      'Inspect#2026',
    );
    await tester.tap(find.byKey(const Key('sign_in_button')));
    await tester.pumpAndSettle();

    expect(find.byType(VesselDashboardScreen), findsOneWidget);
    expect(find.text('Welcome, Marine Inspector'), findsOneWidget);
    expect(find.text('arjun.menon@marineinspect.io'), findsOneWidget);
  });

  testWidgets('Quick Demo Access buttons authenticate directly', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: LoginScreen()),
    );

    await tester.tap(find.byKey(const Key('supervisor_demo_button')));
    await tester.pumpAndSettle();

    expect(find.byType(VesselDashboardScreen), findsOneWidget);
    expect(find.text('Welcome, Fleet Supervisor'), findsOneWidget);

    await tester.tap(find.byKey(const Key('logout_button')));
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
