import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart'; // Add this line

class ManageChannelsScreen extends StatefulWidget {
  const ManageChannelsScreen({super.key});

  @override
  State<ManageChannelsScreen> createState() => _ManageChannelsScreenState();
}

class _ManageChannelsScreenState extends State<ManageChannelsScreen> {
  
  // --- The 'Clear Chat' Logic ---
  Future<void> _clearChat(String channelId, String channelName) async {
    // 1. Show the Confirmation Dialog
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Clear #$channelName?'),
        content: const Text('This will permanently delete all messages in this channel. Are you sure?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false), // Cancel
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true), // Confirm
            child: const Text('Clear Chat', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    // 2. If they clicked Cancel, stop here.
    if (confirm != true) return;

    // 3. If they clicked Confirm, execute the batch deletion
    try {
      final messagesRef = FirebaseFirestore.instance
          .collection('channels')
          .doc(channelId)
          .collection('messages');

      // Get all messages in this channel
      final snapshot = await messagesRef.get();

      // We use a WriteBatch to delete multiple documents efficiently
      WriteBatch batch = FirebaseFirestore.instance.batch();
      for (var doc in snapshot.docs) {
        batch.delete(doc.reference);
      }

      await batch.commit(); // Fire the deletion!

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('All messages in #$channelName cleared!'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to clear chat: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // --- The 'Create Channel' Logic ---
  Future<void> _createNewChannel() async {
    final TextEditingController channelController = TextEditingController();

    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create New Channel'),
        content: TextField(
          controller: channelController,
          decoration: const InputDecoration(
            hintText: 'Channel Name (e.g., study-group)',
            prefixIcon: Icon(Icons.tag),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Create'),
          ),
        ],
      ),
    );

    if (confirm == true && channelController.text.trim().isNotEmpty) {
      final String channelName = channelController.text.trim();
      // Create a URL-friendly ID (e.g., "Study Group" -> "study_group")
      final String channelId = channelName.toLowerCase().replaceAll(' ', '_');

      try {
        // Create the ACTUAL document in the channels collection
        await FirebaseFirestore.instance.collection('channels').doc(channelId).set({
          'name': channelName,
          'createdBy': FirebaseAuth.instance.currentUser?.uid,
          'createdAt': FieldValue.serverTimestamp(),
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Channel #$channelName created!'), backgroundColor: Colors.green),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error creating channel: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  // --- The 'Edit Channel' Logic ---
  Future<void> _editChannel(String channelId, String currentName) async {
    final TextEditingController editController = TextEditingController(text: currentName);

    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Channel Name'),
        content: TextField(
          controller: editController,
          decoration: const InputDecoration(prefixIcon: Icon(Icons.edit)),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (confirm == true && editController.text.trim().isNotEmpty) {
      final String newName = editController.text.trim();
      try {
        await FirebaseFirestore.instance.collection('channels').doc(channelId).update({
          'name': newName,
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Channel updated to #$newName'), backgroundColor: Colors.green),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error updating channel: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  // --- The 'Delete Channel' Logic (Full Wipe) ---
  Future<void> _deleteChannel(String channelId, String channelName) async {
    bool? confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete #$channelName?'),
        content: const Text(
          'WARNING: This will permanently delete the channel AND all messages inside it. This cannot be undone.',
          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('DELETE', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final channelRef = FirebaseFirestore.instance.collection('channels').doc(channelId);
      
      // 1. Fetch all messages and typing indicators in the sub-collections
      final messagesSnapshot = await channelRef.collection('messages').get();
      final typingSnapshot = await channelRef.collection('typing').get();

      // 2. Add them all to a WriteBatch
      WriteBatch batch = FirebaseFirestore.instance.batch();
      
      for (var doc in messagesSnapshot.docs) {
        batch.delete(doc.reference);
      }
      for (var doc in typingSnapshot.docs) {
        batch.delete(doc.reference);
      }

      // 3. Finally, add the channel document itself to the batch
      batch.delete(channelRef);

      // 4. Execute the massive deletion all at once!
      await batch.commit();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Channel #$channelName completely deleted!'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete channel: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Channels'),
        backgroundColor: Colors.blueGrey, // Distinct color for the Admin area
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('channels').snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('Error loading channels'));
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final channels = snapshot.data!.docs;

          if (channels.isEmpty) {
            return const Center(child: Text('No channels found.'));
          }

          return ListView.builder(
            itemCount: channels.length,
            itemBuilder: (context, index) {
              final channel = channels[index];
              final channelId = channel.id;
              
              // We check if the channel has a 'name' field, otherwise we use the document ID
              final channelData = channel.data() as Map<String, dynamic>?;
              final channelName = channelData != null && channelData.containsKey('name') 
                  ? channelData['name'] 
                  : channelId;

              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: ListTile(
                  leading: const Icon(Icons.tag, color: Colors.blue),
                  title: Text(channelName, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('ID: $channelId'),
                  
                  // --- NEW: Clean Popup Menu for Admin Actions ---
                  trailing: PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert),
                    onSelected: (value) {
                      if (value == 'edit') {
                        _editChannel(channelId, channelName);
                      } else if (value == 'clear') {
                        _clearChat(channelId, channelName);
                      } else if (value == 'delete') {
                        _deleteChannel(channelId, channelName);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit, color: Colors.blue, size: 20),
                            SizedBox(width: 8),
                            Text('Edit Name'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'clear',
                        child: Row(
                          children: [
                            Icon(Icons.cleaning_services, color: Colors.orange, size: 20),
                            SizedBox(width: 8),
                            Text('Clear Chat'),
                          ],
                        ),
                      ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_forever, color: Colors.red, size: 20),
                            SizedBox(width: 8),
                            Text('Delete Channel', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createNewChannel,
        backgroundColor: Colors.blueGrey,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('New Channel'),
      ),
    );
  }
}