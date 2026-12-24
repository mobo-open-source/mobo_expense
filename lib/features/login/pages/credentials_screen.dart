import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import '../../../../provider/bottom_nav_provider.dart';
import '../../../../provider/common_provider.dart';
import '../../../../provider/expense_provider.dart';
import '../../../app_entry.dart';
import '../../../core/services/haptics_service.dart';
import '../../../shared/widgets/loaders/loading_widget.dart';
import '../../../core/routing/page_transition.dart';
import '../providers/login_provider.dart';
import 'otp_page.dart';
import 'reset_password_screen.dart';
import 'login_layout.dart';
import '../../../core/models/appsession.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/odoo_server_database.dart';
import '../../../core/services/biometric_context_service.dart';
import '../../../core/services/expense_access_service.dart';
import '../../../core/utils/database_expiry.dart';
import '../../../shared/widgets/dialogs/access_denied_dialog.dart';
import '../../../shared/widgets/dialogs/module_missing_dialog.dart';
import '../utils/auth_failure.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CredentialsScreen extends StatefulWidget {
  final String url;
  final String database;
  final bool isAddingAccount;
  final String? prefilledUsername;

  /// Called with the message when the database turns out to have expired. The
  /// screen that supplies it owns where the user goes next — the server-setup
  /// screen closes the sign-in screens and shows the message, where another
  /// server or database can be picked. Without one (re-signing in from the
  /// account list, where no such screen is beneath this one) the message is
  /// shown inline under the form instead.
  final void Function(String message)? onDatabaseExpired;

  const CredentialsScreen({
    super.key,
    required this.url,
    required this.database,
    this.isAddingAccount = false,
    this.prefilledUsername,
    this.onDatabaseExpired,
  });

  @override
  State<CredentialsScreen> createState() => _CredentialsScreenState();
}

class _CredentialsScreenState extends State<CredentialsScreen> {
  late LoginProvider _provider;

  /// Control when to show validation messages
  bool _shouldValidate = false;

  /// Track field-level errors
  bool emailHasError = false;
  bool passwordHasError = false;

  /// General/inline error shown under fields
  String? inlineError;

  /// Set by [_addNewAccount] when the account being added was refused for a
  /// reason that has to be shown as a blocking dialog instead of inline text.
  bool _lastAddAccountModuleMissing = false;
  AccessDenial? _lastAddAccountDenial;
  bool _lastAddAccountExpired = false;

  /// Focus management
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _provider = LoginProvider();

    /// Set the URL and database from the previous screen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // `widget.url` already includes its protocol. Let the provider split
      // it into protocol + host instead of placing `https://...` in the host
      // controller, which would later build a malformed URL for OTP/session
      // restoration.
      _provider.setUrlFromFullUrl(widget.url);
      _provider.setDatabase(widget.database);

      /// Set prefilled username if provided
      if (widget.prefilledUsername != null &&
          widget.prefilledUsername!.isNotEmpty) {
        _provider.emailController.text = widget.prefilledUsername!;
      }

