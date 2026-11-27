/// Supabase project settings.
///
/// The publishable key is meant to ship inside the app: Row Level Security on
/// the server decides what each signed-in user can read and change. Override
/// both with --dart-define to point a build at another project.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://dsoyigqhaxshmotxqesu.supabase.co');

const supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_KEY',
  defaultValue: 'sb_publishable_tRm6PuERjXAP-D-O-DKHLA_5ecqUWvR',
);
