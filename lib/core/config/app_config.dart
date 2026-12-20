/// Compile-time configuration.
///
/// Values come from `--dart-define=KEY=value` or, more conveniently,
/// `--dart-define-from-file=.env` (copy `.env.example` to `.env`).
///
/// Firebase is configured separately by `flutterfire configure`, which
/// generates `lib/firebase_options.dart`.
class AppConfig {
  const AppConfig._();

  /// Supabase project URL, e.g. https://abcd1234.supabase.co
  /// Defaults to the CampusPool project so the app works however it is
  /// launched (e.g. Run on main.dart in Android Studio without `.env`).
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://dahobugpgnpdpcltdxjr.supabase.co',
  );

  /// Supabase anon (public) key. Safe to ship: access is enforced by the
  /// storage RLS policies in `supabase/storage_policies.sql`.
  static const supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_NAHhjwD81lsmdc2bo59feQ_17ahmoAk',
  );

  /// Private bucket holding student IDs, selfies, licences and vehicle photos.
  static const supabaseBucket = String.fromEnvironment(
    'SUPABASE_BUCKET',
    defaultValue: 'verification-docs',
  );

  /// OpenStreetMap tile usage policy requires an identifying User-Agent.
  static const osmUserAgent = String.fromEnvironment(
    'OSM_USER_AGENT',
    defaultValue: 'CampusPool/1.0 (pk.campuspool.app)',
  );

  /// Contact (email or URL) appended to the User-Agent per OSM policy.
  static const osmContact = String.fromEnvironment(
    'OSM_CONTACT',
    defaultValue: 'https://campuspool-5820.web.app',
  );

  static const osmTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static const androidPackageName = 'pk.campuspool.app';

  /// Signed URL lifetime for verification documents (seconds).
  static const signedUrlTtlSeconds = 300;

  /// Live location throttling: publish at most every N seconds OR after
  /// moving M metres, whichever comes first. Keeps RTDB inside Spark quotas.
  static const liveLocationMinInterval = Duration(seconds: 8);
  static const liveLocationMinDistanceMeters = 35.0;

  /// Maximum wrong boarding-PIN attempts per booking.
  static const maxPinAttempts = 5;

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static String get tileUserAgent =>
      osmContact.isEmpty ? osmUserAgent : '$osmUserAgent; $osmContact';
}
