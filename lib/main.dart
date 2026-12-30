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
    return {'userId': p.getString('userId'), 'userName': p.getString('userName')};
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
                ? HomeScreen(currentUserId: d['userId'], currentUserName: d['userName'])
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
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => HomeScreen(currentUserId: userId, currentUserName: name)));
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
  final String currentUserId, currentUserName;
  const HomeScreen({super.key, required this.currentUserId, required this.currentUserName});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  String _search = '';
  List<String> _saved = <String>[];

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _saved = p.getStringList('saved_${widget.currentUserId}') ?? <String>[]);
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
  Widget build(BuildContext context) {
    final chatsPage = Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _search = v.trim()),
            decoration: InputDecoration(
              hintText: 'Search Name or Number...', prefixIcon: const Icon(Icons.search), filled: true,
              fillColor: const Color(0xFFF0F2F5), contentPadding: EdgeInsets.zero,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: BorderSide.none),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('users').snapshots(),
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final others = snap.data!.docs.where((d) => d.id != widget.currentUserId).toList();
              final list = _search.isNotEmpty
                  ? others.where((d) => (d.data() as Map)['name'].toString().toLowerCase().contains(_search.toLowerCase())).toList()
                  : others.where((d) => _saved.contains(d.id)).toList();
              if (list.isEmpty) return const Center(child: Text('Search Name or tap + to chat'));
              return ListView.builder(
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final m = list[i].data() as Map<String, dynamic>;
                  final fid = list[i].id, fname = (m['name'] ?? 'User').toString();
                  return ListTile(
                    leading: CircleAvatar(backgroundColor: const Color(0xFFE0F2F1), child: Text(fname.substring(0, 1).toUpperCase())),
                    title: Text(fname, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text((m['bio'] ?? '').toString()),
                    onTap: () async {
                      await _saveFriend(fid);
                      if (!mounted) return;
                      Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(currentUserId: widget.currentUserId, friendId: fid, friendName: fname)));
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );

    final pages = [
      chatsPage,
      UpdatesStoriesPage(userId: widget.currentUserId, userName: widget.currentUserName),
      const Center(child: Text('Communities')),
      const Center(child: Text('Calls')),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_tab == 1 ? 'Updates' : 'VEXA', style: const TextStyle(color: Color(0xFF00897B), fontWeight: FontWeight.bold, fontSize: 24)),
        actions: [
          IconButton(icon: const Icon(Icons.settings), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SettingsScreen(userId: widget.currentUserId, userName: widget.currentUserName)))),
        ],
      ),
      body: pages[_tab],
      floatingActionButton: _tab == 0
          ? FloatingActionButton(
              backgroundColor: const Color(0xFF00A884),
              onPressed: () => showModalBottomSheet(
                context: context,
                builder: (ctx) => StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance.collection('users').snapshots(),
                  builder: (_, s) {
                    if (!s.hasData) return const Center(child: CircularProgressIndicator());
                    final us = s.data!.docs.where((d) => d.id != widget.currentUserId).toList();
                    return ListView(
                      children: us.map((d) {
                        final m = d.data() as Map<String, dynamic>;
                        return ListTile(
                          title: Text((m['name'] ?? 'User').toString()),
                          onTap: () async {
                            await _saveFriend(d.id);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (!mounted) return;
                            Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(currentUserId: widget.currentUserId, friendId: d.id, friendName: (m['name'] ?? 'User').toString())));
                          },
                        );
                      }).toList(),
                    );
                  },
                ),
              ),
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

class DeleteChannelConfirmPage extends StatefulWidget {
  final String channelId, channelName;
  const DeleteChannelConfirmPage({super.key, required this.channelId, required this.channelName});
  @override
  State<DeleteChannelConfirmPage> createState() => _DeleteChannelConfirmPageState();
}

class _DeleteChannelConfirmPageState extends State<DeleteChannelConfirmPage> {
  final _phoneCtrl = TextEditingController();
  String _country = 'Afghanistan';

