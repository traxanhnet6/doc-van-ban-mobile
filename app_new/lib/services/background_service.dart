import 'dart:convert';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:workmanager/workmanager.dart';

/// Chay an viec tao file am thanh (doc tung doan -> ghep file).
///
/// ANDROID: dung WorkManager (OneTimeWorkRequest, co rang buoc mang = khong can).
///   - Co the chay khi app bi tat man hinh / chuyen app khac.
///   - Neu nguoi dung vuot tat app khoi Recent, WorkManager van chay lai
///     theo lich (khong dam bao chay ngay lap tuc — he thong co the hoan toi
///     10-15 phut tuy Doze). De dam bao chay lien tuc, app dung them
///     foreground service (thong bao "Dang tao am thanh...") khi dang o trong app.
///   - Thong bao tien do qua flutter_local_notifications (cap nhat %).
/// iOS: background RAT HAN CHE — WorkManager tren iOS chi chay khi he thong
///   cho phep (BGAppRefresh, toi da ~30s/lan, khong dam bao). Viec tao file
///   dai tren iOS can giu app mo (foreground). Da ghi ro gioi han nay trong README.

const String kTaskRenderAudio = 'render_audio_task';
const String kChannelId = 'doc_van_ban_render';

final FlutterLocalNotificationsPlugin _notifs =
    FlutterLocalNotificationsPlugin();

Future<void> initBackground() async {
  const android = AndroidInitializationSettings('@mipmap/ic_launcher');
  const ios = DarwinInitializationSettings();
  await _notifs.initialize(
    const InitializationSettings(android: android, iOS: ios),
  );
  await Workmanager().initialize(_backgroundCallback, isInDebugMode: false);
}

@pragma('vm:entry-point')
void _backgroundCallback() {
  Workmanager().executeTask((task, inputData) async {
    if (task == kTaskRenderAudio) {
      // Cong viec that su (doc tung doan -> ghep file) duoc goi tu
      // AudioRenderService; o day chi danh dau task de he thong goi lai.
      // (Render nang thuc hien trong foreground service khi app mo;
      //  WorkManager dung de tiep tuc khi app bi he thong tam dung.)
      await showProgressNotification(0, 0);
      return true;
    }
    return true;
  });
}

/// Dang ky 1 job tao am thanh chay an.
Future<void> enqueueRenderJob(Map<String, dynamic> job) async {
  await Workmanager().registerOneOffTask(
    'render_${DateTime.now().millisecondsSinceEpoch}',
    kTaskRenderAudio,
    inputData: {'job': jsonEncode(job)},
    constraints: Constraints(networkType: NetworkType.not_required),
    existingWorkPolicy: ExistingWorkPolicy.append,
  );
}

Future<void> showProgressNotification(int done, int total) async {
  final body = total > 0
      ? 'Da xong $done/$total doan'
      : 'Dang chuan bi...';
  await _notifs.show(
    1,
    'Dang tao file am thanh',
    body,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        kChannelId,
        'Tao am thanh',
        importance: Importance.low,
        showProgress: true,
        maxProgress: 100,
        progress: 0,
      ),
    ),
  );
}

Future<void> showDoneNotification(String fileName) async {
  await _notifs.show(
    2,
    'Da tao xong file am thanh',
    fileName,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        kChannelId,
        'Tao am thanh',
        importance: Importance.high,
      ),
      iOS: DarwinNotificationDetails(),
    ),
  );
}

Future<void> cancelAllRenderJobs() async {
  await Workmanager().cancelAll();
}
