import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../state/app_state.dart';
import '../theme/theme.dart';
import '../widgets/board.dart' show UnderlineTabs, GlassAppBar;
import '../widgets/brand.dart';
import '../widgets/ds.dart';
import '../widgets/sign_in_marks.dart';

// Sign up and log in (canvas: 1 · Onboarding › Welcome, Sign up: phone,
// Sign up: email, Log in).
//
// The boards lead with a phone number and offer Google, Apple and Facebook.
// Email works today; the others say "Coming soon" until they're wired up
// (texts need the SMS provider; social sign-in needs Firebase Authentication).
// The screens are built as designed now, so switching each one on later is a
// change to its button, not a redesign.

/// One place that says a sign-in method isn't ready yet.
void _comingSoon(BuildContext context, String what) =>
    showToast(context, 'Coming soon', detail: '$what is on its way. Use email for now.', ok: false, aboveTabs: false);

// ─────────────────────────────────────────── Welcome

/// Welcome (canvas: Welcome). A pitch at the top with the logo, a player card
/// with what Tracka does floating around it, "Keep moving forward.", then the
/// ways to start.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final a = context.accent;
    final mq = MediaQuery.of(context);
    // The board is 900 tall. On shorter phones the picture gives up height
    // first, so the buttons always fit without scrolling.
    // The photo runs most of the way down (feedback: less empty black); the
    // words sit over its faded bottom.
    final heroH = (mq.size.height - 330 - mq.padding.top - mq.padding.bottom).clamp(300.0, 640.0);
    void go(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    return Scaffold(
      backgroundColor: Tk.bg,
      // Fills the screen with the buttons at the bottom; on a short phone or
      // with very large text it scrolls instead of cutting anything off.
      body: SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: mq.size.height),
          child: IntrinsicHeight(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _Hero(height: heroH, topInset: mq.padding.top),
              Transform.translate(
                offset: const Offset(0, -90),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    EnterFade(child: Text('Keep moving\nforward.', style: t.displayMedium)),
                    const SizedBox(height: 10),
                    const Text(
                      "Train with a plan, get Pep's read on your videos and show how far you've come.",
                      style: TextStyle(fontSize: 15, height: 1.45, color: Tk.muted),
                    ),
                  ]),
                ),
              ),
              const Spacer(),
              Padding(
                padding: EdgeInsets.fromLTRB(24, 8, 24, 24 + mq.padding.bottom),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  // Canvas "Welcome": one button, then Log in. The ways to sign up
                  // (phone, email, Google, Apple, Facebook) are on the next page.
                  _Cta(label: 'Get started', onTap: () => go(const PhoneScreen())),
                  const SizedBox(height: 12),
                  _SwitchLine(lead: 'Already have an account?', action: 'Log in', onTap: () => go(const AuthScreen(signUp: false)), colour: a.main),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// The top of Welcome: the pitch, the logo, a player card and four chips.
class _Hero extends StatelessWidget {
  const _Hero({required this.height, required this.topInset});

  final double height;
  final double topInset;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    // The screen's width, not a LayoutBuilder: the page measures its height
    // first (IntrinsicHeight), and a LayoutBuilder can't be measured that way.
    final w = MediaQuery.sizeOf(context).width;
    return SizedBox(
      height: height + topInset,
      child: Builder(builder: (context) {
        final k = height / 460; // board positions are for a 460-tall picture
        double y(double v) => topInset + v * k;
        // Canvas "Welcome": a pitch under floodlights, with what Tracka does
        // floating over it in its colours: orange challenge, violet Pep,
        // blue test, lime streak.
        return Stack(clipBehavior: Clip.hardEdge, children: [
          Positioned.fill(
            child: Image.asset('assets/photos/pitch.jpg', fit: BoxFit.cover, errorBuilder: (_, __, ___) => const CustomPaint(painter: PitchPainter())),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.5, 1],
                  colors: [Color(0x80000000), Color(0x66000000), Tk.bg],
                ),
              ),
            ),
          ),
          Positioned(left: 24, top: topInset + 16, child: const TrackaLogo(size: 30)),
          Positioned(
            left: w * 0.05,
            top: y(130),
            child: Transform.rotate(
              angle: -8 * math.pi / 180,
              child: _FloatChip(aura: Aura.orange, photo: 'assets/photos/keepy-ups.jpg', small: 'Challenge of the week', text: 'Weak foot juggle'),
            ),
          ),
          Positioned(
            right: w * 0.05,
            top: y(200),
            child: Transform.rotate(angle: 5 * math.pi / 180, child: _FloatChip(aura: Aura.pep, icon: 'pep', small: 'Pep noticed', text: 'Scanning is sharper')),
          ),
          Positioned(
            left: w * 0.08,
            top: y(292),
            child: Transform.rotate(angle: -4 * math.pi / 180, child: _FloatChip(aura: Aura.blue, photo: 'assets/photos/training.jpg', small: 'Pep test', text: '30 m in 4.6 s')),
          ),
          Positioned(
            right: w * 0.08,
            top: y(310),
            child: Transform.rotate(angle: -6 * math.pi / 180, child: _Streak(colour: a.main, on: a.on)),
          ),
        ]);
      }),
    );
  }
}

