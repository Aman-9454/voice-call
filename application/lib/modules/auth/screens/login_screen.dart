import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_strings.dart';
import '../../../roots/routes.dart';
import '../../../services/network_exceptions.dart';
import '../../../utils/ui_actions.dart';
import '../providers/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.signUp = false});

  final bool signUp;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    hideKeyboard();
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = ref.read(authProvider);
    try {
      final email = _email.text.trim();
      widget.signUp
          ? await auth.register(_name.text.trim(), email, _password.text)
          : await auth.login(email, _password.text);
      if (!mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.home, (_) => false);
    } on NetworkException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signUp = widget.signUp;
    return Scaffold(
      appBar: AppBar(
        title: Text(signUp ? AppStrings.createAccount : AppStrings.login),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (signUp)
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Your name'),
                validator: (v) => v!.trim().isEmpty ? 'Enter your name' : null,
              ),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Email'),
              validator: (v) => v!.contains('@') ? null : 'Enter your email',
            ),
            TextFormField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
              validator: (v) => v!.length >= 8 ? null : 'At least 8 characters',
              onFieldSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(signUp ? AppStrings.signUp : AppStrings.login),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).pushReplacementNamed(
                      signUp ? AppRoutes.login : AppRoutes.signup,
                    ),
              child: Text(
                signUp ? AppStrings.haveAccount : AppStrings.newAccount,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