  void _confirmDialog() {
    if (_phoneCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter your phone number or Gmail to confirm')));
      return;
    }
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${widget.channelName}?'),
        content: const Text('This channel and all its updates will be permanently deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await FirebaseFirestore.instance.collection('channels').doc(widget.channelId).delete();
              if (!mounted) return;
              Navigator.pop(context);
              Navigator.pop(context);
              Navigator.pop(context);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F6),
      appBar: AppBar(title: const Text('Delete channel')),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('To delete, confirm your country code and enter your phone number.', style: TextStyle(color: Colors.grey, fontSize: 13)),
                  const SizedBox(height: 16),
                  const Text('Country', style: TextStyle(color: Colors.grey, fontSize: 12)),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: _country,
                    items: const [
                      DropdownMenuItem(value: 'Afghanistan', child: Text('Afghanistan')),
                      DropdownMenuItem(value: 'Pakistan', child: Text('Pakistan')),
                      DropdownMenuItem(value: 'Iran', child: Text('Iran')),
                    ],
                    onChanged: (v) => setState(() => _country = v!),
                  ),
                  const SizedBox(height: 12),
                  const Text('Phone', style: TextStyle(color: Colors.grey, fontSize: 12)),
                  Row(
                    children: [
                      const Text('+ 93   ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      Expanded(child: TextField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(hintText: 'Phone number'))),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 46,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFB71C1C), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
                onPressed: _confirmDialog,
                child: const Text('Delete', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SendLinkToVexaPage extends StatefulWidget {
  final String currentUserId, linkText, channelName;
  const SendLinkToVexaPage({super.key, required this.currentUserId, required this.linkText, required this.channelName});
  @override
  State<SendLinkToVexaPage> createState() => _SendLinkToVexaPageState();
}

class _SendLinkToVexaPageState extends State<SendLinkToVexaPage> {
  final Set<String> _picked = <String>{};

  Future<void> _sendToSelected() async {
    for (final fid in _picked) {
      final room = ([widget.currentUserId, fid]..sort()).join('_');
      await FirebaseFirestore.instance.collection('chats').doc(room).collection('messages').add({
        'type': 'text', 'senderId': widget.currentUserId, 'text': 'Follow ${widget.channelName} on VEXA:\n${widget.linkText}', 'timestamp': FieldValue.serverTimestamp(),
      });
    }
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sent to ${_picked.length} chat(s)!')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Send to... (${_picked.length})')),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance.collection('users').snapshots(),
        builder: (_, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final users = snap.data!.docs.where((d) => d.id != widget.currentUserId).toList();
          return ListView.builder(
            itemCount: users.length,
            itemBuilder: (_, i) {
              final d = users[i], m = d.data() as Map<String, dynamic>;
              final name = (m['name'] ?? 'User').toString();
              return CheckboxListTile(
                value: _picked.contains(d.id),
                activeColor: const Color(0xFF25D366),
                secondary: CircleAvatar(backgroundColor: const Color(0xFFE0F2F1), child: Text(name.substring(0, 1).toUpperCase())),
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text((m['bio'] ?? '').toString()),
                onChanged: (v) => setState(() => v == true ? _picked.add(d.id) : _picked.remove(d.id)),
              );
            },
          );
        },
      ),
      floatingActionButton: _picked.isNotEmpty
          ? FloatingActionButton(backgroundColor: const Color(0xFF25D366), onPressed: _sendToSelected, child: const Icon(Icons.send, color: Colors.white))
          : null,
    );
  }
}

class ChannelStatusComposerPage extends StatefulWidget {
  final String currentUserId, currentUserName, channelName, linkText;
  const ChannelStatusComposerPage({super.key, required this.currentUserId, required this.currentUserName, required this.channelName, required this.linkText});
  @override
  State<ChannelStatusComposerPage> createState() => _ChannelStatusComposerPageState();
}

class _ChannelStatusComposerPageState extends State<ChannelStatusComposerPage> {
  final _capCtrl = TextEditingController();

