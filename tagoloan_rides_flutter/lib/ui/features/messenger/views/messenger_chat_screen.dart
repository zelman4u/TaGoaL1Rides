import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../data/models/models.dart';
import '../../../../data/services/api_client.dart';
import '../../../../data/services/mobile_device_service.dart';
import '../../../../data/services/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/modern_ux_kit.dart';
import '../widgets/messenger_emoji_picker.dart';

/// Facebook Messenger-inspired real-time conversation screen.
/// STRICTLY TEXT, EMOJI & PHOTO ONLY — ZERO voice calls, video calls, audio, or video.
class MessengerChatScreen extends StatefulWidget {
  const MessengerChatScreen({
    super.key,
    required this.api,
    required this.wsEvents,
    required this.session,
    required this.conversation,
    this.initialMessages,
  });

  final ApiClient api;
  final Stream<WsEvent> wsEvents;
  final AuthSession session;
  final ChatConversationModel conversation;
  final List<ChatMessageModel>? initialMessages;

  @override
  State<MessengerChatScreen> createState() => _MessengerChatScreenState();
}

class _MessengerChatScreenState extends State<MessengerChatScreen> {
  final _textCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _picker = ImagePicker();

  late ChatConversationModel _conv;
  List<ChatMessageModel> _messages = [];
  bool _loading = true;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _sending = false;
  bool _showEmojiPicker = false;

  // Pending photo preview before send
  Uint8List? _pendingPhotoBytes;
  String? _pendingPhotoDataUrl;
  String? _pendingPhotoName;

  // Dynamic frequently used emojis
  final List<String> _recentEmojis = [
    '👍', '❤️', '😂', '🙏', '😊', '🏍️', '📍', '🍔', '✅', '👌', '🔥', '🙌',
  ];

  StreamSubscription<WsEvent>? _wsSub;

