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

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  String _currentChannel = 'general';
  bool _isLoading = false; // <--- ADD THIS LINE HERE

  // Get the current user instance once
  final User? currentUser = FirebaseAuth.instance.currentUser;

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (context) => const LoginScreen()),
      );
    }
  }

  // 1. The Send Message Function
  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return; // Don't send empty messages
    // --- NEW VALIDATION RULE ---
    if (text.length > 500) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Message exceeds the 500-character limit!'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return; // Stop the function from sending the message
    }
    // Clear the text field immediately for good UX
    _messageController.clear();

    try {
      // Push the message payload to Firestore
      await FirebaseFirestore.instance
          .collection('channels')
          .doc(_currentChannel)
          .collection('messages')
          .add({
            'text': text,
            'senderId': currentUser?.uid,
            'senderName': currentUser?.displayName ?? 'Student',
            'timestamp':
                FieldValue.serverTimestamp(), // Let Google's servers set the exact time
          });
    } catch (e) {
      print('Error sending message: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to send message: $e')));
      }
    }
  }

  // 1. Show the Action Menu (Edit/Delete)
  void _showOptions(String docId, String currentText) {
    showModalBottomSheet(
      context: context,
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.edit, color: Colors.blue),
            title: const Text('Edit Message'),
            onTap: () {
              Navigator.pop(context);
              _showEditDialog(docId, currentText);
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete, color: Colors.red),
            title: const Text('Delete Message'),
            onTap: () {
              Navigator.pop(context);
              _confirmDelete(docId);
            },
          ),
        ],
      ),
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
              'senderId': currentUser?.uid,
              'senderName': currentUser?.displayName ?? 'Student',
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
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            UserAccountsDrawerHeader(
              decoration: const BoxDecoration(color: Colors.blue),
              accountName: Text(currentUser?.displayName ?? 'Developer'),
              accountEmail: Text(currentUser?.email ?? ''),
              currentAccountPicture: CircleAvatar(
                backgroundImage: currentUser?.photoURL != null
                    ? NetworkImage(currentUser!.photoURL!)
                    : null,
                child: currentUser?.photoURL == null
                    ? const Icon(Icons.person)
                    : null,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.tag),
              title: const Text('general'),
              onTap: () {
                setState(() => _currentChannel = 'general');
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.tag),
              title: const Text('study'),
              onTap: () {
                setState(() => _currentChannel = 'study');
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.dark_mode),
              title: const Text('Dark Mode'),
              trailing: Consumer<ThemeProvider>(
                builder: (context, themeProvider, child) {
                  return Switch(
                    value: themeProvider.isDarkMode,
                    onChanged: (value) {
                      themeProvider.toggleTheme(value);
                    },
                  );
                },
              ),
            ),
          ],
        ),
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

                    return MessageBubble(
                      sender: messageSender,
                      text: messageText,
                      isMe: isMe,
                      imageUrl: imageUrl,
                      time: formattedTime,
                      isEdited: isEdited, // Pass it
                      onLongPress: () =>
                          _showOptions(messageId, messageText), // Pass it
                    );
                  },
                );
              },
            ),
          ),

          // 3. The Input Area (Updated with Image Button)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
            color: Colors.white,
            child: Row(
              children: [
                // --- ADD THE IMAGE BUTTON HERE (LEFT SIDE) ---
                IconButton(
                  icon: const Icon(Icons.photo, color: Colors.blue),
                  onPressed: _isLoading
                      ? null
                      : _pickAndSendImage, // Disable if uploading
                ),

                Expanded(
                  child: TextField(
                    controller: _messageController,
                    enabled: !_isLoading, // Disable typing if uploading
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

                // The Send Button (Right Side)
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
        ],
      ),
    );
  }
}

class MessageBubble extends StatelessWidget {
  final String sender;
  final String text;
  final String? imageUrl;
  final bool isMe;
  final String time;
  final bool isEdited;
  final VoidCallback? onLongPress;

  const MessageBubble({
    super.key,
    required this.sender,
    required this.text,
    this.imageUrl,
    required this.isMe,
    required this.time,
    this.isEdited = false,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    // 1. Check if we are currently in Dark Mode
    final bool isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final bool hasImage = imageUrl != null && imageUrl!.isNotEmpty;

    return GestureDetector(
      onLongPress: isMe ? onLongPress : null,
      child: Padding(
        padding: const EdgeInsets.all(10.0),
        child: Column(
          crossAxisAlignment: isMe
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            // Sender & Time
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  sender,
                  style: TextStyle(
                    fontSize: 12.0,
                    // Adaptive color for name: lighter in dark mode, darker in light mode
                    color: isDarkMode ? Colors.white70 : Colors.black54,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  "$time${isEdited ? ' (edited)' : ''}",
                  style: TextStyle(
                    fontSize: 10.0,
                    // Adaptive color for timestamp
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
                        // Adaptive bubble color: Dark grey for others in dark mode
                        : (isDarkMode ? Colors.grey[800] : Colors.grey[200])),
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: hasImage
                    ? EdgeInsets.zero
                    : const EdgeInsets.symmetric(
                        vertical: 10.0,
                        horizontal: 16.0,
                      ),
                child: hasImage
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
                              child: Center(child: CircularProgressIndicator()),
                            );
                          },
                        ),
                      )
                    : Text(
                        text,
                        style: TextStyle(
                          fontSize: 15.0,
                          // Adaptive text color: White for 'me' and light text for 'others' in dark mode
                          color: isMe
                              ? Colors.white
                              : (isDarkMode ? Colors.white : Colors.black87),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
