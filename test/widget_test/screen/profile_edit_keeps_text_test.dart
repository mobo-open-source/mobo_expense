import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/profile/pages/profile_detail_screen.dart';
import 'package:mocktail/mocktail.dart';
import '../helpers/profile_wrapper.dart';
import '../mocks/mock_provider.dart';

/// Typing into a profile field, then closing the keyboard or pressing Enter,
/// used to put the previous value straight back.
///
/// The screen refilled every field from the saved profile in
/// `didChangeDependencies`, which Flutter calls whenever something the State
/// depends on changes. `build` reads `MediaQuery`, and the keyboard opening or
/// closing changes it — so the refill ran on every keyboard change.
void main() {
  late MockProfileProvider profile;
  late MockSessionService sessions;
  // What `ProfileProvider.notifyListeners` would call, captured so a test can
  // fire it the way a refresh or a background sync does.
  VoidCallback? notifyProfileChanged;
  late Map<String, dynamic> saved;

  setUpAll(() {
    registerFallbackValue(() {});
    registerFallbackValue(<String, dynamic>{});
  });

  setUp(() {
    profile = MockProfileProvider();
    sessions = MockSessionService();
    notifyProfileChanged = null;
    saved = {
      'name': 'Ada Lovelace',
      'email': 'ada@example.com',
      'phone': '1111',
      'mobile': '2222',
      'website': 'https://ada.example.com',
      'function': 'Engineer',
    };

    when(() => profile.isLoading).thenReturn(false);
    when(() => profile.hasInternet).thenReturn(true);
    when(() => profile.userAvatar).thenReturn(null);
    when(() => profile.userData).thenAnswer((_) => saved);
    when(() => profile.formatAddress(any())).thenReturn('');
    when(() => profile.loadRelatedCompany()).thenAnswer((_) async => null);
    when(() => profile.saveProfileEdits(any())).thenAnswer((_) async {});
    when(() => profile.addListener(any())).thenAnswer((invocation) {
      notifyProfileChanged =
          invocation.positionalArguments.first as VoidCallback;
    });
  });

  Future<void> openEditMode(WidgetTester tester) async {
    await tester.pumpWidget(
      profileWrapper(
        child: const ProfileDetailScreen(),
        profileProvider: profile,
        sessionService: sessions,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Edit'));
    await tester.pump(const Duration(milliseconds: 100));
  }

  Finder field(String text) => find.widgetWithText(TextFormField, text);

  /// The keyboard opening and then closing, as the platform reports it.
  Future<void> openThenCloseKeyboard(WidgetTester tester) async {
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
  }

  testWidgets('what was typed survives the keyboard closing', (tester) async {
    addTearDown(tester.view.resetViewInsets);
    await openEditMode(tester);

    await tester.enterText(field('Ada Lovelace'), 'Grace Hopper');
    await tester.pump();
    await openThenCloseKeyboard(tester);

    expect(field('Grace Hopper'), findsOneWidget);
    expect(field('Ada Lovelace'), findsNothing);
  });

  testWidgets('every field keeps its edit, not only the first', (tester) async {
    addTearDown(tester.view.resetViewInsets);
    await openEditMode(tester);

    await tester.enterText(field('Ada Lovelace'), 'Grace Hopper');
    await tester.enterText(field('ada@example.com'), 'grace@example.com');
    await tester.enterText(field('1111'), '3333');
    await tester.enterText(field('2222'), '4444');
    await tester.enterText(field('Engineer'), 'Admiral');
    await tester.pump();
    await openThenCloseKeyboard(tester);

    expect(field('Grace Hopper'), findsOneWidget);
    expect(field('grace@example.com'), findsOneWidget);
    expect(field('3333'), findsOneWidget);
    expect(field('4444'), findsOneWidget);
    expect(field('Admiral'), findsOneWidget);
  });

  testWidgets('pressing Enter does not bring the old value back', (
    tester,
  ) async {
    addTearDown(tester.view.resetViewInsets);
    await openEditMode(tester);

    await tester.enterText(field('Ada Lovelace'), 'Grace Hopper');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await openThenCloseKeyboard(tester);

    expect(field('Grace Hopper'), findsOneWidget);
  });

  testWidgets(
    'a refresh of the profile does not overwrite an edit in progress',
    (tester) async {
      await openEditMode(tester);
      await tester.enterText(field('Ada Lovelace'), 'Grace Hopper');
      await tester.pump();

      // Pull-to-refresh, a sync, a connectivity change: the provider notifies
      // with data that differs from what is on screen.
      saved = {...saved, 'name': 'Someone Else', 'function': 'Manager'};
      notifyProfileChanged!();
      await tester.pump();

      expect(field('Grace Hopper'), findsOneWidget);
      expect(field('Someone Else'), findsNothing);
    },
  );

  testWidgets('Save sends what was typed, after the keyboard has closed', (
    tester,
  ) async {
    addTearDown(tester.view.resetViewInsets);
    await openEditMode(tester);

    await tester.enterText(field('Ada Lovelace'), 'Grace Hopper');
    await tester.pump();
    await openThenCloseKeyboard(tester);

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final changes =
        verify(() => profile.saveProfileEdits(captureAny())).captured.single
            as Map<String, dynamic>;
    expect(changes, {'name': 'Grace Hopper'});
  });

  testWidgets('Save is refused, and says why, when the name is cleared', (
    tester,
  ) async {
    await openEditMode(tester);

    await tester.enterText(field('Ada Lovelace'), '');
    await tester.pump();
    // The screen's own line under the field, and the zero-size copy the
    // TextFormField itself keeps — either one counts.
    expect(find.text('Full name is required'), findsWidgets);

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    verifyNever(() => profile.saveProfileEdits(any()));
  });

  testWidgets('Save is refused, and says why, when the email is cleared', (
    tester,
  ) async {
    await openEditMode(tester);

    await tester.enterText(field('ada@example.com'), '');
    await tester.pump();
    expect(find.text('Email is required'), findsWidgets);

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    verifyNever(() => profile.saveProfileEdits(any()));
  });

  testWidgets('a name of only spaces is refused too', (tester) async {
    await openEditMode(tester);

    await tester.enterText(field('Ada Lovelace'), '   ');
    await tester.pump();

    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    verifyNever(() => profile.saveProfileEdits(any()));
  });

  testWidgets('Cancel still puts the saved values back', (tester) async {
    await openEditMode(tester);
    await tester.enterText(field('Ada Lovelace'), 'Grace Hopper');
    await tester.pump();

    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Edit'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(field('Ada Lovelace'), findsOneWidget);
    expect(field('Grace Hopper'), findsNothing);
  });

  testWidgets('new data that arrives before editing starts is what is edited', (
    tester,
  ) async {
    await tester.pumpWidget(
      profileWrapper(
        child: const ProfileDetailScreen(),
        profileProvider: profile,
        sessionService: sessions,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The profile refreshed while the screen was only displaying it.
    saved = {...saved, 'name': 'Margaret Hamilton'};
    notifyProfileChanged!();
    await tester.pump();

    await tester.tap(find.text('Edit'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(field('Margaret Hamilton'), findsOneWidget);
    expect(field('Ada Lovelace'), findsNothing);
  });
}
