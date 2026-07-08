import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class PasswordScreen extends StatefulWidget {
  const PasswordScreen({super.key});

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  final TextEditingController _passwordController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;
  
  // Rate limiting for brute force protection
  int _failedAttempts = 0;
  DateTime? _lastFailedAttempt;

  final String _correctPassword = dotenv.env['APP_PASSWORD']?.isNotEmpty == true
      ? dotenv.env['APP_PASSWORD']!
      : 'nightnest2025';
  
  // Maximum failed attempts before lockout
  static const int _maxFailedAttempts = 5;
  static const int _lockoutDurationSeconds = 300; // 5 minutes

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _authenticate() async {
    // Check if user is in lockout period
    if (_lastFailedAttempt != null && _failedAttempts >= _maxFailedAttempts) {
      final secondsElapsed = DateTime.now().difference(_lastFailedAttempt!).inSeconds;
      if (secondsElapsed < _lockoutDurationSeconds) {
        final remainingSeconds = _lockoutDurationSeconds - secondsElapsed;
        setState(() {
          _errorMessage = 'Too many failed attempts. Try again in $remainingSeconds seconds.';
        });
        return;
      } else {
        // Lockout period has expired, reset counter
        _failedAttempts = 0;
        _lastFailedAttempt = null;
      }
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    if (_passwordController.text == _correctPassword) {
      // Successful authentication
      _failedAttempts = 0;
      _lastFailedAttempt = null;
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/');
      }
    } else {
      // Failed authentication
      _failedAttempts++;
      _lastFailedAttempt = DateTime.now();
      
      setState(() {
        if (_failedAttempts >= _maxFailedAttempts) {
          _errorMessage = 'Too many failed attempts. Please try again later.';
        } else {
          final attemptsRemaining = _maxFailedAttempts - _failedAttempts;
          _errorMessage = 'Incorrect password. $attemptsRemaining attempt${attemptsRemaining == 1 ? '' : 's'} remaining.';
        }
        _passwordController.clear();
      });
    }

    setState(() {
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF1a1a2e),
              Color(0xFF16213e),
            ],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 40),
                // Logo/Title with padlock
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/images/night_nest_logo.png',
                      height: 80,
                      width: 80,
                    ),
                    const SizedBox(width: 16),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.deepPurple.withValues(alpha: 0.3),
                      ),
                      child: const Icon(
                        Icons.lock_outline,
                        size: 48,
                        color: Colors.deepPurple,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                const Text(
                  'Night Nest',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Site Under Construction',
                  style: TextStyle(
                    fontSize: 16,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 48),
                // Password field
                TextField(
                  controller: _passwordController,
                  obscureText: true,
                  maxLength: 100,
                  enabled: !_isLoading,
                  onSubmitted: (_) => _authenticate(),
                  decoration: InputDecoration(
                    hintText: 'Enter password',
                    hintStyle: TextStyle(color: Colors.grey[600]),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.1),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Colors.deepPurple,
                        width: 2,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Colors.deepPurple,
                        width: 2,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Colors.purple,
                        width: 2,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    prefixIcon: const Icon(
                      Icons.lock_outline,
                      color: Colors.deepPurple,
                    ),
                  ),
                  style: const TextStyle(color: Colors.white),
                ),
                const SizedBox(height: 16),
                // Error message
                if (_errorMessage != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: Colors.red.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: Colors.red,
                        fontSize: 14,
                      ),
                    ),
                  ),
                const SizedBox(height: 32),
                // Submit button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _authenticate,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      disabledBackgroundColor: Colors.deepPurple.withValues(alpha: 0.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 24,
                            width: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : const Text(
                            'Unlock',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
