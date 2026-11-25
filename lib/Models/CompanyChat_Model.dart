import 'json_parsers.dart';

/// Contacto disponible para chat empresarial.
class CompanyChatContact {
  final int id;
  final String? name;
  final String? email;
  final String? role;
  final String? avatar;
  final String? phone;

  const CompanyChatContact({
    required this.id,
    this.name,
    this.email,
    this.role,
    this.avatar,
    this.phone,
  });

  factory CompanyChatContact.fromJson(Map<String, dynamic> json) {
    String? role = JsonParsers.asString(json['role']) ??
        JsonParsers.asString(json['type']) ??
        JsonParsers.asString(json['role_name']);

    // roles puede venir como lista: ["manager", ...]
    final rolesRaw = json['roles'];
    if ((role == null || role.isEmpty) && rolesRaw is List && rolesRaw.isNotEmpty) {
      role = rolesRaw.map((e) => e.toString()).join(',');
    } else if ((role == null || role.isEmpty)) {
      final rolesMap = JsonParsers.asMap(rolesRaw);
      if (rolesMap != null) {
        role = JsonParsers.asString(rolesMap['type']) ??
            JsonParsers.asString(rolesMap['name']);
        final abilities = rolesMap['abilities'];
        if ((role == null || role.isEmpty) && abilities is List) {
          role = abilities.map((e) => e.toString()).join(',');
        }
      }
    }

    return CompanyChatContact(
      id: JsonParsers.asInt(json['id']) ??
          JsonParsers.asInt(json['user_id']) ??
          0,
      name: JsonParsers.asString(json['name']) ??
          JsonParsers.asString(json['full_name']),
      email: JsonParsers.asString(json['email']),
      role: role,
      avatar: JsonParsers.asString(json['avatar']) ??
          JsonParsers.asString(json['avatar_url']) ??
          JsonParsers.asString(json['image']) ??
          JsonParsers.asString(json['photo']),
      phone: JsonParsers.asString(json['phone']) ??
          JsonParsers.asString(json['cellphone']),
    );
  }

  String get displayName =>
      (name != null && name!.trim().isNotEmpty) ? name!.trim() : (email ?? '#$id');

  String get roleLabel {
    final r = (role ?? '').toLowerCase();
    if (r.contains('warehouse') || r.contains('almacen') || r.contains('warehouse')) {
      return 'warehouse';
    }
    if (r.contains('manager') || r.contains('gerente')) return 'manager';
    if (r.contains('seller') || r.contains('vendedor')) return 'seller';
    return role ?? '';
  }
}

/// Adjunto de mensaje (foto o audio).
class CompanyChatAttachment {
  final int? id;
  final String? url;
  final String? mimeType;
  final String? type;
  final int? size;
  final String? fileName;

  const CompanyChatAttachment({
    this.id,
    this.url,
    this.mimeType,
    this.type,
    this.size,
    this.fileName,
  });

  factory CompanyChatAttachment.fromJson(Map<String, dynamic> json) {
    return CompanyChatAttachment(
      id: JsonParsers.asInt(json['id']) ??
          JsonParsers.asInt(json['attachment_id']),
      url: JsonParsers.asString(json['url']) ??
          JsonParsers.asString(json['path']) ??
          JsonParsers.asString(json['file_url']),
      mimeType: JsonParsers.asString(json['mime_type']) ??
          JsonParsers.asString(json['mime']) ??
          JsonParsers.asString(json['content_type']),
      type: JsonParsers.asString(json['type']),
      size: JsonParsers.asInt(json['size']) ??
          JsonParsers.asInt(json['file_size']),
      fileName: JsonParsers.asString(json['file_name']) ??
          JsonParsers.asString(json['filename']) ??
          JsonParsers.asString(json['name']),
    );
  }

  bool get isImage {
    final m = (mimeType ?? type ?? '').toLowerCase();
    return m.contains('image') || m.contains('photo') || m.contains('jpg') || m.contains('png');
  }

  bool get isAudio {
    final m = (mimeType ?? type ?? '').toLowerCase();
    return m.contains('audio') || m.contains('voice') || m.contains('mpeg') || m.contains('ogg');
  }
}

/// Mensaje de conversación.
class CompanyChatMessage {
  final int id;
  final int? conversationId;
  final int? senderId;
  final String? senderName;
  final String? body;
  final String type;
  final int? attachmentId;
  final CompanyChatAttachment? attachment;
  final DateTime? createdAt;
  final bool isMine;

  const CompanyChatMessage({
    required this.id,
    this.conversationId,
    this.senderId,
    this.senderName,
    this.body,
    this.type = 'text',
    this.attachmentId,
    this.attachment,
    this.createdAt,
    this.isMine = false,
  });

