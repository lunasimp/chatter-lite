import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'chat_screen.dart';


class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    // 1. Initialize Google Sign-In exactly ONCE when the screen loads
    _initGoogleSignIn();
  }

  Future<void> _initGoogleSignIn() async {
    try {
      await GoogleSignIn.instance.initialize(
        // clientId is used by the Web platform
        clientId: '791245273336-s5u1k92o4v2nvtqdemcosmqhupcfbhiq.apps.googleusercontent.com',
        // serverClientId is REQUIRED by Android to generate the token for Firebase
        serverClientId: '791245273336-s5u1k92o4v2nvtqdemcosmqhupcfbhiq.apps.googleusercontent.com',
      );
    } catch (e) {
      print('Google Sign-In init error: $e');
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // 2. Trigger the Authentication flow
      final GoogleSignInAccount? googleUser = await GoogleSignIn.instance.authenticate();

      // 3. Check if user canceled the popup
      if (googleUser == null) {
        setState(() {
          _isLoading = false;
        });
        return; 
      }

      // 4. Request basic scopes to get the Access Token
      final clientAuth = await googleUser.authorizationClient?.authorizeScopes(['email']);

      // 5. Obtain the ID token (AuthN) - MAKE SURE 'await' IS HERE
      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;

      // 6. Create the Firebase credential using BOTH tokens
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: clientAuth?.accessToken,
        idToken: googleAuth.idToken,
      );

      // 7. Sign in to Firebase with the new credential
      final UserCredential userCredential = 
          await FirebaseAuth.instance.signInWithCredential(credential);
      final User? user = userCredential.user;

      // --- NEW: PHASE 1 DATABASE REGISTRATION ---
      if (user != null) {
        final userDocRef = FirebaseFirestore.instance.collection('users').doc(user.uid);
        final docSnapshot = await userDocRef.get();

        if (!docSnapshot.exists) {
          // FIRST TIME LOGIN: Create the user profile in Firestore
          await userDocRef.set({
            'uid': user.uid,
            'email': user.email ?? 'No Email',
            'displayName': user.displayName ?? 'Student',
            'photoUrl': user.photoURL ?? '',
            'createdAt': FieldValue.serverTimestamp(),
            'lastActive': FieldValue.serverTimestamp(),
            'role': 'member', // Everyone starts as a member!
          });
          print("New user created in Firestore!");
        } else {
          // RETURNING USER: Update their last active timestamp
          await userDocRef.update({
            'lastActive': FieldValue.serverTimestamp(),
          });
          print("Existing user logged in. Timestamp updated.");
        }
      }
      // --- END OF NEW CODE ---

      // SUCCESS!
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Welcome, ${userCredential.user?.displayName}!'),
            backgroundColor: Colors.green,
          ),
        );
        
        // Route to the Main Chat Screen and remove the Login Screen from history
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (context) => const ChatScreen()),
        );
      }

    } catch (e) {
      print('=================== GOOGLE SIGN IN ERROR ===================');
      print(e.toString());
      print('============================================================');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Login failed: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // App Logo / Title
            const Icon(Icons.chat_bubble_outline, size: 80, color: Colors.blue),
            const SizedBox(height: 16),
            const Text(
              'ChatterLite',
              style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 48),

            // Sign In Button
            _isLoading
                ? const CircularProgressIndicator()
                : ElevatedButton.icon(
                    onPressed: _signInWithGoogle,
                    icon: Image.network(
                      'https://upload.wikimedia.org/wikipedia/commons/thumb/c/c1/Google_%22G%22_logo.svg/1200px-Google_%22G%22_logo.svg.png',
                      height: 24,
                      errorBuilder: (context, error, stackTrace) =>
                          const Icon(Icons.error), 
                    ),
                    label: const Text(
                      'Sign in with Google',
                      style: TextStyle(fontSize: 16),
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}