      // Smart autofocus: if email is empty, focus email; otherwise focus password
      if (mounted) {
        if (_provider.emailController.text.isEmpty) {
          FocusScope.of(context).requestFocus(_emailFocus);
        } else {
          FocusScope.of(context).requestFocus(_passwordFocus);
        }
      }
    });
  }

  /// Access Denied retains its existing behavior: abandon the whole Add
  /// Account flow and return to the account that launched it.
  void _returnToPreviousAccount() {
    final navigator = Navigator.of(context);
    for (var i = 0; i < 2 && navigator.canPop(); i++) {
      navigator.pop();
    }
  }

  /// The password was accepted but the database's subscription has expired.
  /// Not a dialog: the account was fine, and retyping nothing here can help.
  void _showDatabaseExpired(String message) {
    final onExpired = widget.onDatabaseExpired;
    if (onExpired != null) {
      onExpired(message);
      return;
    }
    setState(() => inlineError = message);
  }

  /// Unified submit handler used by both the Sign In button and Enter key on password field
  Future<void> _handleSubmit(LoginProvider provider) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _shouldValidate = true;
    });
    final formValid = provider.formKey.currentState?.validate() ?? false;
    setState(() {
      emailHasError = provider.emailController.text.isEmpty;
      final pwd = provider.passwordController.text;
      passwordHasError = pwd.isEmpty || pwd.isEmpty;
      inlineError = null;
    });

    if (!formValid) {
      await HapticFeedback.lightImpact();
      return;
    }

    if (widget.isAddingAccount) {
      _lastAddAccountModuleMissing = false;
      _lastAddAccountDenial = null;
      _lastAddAccountExpired = false;

      final success = await _addNewAccount(provider);
      if (!mounted) return;
      if (success) {
        await HapticsService.success();
        if (!mounted) return;
        setState(() {
          inlineError = null;
        });
      } else if (_lastAddAccountExpired) {
        _showDatabaseExpired(DatabaseExpiredException.message);
      } else if (_lastAddAccountDenial != null) {
        final screenContext = context;
        setState(() {
          inlineError = null;
          provider.errorMessage = null;
        });
        // Match the reference CredentialsScreen flow: the dialog owns the
        // Add Account exit and returns to the account that started it.
        showAccessDeniedDialog(
          context,
          denial: _lastAddAccountDenial!,
          onClose: () {
            final navigator = Navigator.of(screenContext);
            for (var i = 0; i < 2 && navigator.canPop(); i++) {
              navigator.pop();
            }
          },
        );
      } else if (_lastAddAccountModuleMissing) {
        final screenContext = context;
        setState(() {
          inlineError = null;
          provider.errorMessage = null;
        });
        showModuleMissingDialog(
          context,
          onClose: () {
            final navigator = Navigator.of(screenContext);
            for (var i = 0; i < 2 && navigator.canPop(); i++) {
              navigator.pop();
            }
          },
        );
      } else if (provider.errorMessage != null) {
        await HapticsService.error();
        if (!mounted) return;
        setState(() {
          inlineError = provider.errorMessage;
        });
      } else {
        // The attempt failed but deliberately left no message — the 2FA
        // case, which has already pushed the OTP screen on top of this one.
        setState(() {
          inlineError = null;
        });
      }
    } else {
      final biometricContext = BiometricContextService();
      biometricContext.startAccountOperation('login');

      final ok = await provider.login(context);

      if (!mounted) return;

      switch (ok) {
        case LoginResult.success:
          setState(() {
            inlineError = null;
          });

          await Future.delayed(const Duration(milliseconds: 100));

          /// Save autofill data and finish autofill context
          TextInput.finishAutofillContext(shouldSave: true);
          final expense = context.read<ExpenseProvider>();
          final commonProvider = context.read<CommonProvider>();
          final bottom = context.read<BottomNavProvider>();

          expense.reset();
          commonProvider.reset();
          bottom.changeIndex(0);

          Navigator.of(context).pushAndRemoveUntil(
            dynamicRoute(context, const AppEntry()),

            /// dynamicRoute(context, const OtpPage()),
            (route) => false,
          );
          break;

        case LoginResult.twoFactorRequired:
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TotpPage(
                protocol: provider.selectedProtocol,
                serverUrl: provider.getFullUrl(),
                database: provider.database!,
                username: provider.emailController.text.trim(),
                password: provider.passwordController.text.trim(),
                addaccount: widget.isAddingAccount,
                onDatabaseExpired: widget.onDatabaseExpired,
              ),
            ),
          );
          break;
        case LoginResult.databaseExpired:
          _showDatabaseExpired(
            provider.errorMessage ?? DatabaseExpiredException.message,
          );
          break;
        case LoginResult.invalidCredentials:
          setState(
            () => inlineError =
                provider.errorMessage ?? 'Invalid username or password',
          );
          break;

        case LoginResult.networkError:
          setState(
            () => inlineError = provider.errorMessage ?? 'Network error',
          );
          break;

        // Both refusals below are shown as blocking dialogs rather than inline
        // text: the user cannot fix either by retyping the form, so the message
        // must not be something they can scroll past.
        case LoginResult.moduleMissing:
          setState(() {
            inlineError = null;
            provider.errorMessage = null;
          });
          showModuleMissingDialog(context);
          break;

        case LoginResult.accessDenied:
          setState(() {
            inlineError = null;
            provider.errorMessage = null;
          });
          showAccessDeniedDialog(
            context,
            denial: provider.accessDenial ?? AccessDenial.noExpenseAccess,
          );
          break;
      }
    }
  }

  @override
  void dispose() {
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _provider.dispose();
    super.dispose();
  }

  Future<bool> _addNewAccount(LoginProvider provider) async {
    // Cleared up front the same way [LoginProvider.login] clears it, so a
    // message left over from the previous attempt cannot be shown while this
    // one is still running.
    provider.errorMessage = null;
    provider.setBusy(true);

    try {
      /// Mark as account operation to prevent biometric prompt
      final biometricContext = BiometricContextService();
      biometricContext.startAccountOperation('add_account');

      /// Derive serverUrl and database from passed params or current session
      final sessionService = SessionService.instance;
      final current = sessionService.currentSession;
      String serverUrl = widget.url.isNotEmpty
          ? widget.url
          : (current?.serverUrl ?? '');
      String database = widget.database.isNotEmpty
          ? widget.database
          : (current?.database ?? '');

      /// Ensure URL has scheme to avoid: Bad state: Cannot use origin without a scheme
      serverUrl = _ensureScheme(serverUrl);

      // A server that hides its database list and picks its own: the name is
      // read through its login form.
      if (serverUrl.isNotEmpty && database.isEmpty) {
        final resolved = await provider.resolveServerDatabase(
          serverUrl: serverUrl,
          userLogin: provider.emailController.text.trim(),
          password: provider.passwordController.text,
        );
        if (!resolved) {
          biometricContext.endAccountOperation('add_account');
          return false;
        }
        database = provider.database!;
      }

      if (serverUrl.isEmpty || database.isEmpty) {
        provider.errorMessage =
            'Server URL or Database is missing. Please go back and try again.';
        biometricContext.endAccountOperation('add_account');
        return false;
      }

      /// Authenticate with the new credentials
      final newSession = await OdooSessionManager.authenticate(
        serverUrl: serverUrl,
        database: database,
        username: provider.emailController.text.trim(),
        password: provider.passwordController.text,
      );

      if (newSession == null) {
        provider.errorMessage =
            'Authentication failed. Please check your credentials.';
        biometricContext.endAccountOperation('add_account');
        return false;
      }

      // `authenticate` already made the new session active inside
      // OdooSessionManager, so every refusal below has to put the previous
      // account back before returning — otherwise a rejected "add account"
      // would silently sign the user out of the account they were using.
      final accessService = ExpenseAccessService();

      final expenseInstalled = await accessService.isExpenseModuleInstalled();

      if (!expenseInstalled) {
        if (current != null) {
          await OdooSessionManager.updateSession(current);
        }

        _lastAddAccountModuleMissing = true;
        biometricContext.endAccountOperation('add_account');
        provider.errorMessage = null;
        return false;
      }

      final denial = await accessService.checkUserAccess();
      if (denial != null) {
        if (current != null) {
          await OdooSessionManager.updateSession(current);
        }
        biometricContext.endAccountOperation('add_account');
        _lastAddAccountDenial = denial;
        provider.errorMessage = denial.message;
        return false;
      }

      final client = await OdooSessionManager.getClientEnsured();

      final userCompanies = await OdooSessionManager.getAllowedCompaniesList();

      final allowed = userCompanies.map((e) => e['id'] as int).toList();

      final selectedCompany = newSession.companyId;
      final fixedSession = newSession.copyWith(
        selectedCompanyId: selectedCompany,
        allowedCompanyIds: newSession.allowedCompanyIds,
      );
      await fixedSession.saveToPrefs();
      await OdooSessionManager.updateSession(fixedSession);
      sessionService.updateSession(fixedSession);

      // Register the validated account before making it current. This is the
      // same order used by the To-do app and by this app's OTP path, so the
      // account switcher and OdooSessionManager always describe the same
      // active account.
      await sessionService.storeAccount(
        fixedSession,
        provider.passwordController.text,
        markAsCurrent: true,
      );

      Provider.of<CommonProvider>(context, listen: false).reset();
      Provider.of<ExpenseProvider>(context, listen: false).reset();

      /// Persist server URL history and server->database mapping for reuse
      try {
        final prefs = await SharedPreferences.getInstance();
        // Save URL history (keep most recent first, max 10)
        List<String> urls = prefs.getStringList('previous_server_urls') ?? [];
        if (!urls.contains(serverUrl)) {
          urls.insert(0, serverUrl);
          if (urls.length > 10) {
            urls = urls.take(10).toList();
          }
          await prefs.setStringList('previous_server_urls', urls);
        }

        /// Save mapping: server -> database
        await prefs.setString('server_db_$serverUrl', database);
        await OdooServerDatabase.rememberDatabase(serverUrl, database);
      } catch (_) {
        /// Non-fatal: ignore persistence errors
      }

      /// Switch to the new account
      await sessionService.switchToAccount(fixedSession);

      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          dynamicRoute(context, const AppEntry()),
          (route) => false,
        );
      }

      biometricContext.endAccountOperation('add_account');
      return true;
    } on DatabaseExpiredException {
      // `authenticate` refuses before it publishes anything, so unlike the
      // module and access refusals above there is no previous account to put
      // back.
      provider.errorMessage = DatabaseExpiredException.message;
      _lastAddAccountExpired = true;
      BiometricContextService().endAccountOperation('add_account');
      return false;
    } catch (e) {
      if (isTwoFactorError(e)) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TotpPage(
              protocol: provider.selectedProtocol,
              serverUrl: provider.getFullUrl(),
              database: provider.database!,
              username: provider.emailController.text.trim(),
              password: provider.passwordController.text.trim(),
              addaccount: widget.isAddingAccount,
              onDatabaseExpired: widget.onDatabaseExpired,
            ),
          ),
        );
        provider.errorMessage = 'Account protected by 2FA';
        return false;
      }
      provider.errorMessage = authFailureMessage(
        e,
        fallback:
            'Failed to add account. Please check your credentials and '
            'server settings.',
      );
      final biometricContext = BiometricContextService();
      biometricContext.endAccountOperation('add_account');

      return false;
    } finally {
      provider.setBusy(false);
    }
  }

  /// Ensures the URL has a scheme (http/https). Defaults to https if missing.
  String _ensureScheme(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return trimmed;
    final hasScheme =
        trimmed.startsWith('http://') || trimmed.startsWith('https://');
    return hasScheme ? trimmed : 'https://$trimmed';
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _provider,
      child: Consumer<LoginProvider>(
        builder: (context, provider, child) {
          // Sync inlineError with provider.errorMessage
          if (provider.errorMessage != inlineError) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                inlineError = provider.errorMessage;
              });
            });
          }

          return LoginLayout(
            title: widget.isAddingAccount ? 'Add Account' : 'Sign In',
            subtitle: widget.isAddingAccount
                ? 'Enter credentials for the new account'
                : 'Enter your credentials to continue',
            backButton: Positioned(
              top: 24,
              left: 0,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  borderRadius: BorderRadius.circular(32),
                  child: Container(
                    height: 64,
                    width: 64,
                    alignment: Alignment.center,
                    child: const HugeIcon(
                      icon: HugeIcons.strokeRoundedArrowLeft01,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
            child: Form(
              key: provider.formKey,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    /// Email Field
                    LoginTextField(
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      controller: provider.emailController,
                      hint: 'Email',
                      prefixIcon: HugeIcon(icon: HugeIcons.strokeRoundedMail01),
                      keyboardType: TextInputType.emailAddress,
                      enabled: !provider.disableFields,
                      focusNode: _emailFocus,
                      textInputAction: TextInputAction.next,
                      hasError: emailHasError,
                      autovalidateMode: _shouldValidate
                          ? AutovalidateMode.onUserInteraction
                          : AutovalidateMode.disabled,
                      validator: (value) {
                        if (provider.isLoadingDatabases || !_shouldValidate) {
                          return null;
                        }
                        if (value == null || value.isEmpty) {
                          return 'Email is required';
                        }
                        return null;
                      },
                      onChanged: (val) {
                        setState(() {
                          emailHasError = val.isEmpty;
                          if (inlineError != null) {
                            inlineError = null;
                          }
                        });
                      },
                      onFieldSubmitted: (_) {
                        FocusScope.of(context).requestFocus(_passwordFocus);
                      },
                    ),
                    const SizedBox(height: 16),

                    /// Password Field
                    LoginTextField(
                      autofillHints: const [AutofillHints.password],
                      controller: provider.passwordController,
                      hint: 'Password',
                      prefixIcon: HugeIcon(
                        icon: HugeIcons.strokeRoundedLockPassword,
                      ),
                      obscureText: provider.obscurePassword,
                      enabled: !provider.disableFields,
                      focusNode: _passwordFocus,
                      textInputAction: TextInputAction.done,
                      hasError: passwordHasError,
                      autovalidateMode: _shouldValidate
                          ? AutovalidateMode.onUserInteraction
                          : AutovalidateMode.disabled,
                      validator: (value) {
                        if (provider.isLoadingDatabases || !_shouldValidate) {
                          return null;
                        }
                        if (value == null || value.isEmpty) {
                          return 'Password is required';
                        }
                        if (value.isEmpty) {
                          return 'Password must be at least 1 characters';
                        }
                        return null;
                      },
                      suffixIcon: IconButton(
                        icon: Icon(
                          provider.obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: Colors.black54,
                          size: 20,
                        ),
                        onPressed: provider.togglePasswordVisibility,
                      ),
                      onChanged: (val) {
                        setState(() {
                          passwordHasError = val.isEmpty || val.isEmpty;
                          if (inlineError != null) {
                            inlineError = null;
                          }
                        });
                      },
                      onFieldSubmitted: (_) async {
                        if (!(provider.isLoading ||
                            provider.isLoadingDatabases)) {
                          await _handleSubmit(provider);
                        }
                      },
                    ),
                    const SizedBox(height: 8),

                    /// Forgot Password Button
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            dynamicRoute(
                              context,
                              ResetPasswordScreen(
                                url: widget.url,
                                database: widget.database,
                              ),
                            ),
                          );
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Forgot Password?',
                          style: GoogleFonts.manrope(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),

                    /// Error display
                    LoginErrorDisplay(error: inlineError),

                    /// Sign In Button
                    LoginButton(
                      text: widget.isAddingAccount ? 'Add Account' : 'Sign In',
                      isLoading: provider.isLoading,
                      loadingWidget: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            widget.isAddingAccount
                                ? 'Adding Account'
                                : 'Signing In',
                            style: GoogleFonts.manrope(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(width: 12),
                          LoadingWidget(
                            color: Colors.white,
                            size: 28,
                            variant: LoadingVariant.staggeredDots,
                          ),
                        ],
                      ),
                      onPressed:
                          provider.isLoading || provider.isLoadingDatabases
                          ? null
                          : () async {
                              await _handleSubmit(provider);
                            },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
