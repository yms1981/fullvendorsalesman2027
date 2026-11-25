import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../Models/CompanyChat_Model.dart';
import '../../application/globalVariables.dart';
import '../../network/apis.dart';
import '../../utils/AppBrandAppBar.dart';
import '../../utils/CompanyChatPoller.dart';
import 'CompanyChatThreadScreen.dart';
import 'wa_chat_theme.dart';

/// Fila de manager + conversación opcional con el seller.
class _ManagerChatRow {
  final CompanyChatContact manager;
  final CompanyChatConversation? conversation;

  const _ManagerChatRow({
    required this.manager,
    this.conversation,
  });

  bool get hasChat => conversation != null;
  int get unread => conversation?.unreadCount ?? 0;
  DateTime? get sortDate =>
      conversation?.updatedAt ?? conversation?.lastMessage?.createdAt;
}

/// Lista de managers (rojo/blanco) con búsqueda y chats seller↔manager.
class CompanyChatInboxScreen extends StatefulWidget {
  const CompanyChatInboxScreen({super.key});

  @override
  State<CompanyChatInboxScreen> createState() => _CompanyChatInboxScreenState();
}

class _CompanyChatInboxScreenState extends State<CompanyChatInboxScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<_ManagerChatRow> _rows = [];
  bool _isLoading = true;
  String _query = '';
  String? _error;
  Timer? _pollTimer;
  bool _opening = false;

  int get _currentUserId => GlobalVariables().profile?.id ?? 0;

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) _load(silent: true);
    });
    CompanyChatPoller.instance.refreshTick.addListener(_onPollerRefresh);
    CompanyChatPoller.instance.checkNow(silent: true);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    CompanyChatPoller.instance.refreshTick.removeListener(_onPollerRefresh);
    _searchController.dispose();
    super.dispose();
  }

  void _onPollerRefresh() {
    if (mounted) _load(silent: true);
  }

  bool _isManager(CompanyChatContact c) {
    final r = (c.role ?? '').toLowerCase();
    return r.contains('manager') ||
        r.contains('gerente') ||
        r.contains('admin') ||
        c.roleLabel == 'manager';
  }

  CompanyChatConversation? _findConversationForManager(
    CompanyChatContact manager,
    List<CompanyChatConversation> conversations,
  ) {
    for (final conv in conversations) {
      final inParticipants =
          conv.participants.any((p) => p.id == manager.id);
      if (inParticipants) return conv;

      // Fallback: título contiene el nombre del manager
      final title = (conv.title ?? '').toLowerCase();
      final name = manager.displayName.toLowerCase();
      if (name.isNotEmpty && title.contains(name)) return conv;
    }
    return null;
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        Apis.instance.getCompanyChatContacts(),
        Apis.instance.getCompanyChatConversations(
          currentUserId: _currentUserId > 0 ? _currentUserId : null,
        ),
      ]);

      final contacts = results[0] as List<CompanyChatContact>;
      final conversations = results[1] as List<CompanyChatConversation>;

      var managers = contacts
          .where(_isManager)
          .where((c) => _currentUserId <= 0 || c.id != _currentUserId)
          .toList();

      // Si la API no marca roles, mostrar todos excepto el usuario actual
      // pero priorizar los que digan manager; si ninguno, usar todos.
      if (managers.isEmpty) {
        managers = contacts
            .where((c) => _currentUserId <= 0 || c.id != _currentUserId)
            .toList();
      }

      final rows = managers
          .map((m) => _ManagerChatRow(
                manager: m,
                conversation: _findConversationForManager(m, conversations),
              ))
          .toList();

      // Con chat primero (por fecha), luego sin chat (A-Z)
      rows.sort((a, b) {
        if (a.hasChat && !b.hasChat) return -1;
        if (!a.hasChat && b.hasChat) return 1;
        if (a.hasChat && b.hasChat) {
          final da = a.sortDate;
          final db = b.sortDate;
          if (da != null && db != null) return db.compareTo(da);
          if (da != null) return -1;
          if (db != null) return 1;
        }
        return a.manager.displayName
            .toLowerCase()
            .compareTo(b.manager.displayName.toLowerCase());
      });

      if (!mounted) return;
      setState(() {
        _rows = rows;
        _isLoading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (!silent) _error = e.toString();
      });
    }
  }

  List<_ManagerChatRow> get _filtered {
    if (_query.trim().isEmpty) return _rows;
    final q = _query.trim().toLowerCase();
    return _rows.where((row) {
      final m = row.manager;
      final preview = _previewOf(row)?.toLowerCase() ?? '';
      return m.displayName.toLowerCase().contains(q) ||
          (m.email?.toLowerCase().contains(q) ?? false) ||
          preview.contains(q);
    }).toList();
  }

  String? _previewOf(_ManagerChatRow row) {
    final msg = row.conversation?.lastMessage;
    if (msg == null) return null;
    if (msg.type == 'photo' || msg.hasPhoto) return '📷 ${'photo'.tr()}';
    if (msg.type == 'audio' || msg.hasAudio) return '🎤 ${'audio'.tr()}';
    final body = msg.body?.trim();
    if (body == null || body.isEmpty) return null;
    return body;
  }

  String _formatTime(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    if (day == today) return DateFormat.Hm().format(local);
    if (now.difference(local).inDays < 7) {
      return DateFormat.E().format(local);
    }
    return DateFormat('dd/MM/yy').format(local);
  }

  Future<void> _openRow(_ManagerChatRow row) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      CompanyChatConversation? conv = row.conversation;
      conv ??= await Apis.instance.createCompanyChatConversation(
          userId: row.manager.id,
          currentUserId: _currentUserId > 0 ? _currentUserId : null,
        );
      if (!mounted) return;
      if (conv == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('chat_create_error'.tr())),
        );
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => CompanyChatThreadScreen(
            conversationId: conv!.id,
            title: row.manager.displayName,
          ),
        ),
      );
      await CompanyChatPoller.instance.checkNow(silent: true);
      if (mounted) _load(silent: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${'chat_create_error'.tr()}: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final withChat = _filtered.where((r) => r.hasChat).length;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: WaChatTheme.primaryDark,
      ),
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBrandAppBar(
          title: Row(
            children: [
              AppBrandAppBar.logo(height: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'chat_with_managers'.tr(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '${_rows.length} ${'managers'.tr().toLowerCase()}'
                      '${withChat > 0 ? ' · $withChat ${'active_chats'.tr().toLowerCase()}' : ''}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: () => _load(),
            ),
          ],
        ),
        body: Column(
          children: [
            _buildSearchBar(),
            if (_opening)
              const LinearProgressIndicator(
                minHeight: 2,
                color: WaChatTheme.primary,
                backgroundColor: Color(0xFFFEE2E2),
              ),
            Expanded(
              child: RefreshIndicator(
                color: WaChatTheme.primary,
                onRefresh: () => _load(),
                child: _buildBody(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: TextField(
        controller: _searchController,
        decoration: InputDecoration(
          hintText: 'search_managers'.tr(),
          hintStyle: const TextStyle(color: WaChatTheme.subtitle),
          prefixIcon: const Icon(Icons.search, color: WaChatTheme.subtitle),
          suffixIcon: _query.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close, color: WaChatTheme.subtitle),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                )
              : null,
          filled: true,
          fillColor: WaChatTheme.inputBar,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
        ),
        onChanged: (v) => setState(() => _query = v),
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading && _rows.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: WaChatTheme.primary),
      );
    }
    if (_error != null && _rows.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.25),
          const Icon(Icons.error_outline, size: 48, color: WaChatTheme.subtitle),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: WaChatTheme.subtitle),
            ),
          ),
          Center(
            child: TextButton(
              onPressed: () => _load(),
              child: Text('retry'.tr(),
                  style: const TextStyle(color: WaChatTheme.primary)),
            ),
          ),
        ],
      );
    }

    final items = _filtered;
    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.25),
          Icon(Icons.person_search, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          Text(
            _query.isEmpty ? 'no_managers_found'.tr() : 'no_results'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: WaChatTheme.subtitle, fontSize: 16),
          ),
        ],
      );
    }

    final active = items.where((r) => r.hasChat).toList();
    final rest = items.where((r) => !r.hasChat).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        if (active.isNotEmpty) ...[
          _sectionHeader('active_chats'.tr(), active.length),
          ...active.map(_buildTile),
        ],
        if (rest.isNotEmpty) ...[
          _sectionHeader('all_managers'.tr(), rest.length),
          ...rest.map(_buildTile),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _sectionHeader(String title, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Row(
        children: [
          Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: WaChatTheme.primary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFFEE2E2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                color: WaChatTheme.primary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTile(_ManagerChatRow row) {
    final name = row.manager.displayName;
    final preview = _previewOf(row);
    final unread = row.unread;
    final time = _formatTime(row.sortDate);
    final initial = name.isNotEmpty ? name[0].toUpperCase() : 'M';
    final mine = row.conversation?.lastMessage?.isMine == true;

    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: () => _openRow(row),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Stack(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: WaChatTheme.avatarColorFor(name),
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                      ),
                    ),
                  ),
                  if (row.hasChat)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: WaChatTheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: WaChatTheme.name,
                              fontSize: 16,
                              fontWeight: unread > 0
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (time.isNotEmpty)
                          Text(
                            time,
                            style: TextStyle(
                              fontSize: 12,
                              color: unread > 0
                                  ? WaChatTheme.unreadTime
                                  : WaChatTheme.time,
                              fontWeight: unread > 0
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'chat_role_manager'.tr(),
                            style: const TextStyle(
                              color: WaChatTheme.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (mine) ...[
                          Icon(Icons.done_all,
                              size: 15, color: Colors.grey.shade500),
                          const SizedBox(width: 2),
                        ],
                        Expanded(
                          child: Text(
                            preview ??
                                (row.hasChat
                                    ? 'tap_to_chat'.tr()
                                    : 'start_chat_with_manager'.tr()),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: unread > 0
                                  ? const Color(0xFF374151)
                                  : WaChatTheme.subtitle,
                              fontSize: 13.5,
                              fontWeight: unread > 0
                                  ? FontWeight.w500
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                        if (unread > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: WaChatTheme.primary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