  factory CompanyChatMessage.fromJson(
    Map<String, dynamic> json, {
    int? currentUserId,
    String? currentUserName,
    String? currentUserEmail,
  }) {
    final senderMap = JsonParsers.asMap(json['sender']) ??
        JsonParsers.asMap(json['user']) ??
        JsonParsers.asMap(json['from']) ??
        JsonParsers.asMap(json['author']);
    final senderId = JsonParsers.asInt(json['sender_id']) ??
        JsonParsers.asInt(json['user_id']) ??
        JsonParsers.asInt(json['from_user_id']) ??
        JsonParsers.asInt(json['created_by']) ??
        JsonParsers.asInt(json['author_id']) ??
        (senderMap != null
            ? (JsonParsers.asInt(senderMap['id']) ??
                JsonParsers.asInt(senderMap['user_id']))
            : null);

    final attachmentMap = JsonParsers.asMap(json['attachment']) ??
        JsonParsers.asMap(json['media']);
    final attachmentId = JsonParsers.asInt(json['attachment_id']) ??
        (attachmentMap != null
            ? JsonParsers.asInt(attachmentMap['id'])
            : null);

    final rawType = (JsonParsers.asString(json['type']) ??
            JsonParsers.asString(json['message_type']) ??
            'text')
        .toLowerCase();
    String type = rawType;
    if (type == 'image' || type == 'picture') type = 'photo';
    if (type == 'voice' || type == 'voice_note') type = 'audio';

    final senderName = JsonParsers.asString(json['sender_name']) ??
        (senderMap != null ? JsonParsers.asString(senderMap['name']) : null);
    final senderEmail = JsonParsers.asString(json['sender_email']) ??
        (senderMap != null ? JsonParsers.asString(senderMap['email']) : null);

    bool isMineFlag = JsonParsers.asBool(json['is_mine']) ??
        JsonParsers.asBool(json['mine']) ??
        JsonParsers.asBool(json['is_sender']) ??
        false;

    if (!isMineFlag &&
        currentUserId != null &&
        currentUserId > 0 &&
        senderId != null &&
        senderId == currentUserId) {
      isMineFlag = true;
    }

    if (!isMineFlag &&
        currentUserName != null &&
        currentUserName.trim().isNotEmpty &&
        senderName != null &&
        senderName.trim().toLowerCase() ==
            currentUserName.trim().toLowerCase()) {
      isMineFlag = true;
    }

    if (!isMineFlag &&
        currentUserEmail != null &&
        currentUserEmail.trim().isNotEmpty &&
        senderEmail != null &&
        senderEmail.trim().toLowerCase() ==
            currentUserEmail.trim().toLowerCase()) {
      isMineFlag = true;
    }

    return CompanyChatMessage(
      id: JsonParsers.asInt(json['id']) ??
          JsonParsers.asInt(json['message_id']) ??
          0,
      conversationId: JsonParsers.asInt(json['conversation_id']),
      senderId: senderId,
      senderName: senderName,
      body: JsonParsers.asString(json['body']) ??
          JsonParsers.asString(json['message']) ??
          JsonParsers.asString(json['content']) ??
          JsonParsers.asString(json['text']),
      type: type,
      attachmentId: attachmentId,
      attachment: attachmentMap != null
          ? CompanyChatAttachment.fromJson(attachmentMap)
          : (attachmentId != null
              ? CompanyChatAttachment(id: attachmentId, type: type)
              : null),
      createdAt: JsonParsers.asDateTime(json['created_at']) ??
          JsonParsers.asDateTime(json['sent_at']) ??
          JsonParsers.asDateTime(json['created']),
      isMine: isMineFlag,
    );
  }

  CompanyChatMessage copyWith({bool? isMine}) {
    return CompanyChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      senderName: senderName,
      body: body,
      type: type,
      attachmentId: attachmentId,
      attachment: attachment,
      createdAt: createdAt,
      isMine: isMine ?? this.isMine,
    );
  }

  bool get hasPhoto =>
      type == 'photo' || (attachment?.isImage ?? false) || attachmentId != null && type == 'photo';

  bool get hasAudio =>
      type == 'audio' || (attachment?.isAudio ?? false);

  int? get effectiveAttachmentId =>
      attachmentId ?? attachment?.id;
}

/// Conversación (inbox).
class CompanyChatConversation {
  final int id;
  final String? type;
  final String? title;
  final int unreadCount;
  final CompanyChatMessage? lastMessage;
  final List<CompanyChatContact> participants;
  final DateTime? updatedAt;

  const CompanyChatConversation({
    required this.id,
    this.type,
    this.title,
    this.unreadCount = 0,
    this.lastMessage,
    this.participants = const [],
    this.updatedAt,
  });

