import 'package:flutter/material.dart';

import '../models/chat_models.dart';

class ChatBubble extends StatelessWidget {
  final String message;
  final bool isMe;
  final String time;

  /// Sender's display name. Shown above incoming messages (e.g. in groups) so
  /// participants aren't anonymous. Omitted for own messages.
  final String? senderName;

  final MessageType type;

  const ChatBubble({
    super.key,
    required this.message,
    required this.isMe,
    required this.time,
    this.senderName,
    this.type = MessageType.text,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showName =
        !isMe && senderName != null && senderName!.trim().isNotEmpty;
    final onColor = isMe
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurface;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: isMe
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (showName)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    senderName!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ),
            if (type == MessageType.image || type == MessageType.file)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      type == MessageType.image
                          ? Icons.image_outlined
                          : Icons.insert_drive_file_outlined,
                      size: 18,
                      color: onColor,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _attachmentLabel,
                        style: TextStyle(
                          color: onColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Text(
                message,
                style: TextStyle(color: onColor),
              ),
            Text(
              time,
              style: TextStyle(
                fontSize: 10,
                color: isMe
                    ? theme.colorScheme.onPrimaryContainer.withAlpha(179)
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _attachmentLabel {
    final trimmed = message.trim();
    for (final prefix in const ['[Image]', '[File]']) {
      if (trimmed.startsWith(prefix)) {
        final rest = trimmed.substring(prefix.length).trim();
        if (rest.isNotEmpty) return rest;
      }
    }
    return trimmed.isNotEmpty
        ? trimmed
        : (type == MessageType.image ? 'Photo' : 'File');
  }
}
