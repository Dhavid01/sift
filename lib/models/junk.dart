import 'package:flutter/material.dart';

import '../theme/sift_theme.dart';

enum Safety { safe, review }

enum JunkKind {
  appCache,
  systemCache,
  logs,
  tempFiles,
  trash,
  thumbnails,
  chatCache,
  chatStatuses,
  installers,
  apks,
  devJunk,
  duplicates,
  largeFiles,
  oldDownloads,
  emptyFolders,
  screenshots,
  largeVideos,
  similarPhotos,
}

class JunkKindInfo {
  const JunkKindInfo({
    required this.title,
    required this.blurb,
    required this.icon,
    required this.color,
    required this.safety,
    this.isMedia = false,
  });

  final String title;
  final String blurb;
  final IconData icon;
  final Color color;
  final Safety safety;
  final bool isMedia;
}

const _info = <JunkKind, JunkKindInfo>{
  JunkKind.appCache: JunkKindInfo(
    title: 'App cache',
    blurb: 'Temporary data apps rebuild on their own.',
    icon: Icons.bolt_rounded,
    color: SiftColors.lime,
    safety: Safety.safe,
  ),
  JunkKind.systemCache: JunkKindInfo(
    title: 'App caches',
    blurb: 'Cached data from your apps. They will rebuild what they need.',
    icon: Icons.layers_rounded,
    color: SiftColors.lime,
    safety: Safety.safe,
  ),
  JunkKind.logs: JunkKindInfo(
    title: 'Logs & crash reports',
    blurb: 'Diagnostic logs nobody reads twice.',
    icon: Icons.receipt_long_rounded,
    color: SiftColors.sky,
    safety: Safety.safe,
  ),
  JunkKind.tempFiles: JunkKindInfo(
    title: 'Temporary files',
    blurb: 'Leftovers from installs, downloads and exports.',
    icon: Icons.hourglass_bottom_rounded,
    color: SiftColors.mint,
    safety: Safety.safe,
  ),
  JunkKind.trash: JunkKindInfo(
    title: 'Trash',
    blurb: 'Files you already threw away but never emptied.',
    icon: Icons.delete_outline_rounded,
    color: SiftColors.coral,
    safety: Safety.safe,
  ),
  JunkKind.thumbnails: JunkKindInfo(
    title: 'Thumbnail cache',
    blurb: 'Preview images your gallery regenerates on demand.',
    icon: Icons.grid_view_rounded,
    color: SiftColors.sky,
    safety: Safety.safe,
  ),
  JunkKind.chatCache: JunkKindInfo(
    title: 'WhatsApp cache',
    blurb: 'Link previews, thumbnails and temp files WhatsApp makes again when it needs them. Chats and media stay put.',
    icon: Icons.forum_rounded,
    color: SiftColors.mint,
    safety: Safety.safe,
  ),
  JunkKind.chatStatuses: JunkKindInfo(
    title: 'WhatsApp statuses',
    blurb: 'Copies of statuses WhatsApp downloaded. Expired ones (over 24h) can\'t be opened in WhatsApp any more, so they\'re picked. Live ones are yours to decide.',
    icon: Icons.donut_large_rounded,
    color: SiftColors.amber,
    safety: Safety.review,
  ),
  JunkKind.installers: JunkKindInfo(
    title: 'Old installers',
    blurb: 'Disk images and packages for apps you already installed.',
    icon: Icons.inventory_2_rounded,
    color: SiftColors.amber,
    safety: Safety.review,
  ),
  JunkKind.apks: JunkKindInfo(
    title: 'Leftover APKs',
    blurb: 'Install files that stick around after the app is installed.',
    icon: Icons.android_rounded,
    color: SiftColors.amber,
    safety: Safety.safe,
  ),
  JunkKind.devJunk: JunkKindInfo(
    title: 'Developer junk',
    blurb: 'Build products, simulator caches and package caches.',
    icon: Icons.terminal_rounded,
    color: SiftColors.violet,
    safety: Safety.review,
  ),
  JunkKind.duplicates: JunkKindInfo(
    title: 'Duplicate files',
    blurb: 'Identical copies. Sift keeps the oldest original.',
    icon: Icons.copy_all_rounded,
    color: SiftColors.pink,
    safety: Safety.review,
  ),
  JunkKind.largeFiles: JunkKindInfo(
    title: 'Big & forgotten',
    blurb: 'Large files you haven\'t touched in months.',
    icon: Icons.weekend_rounded,
    color: SiftColors.violet,
    safety: Safety.review,
  ),
  JunkKind.oldDownloads: JunkKindInfo(
    title: 'Old downloads',
    blurb: 'Downloads sitting untouched for over two months.',
    icon: Icons.download_rounded,
    color: SiftColors.violet,
    safety: Safety.review,
  ),
  JunkKind.emptyFolders: JunkKindInfo(
    title: 'Empty folders',
    blurb: 'Folders with nothing in them. Pure clutter.',
    icon: Icons.folder_off_rounded,
    color: SiftColors.textDim,
    safety: Safety.safe,
  ),
  JunkKind.screenshots: JunkKindInfo(
    title: 'Screenshots',
    blurb: 'Quick captures that pile up fast.',
    icon: Icons.crop_free_rounded,
    color: SiftColors.sky,
    safety: Safety.review,
    isMedia: true,
  ),
  JunkKind.largeVideos: JunkKindInfo(
    title: 'Large videos',
    blurb: 'The biggest videos in your library.',
    icon: Icons.movie_rounded,
    color: SiftColors.coral,
    safety: Safety.review,
    isMedia: true,
  ),
  JunkKind.similarPhotos: JunkKindInfo(
    title: 'Similar shots',
    blurb: 'Bursts and near-identical photos. Sift keeps the first.',
    icon: Icons.burst_mode_rounded,
    color: SiftColors.pink,
    safety: Safety.review,
    isMedia: true,
  ),
};

