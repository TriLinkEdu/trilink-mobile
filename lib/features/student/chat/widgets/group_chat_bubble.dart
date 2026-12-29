import 'package:flutter/material.dart';
import '../../shared/widgets/profile_avatar.dart';
import '../models/chat_models.dart';

class GroupChatBubble extends StatelessWidget {
  final ChatMessageModel message;
  final bool isMe;
  final String time;
  final VoidCallback? onAvatarTap;
  final VoidCallback? onImageTap;
  final VoidCallback? onAttachmentTap;
  final VoidCallback? onLongPress;

  const GroupChatBubble({
    super.key,
    required this.message,
    required this.isMe,
    required this.time,
    this.onAvatarTap,
    this.onImageTap,
    this.onAttachmentTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final avatar = GestureDetector(
      onTap: onAvatarTap,
      child: ProfileAvatar(
        radius: 18,
        profileImagePath: message.senderProfileImage,
        fallbackText: message.senderName,
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isMe) ...[avatar, const SizedBox(width: 8)],
          Flexible(
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!isMe)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            message.senderName,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (message.senderRole != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: _roleColor(theme, message.senderRole!),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              message.senderRole!.toUpperCase(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                Container(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.of(context).size.width * 0.72,
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                  decoration: BoxDecoration(
                    color: isMe
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: GestureDetector(
                    onLongPress: onLongPress,
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (message.replyToId != null) ...[
                        Container(
                          padding: const EdgeInsets.all(6),
                          margin: const EdgeInsets.only(bottom: 4),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface.withAlpha(100),
                            borderRadius: BorderRadius.circular(6),
                            border: Border(
                              left: BorderSide(color: theme.colorScheme.primary, width: 3),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (message.replyToSender != null)
                                Text(
                                  message.replyToSender!,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              if (message.replyToText != null)
                                Text(
                                  message.replyToText!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11),
                                ),
                            ],
                          ),
                        ),
                      ],
                      if (message.type == MessageType.image &&
                          message.mediaUrl != null) ...[
                        GestureDetector(
                          onTap: onImageTap,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              message.mediaUrl!,
                              height: 170,
                              width: 230,
                              fit: BoxFit.cover,
                              loadingBuilder: (context, child, loadingProgress) {
                                if (loadingProgress == null) return child;
                                return Container(
                                  color: theme.colorScheme.surfaceContainerHighest,
                                  height: 170,
                                  width: 230,
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      value: loadingProgress.expectedTotalBytes != null
                                          ? loadingProgress.cumulativeBytesLoaded /
                                              loadingProgress.expectedTotalBytes!
                                          : null,
                                    ),
                                  ),
                                );
                              },
                              errorBuilder: (context, error, stackTrace) => Container(
                                color: theme.colorScheme.surfaceContainerHighest,
                                alignment: Alignment.center,
                                height: 170,
                                width: 230,
                                child: Text(
                                  'Unable to load image',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (message.type == MessageType.file &&
                          message.mediaUrl != null) ...[
                        GestureDetector(
                          onTap: onAttachmentTap,
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.insert_drive_file_outlined,
                                  size: 18,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        message.mediaName ?? 'Attachment',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelLarge,
                                      ),
                                      if (message.mediaSize != null)
                                        Text(
                                          _formatBytes(message.mediaSize!),
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (message.content.isNotEmpty) ...[
                        if (message.type != MessageType.text)
                          const SizedBox(height: 8),
                        Text(
                          message.content,
                          style: TextStyle(
                            color: isMe
                                ? theme.colorScheme.onPrimaryContainer
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                      Text(
                        time,
                        style: TextStyle(
                          fontSize: 10,
                          color: isMe
                              ? theme.colorScheme.onPrimaryContainer
                                  .withAlpha(179)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      // Reactions
                      if (message.reactions.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          children: message.allEmojis.map((emoji) {
                            final count = message.getReactionCount(emoji);
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text('$emoji $count', style: const TextStyle(fontSize: 12)),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                  ),
                ),
              ],
            ),
          ),
          if (isMe) ...[const SizedBox(width: 8), avatar],
        ],
      ),
    );
  }

  Color _roleColor(ThemeData theme, String role) {
    if (role == 'teacher') return Colors.orange;
    if (role == 'student') return theme.colorScheme.primary;
    return Colors.grey;
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB'];
    int unitIndex = 0;
    double size = bytes.toDouble();
    while (size >= 1024 && unitIndex < units.length - 1) {
      size /= 1024;
      unitIndex += 1;
    }
    return '${size.toStringAsFixed(size < 10 ? 1 : 0)} ${units[unitIndex]}';
  }
}
