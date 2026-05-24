import 'package:flutter/material.dart';
import '../models/chat_models.dart';

class MediaGalleryScreen extends StatelessWidget {
  final List<ChatMessageModel> messages;

  const MediaGalleryScreen({super.key, required this.messages});

  @override
  Widget build(BuildContext context) {
    final mediaMessages = messages
        .where((m) => m.type == MessageType.image && m.mediaUrl != null)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Media (${mediaMessages.length})'),
      ),
      body: mediaMessages.isEmpty
          ? const Center(child: Text('No media in this conversation'))
          : GridView.builder(
              padding: const EdgeInsets.all(8),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 4,
                mainAxisSpacing: 4,
              ),
              itemCount: mediaMessages.length,
              itemBuilder: (context, index) {
                final message = mediaMessages[index];
                return GestureDetector(
                  onTap: () => _showFullImage(context, message.mediaUrl!),
                  child: Image.network(
                    message.mediaUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
                  ),
                );
              },
            ),
    );
  }

  void _showFullImage(BuildContext context, String url) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(backgroundColor: Colors.black),
          backgroundColor: Colors.black,
          body: Center(
            child: InteractiveViewer(
              child: Image.network(url),
            ),
          ),
        ),
      ),
    );
  }
}
