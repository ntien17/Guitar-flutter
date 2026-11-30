// lib/core/constants/app_constants.dart
class GuitarStringTarget {
  final int stringNumber;
  final String noteName;
  final double standardFrequency;

  const GuitarStringTarget(
      this.stringNumber, this.noteName, this.standardFrequency);
}

class AppConstants {
  // Compatibility constants; bootstrap validation lives in SupabaseConfig.
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  // Tần số chuẩn 6 dây đàn Guitar từ dây 6 (trầm nhất) đến dây 1 (cao nhất)
  static const List<GuitarStringTarget> standardTuning = [
    GuitarStringTarget(6, 'E', 82.41),
    GuitarStringTarget(5, 'A', 110.00),
    GuitarStringTarget(4, 'D', 146.83),
    GuitarStringTarget(3, 'G', 196.00),
    GuitarStringTarget(2, 'B', 246.94),
    GuitarStringTarget(1, 'E', 329.63),
  ];
}
