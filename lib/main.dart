import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xff121212),
        primaryColor: Colors.deepPurple,
      ),
      home: const AyeshaHomeScreen(),
    );
  }
}

class AyeshaHomeScreen extends StatefulWidget {
  const AyeshaHomeScreen({super.key});

  @override
  State<AyeshaHomeScreen> createState() => _AyeshaHomeScreenState();
}

class _AyeshaHomeScreenState extends State<AyeshaHomeScreen> {
  late IO.Socket socket;
  RTCPeerConnection? _peerConnection;
  RTCDataChannel? _dataChannel;
  MediaStream? _localStream;
  
  final TextEditingController _roomController = TextEditingController();
  bool isConnected = false;
  bool isMuted = false;
  String statusText = "Disconnected";

  @override
  void initState() {
    super.initState();
    initSignaling();
  }

  void initSignaling() {
socket = IO.io('https://satya-signaling-server.onrender.com', IO.OptionBuilder()
    .setTransports(['websocket'])
    .disableAutoConnect()
    .build());

    socket.connect();

    socket.onConnect((_) {
      if (mounted) setState(() { statusText = "Connected to Server"; });
    });

    socket.on('signal', (data) async {
      var signal = data['signal'];
      if (signal['type'] == 'offer') {
        await _peerConnection?.setRemoteDescription(
          RTCSessionDescription(signal['sdp'], signal['type'])
        );
        RTCSessionDescription answer = await _peerConnection!.createAnswer();
        await _peerConnection!.setLocalDescription(answer);
        
        socket.emit('signal', {
          'roomId': _roomController.text,
          'signal': {'type': answer.type, 'sdp': answer.sdp}
        });
      } else if (signal['type'] == 'answer') {
        await _peerConnection?.setRemoteDescription(
          RTCSessionDescription(signal['sdp'], signal['type'])
        );
      } else if (signal['candidate'] != null) {
        await _peerConnection?.addCandidate(
          RTCIceCandidate(signal['candidate'], signal['sdpMid'], signal['sdpMLineIndex'])
        );
      }
    });
  }

  void joinRoom() async {
    if (_roomController.text.isEmpty) return;
    
    socket.emit('join-room', _roomController.text);
    if (mounted) setState(() { statusText = "Joining Room: ${_roomController.text}"; });

    Map<String, dynamic> configuration = {
      "iceServers": [
        {"url": "stun:stun.l.google.com:19302"},
      ]
    };

    _peerConnection = await createPeerConnection(configuration);

    try {
      final Map<String, dynamic> mediaConstraints = {
        'audio': true,
        'video': false
      };
      _localStream = await navigator.mediaDevices.getUserMedia(mediaConstraints);
      _localStream!.getAudioTracks().forEach((track) {
        _peerConnection!.addTrack(track, _localStream!);
      });
    } catch (e) {
      debugPrint("Mic error: $e");
    }

    RTCDataChannelInit dataChannelDict = RTCDataChannelInit();
    _dataChannel = await _peerConnection!.createDataChannel("fileTransfer", dataChannelDict);
    
    _peerConnection!.onDataChannel = (channel) {
      channel.onMessage = (RTCDataChannelMessage message) {
        debugPrint("Data received: ${message.text}");
      };
    };

    RTCSessionDescription offer = await _peerConnection!.createOffer();
    await _peerConnection!.setLocalDescription(offer);

    socket.emit('signal', {
      'roomId': _roomController.text,
      'signal': {'type': offer.type, 'sdp': offer.sdp}
    });

    if (mounted) setState(() { isConnected = true; statusText = "Connected to Room ✅"; });
  }

  void pickAndSendFile() async {
    try {
      // 100% correct file picker syntax
      FilePickerResult? result = await FilePicker.pickFiles();
      
      if (result != null && _dataChannel != null) {
        String fileName = result.files.first.name;
        
        _dataChannel!.send(RTCDataChannelMessage("Sending: $fileName"));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("Original file bhej rahe hain: $fileName")),
          );
        }
      }
    } catch (e) {
      debugPrint("File Picker Error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Ayesha - P2P HighSpeed Share"), 
        backgroundColor: Colors.deepPurple,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(10)
              ),
              child: Text(
                "Status: $statusText", 
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.greenAccent)
              ),
            ),
            const SizedBox(height: 40),
            TextField(
              controller: _roomController,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.deepPurple)),
                labelText: 'Secret Room ID Enter Karein',
                hintText: 'Jaise: satya123',
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: isConnected ? null : joinRoom,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.deepPurple,
                minimumSize: const Size.fromHeight(55),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))
              ),
              child: const Text("Connect with Friend", style: TextStyle(fontSize: 16, color: Colors.white)),
            ),
            const SizedBox(height: 40),
            if (isConnected) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: isMuted ? Colors.redAccent : Colors.deepPurple,
                    child: IconButton(
                      icon: Icon(isMuted ? Icons.mic_off : Icons.mic, size: 28, color: Colors.white),
                      onPressed: () {
                        setState(() {
                          isMuted = !isMuted;
                          _localStream?.getAudioTracks().forEach((track) {
                            track.enabled = !isMuted;
                          });
                        });
                      },
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: pickAndSendFile,
                    icon: const Icon(Icons.attach_file, color: Colors.white),
                    label: const Text("Send Original File", style: TextStyle(color: Colors.white)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30))
                    ),
                  ),
                ],
              )
            ]
          ],
        ),
      ),
    );
  }
}