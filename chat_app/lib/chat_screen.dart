import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';

class ChatScreen extends StatefulWidget {
  final String otherUserId;
  final String otherUsername;

  const ChatScreen({
    Key? key,
    required this.otherUserId,
    required this.otherUsername,
  }) : super(key: key);

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  String? _editingMessageId;
  bool _loadingImage = false;
  bool _localeInitialized = false;

  Map<String, dynamic>? _replyTo;
  bool _showActions = false;

  String? _audioUrlToPlay;
  FlutterSoundPlayer? _audioPlayer;
  bool _isPlaying = false;
  StreamSubscription? _playerSub;
  Duration _playerPosition = Duration.zero;
  Duration _playerDuration = Duration.zero;

  FlutterSoundRecorder? _recorder;
  bool _isRecording = false;
  String? _audioFilePath;
  bool _isUploadingAudio = false;

  StreamSubscription? _recorderSub;
  Duration _recDuration = Duration.zero;

  String get currentUserId => FirebaseAuth.instance.currentUser!.uid;

  String get chatId {
    final ids = [currentUserId, widget.otherUserId];
    ids.sort();
    return ids.join('_');
  }

  @override
  void initState() {
    super.initState();
    initializeDateFormatting('tr', null).then((_) {
      setState(() {
        _localeInitialized = true;
      });
    });
    _audioPlayer = FlutterSoundPlayer();
    _recorder = FlutterSoundRecorder();
    _audioPlayer!.openPlayer();
    _recorder!.openRecorder();
  }

  @override
  void dispose() {
    _playerSub?.cancel();
    _recorderSub?.cancel();
    _audioPlayer?.closePlayer();
    _recorder?.closeRecorder();
    super.dispose();
  }

  Future<void> _startVoiceRecording() async {
    var micStatus = await Permission.microphone.request();
    if (!micStatus.isGranted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Ses kaydı izni gerekli!")),
      );
      return;
    }

    Directory tempDir = await getTemporaryDirectory();
    String filePath = '${tempDir.path}/chat_record_${DateTime.now().millisecondsSinceEpoch}.aac';

    await _recorder!.startRecorder(
      toFile: filePath,
      codec: Codec.aacADTS,
      bitRate: 64000,
      sampleRate: 44100,
    );
    setState(() {
      _isRecording = true;
      _audioFilePath = filePath;
      _recDuration = Duration.zero;
    });