  Future<void> _post() async {
    final cap = _capCtrl.text.trim();
    final full = cap.isEmpty ? '📢 ${widget.channelName}\n0 followers\nView channel: ${widget.linkText}' : '$cap\n\n📢 ${widget.channelName}\nView channel: ${widget.linkText}';
    await FirebaseFirestore.instance.collection('stories').add({
      'userId': widget.currentUserId, 'userName': widget.currentUserName, 'type': 'text', 'text': full, 'audience': 'My contacts', 'createdAt': FieldValue.serverTimestamp(),
    });
    if (!mounted) return;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Channel card shared to your status!')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF263238),
      appBar: AppBar(backgroundColor: Colors.transparent, iconTheme: const IconThemeData(color: Colors.white)),
      body: Column(
        children: [
          const Spacer(),
          Container(
            width: 280, padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Column(
              children: [
                const CircleAvatar(radius: 34, backgroundColor: Color(0xFFE0F2F1), child: Icon(Icons.campaign, size: 36, color: Color(0xFF00695C))),
                const SizedBox(height: 10),
                Text(widget.channelName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87)),
                const Text('0 followers', style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(color: const Color(0xFF25D366), borderRadius: BorderRadius.circular(20)),
                  child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.track_changes, color: Colors.white, size: 18), SizedBox(width: 6), Text('View channel', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold))]),
                ),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _capCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(hintText: 'Add a caption...', hintStyle: const TextStyle(color: Colors.white60), filled: true, fillColor: const Color(0xFF1F2C34), border: OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: BorderSide.none)),
                  ),
                ),
                const SizedBox(width: 10),
                FloatingActionButton(backgroundColor: const Color(0xFF25D366), onPressed: _post, child: const Icon(Icons.send, color: Colors.white)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ChannelQrPage extends StatelessWidget {
  final String channelName, linkText;
  const ChannelQrPage({super.key, required this.channelName, required this.linkText});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F6),
      appBar: AppBar(
        title: const Text('QR code'),
        actions: [
          IconButton(icon: const Icon(Icons.share), onPressed: () { Clipboard.setData(ClipboardData(text: linkText)); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Channel QR link copied!'))); }),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
                child: Column(
                  children: [
                    const CircleAvatar(radius: 26, backgroundColor: Color(0xFFE0F2F1), child: Icon(Icons.campaign, color: Color(0xFF00695C), size: 28)),
                    const SizedBox(height: 8),
                    Text(channelName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const Text('VEXA channel', style: TextStyle(color: Colors.grey, fontSize: 13)),
                    const SizedBox(height: 16),
                    const Icon(Icons.qr_code_2, size: 210, color: Color(0xFF00695C)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Text('If this channel QR code is shared with someone, they can scan it with their camera to view and follow your channel.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

class ChannelLinkPage extends StatelessWidget {
  final String channelId, channelName, currentUserId, currentUserName;
  const ChannelLinkPage({super.key, required this.channelId, required this.channelName, required this.currentUserId, required this.currentUserName});

  String get _url => 'https://vexa.app';

  void _openShareSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Share', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Follow the $channelName channel on VEXA:\n$_url', maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: IconButton(icon: const Icon(Icons.copy, color: Color(0xFF00897B)), onPressed: () { Clipboard.setData(ClipboardData(text: _url)); Navigator.pop(ctx); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied!'))); }),
            ),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _shareIcon(Icons.chat, 'VEXA', () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => SendLinkToVexaPage(currentUserId: currentUserId, linkText: _url, channelName: channelName))); }),
                _shareIcon(Icons.track_changes, 'Status', () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelStatusComposerPage(currentUserId: currentUserId, currentUserName: currentUserName, channelName: channelName, linkText: _url))); }),
                _shareIcon(Icons.qr_code, 'QR Code', () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelQrPage(channelName: channelName, linkText: _url))); }),
                _shareIcon(Icons.copy, 'Copy', () { Clipboard.setData(ClipboardData(text: _url)); Navigator.pop(ctx); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link copied!'))); }),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _shareIcon(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Column(children: [CircleAvatar(radius: 24, backgroundColor: const Color(0xFFE0F2F1), child: Icon(icon, color: const Color(0xFF00695C))), const SizedBox(height: 6), Text(label, style: const TextStyle(fontSize: 12))]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Channel link')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('People with this link can view and follow this channel', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 14),
          ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFFE0F2F1), child: Icon(Icons.campaign, color: Color(0xFF00695C))),
            title: Text(channelName, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(_url, style: const TextStyle(color: Color(0xFF00897B))),
          ),
          const Divider(),
          ListTile(leading: const Icon(Icons.forward, color: Color(0xFF00897B)), title: const Text('Send link via VEXA'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SendLinkToVexaPage(currentUserId: currentUserId, linkText: _url, channelName: channelName)))),
          ListTile(leading: const Icon(Icons.track_changes, color: Color(0xFF00897B)), title: const Text('Share to my status'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelStatusComposerPage(currentUserId: currentUserId, currentUserName: currentUserName, channelName: channelName, linkText: _url)))),
          ListTile(leading: const Icon(Icons.copy, color: Color(0xFF00897B)), title: const Text('Copy link'), onTap: () { Clipboard.setData(ClipboardData(text: _url)); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Link copied!'))); }),
          ListTile(leading: const Icon(Icons.share, color: Color(0xFF00897B)), title: const Text('Share link'), onTap: () => _openShareSheet(context)),
          ListTile(leading: const Icon(Icons.qr_code, color: Color(0xFF00897B)), title: const Text('QR code'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelQrPage(channelName: channelName, linkText: _url)))),
        ],
      ),
    );
  }
}