  @override
  void initState() {
    super.initState();
    _conv = widget.conversation;
    if (widget.initialMessages != null) {
      _messages = List<ChatMessageModel>.from(widget.initialMessages!);
      _loading = false;
    } else {
      _loadMessages();
    }

    _wsSub = widget.wsEvents.listen(_onWsEvent);
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _textCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onWsEvent(WsEvent ev) {
    if (!mounted) return;
    if (ev.type == 'messenger:message' && ev.payload is Map<String, dynamic>) {
      final p = ev.payload as Map<String, dynamic>;
      if (p['conversationId']?.toString() != _conv.id) return;
      final msgRaw = p['message'];
      if (msgRaw is Map<String, dynamic>) {
        final incoming = ChatMessageModel.fromJson(msgRaw);
        setState(() {
          final existingIdx = _messages.indexWhere(
            (m) =>
                m.id == incoming.id ||
                (incoming.clientTempId != null &&
                    m.clientTempId == incoming.clientTempId),
          );
          if (existingIdx >= 0) {
            _messages[existingIdx] = incoming;
          } else {
            _messages.add(incoming);
          }
          if (p['conversation'] is Map<String, dynamic>) {
            _conv = ChatConversationModel.fromJson(
              p['conversation'] as Map<String, dynamic>,
            );
          }
        });
        _scrollToBottomIfNear();
        if (incoming.senderId != widget.session.user.id &&
            incoming.senderRole != 'system') {
          unawaited(_markReadSilent());
        }
      }
    } else if (ev.type == 'messenger:read' && ev.payload is Map<String, dynamic>) {
      final p = ev.payload as Map<String, dynamic>;
      if (p['conversationId']?.toString() != _conv.id) return;
      final ids = (p['readMessageIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toSet();
      final readAt = p['readAt']?.toString();
      setState(() {
        _messages = _messages
            .map(
              (m) => ids.contains(m.id)
                  ? m.copyWith(deliveryStatus: 'read', readAt: readAt)
                  : m,
            )
            .toList();
      });
    } else if (ev.type == 'messenger:reaction' &&
        ev.payload is Map<String, dynamic>) {
      final p = ev.payload as Map<String, dynamic>;
      if (p['conversationId']?.toString() != _conv.id) return;
      final msgId = p['messageId']?.toString() ?? '';
      final reactions = (p['reactions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MessageReactionModel.fromJson)
          .toList();
      setState(() {
        _messages = _messages
            .map((m) => m.id == msgId ? m.copyWith(reactions: reactions) : m)
            .toList();
      });
    } else if (ev.type == 'messenger:conversation_updated' &&
        ev.payload is Map<String, dynamic>) {
      final updated = ChatConversationModel.fromJson(
        ev.payload as Map<String, dynamic>,
      );
      if (updated.id == _conv.id) {
        setState(() => _conv = updated);
      }
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Text(msg),
        backgroundColor: isError ? BrandColors.rose : BrandColors.navy,
      ),
    );
  }

  Future<void> _loadMessages() async {
    setState(() => _loading = true);
    try {
      final res = await widget.api.getConversationMessages(_conv.id);
      if (!mounted) return;
      setState(() {
        _conv = res.conversation;
        _messages = res.messages;
        _hasMore = res.hasMore;
      });
      await _markReadSilent();
      _scrollToBottom(immediate: true);
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadOlderMessages() async {
    if (_loadingMore || !_hasMore || _messages.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final res = await widget.api.getConversationMessages(
        _conv.id,
        beforeId: _messages.first.id,
      );
      if (!mounted) return;
      setState(() {
        _messages = [...res.messages, ..._messages];
        _hasMore = res.hasMore;
      });
    } catch (e) {
      _snack(e.toString(), isError: true);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _markReadSilent() async {
    try {
      final res = await widget.api.markConversationRead(_conv.id);
      if (mounted) setState(() => _conv = res.conversation);
    } catch (_) {}
  }

  void _scrollToBottom({bool immediate = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      final target = _scrollCtrl.position.maxScrollExtent;
      if (immediate) {
        _scrollCtrl.jumpTo(target);
      } else {
        _scrollCtrl.animateTo(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _scrollToBottomIfNear() {
    if (!_scrollCtrl.hasClients) {
      _scrollToBottom();
      return;
    }
    final remaining =
        _scrollCtrl.position.maxScrollExtent - _scrollCtrl.position.pixels;
    if (remaining < 180) {
      _scrollToBottom();
    }
  }

  Future<void> _pickPhotoFromGallery() async {
    try {
      await MobileDeviceService.instance.ensureMediaPermission(fromCamera: false);
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1400,
        maxHeight: 1400,
        imageQuality: 82,
      );
      if (file == null) return;
      final nameLower = file.name.toLowerCase();
      if (nameLower.endsWith('.mp4') ||
          nameLower.endsWith('.mov') ||
          nameLower.endsWith('.mp3') ||
          nameLower.endsWith('.wav') ||
          nameLower.endsWith('.m4a')) {
        _snack(
          'Video and audio files are not allowed. Please select a JPEG, PNG, or WEBP photo.',
          isError: true,
        );
        return;
      }
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        _snack('Photo exceeds 5 MB maximum limit.', isError: true);
        return;
      }
      final mime = nameLower.endsWith('.png')
          ? 'image/png'
          : (nameLower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';
      if (!mounted) return;
      setState(() {
        _pendingPhotoBytes = bytes;
        _pendingPhotoDataUrl = dataUrl;
        _pendingPhotoName = file.name;
        _showEmojiPicker = false;
      });
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _sendMessage({ChatMessageModel? retryTarget}) async {
    final text = retryTarget != null ? retryTarget.body : _textCtrl.text.trim();
    final photoDataUrl = retryTarget != null
        ? retryTarget.localPhotoDataUrl
        : _pendingPhotoDataUrl;

    if (text.isEmpty && (photoDataUrl == null || photoDataUrl.isEmpty)) return;
    if (_sending && retryTarget == null) return;

    final tempId =
        retryTarget?.clientTempId ??
        'tmp_${DateTime.now().microsecondsSinceEpoch}';
    final nowIso = DateTime.now().toIso8601String();

    final optimistic = ChatMessageModel(
      id: tempId,
      conversationId: _conv.id,
      senderId: widget.session.user.id,
      senderName: widget.session.user.fullName,
      senderRole: widget.session.user.role,
      messageType: (photoDataUrl != null && photoDataUrl.isNotEmpty)
          ? 'photo'
          : 'text',
      body: text,
      clientTempId: tempId,
      reactions: const [],
      deliveryStatus: 'sent',
      createdAt: nowIso,
      localPending: true,
      localFailed: false,
      localPhotoDataUrl: photoDataUrl,
    );

    setState(() {
      _sending = true;
      if (retryTarget != null) {
        final idx = _messages.indexWhere((m) => m.clientTempId == tempId);
        if (idx >= 0) _messages[idx] = optimistic;
      } else {
        _messages.add(optimistic);
        _textCtrl.clear();
        _pendingPhotoBytes = null;
        _pendingPhotoDataUrl = null;
        _pendingPhotoName = null;
      }
    });
    _scrollToBottom();

    try {
      final res = await widget.api.sendMessengerMessage(
        _conv.id,
        body: text,
        photoDataUrl: photoDataUrl,
        clientTempId: tempId,
      );
      if (!mounted) return;
      setState(() {
        final idx = _messages.indexWhere(
          (m) => m.clientTempId == tempId || m.id == res.message.id,
        );
        if (idx >= 0) {
          _messages[idx] = res.message;
        } else {
          _messages.add(res.message);
        }
        _conv = res.conversation;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        final idx = _messages.indexWhere((m) => m.clientTempId == tempId);
        if (idx >= 0) {
          _messages[idx] = _messages[idx].copyWith(
            localPending: false,
            localFailed: true,
          );
        }
      });
      _snack('Send failed: $e. Tap Retry on the message.', isError: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _react(ChatMessageModel msg, String reactionKey) async {
    try {
      final updated = await widget.api.reactToMessage(
        _conv.id,
        msg.id,
        reactionKey,
      );
      if (!mounted) return;
      setState(() {
        final idx = _messages.indexWhere((m) => m.id == updated.id);
        if (idx >= 0) _messages[idx] = updated;
      });
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  void _openReactionSheet(ChatMessageModel msg) {
    if (msg.senderRole == 'system' || msg.localPending) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              MessengerReactionBar(
                onSelect: (key) {
                  Navigator.pop(ctx);
                  _react(msg, key);
                },
              ),
              const SizedBox(height: 10),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                child: ListTile(
                  leading: const Icon(
                    Icons.flag_outlined,
                    color: BrandColors.rose,
                  ),
                  title: const Text('Report this message'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openReportDialog(messageId: msg.id);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _toggleMute() async {
    try {
      final updated = await widget.api.updateConversationPreferences(
        _conv.id,
        muted: !_conv.muted,
      );
      if (mounted) setState(() => _conv = updated);
      _snack(updated.muted ? 'Conversation muted.' : 'Conversation unmuted.');
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _toggleArchive() async {
    try {
      final updated = await widget.api.updateConversationPreferences(
        _conv.id,
        archived: !_conv.archived,
      );
      if (mounted) setState(() => _conv = updated);
      _snack(
        updated.archived
            ? 'Conversation archived.'
            : 'Conversation moved back to inbox.',
      );
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  Future<void> _openReportDialog({String? messageId}) async {
    String reason = 'Harassment or abusive language';
    final detailsCtrl = TextEditingController();
    final submitted = await showModernCrudModal<bool>(
      context,
      title: 'Report Conversation',
      subtitle: 'Flagged for audited Tagoloan Ride moderation review',
      icon: LucideIcons.flag,
      accentColor: BrandColors.rose,
      primaryLabel: 'Submit Report',
      primaryIcon: LucideIcons.flag,
      primaryColor: BrandColors.rose,
      primaryResult: true,
      bodyBuilder: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Reported conversations can be reviewed by an authorized Tagoloan Ride administrator for dispute resolution.',
            style: TextStyle(fontSize: 12.5, height: 1.4),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: reason,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Reason',
              prefixIcon: Icon(LucideIcons.triangleAlert, size: 18),
            ),
            items: const [
              DropdownMenuItem(
                value: 'Harassment or abusive language',
                child: Text('Harassment or abusive language'),
              ),
              DropdownMenuItem(
                value: 'Spam or scam attempt',
                child: Text('Spam or scam attempt'),
              ),
              DropdownMenuItem(
                value: 'Inappropriate photo',
                child: Text('Inappropriate photo'),
              ),
              DropdownMenuItem(
                value: 'Ride or Pa-Sugo dispute',
                child: Text('Ride or Pa-Sugo dispute'),
              ),
            ],
            onChanged: (v) {
              if (v != null) setLocal(() => reason = v);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: detailsCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Additional Details',
              hintText: 'Explain what happened...',
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    );
    final details = detailsCtrl.text.trim();
    detailsCtrl.dispose();
    if (submitted != true || !mounted) return;
    try {
      await widget.api.reportConversation(
        _conv.id,
        messageId: messageId,
        reason: reason,
        details: details,
      );
      _snack('Report submitted. Platform moderation has been notified.');
    } catch (e) {
      _snack(e.toString(), isError: true);
    }
  }

  void _openFullScreenPhoto(String imageUrl, {String? caption}) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                  Expanded(
                    child: Text(
                      caption != null && caption.isNotEmpty
                          ? caption
                          : 'Shared Photo',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 4.0,
                  child: Center(
                    child: Image.network(
                      imageUrl,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white54,
                        size: 64,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatClock(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ampm';
  }

  void _insertEmoji(String emoji) {
    final text = _textCtrl.text;
    final sel = _textCtrl.selection;
    final start = sel.start < 0 ? text.length : sel.start;
    final end = sel.end < 0 ? text.length : sel.end;
    final next = text.replaceRange(start, end, emoji);
    _textCtrl.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
    setState(() {
      _recentEmojis.remove(emoji);
      _recentEmojis.insert(0, emoji);
      if (_recentEmojis.length > 16) _recentEmojis.removeLast();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cp = _conv.counterpart;
    final displayName =
        cp?.fullName ??
        (widget.session.user.role == 'passenger'
            ? (_conv.riderName ?? 'Assigned Rider')
            : (_conv.passengerName ?? 'Passenger'));

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            Stack(
              children: [
                BrandImage(
                  url: cp?.avatarUrl ?? '',
                  width: 38,
                  height: 38,
                  borderRadius: BorderRadius.circular(19),
                  fallbackIcon: cp?.role == 'rider'
                      ? Icons.two_wheeler_rounded
                      : Icons.person_rounded,
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: (cp?.isOnline ?? false)
                          ? BrandColors.emerald
                          : Colors.grey,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.displayStyle(fontSize: 15),
                  ),
                  Text(
                    '${(cp?.isOnline ?? false) ? 'Active now' : 'Offline'} · ${_conv.contextType == 'pasugo' ? 'Pa-Sugo' : 'Pa-Ride'}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: (cp?.isOnline ?? false)
                          ? BrandColors.emerald
                          : Colors.grey,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        // STRICT POLICY: NO voice call button, NO video call button, NO audio icon!
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Conversation Options',
            onSelected: (v) {
              if (v == 'mute') _toggleMute();
              if (v == 'archive') _toggleArchive();
              if (v == 'report') _openReportDialog();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'mute',
                child: Row(
                  children: [
                    Icon(
                      _conv.muted
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_off_outlined,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(_conv.muted ? 'Unmute Notifications' : 'Mute Notifications'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'archive',
                child: Row(
                  children: [
                    Icon(
                      _conv.archived
                          ? Icons.unarchive_outlined
                          : Icons.archive_outlined,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(_conv.archived ? 'Unarchive Chat' : 'Archive Chat'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'report',
                child: Row(
                  children: [
                    Icon(Icons.flag_outlined, size: 18, color: BrandColors.rose),
                    SizedBox(width: 8),
                    Text('Report Abuse / Dispute'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Connected Booking / Pa-Sugo Reference Banner
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? BrandColors.darkSurface
                  : BrandColors.primary.withValues(alpha: 0.06),
              border: Border(
                bottom: BorderSide(
                  color: isDark
                      ? BrandColors.darkBorder
                      : const Color(0xFFE2E8F0),
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _conv.contextType == 'pasugo'
                      ? Icons.shopping_bag_rounded
                      : Icons.two_wheeler_rounded,
                  size: 16,
                  color: BrandColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _conv.contextSummary.isNotEmpty
                        ? _conv.contextSummary
                        : _conv.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: _conv.status == 'active'
                        ? BrandColors.emerald.withValues(alpha: 0.14)
                        : Colors.grey.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _conv.contextStatus.replaceAll('_', ' ').toUpperCase(),
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      color: _conv.status == 'active'
                          ? BrandColors.emerald
                          : Colors.grey,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Message Timeline
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                    itemCount: _messages.length + (_hasMore ? 1 : 0),
                    itemBuilder: (context, idx) {
                      if (_hasMore && idx == 0) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: OutlinedButton(
                              onPressed: _loadingMore
                                  ? null
                                  : _loadOlderMessages,
                              child: Text(
                                _loadingMore
                                    ? 'Loading...'
                                    : 'Load Previous Messages',
                              ),
                            ),
                          ),
                        );
                      }
                      final msgIdx = _hasMore ? idx - 1 : idx;
                      final msg = _messages[msgIdx];
                      final prev = msgIdx > 0 ? _messages[msgIdx - 1] : null;
                      final groupedWithPrev =
                          prev != null &&
                          prev.senderId == msg.senderId &&
                          prev.senderRole != 'system';
                      final isLastMine =
                          msg.senderId == widget.session.user.id &&
                          msgIdx ==
                              _messages.lastIndexWhere(
                                (m) => m.senderId == widget.session.user.id,
                              );
                      return _buildMessageRow(
                        msg,
                        groupedWithPrev: groupedWithPrev,
                        showDeliveryReceipt: isLastMine || msg.localFailed || msg.localPending,
                      );
                    },
                  ),
          ),

          // Pending Photo Preview Bar
          if (_pendingPhotoBytes != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? BrandColors.darkSurface : const Color(0xFFF1F5F9),
                border: Border(
                  top: BorderSide(
                    color: isDark
                        ? BrandColors.darkBorder
                        : const Color(0xFFE2E8F0),
                  ),
                ),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.memory(
                      _pendingPhotoBytes!,
                      width: 54,
                      height: 54,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Photo ready to send',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                        Text(
                          _pendingPhotoName ?? 'Selected image',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove Photo',
                    onPressed: () => setState(() {
                      _pendingPhotoBytes = null;
                      _pendingPhotoDataUrl = null;
                      _pendingPhotoName = null;
                    }),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),

          // Messenger Input Bar (Text + Emoji + Gallery Photo ONLY — NO voice/video!)
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              decoration: BoxDecoration(
                color: isDark ? BrandColors.darkSurface : Colors.white,
                border: Border(
                  top: BorderSide(
                    color: isDark
                        ? BrandColors.darkBorder
                        : const Color(0xFFE2E8F0),
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: 'Share Photo from Gallery',
                    onPressed: _pickPhotoFromGallery,
                    icon: const Icon(
                      Icons.photo_library_rounded,
                      color: BrandColors.primary,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Emoji Picker',
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      setState(() => _showEmojiPicker = !_showEmojiPicker);
                    },
                    icon: Icon(
                      _showEmojiPicker
                          ? Icons.keyboard_rounded
                          : Icons.emoji_emotions_outlined,
                      color: BrandColors.primary,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _textCtrl,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onTap: () {
                        if (_showEmojiPicker) {
                          setState(() => _showEmojiPicker = false);
                        }
                      },
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: 'Message (text, emoji, or photo)...',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    tooltip: 'Send Message',
                    onPressed: _sending ? null : () => _sendMessage(),
                    icon: _sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 19),
                  ),
                ],
              ),
            ),
          ),

          if (_showEmojiPicker)
            MessengerEmojiPicker(
              recentEmojis: _recentEmojis,
              onEmojiSelected: _insertEmoji,
            ),
        ],
      ),
    );
  }

  Widget _buildMessageRow(
    ChatMessageModel msg, {
    required bool groupedWithPrev,
    required bool showDeliveryReceipt,
  }) {
    if (msg.senderRole == 'system' || msg.messageType == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 18),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.grey.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              msg.body,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ),
        ),
      );
    }

    final isMe = msg.senderId == widget.session.user.id;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isBigEmoji = msg.messageType == 'emoji' && msg.attachment == null;
    final photoUrl = msg.attachment != null
        ? widget.api.authorizedAttachmentUrl(msg.attachment!.url)
        : null;

    return Padding(
      padding: EdgeInsets.only(top: groupedWithPrev ? 3 : 10),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            if (!groupedWithPrev)
              BrandImage(
                url: _conv.counterpart?.avatarUrl ?? '',
                width: 28,
                height: 28,
                borderRadius: BorderRadius.circular(14),
                fallbackIcon: Icons.person_rounded,
              )
            else
              const SizedBox(width: 28),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (!isMe && !groupedWithPrev)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 2),
                    child: Text(
                      msg.senderName,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.grey,
                      ),
                    ),
                  ),
                GestureDetector(
                  onLongPress: () => _openReactionSheet(msg),
                  child: Container(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(context).width * 0.74,
                    ),
                    padding: isBigEmoji
                        ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
                        : const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 9,
                          ),
                    decoration: isBigEmoji
                        ? null
                        : BoxDecoration(
                            gradient: isMe ? BrandColors.primaryGradient : null,
                            color: isMe
                                ? null
                                : (isDark
                                      ? BrandColors.darkElevated
                                      : const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.only(
                              topLeft: const Radius.circular(18),
                              topRight: const Radius.circular(18),
                              bottomLeft: Radius.circular(isMe ? 18 : 5),
                              bottomRight: Radius.circular(isMe ? 5 : 18),
                            ),
                          ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (photoUrl != null && photoUrl.isNotEmpty) ...[
                          GestureDetector(
                            onTap: () => _openFullScreenPhoto(
                              photoUrl,
                              caption: msg.body,
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 230,
                                  maxHeight: 230,
                                ),
                                child: Image.network(
                                  photoUrl,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (_, child, progress) {
                                    if (progress == null) return child;
                                    return const SizedBox(
                                      width: 160,
                                      height: 120,
                                      child: Center(
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    );
                                  },
                                  errorBuilder: (_, _, _) => const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Icon(
                                      Icons.broken_image_outlined,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (msg.body.isNotEmpty) const SizedBox(height: 6),
                        ] else if (msg.localPending &&
                            msg.messageType == 'photo') ...[
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Uploading photo...',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                          if (msg.body.isNotEmpty) const SizedBox(height: 4),
                        ],
                        if (msg.body.isNotEmpty)
                          Text(
                            msg.body,
                            style: TextStyle(
                              fontSize: isBigEmoji ? 34 : 13.5,
                              color: isBigEmoji
                                  ? null
                                  : (isMe
                                        ? Colors.white
                                        : (isDark
                                              ? Colors.white
                                              : BrandColors.navy)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                // Reactions pills displayed cleanly below bubble
                if (msg.reactions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => _openReactionSheet(msg),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Colors.grey.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Text(
                          msg.reactions.map((r) => r.emoji).join(' '),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  ),

                // Timestamp, quick react icon, Retry on failure, and Sent/Delivered/Read indicator
                Padding(
                  padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatClock(msg.createdAt),
                        style: const TextStyle(
                          fontSize: 10,
                          color: Colors.grey,
                        ),
                      ),
                      if (!msg.localPending && !msg.localFailed) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => _openReactionSheet(msg),
                          child: const Icon(
                            Icons.add_reaction_outlined,
                            size: 13,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                      if (msg.localFailed) ...[
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => _sendMessage(retryTarget: msg),
                          child: const Text(
                            'Failed · Tap to Retry',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: BrandColors.rose,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ] else if (showDeliveryReceipt && isMe) ...[
                        const SizedBox(width: 6),
                        Icon(
                          msg.localPending
                              ? Icons.schedule_rounded
                              : (msg.deliveryStatus == 'read' ||
                                      msg.deliveryStatus == 'delivered'
                                  ? Icons.done_all_rounded
                                  : Icons.done_rounded),
                          size: 13,
                          color: msg.deliveryStatus == 'read'
                              ? BrandColors.primary
                              : Colors.grey,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          msg.localPending
                              ? 'Sending'
                              : (msg.deliveryStatus == 'read'
                                    ? 'Read'
                                    : (msg.deliveryStatus == 'delivered'
                                          ? 'Delivered'
                                          : 'Sent')),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: msg.deliveryStatus == 'read'
                                ? BrandColors.primary
                                : Colors.grey,
                          ),
                        ),
                      ],
                    ],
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
