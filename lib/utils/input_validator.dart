/// Input validation utility to prevent XSS and injection attacks
class InputValidator {
  /// Sanitizes user input by removing potentially dangerous characters
  static String sanitize(String input) {
    if (input.isEmpty) return input;
    
    // Remove script tags and dangerous patterns
    String sanitized = input
        .replaceAll(RegExp(r'<script[^>]*>.*?<\/script>', caseSensitive: false), '')
        .replaceAll(RegExp(r'on\w+\s*=', caseSensitive: false), '')
        .replaceAll(RegExp(r'javascript:', caseSensitive: false), '');
    
    return sanitized.trim();
  }

  /// Validates that input doesn't contain XSS patterns
  static bool isValidNote(String? input) {
    if (input == null || input.isEmpty) return true;
    
    // Check for dangerous patterns
    final hasScript = input.contains(RegExp(r'<script', caseSensitive: false));
    final hasEvent = input.contains(RegExp(r'on\w+\s*=', caseSensitive: false));
    final hasJavaScript = input.contains(RegExp(r'javascript:', caseSensitive: false));
    
    return !hasScript && !hasEvent && !hasJavaScript;
  }

  /// Validates feed amount input (ml, minutes, or descriptive text)
  static bool isValidAmount(String? input) {
    if (input == null || input.isEmpty) return true;
    
    // Max length check to prevent DoS
    if (input.length > 100) return false;
    
    // More specific pattern: numbers + units (ml, min, cc, oz, sides) + optional descriptive text
    // Allow letters, numbers, spaces, hyphens, periods, commas, slashes
    final allowedPattern = RegExp(r'^[a-zA-Z0-9\s\-.,/()]+$');
    return allowedPattern.hasMatch(input) && isValidNote(input);
  }

  /// Validates username (alphanumeric, spaces, basic punctuation)
  static bool isValidUsername(String? input) {
    if (input == null || input.isEmpty) return false;
    
    final trimmed = input.trim();
    if (trimmed.length < 2 || trimmed.length > 50) return false;
    
    // Allow letters, numbers, spaces, hyphens, apostrophes
    final pattern = RegExp(r"^[a-zA-Z0-9\s\-']+$");
    return pattern.hasMatch(trimmed);
  }

  /// Validates password strength
  static bool isValidPassword(String? input) {
    if (input == null) return false;
    
    // Minimum 8 characters
    if (input.length < 8) return false;
    
    // At least one letter and one number
    final hasLetter = RegExp(r'[a-zA-Z]').hasMatch(input);
    final hasNumber = RegExp(r'\d').hasMatch(input);
    
    return hasLetter && hasNumber;
  }
}
