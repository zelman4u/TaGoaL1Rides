import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../data/models/models.dart';
import '../../../../data/services/api_client.dart';
import '../../../../data/services/realtime_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/responsive.dart';
import '../../../core/widgets/modern_ui.dart';
import 'messenger_chat_screen.dart';

/// Opens the exact Messenger conversation tied to a Pa-Ride booking or Pa-Sugo order.
Future<void> openContextMessenger(
  BuildContext context, {
  required ApiClient api,
  required Stream<WsEvent> wsEvents,
  required AuthSession session,
  required String contextType, // 'ride' | 'pasugo'
  required String contextId,
  required void Function(String msg, {bool isError}) onSnack,
}) async {
  try {
    final conv = await api.openMessengerByContext(
      contextType: contextType,
      contextId: contextId,
    );
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MessengerChatScreen(
          api: api,
          wsEvents: wsEvents,
          session: session,
          conversation: conv,
        ),
      ),
    );
  } catch (e) {
    onSnack(e.toString(), isError: true);
  }
}

/// Messenger Inbox Screen (accessible from Passenger & Rider top bar or tabs).
/// Displays all Pa-Ride & Pa-Sugo conversations with search, unread badges,
/// online indicators, mute/archive controls, and instant live updates.
class MessengerInboxScreen extends StatefulWidget {
  const MessengerInboxScreen({
    super.key,
    required this.api,
    required this.wsEvents,
    required this.session,
    this.initialConversations,
  });

  final ApiClient api;
  final Stream<WsEvent> wsEvents;
  final AuthSession session;
  final List<ChatConversationModel>? initialConversations;

  @override
  State<MessengerInboxScreen> createState() => _MessengerInboxScreenState();
}

class _MessengerInboxScreenState extends State<MessengerInboxScreen> {
  List<ChatConversationModel> _conversations = const [];
  bool _loading = true;
  bool _showArchived = false;
  String _search = '';
  StreamSubscription<WsEvent>? _wsSub;

