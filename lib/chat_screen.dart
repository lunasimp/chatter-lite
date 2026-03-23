import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // Added Firestore import
import 'login_screen.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'package:provider/provider.dart'; // For theme switching
import 'theme_provider.dart';
import 'dart:async';
import 'manage_channels_screen.dart';
import 'profile_screen.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'widgets/message_bubble.dart';
import 'widgets/chat_drawer.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  String _currentChannel = 'general';
  bool _isLoading = false; // <--- ADD THIS LINE HERE
  Timer? _typingTimer;
  bool _isTypingLocal = false;
  bool _isAdmin = false;
  bool _showEmojiPicker = false;
  final FocusNode _focusNode = FocusNode();
  String? _replyMessageId;
  String? _replySender;
  String? _replyText;
  String? _replyImageUrl;

  // Get the current user instance once
  final User? currentUser = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _checkAdminStatus();

    // Listen for keyboard pops
    _focusNode.addListener(() {
      if (_focusNode.hasFocus) {
        setState(() {
          _showEmojiPicker = false;
        });
      }
    });
  }

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const LoginScreen()),
      );
    }
  }

  Future<void> _sendMessage() async {
    final freshUser = FirebaseAuth.instance.currentUser;
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    if (text.length > 500) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Message exceeds the 500-character limit!'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    // 1. Clear the text field
    _messageController.clear();

    // 2. FORCE TYPING STATUS TO FALSE HERE
    _updateTypingStatus(false);

    try {
      await FirebaseFirestore.instance
          .collection('channels')
          .doc(_currentChannel)
          .collection('messages')
          .add({
            'text': text,
            'senderId': freshUser?.uid,
            'senderName': freshUser?.displayName ?? 'Student',
            'senderPhotoUrl': freshUser?.photoURL,
            'timestamp': FieldValue.serverTimestamp(),
            if (_replyMessageId != null) 'replyMessageId': _replyMessageId,
            if (_replySender != null) 'replySender': _replySender,
            if (_replyText != null) 'replyText': _replyText,
            if (_replyImageUrl != null) 'replyImageUrl': _replyImageUrl,
          });
      _cancelReply();
    } catch (e) {
      // ... your error handling ...
    }
  }

  // --- NEW: Add or Update a Reaction ---
  Future<void> _addReaction(String messageId, String emoji) async {
    if (currentUser == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('channels')
          .doc(_currentChannel)
          .collection('messages')
          .doc(messageId)
          .set({
            // We use 'set' with merge: true so we don't overwrite the whole document
            'reactions': {currentUser!.uid: emoji},
          }, SetOptions(merge: true));
    } catch (e) {
      print("Error adding reaction: $e");
    }
  }

  // 1. Show the Action Menu (Edit/Delete)
  // Update the parameters to include `isMe`
  // Added 'senderName' to the parameters so we know who we are replying to!
  void _showOptions(
    String messageId,
    String currentText,
    bool isMe,
    String senderName,
    String? imageUrl,
  ) {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: [
              // --- 1. QUICK REACTION BAR ---
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: ['❤️', '😂', '😮', '😢', '👍', '🔥'].map((emoji) {
                    return GestureDetector(
                      onTap: () {
                        Navigator.pop(context);
                        _addReaction(messageId, emoji);
                      },
                      child: Text(emoji, style: const TextStyle(fontSize: 28)),
                    );
                  }).toList(),
                ),
              ),
              const Divider(),

              // --- 2. Reply Button (Everyone can see this) ---
              ListTile(
                leading: const Icon(Icons.reply, color: Colors.green),
                title: const Text('Reply'),
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _replyMessageId = messageId;
                    _replySender = senderName;
                    _replyText = currentText.isEmpty ? '📷 Photo' : currentText;
                    _replyImageUrl = imageUrl;
                  });
                  _focusNode.requestFocus();
                },
              ),

              // --- 3. Edit Button (Only Sender can see this) ---
              if (isMe)
                ListTile(
                  leading: const Icon(Icons.edit, color: Colors.blue),
                  title: const Text('Edit Message'),
                  onTap: () {
                    Navigator.pop(context);
                    _showEditDialog(messageId, currentText);
                  },
                ),

              // --- 4. Delete Button (Sender OR Admin can see this) ---
              if (isMe || _isAdmin)
                ListTile(
                  leading: const Icon(Icons.delete, color: Colors.red),
                  title: const Text(
                    'Delete Message',
                    style: TextStyle(color: Colors.red),
                  ),
                  onTap: () async {
                    Navigator.pop(context);
                    await FirebaseFirestore.instance
                        .collection('channels')
                        .doc(_currentChannel)
                        .collection('messages')
                        .doc(messageId)
                        .delete();
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  // 2. The Edit Dialog
  void _showEditDialog(String docId, String currentText) {
    final editController = TextEditingController(text: currentText);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Message'),
        content: TextField(
          controller: editController,
          autofocus: true,
          decoration: const InputDecoration(hintText: "Enter new message"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newText = editController.text.trim();
              if (newText.isEmpty) return; // TC_09 validation

              await FirebaseFirestore.instance
                  .collection('channels')
                  .doc(_currentChannel)
                  .collection('messages')
                  .doc(docId)
                  .update({'text': newText, 'isEdited': true});

              if (mounted) Navigator.pop(context);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  // 3. The Delete Confirmation
  void _confirmDelete(String docId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Message?'),
        content: const Text('This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              await FirebaseFirestore.instance
                  .collection('channels')
                  .doc(_currentChannel)
                  .collection('messages')
                  .doc(docId)
                  .delete();
              if (mounted) Navigator.pop(context);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndSendImage() async {
    final freshUser = FirebaseAuth.instance.currentUser;
    final picker = ImagePicker();

    // 1. Open the gallery to pick an image
    final XFile? pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 50, // Compress to 50% to save your Cloudinary credits!
    );

    if (pickedFile == null) return; // User cancelled

    setState(() => _isLoading = true);

    try {
      // 2. Cloudinary Config (Get these from your Cloudinary Dashboard)
      const String cloudName = "dysnp9hll";
      const String uploadPreset = "chatter_lite_preset";

      // 3. Create the Multipart Request
      var request = http.MultipartRequest(
        'POST',
        Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload'),
      );

      request.fields['upload_preset'] = uploadPreset;
      request.files.add(
        await http.MultipartFile.fromPath('file', pickedFile.path),
      );

      // 4. Fire off the request
      var response = await request.send();

      if (response.statusCode == 200) {
        var responseData = await response.stream.toBytes();
        var jsonResponse = json.decode(utf8.decode(responseData));
        String imageUrl = jsonResponse['secure_url'];

        // 5. Send the Image URL to Firestore
        await FirebaseFirestore.instance
            .collection('channels')
            .doc(_currentChannel)
            .collection('messages')
            .add({
              'text': '', // No text for image messages
              'imageUrl': imageUrl,
              'senderId': freshUser?.uid,
              'senderName': freshUser?.displayName ?? 'Student',
              'senderPhotoUrl': freshUser?.photoURL,
              'timestamp': FieldValue.serverTimestamp(),
              'isEdited': false,
            });
      } else {
        throw Exception("Failed to upload to Cloudinary");
      }
    } catch (e) {
      print("Upload Error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Upload failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _updateTypingStatus(bool isTyping) async {
    if (currentUser == null) return;

    await FirebaseFirestore.instance
        .collection('channels')
        .doc(_currentChannel)
        .collection('typing')
        .doc(currentUser!.uid)
        .set({
          'userName': currentUser!.displayName ?? 'Student',
          'isTyping': isTyping,
          'lastActive': FieldValue.serverTimestamp(),
        });
  }

  void _onTypingChanged() {
    // If not already marked as typing, update the DB
    if (!_isTypingLocal) {
      _isTypingLocal = true;
      _updateTypingStatus(true);
    }

    // Reset the timer every time a key is pressed
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      // After 2 seconds of silence, set typing to false
      _isTypingLocal = false;
      _updateTypingStatus(false);
    });
  }

  // 3. Fetch the role from Firestore
  Future<void> _checkAdminStatus() async {
    if (currentUser == null) return;
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUser!.uid)
        .get();

    if (doc.exists && doc.data()!['role'] == 'admin') {
      if (mounted) {
        setState(() {
          _isAdmin = true;
        });
      }
    }
  }

  void _toggleEmojiPicker() {
    setState(() {
      _showEmojiPicker = !_showEmojiPicker;
      if (_showEmojiPicker) {
        // Hide the native keyboard when showing emojis
        FocusManager.instance.primaryFocus?.unfocus();
      } else {
        // Show the native keyboard when hiding emojis
        _focusNode.requestFocus();
      }
    });
  }

  void _cancelReply() {
    setState(() {
      _replyMessageId = null;
      _replySender = null;
      _replyText = null;
      _replyImageUrl = null;
    });
  }

  @override
  void dispose() {
    _typingTimer?.cancel();
    _updateTypingStatus(false);
    _messageController.dispose();
    _focusNode.dispose(); // <--- ADD THIS
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('# $_currentChannel'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      // Look how clean this is now!
      drawer: ChatDrawer(
        currentChannel: _currentChannel,
        onChannelSelected: (newChannel) {
          setState(() {
            _currentChannel = newChannel;
          });
        },
      ),
      body: Column(
        children: [
          // 2. The Real-Time Message Stream
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('channels')
                  .doc(_currentChannel)
                  .collection('messages')
                  .orderBy(
                    'timestamp',
                    descending: true,
                  ) // Order newest to oldest
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(child: Text('Something went wrong.'));
                }

                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final messages = snapshot.data!.docs;

                if (messages.isEmpty) {
                  return Center(
                    child: Text(
                      'No messages in #$_currentChannel yet.\nBe the first to say hi!',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey),
                    ),
                  );
                }

                // ListView.builder is optimized for long lists
                return ListView.builder(
                  reverse: true,
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final doc = messages[index]; // Get the full document
                    final messageData = doc.data() as Map<String, dynamic>;

                    final messageId = doc.id; // Get the unique Firestore ID
                    final messageText = messageData['text'] ?? '';
                    final messageSender =
                        messageData['senderName'] ?? 'Unknown';
                    final senderId = messageData['senderId'] ?? '';
                    final isMe = senderId == currentUser?.uid;
                    final isEdited =
                        messageData['isEdited'] ?? false; // Get edited status
                    final imageUrl =
                        messageData['imageUrl']; // Extract from Firestore
                    final senderPhotoUrl =
                        messageData['senderPhotoUrl']; // Extract it
                    final replySender = messageData['replySender'];
                    final replyText = messageData['replyText'];
                    final replyImageUrl = messageData['replyImageUrl'];
                    final reactions =
                        messageData['reactions'] as Map<String, dynamic>?;
                    // --- NEW TIME LOGIC ---
                    String formattedTime = '';
                    // Check if timestamp exists (it might be null for a split second while sending)
                    if (messageData['timestamp'] != null) {
                      final Timestamp timestamp =
                          messageData['timestamp'] as Timestamp;
                      final DateTime dateTime = timestamp
                          .toDate(); // Convert to local device time

                      // Format manually to HH:MM (e.g., 14:05)
                      final String hour = dateTime.hour.toString().padLeft(
                        2,
                        '0',
                      );
                      final String minute = dateTime.minute.toString().padLeft(
                        2,
                        '0',
                      );
                      formattedTime = '$hour:$minute';
                    }

                    // Inside your ListView.builder:
                    return MessageBubble(
                      sender: messageSender,
                      text: messageText,
                      isMe: isMe,
                      isAdmin: _isAdmin, // 1. Pass the admin status down
                      imageUrl: imageUrl,
                      senderPhotoUrl: senderPhotoUrl,
                      time: formattedTime,
                      isEdited: isEdited,
                      replySender: replySender, // <--- Pass it
                      replyText: replyText, // <--- Pass it
                      replyImageUrl: replyImageUrl,
                      reactions: reactions,
                      // 2. Pass 'isMe' into the options menu so it knows whether to show "Edit"
                      // Inside your ListView.builder:
                      onLongPress: () => _showOptions(
                        messageId,
                        messageText,
                        isMe,
                        messageSender,
                        imageUrl,
                      ),
                    );
                  },
                );
              },
            ),
          ),

          // --- NEW: Typing Indicator Stream ---
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('channels')
                .doc(_currentChannel)
                .collection('typing')
                .where(
                  'isTyping',
                  isEqualTo: true,
                ) // Only get people who are typing
                .snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return const SizedBox.shrink(); // Hide if no one is typing
              }

              // Filter out our own typing status
              final typingUsers = snapshot.data!.docs
                  .where((doc) => doc.id != currentUser?.uid)
                  .map((doc) => doc['userName'] as String)
                  .toList();

              if (typingUsers.isEmpty) return const SizedBox.shrink();

              String text = typingUsers.length == 1
                  ? '${typingUsers[0]} is typing...'
                  : '${typingUsers.length} people are typing...';

              return Container(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white60
                        : Colors.black54,
                  ),
                ),
              );
            },
          ),
          // --- End of Typing Indicator ---
          // --- NEW: Reply Banner ---
          if (_replyMessageId != null)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 8.0,
              ),
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.grey[850]
                  : Colors.grey[200],
              child: Row(
                children: [
                  const Icon(Icons.reply, color: Colors.blue),
                  const SizedBox(width: 8),
                  // --- SHOW THUMBNAIL IN BANNER ---
                  if (_replyImageUrl != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.network(
                          _replyImageUrl!,
                          width: 35,
                          height: 35,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Replying to $_replySender',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.blue,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          _replyText!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: _cancelReply, // Let the user cancel the reply
                  ),
                ],
              ),
            ),

          // ... your existing Input Area Container ...
          // 3. The Input Area (Updated with Emoji Button)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
            color: Theme.of(context).brightness == Brightness.dark
                ? Colors.grey[900]
                : Colors.white,
            child: Row(
              children: [
                // --- NEW EMOJI TOGGLE BUTTON ---
                IconButton(
                  icon: Icon(
                    _showEmojiPicker
                        ? Icons.keyboard
                        : Icons.emoji_emotions_outlined,
                    color: Colors.blue,
                  ),
                  onPressed: _toggleEmojiPicker,
                ),

                // Image Upload Button
                IconButton(
                  icon: const Icon(Icons.photo, color: Colors.blue),
                  onPressed: _isLoading ? null : _pickAndSendImage,
                ),

                Expanded(
                  child: TextField(
                    controller: _messageController,
                    focusNode: _focusNode, // <--- 1. ATTACH THE FOCUS NODE HERE
                    onChanged: (_) => _onTypingChanged(),
                    enabled: !_isLoading,
                    decoration: InputDecoration(
                      hintText: _isLoading
                          ? 'Uploading...'
                          : 'Message #$_currentChannel',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(25.0),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                      ),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),

                const SizedBox(width: 8.0),

                // The Send Button
                CircleAvatar(
                  backgroundColor: Colors.blue,
                  child: _isLoading
                      ? const Padding(
                          padding: EdgeInsets.all(8.0),
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : IconButton(
                          icon: const Icon(Icons.send, color: Colors.white),
                          onPressed: _sendMessage,
                        ),
                ),
              ],
            ),
          ),

          // --- 4. THE ACTUAL EMOJI PICKER ---
          // This only shows up if _showEmojiPicker is true!
          if (_showEmojiPicker)
            SizedBox(
              height: 250, // Standard keyboard height
              child: EmojiPicker(
                textEditingController:
                    _messageController, // Automatically inserts emojis into the text field!
                onEmojiSelected: (category, emoji) {
                  _onTypingChanged(); // Trigger typing indicator when they pick an emoji
                },
                config: Config(
                  bottomActionBarConfig: const BottomActionBarConfig(
                    showSearchViewButton: false,
                  ),
                  categoryViewConfig: CategoryViewConfig(
                    backgroundColor:
                        Theme.of(context).brightness == Brightness.dark
                        ? Colors.grey[900]!
                        : Colors.white,
                    indicatorColor: Colors.blue,
                    iconColorSelected: Colors.blue,
                  ),
                  emojiViewConfig: EmojiViewConfig(
                    backgroundColor:
                        Theme.of(context).brightness == Brightness.dark
                        ? Colors.grey[900]!
                        : Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
