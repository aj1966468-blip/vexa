import 'dart:async';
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

final ValueNotifier<bool> darkModeNotifier = ValueNotifier<bool>(false);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VexaBootApp());
}

class VexaBootApp extends StatelessWidget {
  const VexaBootApp({super.key});

  Future<Map<String, dynamic>> _initApp() async {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('Firebase init error: $e');
    }
    final prefs = await SharedPreferences.getInstance();
    darkModeNotifier.value = prefs.getBool('darkMode') ?? false;
    return {
      'userId': prefs.getString('userId'),
      'userName': prefs.getString('userName'),
      'userContact': prefs.getString('userContact'),
    };
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _initApp(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: Colors.white,
              body: Center(
                child: CircularProgressIndicator(color: Color(0xFF00897B)),
              ),
            ),
          );
        }
        final data = snapshot.data ?? {};
        return ValueListenableBuilder<bool>(
          valueListenable: darkModeNotifier,
          builder: (context, isDark, _) {
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              title: 'VEXA',
              themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
              theme: ThemeData(
                useMaterial3: true,
                brightness: Brightness.light,
                scaffoldBackgroundColor: Colors.white,
                colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00897B)),
              ),
              darkTheme: ThemeData(
                useMaterial3: true,
                brightness: Brightness.dark,
                colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00897B), brightness: Brightness.dark),
              ),
              home: (data['userId'] != null && data['userName'] != null && data['userContact'] != null)
                  ? HomeScreen(
                      currentUserId: data['userId'],
                      currentUserName: data['userName'],
                      currentUserContact: data['userContact'],
                    )
                  : const LoginScreen(),
            );
          },
        );
      },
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
        'bio': 'Hey there! I am using VEXA.',
        'mood': '☕ Available',
        'isOnline': true,
        'hideContact': false,
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Firestore error: $e');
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
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset('assets/logo.png', height: 85),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Welcome to VEXA',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF00897B)),
                ),
                const Text('Connect The World • AFG Soft', style: TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 24),
                TextField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    labelText: 'Full Name (e.g. Ahmad)',
                    prefixIcon: const Icon(Icons.person, color: Color(0xFF00897B)),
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
                      color: const Color(0xFF00897B),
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
                  height: 160,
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
                                backgroundColor: const Color(0xFF00897B),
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
                                backgroundColor: const Color(0xFF00897B),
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

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  String _selectedFilter = 'All';
  String _myMood = '☕ Available';
  String _searchQuery = '';
  List<String> _savedFriends = [];
  List<String> _favoriteFriends = [];
  List<String> _archivedFriends = [];

  final List<String> _filters = ['All', 'Favorites', 'Groups', 'Unread', 'Archived'];
  final List<String> _moods = ['☕ Available', '💼 Busy', '✈️ Traveling', '🌙 Sleeping', '📚 Studying'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setOnlineStatus(true);
    _loadSavedFriends();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _setOnlineStatus(true);
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      _setOnlineStatus(false);
    }
  }

  Future<void> _setOnlineStatus(bool online) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(widget.currentUserId).set({
        'isOnline': online,
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> _loadSavedFriends() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _savedFriends = prefs.getStringList('saved_friends_${widget.currentUserId}') ?? [];
      _favoriteFriends = prefs.getStringList('fav_friends_${widget.currentUserId}') ?? [];
      _archivedFriends = prefs.getStringList('arch_friends_${widget.currentUserId}') ?? [];
    });
  }

  Future<void> _addFriendToSaved(String friendId) async {
    if (!_savedFriends.contains(friendId)) {
      _savedFriends.add(friendId);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('saved_friends_${widget.currentUserId}', _savedFriends);
      if (mounted) setState(() {});
    }
  }

  void _updateMood(String newMood) async {
    setState(() => _myMood = newMood);
    await FirebaseFirestore.instance.collection('users').doc(widget.currentUserId).update({'mood': newMood});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _setOnlineStatus(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Widget chatsTab = NestedScrollView(
      headerSliverBuilder: (context, innerBoxIsScrolled) {
        return [
          SliverAppBar(
            floating: true,
            snap: true,
            backgroundColor: isDark ? Colors.grey.shade900 : Colors.white,
            elevation: 0,
            automaticallyImplyLeading: false,
            toolbarHeight: 155,
            flexibleSpace: FlexibleSpaceBar(
              background: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      onChanged: (val) => setState(() => _searchQuery = val.trim()),
                      decoration: InputDecoration(
                        hintText: 'Search exact number or Gmail to add...',
                        hintStyle: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                        prefixIcon: Icon(Icons.search, color: Colors.grey.shade600),
                        filled: true,
                        fillColor: isDark ? Colors.grey.shade800 : const Color(0xFFF0F2F5),
                        contentPadding: const EdgeInsets.symmetric(vertical: 0),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(25),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 34,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: _filters.length,
                        itemBuilder: (context, idx) {
                          final filter = _filters[idx];
                          final isSelected = _selectedFilter == filter;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(
                                filter,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isSelected
                                      ? const Color(0xFF00695C)
                                      : (isDark ? Colors.white70 : Colors.grey.shade700),
                                ),
                              ),
                              selected: isSelected,
                              backgroundColor: isDark ? Colors.grey.shade800 : const Color(0xFFF0F2F5),
                              selectedColor: const Color(0xFFD8FDD2),
                              side: BorderSide.none,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              onSelected: (_) => setState(() => _selectedFilter = filter),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 32,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: _moods.length,
                        itemBuilder: (context, idx) {
                          final mood = _moods[idx];
                          final isSelected = _myMood == mood;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InkWell(
                              onTap: () => _updateMood(mood),
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFF00897B)
                                      : (isDark ? Colors.grey.shade800 : const Color(0xFFE0F2F1)),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Text(
                                  mood,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isSelected ? Colors.white : const Color(0xFF00695C),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ];
      },
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('users').snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final allUsers = snapshot.data!.docs.where((doc) => doc.id != widget.currentUserId).toList();

          List<QueryDocumentSnapshot> visibleUsers = [];
          if (_searchQuery.isNotEmpty) {
            visibleUsers = allUsers.where((doc) {
              final data = doc.data() as Map<String, dynamic>;
              final contact = (data['contact'] ?? '').toString().toLowerCase();
              final cleanQuery = _searchQuery.toLowerCase();
              return contact == cleanQuery || (contact.endsWith(cleanQuery) && cleanQuery.length >= 9);
            }).toList();
          } else {
            visibleUsers = allUsers.where((doc) {
              if (!_savedFriends.contains(doc.id)) return false;
              if (_selectedFilter == 'Archived') return _archivedFriends.contains(doc.id);
              if (_archivedFriends.contains(doc.id)) return false;
              if (_selectedFilter == 'Favorites') return _favoriteFriends.contains(doc.id);
              return true;
            }).toList();
          }

          if (visibleUsers.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_person_outlined, size: 54, color: Colors.grey.shade400),
                    const SizedBox(height: 12),
                    Text(
                      _searchQuery.isNotEmpty
                          ? 'No user found with this exact number/Gmail.'
                          : 'Your chats are private!\nType your friend\'s exact Phone Number or Gmail in Search above to start chatting.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.only(top: 4),
            itemCount: visibleUsers.length,
            itemBuilder: (context, index) {
              final data = visibleUsers[index].data() as Map<String, dynamic>;
              final friendId = visibleUsers[index].id;
              final friendName = data['name'] ?? 'VEXA User';
              final friendMood = data['mood'] ?? '☕ Available';
              final isFriendOnline = data['isOnline'] ?? false;
              final photoBase64 = data['photoBase64'];
              final hideContact = data['hideContact'] ?? false;

              List<String> ids = [widget.currentUserId, friendId]..sort();
              String roomId = ids.join('_');

              return StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('chats')
                    .doc(roomId)
                    .collection('messages')
                    .orderBy('timestamp', descending: true)
                    .limit(1)
                    .snapshots(),
                builder: (context, msgSnap) {
                  String lastText = hideContact ? friendMood : (data['contact'] ?? friendMood);
                  Widget? tickWidget;

                  if (msgSnap.hasData && msgSnap.data!.docs.isNotEmpty) {
                    final lastMsg = msgSnap.data!.docs.first.data() as Map<String, dynamic>;
                    final type = lastMsg['type'] ?? 'text';
                    if (type == 'image') {
                      lastText = '📷 Photo';
                    } else if (type == 'voice') {
                      lastText = '🎤 Voice message';
                    } else {
                      lastText = lastMsg['text'] ?? '';
                    }

                    if (lastMsg['senderId'] == widget.currentUserId) {
                      final status = lastMsg['status'] ?? (isFriendOnline ? 'delivered' : 'sent');
                      if (status == 'read') {
                        tickWidget = const Icon(Icons.done_all, size: 18, color: Color(0xFF00A884));
                      } else if (status == 'delivered' || isFriendOnline) {
                        tickWidget = const Icon(Icons.done_all, size: 18, color: Colors.grey);
                      } else {
                        tickWidget = const Icon(Icons.done, size: 18, color: Colors.grey);
                      }
                    }
                  }

                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: Stack(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: const Color(0xFFE0F2F1),
                          backgroundImage: photoBase64 != null ? MemoryImage(base64Decode(photoBase64)) : null,
                          child: photoBase64 == null
                              ? Text(
                                  friendName[0].toUpperCase(),
                                  style: const TextStyle(color: Color(0xFF00695C), fontWeight: FontWeight.bold, fontSize: 19),
                                )
                              : null,
                        ),
                        if (isFriendOnline)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 13,
                              height: 13,
                              decoration: BoxDecoration(
                                color: const Color(0xFF25D366),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                      ],
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            friendName,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE0F2F1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(friendMood, style: const TextStyle(fontSize: 10, color: Color(0xFF00695C), fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        children: [
                          if (tickWidget != null) ...[
                            tickWidget,
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text(
                              lastText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    ),
                    onTap: () async {
                      await _addFriendToSaved(friendId);
                      if (!mounted) return;
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ChatScreen(
                            currentUserId: widget.currentUserId,
                            currentUserName: widget.currentUserName,
                            friendId: friendId,
                            friendName: friendName,
                            friendMood: friendMood,
                            isFriendOnline: isFriendOnline,
                            friendContact: data['contact'] ?? '',
                          ),
                        ),
                      );
                    },
                    onLongPress: () async {
                      final prefs = await SharedPreferences.getInstance();
                      setState(() {
                        if (_favoriteFriends.contains(friendId)) {
                          _favoriteFriends.remove(friendId);
                        } else {
                          _favoriteFriends.add(friendId);
                        }
                      });
                      await prefs.setStringList('fav_friends_${widget.currentUserId}', _favoriteFriends);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(_favoriteFriends.contains(friendId) ? 'Added to Favorites' : 'Removed from Favorites')),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );

    final List<Widget> pages = [
      chatsTab,
      const Center(child: Text('Updates & 24h Stories', style: TextStyle(fontSize: 16, color: Colors.grey))),
      const Center(child: Text('Communities & Groups', style: TextStyle(fontSize: 16, color: Colors.grey))),
      const Center(child: Text('Recent Calls', style: TextStyle(fontSize: 16, color: Colors.grey))),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isDark ? Colors.grey.shade900 : Colors.white,
        elevation: 0,
        title: const Text(
          'VEXA',
          style: TextStyle(color: Color(0xFF00897B), fontWeight: FontWeight.bold, fontSize: 25),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.camera_alt_outlined, color: isDark ? Colors.white : Colors.black87),
            onPressed: () async {
              final picker = ImagePicker();
              await picker.pickImage(source: ImageSource.camera);
            },
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: isDark ? Colors.white : Colors.black87),
            onSelected: (val) {
              if (val == 'settings') {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SettingsScreen(
                      currentUserId: widget.currentUserId,
                      currentUserName: widget.currentUserName,
                      currentUserContact: widget.currentUserContact,
                    ),
                  ),
                );
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'settings', child: Row(children: [Icon(Icons.settings, size: 20), SizedBox(width: 10), Text('Settings & Profile')])),
            ],
          ),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        backgroundColor: isDark ? Colors.grey.shade900 : Colors.white,
        elevation: 8,
        indicatorColor: const Color(0xFFD8FDD2),
        selectedIndex: _selectedIndex,
        onDestinationSelected: (int index) => setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_outlined),
            selectedIcon: Icon(Icons.chat, color: Color(0xFF00695C)),
            label: 'Chats',
          ),
          NavigationDestination(
            icon: Icon(Icons.track_changes_outlined),
            selectedIcon: Icon(Icons.track_changes, color: Color(0xFF00695C)),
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

class SettingsScreen extends StatefulWidget {
  final String currentUserId;
  final String currentUserName;
  final String currentUserContact;

  const SettingsScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserContact,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _nameEditController;
  final TextEditingController _bioEditController = TextEditingController(text: 'Hey there! I am using VEXA.');
  String? _photoBase64;
  bool _hideContact = false;

  @override
  void initState() {
    super.initState();
    _nameEditController = TextEditingController(text: widget.currentUserName);
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final doc = await FirebaseFirestore.instance.collection('users').doc(widget.currentUserId).get();
    if (doc.exists && mounted) {
      final data = doc.data()!;
      setState(() {
        _nameEditController.text = data['name'] ?? widget.currentUserName;
        _bioEditController.text = data['bio'] ?? 'Hey there! I am using VEXA.';
        _photoBase64 = data['photoBase64'];
        _hideContact = data['hideContact'] ?? false;
      });
    }
  }

  Future<void> _pickProfilePhoto() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 35, maxWidth: 400);
    if (image == null) return;
    final bytes = await File(image.path).readAsBytes();
    final b64 = base64Encode(bytes);
    setState(() => _photoBase64 = b64);
    await FirebaseFirestore.instance.collection('users').doc(widget.currentUserId).update({'photoBase64': b64});
  }

  Future<void> _saveSettings() async {
    final newName = _nameEditController.text.trim();
    if (newName.isNotEmpty) {
      await FirebaseFirestore.instance.collection('users').doc(widget.currentUserId).update({
        'name': newName,
        'bio': _bioEditController.text.trim(),
        'hideContact': _hideContact,
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('userName', newName);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile & Settings Saved!')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 52,
                  backgroundColor: const Color(0xFFE0F2F1),
                  backgroundImage: _photoBase64 != null ? MemoryImage(base64Decode(_photoBase64!)) : null,
                  child: _photoBase64 == null
                      ? Text(widget.currentUserName[0].toUpperCase(), style: const TextStyle(fontSize: 36, color: Color(0xFF00695C), fontWeight: FontWeight.bold))
                      : null,
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: const Color(0xFF00897B),
                    child: IconButton(
                      icon: const Icon(Icons.camera_alt, size: 18, color: Colors.white),
                      onPressed: _pickProfilePhoto,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _nameEditController,
            decoration: InputDecoration(
              labelText: 'Your Name',
              prefixIcon: const Icon(Icons.person),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _bioEditController,
            decoration: InputDecoration(
              labelText: 'About / Bio',
              prefixIcon: const Icon(Icons.info_outline),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            title: const Text('Hide My Number/Gmail from Others'),
            subtitle: const Text('Only people with your exact contact can find you'),
            value: _hideContact,
            activeColor: const Color(0xFF00897B),
            onChanged: (val) => setState(() => _hideContact = val),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: darkModeNotifier,
            builder: (context, isDark, _) {
              return SwitchListTile(
                title: const Text('Dark Mode (شپې حالت)'),
                value: isDark,
                activeColor: const Color(0xFF00897B),
                onChanged: (val) async {
                  darkModeNotifier.value = val;
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.setBool('darkMode', val);
                },
              );
            },
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: ElevatedButton(
              onPressed: _saveSettings,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00897B),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: const Text('Save Changes', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.clear();
              if (!mounted) return;
              Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
            },
            icon: const Icon(Icons.logout, color: Colors.red),
            label: const Text('Logout', style: TextStyle(color: Colors.red)),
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
  final bool isFriendOnline;
  final String friendContact;

  const ChatScreen({
    super.key,
    required this.currentUserId,
    required this.currentUserName,
    required this.friendId,
    required this.friendName,
    required this.friendMood,
    required this.isFriendOnline,
    required this.friendContact,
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
    List<String> ids = [widget.currentUserId, widget.friendId]..sort();
    return ids.join('_');
  }

  void _markMessagesAsRead(List<QueryDocumentSnapshot> docs) {
    for (var doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      if (data['senderId'] != widget.currentUserId && data['status'] != 'read') {
        doc.reference.update({'status': 'read'});
      }
    }
  }

  void _sendTextMessage() async {
    String text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();

    await FirebaseFirestore.instance.collection('chats').doc(_chatRoomId).collection('messages').add({
      'type': 'text',
      'senderId': widget.currentUserId,
      'senderName': widget.currentUserName,
      'text': text,
      'status': widget.isFriendOnline ? 'delivered' : 'sent',
      'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _sendImage() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 35, maxWidth: 600);
    if (image == null) return;

    final bytes = await File(image.path).readAsBytes();
    final base64Image = base64Encode(bytes);

    await FirebaseFirestore.instance.collection('chats').doc(_chatRoomId).collection('messages').add({
      'type': 'image',
      'senderId': widget.currentUserId,
      'senderName': widget.currentUserName,
      'imageData': base64Image,
      'status': widget.isFriendOnline ? 'delivered' : 'sent',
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
        await FirebaseFirestore.instance.collection('chats').doc(_chatRoomId).collection('messages').add({
          'type': 'voice',
          'senderId': widget.currentUserId,
          'senderName': widget.currentUserName,
          'audioData': base64Audio,
          'noiseClean': _noiseCancellation,
          'status': widget.isFriendOnline ? 'delivered' : 'sent',
          'timestamp': FieldValue.serverTimestamp(),
        });
      }
    } else {
      if (await _audioRecorder.hasPermission()) {
        final dir = await getTemporaryDirectory();
        final filePath = '${dir.path}/vexa_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _audioRecorder.start(
          RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 32000, noiseSuppress: _noiseCancellation),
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

  Future<void> _makePhoneCall() async {
    final cleanPhone = widget.friendContact.replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleanPhone.isNotEmpty) {
      await launchUrl(Uri.parse('tel:$cleanPhone'));
    }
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
            Text(
              widget.isFriendOnline ? 'Online • ${widget.friendMood}' : widget.friendMood,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.call_rounded, color: Colors.white),
            onPressed: _makePhoneCall,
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
                _markMessagesAsRead(docs);

                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final msg = doc.data() as Map<String, dynamic>;
                    final isMe = msg['senderId'] == widget.currentUserId;
                    final type = msg['type'] ?? 'text';
                    final status = msg['status'] ?? (widget.isFriendOnline ? 'delivered' : 'sent');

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
                            Icon(isPlaying ? Icons.stop_circle : Icons.play_circle_fill, color: const Color(0xFF00695C), size: 34),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(isPlaying ? 'Playing... ılılıllıılı' : 'ılılıllıılılıllı', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF00695C))),
                                if (msg['noiseClean'] == true)
                                  const Text('🔇 Noise Cancelled', style: TextStyle(fontSize: 10, color: Colors.grey)),
                              ],
                            ),
                          ],
                        ),
                      );
                    } else {
                      content = Text(msg['text'] ?? '', style: const TextStyle(fontSize: 16, color: Colors.black87));
                    }

                    Icon tickIcon;
                    if (status == 'read') {
                      tickIcon = const Icon(Icons.done_all, size: 16, color: Color(0xFF00A884));
                    } else if (status == 'delivered' || widget.isFriendOnline) {
                      tickIcon = const Icon(Icons.done_all, size: 16, color: Colors.grey);
                    } else {
                      tickIcon = const Icon(Icons.done, size: 16, color: Colors.grey);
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
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            content,
                            if (isMe) ...[
                              const SizedBox(height: 3),
                              tickIcon,
                            ],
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
                    child: Text(_noiseCancellation ? '🔇' : '🔊', style: const TextStyle(fontSize: 16)),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    style: const TextStyle(color: Colors.black87),
                    decoration: InputDecoration(
                      hintText: _isRecording ? 'Recording voice...' : 'Message...',
                      hintStyle: const TextStyle(color: Colors.grey),
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: BorderSide.none),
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
