import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../api/api_client.dart';

/// Sign in with Google, the phone's half (the API's half: pep/players/google_auth.py).
///
/// Google shows its own account picker and hands the app an ID TOKEN: a
/// signed note saying who the player is. The app passes it to the API, which
/// checks Google's signature and that the note was made for Tracka.
///
/// GOOGLE_WEB_CLIENT_ID is the "Web client" id Firebase made when Google
/// sign-in was turned on (a GitHub variable, passed at build time). On Android
/// Google also checks the app's signing key (its SHA-1 fingerprint, added in
/// Firebase), so every build must be signed with the same key.
const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

Future<String?> googleIdToken() async {
  if (googleWebClientId.isEmpty) throw ApiError(0, 'Google sign-in is coming soon. Use your email for now.');
  final g = GoogleSignIn(
    scopes: const ['email'],
    serverClientId: kIsWeb ? null : googleWebClientId,
    clientId: kIsWeb ? googleWebClientId : null,
  );
  final account = await g.signIn();
  if (account == null) return null; // closed the picker
  final auth = await account.authentication;
  final token = auth.idToken;
  if (token == null) throw ApiError(0, "Google didn't confirm who you are. Try again.");
  return token;
}
