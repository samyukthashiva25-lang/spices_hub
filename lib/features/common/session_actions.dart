import 'package:flutter/material.dart';

import '/services/backend_service.dart';
import '/services/cart_service.dart';
import '/services/session_manager.dart';
import '/services/wishlist_service.dart';

/// Bumped whenever the cached vendor profile changes so that screens kept alive
/// in the bottom-navigation shell (home, account) can rebuild their credit and
/// shop details. [SessionManager] itself is not observable.
final ValueNotifier<int> profileRevision = ValueNotifier<int>(0);

/// Merges [fields] into the session profile and notifies listeners.
void applyProfileUpdate(Map<String, dynamic> fields) {
  SessionManager.instance.updateProfile(fields);
  profileRevision.value++;
}

/// Re-fetches the vendor profile from the server (e.g. to refresh the credit
/// limit). Failures are logged and ignored; the cached profile is kept.
Future<void> refreshVendorProfile() async {
  final uid = SessionManager.instance.uid;
  if (uid == null) return;
  try {
    final profile = Map<String, dynamic>.from(await BackendService().getUserProfile(uid));
    profile
      ..remove('token')
      ..remove('password');
    if (!SessionManager.instance.isLoggedIn) return; // Logged out meanwhile.
    applyProfileUpdate(profile);
  } catch (e) {
    debugPrint('Profile refresh failed: $e');
  }
}

/// Ends the session: clears token/profile, local cart and wishlist, and returns
/// to the login screen with the navigation stack cleared.
void logoutVendor(BuildContext context) {
  SessionManager.instance.clearSession();
  CartService().clearLocal();
  WishlistService.instance.clear();
  profileRevision.value++;
  Navigator.of(context).pushNamedAndRemoveUntil('/login', (route) => false);
}

/// Shows a floating snackbar, replacing any snackbar currently visible.
void showAppSnackBar(BuildContext context, String message, {bool isError = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError ? Colors.redAccent.shade700 : const Color(0xFF1E1E1E),
        duration: const Duration(seconds: 2),
      ),
    );
}

/// User-facing message for an error thrown by the service layer.
String errorMessageOf(Object error, {String fallback = 'Something went wrong. Please try again.'}) {
  if (error is ApiException && error.message.trim().isNotEmpty) return error.message;
  return fallback;
}

/// If [error] is a 401 from the API, the session token is no longer valid:
/// tell the user, log out and return true. Otherwise returns false.
bool handleSessionExpiry(BuildContext context, Object error) {
  if (error is! ApiException || error.statusCode != 401 || !context.mounted) return false;
  showAppSnackBar(context, 'Your session has expired. Please log in again.', isError: true);
  logoutVendor(context);
  return true;
}

/// Asks the server for the vendor's current approval status and routes
/// accordingly. Used by the pending-approval and suspended screens.
Future<void> recheckApprovalStatus(BuildContext context) async {
  final uid = SessionManager.instance.uid;
  if (uid == null) {
    logoutVendor(context);
    return;
  }
  final status = await BackendService().checkApprovalStatus(uid);
  if (!context.mounted) return;

  switch (status) {
    case 'APPROVED':
      applyProfileUpdate({'status': 'APPROVED'});
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
      break;
    case 'INACTIVE':
      applyProfileUpdate({'status': 'INACTIVE'});
      if (ModalRoute.of(context)?.settings.name == '/suspended') {
        showAppSnackBar(context, 'Your account is still inactive.');
      } else {
        Navigator.of(context).pushNamedAndRemoveUntil('/suspended', (route) => false);
      }
      break;
    case 'PENDING':
      showAppSnackBar(context, 'Your account is still under review.');
      break;
    case 'REJECTED':
      showAppSnackBar(
        context,
        'Your registration was rejected. Please contact SpiceHub support.',
        isError: true,
      );
      logoutVendor(context);
      break;
    case 'NOT_FOUND':
      showAppSnackBar(context, 'Account not found. Please register again.', isError: true);
      logoutVendor(context);
      break;
    default:
      showAppSnackBar(context, 'Could not check your status. Please try again.', isError: true);
  }
}
