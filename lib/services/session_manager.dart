/// Holds the logged-in vendor's profile and API token for the lifetime of the app process.
class SessionManager {
  SessionManager._privateConstructor();
  static final SessionManager instance = SessionManager._privateConstructor();

  /// User fields returned by the server (uid, shopname, ownername, phonenumber,
  /// emailid, gstnumber, image, creditlimit, status, role). Never contains the token.
  Map<String, dynamic>? currentUserProfile;

  /// Bearer token issued by POST /api/users/login.
  String? token;

  bool get isLoggedIn => currentUserProfile != null && token != null;

  String? get uid => currentUserProfile?['uid']?.toString();

  /// Stores a login response: the "token" field is kept separately, the rest becomes the profile.
  void startSession(Map<String, dynamic> loginResponse) {
    final profile = Map<String, dynamic>.from(loginResponse);
    token = profile.remove('token')?.toString();
    profile.remove('password');
    currentUserProfile = profile;
  }

  /// Merges updated fields (for example a new credit limit) into the cached profile.
  void updateProfile(Map<String, dynamic> fields) {
    final profile = currentUserProfile;
    if (profile == null) return;
    currentUserProfile = {...profile, ...fields};
  }

  void clearSession() {
    currentUserProfile = null;
    token = null;
  }
}
