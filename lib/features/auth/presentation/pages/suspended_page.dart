import 'package:flutter/material.dart';

import '/features/common/session_actions.dart';

class SuspendedPage extends StatefulWidget {
  const SuspendedPage({super.key});

  @override
  State<SuspendedPage> createState() => _SuspendedPageState();
}

class _SuspendedPageState extends State<SuspendedPage> {
  bool _isChecking = false;

  /// There is no self-service reactivation endpoint: an admin re-verifies the
  /// account. This only re-checks the status with the server.
  Future<void> _checkStatus() async {
    setState(() => _isChecking = true);
    await recheckApprovalStatus(context);
    if (mounted) setState(() => _isChecking = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Spacer(),

              // Locked Icon Badge Element
              Center(
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEAEA).withValues(alpha: 0.6), // Soft light reddish pink ring backdrop
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.lock_rounded, 
                      size: 64, 
                      color: Color(0xFFB0A264), // Muted gold/bronze lock core style matching mockup
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 40),

              // Account Suspended Title text
              const Text(
                "Account Suspended",
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF111111),
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 14),

              // Inactivity explanation details 
              Text(
                "Your account has been suspended,\nusually due to 40+ days of inactivity.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.grey.shade500,
                  fontSize: 16,
                  height: 1.4,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 32),

              // Warning Container Banner Box
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEAEA).withValues(alpha: 0.7), // Clean pastel error box
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2.0),
                      child: Icon(
                        Icons.warning_amber_rounded, 
                        color: Color(0xFFD32F2F), 
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        "To reactivate, please contact your SpiceHub account manager to have your details re-verified. This usually takes 24 hours.",
                        style: TextStyle(
                          color: Colors.red.shade900,
                          fontSize: 14,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              
              const Spacer(),

              // Action buttons group container assembly
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isChecking ? null : _checkStatus,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFD923F), // Spices Hub core Theme Orange color tint
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _isChecking
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                        )
                      : const Text(
                          "Check Reactivation Status",
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                ),
              ),
              const SizedBox(height: 12),

              // Bottom Redirection structural footer action
              GestureDetector(
                onTap: () => logoutVendor(context),
                child: const Text(
                  "Login with a different account",
                  style: TextStyle(
                    color: Color(0xFFFD923F),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}