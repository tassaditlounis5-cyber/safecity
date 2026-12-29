import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../state/auth_provider.dart';

/// Inscription en 3 étapes : identité → contact → mot de passe.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  static const _steps = 3;
  int _step = 0;
  bool _loading = false;

  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _pwd = TextEditingController();

  bool get _hasUpper => _pwd.text.contains(RegExp(r'[A-Z]'));
  bool get _hasDigit => _pwd.text.contains(RegExp(r'[0-9]'));
  bool get _hasLen => _pwd.text.length >= 8;

  bool get _phoneValid => RegExp(r'^0[5-7][0-9]{8}$').hasMatch(_phone.text.trim());
  bool get _emailValid =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.text.trim());

  bool get _canNext => switch (_step) {
        0 => _first.text.trim().length >= 2 && _last.text.trim().length >= 2,
        1 => _phoneValid && _emailValid,
        _ => _hasUpper && _hasDigit && _hasLen,
      };

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _email, _pwd]) {
      c.dispose();
    }
    super.dispose();
  }

  void _back() {
    if (_step == 0) {
      context.go('/splash');
    } else {
      setState(() => _step--);
    }
  }

  Future<void> _next() async {
    if (_step < _steps - 1) {
      setState(() => _step++);
      return;
    }
    setState(() => _loading = true);
    final error = await context.read<AuthProvider>().register(
          firstName: _first.text.trim(),
          lastName: _last.text.trim(),
          phone: _phone.text.trim(),
          email: _email.text.trim(),
          password: _pwd.text,
        );
    if (!mounted) return; // inscription réussie : le routeur ouvre la carte
    setState(() => _loading = false);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['Comment vous\nappelez-vous ? 👋', 'Comment vous\njoindre ? 📱', 'Créez votre\nmot de passe. 🔒'];
    final subs = [
      'Votre nom permettra aux voisins et aux autorités de mieux vous identifier.',
      'Votre numéro et votre e-mail servent à sécuriser votre compte et à vous envoyer les suivis.',
      'Afin de sécuriser votre compte, nous vous prions de créer un mot de passe.',
    ];

    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 24, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: BackBar(label: 'Étape précédente', onTap: _back),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                child: Row(
                  children: [
                    for (var i = 0; i < _steps; i++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          height: 4,
                          margin: EdgeInsets.only(right: i == _steps - 1 ? 0 : 5),
                          decoration: BoxDecoration(
                            color: i <= _step ? Colors.white : Colors.white.withOpacity(.45),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 34, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titles[_step],
                          style: const TextStyle(
                              fontSize: 26,
                              height: 1.2,
                              fontWeight: FontWeight.w800,
                              color: AppColors.navy)),
                      const SizedBox(height: 18),
                      Text(subs[_step], style: const TextStyle(fontSize: 15, height: 1.5)),
                      const SizedBox(height: 30),
                      if (_step == 0) ...[
                        IconField(
                          controller: _first,
                          label: 'Prénom',
                          icon: Icons.person_outline_rounded,
                          iconBg: const Color(0xFFFFE0E5),
                          iconColor: AppColors.coral,
                          valid: _first.text.trim().length >= 2,
                          onChanged: (_) => setState(() {}),
                        ),
                        IconField(
                          controller: _last,
                          label: 'Nom',
                          icon: Icons.badge_outlined,
                          iconBg: const Color(0xFFDDEBFF),
                          iconColor: AppColors.blue,
                          valid: _last.text.trim().length >= 2,
                          onChanged: (_) => setState(() {}),
                        ),
                      ],
                      if (_step == 1) ...[
                        IconField(
                          controller: _phone,
                          label: 'Numéro de téléphone (06 / 07 / 05…)',
                          icon: Icons.phone_outlined,
                          iconBg: const Color(0xFFD7F5E8),
                          iconColor: AppColors.teal,
                          keyboardType: TextInputType.phone,
                          valid: _phoneValid,
                          onChanged: (_) => setState(() {}),
                        ),
                        IconField(
                          controller: _email,
                          label: 'Adresse e-mail',
                          icon: Icons.mail_outline_rounded,
                          iconBg: const Color(0xFFE8E3FF),
                          iconColor: AppColors.purple,
                          keyboardType: TextInputType.emailAddress,
                          valid: _emailValid,
                          onChanged: (_) => setState(() {}),
                        ),
                      ],
                      if (_step == 2) ...[
                        IconField(
                          controller: _pwd,
                          label: 'Votre mot de passe',
                          icon: Icons.lock_outline_rounded,
                          iconBg: const Color(0xFFD7F5E8),
                          iconColor: AppColors.teal,
                          obscure: true,
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: 18),
                        _Rule('au moins ', 'une majuscule', _hasUpper),
                        _Rule('au moins ', 'un chiffre', _hasDigit),
                        _Rule('au moins ', '8 caractères', _hasLen),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 26),
                child: PrimaryButton(
                  label: _step == _steps - 1 ? 'Créer mon compte' : 'Suivant',
                  loading: _loading,
                  onPressed: _canNext ? _next : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule(this.prefix, this.strong, this.ok);
  final String prefix;
  final String strong;
  final bool ok;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ok ? AppColors.teal : Colors.white,
                border: Border.all(color: ok ? AppColors.teal : AppColors.grey),
              ),
              child: Icon(Icons.check_rounded,
                  size: 18, color: ok ? Colors.white : AppColors.grey.withOpacity(.5)),
            ),
            const SizedBox(width: 14),
            Text.rich(TextSpan(
              style: const TextStyle(fontSize: 15),
              children: [
                const TextSpan(text: 'Doit contenir '),
                TextSpan(text: prefix),
                TextSpan(
                    text: strong,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: AppColors.navy)),
              ],
            )),
          ],
        ),
      );
}
