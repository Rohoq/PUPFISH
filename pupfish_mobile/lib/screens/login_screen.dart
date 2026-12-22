import '../services/api_error.dart';
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../services/auth_service.dart';
import '../widgets/space_widgets.dart';
import 'main_navigation_screen.dart';
import 'register_screen.dart';
import 'password_reset_request_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _auth = AuthService();
  bool _loading = false;
  bool _passwordVisible = false;

  Future<void> _login() async {
    if (_loading) return;
    if (_username.text.trim().isEmpty || _password.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Uzupełnij login lub e-mail oraz hasło.')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final ok = await _auth.login(_username.text.trim(), _password.text);
      if (!mounted) return;

      if (ok) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sprawdź nazwę użytkownika i hasło.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(apiErrorMessage(error))));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Expanded(child: BrandMark()),
                      ThemeToggleButton(),
                    ],
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Dobrze Cię widzieć!',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: context.colors.text,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Zaloguj się i wróć do swojej kolekcji.',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: context.colors.muted,
                    ),
                  ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _username,
                    enabled: !_loading,
                    autofillHints: const [AutofillHints.username, AutofillHints.email],
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Login lub e-mail',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _password,
                    enabled: !_loading,
                    autofillHints: const [AutofillHints.password],
                    obscureText: !_passwordVisible,
                    onSubmitted: (_) => _loading ? null : _login(),
                    decoration: InputDecoration(
                      labelText: 'Hasło',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _passwordVisible
                            ? 'Ukryj hasło'
                            : 'Pokaż hasło',
                        onPressed: () => setState(
                          () => _passwordVisible = !_passwordVisible,
                        ),
                        icon: Icon(
                          _passwordVisible
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  ElevatedButton(
                    onPressed: _loading ? null : _login,
                    child: _loading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('Zaloguj się'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const PasswordResetRequestScreen(),
                            ),
                          ),
                    child: const Text('Nie pamiętasz hasła?'),
                  ),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () async {
                            final username = await Navigator.push<String>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const RegisterScreen(),
                              ),
                            );
                            if (mounted && username != null) {
                              _username.text = username;
                            }
                          },
                    child: const Text('Nie masz konta?  Załóż je'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
