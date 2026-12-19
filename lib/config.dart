/// Supabase project settings.
///
/// The publishable key is meant to ship inside the app: Row Level Security on
/// the server decides what each signed-in user can read and change. Override
/// both with --dart-define to point a build at another project.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL', defaultValue: 'https://zjfxbxopwanynvrmbqxi.supabase.co/rest/v1/');

const supabasePublishableKey = String.fromEnvironment(
  'SUPABASE_KEY',
  defaultValue: 'sb_publishable_14doz22Ei3HghRQ6xrOIHg_iBkcjVrk',
);