  factory CompanyChatConversation.fromJson(
    Map<String, dynamic> json, {
    int? currentUserId,
  }) {
    List<CompanyChatContact> participants = [];
    final rawParticipants = json['participants'] ??
        json['members'] ??
        json['users'] ??
        json['contacts'];
    if (rawParticipants is List) {
      participants = rawParticipants
          .map((e) => CompanyChatContact.fromJson(JsonParsers.asMap(e) ?? {}))
          .where((c) => c.id > 0)
          .toList();
    }

    final lastMap = JsonParsers.asMap(json['last_message']) ??
        JsonParsers.asMap(json['latest_message']);

    return CompanyChatConversation(
      id: JsonParsers.asInt(json['id']) ??
          JsonParsers.asInt(json['conversation_id']) ??
          0,
      type: JsonParsers.asString(json['type']),
      title: JsonParsers.asString(json['title']) ??
          JsonParsers.asString(json['name']) ??
          JsonParsers.asString(json['subject']),
      unreadCount: JsonParsers.asInt(json['unread_count']) ??
          JsonParsers.asInt(json['unread']) ??
          0,
      lastMessage: lastMap != null
          ? CompanyChatMessage.fromJson(lastMap, currentUserId: currentUserId)
          : null,
      participants: participants,
      updatedAt: JsonParsers.asDateTime(json['updated_at']) ??
          JsonParsers.asDateTime(json['last_message_at']) ??
          (lastMap != null
              ? JsonParsers.asDateTime(lastMap['created_at'])
              : null),
    );
  }

  String displayTitle({int? currentUserId, String? currentUserName}) {
    // Preferir el otro participante en DM (no listar al usuario actual).
    final others = participants
        .where((p) => currentUserId == null || p.id != currentUserId)
        .toList();
    if (others.length == 1) return others.first.displayName;
    if (others.length > 1) {
      return others.map((p) => p.displayName).join(', ');
    }

    if (title != null && title!.trim().isNotEmpty) {
      final t = title!.trim();
      // Si el título viene como "yo, otro", quitar el nombre propio.
      if (currentUserName != null &&
          currentUserName.trim().isNotEmpty &&
          t.contains(',')) {
        final me = currentUserName.trim().toLowerCase();
        final filtered = t
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty && e.toLowerCase() != me)
            .toList();
        if (filtered.isNotEmpty) return filtered.join(', ');
      }
      return t;
    }

    if (participants.isNotEmpty) return participants.first.displayName;
    return '#$id';
  }

  String? get subtitle {
    final msg = lastMessage;
    if (msg == null) return null;
    if (msg.type == 'photo') return '📷';
    if (msg.type == 'audio') return '🎤';
    return msg.body;
  }
}

/// Contadores de no leídos.
class CompanyChatUnreadCount {
  final int total;
  final Map<int, int> byConversation;

  const CompanyChatUnreadCount({
    this.total = 0,
    this.byConversation = const {},
  });

  factory CompanyChatUnreadCount.fromJson(dynamic raw) {
    if (raw == null) return const CompanyChatUnreadCount();

    if (raw is num) {
      return CompanyChatUnreadCount(total: raw.toInt());
    }

    final json = JsonParsers.asMap(raw);
    if (json == null) return const CompanyChatUnreadCount();

    var total = JsonParsers.asInt(json['total']) ??
        JsonParsers.asInt(json['unread_count']) ??
        JsonParsers.asInt(json['total_unread']) ??
        JsonParsers.asInt(json['unread_total']) ??
        JsonParsers.asInt(json['unread_messages']) ??
        JsonParsers.asInt(json['count']) ??
        JsonParsers.asInt(json['unread']) ??
        0;

    final byConv = <int, int>{};
    final rawMap = json['by_conversation'] ??
        json['conversations'] ??
        json['per_conversation'];
    if (rawMap is Map) {
      rawMap.forEach((key, value) {
        final id = int.tryParse(key.toString());
        final count = JsonParsers.asInt(value);
        if (id != null && count != null) byConv[id] = count;
      });
    } else if (rawMap is List) {
      for (final item in rawMap) {
        final m = JsonParsers.asMap(item);
        if (m == null) continue;
        final id = JsonParsers.asInt(m['conversation_id']) ??
            JsonParsers.asInt(m['id']);
        final count = JsonParsers.asInt(m['unread_count']) ??
            JsonParsers.asInt(m['count']) ??
            JsonParsers.asInt(m['unread']) ??
            0;
        if (id != null) byConv[id] = count;
      }
    }

    if (total <= 0 && byConv.isNotEmpty) {
      total = byConv.values.fold<int>(0, (a, b) => a + b);
    }

    return CompanyChatUnreadCount(total: total, byConversation: byConv);
  }
}

/// Página de mensajes.
class CompanyChatMessagesPage {
  final List<CompanyChatMessage> messages;
  final int? currentPage;
  final int? lastPage;
  final bool hasMore;

  const CompanyChatMessagesPage({
    required this.messages,
    this.currentPage,
    this.lastPage,
    this.hasMore = false,
  });
}
