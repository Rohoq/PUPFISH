import 'package:flutter/material.dart';
import '../services/api_error.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/space_widgets.dart';

class PasswordResetRequestScreen extends StatefulWidget {
  const PasswordResetRequestScreen({super.key, this.authService});

  final AuthService? authService;

  @override
  State<PasswordResetRequestScreen> createState() =>
      _PasswordResetRequestScreenState();
}

class _PasswordResetRequestScreenState
    extends State<PasswordResetRequestScreen> {
  late final _auth = widget.authService ?? AuthService();
  final _email = TextEditingController();
  bool _loading = false;
  String? _error;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Wpisz poprawny adres e-mail.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _sent = false;
    });
    try {
      await _auth.requestPasswordReset(email);
      if (mounted) setState(() => _sent = true);
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Odzyskiwanie hasła')),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const BrandMark(),
                const SizedBox(height: 28),
                Text(
                  'Nie pamiętasz hasła?',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: context.colors.text,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Podaj adres e-mail konta. Jeśli jest zarejestrowany, wyślemy na niego jednorazowy link do zmiany hasła.',
                  style: TextStyle(color: context.colors.muted, height: 1.5),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _email,
                  enabled: !_loading,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                    labelText: 'Adres e-mail',
                    prefixIcon: Icon(Icons.mail_outline),
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _loading ? null : _submit,
                  child: _loading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Wyślij link'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: TextStyle(color: context.colors.rose)),
                ],
                if (_sent) ...[
                  const SizedBox(height: 16),
                  SurfaceCard(
                    child: Text(
                      'Jeśli konto z tym adresem istnieje, wyślemy link do zmiany hasła. Sprawdź też folder spam.',
                      style: TextStyle(color: context.colors.green, height: 1.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
