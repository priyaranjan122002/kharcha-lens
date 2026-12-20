import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kharcha_lens/app/data/db/kharchalens_database.dart';
import 'package:kharcha_lens/app/providers/app_providers.dart';
import 'package:kharcha_lens/app/screens/login_screen.dart';
import 'package:kharcha_lens/app/services/auth_service.dart';
import 'package:kharcha_lens/app/theme/kharchalens_theme.dart';

void main() {
  group('LoginScreen Full Auth', _registerLoginScreenTests);
}

Widget _buildSubject(
  KharchaLensDatabase db, {
  ThemeData? theme,
  VoidCallback? onAuthenticated,
}) {
  return ProviderScope(
    overrides: [databaseProvider.overrideWithValue(db)],
    child: MaterialApp(
      theme: theme ?? KharchaTheme.light(),
      home: LoginScreen(onAuthenticated: onAuthenticated),
    ),
  );
}

void _registerLoginScreenTests() {
  late KharchaLensDatabase db;

  setUp(() => db = KharchaLensDatabase.inMemory());
  tearDown(() => db.close());

  testWidgets(
    'renders Sign In | Create Account switcher without guest bypass (Light & Dark OLED)',
    (tester) => _testHierarchyAndNoGuest(tester, db),
  );
  testWidgets(
    'Create Account creates user, signs out, and Sign In signs back in cleanly',
    (tester) => _testCreateSignOutAndSignIn(tester, db),
  );
  testWidgets(
    'Sign In rejects unknown email without auto-creating account and persists Remember me',
    (tester) => _testUnknownEmailAndRememberMe(tester, db),
  );
  testWidgets(
    'Forgot password? opens local password reset sheet and resets password',
    (tester) => _testForgotPasswordReset(tester, db),
  );
}

