import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers.dart';
import '../../../core/services/auth_service.dart';
import '../../../core/services/registration_service.dart';
import '../../../core/utils/app_theme.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _inviteCodeController = TextEditingController();

  // Google sign-in still goes through the invite gate: the code is checked
  // before the OAuth redirect and replayed once the session comes back.
  static const bool _enableGoogleSignIn = true;

  bool _isLogin = true;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _showForgotPassword = false;
  bool _rememberEmail = true;
  String? _errorMessage;
  String? _inviteMessage;

  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeIn);
    _animController.forward();
    _restorePendingInvite();
    _restoreRememberedEmail();
  }

  /// Pre-fill the email typed last time on this device/browser.
  Future<void> _restoreRememberedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(AuthService.rememberedEmailKey) ?? '';
    if (!mounted || email.isEmpty) return;
    setState(() => _emailController.text = email);
  }

  /// Only the address is kept — never the password, and never the session.
  Future<void> _saveRememberedEmail() async {
    final prefs = await SharedPreferences.getInstance();
    if (_rememberEmail) {
      await prefs.setString(
          AuthService.rememberedEmailKey, _emailController.text.trim());
    } else {
      await prefs.remove(AuthService.rememberedEmailKey);
    }
  }

  /// A group link opened before signing in leaves its code behind; that code
  /// doubles as an invite, so the form arrives pre-filled and on the sign-up
  /// side rather than making the person hunt for it again.
  Future<void> _restorePendingInvite() async {
    final registration = ref.read(registrationServiceProvider);
    final pending = await registration.pendingInviteCode();
    if (!mounted || pending.isEmpty) return;
    setState(() {
      _inviteCodeController.text = pending;
      _isLogin = false;
    });
  }

  /// Where to land once there is both a session and an account.
  Future<void> _goAfterSignIn() async {
    await _saveRememberedEmail();
    final registration = ref.read(registrationServiceProvider);
    final joinCode = await registration.takePendingJoinCode();
    if (!mounted) return;
    context.go(joinCode.isEmpty ? '/home' : '/join/$joinCode');
  }

  /// Confirms the invite code before an account is created anywhere.
  Future<bool> _acceptInviteCode(String code) async {
    final registration = ref.read(registrationServiceProvider);
    final check = await registration.checkInviteCode(code);
    if (!check.valid) {
      if (mounted) {
        setState(() =>
            _errorMessage = check.reason ?? 'That invite code is not valid');
      }
      return false;
    }
    await registration.rememberInviteCode(code);
    if (mounted) setState(() => _inviteMessage = check.description);
    return true;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _confirmPasswordController.dispose();
    _inviteCodeController.dispose();
    _animController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authService = ref.read(authServiceProvider);
      final registration = ref.read(registrationServiceProvider);

      if (_showForgotPassword) {
        await authService.sendPasswordResetEmail(_emailController.text.trim());
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Password reset email sent! Check your inbox.'),
              backgroundColor: AppTheme.successColor,
            ),
          );
          setState(() => _showForgotPassword = false);
        }
      } else if (_isLogin) {
        await authService.signInWithEmail(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );

        // The account itself lives in our backend. A signup whose backend call
        // could not run yet (email confirmation, a dropped connection) is
        // finished here, from the invite code kept on the device.
        final result = await registration.ensureRegistered();
        if (result.outcome == RegistrationOutcome.needsInvite) {
          // Not registered and no valid invite — surface it, don't proceed.
          await authService.signOut();
          setState(() =>
              _errorMessage = result.message ?? 'An invite code is required.');
          return;
        }

        if (mounted) await _goAfterSignIn();
      } else {
        if (_passwordController.text != _confirmPasswordController.text) {
          setState(() => _errorMessage = 'Passwords do not match');
          return;
        }

        // Check the invite before any account exists, so a typo costs nothing.
        final inviteCode = _inviteCodeController.text.trim();
        if (!await _acceptInviteCode(inviteCode)) return;

        final res = await authService.signUpWithEmail(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          displayName: _nameController.text.trim(),
        );

        // Email-confirmation projects return no session at signup; the user
        // must confirm before they can sign in.
        if (res.session == null) {
          if (mounted) {
            setState(() {
              _isLogin = true;
              _errorMessage = null;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                    'Check your email to confirm your account, then sign in.'),
                backgroundColor: AppTheme.successColor,
              ),
            );
          }
          return;
        }

        // Session present — register with the backend right away. Anything
        // that fails here stays cached and the first login finishes the job.
        final result = await registration.registerNewAccount(
          email: _emailController.text.trim(),
          name: _nameController.text.trim(),
          password: _passwordController.text,
          inviteCode: inviteCode,
        );
        if (result.outcome == RegistrationOutcome.needsInvite) {
          await authService.signOut();
          setState(() =>
              _errorMessage = result.message ?? 'That invite code is not valid');
          return;
        }

        if (mounted) await _goAfterSignIn();
      }
    } on Exception catch (e) {
      setState(() {
        _errorMessage = _getErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authService = ref.read(authServiceProvider);

      // OAuth navigates away from this screen (a full page redirect on web, the
      // system browser on mobile), so the invite code is verified and stored
      // now. Registration itself happens when the session lands — see the
      // auth listener in app.dart — because this widget may be long gone.
      if (!_isLogin) {
        final inviteCode = _inviteCodeController.text.trim();
        if (inviteCode.isEmpty) {
          setState(() => _errorMessage =
              'Enter your invite code before continuing with Google');
          return;
        }
        if (!await _acceptInviteCode(inviteCode)) return;
      }

      await authService.signInWithGoogle();
    } on Exception catch (e) {
      setState(() {
        _errorMessage = _getErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  String _getErrorMessage(Exception e) {
    final msg = e.toString().toLowerCase();
    if (msg.contains('user-not-found')) {
      return 'No account found with this email';
    }
    if (msg.contains('wrong-password')) return 'Incorrect password';
    if (msg.contains('email-already-in-use')) return 'Email already registered';
    if (msg.contains('weak-password')) return 'Password is too weak';
    if (msg.contains('invalid-email')) return 'Invalid email address';
    if (msg.contains('cancelled')) return 'Sign-in cancelled';
    if (msg.contains('network')) return 'Network error. Check your connection.';
    return 'An error occurred. Please try again.';
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isWide = size.width > 800;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0D0D1A),
              Color(0xFF1A1A2E),
              Color(0xFF16213E),
            ],
          ),
        ),
        // Gradient stays edge-to-edge; the form clears notches and system bars.
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: FadeTransition(
                opacity: _fadeAnim,
                child:
                    isWide ? _buildWideLayout(size) : _buildNarrowLayout(size),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWideLayout(Size size) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // Left: Branding
        SizedBox(
          width: 400,
          child: _buildBranding(),
        ),
        const SizedBox(width: 80),
        // Right: Form
        SizedBox(
          width: 420,
          child: _buildFormCard(),
        ),
      ],
    );
  }

  Widget _buildNarrowLayout(Size size) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildBrandingCompact(),
        const SizedBox(height: 32),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: _buildFormCard(),
        ),
      ],
    );
  }

  Widget _buildBranding() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            gradient: AppTheme.primaryGradient,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryColor.withValues(alpha: 0.4),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(Icons.receipt_long_rounded,
              color: Colors.white, size: 40),
        ),
        const SizedBox(height: 24),
        const Text(
          'SplitLLM',
          style: TextStyle(
            fontSize: 42,
            fontWeight: FontWeight.bold,
            color: Colors.white,
            letterSpacing: -1,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Just another expense splitting app.',
          style: TextStyle(
            fontSize: 18,
            fontStyle: FontStyle.italic,
            color: Colors.white.withValues(alpha: 0.6),
            height: 1.5,
          ),
        ),
      ],
    );
  }

  Widget _buildBrandingCompact() {
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            gradient: AppTheme.primaryGradient,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryColor.withValues(alpha: 0.4),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Icon(Icons.receipt_long_rounded,
              color: Colors.white, size: 36),
        ),
        const SizedBox(height: 16),
        const Text(
          'SplitLLM',
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ],
    );
  }

  Widget _buildFormCard() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.08),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _showForgotPassword
                  ? 'Reset Password'
                  : _isLogin
                      ? 'Welcome Back'
                      : 'Create Account',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _showForgotPassword
                  ? 'Enter your email to receive a reset link'
                  : _isLogin
                      ? 'Sign in to continue'
                      : 'Sign up to get started',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.5),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 28),

            // Error message
            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.errorColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: AppTheme.errorColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline,
                        color: AppTheme.errorColor, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                            color: AppTheme.errorColor, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Name field (sign up only)
            if (!_isLogin && !_showForgotPassword) ...[
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    v == null || v.isEmpty ? 'Name is required' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _inviteCodeController,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Invite Code',
                  prefixIcon: const Icon(Icons.qr_code),
                  helperText: _inviteMessage ??
                      'A friend\'s code, or the code from a group link',
                  helperStyle: TextStyle(
                    color: _inviteMessage != null
                        ? AppTheme.successColor
                        : Colors.white.withValues(alpha: 0.4),
                  ),
                ),
                onChanged: (_) {
                  if (_inviteMessage != null) {
                    setState(() => _inviteMessage = null);
                  }
                },
                validator: (v) =>
                    v == null || v.isEmpty ? 'Invite code is required' : null,
              ),
              const SizedBox(height: 16),
            ],

            // Email
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.email_outlined),
              ),
              validator: (v) {
                if (v == null || v.isEmpty) return 'Email is required';
                if (!v.contains('@')) return 'Enter a valid email';
                return null;
              },
            ),

            // Password fields (not for forgot password)
            if (!_showForgotPassword) ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Password is required';
                  if (v.length < 6) return 'At least 6 characters';
                  return null;
                },
              ),

              // Confirm password (sign up only)
              if (!_isLogin) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  decoration: InputDecoration(
                    labelText: 'Confirm Password',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      onPressed: () => setState(() =>
                          _obscureConfirmPassword = !_obscureConfirmPassword),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Confirm your password';
                    if (v != _passwordController.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                ),
              ],
            ],

            // Remember-me + forgot password
            if (!_showForgotPassword) ...[
              Row(
                children: [
                  Checkbox(
                    value: _rememberEmail,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onChanged: (value) =>
                        setState(() => _rememberEmail = value ?? false),
                  ),
                  Flexible(
                    child: GestureDetector(
                      onTap: () =>
                          setState(() => _rememberEmail = !_rememberEmail),
                      child: Text(
                        'Remember my email',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (_isLogin)
                    TextButton(
                      onPressed: () =>
                          setState(() => _showForgotPassword = true),
                      child: const Text('Forgot Password?'),
                    ),
                ],
              ),
            ],

            const SizedBox(height: 24),

            // Submit button
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _handleSubmit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _showForgotPassword
                            ? 'Send Reset Link'
                            : _isLogin
                                ? 'Sign In'
                                : 'Create Account',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),

            // Google sign in
            if (_enableGoogleSignIn) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Divider(color: Colors.white.withValues(alpha: 0.15)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'OR',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.4),
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Divider(color: Colors.white.withValues(alpha: 0.15)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: OutlinedButton.icon(
                  onPressed: _isLoading ? null : _handleGoogleSignIn,
                  icon: const Icon(Icons.g_mobiledata, size: 24),
                  label: Text(_isLogin
                      ? 'Continue with Google'
                      : 'Sign up with Google'),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],

            const SizedBox(height: 20),

            // Toggle login/signup
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Flexible so the prompt shrinks on narrow screens / large
                // system font scales instead of overflowing the card.
                Flexible(
                  child: Text(
                    _showForgotPassword
                        ? 'Remember your password?'
                        : _isLogin
                            ? "Don't have an account?"
                            : 'Already have an account?',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 14,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      if (_showForgotPassword) {
                        _showForgotPassword = false;
                      } else {
                        _isLogin = !_isLogin;
                      }
                      _errorMessage = null;
                    });
                  },
                  child: Text(
                    _showForgotPassword
                        ? 'Sign In'
                        : _isLogin
                            ? 'Sign Up'
                            : 'Sign In',
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _legalText('By continuing you agree to our '),
                _legalLink(context, 'Terms', '/terms'),
                _legalText(' and '),
                _legalLink(context, 'Privacy Policy', '/privacy'),
                _legalText('.'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Text _legalText(String text) => Text(
        text,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.4),
          fontSize: 12,
        ),
      );

  Widget _legalLink(BuildContext context, String label, String route) {
    return GestureDetector(
      onTap: () => context.push(route),
      child: Text(
        label,
        style: const TextStyle(
          color: AppTheme.primaryColor,
          fontSize: 12,
          decoration: TextDecoration.underline,
          decorationColor: AppTheme.primaryColor,
        ),
      ),
    );
  }
}
