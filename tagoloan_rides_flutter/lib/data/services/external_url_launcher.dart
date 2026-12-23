import 'external_url_launcher_stub.dart'
    if (dart.library.js_interop) 'external_url_launcher_web.dart';

/// Opens an external checkout URL (e.g. PayMongo / GCash Checkout):
/// - On Android: launches natively via MainActivity Intent.ACTION_VIEW (opens GCash / browser)
/// - On Web: opens cleanly in a new browser tab via window.open
Future<bool> openExternalCheckoutUrl(String url) =>
    openExternalCheckoutUrlImpl(url);