extension JunkKindX on JunkKind {
  JunkKindInfo get info => _info[this]!;
}

class JunkItem {
  const JunkItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.bytes,
    this.detail,
    this.path,
    this.assetId,
    this.modified,
    this.contentsOnly = false,
    this.isDirectory = false,
    this.duration,
    this.preselect,
  });

  final String id;
  final JunkKind kind;
  final String title;
  final String? detail;
  final int bytes;

  /// File system location, for file-based junk.
  final String? path;

  /// Photo library id, for media junk.
  final String? assetId;
  final DateTime? modified;

  /// When true, cleaning empties the folder but keeps the folder itself.
  final bool contentsOnly;
  final bool isDirectory;
  final Duration? duration;

  /// Overrides the category's Safe/Review default for whether this item starts picked.
  final bool? preselect;

  bool get isMedia => assetId != null;
}

class CategoryResult {
  const CategoryResult({
    required this.kind,
    required this.items,
    this.note,
    this.needsAccess = false,
  });

  final JunkKind kind;
  final List<JunkItem> items;
  final String? note;
  final bool needsAccess;

  int get bytes => items.fold(0, (a, b) => a + b.bytes);
  bool get isEmpty => items.isEmpty;
}

class ScanResult {
  ScanResult({required this.categories, required this.at, required this.took});

  final List<CategoryResult> categories;
  final DateTime at;
  final Duration took;

  int get totalBytes => categories.fold(0, (a, c) => a + c.bytes);
  int get totalItems => categories.fold(0, (a, c) => a + c.items.length);
  Iterable<JunkItem> get allItems => categories.expand((c) => c.items);

  CategoryResult? category(JunkKind kind) {
    for (final c in categories) {
      if (c.kind == kind) return c;
    }
    return null;
  }

  ScanResult replace(CategoryResult r) => ScanResult(
        categories: [
          for (final c in categories) c.kind == r.kind ? r : c,
        ],
        at: at,
        took: took,
      );
}

class CleanReport {
  const CleanReport({
    required this.freedBytes,
    required this.deleted,
    required this.failed,
    required this.took,
  });

  final int freedBytes;
  final int deleted;
  final int failed;
  final Duration took;
}
