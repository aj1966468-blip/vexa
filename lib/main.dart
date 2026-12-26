import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    final p = await SharedPreferences.getInstance();
    darkModeNotifier.value = p.getBool('darkMode') ?? false;
    return {'userId': p.getString('userId'), 'userName': p.getString('userName'), 'userContact': p.getString('userContact')};
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _initApp(),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const MaterialApp(debugShowCheckedModeBanner: false, home: Scaffold(body: Center(child: CircularProgressIndicator())));
        }
        final d = snap.data ?? {};
        return ValueListenableBuilder<bool>(
          valueListenable: darkModeNotifier,
          builder: (_, isDark, __) => MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'VEXA',
            themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
            theme: ThemeData(useMaterial3: true, scaffoldBackgroundColor: Colors.white, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00897B))),
            darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00897B), brightness: Brightness.dark)),
            home: (d['userId'] != null && d['userName'] != null)
                ? HomeScreen(currentUserId: d['userId'], currentUserName: d['userName'], currentUserContact: d['userContact'] ?? '')
                : const LoginScreen(),
          ),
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
  final _nameCtrl = TextEditingController(), _contactCtrl = TextEditingController();
  bool _loading = false;

  Future<void> _enter() async {
    final name = _nameCtrl.text.trim(), contact = _contactCtrl.text.trim();
    if (name.isEmpty || contact.isEmpty) return;
    setState(() => _loading = true);
    final userId = contact.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    await FirebaseFirestore.instance.collection('users').doc(userId).set({
      'id': userId, 'name': name, 'contact': contact, 'bio': 'Available', 'isOnline': true, 'hideContact': false,
    }, SetOptions(merge: true));
    final p = await SharedPreferences.getInstance();
    await p.setString('userId', userId);
    await p.setString('userName', name);
    await p.setString('userContact', contact);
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
  List<String> _saved = <String>[], _favs = <String>[], _arch = <String>[];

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
      _saved = p.getStringList('saved_${widget.currentUserId}') ?? <String>[];
      _favs = p.getStringList('fav_${widget.currentUserId}') ?? <String>[];
      _arch = p.getStringList('arch_${widget.currentUserId}') ?? <String>[];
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
                    final fid = list[i].id, fname = (m['name'] ?? 'User').toString(), online = m['isOnline'] ?? false, photo = m['photoBase64'];
                    final room = ([widget.currentUserId, fid]..sort()).join('_');
                    final ch = fname.isNotEmpty ? fname.substring(0, 1).toUpperCase() : 'U';

                    return StreamBuilder<QuerySnapshot>(
                      stream: FirebaseFirestore.instance.collection('chats').doc(room).collection('messages').orderBy('timestamp', descending: true).limit(1).snapshots(),
                      builder: (_, mSnap) {
                        String sub = (m['bio'] ?? '').toString();
                        Icon? tick;
                        if (mSnap.hasData && mSnap.data!.docs.isNotEmpty) {
                          final lm = mSnap.data!.docs.first.data() as Map<String, dynamic>;
                          if (!List<String>.from(lm['hiddenFor'] ?? <String>[]).contains(widget.currentUserId)) {
                            sub = (lm['text'] ?? 'Photo').toString();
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
                            child: photo == null ? Text(ch, style: const TextStyle(color: Color(0xFF00695C), fontWeight: FontWeight.bold)) : null,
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

class ChannelInfoScreen extends StatefulWidget {
  final String channelId, channelName, ownerId, ownerName, currentUserId;
  const ChannelInfoScreen({super.key, required this.channelId, required this.channelName, required this.ownerId, required this.ownerName, required this.currentUserId});
  @override
  State<ChannelInfoScreen> createState() => _ChannelInfoScreenState();
}

class _ChannelInfoScreenState extends State<ChannelInfoScreen> {
  bool _notif = true;
  String? _photo;
  String _name = '', _desc = 'Welcome to our official VEXA channel!';
  bool get _isOwner => widget.ownerId == widget.currentUserId || widget.ownerId.isEmpty;

  @override
  void initState() {
    super.initState();
    _name = widget.channelName;
    FirebaseFirestore.instance.collection('channels').doc(widget.channelId).get().then((doc) {
      if (doc.exists && mounted) {
        final d = doc.data()!;
        setState(() { _name = d['name'] ?? _name; _desc = d['description'] ?? _desc; _photo = d['photoBase64']; });
      }
    });
  }

  Future<void> _pickPhoto() async {
    if (!_isOwner) return;
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 40, maxWidth: 500);
    if (img == null) return;
    final b64 = base64Encode(await File(img.path).readAsBytes());
    setState(() => _photo = b64);
    await FirebaseFirestore.instance.collection('channels').doc(widget.channelId).update({'photoBase64': b64});
  }

  void _editDialog() {
    final nCtrl = TextEditingController(text: _name), dCtrl = TextEditingController(text: _desc);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Channel settings'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nCtrl, decoration: const InputDecoration(labelText: 'Channel name')),
          TextField(controller: dCtrl, decoration: const InputDecoration(labelText: 'Description')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nCtrl.text.trim().isNotEmpty) {
                setState(() { _name = nCtrl.text.trim(); _desc = dCtrl.text.trim(); });
                await FirebaseFirestore.instance.collection('channels').doc(widget.channelId).update({'name': _name, 'description': _desc});
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteChannel() async {
    await FirebaseFirestore.instance.collection('channels').doc(widget.channelId).delete();
    if (!mounted) return;
    Navigator.pop(context);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F6),
      appBar: AppBar(title: Text(_name)),
      body: ListView(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                GestureDetector(
                  onTap: _pickPhoto,
                  child: CircleAvatar(
                    radius: 46,
                    backgroundColor: const Color(0xFFE0F2F1),
                    backgroundImage: _photo != null ? MemoryImage(base64Decode(_photo!)) : null,
                    child: _photo == null ? const Icon(Icons.campaign, size: 44, color: Color(0xFF00695C)) : null,
                  ),
                ),
                const SizedBox(height: 10),
                Text(_name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const Text('Channel • 0 followers', style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(icon: const Icon(Icons.forward, color: Color(0xFF00897B)), onPressed: () => Clipboard.setData(ClipboardData(text: _name))),
                    IconButton(icon: const Icon(Icons.share, color: Color(0xFF00897B)), onPressed: () => Clipboard.setData(ClipboardData(text: _name))),
                    IconButton(icon: const Icon(Icons.search, color: Color(0xFF00897B)), onPressed: () => Navigator.pop(context)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(color: Colors.white, padding: const EdgeInsets.all(16), child: Text('$_desc\nCreated on ${DateTime.now().month}/${DateTime.now().day}/${DateTime.now().year}')),
          const SizedBox(height: 8),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Insights for last 30 days', style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                Text('-- Accounts reached   |   -- Net follows'),
                Text('Insights are available after reaching 100 followers.', style: TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            color: Colors.white,
            child: Column(
              children: [
                SwitchListTile(title: const Text('Notifications'), value: _notif, onChanged: (v) => setState(() => _notif = v)),
                const ListTile(leading: Icon(Icons.public), title: Text('Public channel'), subtitle: Text("What you share is visible to anyone, but your phone number isn't.")),
                if (_isOwner) ListTile(leading: const Icon(Icons.settings), title: const Text('Channel settings'), onTap: _editDialog),
                const ListTile(leading: Icon(Icons.warning_amber), title: Text('Channel alerts')),
                const ListTile(leading: CircleAvatar(backgroundColor: Color(0xFF25D366), child: Icon(Icons.person_add, color: Colors.white)), title: Text('Invite followers')),
                const ListTile(leading: CircleAvatar(backgroundColor: Color(0xFF25D366), child: Icon(Icons.add, color: Colors.white)), title: Text('Invite admins')),
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFF25D366), child: Icon(Icons.link, color: Colors.white)),
                  title: const Text('Channel link'),
                  onTap: () => Clipboard.setData(ClipboardData(text: 'https://vexa.app{widget.channelId}')),
                ),
                ListTile(
                  leading: const CircleAvatar(child: Icon(Icons.person)),
                  title: Text(_isOwner ? 'You' : widget.ownerName),
                  subtitle: const Text("You're not visible to followers"),
                  trailing: const Chip(label: Text('Owner')),
                ),
                if (_isOwner) ...[
                  const ListTile(leading: Icon(Icons.arrow_forward, color: Color(0xFF00897B)), title: Text('Transfer ownership', style: TextStyle(color: Color(0xFF00897B)))),
                  ListTile(leading: const Icon(Icons.delete, color: Colors.red), title: const Text('Delete channel', style: TextStyle(color: Colors.red)), onTap: _deleteChannel),
                ],
                const ListTile(leading: Icon(Icons.thumb_down, color: Colors.red), title: Text('Report channel', style: TextStyle(color: Colors.red))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ChannelDetailScreen extends StatefulWidget {
  final String channelId, channelName, ownerId, ownerName, currentUserId;
  const ChannelDetailScreen({super.key, required this.channelId, required this.channelName, required this.ownerId, required this.ownerName, required this.currentUserId});
  @override
  State<ChannelDetailScreen> createState() => _ChannelDetailScreenState();
}

class _ChannelDetailScreenState extends State<ChannelDetailScreen> {
  final _postCtrl = TextEditingController();
  bool get _isOwner => widget.ownerId == widget.currentUserId || widget.ownerId.isEmpty;

  Future<void> _sendPost({String? b64}) async {
    final t = _postCtrl.text.trim();
    if (t.isEmpty && b64 == null) return;
    _postCtrl.clear();
    await FirebaseFirestore.instance.collection('channels').doc(widget.channelId).collection('posts').add({'text': t, 'imageData': b64, 'createdAt': FieldValue.serverTimestamp()});
  }

  Future<void> _pickPhoto() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 40, maxWidth: 700);
    if (img == null) return;
    await _sendPost(b64: base64Encode(await File(img.path).readAsBytes()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      appBar: AppBar(
        backgroundColor: const Color(0xFF00695C),
        iconTheme: const IconThemeData(color: Colors.white),
        title: InkWell(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelInfoScreen(channelId: widget.channelId, channelName: widget.channelName, ownerId: widget.ownerId, ownerName: widget.ownerName, currentUserId: widget.currentUserId))),
          child: Row(children: [
            const CircleAvatar(radius: 18, backgroundColor: Colors.white24, child: Icon(Icons.campaign, color: Colors.white)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.channelName, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
              Text('Public Channel • ${widget.ownerName}', style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ])),
          ]),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('channels').doc(widget.channelId).collection('posts').orderBy('createdAt').snapshots(),
              builder: (_, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final posts = snap.data!.docs;
                if (posts.isEmpty) return const Center(child: Text('No updates posted in this channel yet.'));
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: posts.length,
                  itemBuilder: (_, i) {
                    final d = posts[i], p = d.data() as Map<String, dynamic>;
                    return GestureDetector(
                      onLongPress: _isOwner ? () => d.reference.delete() : null,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 6), padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(widget.channelName, style: const TextStyle(color: Color(0xFF00897B), fontWeight: FontWeight.bold)),
                          if (p['imageData'] != null) Image.memory(base64Decode(p['imageData'])),
                          if ((p['text'] ?? '').toString().isNotEmpty) Text(p['text']),
                        ]),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (_isOwner)
            Container(
              color: Colors.white, padding: const EdgeInsets.all(8),
              child: Row(children: [
                IconButton(icon: const Icon(Icons.photo, color: Color(0xFF00796B)), onPressed: _pickPhoto),
                Expanded(child: TextField(controller: _postCtrl, decoration: const InputDecoration(hintText: 'Post an update to channel...', border: InputBorder.none))),
                IconButton(icon: const Icon(Icons.send, color: Color(0xFF00796B)), onPressed: () => _sendPost()),
              ]),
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
  void initState() { super.initState(); _picked = Set<String>.from(widget.initialSelected); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: const Color(0xFF00695C), iconTheme: const IconThemeData(color: Colors.white), title: Text('${widget.title} (${_picked.length})', style: const TextStyle(color: Colors.white, fontSize: 16))),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('users').snapshots(),
        builder: (_, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final users = snap.data!.docs.where((d) => d.id != widget.currentUserId).toList();
          return ListView.builder(
            itemCount: users.length,
            itemBuilder: (_, i) {
              final d = users[i], m = d.data() as Map<String, dynamic>;
              return CheckboxListTile(
                value: _picked.contains(d.id),
                title: Text((m['name'] ?? 'User').toString()),
                subtitle: Text((m['contact'] ?? '').toString()),
                onChanged: (v) => setState(() => v == true ? _picked.add(d.id) : _picked.remove(d.id)),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(backgroundColor: const Color(0xFF25D366), onPressed: () => Navigator.pop(context, _picked.toList()), child: const Icon(Icons.check, color: Colors.white)),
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
  String _audience = 'My contacts', _overlayText = '';
  List<String> _excludedIds = <String>[], _includedIds = <String>[];
  bool _sending = false;

  void _pickAudience() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModal) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioListTile<String>(title: const Text('My contacts'), value: 'My contacts', groupValue: _audience, onChanged: (v) { setState(() => _audience = v!); setModal(() {}); }),
              RadioListTile<String>(
                title: const Text('My contacts except...'),
                subtitle: Text('${_excludedIds.length} excluded • Edit >'),
                value: 'My contacts except...',
                groupValue: _audience,
                onChanged: (v) async {
                  setState(() => _audience = v!); setModal(() {});
                  final res = await Navigator.push<List<String>>(context, MaterialPageRoute(builder: (_) => ContactSelectPage(currentUserId: widget.userId, title: 'Hide from', initialSelected: _excludedIds)));
                  if (res != null) { setState(() => _excludedIds = res); setModal(() {}); }
                },
              ),
              RadioListTile<String>(
                title: const Text('Only share with...'),
                subtitle: Text('${_includedIds.length} included • Edit >'),
                value: 'Only share with...',
                groupValue: _audience,
                onChanged: (v) async {
                  setState(() => _audience = v!); setModal(() {});
                  final res = await Navigator.push<List<String>>(context, MaterialPageRoute(builder: (_) => ContactSelectPage(currentUserId: widget.userId, title: 'Share with', initialSelected: _includedIds)));
                  if (res != null) { setState(() => _includedIds = res); setModal(() {}); }
                },
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF25D366)),
                onPressed: () { Navigator.pop(ctx); _shareStory(); },
                child: const Text('Share', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _shareStory() async {
    setState(() => _sending = true);
    await FirebaseFirestore.instance.collection('stories').add({
      'userId': widget.userId, 'userName': widget.userName, 'type': 'image', 'imageData': widget.base64Image,
      'overlayText': _overlayText, 'caption': _captionCtrl.text.trim(), 'audience': _audience,
      'excludedIds': _excludedIds, 'includedIds': _includedIds, 'createdAt': FieldValue.serverTimestamp(),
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
            Center(child: Image.memory(base64Decode(widget.base64Image), fit: BoxFit.contain)),
            if (_overlayText.isNotEmpty) Center(child: Text(_overlayText, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold))),
            Positioned(top: 10, left: 10, child: IconButton(icon: const Icon(Icons.close, color: Colors.white), onPressed: () => Navigator.pop(context))),
            Positioned(
              left: 12, right: 12, bottom: 12,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: _captionCtrl, style: const TextStyle(color: Colors.white), decoration: const InputDecoration(hintText: 'Add a caption...', hintStyle: TextStyle(color: Colors.white60))),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(onPressed: _pickAudience, child: Text('Status ($_audience)', style: const TextStyle(color: Colors.white))),
                      FloatingActionButton(backgroundColor: const Color(0xFF25D366), onPressed: _sending ? null : _shareStory, child: const Icon(Icons.send, color: Colors.white)),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFF25D366), child: Icon(Icons.add, color: Colors.white)),
            title: const Text('Add status', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Share a photo (24h)'),
            onTap: () => _postPhotoStory(context),
          ),
          const Divider(),
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('stories').orderBy('createdAt', descending: true).snapshots(),
            builder: (_, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final docs = snap.data!.docs;
              return Column(
                children: docs.map((doc) {
                  final s = doc.data() as Map<String, dynamic>;
                  final isMe = s['userId'] == userId;
                  return ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFF00897B), child: Icon(Icons.person, color: Colors.white)),
                    title: Text(isMe ? 'My status' : (s['userName'] ?? 'User').toString()),
                    subtitle: Text((s['audience'] ?? 'My contacts').toString()),
                    trailing: isMe ? IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => doc.reference.delete()) : null,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => Scaffold(
                            backgroundColor: Colors.black,
                            appBar: AppBar(
                              backgroundColor: Colors.black,
                              iconTheme: const IconThemeData(color: Colors.white),
                              actions: [
                                if (isMe)
                                  IconButton(
                                    icon: const Icon(Icons.delete, color: Colors.red),
                                    onPressed: () async { await doc.reference.delete(); if (context.mounted) Navigator.pop(context); },
                                  ),
                              ],
                            ),
                            body: Center(child: s['imageData'] != null ? Image.memory(base64Decode(s['imageData'])) : Text((s['text'] ?? '').toString(), style: const TextStyle(color: Colors.white))),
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
              const Text('Channels', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              TextButton(
                onPressed: () {
                  final c = TextEditingController();
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Create Channel'),
                      content: TextField(controller: c, decoration: const InputDecoration(hintText: 'Channel Name')),
                      actions: [
                        ElevatedButton(
                          onPressed: () async {
                            if (c.text.trim().isNotEmpty) {
                              await FirebaseFirestore.instance.collection('channels').add({'name': c.text.trim(), 'owner': userName, 'ownerId': userId});
                            }
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                          child: const Text('Create'),
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('+ Create'),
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
                  return ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.campaign)),
                    title: Text((c['name'] ?? 'Channel').toString()),
                    subtitle: Text('Channel • ${c['owner'] ?? ''}'),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelDetailScreen(channelId: d.id, channelName: (c['name'] ?? 'Channel').toString(), ownerId: (c['ownerId'] ?? '').toString(), ownerName: (c['owner'] ?? '').toString(), currentUserId: userId))),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(backgroundColor: const Color(0xFF00A884), onPressed: () => _postPhotoStory(context), child: const Icon(Icons.add_a_photo, color: Colors.white)),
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
  final Set<String> _selectedIds = <String>{};
  final Map<String, bool> _selectedIsMe = <String, bool>{};

  String get _room => ([widget.currentUserId, widget.friendId]..sort()).join('_');

  void _send() async {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    _ctrl.clear();
    await FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').add({'type': 'text', 'senderId': widget.currentUserId, 'text': t, 'status': widget.isOnline ? 'delivered' : 'sent', 'timestamp': FieldValue.serverTimestamp()});
  }

  Future<void> _sendPhoto() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 35, maxWidth: 600);
    if (img == null) return;
    final b64 = base64Encode(await File(img.path).readAsBytes());
    await FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').add({'type': 'image', 'senderId': widget.currentUserId, 'imageData': b64, 'status': widget.isOnline ? 'delivered' : 'sent', 'timestamp': FieldValue.serverTimestamp()});
  }

  void _showDelete() {
    final count = _selectedIds.length;
    final allMine = _selectedIds.every((id) => _selectedIsMe[id] == true);
    final ids = List<String>.from(_selectedIds);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(count == 1 ? 'Delete message?' : 'Delete $count messages?'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (allMine)
            TextButton(
              onPressed: () async {
                Navigator.pop(ctx);
                setState(() { _selectedIds.clear(); _selectedIsMe.clear(); });
                for (var id in ids) { await FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').doc(id).delete(); }
              },
              child: const Text('Delete for everyone'),
            ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() { _selectedIds.clear(); _selectedIsMe.clear(); });
              for (var id in ids) { await FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').doc(id).update({'hiddenFor': FieldValue.arrayUnion([widget.currentUserId])}); }
            },
            child: const Text('Delete for me'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sel = _selectedIds.isNotEmpty;
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      appBar: sel
          ? AppBar(
              backgroundColor: const Color(0xFF004D40),
              leading: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.white), onPressed: () => setState(() { _selectedIds.clear(); _selectedIsMe.clear(); })),
              title: Text('${_selectedIds.length}', style: const TextStyle(color: Colors.white)),
              actions: [IconButton(icon: const Icon(Icons.delete_outline, color: Colors.white), onPressed: _showDelete)],
            )
          : AppBar(backgroundColor: const Color(0xFF00695C), iconTheme: const IconThemeData(color: Colors.white), title: Text(widget.friendName, style: const TextStyle(color: Colors.white))),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').orderBy('timestamp').snapshots(),
              builder: (_, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snap.data!.docs.where((d) => !List<String>.from((d.data() as Map)['hiddenFor'] ?? <String>[]).contains(widget.currentUserId)).toList();
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final d = docs[i], m = d.data() as Map<String, dynamic>;
                    final me = m['senderId'] == widget.currentUserId, isSel = _selectedIds.contains(d.id);
                    return GestureDetector(
                      onLongPress: () => setState(() { _selectedIds.add(d.id); _selectedIsMe[d.id] = me; }),
                      onTap: sel ? () => setState(() { if (isSel) { _selectedIds.remove(d.id); _selectedIsMe.remove(d.id); } else { _selectedIds.add(d.id); _selectedIsMe[d.id] = me; } }) : null,
                      child: Container(
                        color: isSel ? const Color(0xFF00A884).withValues(alpha: 0.2) : Colors.transparent,
                        child: Align(
                          alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4), padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: me ? const Color(0xFFDCF8C6) : Colors.white, borderRadius: BorderRadius.circular(14)),
                            child: m['type'] == 'image' && m['imageData'] != null ? Image.memory(base64Decode(m['imageData']), width: 200) : Text((m['text'] ?? '').toString()),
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
        SwitchListTile(title: const Text('Privacy: Hide my number/Gmail'), value: _hide, onChanged: (v) async { setState(() => _hide = v); await FirebaseFirestore.instance.collection('users').doc(widget.userId).update({'hideContact': v}); }),
        ValueListenableBuilder<bool>(valueListenable: darkModeNotifier, builder: (_, dark, __) => SwitchListTile(title: const Text('Dark Mode'), value: dark, onChanged: (v) async { darkModeNotifier.value = v; final p = await SharedPreferences.getInstance(); await p.setBool('darkMode', v); })),
        ListTile(leading: const Icon(Icons.logout, color: Colors.red), title: const Text('Logout', style: TextStyle(color: Colors.red)), onTap: () async { final p = await SharedPreferences.getInstance(); await p.clear(); if (!mounted) return; Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false); }),
      ]),
    );
  }
}
