import 'announcements_service.dart';
import 'license_service.dart';

/// بيتنادى مع أي رسالة FCM. الإشعارات العادية (ليدز) بتتجاهل هنا.
void handleSystemData(Map<String, dynamic> d, {required bool open}) {
  if (d['type'] != 'system') return;

  if (d['kind'] == 'license') {
    LicenseService.instance.check(force: true); // يحدّث الشريط أو شاشة القفل
  } else if (d['kind'] == 'announcement') {
    final id = d['announcementId']?.toString();
    if (open && id != null) {
      AnnouncementsService.instance.openById(
        id,
      ); // لو الرسايل لسه ما اتحمّلتش بيحمّلها ويفتحها
    } else {
      AnnouncementsService.instance.load();
    }
  }
}