Future<void> _testHierarchyAndNoGuest(
  WidgetTester tester,
  KharchaLensDatabase db,
) async {
  for (final theme in [KharchaTheme.light(), KharchaTheme.dark()]) {
    await tester.pumpWidget(_buildSubject(db, theme: theme));
    await tester.pumpAndSettle();

    expect(find.text('KharchaLens'), findsOneWidget);
    expect(find.text('Sign In'), findsWidgets);
    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('Continue without an account'), findsNothing);

    expect(find.widgetWithText(TextField, 'Full Name'), findsNothing);
    expect(find.widgetWithText(TextField, 'Email'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Password'), findsOneWidget);
    expect(find.byType(Checkbox), findsOneWidget);
    expect(find.text('Remember me'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);

    final signInCta = find.widgetWithText(FilledButton, 'Sign In');
    final googleCta = find.text('Continue with Google');
    expect(signInCta, findsOneWidget);
    expect(find.text('or'), findsOneWidget);
    expect(googleCta, findsOneWidget);

    expect(
      tester.getCenter(find.text('KharchaLens')).dy,
      lessThan(tester.getCenter(find.widgetWithText(TextField, 'Email')).dy),
    );
    expect(
      tester.getCenter(signInCta).dy,
      lessThan(tester.getCenter(googleCta).dy),
    );
  }
}

Future<void> _submitAuthForm(
  WidgetTester tester, {
  String? fullName,
  required String email,
  required String password,
  required String buttonLabel,
}) async {
  if (fullName != null) {
    await tester.enterText(
      find.widgetWithText(TextField, 'Full Name'),
      fullName,
    );
  }
  await tester.enterText(find.widgetWithText(TextField, 'Email'), email);
  await tester.enterText(find.widgetWithText(TextField, 'Password'), password);
  final cta = find.widgetWithText(FilledButton, buttonLabel);
  await tester.ensureVisible(cta);
  await tester.pumpAndSettle();
  await tester.tap(cta);
  await tester.pumpAndSettle();
}

Future<void> _testCreateSignOutAndSignIn(
  WidgetTester tester,
  KharchaLensDatabase db,
) async {
  int authCount = 0;
  await tester.pumpWidget(
    _buildSubject(db, onAuthenticated: () => authCount++),
  );
  await tester.pumpAndSettle();

  await tester.tap(find.text('Create Account'));
  await tester.pumpAndSettle();
  expect(find.widgetWithText(TextField, 'Full Name'), findsOneWidget);
  expect(find.text('Forgot password?'), findsNothing);

  await _submitAuthForm(
    tester,
    email: 'ananya.sharma@kharchalens.in',
    password: 'secret123',
    buttonLabel: 'Create Account',
  );
  expect(authCount, 1);

  final container = ProviderContainer(
    overrides: [databaseProvider.overrideWithValue(db)],
  );
  addTearDown(container.dispose);
  await container.read(authUserProvider.notifier).loadCurrentUser();
  final created = container.read(authUserProvider);
  expect(created?.email, 'ananya.sharma@kharchalens.in');
  expect(created?.displayName, 'Ananya Sharma');
  expect(created?.gender, UserGender.other);

  await container.read(authUserProvider.notifier).signOut();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    _buildSubject(db, onAuthenticated: () => authCount++),
  );
  await tester.pumpAndSettle();

  await _submitAuthForm(
    tester,
    email: 'ananya.sharma@kharchalens.in',
    password: 'wrongpass',
    buttonLabel: 'Sign In',
  );
  expect(find.text('Incorrect password. Please try again.'), findsOneWidget);
  expect(find.textContaining('another account'), findsNothing);
  expect(authCount, 1);

  await _submitAuthForm(
    tester,
    email: 'ananya.sharma@kharchalens.in',
    password: 'secret123',
    buttonLabel: 'Sign In',
  );
  expect(authCount, 2);
}

Future<void> _testUnknownEmailAndRememberMe(
  WidgetTester tester,
  KharchaLensDatabase db,
) async {
  await tester.pumpWidget(_buildSubject(db));
  await tester.pumpAndSettle();

  await _submitAuthForm(
    tester,
    email: '',
    password: '',
    buttonLabel: 'Sign In',
  );
  expect(find.text('Please enter a valid email address.'), findsOneWidget);

  await _submitAuthForm(
    tester,
    email: 'rohan@example.com',
    password: 'secret123',
    buttonLabel: 'Sign In',
  );
  expect(find.text('No account found for this email.'), findsOneWidget);

  await tester.tap(find.text('Create Account'));
  await tester.pumpAndSettle();
  await _submitAuthForm(
    tester,
    fullName: 'Rohan Verma',
    email: 'rohan@example.com',
    password: 'secret123',
    buttonLabel: 'Create Account',
  );
  await _verifyNameAndSignOut(db, 'Rohan Verma');
  await _signInWithRememberMeAndAssert(tester, db, 'rohan@example.com');
}

Future<void> _verifyNameAndSignOut(
  KharchaLensDatabase db,
  String expectedName,
) async {
  final container = ProviderContainer(
    overrides: [databaseProvider.overrideWithValue(db)],
  );
  addTearDown(container.dispose);
  await container.read(authUserProvider.notifier).loadCurrentUser();
  expect(container.read(authUserProvider)?.displayName, expectedName);
  await container.read(authUserProvider.notifier).signOut();
}

Future<void> _signInWithRememberMeAndAssert(
  WidgetTester tester,
  KharchaLensDatabase db,
  String email,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(_buildSubject(db));
  await tester.pumpAndSettle();

  await tester.ensureVisible(find.text('Remember me'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Remember me'));
  await tester.pumpAndSettle();
  await _submitAuthForm(
    tester,
    email: email,
    password: 'secret123',
    buttonLabel: 'Sign In',
  );

  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(_buildSubject(db));
  await tester.pumpAndSettle();

  final emailField = tester.widget<TextField>(
    find.widgetWithText(TextField, 'Email'),
  );
  expect(emailField.controller?.text, equals(email));
}

Future<void> _testForgotPasswordReset(
  WidgetTester tester,
  KharchaLensDatabase db,
) async {
  final container = ProviderContainer(
    overrides: [databaseProvider.overrideWithValue(db)],
  );
  addTearDown(container.dispose);
  await container.read(authUserProvider.notifier).signUpWithEmail(
        displayName: 'Asha',
        email: 'asha@example.com',
        password: 'oldPass123',
        gender: UserGender.female,
      );
  await container.read(authUserProvider.notifier).signOut();

  bool authenticated = false;
  await tester.pumpWidget(
    _buildSubject(db, onAuthenticated: () => authenticated = true),
  );
  await tester.pumpAndSettle();

  await tester.tap(find.text('Forgot password?'));
  await tester.pumpAndSettle();
  expect(find.text('Reset Local Password'), findsOneWidget);

  await tester.enterText(
    find.widgetWithText(TextField, 'Account Email'),
    'asha@example.com',
  );
  await tester.enterText(
    find.widgetWithText(TextField, 'New Password'),
    'newPass456',
  );
  final updateBtn = find.widgetWithText(FilledButton, 'Update Password');
  await tester.ensureVisible(updateBtn);
  await tester.pumpAndSettle();
  await tester.tap(updateBtn);
  await tester.pumpAndSettle();

  await _submitAuthForm(
    tester,
    email: 'asha@example.com',
    password: 'newPass456',
    buttonLabel: 'Sign In',
  );
  expect(authenticated, isTrue);
}
