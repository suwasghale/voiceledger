import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/expense.dart';
import '../providers/expense_provider.dart';
import '../services/photo_service.dart';

/// Asks "Camera or gallery?" in a bottom sheet; null = cancelled.
Future<PhotoSource?> choosePhotoSource(BuildContext context) =>
    showModalBottomSheet<PhotoSource>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(sheet, PhotoSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(sheet, PhotoSource.gallery),
            ),
          ],
        ),
      ),
    );

/// A receipt picture loaded from the app's private folder, with a
/// friendly placeholder if the file is gone.
class ReceiptImage extends StatelessWidget {
  /// Creates the image.
  const ReceiptImage({
    required this.path,
    this.fit = BoxFit.cover,
    this.height,
    super.key,
  });

  /// File path stored in the database.
  final String path;

  /// How the photo fills its box.
  final BoxFit fit;

  /// Fixed height (thumbnails), or null.
  final double? height;

  @override
  Widget build(BuildContext context) {
    return Image.file(
      File(path),
      fit: fit,
      height: height,
      width: double.infinity,
      // Decode at a smaller size for thumbnails: less memory.
      cacheHeight: height == null ? null : (height! * 3).round(),
      semanticLabel: 'Receipt photo',
      errorBuilder: (BuildContext context, Object error, StackTrace? _) =>
          SizedBox(
            height: height ?? 200,
            child: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.broken_image_outlined, size: 40),
                  Text('Photo not found'),
                ],
              ),
            ),
          ),
    );
  }
}

/// The receipt part of the expense details: add / view / replace / remove.
class ReceiptSection extends StatelessWidget {
  /// Creates the section for [expense].
  const ReceiptSection({required this.expense, super.key});

  /// The expense shown.
  final Expense expense;

  String get _heroTag => 'receipt-${expense.id}';

  Future<void> _addOrReplace(BuildContext context) async {
    final PhotoService photos = context.read<PhotoService>();
    final ExpenseProvider provider = context.read<ExpenseProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final PhotoSource? source = await choosePhotoSource(context);
    if (source == null) return;
    final String? path = await photos.takeReceipt(source);
    if (path == null) return; // cancelled in the camera
    final String? old = expense.photoPath;
    await provider.update(expense.copyWith(photoPath: path));
    if (old != null) await photos.delete(old); // replaced → free the space
    messenger.showSnackBar(const SnackBar(content: Text('Receipt saved')));
  }

  Future<void> _remove(BuildContext context) async {
    final PhotoService photos = context.read<PhotoService>();
    final ExpenseProvider provider = context.read<ExpenseProvider>();
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Remove the receipt photo?'),
        content: const Text('The photo is deleted from this phone.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    final String path = expense.photoPath!;
    await provider.update(expense.copyWith(clearPhoto: true));
    await photos.delete(path);
  }

  @override
  Widget build(BuildContext context) {
    final String? path = expense.photoPath;
    if (path == null) {
      return ListTile(
        leading: const Icon(Icons.receipt_outlined),
        title: const Text('No receipt photo'),
        trailing: expense.deleted
            ? null
            : TextButton.icon(
                onPressed: () => unawaited(_addOrReplace(context)),
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Add'),
              ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Receipt', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          // Tap the thumbnail: full screen with pinch-to-zoom. The Hero
          // makes the picture grow into the new page.
          GestureDetector(
            onTap: () => unawaited(
              Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (_) =>
                      ReceiptViewerScreen(path: path, heroTag: _heroTag),
                ),
              ),
            ),
            child: Hero(
              tag: _heroTag,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ReceiptImage(path: path, height: 180),
              ),
            ),
          ),
          if (!expense.deleted)
            Row(
              children: <Widget>[
                TextButton.icon(
                  onPressed: () => unawaited(_addOrReplace(context)),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Replace'),
                ),
                TextButton.icon(
                  onPressed: () => unawaited(_remove(context)),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove'),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Full-screen receipt with pinch-to-zoom ([InteractiveViewer]).
class ReceiptViewerScreen extends StatelessWidget {
  /// Creates the viewer.
  const ReceiptViewerScreen({
    required this.path,
    required this.heroTag,
    super.key,
  });

  /// File path of the photo.
  final String path;

  /// Same tag as the thumbnail, for the Hero animation.
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Receipt'),
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: Hero(
            tag: heroTag,
            child: ReceiptImage(path: path, fit: BoxFit.contain),
          ),
        ),
      ),
    );
  }
}
