import 'app_update_service.dart';

Future<bool> openExternalCheckoutUrlImpl(String url) {
  return AppUpdateService.openDownloadUrl(url);
}