/// A grass pitch at night, drawn rather than photographed: mowing stripes and
/// a chalk line. No photo means no brand logos and nothing to download.
class PitchPainter extends CustomPainter {
  const PitchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF1C3A22));
    // Mowing stripes, slightly angled, alternating shades.
    final stripe = Paint()..color = const Color(0xFF214528);
    const n = 7;
    final sw = size.width / n;
    for (var i = 0; i < n + 2; i += 2) {
      final p = Path()
        ..moveTo(i * sw - 40, 0)
        ..lineTo((i + 1) * sw - 40, 0)
        ..lineTo((i + 1) * sw + 40, size.height)
        ..lineTo(i * sw + 40, size.height)
        ..close();
      canvas.drawPath(p, stripe);
    }
    // A touchline and the curve of a centre circle, in chalk.
    final chalk = Paint()
      ..color = const Color(0x8CFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas.drawLine(Offset(size.width * 0.06, 0), Offset(size.width * 0.16, size.height), chalk);
    canvas.drawArc(
      Rect.fromCircle(center: Offset(size.width * 0.78, size.height * 1.05), radius: size.width * 0.42),
      math.pi * 1.05,
      math.pi * 0.55,
      false,
      chalk,
    );
    // A soft light from above, like floodlights.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.6),
          radius: 0.9,
          colors: [Color(0x26FFFFFF), Color(0x00FFFFFF)],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─────────────────────────────────────────── shared pieces

/// The board's big rounded buttons: main colour, or dark with a border.
class _Cta extends StatelessWidget {
  const _Cta({required this.label, required this.onTap, this.busy = false});

  final String label;
  final VoidCallback? onTap;
  final bool busy;
  static const double size = 15;

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final fg = a.on;
    return Semantics(
      button: true,
      child: Pressable(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: Tk.btnMain),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: onTap == null ? a.main.withValues(alpha: 0.45) : a.main,
            borderRadius: BorderRadius.circular(999),
          ),
          child: busy
              ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: fg))
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  Flexible(
                    child: Text(label,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: fg)),
                  ),
                ]),
        ),
      ),
    );
  }
}

class _SocialRow extends StatefulWidget {
  const _SocialRow({this.withEmail = false});

  /// Sign up also offers email as the first circle (canvas: Sign up: phone).
  final bool withEmail;

  @override
  State<_SocialRow> createState() => _SocialRowState();
}

class _SocialRowState extends State<_SocialRow> {
  bool busy = false;

  /// Google works now (lib/state/google_login.dart); Apple and Facebook are on the way.
  Future<void> _google() async {
    setState(() => busy = true);
    try {
      await context.read<AppState>().logInWithGoogle();
    } catch (e) {
      if (mounted) showToast(context, "Couldn't sign in with Google", detail: '$e', ok: false, aboveTabs: false);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Canvas: round dark buttons with just the mark, side by side.
    final ways = <(String, VoidCallback)>[
      if (widget.withEmail)
        ('Email', () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const AuthScreen(signUp: true)))),
      ('Google', _google),
      ('Apple', () => _comingSoon(context, 'Apple sign-in')),
      ('Facebook', () => _comingSoon(context, 'Facebook sign-in')),
    ];
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (final (i, (name, onTap)) in ways.indexed) ...[
        if (i > 0) const SizedBox(width: 12),
        Pressable(
          onTap: busy ? null : onTap,
          semanticLabel: 'Continue with $name',
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: Tk.pill, shape: BoxShape.circle),
            child: busy && name == 'Google'
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Tk.ink))
                : name == 'Email'
                    ? const TIcon('mail', size: 20, color: Tk.ink)
                    : SignInMark(name, size: 22),
          ),
        ),
      ],
    ]);
  }
}

