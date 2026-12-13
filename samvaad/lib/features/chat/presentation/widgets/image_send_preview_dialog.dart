import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Opens a full-screen preview of [imageBytes] with an optional caption field.
/// Returns the entered caption (which may be empty) if the user taps Send, or
/// `null` if cancelled.
Future<String?> showImageSendPreviewDialog({
  required BuildContext context,
  required Uint8List imageBytes,
  required String recipientTitle,
}) {
  return Navigator.of(context).push<String>(
    MaterialPageRoute<String>(
      fullscreenDialog: true,
      builder: (_) => _ImageSendPreviewScreen(
        imageBytes: imageBytes,
        recipientTitle: recipientTitle,
      ),
    ),
  );
}

class _ImageSendPreviewScreen extends StatefulWidget {
  const _ImageSendPreviewScreen({
    required this.imageBytes,
    required this.recipientTitle,
  });

  final Uint8List imageBytes;
  final String recipientTitle;

  @override
  State<_ImageSendPreviewScreen> createState() =>
      _ImageSendPreviewScreenState();
}

class _ImageSendPreviewScreenState extends State<_ImageSendPreviewScreen> {
  final TextEditingController _captionController = TextEditingController();

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  void _confirmSend() {
    Navigator.of(context).pop(_captionController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          'Send to ${widget.recipientTitle}',
          style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Expanded(
              child: Center(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Image.memory(
                    widget.imageBytes,
                    fit: BoxFit.contain,
                    semanticLabel: 'Selected photo preview',
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _captionController,
                      style: const TextStyle(color: Colors.white),
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 1,
                      maxLines: 3,
                      decoration: InputDecoration(
                        hintText: 'Add a caption...',
                        hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                      ),
                      onSubmitted: (_) => _confirmSend(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Semantics(
                    button: true,
                    label: 'Send photo',
                    child: IconButton.filled(
                      onPressed: _confirmSend,
                      icon: const Icon(Icons.send_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
