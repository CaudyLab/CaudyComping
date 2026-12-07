import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import 'home_screen.dart';

/// Connexion locale : le profil et le mot de passe restent sur l'appareil.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static final RegExp _emailPattern = RegExp(
    r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
  );

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();

  bool _obscure = true;
  bool _busy = false;
  bool _prefilled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_prefilled) return;
    final profile = context.read<AuthProvider>().profile;
    if (profile != null) {
      _emailController.text = profile.email;
      _prefilled = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _goHome() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const HomeScreen()),
    );
  }

  Future<void> _submit(AuthProvider auth, bool creating) async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    FocusScope.of(context).unfocus();

    if (!_emailPattern.hasMatch(email)) {
      _snack('Adresse email invalide.');
      return;
    }
    if (creating) {
      final name = _nameController.text.trim();
      if (name.length < 2) {
        _snack('Indiquez votre nom (2 caractères minimum).');
        return;
      }
      if (password.length < 4) {
        _snack('Choisissez un mot de passe de 4 caractères minimum.');
        return;
      }
      if (_confirmController.text != password) {
        _snack('Les deux mots de passe ne correspondent pas.');
        return;
      }
    } else if (password.isEmpty) {
      _snack('Saisissez votre mot de passe.');
      return;
    }

    setState(() => _busy = true);
    final ok = creating
        ? await auth.createProfile(
            name: _nameController.text.trim(),
            email: email,
            password: password,
          )
        : await auth.signIn(email: email, password: password);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      _goHome();
    } else {
      _snack(auth.error ?? 'Connexion impossible.');
    }
  }

  Future<void> _resetProfile(AuthProvider auth) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Réinitialiser le profil ?'),
        content: const Text(
          'Le profil et le mot de passe seront effacés. Vos spots, '
          'itinéraires, recettes et accessoires sont conservés.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Réinitialiser'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    await auth.resetProfile();
    if (!mounted) return;
    _emailController.clear();
    _passwordController.clear();
    _confirmController.clear();
    _prefilled = false;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final creating = !auth.hasProfile;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      backgroundColor: const Color(0xFF0B1F1A),
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/login.jpg',
            fit: BoxFit.cover,
            alignment: const Alignment(0, -0.45),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, 0.3, 0.52, 1],
                colors: [
                  Color(0x66071210),
                  Color(0x99071210),
                  Color(0xE60B1F1A),
                  Color(0xFF081512),
                ],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(22, 18, 22, 24 + bottomInset),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: math.max(0, constraints.maxHeight - 42),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _BrandHeader(),
                        SizedBox(
                          height: creating
                              ? math.max(24, constraints.maxHeight * 0.12)
                              : math.max(24, constraints.maxHeight * 0.24),
                        ),
                        if (auth.loading)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 24),
                            child: Center(
                              child: CircularProgressIndicator(
                                color: Color(0xFFFC8513),
                              ),
                            ),
                          )
                        else
                          _LoginCard(
                            creating: creating,
                            busy: _busy,
                            obscure: _obscure,
                            error: auth.error,
                            nameController: _nameController,
                            emailController: _emailController,
                            passwordController: _passwordController,
                            confirmController: _confirmController,
                            onToggleObscure: () =>
                                setState(() => _obscure = !_obscure),
                            onSubmit: () => _submit(auth, creating),
                            onForgotPassword: creating
                                ? null
                                : () => _resetProfile(auth),
                            onSkip: _goHome,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFC9F23), Color(0xFFFC6205)],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66FC6205),
                blurRadius: 18,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(
            Icons.local_fire_department,
            color: Colors.white,
            size: 28,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'CAUDY COMPING',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2.2,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'CAMPING • BIVOUAC • OFF-ROAD',
                style: TextStyle(
                  color: Color(0xB3FFFFFF),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.4,
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(100),
            border: Border.all(color: Colors.white24),
          ),
          child: const Text(
            '100 % local',
            style: TextStyle(
              color: Colors.white,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _LoginCard extends StatelessWidget {
  const _LoginCard({
    required this.creating,
    required this.busy,
    required this.obscure,
    required this.error,
    required this.nameController,
    required this.emailController,
    required this.passwordController,
    required this.confirmController,
    required this.onToggleObscure,
    required this.onSubmit,
    required this.onForgotPassword,
    required this.onSkip,
  });

  final bool creating;
  final bool busy;
  final bool obscure;
  final String? error;
  final TextEditingController nameController;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final TextEditingController confirmController;
  final VoidCallback onToggleObscure;
  final VoidCallback onSubmit;
  final VoidCallback? onForgotPassword;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
      decoration: BoxDecoration(
        color: const Color(0xF20E241E),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x59000000),
            blurRadius: 40,
            offset: Offset(0, 20),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            creating ? 'Créez votre profil' : 'Connexion au cœur de l\'aventure',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 23,
              height: 1.15,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            creating
                ? 'Aucune inscription en ligne : votre profil reste dans ce téléphone.'
                : 'Retrouvez vos spots, itinéraires et recettes, même sans réseau.',
            style: const TextStyle(
              color: Color(0xB3FFFFFF),
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),
          if (creating) ...[
            _LoginField(
              controller: nameController,
              label: 'Votre nom',
              icon: Icons.person_outline,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
          ],
          _LoginField(
            controller: emailController,
            label: 'Adresse email',
            icon: Icons.alternate_email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
          ),
          const SizedBox(height: 12),
          _LoginField(
            controller: passwordController,
            label: 'Mot de passe',
            icon: Icons.lock_outline,
            obscure: obscure,
            textInputAction:
                creating ? TextInputAction.next : TextInputAction.done,
            onSubmitted: creating ? null : (_) => onSubmit(),
            suffix: IconButton(
              onPressed: onToggleObscure,
              icon: Icon(
                obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                color: const Color(0xB3FFFFFF),
                size: 20,
              ),
            ),
          ),
          if (creating) ...[
            const SizedBox(height: 12),
            _LoginField(
              controller: confirmController,
              label: 'Confirmer le mot de passe',
              icon: Icons.lock_reset_outlined,
              obscure: obscure,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSubmit(),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(
              error!,
              style: const TextStyle(
                color: Color(0xFFFFB4A1),
                fontSize: 12.5,
              ),
            ),
          ],
          const SizedBox(height: 18),
          _PrimaryButton(
            label: creating ? 'Créer mon profil' : 'Se connecter',
            busy: busy,
            onPressed: busy ? null : onSubmit,
          ),
          const SizedBox(height: 6),
          if (onForgotPassword != null)
            TextButton(
              onPressed: busy ? null : onForgotPassword,
              child: const Text(
                'Mot de passe oublié ? Réinitialiser le profil',
                style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 12.5),
              ),
            ),
          TextButton.icon(
            onPressed: busy ? null : onSkip,
            icon: const Icon(
              Icons.arrow_forward,
              size: 16,
              color: Color(0xFFFC9F23),
            ),
            label: const Text(
              'Découvrir l\'application sans compte',
              style: TextStyle(
                color: Color(0xFFFC9F23),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.offline_bolt_outlined, size: 13, color: Color(0x80FFFFFF)),
              SizedBox(width: 5),
              Text(
                'Données stockées uniquement sur cet appareil',
                style: TextStyle(color: Color(0x80FFFFFF), fontSize: 10.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LoginField extends StatelessWidget {
  const _LoginField({
    required this.controller,
    required this.label,
    required this.icon,
    this.obscure = false,
    this.suffix,
    this.keyboardType,
    this.textInputAction,
    this.autocorrect = true,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool obscure;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool autocorrect;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      autocorrect: autocorrect,
      onSubmitted: onSubmitted,
      style: const TextStyle(color: Colors.white, fontSize: 14.5),
      cursorColor: const Color(0xFFFC9F23),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14),
        prefixIcon: Icon(icon, color: const Color(0xFFFC9F23), size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: const Color(0xFF091A15),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0x33FFFFFF)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0x33FFFFFF)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFFC9F23), width: 1.4),
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFFC6205), Color(0xFFFC9F23)],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66FC6205),
            blurRadius: 20,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 52,
            child: Center(
              child: busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.3,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
