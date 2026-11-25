import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../Models/CompanyChat_Model.dart';
import '../../Models/LoginDataModel.dart';
import '../../application/globalVariables.dart';
import '../../application/permission_manager.dart';
import '../../db/shared_pref.dart';
import '../../network/apis.dart';
import '../../utils/AppBrandAppBar.dart';
import '../../utils/CompanyChatPoller.dart';
import 'wa_chat_theme.dart';

/// Hilo de chat estilo WhatsApp (enviados derecha / recibidos izquierda).
class CompanyChatThreadScreen extends StatefulWidget {
  final int conversationId;
  final String title;

  const CompanyChatThreadScreen({
    super.key,
    required this.conversationId,
    required this.title,
  });

  @override
  State<CompanyChatThreadScreen> createState() =>
      _CompanyChatThreadScreenState();
}

class _CompanyChatThreadScreenState extends State<CompanyChatThreadScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();
  final AudioPlayer _player = AudioPlayer();
  final FocusNode _focusNode = FocusNode();

  List<CompanyChatMessage> _messages = [];
  bool _isLoading = true;
  bool _sending = false;
  String? _error;
  Timer? _pollTimer;
  int? _playingAttachmentId;
  final Map<int, Uint8List> _attachmentCache = {};

  int _currentUserId = 0;
  String? _currentUserName;
  String? _currentUserEmail;

  @override
  void initState() {
    super.initState();
    _resolveCurrentUser();
    _load(markRead: true);
    _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
      if (mounted && !_sending) {
        _load(silent: true, markRead: true);
      }
    });
    CompanyChatPoller.instance.refreshTick.addListener(_onPollerRefresh);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    CompanyChatPoller.instance.refreshTick.removeListener(_onPollerRefresh);
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    _player.dispose();
    super.dispose();
  }

  void _onPollerRefresh() {
    if (mounted && !_sending) {
      _load(silent: true, markRead: true);
    }
  }

  void _resolveCurrentUser() {
    final profile = GlobalVariables().profile;
    _currentUserId = profile?.id ?? 0;
    _currentUserName = profile?.name;
    _currentUserEmail =
        profile?.email ?? fullvendorsalesmanSharedPref.instance.email;

    if (_currentUserId <= 0) {
      try {
        final raw = fullvendorsalesmanSharedPref.instance.userInfo;
        if (raw.isNotEmpty) {
          final login = LoginDataModel.fromJson(
            jsonDecode(raw) as Map<String, dynamic>,
          );
          _currentUserId = login.user?.id ?? 0;
          _currentUserName ??= login.user?.name;
          _currentUserEmail ??= login.user?.email;
          if (login.user != null) {
            GlobalVariables().profile = login.user;
          }
        }
      } catch (_) {}
    }
    print(
      '💬 Chat user: id=$_currentUserId name=$_currentUserName email=$_currentUserEmail',
    );
  }

  Future<void> _load({bool silent = false, bool markRead = false}) async {
    if (!silent && mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      if (_currentUserId <= 0) _resolveCurrentUser();

      final page = await Apis.instance.getCompanyChatMessages(
        widget.conversationId,
        page: 1,
        currentUserId: _currentUserId > 0 ? _currentUserId : null,
        currentUserName: _currentUserName,
        currentUserEmail: _currentUserEmail,
      );
      final msgs = List<CompanyChatMessage>.from(page.messages);
      msgs.sort((a, b) {
        final da = a.createdAt;
        final db = b.createdAt;
        if (da == null && db == null) return a.id.compareTo(b.id);
        if (da == null) return -1;
        if (db == null) return 1;
        return da.compareTo(db);
      });

      // Fallback: si ningún mensaje es "mío", inferir por el título del chat
      // (el otro participante). Los que NO sean el manager → míos.
      final anyMine = msgs.any((m) => m.isMine);
      if (!anyMine && msgs.isNotEmpty) {
        final otherName = widget.title.trim().toLowerCase();
        for (var i = 0; i < msgs.length; i++) {
          final sn = (msgs[i].senderName ?? '').trim().toLowerCase();
          if (sn.isNotEmpty && sn != otherName) {
            msgs[i] = msgs[i].copyWith(isMine: true);
          } else if (sn.isEmpty &&
              msgs[i].senderId != null &&
              _currentUserId > 0 &&
              msgs[i].senderId == _currentUserId) {
            msgs[i] = msgs[i].copyWith(isMine: true);
          }
        }
      }

      if (!mounted) return;
      final changed = msgs.length != _messages.length ||
          (msgs.isNotEmpty &&
              _messages.isNotEmpty &&
              msgs.last.id != _messages.last.id);
      setState(() {
        _messages = msgs;
        _isLoading = false;
        _error = null;
      });
      if (changed || !silent) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
      }
      if (markRead) {
        await Apis.instance
            .markCompanyChatConversationRead(widget.conversationId);
        await CompanyChatPoller.instance.checkNow(silent: true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (!silent) _error = e.toString();
      });
    }
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent + 120,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  Future<void> _sendText() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final msg = await Apis.instance.sendCompanyChatMessage(
        widget.conversationId,
        type: 'text',
        body: text,
        currentUserId: _currentUserId > 0 ? _currentUserId : null,
        currentUserName: _currentUserName,
        currentUserEmail: _currentUserEmail,
      );
      _textController.clear();
      if (msg != null && mounted) {
        final mine = msg.copyWith(isMine: true);
        setState(() {
          if (!_messages.any((m) => m.id == mine.id)) {
            _messages = [..._messages, mine];
          }
        });
        _scrollToBottom();
      } else {
        await _load(silent: true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'chat_send_error'.tr()}: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickAndSendPhoto() async {
    if (_sending) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: WaChatTheme.primary.withValues(alpha: 0.12),
                  child: const Icon(Icons.photo_library,
                      color: WaChatTheme.primary),
                ),
                title: Text('gallery'.tr()),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: WaChatTheme.primary.withValues(alpha: 0.12),
                  child: const Icon(Icons.camera_alt,
                      color: WaChatTheme.primary),
                ),
                title: Text('camera'.tr()),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;

    if (source == ImageSource.gallery) {
      final ok = await PermissionManager.ensurePhotosAccess();
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('permission_photos'.tr())),
        );
        return;
      }
    }

    final file = await _picker.pickImage(
      source: source,
      imageQuality: 75,
      maxWidth: 1600,
    );
    if (file == null) return;

    setState(() => _sending = true);
    try {
      await Apis.instance.sendCompanyChatMessage(
        widget.conversationId,
        type: 'photo',
        filePath: file.path,
        fileName: file.name,
        currentUserId: _currentUserId > 0 ? _currentUserId : null,
        currentUserName: _currentUserName,
        currentUserEmail: _currentUserEmail,
      );
      await _load(silent: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'chat_send_error'.tr()}: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<Uint8List?> _loadAttachmentBytes(int attachmentId) async {
    if (_attachmentCache.containsKey(attachmentId)) {
      return _attachmentCache[attachmentId];
    }
    final bytes = await Apis.instance.getCompanyChatAttachment(attachmentId);
    if (bytes != null) _attachmentCache[attachmentId] = bytes;
    return bytes;
  }

  Future<void> _playAudio(int attachmentId) async {
    if (_playingAttachmentId == attachmentId) {
      await _player.stop();
      setState(() => _playingAttachmentId = null);
      return;
    }
    final bytes = await _loadAttachmentBytes(attachmentId);
    if (bytes == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('chat_attachment_error'.tr())),
        );
      }
      return;
    }
    await _player.stop();
    // Web no soporta DeviceFileSource con dart:io; BytesSource cubre todas las plataformas.
    await _player.play(BytesSource(bytes));
    setState(() => _playingAttachmentId = attachmentId);
    _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playingAttachmentId = null);
    });
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    return DateFormat.Hm().format(dt.toLocal());
  }

  String _dayLabel(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    if (day == today) return 'today'.tr();
    if (day == today.subtract(const Duration(days: 1))) {
      return 'yesterday'.tr();
    }
    return DateFormat.yMMMd().format(local);
  }

  bool _showDaySeparator(int index) {
    if (index == 0) return _messages[index].createdAt != null;
    final prev = _messages[index - 1].createdAt;
    final cur = _messages[index].createdAt;
    if (prev == null || cur == null) return false;
    final a = DateTime(prev.year, prev.month, prev.day);
    final b = DateTime(cur.year, cur.month, cur.day);
    return a != b;
  }

  bool _showAvatar(int index) {
    final msg = _messages[index];
    if (index == _messages.length - 1) return true;
    final next = _messages[index + 1];
    return next.isMine != msg.isMine ||
        next.senderId != msg.senderId ||
        (next.senderName ?? '') != (msg.senderName ?? '');
  }

  Widget _avatar({required String label, required bool mine}) {
    final seed = label.isNotEmpty ? label : (mine ? 'me' : 'other');
    final initial = seed.trim().isNotEmpty ? seed.trim()[0].toUpperCase() : '?';
    return CircleAvatar(
      radius: 16,
      backgroundColor:
          mine ? WaChatTheme.primary : WaChatTheme.avatarColorFor(seed),
      child: Text(
        initial,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final initial = widget.title.trim().isNotEmpty
        ? widget.title.trim()[0].toUpperCase()
        : '?';
    final avatarColor = WaChatTheme.avatarColorFor(widget.title);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: WaChatTheme.primaryDark,
      ),
      child: Scaffold(
        backgroundColor: WaChatTheme.chatBg,
        appBar: AppBrandAppBar(
          titleSpacing: 0,
          leadingWidth: 70,
          leading: InkWell(
            onTap: () => Navigator.of(context).pop(),
            child: Row(
              children: [
                const SizedBox(width: 4),
                const Icon(Icons.arrow_back, size: 22, color: Colors.white),
                const SizedBox(width: 2),
                CircleAvatar(
                  radius: 16,
                  backgroundColor: avatarColor,
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
          title: Row(
            children: [
              AppBrandAppBar.logo(height: 26),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'chat_role_manager'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () => _load(markRead: true),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(child: _buildMessages()),
            if (_sending)
              const LinearProgressIndicator(
                minHeight: 2,
                color: WaChatTheme.primary,
                backgroundColor: Colors.transparent,
              ),
            _buildComposer(),
          ],
        ),
      ),
    );
  }

  Widget _buildMessages() {
    if (_isLoading && _messages.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: WaChatTheme.primary),
      );
    }
    if (_error != null && _messages.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            TextButton(
              onPressed: () => _load(markRead: true),
              child: Text('retry'.tr(),
                  style: const TextStyle(color: WaChatTheme.primary)),
            ),
          ],
        ),
      );
    }
    if (_messages.isEmpty) {
      return Center(
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF5C4),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'no_messages_yet'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF54656F), fontSize: 13),
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
      itemCount: _messages.length,
      itemBuilder: (context, index) {
        final msg = _messages[index];
        return Column(
          children: [
            if (_showDaySeparator(index) && msg.createdAt != null)
              _buildDayChip(_dayLabel(msg.createdAt!)),
            _buildMessageRow(msg, index),
          ],
        );
      },
    );
  }

  Widget _buildDayChip(String label) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          color: WaChatTheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildMessageRow(CompanyChatMessage msg, int index) {
    final mine = msg.isMine;
    final showAvatar = _showAvatar(index);
    final label = mine
        ? (_currentUserName ?? 'Me')
        : (msg.senderName?.isNotEmpty == true ? msg.senderName! : widget.title);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            showAvatar
                ? _avatar(label: label, mine: false)
                : const SizedBox(width: 32),
            const SizedBox(width: 6),
          ],
          Flexible(child: _buildBubble(msg, mine)),
          if (mine) ...[
            const SizedBox(width: 6),
            showAvatar
                ? _avatar(label: label, mine: true)
                : const SizedBox(width: 32),
          ],
        ],
      ),
    );
  }

  Widget _buildBubble(CompanyChatMessage msg, bool mine) {
    final bg = mine ? WaChatTheme.sentBubble : WaChatTheme.receivedBubble;

    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.72,
      ),
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(14),
          topRight: const Radius.circular(14),
          bottomLeft: Radius.circular(mine ? 14 : 4),
          bottomRight: Radius.circular(mine ? 4 : 14),
        ),
        border: Border.all(
          color: mine ? const Color(0xFFFECACA) : const Color(0xFFE5E7EB),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment:
            mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (!mine &&
              msg.senderName != null &&
              msg.senderName!.isNotEmpty) ...[
            Text(
              msg.senderName!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: WaChatTheme.avatarColorFor(msg.senderName!),
              ),
            ),
            const SizedBox(height: 2),
          ],
          if (msg.type == 'photo' || msg.hasPhoto)
            _buildPhotoContent(msg)
          else if (msg.type == 'audio' || msg.hasAudio)
            _buildAudioContent(msg, mine)
          else
            Text(
              msg.body ?? '',
              style: const TextStyle(
                color: Color(0xFF111827),
                fontSize: 15.5,
                height: 1.35,
              ),
            ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _formatTime(msg.createdAt),
                style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
              ),
              if (mine) ...[
                const SizedBox(width: 3),
                const Icon(Icons.done_all, size: 15, color: WaChatTheme.primary),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoContent(CompanyChatMessage msg) {
    final attachmentId = msg.effectiveAttachmentId;
    if (attachmentId == null) {
      return Text(msg.body ?? '📷 ${'photo'.tr()}');
    }
    return FutureBuilder<Uint8List?>(
      future: _loadAttachmentBytes(attachmentId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            width: 200,
            height: 150,
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: WaChatTheme.primary,
              ),
            ),
          );
        }
        final bytes = snapshot.data;
        if (bytes == null) {
          return Text(
            'chat_attachment_error'.tr(),
            style: const TextStyle(color: Colors.red),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.memory(bytes, width: 220, fit: BoxFit.cover),
        );
      },
    );
  }

  Widget _buildAudioContent(CompanyChatMessage msg, bool mine) {
    final attachmentId = msg.effectiveAttachmentId;
    final playing =
        attachmentId != null && _playingAttachmentId == attachmentId;
    return InkWell(
      onTap: attachmentId == null ? null : () => _playAudio(attachmentId),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            playing ? Icons.pause_circle_filled : Icons.play_circle_filled,
            color: WaChatTheme.primary,
            size: 34,
          ),
          const SizedBox(width: 8),
          Container(
            width: 100,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade400,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(playing ? 'stop'.tr() : 'audio'.tr()),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    return SafeArea(
      top: false,
      child: Container(
        color: WaChatTheme.chatBg,
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(left: 4, bottom: 4),
                      child: Icon(Icons.emoji_emotions_outlined,
                          color: Color(0xFF6B7280)),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        focusNode: _focusNode,
                        enabled: !_sending,
                        minLines: 1,
                        maxLines: 5,
                        decoration: InputDecoration(
                          hintText: 'type_message'.tr(),
                          hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.attach_file,
                          color: Color(0xFF6B7280)),
                      onPressed: _sending ? null : _pickAndSendPhoto,
                    ),
                    IconButton(
                      icon: const Icon(Icons.camera_alt,
                          color: Color(0xFF6B7280)),
                      onPressed: _sending
                          ? null
                          : () async {
                              final file = await _picker.pickImage(
                                source: ImageSource.camera,
                                imageQuality: 75,
                                maxWidth: 1600,
                              );
                              if (file == null) return;
                              setState(() => _sending = true);
                              try {
                                await Apis.instance.sendCompanyChatMessage(
                                  widget.conversationId,
                                  type: 'photo',
                                  filePath: file.path,
                                  fileName: file.name,
                                  currentUserId: _currentUserId > 0
                                      ? _currentUserId
                                      : null,
                                  currentUserName: _currentUserName,
                                  currentUserEmail: _currentUserEmail,
                                );
                                await _load(silent: true);
                              } finally {
                                if (mounted) {
                                  setState(() => _sending = false);
                                }
                              }
                            },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            Material(
              color: WaChatTheme.primary,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _sending ? null : _sendText,
                child: const SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(Icons.send, color: Colors.white, size: 22),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