class _SwitchLine extends StatelessWidget {
  const _SwitchLine({required this.lead, required this.action, required this.onTap, required this.colour});

  final String lead;
  final String action;
  final VoidCallback onTap;
  final Color colour;

  @override
  Widget build(BuildContext context) => Center(
        child: TextButton(
          onPressed: onTap,
          child: Text.rich(
            TextSpan(children: [
              TextSpan(text: '$lead ', style: const TextStyle(fontWeight: FontWeight.w500, color: Tk.faint)),
              TextSpan(text: action, style: TextStyle(fontWeight: FontWeight.w600, color: colour)),
            ]),
            style: const TextStyle(fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ),
      );
}

/// The page header on the sign-in screens: a small label, then the question.
Widget _title(BuildContext context, String label, String title) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Tk.muted)),
      const SizedBox(height: 6),
      Text(title, style: Theme.of(context).textTheme.headlineLarge),
    ]);

/// +233 and the number (canvas: Sign up: phone).
class _PhoneField extends StatelessWidget {
  const _PhoneField();

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: Tk.field, borderRadius: BorderRadius.circular(Tk.rField), border: Border.all(color: Tk.lineStrong)),
          child: const Text('+233', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Tk.ink)),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: TextField(
            keyboardType: TextInputType.phone,
            autofillHints: [AutofillHints.telephoneNumberNational],
            decoration: InputDecoration(labelText: 'Phone number', hintText: '24 123 4567'),
          ),
        ),
      ]);
}

// ─────────────────────────────────────────── Sign up: phone

/// Sign up with a phone number (canvas: Sign up: phone). Built as designed;
/// sending the code switches on with the SMS provider.
class PhoneScreen extends StatelessWidget {
  const PhoneScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
            _title(context, 'Sign up', "What's your number?"),
            const SizedBox(height: 26),
            const _PhoneField(),
            const SizedBox(height: 10),
            const Text("We'll text you a 6-digit code.", style: TextStyle(fontSize: 13.5, color: Tk.muted)),
            const SizedBox(height: 28),
            _Cta(label: 'Send code', onTap: () => _comingSoon(context, 'Signing up by text')),
            const SizedBox(height: 22),
            // Canvas: "Or sign up with", then round buttons: email, Google, Apple, Facebook.
            const Center(child: Text('Or sign up with', style: TextStyle(fontSize: 13.5, color: Tk.muted))),
            const SizedBox(height: 12),
            const _SocialRow(withEmail: true),
          ]),
        ),
      );
}

// ─────────────────────────────────────────── Sign up: email · Log in

