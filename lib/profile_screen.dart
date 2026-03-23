import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;
  final TextEditingController _nameController = TextEditingController();

  bool _isLoading = true;
  bool _isUploading = false;
  String _currentPhotoUrl = '';

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  // 1. Load current data from Firestore
  Future<void> _loadUserData() async {
    if (currentUser == null) return;

    final doc = await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).get();
    if (doc.exists) {
      final data = doc.data()!;
      if (mounted) {
        setState(() {
          _nameController.text = data['displayName'] ?? '';
          _currentPhotoUrl = data['photoUrl'] ?? '';
          _isLoading = false;
        });
      }
    }
  }

  // 2. Cloudinary Upload Logic
  Future<void> _changePicture() async {
    final picker = ImagePicker();
    final XFile? pickedFile = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 50,
    );

    if (pickedFile == null) return;

    setState(() => _isUploading = true);

    try {
      const String cloudName = "dysnp9hll";
      const String uploadPreset = "chatter_lite_preset";

      var request = http.MultipartRequest(
        'POST',
        Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/image/upload'),
      );

      request.fields['upload_preset'] = uploadPreset;
      request.files.add(await http.MultipartFile.fromPath('file', pickedFile.path));

      var response = await request.send();

      if (response.statusCode == 200) {
        var responseData = await response.stream.toBytes();
        var jsonResponse = json.decode(utf8.decode(responseData));
        String imageUrl = jsonResponse['secure_url'];

        // Update the UI immediately with the new picture
        setState(() {
          _currentPhotoUrl = imageUrl;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Image uploaded! Click Save to apply.'), backgroundColor: Colors.green),
          );
        }
      } else {
        throw Exception("Failed to upload to Cloudinary");
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Upload failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  // 3. Save to Firebase Logic
  Future<void> _saveProfile() async {
    if (currentUser == null) return;

    setState(() => _isLoading = true);

    final newName = _nameController.text.trim();

    try {
      // Update Firebase Auth Profile (so currentUser.displayName updates)
      await currentUser!.updateDisplayName(newName);
      if (_currentPhotoUrl.isNotEmpty) {
        await currentUser!.updatePhotoURL(_currentPhotoUrl);
      }

      // Update Firestore 'users' collection
      await FirebaseFirestore.instance.collection('users').doc(currentUser!.uid).update({
        'displayName': newName,
        'photoUrl': _currentPhotoUrl,
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile updated successfully!'), backgroundColor: Colors.green),
        );
        Navigator.pop(context); // Go back to the chat screen
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update profile: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView( // Prevents keyboard overflow error
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  // Avatar Display with Loading Overlay
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      CircleAvatar(
                        radius: 50,
                        backgroundColor: Colors.blueGrey,
                        backgroundImage: _currentPhotoUrl.isNotEmpty ? NetworkImage(_currentPhotoUrl) : null,
                        child: _currentPhotoUrl.isEmpty ? const Icon(Icons.person, size: 50, color: Colors.white) : null,
                      ),
                      if (_isUploading)
                        const CircularProgressIndicator(color: Colors.white),
                    ],
                  ),
                  const SizedBox(height: 10),
                  
                  // The Fixed Button!
                  TextButton.icon(
                    icon: const Icon(Icons.camera_alt), 
                    label: const Text('Change Picture'),
                    onPressed: _isUploading ? null : _changePicture,
                  ),
                  const SizedBox(height: 20),

                  // Name Input
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: 'Display Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 30),

                  // Save Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.blue, foregroundColor: Colors.white),
                      onPressed: _isUploading ? null : _saveProfile,
                      child: const Text('Save Changes'),
                    ),
                  )
                ],
              ),
            ),
    );
  }
}