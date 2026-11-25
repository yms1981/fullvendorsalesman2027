import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../Models/CompanyChat_Model.dart';
import '../../application/globalVariables.dart';
import '../../network/apis.dart';
import '../../utils/AppBrandAppBar.dart';
import 'wa_chat_theme.dart';

/// Contactos estilo WhatsApp (nuevo chat).
class CompanyChatContactsScreen extends StatefulWidget {
  const CompanyChatContactsScreen({super.key});

  @override
  State<CompanyChatContactsScreen> createState() =>
      _CompanyChatContactsScreenState();
}

class _CompanyChatContactsScreenState extends State<CompanyChatContactsScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<CompanyChatContact> _contacts = [];
  bool _isLoading = true;
  String? _error;
  String _query = '';
  bool _creating = false;

  int get _currentUserId => GlobalVariables().profile?.id ?? 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final list = await Apis.instance.getCompanyChatContacts();
      list.removeWhere((c) => _currentUserId > 0 && c.id == _currentUserId);
      list.sort((a, b) => a.displayName.compareTo(b.displayName));
      if (!mounted) return;
      setState(() {
        _contacts = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString();
      });
    }
  }

  List<CompanyChatContact> get _filtered {
    if (_query.trim().isEmpty) return _contacts;
    final q = _query.trim().toLowerCase();
    return _contacts.where((c) {
      return c.displayName.toLowerCase().contains(q) ||
          (c.email?.toLowerCase().contains(q) ?? false) ||
          (c.role?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  String _roleLabel(CompanyChatContact c) {
    final key = c.roleLabel;
    if (key == 'warehouse') return 'chat_role_warehouse'.tr();
    if (key == 'manager') return 'chat_role_manager'.tr();
    if (key == 'seller') return 'chat_role_seller'.tr();
    return c.role ?? '';
  }

  Future<void> _select(CompanyChatContact contact) async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final conversation = await Apis.instance.createCompanyChatConversation(
        userId: contact.id,
        currentUserId: _currentUserId > 0 ? _currentUserId : null,
      );
      if (!mounted) return;
      if (conversation == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('chat_create_error'.tr())),
        );
        setState(() => _creating = false);
        return;
      }
      Navigator.of(context).pop(
        CompanyChatConversation(
          id: conversation.id,
          type: conversation.type,
          title: conversation.title?.isNotEmpty == true
              ? conversation.title
              : contact.displayName,
          unreadCount: conversation.unreadCount,
          lastMessage: conversation.lastMessage,
          participants: conversation.participants.isNotEmpty
              ? conversation.participants
              : [contact],
          updatedAt: conversation.updatedAt,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${'chat_create_error'.tr()}: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: WaChatTheme.tealDark,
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
                      'new_chat'.tr(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '${_contacts.length} ${'contacts'.tr().toLowerCase()}',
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
        ),
        body: Column(
          children: [
            Container(
              color: Colors.white,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'search_name_or_number'.tr(),
                  hintStyle: const TextStyle(color: WaChatTheme.subtitle),
                  prefixIcon:
                      const Icon(Icons.search, color: WaChatTheme.subtitle),
                  filled: true,
                  fillColor: WaChatTheme.inputBar,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            if (_creating)
              const LinearProgressIndicator(
                minHeight: 2,
                color: WaChatTheme.accent,
              ),
            Expanded(child: _buildList()),
          ],
        ),
      ),
    );
  }

  Widget _buildList() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: WaChatTheme.teal),
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            TextButton(
              onPressed: _load,
              child: Text('retry'.tr(),
                  style: const TextStyle(color: WaChatTheme.teal)),
            ),
          ],
        ),
      );
    }
    final items = _filtered;
    if (items.isEmpty) {
      return Center(child: Text('no_contacts_found'.tr()));
    }

    return ListView.builder(
      itemCount: items.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Text(
              'contacts_on_fullvendor'.tr(),
              style: const TextStyle(
                color: WaChatTheme.subtitle,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }
        final c = items[index - 1];
        final role = _roleLabel(c);
        final color = WaChatTheme.avatarColorFor(c.displayName);
        return ListTile(
          onTap: _creating ? null : () => _select(c),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          leading: CircleAvatar(
            radius: 22,
            backgroundColor: color,
            child: Text(
              c.displayName.isNotEmpty ? c.displayName[0].toUpperCase() : '?',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 18,
              ),
            ),
          ),
          title: Text(
            c.displayName,
            style: const TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 16,
              color: WaChatTheme.name,
            ),
          ),
          subtitle: Text(
            [
              if (role.isNotEmpty) role,
              if (c.email != null && c.email!.isNotEmpty) c.email!,
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: WaChatTheme.subtitle, fontSize: 13),
          ),
        );
      },
    );
  }
}
