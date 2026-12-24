import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';

const String agoraAppId = '669e142954e44b03951827415624d513';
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
  bool _showArchived = false, _callOpen = false;
  List<String> _saved = [], _favs = [], _arch = [];
  StreamSubscription? _callSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setOnline(true);
    _loadLists();
    _listenCalls();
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

  void _listenCalls() {
    _callSub = FirebaseFirestore.instance.collection('calls').where('receiverId', isEqualTo: widget.currentUserId).where('status', isEqualTo: 'ringing').snapshots().listen((snap) {
      if (snap.docs.isNotEmpty && !_callOpen && mounted) {
        final d = snap.docs.first;
        _callOpen = true;
        Navigator.push(context, MaterialPageRoute(builder: (_) => AgoraCallScreen(
          callId: d.id, peerName: d['callerName'] ?? 'VEXA User', isVideo: d['isVideo'] ?? false, isCaller: false, peerOnline: true,
        ))).then((_) => _callOpen = false);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _callSub?.cancel();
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
                          sub = lm['deleted'] == true ? '🚫 Message deleted' : (lm['text'] ?? 'Photo');
                          if (lm['senderId'] == widget.currentUserId && lm['deleted'] != true) {
                            final st = lm['status'] ?? (online ? 'delivered' : 'sent');
                            tick = Icon(st == 'sent' ? Icons.done : Icons.done_all, size: 17, color: st == 'read' ? const Color(0xFF00A884) : Colors.grey);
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
      const Center(child: Text('Updates & 24h Stories')),
      const Center(child: Text('Communities & Groups')),
      const Center(child: Text('VEXA Real-Time Calls')),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isDark ? Colors.grey.shade900 : Colors.white,
        title: const Text('VEXA', style: TextStyle(color: Color(0xFF00897B), fontWeight: FontWeight.bold, fontSize: 24)),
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

class ChatScreen extends StatefulWidget {
  final String currentUserId, currentUserName, friendId, friendName;
  final bool isOnline;
  const ChatScreen({super.key, required this.currentUserId, required this.currentUserName, required this.friendId, required this.friendName, required this.isOnline});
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

  Future<void> _startCall(bool video) async {
    final doc = FirebaseFirestore.instance.collection('calls').doc();
    await doc.set({'callerId': widget.currentUserId, 'callerName': widget.currentUserName, 'receiverId': widget.friendId, 'isVideo': video, 'status': 'ringing'});
    if (!mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => AgoraCallScreen(
      callId: doc.id, peerName: widget.friendName, isVideo: video, isCaller: true, peerOnline: widget.isOnline,
    )));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      appBar: AppBar(
        backgroundColor: const Color(0xFF00695C),
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(widget.friendName, style: const TextStyle(color: Colors.white)),
        actions: [
          IconButton(icon: const Icon(Icons.videocam, color: Colors.white), onPressed: () => _startCall(true)),
          IconButton(icon: const Icon(Icons.call, color: Colors.white), onPressed: () => _startCall(false)),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance.collection('chats').doc(_room).collection('messages').orderBy('timestamp').snapshots(),
              builder: (_, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snap.data!.docs;
                for (var d in docs) {
                  final m = d.data() as Map<String, dynamic>;
                  if (m['senderId'] != widget.currentUserId && m['status'] != 'read') d.reference.update({'status': 'read'});
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final d = docs[i], m = d.data() as Map<String, dynamic>;
                    final me = m['senderId'] == widget.currentUserId, del = m['deleted'] == true;
                    return GestureDetector(
                      onLongPress: me ? () => d.reference.update({'deleted': true, 'text': '🚫 This message was deleted'}) : null,
                      child: Align(
                        alignment: me ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4), padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: me ? const Color(0xFFDCF8C6) : Colors.white, borderRadius: BorderRadius.circular(14)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (!del && m['type'] == 'image' && m['imageData'] != null)
                                Image.memory(base64Decode(m['imageData']), width: 200)
                              else
                                Text(del ? '🚫 This message was deleted' : (m['text'] ?? ''), style: TextStyle(color: del ? Colors.grey : Colors.black87, fontSize: 16)),
                              if (me && !del) Icon(m['status'] == 'sent' ? Icons.done : Icons.done_all, size: 15, color: m['status'] == 'read' ? const Color(0xFF00A884) : Colors.grey),
                            ],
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
            child: Row(
              children: [
                IconButton(icon: const Icon(Icons.photo, color: Color(0xFF00796B)), onPressed: _sendPhoto),
                Expanded(child: TextField(controller: _ctrl, decoration: const InputDecoration(hintText: 'Message...', border: InputBorder.none))),
                IconButton(icon: const Icon(Icons.send, color: Color(0xFF00796B)), onPressed: _send),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class AgoraCallScreen extends StatefulWidget {
  final String callId, peerName;
  final bool isVideo, isCaller, peerOnline;
  const AgoraCallScreen({super.key, required this.callId, required this.peerName, required this.isVideo, required this.isCaller, required this.peerOnline});
  @override
  State<AgoraCallScreen> createState() => _AgoraCallScreenState();
}

class _AgoraCallScreenState extends State<AgoraCallScreen> {
  late RtcEngine _engine;
  int? _remoteUid;
  bool _localJoined = false, _accepted = false, _muted = false, _speaker = true;
  String _status = 'Calling...';
  int _sec = 0;
  Timer? _timer;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _accepted = widget.isCaller;
    _status = widget.isCaller ? (widget.peerOnline ? 'Ringing...' : 'Calling (Offline)...') : (widget.isVideo ? 'Incoming Video Call...' : 'Incoming Voice Call...');
    if (!widget.isCaller) {
      FlutterRingtonePlayer().playRingtone();
    }
    _initAgora();
    _sub = FirebaseFirestore.instance.collection('calls').doc(widget.callId).snapshots().listen((s) {
      final d = s.data();
      if (d == null) return;
      if (d['status'] == 'accepted' && _timer == null) {
        FlutterRingtonePlayer().stop();
        setState(() { _accepted = true; _status = '00:00'; });
        _timer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!mounted) return;
          setState(() {
            _sec++;
            _status = '${(_sec ~/ 60).toString().padLeft(2, '0')}:${(_sec % 60).toString().padLeft(2, '0')}';
          });
        });
      }
      if (d['status'] == 'ended') _hangup(updateDb: false);
    });
  }

  Future<void> _initAgora() async {
    await [Permission.microphone, if (widget.isVideo) Permission.camera].request();
    _engine = createAgoraRtcEngine();
    await _engine.initialize(const RtcEngineContext(appId: agoraAppId, channelProfile: ChannelProfileType.channelProfileCommunication));
    _engine.registerEventHandler(RtcEngineEventHandler(
      onJoinChannelSuccess: (_, __) => setState(() => _localJoined = true),
      onUserJoined: (_, uid, __) => setState(() => _remoteUid = uid),
      onUserOffline: (_, __, ___) => setState(() => _remoteUid = null),
    ));
    if (widget.isVideo) {
      await _engine.enableVideo();
      await _engine.startPreview();
    } else {
      await _engine.enableAudio();
    }
    await _engine.joinChannel(token: '', channelId: widget.callId, uid: 0, options: const ChannelMediaOptions());
  }

  Future<void> _hangup({bool updateDb = true}) async {
    FlutterRingtonePlayer().stop();
    if (updateDb) {
      try { await FirebaseFirestore.instance.collection('calls').doc(widget.callId).update({'status': 'ended'}); } catch (_) {}
    }
    _timer?.cancel();
    _sub?.cancel();
    await _engine.leaveChannel();
    await _engine.release();
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    FlutterRingtonePlayer().stop();
    _timer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF004D40),
      body: Stack(
        children: [
          if (widget.isVideo && _remoteUid != null)
            Positioned.fill(child: AgoraVideoView(controller: VideoViewController.remote(rtcEngine: _engine, canvas: VideoCanvas(uid: _remoteUid), connection: RtcConnection(channelId: widget.callId)))),
          if (widget.isVideo && _localJoined)
            Positioned(top: 40, right: 16, width: 110, height: 150, child: ClipRRect(borderRadius: BorderRadius.circular(12), child: AgoraVideoView(controller: VideoViewController(rtcEngine: _engine, canvas: const VideoCanvas(uid: 0))))),
          Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                Column(children: [
                  if (!widget.isVideo || _remoteUid == null)
                    CircleAvatar(radius: 45, backgroundColor: Colors.white24, child: Text(widget.peerName[0].toUpperCase(), style: const TextStyle(fontSize: 36, color: Colors.white))),
                  const SizedBox(height: 12),
                  Text(widget.peerName, style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Text(_status, style: const TextStyle(color: Colors.white70, fontSize: 16)),
                ]),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (!_accepted && !widget.isCaller)
                      FloatingActionButton(
                        backgroundColor: const Color(0xFF25D366),
                        onPressed: () {
                          FlutterRingtonePlayer().stop();
                          FirebaseFirestore.instance.collection('calls').doc(widget.callId).update({'status': 'accepted'});
                        },
                        child: const Icon(Icons.call, color: Colors.white),
                      )
                    else
                      CircleAvatar(
                        radius: 26, backgroundColor: _muted ? Colors.white : Colors.white24,
                        child: IconButton(
                          icon: Icon(_muted ? Icons.mic_off : Icons.mic, color: _muted ? Colors.black : Colors.white),
                          onPressed: () {
                            setState(() => _muted = !_muted);
                            _engine.muteLocalAudioStream(_muted);
                          },
                        ),
                      ),
                    FloatingActionButton(backgroundColor: Colors.red, onPressed: () => _hangup(updateDb: true), child: const Icon(Icons.call_end, color: Colors.white)),
                    if (_accepted || widget.isCaller)
                      CircleAvatar(
                        radius: 26, backgroundColor: _speaker ? Colors.white : Colors.white24,
                        child: IconButton(
                          icon: Icon(_speaker ? Icons.volume_up : Icons.volume_off, color: _speaker ? Colors.black : Colors.white),
                          onPressed: () {
                            setState(() => _speaker = !_speaker);
                            _engine.setEnableSpeakerphone(_speaker);
                          },
                        ),
                      ),
                  ],
                ),
              ],
            ),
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
      body: ListView(
        children: [
          const SizedBox(height: 16),
          Center(child: GestureDetector(onTap: _pick, child: CircleAvatar(radius: 46, backgroundImage: _photo != null ? MemoryImage(base64Decode(_photo!)) : null, child: _photo == null ? const Icon(Icons.camera_alt, size: 32) : null))),
          const SizedBox(height: 12),
          SwitchListTile(title: const Text('Privacy: Hide my number/Gmail'), value: _hide, onChanged: (v) async { setState(() => _hide = v); await FirebaseFirestore.instance.collection('users').doc(widget.userId).update({'hideContact': v}); }),
          ValueListenableBuilder<bool>(valueListenable: darkModeNotifier, builder: (_, dark, __) => SwitchListTile(title: const Text('Dark Mode'), value: dark, onChanged: (v) async { darkModeNotifier.value = v; final p = await SharedPreferences.getInstance(); await p.setBool('darkMode', v); })),
          ListTile(leading: const Icon(Icons.logout, color: Colors.red), title: const Text('Logout', style: TextStyle(color: Colors.red)), onTap: () async { final p = await SharedPreferences.getInstance(); await p.clear(); if (!mounted) return; Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false); }),
        ],
      ),
    );
  }
}