class ChannelInvitePage extends StatefulWidget {
  final String currentUserId, title, infoText, buttonLabel;
  const ChannelInvitePage({super.key, required this.currentUserId, required this.title, required this.infoText, required this.buttonLabel});
  @override
  State<ChannelInvitePage> createState() => _ChannelInvitePageState();
}

class _ChannelInvitePageState extends State<ChannelInvitePage> {
  final Set<String> _picked = <String>{};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.title} (${_picked.length} selected)')),
      body: Column(
        children: [
          Padding(padding: const EdgeInsets.all(12), child: Text(widget.infoText, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey))),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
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
                      activeColor: const Color(0xFF25D366),
                      title: Text((m['name'] ?? 'User').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text((m['bio'] ?? '').toString()),
                      onChanged: (v) => setState(() => v == true ? _picked.add(d.id) : _picked.remove(d.id)),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: _picked.isNotEmpty
          ? FloatingActionButton(backgroundColor: const Color(0xFF25D366), onPressed: () { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${widget.buttonLabel} (${_picked.length})'))); }, child: const Icon(Icons.check, color: Colors.white))
          : null,
    );
  }
}

class ChannelInfoScreen extends StatefulWidget {
  final String channelId, channelName, ownerId, ownerName, currentUserId, currentUserName;
  const ChannelInfoScreen({super.key, required this.channelId, required this.channelName, required this.ownerId, required this.ownerName, required this.currentUserId, required this.currentUserName});
  @override
  State<ChannelInfoScreen> createState() => _ChannelInfoScreenState();
}

class _ChannelInfoScreenState extends State<ChannelInfoScreen> {
  bool _notif = true, _anyEmoji = true;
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

  void _openSettings() {
    final nCtrl = TextEditingController(text: _name), dCtrl = TextEditingController(text: _desc);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => StatefulBuilder(
          builder: (_, setSt) => Scaffold(
            appBar: AppBar(title: const Text('Channel settings')),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(controller: nCtrl, decoration: const InputDecoration(labelText: 'Channel name', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: dCtrl, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
                const SizedBox(height: 16),
                const Text('Reaction settings', style: TextStyle(fontWeight: FontWeight.bold)),
                RadioListTile<bool>(title: const Text('Any emoji'), value: true, groupValue: _anyEmoji, onChanged: (v) { setState(() => _anyEmoji = v!); setSt(() {}); }),
                RadioListTile<bool>(title: const Text('Default emojis only'), value: false, groupValue: _anyEmoji, onChanged: (v) { setState(() => _anyEmoji = v!); setSt(() {}); }),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00897B)),
                  onPressed: () async {
                    if (nCtrl.text.trim().isNotEmpty) {
                      setState(() { _name = nCtrl.text.trim(); _desc = dCtrl.text.trim(); });
                      await FirebaseFirestore.instance.collection('channels').doc(widget.channelId).update({'name': _name, 'description': _desc});
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Save', style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showReportDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: const Icon(Icons.thumb_down_alt_outlined, size: 32, color: Colors.black87),
        title: const Text('Report to VEXA'),
        content: const Text('No one in the channel will know about this report.', textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel', style: TextStyle(color: Color(0xFF00897B)))),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report submitted to AFG Soft')));
            },
            child: const Text('Report', style: TextStyle(color: Color(0xFF00897B), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F6),
      appBar: AppBar(title: Text(_name)),
      body: ListView(
        children: [
          Container(
            color: Colors.white, padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                GestureDetector(
                  onTap: _pickPhoto,
                  child: CircleAvatar(radius: 44, backgroundColor: const Color(0xFFE0F2F1), backgroundImage: _photo != null ? MemoryImage(base64Decode(_photo!)) : null, child: _photo == null ? const Icon(Icons.campaign, size: 42, color: Color(0xFF00695C)) : null),
                ),
                const SizedBox(height: 10),
                Text(_name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                const Text('Channel • 0 followers', style: TextStyle(color: Colors.grey)),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(icon: const Icon(Icons.forward, color: Color(0xFF00897B)), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelLinkPage(channelId: widget.channelId, channelName: _name, currentUserId: widget.currentUserId, currentUserName: widget.currentUserName)))),
                    IconButton(icon: const Icon(Icons.share, color: Color(0xFF00897B)), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelLinkPage(channelId: widget.channelId, channelName: _name, currentUserId: widget.currentUserId, currentUserName: widget.currentUserName)))),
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
            color: Colors.white, padding: const EdgeInsets.all(16),
            child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Insights for last 30 days', style: TextStyle(fontWeight: FontWeight.bold)),
              SizedBox(height: 6),
              Text('-- Accounts reached   |   -- Net follows'),
              Text('Insights are available after reaching 100 followers.', style: TextStyle(color: Colors.grey, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 8),
          Container(
            color: Colors.white,
            child: Column(
              children: [
                SwitchListTile(title: const Text('Notifications'), value: _notif, onChanged: (v) => setState(() => _notif = v)),
                const ListTile(leading: Icon(Icons.public), title: Text('Public channel'), subtitle: Text("What you share is visible to anyone, but your phone number isn't.")),
                if (_isOwner) ListTile(leading: const Icon(Icons.settings), title: const Text('Channel settings'), onTap: _openSettings),
                ListTile(leading: const Icon(Icons.warning_amber), title: const Text('Channel alerts'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: const Text('Channel alerts')), body: const Center(child: Text('No alerts. Your channel is visible to everyone!')))))),
                ListTile(leading: const CircleAvatar(backgroundColor: Color(0xFF25D366), child: Icon(Icons.person_add, color: Colors.white)), title: const Text('Invite followers'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelInvitePage(currentUserId: widget.currentUserId, title: 'Invite followers', infoText: 'Only contacts who have you in their address book will receive your invite.', buttonLabel: 'Send invites')))),
                if (_isOwner) ListTile(leading: const CircleAvatar(backgroundColor: Color(0xFF25D366), child: Icon(Icons.add, color: Colors.white)), title: const Text('Invite admins'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelInvitePage(currentUserId: widget.currentUserId, title: 'Invite admins', infoText: 'Admins can send updates, change the channel profile and see your phone number.', buttonLabel: 'Invite admins')))),
                ListTile(leading: const CircleAvatar(backgroundColor: Color(0xFF25D366), child: Icon(Icons.link, color: Colors.white)), title: const Text('Channel link'), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelLinkPage(channelId: widget.channelId, channelName: _name, currentUserId: widget.currentUserId, currentUserName: widget.currentUserName)))),
                ListTile(leading: const CircleAvatar(child: Icon(Icons.person)), title: Text(_isOwner ? 'You' : widget.ownerName), subtitle: const Text("You're not visible to followers"), trailing: const Chip(label: Text('Owner'))),
                if (_isOwner) ...[
                  ListTile(leading: const Icon(Icons.arrow_forward, color: Color(0xFF00897B)), title: const Text('Transfer ownership', style: TextStyle(color: Color(0xFF00897B))), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelInvitePage(currentUserId: widget.currentUserId, title: 'Transfer ownership', infoText: 'Select a contact to transfer ownership.', buttonLabel: 'Transfer')))),
                  ListTile(
                    leading: const Icon(Icons.delete, color: Colors.red),
                    title: const Text('Delete channel', style: TextStyle(color: Colors.red)),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DeleteChannelConfirmPage(channelId: widget.channelId, channelName: _name))),
                  ),
                ],
                ListTile(
                  leading: const Icon(Icons.thumb_down, color: Colors.red),
                  title: const Text('Report channel', style: TextStyle(color: Colors.red)),
                  onTap: _showReportDialog,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ChannelDetailScreen extends StatefulWidget {
  final String channelId, channelName, ownerId, ownerName, currentUserId, currentUserName;
  const ChannelDetailScreen({super.key, required this.channelId, required this.channelName, required this.ownerId, required this.ownerName, required this.currentUserId, required this.currentUserName});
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
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelInfoScreen(channelId: widget.channelId, channelName: widget.channelName, ownerId: widget.ownerId, ownerName: widget.ownerName, currentUserId: widget.currentUserId, currentUserName: widget.currentUserName))),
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

