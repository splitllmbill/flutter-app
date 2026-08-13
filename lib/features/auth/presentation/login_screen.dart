import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers.dart';
import '../../../core/services/account_gate.dart';
import '../../../core/utils/app_theme.dart';

class LoginScreen extends ConsumerStatefulWidget {
  /// Invite code carried in from an invite link, pre-filled into the form.
  final String initialInviteCode;

  /// Whether to open on the sign-up form rather than sign-in.
  final bool startOnSignUp;

  const LoginScreen({
    super.key,
    this.initialInviteCode = '',
    this.startOnSignUp = false,
  });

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
  final _otpController = TextEditingController();

  // Feature flag: Google sign-in UI is built but disabled for now.
  static const bool _enableGoogleSignIn = false;

  bool _isLogin = true;
  bool _isOtpMode = false;
  bool _otpSent = false;
  bool _awaitingEmailConfirmation = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _showForgotPassword = false;
  String? _errorMessage;

  bool _signupsDisabled = false;
  String _signupsDisabledMessage = '';
  bool _checkingSignups = false;

  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _inviteCodeController.text = widget.initialInviteCode;
    _isLogin = !widget.startOnSignUp;
    if (!_isLogin) {
      // Delay the check to after the first frame so providers are ready.
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkSignupAvailability());
    }
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeIn);
    _animController.forward();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _confirmPasswordController.dispose();
    _inviteCodeController.dispose();
    _otpController.dispose();
    _animController.dispose();
    super.dispose();
  }

  /// Where to land once authenticated. Someone who arrived from a group invite
  /// link goes back to it rather than to the dashboard — otherwise they sign up
  /// and the invitation quietly evaporates.
  Future<void> _goAfterAuth() async {
    final prefs = await SharedPreferences.getInstance();
    final pendingJoin = prefs.getString(pendingJoinCodeKey) ?? '';
    if (!mounted) return;
    context.go(pendingJoin.isEmpty ? '/home' : '/join/$pendingJoin');
  }

  Future<void> _checkSignupAvailability() async {
    if (_checkingSignups) return;
    setState(() => _checkingSignups = true);
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.get('/db/settings/public');
      final data = res.data as Map<String, dynamic>;
      final enabled = data['signupsEnabled'] == true;
      final maxLimit = data['maxSignupLimit'] ?? 0;
      final currentCount = data['currentUserCount'] ?? 0;

      if (!enabled) {
        setState(() {
          _signupsDisabled = true;
          _signupsDisabledMessage =
              'New registrations are currently disabled by the administrator.';
        });
      } else if (maxLimit > 0 && currentCount >= maxLimit) {
        setState(() {
          _signupsDisabled = true;
          _signupsDisabledMessage =
              'The maximum number of registered users has been reached. '
              'New sign-ups are temporarily disabled.';
        });
      } else {
        setState(() {
          _signupsDisabled = false;
          _signupsDisabledMessage = '';
        });
      }
    } catch (_) {
      // Can't reach the server — allow the form, the backend will enforce.
      setState(() {
        _signupsDisabled = false;
        _signupsDisabledMessage = '';
      });
    } finally {
      if (mounted) setState(() => _checkingSignups = false);
    }
  }


  Future<void> _handlePostLogin(dynamic apiClient) async {
    final authService = ref.read(authServiceProvider);
    final prefs = await SharedPreferences.getInstance();
    final pendingInvite = prefs.getString('pendingInviteCode') ?? '';
    try {
      final res = await apiClient.post('/db/login', data: {
        'email': _emailController.text.trim(),
        if (pendingInvite.isNotEmpty) 'inviteCode': pendingInvite,
      });
      if (AccountStatus.blocks('${(res.data as Map?)?['status'] ?? ''}')) {
        if (mounted) context.go('/complete-signup');
        return;
      }
      await prefs.remove('pendingInviteCode');
    } on DioException catch (e) {
      final detail = e.response?.data is Map ? '${e.response?.data['detail']}' : '';
      if (e.response?.statusCode == 400 && detail.toLowerCase().contains('invite')) {
        await authService.signOut();
        setState(() => _errorMessage = detail);
        return;
      }
    }
    if (mounted) {
      await _goAfterAuth();
    }
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final authService = ref.read(authServiceProvider);
      final apiClient = ref.read(apiClientProvider);

      if (_awaitingEmailConfirmation) {
        // The confirmation link may have been opened on another device. It
        // verifies the account server-side but cannot place a browser session
        // back on this device, so explicitly retry the saved credentials here.
        await authService.signInWithEmail(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
        final prefs = await SharedPreferences.getInstance();
        final response = await apiClient.post('/db/signup', data: {
          'email': _emailController.text.trim(),
          'name': _nameController.text.trim(),
          'inviteCode': _inviteCodeController.text.trim(),
        });
        if (AccountStatus.blocks('${(response.data as Map?)?['status'] ?? ''}')) {
          if (mounted) context.go('/complete-signup');
          return;
        }
        await prefs.remove('pendingInviteCode');
        if (mounted) await _goAfterAuth();
      } else if (_showForgotPassword) {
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
      } else if (_isOtpMode) {
        if (!_otpSent) {
          await authService.signInWithOtp(_emailController.text.trim());
          if (mounted) {
            setState(() {
              _otpSent = true;
              _errorMessage = null;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Verification code sent! Check your email.'),
                backgroundColor: AppTheme.successColor,
              ),
            );
          }
        } else {
          await authService.verifyOtp(_emailController.text.trim(), _otpController.text.trim());
          if (mounted) await _handlePostLogin(apiClient);
        }
      } else if (_isLogin) {
        await authService.signInWithEmail(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
        if (mounted) await _handlePostLogin(apiClient);
      } else {
        if (_passwordController.text != _confirmPasswordController.text) {
          setState(() => _errorMessage = 'Passwords do not match');
          return;
        }

        final res = await authService.signUpWithEmail(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          displayName: _nameController.text.trim(),
        );

        // Cache the invite code so the first login can finish registration even
        // if the /db/signup call below can't run yet.
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
            'pendingInviteCode', _inviteCodeController.text.trim());

        // Email-confirmation projects return no session at signup; the user
        // must confirm before they can sign in.
        if (res.session == null) {
          if (mounted) {
            setState(() {
              _awaitingEmailConfirmation = true;
              _errorMessage = null;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                    'Open the confirmation link anywhere, then return here and tap Continue.'),
                backgroundColor: AppTheme.successColor,
              ),
            );
          }
          return;
        }

        // Session present — register with backend right away.
        try {
          final res = await apiClient.post('/db/signup', data: {
            'email': _emailController.text.trim(),
            'name': _nameController.text.trim(),
            'inviteCode': _inviteCodeController.text.trim(),
          });
          if (AccountStatus.blocks('${(res.data as Map?)?['status'] ?? ''}')) {
            if (mounted) context.go('/complete-signup');
            return;
          }
          await prefs.remove('pendingInviteCode');
        } catch (_) {
          // Left cached; first login will finish registration.
        }

        if (mounted) {
          await _goAfterAuth();
        }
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

      final success = await authService.signInWithGoogle();
      if (success) {
        // Registration itself is handled by backendRegistrationProvider, which
        // also covers the redirect flow where this callback never runs.
        if (mounted) await _goAfterAuth();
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

  String _getErrorMessage(Exception e) {
    final msg = e.toString().toLowerCase();
    if (msg.contains('user-not-found')) {
      return 'No account found with this email';
    }
    if (msg.contains('wrong-password') || msg.contains('invalid login credentials')) return 'Incorrect email or password';
    if (msg.contains('email-already-in-use')) return 'Email already registered';
    if (msg.contains('weak-password')) return 'Password is too weak';
    if (msg.contains('invalid-email')) return 'Invalid email address';
    if (msg.contains('cancelled')) return 'Sign-in cancelled';
    if (msg.contains('network')) return 'Network error. Check your connection.';
    if (msg.contains('email_not_confirmed') || msg.contains('email not confirmed')) return 'Please verify your email address before signing in.';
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
                  : _awaitingEmailConfirmation
                      ? 'Confirm your email'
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
                  : _awaitingEmailConfirmation
                      ? 'After opening the email link—even on another device—return here to continue.'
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

            // Signup disabled warning
            if (!_isLogin && !_showForgotPassword && _signupsDisabled) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.block, color: Colors.orange, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Signups Disabled',
                            style: TextStyle(
                              color: Colors.orange,
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _signupsDisabledMessage,
                            style: TextStyle(
                              color: Colors.orange.withValues(alpha: 0.8),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Name field (sign up only)
            if (!_isLogin && !_showForgotPassword && !_signupsDisabled) ...[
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
                decoration: const InputDecoration(
                  labelText: 'Invite Code',
                  prefixIcon: Icon(Icons.qr_code),
                ),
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

            // Password fields or OTP field (not for forgot password)
            if (!_showForgotPassword) ...[
              const SizedBox(height: 16),
              if (_isOtpMode && _otpSent) ...[
                TextFormField(
                  controller: _otpController,
                  decoration: const InputDecoration(
                    labelText: '6-digit Code',
                    prefixIcon: Icon(Icons.password),
                  ),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Code is required';
                    if (v.length != 6) return 'Enter the 6-digit code';
                    return null;
                  },
                ),
              ] else if (!_isOtpMode) ...[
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
          ],

          // Forgot password link & OTP toggle
            if (_isLogin && !_showForgotPassword) ...[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _isOtpMode = !_isOtpMode;
                        _otpSent = false;
                        _errorMessage = null;
                        _otpController.clear();
                      });
                    },
                    child: Text(_isOtpMode ? 'Use Password Instead' : 'Sign in with Code'),
                  ),
                  if (!_isOtpMode)
                    TextButton(
                      onPressed: () => setState(() => _showForgotPassword = true),
                      child: const Text('Forgot Password?'),
                    ),
                ],
              ),
            ],

            if (_isLogin && !_showForgotPassword) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _isLoading ? null : () => context.push('/device-login'),
                icon: const Icon(Icons.qr_code_2),
                label: const Text('Sign in with QR or device code'),
              ),
            ],

            const SizedBox(height: 24),

            // Submit button
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: (_isLoading || (!_isLogin && !_showForgotPassword && _signupsDisabled)) ? null : _handleSubmit,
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
                            : _awaitingEmailConfirmation
                                ? 'Continue after confirmation'
                            : _isOtpMode
                                ? (_otpSent ? 'Verify Code' : 'Send Code')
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

            // Google sign in (disabled for now)
            // ignore: dead_code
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
                  label: const Text('Continue with Google'),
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
                        _isOtpMode = false;
                        _awaitingEmailConfirmation = false;
                        if (!_isLogin) _checkSignupAvailability();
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
