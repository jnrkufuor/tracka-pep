import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// The marks on the sign-in buttons (canvas: Welcome). Drawn here as small
/// SVGs, so there's no icon font to download and nothing to break on a new
/// Flutter. Brand rules: use each company's own mark, unchanged in shape.
class SignInMark extends StatelessWidget {
  const SignInMark(this.name, {super.key, this.size = 18});

  final String name;
  final double size;

  static const _svg = {
    'Google': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path d="M35.49 14.36 A15 15 0 0 1 34.61 34.61" stroke="#4285F4" stroke-width="7" fill="none"/><path d="M34.61 34.61 A15 15 0 0 1 13.39 34.61" stroke="#34A853" stroke-width="7" fill="none"/><path d="M13.39 34.61 A15 15 0 0 1 10.41 17.66" stroke="#FBBC05" stroke-width="7" fill="none"/><path d="M10.41 17.66 A15 15 0 0 1 35.49 14.36" stroke="#EA4335" stroke-width="7" fill="none"/><path d="M24 24 H42.5" stroke="#4285F4" stroke-width="7"/></svg>',
    'Apple': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><path fill="#FFFFFF" d="M31.5 25.5c0-4 3.3-6 3.4-6.1-1.9-2.7-4.8-3.1-5.8-3.1-2.5-.3-4.8 1.4-6.1 1.4-1.3 0-3.2-1.4-5.2-1.3-2.7 0-5.2 1.6-6.6 4-2.8 4.9-.7 12.1 2 16.1 1.3 1.9 2.9 4.1 5 4 2-.1 2.8-1.3 5.2-1.3s3.1 1.3 5.2 1.3c2.2 0 3.5-2 4.8-3.9 1.5-2.2 2.1-4.3 2.2-4.4-.1 0-4.1-1.6-4.1-6.7zM27.6 13.6c1.1-1.3 1.8-3.2 1.6-5-1.6.1-3.5 1.1-4.6 2.4-1 1.2-1.9 3-1.7 4.8 1.8.1 3.6-.9 4.7-2.2z"/></svg>',
    'Facebook': '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48"><circle cx="24" cy="24" r="20" fill="#1877F2"/><path fill="#FFFFFF" d="M26.6 42V29.6h4.2l.6-4.9h-4.8v-3.1c0-1.4.4-2.4 2.4-2.4h2.6v-4.4c-.4-.1-2-.2-3.8-.2-3.7 0-6.3 2.3-6.3 6.5v3.6h-4.2v4.9h4.2V42z"/></svg>',
  };

  @override
  Widget build(BuildContext context) => SvgPicture.string(_svg[name] ?? _svg['Google']!, width: size, height: size);
}