  @override
  void initState() {
    super.initState();
    if (widget.initialConversations != null) {
      _conversations = widget.initialConversations!;
      _loading = false;
    } else {
      _refresh();
    }
    _wsSub = widget.wsEvents.listen((ev) {
      if (ev.type.startsWith('messenger:') ||
          ev.type == 'booking:updated' ||
          ev.type == 'pasugo:updated') {
        _refresh(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final res = await widget.api.getMessengerConversations(
        search: _search,
        includeArchived: _showArchived,
      );
      if (mounted) {
        setState(() => _conversations = res.conversations);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
      final m = dt.minute.toString().padLeft(2, '0');
      return '$h:$m ${dt.hour >= 12 ? 'PM' : 'AM'}';
    }
    return '${dt.month}/${dt.day}';
  }

  @override
  Widget build(BuildContext context) {
    final compact = AppResponsive.isCompactPhone(context);
    final totalUnread = _conversations.fold<int>(
      0,
      (sum, c) => sum + c.unreadCount,
    );

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Messages', style: AppTheme.displayStyle(fontSize: 18)),
            Text(
              totalUnread > 0
                  ? '$totalUnread unread · Text & Photo Chat'
                  : 'Ride & Pa-Sugo Text & Photo Chat',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Inbox',
            onPressed: () => _refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ResponsivePortalBody(
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 12 : 16,
                10,
                compact ? 12 : 16,
                8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'Search rider, passenger, store, or booking...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    onChanged: (v) {
                      _search = v;
                      _refresh(silent: true);
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Active Inbox'),
                        selected: !_showArchived,
                        onSelected: (_) {
                          setState(() => _showArchived = false);
                          _refresh();
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Include Archived'),
                        selected: _showArchived,
                        onSelected: (_) {
                          setState(() => _showArchived = true);
                          _refresh();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _conversations.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: GlassCard(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.forum_outlined,
                                    size: 42,
                                    color: BrandColors.primary,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'No Conversations Yet',
                                    style: AppTheme.displayStyle(fontSize: 16),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'A private text & photo chat automatically opens as soon as a rider accepts your Pa-Ride or Pa-Sugo order.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () => _refresh(),
                          child: ListView.separated(
                            padding: EdgeInsets.all(compact ? 12 : 16),
                            itemCount: _conversations.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, i) {
                              final c = _conversations[i];
                              final cp = c.counterpart;
                              final name = cp?.fullName ??
                                  (widget.session.user.role == 'passenger'
                                      ? (c.riderName ?? 'Rider')
                                      : (c.passengerName ?? 'Passenger'));
                              return GlassCard(
                                padding: const EdgeInsets.all(12),
                                borderColor: c.unreadCount > 0
                                    ? BrandColors.primary.withValues(alpha: 0.45)
                                    : null,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () async {
                                    await Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => MessengerChatScreen(
                                          api: widget.api,
                                          wsEvents: widget.wsEvents,
                                          session: widget.session,
                                          conversation: c,
                                        ),
                                      ),
                                    );
                                    _refresh(silent: true);
                                  },
                                  child: Row(
                                    children: [
                                      Stack(
                                        children: [
                                          BrandImage(
                                            url: cp?.avatarUrl ?? '',
                                            width: 46,
                                            height: 46,
                                            borderRadius: BorderRadius.circular(
                                              23,
                                            ),
                                            fallbackIcon:
                                                c.contextType == 'pasugo'
                                                ? Icons.shopping_bag_rounded
                                                : Icons.two_wheeler_rounded,
                                          ),
                                          Positioned(
                                            right: 0,
                                            bottom: 0,
                                            child: Container(
                                              width: 12,
                                              height: 12,
                                              decoration: BoxDecoration(
                                                color: (cp?.isOnline ?? false)
                                                    ? BrandColors.emerald
                                                    : Colors.grey,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: Theme.of(
                                                    context,
                                                  ).cardColor,
                                                  width: 2,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontWeight:
                                                          c.unreadCount > 0
                                                          ? FontWeight.w900
                                                          : FontWeight.w700,
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                                ),
                                                if (c.muted)
                                                  const Padding(
                                                    padding: EdgeInsets.only(
                                                      right: 4,
                                                    ),
                                                    child: Icon(
                                                      Icons
                                                          .notifications_off_rounded,
                                                      size: 14,
                                                      color: Colors.grey,
                                                    ),
                                                  ),
                                                Text(
                                                  _formatDate(
                                                    c.lastMessageAt ??
                                                        c.updatedAt,
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: Colors.grey,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Row(
                                              children: [
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 1,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        (c.contextType ==
                                                                    'pasugo'
                                                                ? BrandColors
                                                                      .emerald
                                                                : BrandColors
                                                                      .primary)
                                                            .withValues(
                                                              alpha: 0.14,
                                                            ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    c.contextType == 'pasugo'
                                                        ? 'PA-SUGO'
                                                        : 'PA-RIDE',
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color:
                                                          c.contextType ==
                                                              'pasugo'
                                                          ? BrandColors.emerald
                                                          : BrandColors.primary,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    c.contextId,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: AppTheme.monoStyle(
                                                      fontSize: 10.5,
                                                      color: Colors.grey,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    c.lastMessagePreview,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          c.unreadCount > 0
                                                          ? FontWeight.w700
                                                          : FontWeight.w400,
                                                      color: c.unreadCount > 0
                                                          ? null
                                                          : Colors.grey,
                                                    ),
                                                  ),
                                                ),
                                                if (c.unreadCount > 0)
                                                  Container(
                                                    margin:
                                                        const EdgeInsets.only(
                                                          left: 8,
                                                        ),
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 7,
                                                          vertical: 2,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color:
                                                          BrandColors.primary,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            999,
                                                          ),
                                                    ),
                                                    child: Text(
                                                      '${c.unreadCount}',
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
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
                              );
                            },
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
