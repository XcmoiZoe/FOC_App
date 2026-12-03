import 'dart:io';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yes_free_wifi/navigation/main_navigation.dart';
import 'package:yes_free_wifi/screens/auth_choice_page.dart';
import 'package:yes_free_wifi/screens/login_page.dart';
import 'package:yes_free_wifi/screens/splash_screen.dart';

class _ThrowingHttpOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) {
    return _ThrowingHttpClient();
  }
}

class _ThrowingHttpClient implements HttpClient {
  @override
  dynamic noSuchMethod(Invocation invocation) {
    throw http.ClientException('No route to host');
  }
}

void main() {
  testWidgets('login shows a friendly message instead of a raw exception', (WidgetTester tester) async {
    HttpOverrides.global = _ThrowingHttpOverrides();
    addTearDown(() => HttpOverrides.global = null);

    await tester.pumpWidget(const MaterialApp(home: LoginPage()));

    final state = tester.state(find.byType(LoginPage)) as dynamic;
    state.identifierController.text = 'GSBHY5';
    state.codeController.text = '1234';

    await state.login();
    await tester.pump();

    expect(find.text('Unable to connect. Please try again.'), findsOneWidget);
    expect(find.textContaining('ClientException'), findsNothing);
  });

  testWidgets('login sign-up prompt fits narrow screens', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(220, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('splash screen keeps logged-in users signed in', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'token': 'saved-token',
      'member_code': 'GSBHY5',
    });

    await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();

    expect(find.byType(MainNavigation), findsOneWidget);
    expect(find.byType(AuthChoicePage), findsNothing);
  });
}
