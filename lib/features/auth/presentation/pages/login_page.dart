import 'package:flutter/material.dart';
import '/services/backend_service.dart';
import '/services/session_manager.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _backendService = BackendService();
  bool _isLoading = false;
  bool _obscurePassword = true; // State toggle for password visibility

  // Controllers for processing data safely
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    // Validate first, then read the values. Passwords are never trimmed.
    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) return;

    final String phone = _usernameController.text.trim();
    final String password = _passwordController.text;

    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);

    try {
      final Map<String, dynamic> response =
          await _backendService.loginUser(phone, password);

      if (response['uid'] == null) {
        _showError('Unexpected response from server. Please try again.');
        return;
      }

      final String status =
          (response['status'] ?? 'PENDING').toString().toUpperCase().trim();

      if (status == 'REJECTED') {
        // Rejected vendors get no session and no access.
        SessionManager.instance.clearSession();
        _showError(
          'Your registration was rejected. Please contact SpiceHub support for assistance.',
        );
        return;
      }

      SessionManager.instance.startSession(response);
      if (!mounted) return;

      switch (status) {
        case 'APPROVED':
          Navigator.pushNamedAndRemoveUntil(context, '/home', (route) => false);
          break;
        case 'INACTIVE':
          Navigator.pushNamedAndRemoveUntil(context, '/suspended', (route) => false);
          break;
        default:
          Navigator.pushNamedAndRemoveUntil(context, '/pending', (route) => false);
      }
    } on ApiException catch (e) {
      _showError(e.message);
    } catch (e) {
      debugPrint('Login failed: $e');
      _showError('Unable to sign in. Please check your connection and try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.redAccent.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Row(
        children: [
          // Desktop Left-Side Visual Side-Panel (Hidden on Mobile viewports)
          if (MediaQuery.of(context).size.width > 800)
            Expanded(
              flex: 1,
              child: Container(
                color: const Color(0xFFF99417), // Theme App Vibrant Orange Tint
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(40.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Welcome Back to\nSpiceHub",
                          style: TextStyle(
                            fontSize: 44,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF262626),
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          "Manage your retail orders, view outstanding credit limitations, and track wholesale supply dispatch timelines instantly.",
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.white.withValues(alpha: 0.9),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // Main Interactive Login Form Interface Viewport Container
          Expanded(
            flex: 1,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 32.0, vertical: 24.0),
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center, // Centered branding layout alignment strategy
                      children: [
                        
                        // Circular Orange Chili Brand Asset Layout
                        Container(
                          width: 85,
                          height: 85,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF99417),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Text(
                              "🌶️", 
                              style: TextStyle(fontSize: 42),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          "SpiceHub",
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.black, letterSpacing: -0.5),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Wholesale made simple",
                          style: TextStyle(fontSize: 14, color: Colors.grey.shade500, fontWeight: FontWeight.w500),
                        ),
                        
                        const SizedBox(height: 44),
                        
                        // Text Greeting Header Row
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            "Welcome Back!", 
                            style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, letterSpacing: -0.5)
                          ),
                        ),
                        const SizedBox(height: 28),

                        // Form Field Controls Layers
                        Align(alignment: Alignment.centerLeft, child: _buildLabel("Mobile Number")),
                        TextFormField(
                          controller: _usernameController,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          validator: (value) {
                            final v = value?.trim() ?? '';
                            if (v.isEmpty) return 'Please enter your mobile number';
                            if (!RegExp(r'^\d{10}$').hasMatch(v)) return 'Enter a valid 10-digit mobile number';
                            return null;
                          },
                          decoration: _buildInputDecoration("10-digit mobile number"),
                        ),
                        
                        const SizedBox(height: 20),
                        
                        Align(alignment: Alignment.centerLeft, child: _buildLabel("Password")),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword, // Connected to state toggle
                          validator: (value) => value == null || value.isEmpty ? 'Please enter your account password' : null,
                          onFieldSubmitted: (_) {
                            if (!_isLoading) _handleLogin();
                          },
                          decoration: _buildInputDecoration("Enter your password").copyWith(
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword ? Icons.visibility_off : Icons.visibility,
                                color: Colors.grey,
                              ),
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),
                        

                        const SizedBox(height: 28),

                        // Main Form Action Layer Trigger Button
                        SizedBox(
                          width: double.infinity,
                          height: 55,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _handleLogin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFF99417), // Theme App Orange color code matching spec UI
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              elevation: 0,
                            ),
                            child: _isLoading 
                              ? const CircularProgressIndicator(color: Colors.white)
                              : const Text("Login", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                          ),
                        ),

                        const SizedBox(height: 28),

                        // Dynamic Interactive Lower Action Prompt Footer Text Blocks
                        Center(
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text("New business? ", style: TextStyle(color: Colors.grey.shade500, fontSize: 14, fontWeight: FontWeight.w500)),
                              GestureDetector(
                                onTap: () => Navigator.pushReplacementNamed(context, '/signup'),
                                child: const Text(
                                  "Register here", 
                                  style: TextStyle(color: Color(0xFFF99417), fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8.0),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.black87)),
  );

  InputDecoration _buildInputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 15),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      filled: true,
      fillColor: Colors.grey.shade50,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFF99417), width: 1.5)),
    );
  }
}