class UpdatesStoriesPage extends StatelessWidget {
  final String userId, userName;
  const UpdatesStoriesPage({super.key, required this.userId, required this.userName});

  Future<void> _postPhotoStory(BuildContext context) async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 45, maxWidth: 800);
    if (img == null) return;
    final b64 = base64Encode(await File(img.path).readAsBytes());
    await FirebaseFirestore.instance.collection('stories').add({'userId': userId, 'userName': userName, 'type': 'image', 'imageData': b64, 'audience': 'My contacts', 'createdAt': FieldValue.serverTimestamp()});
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
              return Column(
                children: snap.data!.docs.map((doc) {
                  final s = doc.data() as Map<String, dynamic>;
                  final isMe = s['userId'] == userId;
                  return ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFF00897B), child: Icon(Icons.person, color: Colors.white)),
                    title: Text(isMe ? 'My status' : (s['userName'] ?? 'User').toString()),
                    subtitle: Text((s['audience'] ?? 'My contacts').toString()),
                    trailing: isMe ? IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => doc.reference.delete()) : null,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(backgroundColor: Colors.black, appBar: AppBar(backgroundColor: Colors.black, iconTheme: const IconThemeData(color: Colors.white)), body: Center(child: s['imageData'] != null ? Image.memory(base64Decode(s['imageData'])) : Padding(padding: const EdgeInsets.all(24), child: Text((s['text'] ?? '').toString(), style: const TextStyle(color: Colors.white, fontSize: 22), textAlign: TextAlign.center)))))),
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
                  showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('Create Channel'), content: TextField(controller: c, decoration: const InputDecoration(hintText: 'Channel Name')), actions: [ElevatedButton(onPressed: () async { if (c.text.trim().isNotEmpty) { await FirebaseFirestore.instance.collection('channels').add({'name': c.text.trim(), 'owner': userName, 'ownerId': userId}); } if (ctx.mounted) Navigator.pop(ctx); }, child: const Text('Create'))]));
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
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChannelDetailScreen(channelId: d.id, channelName: (c['name'] ?? 'Channel').toString(), ownerId: (c['ownerId'] ?? '').toString(), ownerName: (c['owner'] ?? '').toString(), currentUserId: userId, currentUserName: userName))),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  final String currentUserId, friendId, friendName;
  const ChatScreen({super.key, required this.currentUserId, required this.friendId, required this.friendName});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  String get _room => ([widget.currentUserId, widget.friendId]..sort()).join('_');

  void _send() async {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    _ctrl.clear();
    await FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').add({'type': 'text', 'senderId': widget.currentUserId, 'text': t, 'timestamp': FieldValue.serverTimestamp()});
  }

  Future<void> _sendPhoto() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 35, maxWidth: 600);
    if (img == null) return;
    final b64 = base64Encode(await File(img.path).readAsBytes());
    await FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').add({'type': 'image', 'senderId': widget.currentUserId, 'imageData': b64, 'timestamp': FieldValue.serverTimestamp()});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      appBar: AppBar(backgroundColor: const Color(0xFF00695C), iconTheme: const IconThemeData(color: Colors.white), title: Text(widget.friendName, style: const TextStyle(color: Colors.white))),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').orderBy('timestamp').snapshots(),
              builder: (_, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snap.data!.docs;
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final d = docs[i], m = d.data() as Map<String, dynamic>;
                    final me = m['senderId'] == widget.currentUserId;
                    return GestureDetector(
                      onLongPress: me ? () => d.reference.delete() : null,
                      child: Align(
                        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4), padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: me ? const Color(0xFFDCF8C6) : Colors.white, borderRadius: BorderRadius.circular(14)),
                          child: m['type'] == 'image' && m['imageData'] != null ? Image.memory(base64Decode(m['imageData']), width: 200) : Text((m['text'] ?? '').toString()),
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

class SettingsScreen extends StatelessWidget {
  final String userId, userName;
  const SettingsScreen({super.key, required this.userId, required this.userName});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(userName)),
      body: ListView(children: [
        ValueListenableBuilder<bool>(valueListenable: darkModeNotifier, builder: (_, dark, __) => SwitchListTile(title: const Text('Dark Mode'), value: dark, onChanged: (v) async { darkModeNotifier.value = v; final p = await SharedPreferences.getInstance(); await p.setBool('darkMode', v); })),
        ListTile(leading: const Icon(Icons.logout, color: Colors.red), title: const Text('Logout', style: TextStyle(color: Colors.red)), onTap: () async { final p = await SharedPreferences.getInstance(); await p.clear(); if (!context.mounted) return; Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false); }),
      ]),
    );
  }
}