    _recorderSub?.cancel();
    _recorderSub = _recorder!.onProgress!.listen((event) {
      setState(() {
        _recDuration = event.duration;
      });
    });

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Ses Kaydı'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.mic, color: Colors.deepOrange, size: 44),
              const SizedBox(height: 12),
              Text('Kayıt süresi: ${_formatDuration(_recDuration)}', style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              const Text('Kayıt devam ediyor...'),
              const SizedBox(height: 18),
              ElevatedButton.icon(
                icon: const Icon(Icons.stop),
                label: const Text("Kaydı Bitir ve Gönder"),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepOrange,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _isRecording ? () async {
                  await _stopAndSendVoiceRecording();
                  Navigator.pop(context);
                } : null,
              ),
              TextButton(
                onPressed: () async {
                  await _recorder!.stopRecorder();
                  _recorderSub?.cancel();
                  setState(() {
                    _isRecording = false;
                  });
                  Navigator.pop(context);
                },
                child: const Text("İptal", style: TextStyle(color: Colors.black54)),
              ),
            ],
          ),
        ),
      ),
    );
    _recorderSub?.cancel();
    setState(() {
      _isRecording = false;
    });
  }

  Future<void> _stopAndSendVoiceRecording() async {
    if (!_isRecording) return;
    setState(() {
      _isRecording = false;
      _isUploadingAudio = true;
    });

    final path = await _recorder!.stopRecorder();
    _recorderSub?.cancel();
    if (path == null) {
      setState(() => _isUploadingAudio = false);
      return;
    }
    try {
      final file = File(path);
      final fileName = 'audio_${DateTime.now().millisecondsSinceEpoch}_${currentUserId}.aac';
      final ref = FirebaseStorage.instance.ref().child('chat_audio/$chatId/$fileName');
      await ref.putFile(file);
      final url = await ref.getDownloadURL();

      await _sendMessage(audioUrl: url);

      setState(() {
        _audioFilePath = null;
        _isUploadingAudio = false;
      });
    } catch (e) {
      setState(() {
        _isUploadingAudio = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Ses kaydı yüklenemedi!"))
      );
    }
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: source, imageQuality: 70, maxWidth: 800);
      if (picked == null) return;
      setState(() => _loadingImage = true);

      final file = File(picked.path);
      final fileName = '${DateTime.now().millisecondsSinceEpoch}_${currentUserId}.jpg';
      final ref = FirebaseStorage.instance.ref().child('chat_images/$chatId/$fileName');
      await ref.putFile(file);
      final url = await ref.getDownloadURL();
      await _sendMessage(imageUrl: url);

      setState(() => _loadingImage = false);
    } catch (e) {
      setState(() => _loadingImage = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Resim yüklenemedi!")));
    }
  }

  void _startEditMessage(String messageId, String oldText) {
    setState(() {
      _editingMessageId = messageId;
      _messageController.text = oldText;
      _replyTo = null;
    });
  }

  void _cancelEdit() {
    setState(() {
      _editingMessageId = null;
      _messageController.clear();
    });
  }

  Future<void> _deleteMessage(String messageId, {String? imageUrl}) async {
    await FirebaseFirestore.instance
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .doc(messageId)
        .delete();

    if (imageUrl != null && imageUrl.isNotEmpty) {
      try {
        await FirebaseStorage.instance.refFromURL(imageUrl).delete();
      } catch (_) {}
    }
  }

  Future<void> _deleteAllMessages() async {
    final messagesSnapshot = await FirebaseFirestore.instance
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .get();

    for (final doc in messagesSnapshot.docs) {
      final data = doc.data();
      final imageUrl = data['imageUrl'];
      if (imageUrl != null && imageUrl.isNotEmpty) {
        try {
          await FirebaseStorage.instance.refFromURL(imageUrl).delete();
        } catch (_) {}
      }
      await doc.reference.delete();
    }
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Tüm mesajlar silindi.")));
  }

  bool isURL(String text) {
    final urlPattern = r'^(https?:\/\/[^\s]+)$';
    return RegExp(urlPattern, caseSensitive: false).hasMatch(text.trim());
  }

  Widget _buildReplyPreview(Map<String, dynamic>? replyTo) {
    if (replyTo == null) return SizedBox.shrink();
    final isImg = (replyTo['imageUrl'] ?? '').toString().isNotEmpty;
    final txt = (replyTo['text'] ?? '').toString();
    return Container(
      width: double.infinity,
      margin: EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.grey[200],
        border: Border(left: BorderSide(color: Color(0xff2575fc), width: 4)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          isImg
              ? Icon(Icons.image, color: Color(0xff2575fc))
              : Icon(Icons.reply, color: Color(0xff2575fc)),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              isImg
                  ? "[Resim]" + (txt.isNotEmpty ? " $txt" : "")
                  : txt,
              style: TextStyle(color: Color(0xff22306b), fontWeight: FontWeight.w500),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 20),
            onPressed: () => setState(() => _replyTo = null),
          )
        ],
      ),
    );
  }

  Future<void> _sendMessage({String? imageUrl, String? audioUrl}) async {
    String text = _messageController.text.trim();
    if ((text.isEmpty && imageUrl == null && audioUrl == null) || _loadingImage) return;

    if (_editingMessageId != null) {
      await FirebaseFirestore.instance
          .collection('chats')
          .doc(chatId)
          .collection('messages')
          .doc(_editingMessageId)
          .update({
        'text': text,
        'edited': true,
        'timestamp': FieldValue.serverTimestamp(),
      });
      setState(() {
        _editingMessageId = null;
        _messageController.clear();
        _replyTo = null;
      });
      return;
    }

    await FirebaseFirestore.instance
        .collection('chats')
        .doc(chatId)
        .collection('messages')
        .add({
      'senderId': currentUserId,
      'text': text,
      'imageUrl': imageUrl ?? '',
      'audioUrl': audioUrl ?? '',
      'edited': false,
      'timestamp': FieldValue.serverTimestamp(),
      if (_replyTo != null) 'replyTo': _replyTo,
    });

    setState(() {
      _messageController.clear();
      _replyTo = null;
    });
  }

  Widget _buildAudioPlayer(String url) {
    bool isCurrent = _audioUrlToPlay == url && _isPlaying;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: Icon(isCurrent ? Icons.pause : Icons.play_arrow, color: Colors.deepOrange, size: 30),
          onPressed: () async {
            if (isCurrent) {
              await _audioPlayer!.pausePlayer();
              _playerSub?.cancel();
              setState(() {
                _isPlaying = false;
              });
            } else {
              setState(() {
                _audioUrlToPlay = url;
                _isPlaying = true;
                _playerPosition = Duration.zero;
                _playerDuration = Duration.zero;
              });

              _playerSub?.cancel();
              _playerSub = _audioPlayer!.onProgress!.listen((event) {
                setState(() {
                  _playerPosition = event.position;
                  _playerDuration = event.duration;
                });
              });

              await _audioPlayer!.startPlayer(
                fromURI: url,
                codec: Codec.aacADTS,
                whenFinished: () {
                  _playerSub?.cancel();
                  setState(() {
                    _isPlaying = false;
                    _playerPosition = Duration.zero;
                  });
                }
              );
            }
          },
        ),
        Padding(
          padding: const EdgeInsets.only(left: 4, right: 10),
          child: Text(
            '${_formatDuration(_playerPosition)} / ${_formatDuration(_playerDuration)}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xff22306b)),
          ),
        ),
        const Text("Sesli mesaj", style: TextStyle(fontWeight: FontWeight.w500, color: Color(0xff22306b))),
      ],
    );
  }

  String _formatDuration(Duration? d) {
    if (d == null) return "00:00";
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final min = twoDigits(d.inMinutes.remainder(60));
    final sec = twoDigits(d.inSeconds.remainder(60));
    return "$min:$sec";
  }

  Widget _buildMessageBubble(Map<String, dynamic> msg, bool isMe, bool showAvatar, String? msgId) {
    final Timestamp? timestamp = msg['timestamp'];
    String timeString = '';
    if (timestamp != null && _localeInitialized) {
      DateTime date = timestamp.toDate();
      timeString = DateFormat('d MMM HH:mm', 'tr').format(date);
    }

    final bool isEdited = msg['edited'] == true;
    final String? imageUrl = (msg['imageUrl'] ?? '').isNotEmpty ? msg['imageUrl'] : null;
    final String? audioUrl = (msg['audioUrl'] ?? '').isNotEmpty ? msg['audioUrl'] : null;
    final Map<String, dynamic>? replyTo = msg['replyTo'];

    Widget bubbleContent = Column(
      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        if (replyTo != null)
          Container(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            margin: EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              color: isMe ? Color(0xff9bc7ff) : Colors.grey[300],
              border: Border(left: BorderSide(color: Color(0xff2575fc), width: 4)),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Row(
              children: [
                (replyTo['imageUrl'] ?? '').toString().isNotEmpty
                    ? Icon(Icons.image, color: Color(0xff2575fc))
                    : Icon(Icons.reply, color: Color(0xff2575fc)),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    (replyTo['imageUrl'] ?? '').toString().isNotEmpty
                        ? "[Resim]" + ((replyTo['text'] ?? '').toString().isNotEmpty ? " ${(replyTo['text'])}" : "")
                        : (replyTo['text'] ?? '').toString(),
                    style: TextStyle(fontWeight: FontWeight.w500, color: Color(0xff22306b)),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        if (imageUrl != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.network(
              imageUrl,
              width: 180,
              height: 180,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, loadingProgress) =>
                  loadingProgress == null
                      ? child
                      : Container(
                          width: 180,
                          height: 180,
                          alignment: Alignment.center,
                          child: const CircularProgressIndicator(strokeWidth: 2),
                        ),
              errorBuilder: (_, __, ___) => Container(
                width: 180,
                height: 180,
                color: Colors.grey[300],
                child: const Icon(Icons.broken_image),
              ),
            ),
          ),
        if (audioUrl != null)
          Padding(
            padding: EdgeInsets.only(top: imageUrl != null ? 8 : 0),
            child: _buildAudioPlayer(audioUrl),
          ),
        if ((msg['text'] ?? '').isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: (imageUrl != null || audioUrl != null) ? 8 : 0),
            child: isURL(msg['text'])
                ? InkWell(
                    child: Text(
                      msg['text'],
                      style: const TextStyle(
                        color: Colors.blue,
                        decoration: TextDecoration.underline,
                        fontSize: 16,
                      ),
                    ),
                    onTap: () async {
                      final uri = Uri.parse(msg['text']);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text("Bağlantı açılamadı!")),
                        );
                      }
                    },
                  )
                : Text(
                    msg['text'],
                    style: TextStyle(
                      color: isMe ? Colors.white : const Color(0xff22306b),
                      fontSize: 16,
                    ),
                  ),
          ),
        const SizedBox(height: 5),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              timeString,
              style: TextStyle(
                color: isMe ? Colors.white70 : Colors.black38,
                fontSize: 11,
              ),
            ),
            if (isEdited)
              Text("  (düzenlendi)",
                  style: TextStyle(
                    color: isMe ? Colors.white60 : Colors.black38,
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                  )),
          ],
        ),
      ],
    );

    return Slidable(
      key: Key(msgId ?? ""),
      startActionPane: ActionPane(
        motion: const StretchMotion(),
        extentRatio: 0.25,
        children: [
          SlidableAction(
            onPressed: (_) {
              setState(() {
                _replyTo = {
                  "text": (msg['text'] ?? '').toString(),
                  "imageUrl": (msg['imageUrl'] ?? '').toString(),
                };
              });
            },
            backgroundColor: Color(0xff2575fc),
            foregroundColor: Colors.white,
            icon: Icons.reply,
            label: 'Yanıtla',
          ),
        ],
      ),
      child: GestureDetector(
        onLongPress: isMe && _editingMessageId == null
            ? () {
                showModalBottomSheet(
                  context: context,
                  builder: (context) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if ((msg['text'] ?? '').isNotEmpty)
                          ListTile(
                            leading: const Icon(Icons.copy),
                            title: const Text('Kopyala'),
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: msg['text']));
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text("Mesaj kopyalandı!")),
                              );
                            },
                          ),
                        if ((msg['text'] ?? '').isNotEmpty)
                          ListTile(
                            leading: const Icon(Icons.edit),
                            title: const Text('Düzenle'),
                            onTap: () {
                              Navigator.pop(context);
                              _startEditMessage(msgId!, msg['text'] ?? '');
                            },
                          ),
                        ListTile(
                          leading: const Icon(Icons.delete, color: Colors.red),
                          title: const Text('Sil', style: TextStyle(color: Colors.red)),
                          onTap: () async {
                            Navigator.pop(context);
                            await _deleteMessage(msgId!, imageUrl: imageUrl);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              }
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
          children: [
            if (!isMe && showAvatar)
              Padding(
                padding: const EdgeInsets.only(right: 8.0, left: 4.0, bottom: 2),
                child: CircleAvatar(
                  backgroundColor: const Color(0xff6a11cb),
                  radius: 16,
                  child: Text(
                    widget.otherUsername.isNotEmpty
                        ? widget.otherUsername[0].toUpperCase()
                        : '?',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            Flexible(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 6),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: isMe ? const Color(0xff6a11cb) : const Color(0xffdde6fd),
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(20),
                    topRight: const Radius.circular(20),
                    bottomLeft: Radius.circular(isMe ? 20 : 4),
                    bottomRight: Radius.circular(isMe ? 4 : 20),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 5,
                      offset: Offset(0, 2),
                    )
                  ],
                ),
                child: bubbleContent,
              ),
            ),
            if (isMe && showAvatar)
              Padding(
                padding: const EdgeInsets.only(left: 8.0, right: 4.0, bottom: 2),
                child: CircleAvatar(
                  backgroundColor: const Color(0xff2575fc),
                  radius: 16,
                  child: const Icon(Icons.person, color: Colors.white, size: 18),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FB),
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: const Color(0xff6a11cb),
              child: Text(
                widget.otherUsername.isNotEmpty
                    ? widget.otherUsername[0].toUpperCase()
                    : '?',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 10),
            Text(widget.otherUsername),
          ],
        ),
        elevation: 1.5,
        backgroundColor: const Color(0xff2575fc),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: "Tüm mesajları sil",
            icon: const Icon(Icons.delete_forever_rounded, color: Colors.white),
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text("Sohbeti Temizle"),
                  content: const Text("Tüm mesajları silmek istediğine emin misin?"),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("İptal")),
                    ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text("Tümünü Sil")),
                  ],
                ),
              );
              if (confirmed == true) await _deleteAllMessages();
            },
          )
        ],
      ),
      body: !_localeInitialized
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: StreamBuilder<QuerySnapshot>(
                    stream: FirebaseFirestore.instance
                        .collection('chats')
                        .doc(chatId)
                        .collection('messages')
                        .orderBy('timestamp', descending: false)
                        .snapshots(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final docs = snapshot.data?.docs ?? [];
                      if (docs.isEmpty) {
                        return const Center(child: Text("Hiç mesaj yok. İlk mesajı sen gönder!"));
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        itemCount: docs.length,
                        itemBuilder: (context, index) {
                          final msg = docs[index].data() as Map<String, dynamic>;
                          final isMe = msg['senderId'] == currentUserId;
                          final msgId = docs[index].id;
                          bool showAvatar = true;
                          if (index > 0) {
                            final prev = docs[index - 1].data() as Map<String, dynamic>;
                            if (prev['senderId'] == msg['senderId']) showAvatar = false;
                          }
                          return _buildMessageBubble(msg, isMe, showAvatar, msgId);
                        },
                      );
                    },
                  ),
                ),
                if (_editingMessageId != null)
                  Container(
                    color: Colors.yellow[100],
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            "Mesajı düzenliyorsun",
                            style: TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: _cancelEdit,
                        ),
                      ],
                    ),
                  ),
                if (_replyTo != null) _buildReplyPreview(_replyTo),
                if (_isUploadingAudio)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 10),
                        Text("Ses kaydı gönderiliyor...", style: TextStyle(color: Colors.deepOrange)),
                      ],
                    ),
                  ),
                SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedSwitcher(
                        duration: Duration(milliseconds: 170),
                        child: _showActions
                            ? Container(
                                key: ValueKey('actions'),
                                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                                margin: const EdgeInsets.only(bottom: 6),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black12,
                                      blurRadius: 12,
                                      offset: Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    IconButton(
                                      tooltip: "Galeri",
                                      icon: Icon(Icons.photo, color: Color(0xff2575fc), size: 32),
                                      onPressed: () {
                                        setState(() => _showActions = false);
                                        _pickAndSendImage(ImageSource.gallery);
                                      },
                                    ),
                                    const SizedBox(width: 18),
                                    IconButton(
                                      tooltip: "Ses Kaydı",
                                      icon: Icon(Icons.mic, color: Colors.deepOrange, size: 32),
                                      onPressed: () {
                                        setState(() => _showActions = false);
                                        _startVoiceRecording();
                                      },
                                    ),
                                  ],
                                ),
                              )
                            : SizedBox(key: ValueKey('empty'), height: 0),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: () => setState(() => _showActions = !_showActions),
                              child: AnimatedContainer(
                                duration: Duration(milliseconds: 200),
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _showActions
                                      ? Color(0xffdde6fd)
                                      : Colors.white,
                                  boxShadow: [
                                    if (_showActions)
                                      BoxShadow(
                                        color: Color(0xff2575fc).withOpacity(0.09),
                                        blurRadius: 7,
                                        offset: Offset(0, 2),
                                      ),
                                  ],
                                ),
                                child: Icon(
                                  _showActions ? Icons.close : Icons.add,
                                  color: Color(0xff2575fc),
                                  size: 30,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _messageController,
                                decoration: InputDecoration(
                                  hintText: _editingMessageId != null
                                      ? "Mesajı düzenle..."
                                      : "Mesaj yaz...",
                                  fillColor: Colors.white,
                                  filled: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(22),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                onSubmitted: (_) => _sendMessage(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (_loadingImage)
                              const Padding(
                                padding: EdgeInsets.only(right: 16),
                                child: SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              ),
                            if (!_loadingImage)
                              Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: [Color(0xff6a11cb), Color(0xff2575fc)],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                ),
                                child: IconButton(
                                  icon: const Icon(Icons.send, color: Colors.white),
                                  onPressed: _sendMessage,
                                ),
                              )
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              ],
            ),
    );
  }
}
