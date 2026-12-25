import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';

final ValueNotifier<bool> darkModeNotifier = ValueNotifier<bool>(false);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VexaBootApp());
}

class VexaBootApp extends StatelessWidget {
  const VexaBootApp({super.key});

  Future<Map<String, dynamic>> _initApp() async {
    try { await Firebase.initializeApp(); } catch (_) {}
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
          return const MaterialApp(debugShowCheckedModeBanner: false, home: Scaffold(body: Center(child: CircularProgressIndicator())));
        }
        final data = snapshot.data ?? {};
        return ValueListenableBuilder<bool>(
          valueListenable: darkModeNotifier,
          builder: (context, isDark, _) {
            return MaterialApp(
              debugShowCheckedModeBanner: false,
              title: 'VEXA',
              themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
              theme: ThemeData(useMaterial3: true, scaffoldBackgroundColor: Colors.white, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00897B))),
              darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00897B), brightness: Brightness.dark)),
              home: (data['userId'] != null && data['userName'] != null)
                  ? HomeScreen(currentUserId: data['userId'], currentUserName: data['userName'], currentUserContact: data['userContact'] ?? '')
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

class _LoginScreenState extends State<LoginScreen> {
  final _nameCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  bool _loading = false;

  Future<void> _enter() async {
    final name = _nameCtrl.text.trim();
    final contact = _contactCtrl.text.trim();
    if (name.isEmpty || contact.isEmpty) return;
    setState(() => _loading = true);
    final userId = contact.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    await FirebaseFirestore.instance.collection('users').doc(userId).set({
      'id': userId, 'name': name, 'contact': contact, 'bio': 'Available', 'isOnline': true, 'hideContact': false,
    }, SetOptions(merge: true));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('userId', userId);
    await prefs.setString('userName', name);
    await prefs.setString('userContact', contact);
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => HomeScreen(currentUserId: userId, currentUserName: name, currentUserContact: contact)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset('assets/logo.png', height: 80),
              const SizedBox(height: 12),
              const Text('VEXA', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF00897B))),
              const SizedBox(height: 20),
              TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Full Name (e.g. Ali)', border: OutlineInputBorder())),
              const SizedBox(height: 12),
              TextField(controller: _contactCtrl, decoration: const InputDecoration(labelText: 'Phone or Gmail', border: OutlineInputBorder())),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity, height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00897B)),
                  onPressed: _loading ? null : _enter,
                  child: const Text('Continue', style: TextStyle(color: Colors.white, fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final String currentUserId, currentUserName, currentUserContact;
  const HomeScreen({super.key, required this.currentUserId, required this.currentUserName, required this.currentUserContact});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tab = 0;
  String _filter = 'All', _search = '';
  bool _showArchived = false;
  List<String> _saved = [], _favs = [], _arch = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setOnline(true);
    _loadLists();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _setOnline(state == AppLifecycleState.resumed);

  Future<void> _setOnline(bool val) async {
    try { await FirebaseFirestore.instance.collection('users').doc(widget.currentUserId).update({'isOnline': val}); } catch (_) {}
  }

  Future<void> _loadLists() async {
    final p = await SharedPreferences.getInstance();
    setState(() {
      _saved = p.getStringList('saved_${widget.currentUserId}') ?? [];
      _favs = p.getStringList('fav_${widget.currentUserId}') ?? [];
      _arch = p.getStringList('arch_${widget.currentUserId}') ?? [];
    });
  }

  Future<void> _saveFriend(String id) async {
    if (!_saved.contains(id)) {
      _saved.add(id);
      final p = await SharedPreferences.getInstance();
      await p.setStringList('saved_${widget.currentUserId}', _saved);
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _setOnline(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chatsPage = NestedScrollView(
      headerSliverBuilder: (_, __) => [
        SliverAppBar(
          floating: true, snap: true, backgroundColor: isDark ? Colors.grey.shade900 : Colors.white, automaticallyImplyLeading: false, toolbarHeight: 115,
          flexibleSpace: FlexibleSpaceBar(
            background: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Column(
                children: [
                  TextField(
                    onChanged: (v) => setState(() => _search = v.trim()),
                    decoration: InputDecoration(
                      hintText: 'Search Name or Number...', prefixIcon: const Icon(Icons.search), filled: true,
                      fillColor: isDark ? Colors.grey.shade800 : const Color(0xFFF0F2F5), contentPadding: EdgeInsets.zero,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 34,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: ['All', 'Favorites', 'Groups', 'Unread'].map((f) {
                        final sel = _filter == f && !_showArchived;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(f), selected: sel, selectedColor: const Color(0xFFD8FDD2), side: BorderSide.none,
                            onSelected: (_) => setState(() { _showArchived = false; _filter = f; }),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      body: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.archive_outlined, color: Color(0xFF00897B)),
            title: Text(_showArchived ? 'Back to Chats' : 'Archived (${_arch.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
            onTap: () => setState(() => _showArchived = !_showArchived),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('users').snapshots(),
              builder: (context, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final others = snap.data!.docs.where((d) => d.id != widget.currentUserId).toList();
                final list = _search.isNotEmpty
                    ? others.where((d) {
                        final m = d.data() as Map<String, dynamic>;
                        return (m['name'] ?? '').toString().toLowerCase().contains(_search.toLowerCase()) || (m['contact'] ?? '').toString().toLowerCase().contains(_search.toLowerCase());
                      }).toList()
                    : others.where((d) {
                        if (!_saved.contains(d.id)) return false;
                        if (_showArchived) return _arch.contains(d.id);
                        if (_arch.contains(d.id)) return false;
                        if (_filter == 'Favorites') return _favs.contains(d.id);
                        return true;
                      }).toList();

                if (list.isEmpty) return const Center(child: Text('Search Name/Number or tap + to start chatting'));

                return ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (_, i) {
                    final m = list[i].data() as Map<String, dynamic>;
                    final fid = list[i].id, fname = m['name'] ?? 'User', online = m['isOnline'] ?? false, photo = m['photoBase64'];
                    final room = ([widget.currentUserId, fid]..sort()).join('_');

                    return StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance.collection('chats').doc(room).collection('messages').orderBy('timestamp', descending: true).limit(1).snapshots(),
                      builder: (_, mSnap) {
                        String sub = m['bio'] ?? '';
                        Icon? tick;
                        if (mSnap.hasData && mSnap.data!.docs.isNotEmpty) {
                          final lm = mSnap.data!.docs.first.data() as Map<String, dynamic>;
                          final hiddenFor = List<String>.from(lm['hiddenFor'] ?? []);
                          if (!hiddenFor.contains(widget.currentUserId)) {
                            sub = lm['text'] ?? 'Photo';
                            if (lm['senderId'] == widget.currentUserId) {
                              final st = lm['status'] ?? (online ? 'delivered' : 'sent');
                              tick = Icon(st == 'sent' ? Icons.done : Icons.done_all, size: 17, color: st == 'read' ? const Color(0xFF00A884) : Colors.grey);
                            }
                          }
                        }
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFFE0F2F1),
                            backgroundImage: photo != null ? MemoryImage(base64Decode(photo)) : null,
                            child: photo == null ? Text(fname[0].toUpperCase(), style: const TextStyle(color: Color(0xFF00695C), fontWeight: FontWeight.bold)) : null,
                          ),
                          title: Text(fname, style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Row(children: [if (tick != null) tick, const SizedBox(width: 4), Expanded(child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis))]),
                          onTap: () async {
                            await _saveFriend(fid);
                            if (!mounted) return;
                            Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(currentUserId: widget.currentUserId, currentUserName: widget.currentUserName, friendId: fid, friendName: fname, isOnline: online)));
                          },
                          onLongPress: () async {
                            final p = await SharedPreferences.getInstance();
                            setState(() => _arch.contains(fid) ? _arch.remove(fid) : _arch.add(fid));
                            await p.setStringList('arch_${widget.currentUserId}', _arch);
                          },
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );

    final pages = [
      chatsPage,
      UpdatesStoriesPage(userId: widget.currentUserId, userName: widget.currentUserName),
      const Center(child: Text('Communities & Groups')),
      const Center(child: Text('Calls')),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isDark ? Colors.grey.shade900 : Colors.white,
        title: Text(_tab == 1 ? 'Updates' : 'VEXA', style: TextStyle(color: _tab == 1 ? (isDark ? Colors.white : Colors.black87) : const Color(0xFF00897B), fontWeight: FontWeight.bold, fontSize: 24)),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'settings') Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsScreen(userId: widget.currentUserId, userName: widget.currentUserName)));
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'group', child: Text('New group')),
              PopupMenuItem(value: 'broadcast', child: Text('Broadcast lists')),
              PopupMenuItem(value: 'starred', child: Text('Starred')),
              PopupMenuItem(value: 'settings', child: Text('Settings')),
            ],
          ),
        ],
      ),
      body: pages[_tab],
      floatingActionButton: _tab == 0
          ? FloatingActionButton(
              backgroundColor: const Color(0xFF00A884),
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  builder: (ctx) => StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance.collection('users').snapshots(),
                    builder: (_, s) {
                      if (!s.hasData) return const Center(child: CircularProgressIndicator());
                      final us = s.data!.docs.where((d) => d.id != widget.currentUserId).toList();
                      return ListView(
                        padding: const EdgeInsets.all(16),
                        children: us.map((d) {
                          final m = d.data() as Map<String, dynamic>;
                          return ListTile(
                            title: Text(m['name'] ?? 'User'),
                            onTap: () async {
                              await _saveFriend(d.id);
                              if (ctx.mounted) Navigator.pop(ctx);
                              if (!mounted) return;
                              Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(currentUserId: widget.currentUserId, currentUserName: widget.currentUserName, friendId: d.id, friendName: m['name'] ?? 'User', isOnline: m['isOnline'] ?? false)));
                            },
                          );
                        }).toList(),
                      );
                    },
                  ),
                );
              },
              child: const Icon(Icons.add_comment, color: Colors.white),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.chat), label: 'Chats'),
          NavigationDestination(icon: Icon(Icons.track_changes), label: 'Updates'),
          NavigationDestination(icon: Icon(Icons.groups), label: 'Communities'),
          NavigationDestination(icon: Icon(Icons.call), label: 'Calls'),
        ],
      ),
    );
  }
}

