import 'package:flutter/material.dart';

class MessageBubble extends StatelessWidget {
  final String sender;
  final String text;
  final String? imageUrl;
  final String? senderPhotoUrl;
  final bool isMe;
  final String time;
  final bool isEdited;
  final VoidCallback? onLongPress;
  final bool isAdmin;
  final String? replySender;
  final String? replyText;
  final String? replyImageUrl;
  final Map<String, dynamic>? reactions;

  const MessageBubble({
    super.key,
    required this.sender,
    required this.text,
    this.imageUrl,
    this.senderPhotoUrl,
    required this.isMe,
    this.isAdmin = false,
    required this.time,
    this.isEdited = false,
    this.onLongPress,
    this.replySender,
    this.replyText,
    this.replyImageUrl,
    this.reactions,
  });

  @override
  Widget build(BuildContext context) {
    // 1. Check if we are currently in Dark Mode
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final bool hasImage = imageUrl != null && imageUrl!.isNotEmpty;

    // 2. Create the Avatar Widget
    Widget avatar = CircleAvatar(
      radius: 16,
      backgroundColor: Colors.blueGrey,
      backgroundImage: senderPhotoUrl != null && senderPhotoUrl!.isNotEmpty
          ? NetworkImage(senderPhotoUrl!)
          : null,
      child: senderPhotoUrl == null || senderPhotoUrl!.isEmpty
          ? const Icon(
              Icons.person,
              size: 20,
              color: Colors.white,
            )
          : null,
    );

    return GestureDetector(
      onLongPress: onLongPress, 
      child: Padding(
        padding: const EdgeInsets.all(10.0),
        child: Row(
          mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Avatar on the LEFT for other users
            if (!isMe) ...[avatar, const SizedBox(width: 8)],

            Flexible(
              child: Column(
                crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  // Sender & Time
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        sender,
                        style: TextStyle(
                          fontSize: 12.0,
                          color: isDarkMode ? Colors.white70 : Colors.black54,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        "$time${isEdited ? ' (edited)' : ''}",
                        style: TextStyle(
                          fontSize: 10.0,
                          color: isDarkMode ? Colors.white38 : Colors.black38,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Material(
                    elevation: hasImage ? 0 : 2.0,
                    color: hasImage
                        ? Colors.transparent
                        : (isMe
                            ? Colors.blue
                            : (isDarkMode ? Colors.grey[800] : Colors.grey[200])),
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: hasImage
                          ? EdgeInsets.zero
                          : const EdgeInsets.symmetric(
                              vertical: 10.0,
                              horizontal: 16.0,
                            ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // --- 1. THE QUOTE BOX ---
                          if (replySender != null && replyText != null)
                            Container(
                              margin: const EdgeInsets.only(bottom: 8.0),
                              padding: const EdgeInsets.all(8.0),
                              decoration: BoxDecoration(
                                color: isDarkMode ? Colors.black26 : Colors.black12,
                                borderRadius: BorderRadius.circular(8),
                                border: const Border(
                                  left: BorderSide(color: Colors.blue, width: 4),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (replyImageUrl != null)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 8.0),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: Image.network(
                                          replyImageUrl!,
                                          width: 40,
                                          height: 40,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                    ),
                                  Flexible(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          replySender!,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11,
                                            color: Colors.blue,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          replyText!,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: isDarkMode ? Colors.white70 : Colors.black87,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),

                          // --- 2. EXISTING IMAGE OR TEXT ---
                          hasImage
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(15),
                                  child: Image.network(
                                    imageUrl!,
                                    width: 250,
                                    fit: BoxFit.contain,
                                    loadingBuilder: (context, child, loadingProgress) {
                                      if (loadingProgress == null) return child;
                                      return const SizedBox(
                                        width: 250,
                                        height: 150,
                                        child: Center(
                                          child: CircularProgressIndicator(),
                                        ),
                                      );
                                    },
                                  ),
                                )
                              : Text(
                                  text,
                                  style: TextStyle(
                                    fontSize: 15.0,
                                    color: isMe
                                        ? Colors.white
                                        : (isDarkMode ? Colors.white : Colors.black87),
                                  ),
                                ),
                        ],
                      ),
                    ),
                  ),
                  
                  // --- 3. REACTION CHIPS ---
                  if (reactions != null && reactions!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4.0),
                      child: Wrap(
                        spacing: 4.0,
                        children: () {
                          Map<String, int> counts = {};
                          for (var emoji in reactions!.values) {
                            counts[emoji.toString()] = (counts[emoji.toString()] ?? 0) + 1;
                          }

                          return counts.entries.map((entry) {
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6.0, vertical: 2.0),
                              decoration: BoxDecoration(
                                color: isDarkMode ? Colors.grey[800] : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isDarkMode ? Colors.grey[700]! : Colors.grey[300]!,
                                  width: 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(entry.key, style: const TextStyle(fontSize: 14)),
                                  if (entry.value > 1) ...[
                                    const SizedBox(width: 4),
                                    Text(
                                      '${entry.value}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: isDarkMode ? Colors.white70 : Colors.black54,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }).toList();
                        }(),
                      ),
                    ),
                ],
              ),
            ),

            // Avatar on the RIGHT for current user
            if (isMe) ...[const SizedBox(width: 8), avatar],
          ],
        ),
      ),
    );
  }
}