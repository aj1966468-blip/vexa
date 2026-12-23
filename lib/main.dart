import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VexaBootApp());
}

class VexaBootApp extends StatelessWidget {
  const VexaBootApp({super.key});

  Future<Map<String, String?>> _initApp() async {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('Firebase init error: $e');
    }
    final prefs = await SharedPreferences.getInstance();
    return {
      'userId': prefs.getString('userId'),
      'userName': prefs.getString('userName'),
      'userContact': prefs.getString('userContact'),
    };
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, String?>>(
      future: _initApp(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: Color(0xFF00695C),
              body: Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),
          );
        }
        final data = snapshot.data ?? {};
        return VexaApp(
          savedId: data['userId'],
          savedName: data['userName'],
          savedContact: data['userContact'],
        );
      },
    );
  }
}

class VexaApp extends StatelessWidget {
  final String? savedId;
  final String? savedName;
  final String? savedContact;

  const VexaApp({super.key, this.savedId, this.savedName, this.savedContact});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'VEXA',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00796B)),
        fontFamily: 'Roboto',
      ),
      home: (savedId != null && savedName != null && savedContact != null)
          ? HomeScreen(
              currentUserId: savedId!,
              currentUserName: savedName!,
              currentUserContact: savedContact!,
            )
          : const LoginScreen(),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  Future<void> _registerAndEnter(String contact) async {
    String name = _nameController.text.trim();
    if (name.isEmpty || contact.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your Name and Phone/Gmail')),
      );
      return;
    }

    setState(() => _isLoading = true);
    String userId = contact.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');

    try {
      await FirebaseFirestore.instance.collection('users').doc(userId).set({
        'id': userId,
        'name': name,
        'contact': contact,
        'mood': '☕ Available',
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Firestore write error: $e');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userId', userId);
    await prefs.setString('userName', name);
    await prefs.setString('userContact', contact);

    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => HomeScreen(
          currentUserId: userId,
          currentUserName: name,
          currentUserContact: contact,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF004D40), Color(0xFF00897B), Color(0xFFE0F2F1)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.35, 0.8],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22.0),
              child: Card(
                elevation: 8,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset('assets/logo.png', height: 85),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Welcome to VEXA',
                        style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold, color: Color(0xFF00695C)),
                      ),
                      const Text('Connect The World • AFG Soft', style: TextStyle(fontSize: 12, color: Colors.grey)),
                      const SizedBox(height: 22),
                      TextField(
                        controller: _nameController,
                        decoration: InputDecoration(
                          labelText: 'Full Name (e.g. Ahmad)',
                          prefixIcon: const Icon(Icons.person, color: Color(0xFF00796B)),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: TabBar(
                          controller: _tabController,
                          indicatorSize: TabBarIndicatorSize.tab,
                          indicator: BoxDecoration(
                            color: const Color(0xFF00796B),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          labelColor: Colors.white,
                          unselectedLabelColor: Colors.black87,
                          tabs: const [
                            Tab(icon: Icon(Icons.phone), text: 'Phone'),
                            Tab(icon: Icon(Icons.email), text: 'Gmail'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 155,
                        child: TabBarView(
                          controller: _tabController,
                          children: [
                            Column(
                              children: [
                                TextField(
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                  decoration: InputDecoration(
                                    labelText: 'Phone Number (+93700000000)',
                                    prefixIcon: const Icon(Icons.phone_android),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                SizedBox(
                                  width: double.infinity,
                                  height: 48,
                                  child: ElevatedButton(
                                    onPressed: _isLoading ? null : () => _registerAndEnter(_phoneController.text.trim()),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF00796B),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    child: _isLoading
                                        ? const CircularProgressIndicator(color: Colors.white)
                                        : const Text('Continue with Phone', style: TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold)),
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              children: [
                                TextField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: InputDecoration(
                                    labelText: 'Gmail Address (user@gmail.com)',
                                    prefixIcon: const Icon(Icons.email),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                SizedBox(
                                  width: double.infinity,
                                  height: 48,
                                  child: ElevatedButton(
                                    onPressed: _isLoading ? null : () => _registerAndEnter(_emailController.text.trim()),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF00796B),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    ),
                                    child: _isLoading
                                        ? const CircularProgressIndicator(color: Colors.white)
                                        : const Text('Continue with Gmail', style: TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final String currentUserId;
  final String currentUserName;
  final String currentUserContact;

  const HomeScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserContact,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  String _myMood = '☕ Available';
  String _searchQuery = '';

  final List<String> _moods = [
    '☕ Available',
    '💼 Busy',
    '✈️ Traveling',
    '🌙 Sleeping',
    '📚 Studying',
  ];

  void _updateMood(String newMood) async {
    setState(() => _myMood = newMood);
    await FirebaseFirestore.instance.collection('users').doc(widget.currentUserId).update({
      'mood': newMood,
    });
  }

  void _logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> pages = [
      Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF00695C), Color(0xFF00897B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(24),
                bottomRight: Radius.circular(24),
              ),
            ),
            child: Column(
              children: [
                TextField(
                  onChanged: (val) => setState(() => _searchQuery = val.toLowerCase()),
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Search friends...',
                    hintStyle: const TextStyle(color: Colors.white70),
                    prefixIcon: const Icon(Icons.search, color: Colors.white70),
                    filled: true,
                    fillColor: Colors.white.withOpacity(0.18),
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: _moods.length,
                    itemBuilder: (context, idx) {
                      final mood = _moods[idx];
                      final isSelected = _myMood == mood;
                      return Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(
                            mood,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isSelected ? const Color(0xFF00695C) : Colors.white,
                            ),
                          ),
                          selected: isSelected,
                          backgroundColor: Colors.white.withOpacity(0.15),
                          selectedColor: Colors.white,
                          side: BorderSide.none,
                          onSelected: (_) => _updateMood(mood),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('users').snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final users = snapshot.data!.docs.where((doc) {
                  if (doc.id == widget.currentUserId) return false;
                  final data = doc.data() as Map<String, dynamic>;
                  final name = (data['name'] ?? '').toString().toLowerCase();
                  return name.contains(_searchQuery);
                }).toList();

                if (users.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24.0),
                      child: Text(
                        'No friends found!\nShare VEXA with your friends to chat in real-time.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 15, color: Colors.grey),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8),
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final data = users[index].data() as Map<String, dynamic>;
                    final friendId = users[index].id;
                    final friendName = data['name'] ?? 'VEXA User';
                    final friendMood = data['mood'] ?? '☕ Available';
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                      elevation: 1.5,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        leading: Container(
                          padding: const EdgeInsets.all(2.5),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [Color(0xFF00BFA5), Color(0xFF00695C)]),
                          ),
                          child: CircleAvatar(
                            radius: 24,
                            backgroundColor: const Color(0xFFE0F2F1),
                            child: Text(
                              friendName[0].toUpperCase(),
                              style: const TextStyle(color: Color(0xFF00695C), fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                          ),
                        ),
                        title: Row(
                          children: [
                            Flexible(
                              child: Text(friendName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16), overflow: TextOverflow.ellipsis),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE0F2F1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(friendMood, style: const TextStyle(fontSize: 11, color: Color(0xFF00695C), fontWeight: FontWeight.w600)),
                            ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(data['contact'] ?? '', style: const TextStyle(color: Colors.grey)),
                        ),
                        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Color(0xFF00897B)),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => ChatScreen(
                                currentUserId: widget.currentUserId,
                                currentUserName: widget.currentUserName,
                                friendId: friendId,
                                friendName: friendName,
                                friendMood: friendMood,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      const Center(child: Text('Updates & Stories coming soon', style: TextStyle(fontSize: 16, color: Colors.grey))),
      const Center(child: Text('Communities coming soon', style: TextStyle(fontSize: 16, color: Colors.grey))),
      const Center(child: Text('Recent Audio & Video Calls', style: TextStyle(fontSize: 16, color: Colors.grey))),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F6),
      appBar: AppBar(
        backgroundColor: const Color(0xFF00695C),
        elevation: 0,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset('assets/logo.png', height: 32),
            ),
            const SizedBox(width: 10),
            const Text(
              'VEXA',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 23, letterSpacing: 1),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            onSelected: (val) {
              if (val == 'logout') _logout();
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'profile', child: Text('👤 ${widget.currentUserName}')),
              PopupMenuItem(value: 'contact', child: Text('📱 ${widget.currentUserContact}')),
              const PopupMenuItem(value: 'logout', child: Text('🚪 Logout', style: TextStyle(color: Colors.red))),
            ],
          ),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        elevation: 8,
        indicatorColor: const Color(0xFFB2DFDB),
        selectedIndex: _selectedIndex,
        onDestinationSelected: (int index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble, color: Color(0xFF00695C)),
            label: 'Chats',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome, color: Color(0xFF00695C)),
            label: 'Updates',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups, color: Color(0xFF00695C)),
            label: 'Communities',
          ),
          NavigationDestination(
            icon: Icon(Icons.call_outlined),
            selectedIcon: Icon(Icons.call, color: Color(0xFF00695C)),
            label: 'Calls',
          ),
        ],
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  final String currentUserId;
  final String currentUserName;
  final String friendId;
  final String friendName;
  final String friendMood;

  const ChatScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.friendId,
    required this.friendName,
    required this.friendMood,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isRecording = false;
  bool _noiseCancellation = true;
  String? _playingId;

  String get _chatRoomId {
    List<String> ids = [widget.currentUserId, widget.friendId];
    ids.sort();
    return ids.join('_');
  }

  void _sendTextMessage() async {
    String text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();

    await FirebaseFirestore.instance
        .collection('chats')
        .doc(_chatRoomId)
        .collection('messages')
        .add({
      'type': 'text',
      'senderId': widget.currentUserId,
      'senderName': widget.currentUserName,
      'text': text,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _sendImage() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 35, maxWidth: 600);
    if (image == null) return;

    final bytes = await File(image.path).readAsBytes();
    final base64Image = base64Encode(bytes);

    await FirebaseFirestore.instance
        .collection('chats')
        .doc(_chatRoomId)
        .collection('messages')
        .add({
      'type': 'image',
      'senderId': widget.currentUserId,
      'senderName': widget.currentUserName,
      'imageData': base64Image,
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      final path = await _audioRecorder.stop();
      setState(() => _isRecording = false);
      if (path != null) {
        final bytes = await File(path).readAsBytes();
        final base64Audio = base64Encode(bytes);
        await FirebaseFirestore.instance
            .collection('chats')
            .doc(_chatRoomId)
            .collection('messages')
            .add({
          'type': 'voice',
          'senderId': widget.currentUserId,
          'senderName': widget.currentUserName,
          'audioData': base64Audio,
          'noiseClean': _noiseCancellation,
          'timestamp': FieldValue.serverTimestamp(),
        });
      }
    } else {
      if (await _audioRecorder.hasPermission()) {
        final dir = await getTemporaryDirectory();
        final filePath = '${dir.path}/vexa_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _audioRecorder.start(
          RecordConfig(
            encoder: AudioEncoder.aacLc,
            bitRate: 32000,
            noiseSuppress: _noiseCancellation,
          ),
          path: filePath,
        );
        setState(() => _isRecording = true);
      }
    }
  }

  Future<void> _playVoice(String docId, String base64Audio) async {
    if (_playingId == docId) {
      await _audioPlayer.stop();
      setState(() => _playingId = null);
      return;
    }
    final bytes = base64Decode(base64Audio);
    final dir = await getTemporaryDirectory();
    final tempFile = File('${dir.path}/play_$docId.m4a');
    await tempFile.writeAsBytes(bytes);
    setState(() => _playingId = docId);
    await _audioPlayer.play(DeviceFileSource(tempFile.path));
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingId = null);
    });
  }

  Future<void> _startCall(bool isVideo) async {
    final roomUrl = Uri.parse('https://jit.si');
    await FirebaseFirestore.instance
        .collection('chats')
        .doc(_chatRoomId)
        .collection('messages')
        .add({
      'type': 'call',
      'senderId': widget.currentUserId,
      'senderName': widget.currentUserName,
      'text': isVideo ? '📹 Started a Video Call — Tap to join' : '📞 Started an Audio Call — Tap to join',
      'callUrl': roomUrl.toString(),
      'timestamp': FieldValue.serverTimestamp(),
    });
    await launchUrl(roomUrl, mode: LaunchMode.externalApplication);
  }

  @override
  void dispose() {
    _audioRecorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      appBar: AppBar(
        backgroundColor: const Color(0xFF00695C),
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.friendName, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
            Text(widget.friendMood, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.videocam_rounded, color: Colors.white),
            onPressed: () => _startCall(true),
          ),
          IconButton(
            icon: const Icon(Icons.call_rounded, color: Colors.white),
            onPressed: () => _startCall(false),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('chats')
                  .doc(_chatRoomId)
                  .collection('messages')
                  .orderBy('timestamp', descending: false)
                  .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snapshot.data!.docs;
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final msg = doc.data() as Map<String, dynamic>;
                    final isMe = msg['senderId'] == widget.currentUserId;
                    final type = msg['type'] ?? 'text';

                    Widget content;
                    if (type == 'image' && msg['imageData'] != null) {
                      content = ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(base64Decode(msg['imageData']), width: 210, fit: BoxFit.cover),
                      );
                    } else if (type == 'voice' && msg['audioData'] != null) {
                      final isPlaying = _playingId == doc.id;
                      content = InkWell(
                        onTap: () => _playVoice(doc.id, msg['audioData']),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(isPlaying ? Icons.stop_circle : Icons.play_circle_fill, color: const Color(0xFF00695C), size: 32),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Voice Message', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                if (msg['noiseClean'] == true)
                                  const Text('🔇 Noise Cancelled', style: TextStyle(fontSize: 10, color: Color(0xFF00695C))),
                              ],
                            ),
                          ],
                        ),
                      );
                    } else if (type == 'call' && msg['callUrl'] != null) {
                      content = InkWell(
                        onTap: () => launchUrl(Uri.parse(msg['callUrl']), mode: LaunchMode.externalApplication),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00695C).withOpacity(0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            msg['text'] ?? '📞 Call',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF004D40)),
                          ),
                        ),
                      );
                    } else {
                      content = Text(msg['text'] ?? '', style: const TextStyle(fontSize: 16));
                    }

                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: isMe ? const Color(0xFFDCF8C6) : Colors.white,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(16),
                            topRight: const Radius.circular(16),
                            bottomLeft: Radius.circular(isMe ? 16 : 0),
                            bottomRight: Radius.circular(isMe ? 0 : 16),
                          ),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 3)],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            content,
                            const SizedBox(height: 3),
                            if (isMe)
                              const Icon(Icons.done_all, size: 15, color: Color(0xFF00897B)),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            color: Colors.white,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.photo_library_rounded, color: Color(0xFF00796B)),
                  onPressed: _sendImage,
                ),
                InkWell(
                  onTap: () => setState(() => _noiseCancellation = !_noiseCancellation),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    decoration: BoxDecoration(
                      color: _noiseCancellation ? const Color(0xFFE0F2F1) : Colors.grey.shade200,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _noiseCancellation ? '🔇' : '🔊',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration: InputDecoration(
                      hintText: _isRecording ? 'Recording voice...' : 'Message...',
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(25),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                    onSubmitted: (_) => _sendTextMessage(),
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: _toggleRecording,
                  child: CircleAvatar(
                    backgroundColor: _isRecording ? Colors.red : const Color(0xFFE0F2F1),
                    child: Icon(_isRecording ? Icons.stop : Icons.mic, color: _isRecording ? Colors.white : const Color(0xFF00695C)),
                  ),
                ),
                const SizedBox(width: 6),
                CircleAvatar(
                  backgroundColor: const Color(0xFF00796B),
                  child: IconButton(
                    icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                    onPressed: _sendTextMessage,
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
