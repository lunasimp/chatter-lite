import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import '../theme_provider.dart';
import '../profile_screen.dart';
import '../manage_channels_screen.dart';

class ChatDrawer extends StatelessWidget {
  // --- THE "REMOTE CONTROLS" ---
  final String currentChannel;
  final Function(String) onChannelSelected;

  const ChatDrawer({
    super.key,
    required this.currentChannel,
    required this.onChannelSelected,
  });

  @override
  Widget build(BuildContext context) {
    final User? currentUser = FirebaseAuth.instance.currentUser;

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          // --- 1. PROFILE HEADER ---
          StreamBuilder<User?>(
            stream: FirebaseAuth.instance.userChanges(),
            builder: (context, snapshot) {
              final freshUser = snapshot.data ?? currentUser;

              return GestureDetector(
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ProfileScreen(),
                    ),
                  );
                },
                child: UserAccountsDrawerHeader(
                  decoration: const BoxDecoration(color: Colors.blue),
                  accountName: Text(freshUser?.displayName ?? 'Developer'),
                  accountEmail: Text(freshUser?.email ?? ''),
                  currentAccountPicture: CircleAvatar(
                    backgroundImage: freshUser?.photoURL != null && freshUser!.photoURL!.isNotEmpty
                        ? NetworkImage(freshUser.photoURL!)
                        : null,
                    child: freshUser?.photoURL == null || freshUser!.photoURL!.isEmpty
                        ? const Icon(Icons.person)
                        : null,
                  ),
                ),
              );
            },
          ),

          // --- 2. DYNAMIC CHANNEL LIST ---
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('channels')
                .orderBy('createdAt')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text('Error loading channels'),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final channels = snapshot.data!.docs;

              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: channels.length,
                itemBuilder: (context, index) {
                  final channelDoc = channels[index];
                  final channelId = channelDoc.id;

                  final channelData = channelDoc.data() as Map<String, dynamic>?;
                  final channelName = channelData != null && channelData.containsKey('name')
                      ? channelData['name']
                      : channelId;

                  // Use the passed-in variable to check if it's selected
                  final isSelected = currentChannel == channelId;

                  return ListTile(
                    leading: Icon(
                      Icons.tag,
                      color: isSelected ? Colors.blue : Colors.grey,
                    ),
                    title: Text(
                      channelName,
                      style: TextStyle(
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? Colors.blue : null,
                      ),
                    ),
                    tileColor: isSelected
                        ? (Theme.of(context).brightness == Brightness.dark
                            ? Colors.grey[800]
                            : Colors.blue[50])
                        : null,
                    onTap: () {
                      // Trigger the callback function to update the main screen!
                      onChannelSelected(channelId);
                      Navigator.pop(context); // Close the drawer
                    },
                  );
                },
              );
            },
          ),

          // --- 3. DARK MODE TOGGLE ---
          ListTile(
            leading: const Icon(Icons.dark_mode),
            title: const Text('Dark Mode'),
            trailing: Switch(
              value: Theme.of(context).brightness == Brightness.dark,
              onChanged: (value) {
                Provider.of<ThemeProvider>(context, listen: false).toggleTheme(value);
              },
            ),
          ),
          
          const Divider(),

          // --- 4. ADMIN PANEL ---
          FutureBuilder<DocumentSnapshot>(
            future: FirebaseFirestore.instance.collection('users').doc(currentUser?.uid).get(),
            builder: (context, snapshot) {
              if (snapshot.hasData && snapshot.data!.exists) {
                final userData = snapshot.data!.data() as Map<String, dynamic>;
                final role = userData['role'] ?? 'member';

                if (role != 'admin') return const SizedBox.shrink();

                return ListTile(
                  leading: const Icon(Icons.admin_panel_settings, color: Colors.red),
                  title: const Text(
                    'Manage Channels',
                    style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                  ),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const ManageChannelsScreen(),
                      ),
                    );
                  },
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }
}