import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_expenses/features/login/providers/login_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The server-setup screen shows `errorMessage` in its error line, and
/// rebuilds only when the provider notifies — so a message set without a
/// notification would sit unseen.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('showError sets the message and tells listeners', () {
    final provider = LoginProvider();
    addTearDown(provider.dispose);
    var notified = 0;
    provider.addListener(() => notified++);

    provider.showError('This database has expired.');

    expect(provider.errorMessage, 'This database has expired.');
    expect(notified, 1);
  });

  test('showError after dispose does not throw', () {
    final provider = LoginProvider()..dispose();

    expect(() => provider.showError('late'), returnsNormally);
  });
}