class ChannelDetailScreen extends StatefulWidget {
  final String channelId, channelName, ownerId, ownerName, currentUserId;
  const ChannelDetailScreen({
    super.key,
    required this.channelId,
    required this.channelName,
    required this.ownerId,
    required this.ownerName,
    required this.currentUserId,
  });
  @override
  State<ChannelDetailScreen> createState() => _ChannelDetailScreenState();
}

class _ChannelDetailScreenState extends State<ChannelDetailScreen> {
  final _postCtrl = TextEditingController();
  bool _following = false;

  bool get _isOwner => widget.ownerId == widget.currentUserId || widget.ownerId.isEmpty;

  @override
  void initState() {
    super.initState();
    _loadFollow();
  }

  Future<void> _loadFollow() async {
    final p = await SharedPreferences.getInstance();
    setState(() => _following = p.getBool('follow_${widget.currentUserId}_${widget.channelId}') ?? false);
  }

  Future<void> _toggleFollow() async {
    final p = await SharedPreferences.getInstance();
    setState(() => _following = !_following);
    await p.setBool('follow_${widget.currentUserId}_${widget.channelId}', _following);
  }

  Future<void> _sendPost({String? b64Image}) async {
    final txt = _postCtrl.text.trim();
    if (txt.isEmpty && b64Image == null) return;
    _postCtrl.clear();
    await FirebaseFirestore.instance.collection('channels').doc(widget.channelId).collection('posts').add({
      'text': txt,
      'imageData': b64Image,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _pickPostPhoto() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 40, maxWidth: 700);
    if (img == null) return;
    final b64 = base64Encode(await File(img.path).readAsBytes());
    await _sendPost(b64Image: b64);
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
            Text(widget.channelName, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            Text('Public Channel • ${widget.ownerName}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
        actions: [
          if (!_isOwner)
            TextButton(
              onPressed: _toggleFollow,
              child: Text(_following ? 'Following ✓' : 'Follow', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          if (_isOwner)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.white),
              onPressed: () async {
                await FirebaseFirestore.instance.collection('channels').doc(widget.channelId).delete();
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('channels').doc(widget.channelId).collection('posts').orderBy('createdAt', descending: false).snapshots(),
              builder: (_, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final posts = snap.data!.docs;
                if (posts.isEmpty) {
                  return Center(
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.all(24),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                      child: Text(
                        _isOwner ? 'Welcome to your channel! Write an update below to share with followers.' : 'No updates posted in this channel yet.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.black87),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: posts.length,
                  itemBuilder: (_, i) {
                    final d = posts[i];
                    final p = d.data() as Map<String, dynamic>;
                    return GestureDetector(
                      onLongPress: _isOwner
                          ? () => showDialog(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Delete channel post?'),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                                    TextButton(
                                      onPressed: () async {
                                        Navigator.pop(ctx);
                                        await d.reference.delete();
                                      },
                                      child: const Text('Delete', style: TextStyle(color: Colors.red)),
                                    ),
                                  ],
                                ),
                              )
                          : null,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.channelName, style: const TextStyle(color: Color(0xFF00897B), fontWeight: FontWeight.bold, fontSize: 13)),
                            const SizedBox(height: 6),
                            if (p['imageData'] != null) ...[
                              ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(base64Decode(p['imageData']), fit: BoxFit.cover)),
                              const SizedBox(height: 6),
                            ],
                            if ((p['text'] ?? '').toString().isNotEmpty)
                              Text(p['text'], style: const TextStyle(fontSize: 16, color: Colors.black87)),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (_isOwner)
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  IconButton(icon: const Icon(Icons.photo, color: Color(0xFF00796B)), onPressed: _pickPostPhoto),
                  Expanded(child: TextField(controller: _postCtrl, decoration: const InputDecoration(hintText: 'Post an update to channel...', border: InputBorder.none))),
                  IconButton(icon: const Icon(Icons.send, color: Color(0xFF00796B)), onPressed: () => _sendPost()),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class ContactSelectPage extends StatefulWidget {
  final String currentUserId, title;
  final List<String> initialSelected;
  const ContactSelectPage({super.key, required this.currentUserId, required this.title, required this.initialSelected});
  @override
  State<ContactSelectPage> createState() => _ContactSelectPageState();
}

class _ContactSelectPageState extends State<ContactSelectPage> {
  late Set<String> _picked;

  @override
  void initState() {
    super.initState();
    _picked = Set<String>.from(widget.initialSelected);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF00695C),
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title, style: const TextStyle(color: Colors.white, fontSize: 17)),
            Text('${_picked.length} selected', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('users').snapshots(),
        builder: (_, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final users = snap.data!.docs.where((d) => d.id != widget.currentUserId).toList();
          if (users.isEmpty) return const Center(child: Text('No contacts found'));
          return ListView.builder(
            itemCount: users.length,
            itemBuilder: (_, i) {
              final d = users[i];
              final m = d.data() as Map<String, dynamic>;
              final name = m['name'] ?? 'User';
              final contact = (m['hideContact'] == true) ? (m['bio'] ?? '') : (m['contact'] ?? '');
              final isSel = _picked.contains(d.id);
              return CheckboxListTile(
                value: isSel,
                activeColor: const Color(0xFF00A884),
                secondary: CircleAvatar(
                  backgroundColor: const Color(0xFFE0F2F1),
                  child: Text(name[0].toUpperCase(), style: const TextStyle(color: Color(0xFF00695C), fontWeight: FontWeight.bold)),
                ),
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(contact),
                onChanged: (v) {
                  setState(() {
                    if (v == true) {
                      _picked.add(d.id);
                    } else {
                      _picked.remove(d.id);
                    }
                  });
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF25D366),
        onPressed: () => Navigator.pop(context, _picked.toList()),
        child: const Icon(Icons.check, color: Colors.white),
      ),
    );
  }
}

class StoryEditorScreen extends StatefulWidget {
  final String userId, userName, base64Image;
  const StoryEditorScreen({super.key, required this.userId, required this.userName, required this.base64Image});
  @override
  State<StoryEditorScreen> createState() => _StoryEditorScreenState();
}

class _StoryEditorScreenState extends State<StoryEditorScreen> {
  final _captionCtrl = TextEditingController();
  String _audience = 'My contacts';
  List<String> _excludedIds = [];
  List<String> _includedIds = [];
  String _overlayText = '';
  bool _sending = false;

  void _addOverlayText() {
    final tCtrl = TextEditingController(text: _overlayText);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Text on Photo (Aa)'),
        content: TextField(controller: tCtrl, autofocus: true, decoration: const InputDecoration(hintText: 'Write text on photo...')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              setState(() => _overlayText = tCtrl.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  void _pickAudience() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)))),
                const SizedBox(height: 14),
                const Text('Choose audience', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87)),
                const SizedBox(height: 10),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.person_outline, color: Colors.black87)),
                  title: const Text('My contacts', style: TextStyle(fontWeight: FontWeight.w600)),
                  trailing: Radio<String>(
                    value: 'My contacts',
                    groupValue: _audience,
                    activeColor: const Color(0xFF00A884),
                    onChanged: (v) {
                      setState(() => _audience = v!);
                      setModal(() {});
                    },
                  ),
                  onTap: () {
                    setState(() => _audience = 'My contacts');
                    setModal(() {});
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.person_remove_outlined, color: Colors.black87)),
                  title: const Text('My contacts except...', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${_excludedIds.length} excluded • Edit >', style: const TextStyle(color: Color(0xFF00897B), fontWeight: FontWeight.w600)),
                  trailing: Radio<String>(
                    value: 'My contacts except...',
                    groupValue: _audience,
                    activeColor: const Color(0xFF00A884),
                    onChanged: (v) async {
                      setState(() => _audience = v!);
                      setModal(() {});
                      final res = await Navigator.push<List<String>>(
                        context,
                        MaterialPageRoute(builder: (_) => ContactSelectPage(currentUserId: widget.userId, title: 'Hide status from...', initialSelected: _excludedIds)),
                      );
                      if (res != null) {
                        setState(() => _excludedIds = res);
                        setModal(() {});
                      }
                    },
                  ),
                  onTap: () async {
                    setState(() => _audience = 'My contacts except...');
                    setModal(() {});
                    final res = await Navigator.push<List<String>>(
                      context,
                      MaterialPageRoute(builder: (_) => ContactSelectPage(currentUserId: widget.userId, title: 'Hide status from...', initialSelected: _excludedIds)),
                    );
                    if (res != null) {
                      setState(() => _excludedIds = res);
                      setModal(() {});
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.how_to_reg_outlined, color: Colors.black87)),
                  title: const Text('Only share with...', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${_includedIds.length} included • Edit >', style: const TextStyle(color: Color(0xFF00897B), fontWeight: FontWeight.w600)),
                  trailing: Radio<String>(
                    value: 'Only share with...',
                    groupValue: _audience,
                    activeColor: const Color(0xFF00A884),
                    onChanged: (v) async {
                      setState(() => _audience = v!);
                      setModal(() {});
                      final res = await Navigator.push<List<String>>(
                        context,
                        MaterialPageRoute(builder: (_) => ContactSelectPage(currentUserId: widget.userId, title: 'Share status with...', initialSelected: _includedIds)),
                      );
                      if (res != null) {
                        setState(() => _includedIds = res);
                        setModal(() {});
                      }
                    },
                  ),
                  onTap: () async {
                    setState(() => _audience = 'Only share with...');
                    setModal(() {});
                    final res = await Navigator.push<List<String>>(
                      context,
                      MaterialPageRoute(builder: (_) => ContactSelectPage(currentUserId: widget.userId, title: 'Share status with...', initialSelected: _includedIds)),
                    );
                    if (res != null) {
                      setState(() => _includedIds = res);
                      setModal(() {});
                    }
                  },
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF25D366), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25))),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _shareStory();
                    },
                    icon: const Icon(Icons.send, color: Colors.white),
                    label: const Text('Share', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _shareStory() async {
    setState(() => _sending = true);
    await FirebaseFirestore.instance.collection('stories').add({
      'userId': widget.userId,
      'userName': widget.userName,
      'type': 'image',
      'imageData': widget.base64Image,
      'overlayText': _overlayText,
      'caption': _captionCtrl.text.trim(),
      'audience': _audience,
      'excludedIds': _excludedIds,
      'includedIds': _includedIds,
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: Center(
                child: Image.memory(base64Decode(widget.base64Image), fit: BoxFit.contain),
              ),
            ),
            if (_overlayText.isNotEmpty)
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  color: Colors.black54,
                  child: Text(_overlayText, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                ),
              ),
            Positioned(
              top: 10, left: 12, right: 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(context)),
                  ),
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: Colors.black54,
                        child: IconButton(
                          icon: const Icon(Icons.emoji_emotions_outlined, color: Colors.white),
                          onPressed: () => setState(() => _overlayText = '$_overlayText ❤️'.trim()),
                        ),
                      ),
                      const SizedBox(width: 8),
                      CircleAvatar(
                        backgroundColor: Colors.black54,
                        child: IconButton(icon: const Icon(Icons.title, color: Colors.white), onPressed: _addOverlayText),
                      ),
                      const SizedBox(width: 8),
                      CircleAvatar(
                        backgroundColor: Colors.black54,
                        child: IconButton(icon: const Icon(Icons.edit, color: Colors.white), onPressed: _addOverlayText),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Positioned(
              left: 12, right: 12, bottom: 12,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: const Color(0xFF1F2C34), borderRadius: BorderRadius.circular(25)),
                    child: TextField(
                      controller: _captionCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        icon: Icon(Icons.add_photo_alternate_outlined, color: Colors.white70),
                        hintText: 'Add a caption...',
                        hintStyle: TextStyle(color: Colors.white60),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        onTap: _pickAudience,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(color: const Color(0xFF1F2C34), borderRadius: BorderRadius.circular(20)),
                          child: Row(
                            children: [
                              const Icon(Icons.track_changes, color: Colors.white70, size: 16),
                              const SizedBox(width: 6),
                              Text('Status ($_audience)', style: const TextStyle(color: Colors.white, fontSize: 13)),
                            ],
                          ),
                        ),
                      ),
                      FloatingActionButton(
                        backgroundColor: const Color(0xFF25D366),
                        onPressed: _sending ? null : _shareStory,
                        child: _sending
                            ? const CircularProgressIndicator(color: Colors.white)
                            : const Icon(Icons.send, color: Colors.white),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class UpdatesStoriesPage extends StatelessWidget {
  final String userId, userName;
  const UpdatesStoriesPage({super.key, required this.userId, required this.userName});

  Future<void> _postPhotoStory(BuildContext context) async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 45, maxWidth: 800);
    if (img == null) return;
    final b64 = base64Encode(await File(img.path).readAsBytes());
    if (!context.mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => StoryEditorScreen(userId: userId, userName: userName, base64Image: b64)));
  }

  Future<void> _postTextStory(BuildContext context) async {
    final txtCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Share a thought'),
        content: TextField(controller: txtCtrl, decoration: const InputDecoration(hintText: 'Write your status...')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00A884)),
            onPressed: () async {
              if (txtCtrl.text.trim().isNotEmpty) {
                await FirebaseFirestore.instance.collection('stories').add({
                  'userId': userId, 'userName': userName, 'type': 'text', 'text': txtCtrl.text.trim(), 'audience': 'My contacts', 'createdAt': FieldValue.serverTimestamp(),
                });
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Share', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Status', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Stack(
              children: [
                CircleAvatar(radius: 26, backgroundColor: const Color(0xFFE0F2F1), child: Text(userName[0].toUpperCase(), style: const TextStyle(fontSize: 22, color: Color(0xFF00695C), fontWeight: FontWeight.bold))),
                const Positioned(right: 0, bottom: 0, child: CircleAvatar(radius: 10, backgroundColor: Color(0xFF25D366), child: Icon(Icons.add, size: 14, color: Colors.white))),
              ],
            ),
            title: const Text('Add status', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Share a thought or photo (24h)'),
            onTap: () => _postPhotoStory(context),
          ),
          const Divider(),
          const Text('Recent updates', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('stories').orderBy('createdAt', descending: true).snapshots(),
            builder: (_, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final docs = snap.data!.docs.where((doc) {
                final s = doc.data() as Map<String, dynamic>;
                if (s['userId'] == userId) return true;
                final aud = s['audience'] ?? 'My contacts';
                if (aud == 'My contacts except...') {
                  return !List<String>.from(s['excludedIds'] ?? []).contains(userId);
                } else if (aud == 'Only share with...') {
                  return List<String>.from(s['includedIds'] ?? []).contains(userId);
                }
                return true;
              }).toList();

              if (docs.isEmpty) return const Padding(padding: EdgeInsets.all(16), child: Text('No status updates yet. Tap Add status above!'));
              return Column(
                children: docs.map((doc) {
                  final s = doc.data() as Map<String, dynamic>;
                  final isMyStory = s['userId'] == userId;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xFF25D366), width: 2.5)),
                      child: CircleAvatar(radius: 22, backgroundColor: const Color(0xFFE0F2F1), child: Text((s['userName'] ?? 'U')[0].toUpperCase(), style: const TextStyle(color: Color(0xFF00695C), fontWeight: FontWeight.bold))),
                    ),
                    title: Text(isMyStory ? 'My status (${s['userName'] ?? 'You'})' : (s['userName'] ?? 'User'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(s['type'] == 'text' ? (s['text'] ?? '') : '📷 Photo • ${s['audience'] ?? 'My contacts'}'),
                    trailing: isMyStory
                        ? PopupMenuButton<String>(
                            onSelected: (v) async {
                              if (v == 'delete') {
                                await doc.reference.delete();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Status deleted')));
                                }
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.red))),
                            ],
                          )
                        : null,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            backgroundColor: Colors.black,
                            appBar: AppBar(
                              backgroundColor: Colors.black,
                              iconTheme: const IconThemeData(color: Colors.white),
                              title: Text(isMyStory ? 'My status' : (s['userName'] ?? ''), style: const TextStyle(color: Colors.white)),
                              actions: [
                                PopupMenuButton<String>(
                                  color: Colors.white,
                                  icon: const Icon(Icons.more_vert, color: Colors.white),
                                  onSelected: (v) async {
                                    if (v == 'delete' && isMyStory) {
                                      await doc.reference.delete();
                                      if (context.mounted) Navigator.pop(context);
                                    } else if (v == 'save') {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to VEXA!')));
                                      }
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(value: 'forward', child: Text('Forward')),
                                    const PopupMenuItem(value: 'save', child: Text('Save')),
                                    if (isMyStory) const PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: Colors.red))),
                                  ],
                                ),
                              ],
                            ),
                            body: Stack(
                              children: [
                                Center(
                                  child: s['type'] == 'image' && s['imageData'] != null
                                      ? Image.memory(base64Decode(s['imageData']), fit: BoxFit.contain)
                                      : Padding(padding: const EdgeInsets.all(24), child: Text(s['text'] ?? '', style: const TextStyle(color: Colors.white, fontSize: 24), textAlign: TextAlign.center)),
                                ),
                                if ((s['overlayText'] ?? '').toString().isNotEmpty)
                                  Center(child: Container(padding: const EdgeInsets.all(10), color: Colors.black54, child: Text(s['overlayText'], style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)))),
                                if ((s['caption'] ?? '').toString().isNotEmpty)
                                  Positioned(left: 16, right: 16, bottom: 30, child: Container(padding: const EdgeInsets.all(12), color: Colors.black54, child: Text(s['caption'], style: const TextStyle(color: Colors.white, fontSize: 16), textAlign: TextAlign.center))),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                }).toList(),
              );
            },
          ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Channels', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              TextButton.icon(
                onPressed: () {
                  final chCtrl = TextEditingController();
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Create Channel'),
                      content: TextField(controller: chCtrl, decoration: const InputDecoration(hintText: 'Channel Name')),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                        ElevatedButton(
                          onPressed: () async {
                            if (chCtrl.text.trim().isNotEmpty) {
                              await FirebaseFirestore.instance.collection('channels').add({
                                'name': chCtrl.text.trim(),
                                'owner': userName,
                                'ownerId': userId,
                              });
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: const Text('Create'),
                        ),
                      ],
                    ),
                  );
                },
                icon: const Icon(Icons.add),
                label: const Text('Create'),
              ),
            ],
          ),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('channels').snapshots(),
            builder: (_, snap) {
              if (!snap.hasData) return const SizedBox();
              return Column(
                children: snap.data!.docs.map((d) {
                  final c = d.data() as Map<String, dynamic>;
                  final chName = c['name'] ?? 'VEXA Channel';
                  final ownerName = c['owner'] ?? 'AFG Soft';
                  final ownerId = c['ownerId'] ?? '';
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(backgroundColor: Color(0xFFE0F2F1), child: Icon(Icons.campaign, color: Color(0xFF00695C))),
                    title: Text(chName, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text('Channel • $ownerName (Tap to open)'),
                    trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChannelDetailScreen(
                            channelId: d.id,
                            channelName: chName,
                            ownerId: ownerId,
                            ownerName: ownerName,
                            currentUserId: userId,
                          ),
                        ),
                      );
                    },
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.small(
            heroTag: 'txt_story',
            backgroundColor: Colors.grey.shade200,
            onPressed: () => _postTextStory(context),
            child: const Icon(Icons.edit, color: Colors.black87),
          ),
          const SizedBox(height: 12),
          FloatingActionButton(
            heroTag: 'cam_story',
            backgroundColor: const Color(0xFF00A884),
            onPressed: () => _postPhotoStory(context),
            child: const Icon(Icons.add_a_photo, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  final String currentUserId, currentUserName, friendId, friendName;
  final bool isOnline;
  const ChatScreen({super.key, required this.currentUserId, required this.currentUserName, required this.friendId, required this.friendName, required this.isOnline});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final Set<String> _selectedIds = {};
  final Map<String, bool> _selectedIsMe = {};

  String get _room => ([widget.currentUserId, widget.friendId]..sort()).join('_');

  void _send() async {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    _ctrl.clear();
    await FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').add({
      'type': 'text', 'senderId': widget.currentUserId, 'text': t, 'status': widget.isOnline ? 'delivered' : 'sent', 'timestamp': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _sendPhoto() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 35, maxWidth: 600);
    if (img == null) return;
    final b64 = base64Encode(await File(img.path).readAsBytes());
    await FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').add({
      'type': 'image', 'senderId': widget.currentUserId, 'imageData': b64, 'status': widget.isOnline ? 'delivered' : 'sent', 'timestamp': FieldValue.serverTimestamp(),
    });
  }

  void _showWhatsAppDeleteDialog() {
    final count = _selectedIds.length;
    final allAreMine = _selectedIds.every((id) => _selectedIsMe[id] == true);
    final idsToDelete = List<String>.from(_selectedIds);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(count == 1 ? 'Delete message?' : 'Delete $count messages?', style: const TextStyle(fontSize: 16, color: Colors.black54, fontWeight: FontWeight.normal)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (allAreMine)
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  setState(() { _selectedIds.clear(); _selectedIsMe.clear(); });
                  for (var id in idsToDelete) {
                    await FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').doc(id).delete();
                  }
                },
                child: const Text('Delete for everyone', style: TextStyle(color: Color(0xFF00897B), fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                setState(() { _selectedIds.clear(); _selectedIsMe.clear(); });
                for (var id in idsToDelete) {
                  await FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').doc(id).update({'hiddenFor': FieldValue.arrayUnion([widget.currentUserId])});
                }
              },
              child: const Text('Delete for me', style: TextStyle(color: Color(0xFF00897B), fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Color(0xFF00897B), fontSize: 16, fontWeight: FontWeight.bold))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSelecting = _selectedIds.isNotEmpty;
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      appBar: isSelecting
          ? AppBar(
              backgroundColor: const Color(0xFF004D40),
              leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => setState(() { _selectedIds.clear(); _selectedIsMe.clear(); })),
              title: Text('${_selectedIds.length}', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              actions: [IconButton(icon: const Icon(Icons.delete_outline, color: Colors.white), onPressed: _showWhatsAppDeleteDialog)],
            )
          : AppBar(
              backgroundColor: const Color(0xFF00695C),
              iconTheme: const IconThemeData(color: Colors.white),
              title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.friendName, style: const TextStyle(color: Colors.white, fontSize: 17)),
                Text(widget.isOnline ? 'Online' : 'Offline', style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').orderBy('timestamp').snapshots(),
              builder: (_, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snap.data!.docs.where((d) {
                  final m = d.data() as Map<String, dynamic>;
                  return !List<String>.from(m['hiddenFor'] ?? []).contains(widget.currentUserId);
                }).toList();
                for (var d in docs) {
                  final m = d.data() as Map<String, dynamic>;
                  if (m['senderId'] != widget.currentUserId && m['status'] != 'read') d.reference.update({'status': 'read'});
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final d = docs[i], m = d.data() as Map<String, dynamic>;
                    final me = m['senderId'] == widget.currentUserId, isSelected = _selectedIds.contains(d.id);
                    return GestureDetector(
                      onLongPress: () => setState(() { _selectedIds.add(d.id); _selectedIsMe[d.id] = me; }),
                      onTap: isSelecting ? () => setState(() { if (isSelected) { _selectedIds.remove(d.id); _selectedIsMe.remove(d.id); } else { _selectedIds.add(d.id); _selectedIsMe[d.id] = me; } }) : null,
                      child: Container(
                        color: isSelected ? const Color(0xFF00A884).withValues(alpha: 0.22) : Colors.transparent,
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Align(
                          alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 2), padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: me ? const Color(0xFFDCF8C6) : Colors.white, borderRadius: BorderRadius.circular(14)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (m['type'] == 'image' && m['imageData'] != null) Image.memory(base64Decode(m['imageData']), width: 200) else Text(m['text'] ?? '', style: const TextStyle(color: Colors.black87, fontSize: 16)),
                                if (me) Icon(m['status'] == 'sent' ? Icons.done : Icons.done_all, size: 15, color: m['status'] == 'read' ? const Color(0xFF00A884) : Colors.grey),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            color: Colors.white, padding: const EdgeInsets.all(8),
            child: Row(children: [
              IconButton(icon: const Icon(Icons.photo, color: Color(0xFF00796B)), onPressed: _sendPhoto),
              Expanded(child: TextField(controller: _ctrl, decoration: const InputDecoration(hintText: 'Message...', border: InputBorder.none))),
              IconButton(icon: const Icon(Icons.send, color: Color(0xFF00796B)), onPressed: _send),
            ]),
          ),
        ],
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  final String userId, userName;
  const SettingsScreen({super.key, required this.userId, required this.userName});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _photo;
  bool _hide = false;

  @override
  void initState() {
    super.initState();
    FirebaseFirestore.instance.collection('users').doc(widget.userId).get().then((d) {
      if (d.exists && mounted) setState(() { _photo = d['photoBase64']; _hide = d['hideContact'] ?? false; });
    });
  }

  Future<void> _pick() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 35, maxWidth: 400);
    if (img == null) return;
    final b64 = base64Encode(await File(img.path).readAsBytes());
    setState(() => _photo = b64);
    await FirebaseFirestore.instance.collection('users').doc(widget.userId).update({'photoBase64': b64});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.userName)),
      body: ListView(children: [
        const SizedBox(height: 16),
        Center(child: GestureDetector(onTap: _pick, child: CircleAvatar(radius: 46, backgroundImage: _photo != null ? MemoryImage(base64Decode(_photo!)) : null, child: _photo == null ? const Icon(Icons.camera_alt, size: 32) : null))),
        const SizedBox(height: 12),
        SwitchListTile(title: const Text('Privacy: Hide my number/Gmail'), value: _hide, onChanged: (v) async { setState(() => _hide = v); await FirebaseFirestore.instance.collection('users').doc(widget.userId).update({'hideContact': v}); }),
        ValueListenableBuilder<bool>(valueListenable: darkModeNotifier, builder: (_, dark, __) => SwitchListTile(title: const Text('Dark Mode'), value: dark, onChanged: (v) async { darkModeNotifier.value = v; final p = await SharedPreferences.getInstance(); await p.setBool('darkMode', v); })),
        ListTile(leading: const Icon(Icons.logout, color: Colors.red), title: const Text('Logout', style: TextStyle(color: Colors.red)), onTap: () async { final p = await SharedPreferences.getInstance(); await p.clear(); if (!mounted) return; Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false); }),
      ]),
    );
  }
}
