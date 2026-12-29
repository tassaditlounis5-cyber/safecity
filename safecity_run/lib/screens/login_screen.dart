import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../core/config.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../state/auth_provider.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _id = TextEditingController();
  final _pwd = TextEditingController();
  bool _loading = false;
  bool _citizenMode = false; // bouton « Citoyen » : champs vides, vous saisissez vos informations

  bool get _idValid {
    final v = _id.text.trim();
    final isEmail = v.contains('@') && v.contains('.') && v.length > 5;
    final isPhone = RegExp(r'^[0-9+ ]{9,15}$').hasMatch(v);
    return isEmail || isPhone;
  }

  bool get _pwdValid => _pwd.text.length >= 6;
  bool get _canSubmit => _idValid && _pwdValid;

  @override
  void dispose() {
    _id.dispose();
    _pwd.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    final error = await context.read<AuthProvider>().login(_id.text.trim(), _pwd.text);
    if (!mounted) return; // connexion réussie : le routeur a déjà ouvert l'espace du rôle
    setState(() => _loading = false);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
    }
  }

  void _fillDemo(String email, String password) {
    _id.text = email;
    _pwd.text = password;
    setState(() => _citizenMode = false);
  }

  /// Bouton « Citoyen » : vide les champs, sans aucun exemple.
  void _citizenEmpty() {
    _id.clear();
    _pwd.clear();
    setState(() => _citizenMode = true);
  }

  Future<void> _editServer() async {
    final ctrl = TextEditingController(text: ApiConfig.baseUrl);
    final messenger = ScaffoldMessenger.of(context);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Adresse du serveur',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(hintText: 'http://192.168.1.10:8000'),
            ),
            const SizedBox(height: 10),
            const Text(
              'Émulateur Android : http://10.0.2.2:8000\n'
              "Vrai téléphone : http://IP_DU_PC:8000 (même Wi-Fi que l'ordinateur)",
              style: TextStyle(fontSize: 11.5, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            style: FilledButton.styleFrom(backgroundColor: AppColors.coral),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved == null) return;
    await ApiConfig.save(saved);
    if (!mounted) return;
    setState(() {});
    messenger.showSnackBar(SnackBar(content: Text('Serveur : ${ApiConfig.baseUrl}')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GradientBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight - 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BackBar(label: 'Retour', onTap: () => context.go('/splash')),
                    const SizedBox(height: 24),
                    const SafeCityLogo(size: 64),
                    const SizedBox(height: 14),
                    const Text('Connexion',
                        style: TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navy,
                            letterSpacing: -1)),
                    const SizedBox(height: 6),
                    const Text.rich(TextSpan(
                      style: TextStyle(fontSize: 14, height: 1.5),
                      children: [
                        TextSpan(text: 'Connectez-vous pour continuer\nsur '),
                        TextSpan(
                            text: 'SafeCity',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        TextSpan(text: '.'),
                      ],
                    )),
                    const SizedBox(height: 36),
                    IconField(
                      controller: _id,
                      label: 'Votre e-mail ou téléphone',
                      icon: Icons.person_outline_rounded,
                      iconBg: const Color(0xFFFFE0E5),
                      iconColor: AppColors.coral,
                      keyboardType: TextInputType.emailAddress,
                      valid: _idValid,
                      onChanged: (_) => setState(() {}),
                    ),
                    IconField(
                      controller: _pwd,
                      label: 'Votre mot de passe',
                      icon: Icons.lock_outline_rounded,
                      iconBg: const Color(0xFFD7F5E8),
                      iconColor: AppColors.teal,
                      obscure: true,
                      valid: _pwdValid,
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: GestureDetector(
                        onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    "Mot de passe oublié : contactez le service d'authenticité (fonction à venir)."))),
                        child: const Text('Mot de passe oublié',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.underline,
                                color: AppColors.navy)),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Center(
                      child: Column(
                        children: [
                          const Text("Je n'ai pas encore de compte.",
                              style: TextStyle(fontSize: 13)),
                          const SizedBox(height: 4),
                          GestureDetector(
                            onTap: () => context.go('/register'),
                            child: const Text("M'inscrire",
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    decoration: TextDecoration.underline,
                                    color: AppColors.navy)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Center(
                      child: Text('COMPTES DE DÉMONSTRATION · touchez pour remplir',
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.muted)),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AppChip('Citoyen',
                            selected: _citizenMode,
                            onTap: _citizenEmpty),
                        AppChip("Service d'authenticité",
                            selected: _id.text == 'samy@exemple.dz',
                            onTap: () => _fillDemo('samy@exemple.dz', 'MotDePasse2')),
                        AppChip('Administrateur',
                            selected: _id.text == 'nesrine@exemple.dz',
                            onTap: () => _fillDemo('nesrine@exemple.dz', 'MotDePasse1')),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: GestureDetector(
                        onTap: _editServer,
                        child: Text('Serveur : ${ApiConfig.baseUrl}  ·  modifier',
                            style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.muted,
                                decoration: TextDecoration.underline)),
                      ),
                    ),
                    const SizedBox(height: 28),
                    PrimaryButton(
                      label: 'Connexion',
                      loading: _loading,
                      onPressed: _canSubmit ? _submit : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}