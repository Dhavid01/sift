import '../../models/junk.dart';
import '../../utils/format.dart';
import 'fs_utils.dart';
import 'junk_scanner.dart';

/// WhatsApp keeps its media in shared storage, so Sift can reach its hidden
/// cache folders and the statuses it downloads. Plain data only, no plugins,
/// so this stays easy to test.
class ChatApps {
  ChatApps._();

  /// Media folders of WhatsApp and WhatsApp Business, relative to the storage root.
  static const mediaRoots = <(String, String)>[
    ('WhatsApp', 'Android/media/com.whatsapp/WhatsApp/Media'),
    ('WhatsApp Business', 'Android/media/com.whatsapp.w4b/WhatsApp Business/Media'),
    // Before Android 11 WhatsApp lived at the storage root, and old phones may still have it there.
    ('WhatsApp', 'WhatsApp/Media'),
    ('WhatsApp Business', 'WhatsApp Business/Media'),
  ];

  /// Hidden folders WhatsApp rebuilds on demand or never reads again.
  /// Never list the real media folders (WhatsApp Images, Video, …) here.
  static const cacheFolders = <String, String>{
    '.Links': 'link previews',
    '.Thumbs': 'thumbnails',
    '.Shared': 'shared temp files',
    '.trash': 'deleted media',
  };

  static const statusFolder = '.Statuses';

  /// Statuses vanish from WhatsApp 24 hours after they were posted. The file's
  /// time is when WhatsApp downloaded it, which is after the post, so a file
  /// older than this is certainly expired.
  static const statusLifetime = Duration(hours: 24);

  static bool isExpired(FsEntry e, DateTime now) => now.difference(e.modified) >= statusLifetime;

  static String statusType(String path) {
    final dot = path.lastIndexOf('.');
    final ext = dot < 0 ? '' : path.substring(dot + 1).toLowerCase();
    return switch (ext) {
      'jpg' || 'jpeg' || 'png' || 'webp' || 'gif' => 'Photo status',
      'mp4' || '3gp' || 'mkv' || 'mov' || 'webm' => 'Video status',
      'opus' || 'ogg' || 'm4a' || 'aac' || 'mp3' || 'amr' => 'Voice status',
      _ => 'Status',
    };
  }

  /// One status file. Expired ones are picked by default; live ones are left for the user to decide.
  static JunkItem statusItem(FsEntry e, String app, DateTime now) {
    final expired = isExpired(e, now);
    final String when;
    if (expired) {
      when = 'Expired · saved ${shortDate(e.modified)}';
    } else {
      final left = statusLifetime - now.difference(e.modified);
      when = left.inHours >= 1 ? 'Live · ${left.inHours}h left' : 'Live · under an hour left';
    }
    return JunkScanner.itemFromEntry(
      JunkKind.chatStatuses,
      e,
      title: '$app · ${statusType(e.path)}',
      detail: when,
      preselect: expired,
    );
  }

  /// Expired first, then biggest first.
  static int compareStatuses(JunkItem a, JunkItem b) {
    final ea = a.preselect == true, eb = b.preselect == true;
    if (ea != eb) return ea ? -1 : 1;
    return b.bytes.compareTo(a.bytes);
  }
}
