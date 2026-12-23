import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Google Sign-In -> Firebase Auth. Sign-in needs a connection once; after
/// that Firebase Auth keeps the session offline.
class AuthRepository {
  AuthRepository(this._auth, this._googleSignIn);

  final FirebaseAuth _auth;
  final GoogleSignIn _googleSignIn;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  /// Like [authStateChanges], but also emits when the profile (display name)
  /// changes.
  Stream<User?> userChanges() => _auth.userChanges();

  User? get currentUser => _auth.currentUser;

  /// Returns `false` when the user closed the account picker.
  Future<bool> signInWithGoogle() async {
    final GoogleSignInAccount account;
    try {
      account = await _googleSignIn.authenticate();
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    }
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw StateError('Google Sign-In did not return an ID token');
    }
    await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
    return true;
  }

  /// Debug-only simulation login (owner's choice 2026-12-23): a username and
  /// no password. Uses Firebase Anonymous Auth, so the data is tied to this
  /// install and kept apart from the real Google account.
  Future<User> signInForSimulation(String username) async {
    final credential = await _auth.signInAnonymously();
    final user = credential.user!;
    await user.updateDisplayName(username);
    await user.reload();
    return _auth.currentUser!;
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _auth.signOut();
  }
}
