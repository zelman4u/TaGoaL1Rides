import 'dart:js_interop';

@JS('window.open')
external JSAny? _jsWindowOpen(String url, String target);

Future<bool> openExternalCheckoutUrlImpl(String url) async {
  _jsWindowOpen(url, '_blank');
  return true;
}
