import 'package:flutter/material.dart';
import 'call_screen.dart';

void main() {
  runApp(const VexaApp());
}

class VexaApp extends StatelessWidget {
  const VexaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'VEXA',
      theme: ThemeData(
        primaryColor: const Color(0xFF008069),
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF008069)),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _startCall(BuildContext context, bool isVideo) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CallScreen(
          channelName: "vexa_room_1",
          userName: "ملګری",
          isVideoCall: isVideo,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: const Color(0xFF008069),
          foregroundColor: Colors.white,
          title: const Text('VEXA', style: TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              icon: const Icon(Icons.videocam),
              tooltip: 'ویډیو کال',
              onPressed: () => _startCall(context, true),
            ),
            IconButton(
              icon: const Icon(Icons.call),
              tooltip: 'اډیو کال',
              onPressed: () => _startCall(context, false),
            ),
          ],
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: 'CHATS'),
              Tab(text: 'STATUS'),
              Tab(text: 'CALLS'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            const Center(child: Text('دلته ستاسو چټونه ښکاري')),
            const Center(child: Text('دلته سټېټسونه ښکاري')),
            ListView(
              children: [
                ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF008069),
                    child: Icon(Icons.person, color: Colors.white),
                  ),
                  title: const Text('ازمایښتي زنګ (Test Call)'),
                  subtitle: const Text('د ویډیو یا اډیو کال لپاره کلیک وکړئ'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.call, color: Color(0xFF008069)),
                        onPressed: () => _startCall(context, false),
                      ),
                      IconButton(
                        icon: const Icon(Icons.videocam, color: Color(0xFF008069)),
                        onPressed: () => _startCall(context, true),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