/// Sign up with email (canvas: Sign up: email) and Log in (canvas: Log in,
/// Phone and Email tabs).
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.signUp});

  final bool signUp;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  bool _byPhone = false; // Log in: the Phone / Email switch

  @override
  void initState() {
    super.initState();
    _password.addListener(() => setState(() {}));
    // Stage 7b: the email last used to log in on this phone is filled in for
    // you. The password is never kept by Tracka: the phone's own password
    // manager offers to save it (AutofillGroup + finishAutofillContext below).
    SharedPreferences.getInstance().then((p) {
      final last = p.getString('lastEmail');
      if (last != null && _email.text.isEmpty && mounted) setState(() => _email.text = last);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_byPhone) return _comingSoon(context, 'Logging in by text');
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final state = context.read<AppState>();
    final nav = Navigator.of(context);
    try {
      if (widget.signUp) {
        await state.signUp(_email.text.trim(), _password.text);
      } else {
        await state.logIn(_email.text.trim(), _password.text);
      }
      // Tell the phone the sign-in worked, so it offers to save the password.
      TextInput.finishAutofillContext();
      try {
        await (await SharedPreferences.getInstance()).setString('lastEmail', _email.text.trim());
      } catch (_) {}
      nav.popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) showToast(context, widget.signUp ? "Couldn't create your account" : "Couldn't log you in", detail: '$e', ok: false, aboveTabs: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The password rules from the board, ticked as you type.
  Widget _rule(String text, bool ok) => Padding(
        padding: const EdgeInsets.only(right: 14, top: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          TIcon(ok ? 'check' : 'close', size: 14, color: ok ? context.accent.main : Tk.faint, stroke: 5),
          const SizedBox(width: 5),
          Flexible(child: Text(text, style: TextStyle(fontSize: 13, color: ok ? Tk.ink : Tk.faint))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final a = context.accent;
    final p = _password.text;
    final up = widget.signUp;
    void swap(Widget page) => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => page));
    return Scaffold(
      appBar: GlassAppBar(),
      body: SafeArea(
        child: Form(
          key: _form,
          child: AutofillGroup(
            child: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
            _title(context, up ? 'Sign up' : 'Log in', up ? 'Your email and a password' : 'Welcome back'),
            const SizedBox(height: 22),
            if (!up) ...[
              UnderlineTabs<bool>(options: const {true: 'Phone', false: 'Email'}, value: _byPhone, onChanged: (v) => setState(() => _byPhone = v)),
              const SizedBox(height: 18),
            ],
            if (_byPhone) ...[
              const _PhoneField(),
              const SizedBox(height: 10),
              const Text("We'll text you a code to log in.", style: TextStyle(fontSize: 13.5, color: Tk.muted)),
              const SizedBox(height: 10),
              const InfoNote('Logging in by text is coming soon. Use your email for now.'),
            ] else ...[
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Email', hintText: 'kwame.mensah@gmail.com'),
                validator: (v) => (v ?? '').contains('@') ? null : 'Enter your email',
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                autofillHints: [up ? AutofillHints.newPassword : AutofillHints.password],
                decoration: InputDecoration(
                  labelText: up ? 'Create a password' : 'Password',
                  suffixIcon: TextButton(onPressed: () => setState(() => _hide = !_hide), child: Text(_hide ? 'Show' : 'Hide')),
                ),
                validator: (v) => !up || (v ?? '').length >= 8 ? null : 'Use at least 8 characters',
                onFieldSubmitted: (_) => _submit(),
              ),
              if (up)
                Wrap(children: [
                  _rule('At least 8 characters', p.length >= 8),
                  _rule('A number', RegExp(r'\d').hasMatch(p)),
                  _rule('A letter', RegExp(r'[A-Za-z]').hasMatch(p)),
                ])
              else
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: () => _comingSoon(context, 'Resetting your password'), child: const Text('Forgot password?')),
                ),
            ],
            const SizedBox(height: 24),
            _Cta(label: up ? 'Create account' : (_byPhone ? 'Send code' : 'Log in'), busy: _busy, onTap: _busy ? null : _submit),
            if (up) ...[
              const SizedBox(height: 6),
              Center(child: TextButton(onPressed: () => swap(const PhoneScreen()), child: const Text('Use phone number instead'))),
              const SizedBox(height: 10),
              const InfoNote("Under 18? You can sign up. We'll ask a parent or guardian to say yes before your account opens up."),
            ] else ...[
              const SizedBox(height: 18),
              const Center(child: Text('Or log in with', style: TextStyle(fontSize: 13.5, color: Tk.muted))),
              const SizedBox(height: 12),
              const _SocialRow(),
              const SizedBox(height: 10),
              _SwitchLine(lead: 'New here?', action: 'Sign up', onTap: () => swap(const AuthScreen(signUp: true)), colour: a.main),
            ],
          ]),
          ),
        ),
      ),
    );
  }
}


/// A small tilted card on Welcome, in the colour of its job.
class _FloatChip extends StatelessWidget {
  const _FloatChip({required this.aura, required this.small, required this.text, this.photo, this.icon});

  final Aura aura;
  final String small;
  final String text;
  final String? photo;
  final String? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
        decoration: BoxDecoration(
          gradient: aura.gradient,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 8))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 34,
            height: 34,
            clipBehavior: Clip.antiAlias,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle),
            child: photo != null ? Image.asset(photo!, width: 34, height: 34, fit: BoxFit.cover) : TIcon(icon ?? 'pep', size: 15, color: Colors.white, solid: true),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(small, style: const TextStyle(fontSize: 10.5, color: Color(0xD9FFFFFF))),
            Text(text, style: const TextStyle(fontFamily: TType.display, fontSize: 13.5, fontWeight: FontWeight.w600, color: Colors.white)),
          ]),
        ]),
      );
}

/// The lime streak pill on Welcome ("6 week streak").
class _Streak extends StatelessWidget {
  const _Streak({required this.colour, required this.on});

  final Color colour;
  final Color on;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text('6', style: TextStyle(fontFamily: TType.display, fontSize: 18, fontWeight: FontWeight.w700, color: on)),
          const SizedBox(width: 6),
          Text('week streak', style: TextStyle(fontFamily: TType.display, fontSize: 13, fontWeight: FontWeight.w600, color: on)),
        ]),
      );
}
